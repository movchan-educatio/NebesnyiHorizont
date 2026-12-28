# P0 isolated performance benchmark runner (PowerShell 5.1 compatible).
# Host RSS/private memory is recorded for Windows-side regression tracking only;
# it is not an iOS footprint measurement.
param(
    [string]$Godot = "C:\Users\USER_UA\AppData\Local\godot48\Godot_v4.8-stable_win64.exe",
    [ValidateSet("mobile", "forward_plus")][string]$Renderer = "mobile",
    [ValidateSet("low", "medium", "high")][string]$Quality = "low",
    [ValidateSet("menu", "workshop", "maps", "fx", "all")][string]$Suite = "all",
    [string]$Tag = "baseline",
    [int]$MapRounds = 2,
    [switch]$CaptureShots,
    [switch]$SimulateIOS
)
$ErrorActionPreference = "Stop"

$root = Split-Path $PSScriptRoot -Parent
$exe = (Resolve-Path -LiteralPath $Godot).Path
if ($exe.EndsWith("_console.exe")) { throw "Pass the Godot executable without the console wrapper." }
if ($MapRounds -lt 1 -or $MapRounds -gt 30) { throw "MapRounds must be between 1 and 30." }

$relative = "qa_shots/perf_opt/$($Tag)_${Renderer}_$Quality"
$out = Join-Path $root $relative
$profileDir = Join-Path $out "profile"
New-Item -ItemType Directory -Path $profileDir -Force | Out-Null

$settings = @{
    APPDATA            = $profileDir
    DRONE_QUALITY      = $Quality
    DRONE_NO_RECORD    = "1"
    PERF_OUT_DIR       = "res://$relative/run"
    PERF_SUITE         = $Suite
    PERF_MAP_ROUNDS    = "$MapRounds"
    PERF_CAPTURE_SHOTS = if ($CaptureShots) { "1" } else { "0" }
}
if ($Renderer -eq "mobile" -or $SimulateIOS) {
    $settings["MOBILE_UI"] = "1"
    $settings["TOUCH_CONTROLS"] = "1"
    $settings["QA_SIMULATE_IOS"] = "1"
}

$log = Join-Path $out "runtime_$Suite.log"
$csv = Join-Path $out "host_mem_$Suite.csv"
"elapsed_ms,working_set_bytes,private_bytes" | Set-Content -LiteralPath $csv -Encoding ASCII

$arguments = @(
    "--windowed", "--resolution", "1280x720", "--audio-driver", "Dummy",
    "--rendering-method", $Renderer, "--path", ".",
    "--log-file", $log, "res://test/qa_sky_perf_bench.tscn"
)

$clock = [Diagnostics.Stopwatch]::StartNew()
$saved = @{}
try {
    foreach ($key in $settings.Keys) {
        $saved[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $settings[$key])
    }
    $process = Start-Process -FilePath $exe -WorkingDirectory $root -ArgumentList $arguments -WindowStyle Hidden -PassThru
} finally {
    foreach ($key in $saved.Keys) {
        [Environment]::SetEnvironmentVariable($key, $saved[$key])
    }
}
Write-Output "PID=$($process.Id) out=$out suite=$Suite renderer=$Renderer quality=$Quality"

$peakWorkingSet = 0L
$peakPrivate = 0L
$lastLogSize = -1L
$lastProgressSec = 0.0
$reportPath = Join-Path $out "run/report_$Suite.json"
$lastReportSize = -1L
$stallLimitSec = 300.0

while (-not $process.WaitForExit(500)) {
    $process.Refresh()
    if (-not $process.HasExited) {
        $ws = [long]$process.WorkingSet64
        $priv = [long]$process.PrivateMemorySize64
        if ($ws -gt $peakWorkingSet) { $peakWorkingSet = $ws }
        if ($priv -gt $peakPrivate) { $peakPrivate = $priv }
        "$($clock.ElapsedMilliseconds),$ws,$priv" | Add-Content -LiteralPath $csv -Encoding ASCII
    }
    $logSize = if (Test-Path -LiteralPath $log) { (Get-Item -LiteralPath $log).Length } else { 0L }
    $reportSize = if (Test-Path -LiteralPath $reportPath) { (Get-Item -LiteralPath $reportPath).Length } else { 0L }
    if ($logSize -ne $lastLogSize -or $reportSize -ne $lastReportSize) {
        $lastProgressSec = $clock.Elapsed.TotalSeconds
        $lastLogSize = $logSize
        $lastReportSize = $reportSize
    }
    if ($clock.Elapsed.TotalSeconds - $lastProgressSec -gt $stallLimitSec) {
        if (-not $process.HasExited) { $process.Kill() }
        throw "Benchmark stalled for 300 seconds. See $log"
    }
}

# Capture one final sample before evaluating the exit status.
$process.Refresh()
if ([long]$process.WorkingSet64 -gt $peakWorkingSet) { $peakWorkingSet = [long]$process.WorkingSet64 }
if ([long]$process.PrivateMemorySize64 -gt $peakPrivate) { $peakPrivate = [long]$process.PrivateMemorySize64 }
"$($clock.ElapsedMilliseconds),$([long]$process.WorkingSet64),$([long]$process.PrivateMemorySize64)" |
    Add-Content -LiteralPath $csv -Encoding ASCII

Write-Output ("Peak working set: {0:N1} MB" -f ($peakWorkingSet / 1MB))
Write-Output ("Peak private memory: {0:N1} MB" -f ($peakPrivate / 1MB))

if ($process.ExitCode -ne 0) { throw "Godot exited with $($process.ExitCode). See $log" }
if (-not (Test-Path -LiteralPath $reportPath)) { throw "Missing performance report: $reportPath" }
if (Test-Path -LiteralPath $log) {
    $errors = Select-String -LiteralPath $log -Pattern "^ERROR:|SCRIPT ERROR:"
    if ($errors) {
        $errors | Select-Object -First 20 | ForEach-Object { Write-Output $_.Line }
        throw "Godot reported errors. See $log"
    }
}
Write-Output "PASS $Suite in $($clock.Elapsed) report=$reportPath"
