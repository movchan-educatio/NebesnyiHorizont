# Measure the mobile renderer on a Windows host. Host RSS is not iOS footprint.
param(
    [Parameter(Mandatory=$true)][string]$Godot,
    [ValidateSet("terminal", "cycles")][string]$Scenario = "cycles",
    [ValidateSet("all","airport","ruins","lis_forest_freestyle","oilrig","menu")][string]$Map = "all",
    [ValidateRange(10,100)][int]$Rounds = 10,
    [ValidateSet("vulkan","d3d12")][string]$Driver = "vulkan",
    [switch]$VerboseGodot
)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$exe = (Resolve-Path -LiteralPath $Godot).Path
if ($exe.EndsWith("_console.exe")) { throw "Pass the Godot executable without the console wrapper." }
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$relative = "qa_shots/mobile_$($Scenario)_$stamp"
$folder = Join-Path $root $relative
New-Item -ItemType Directory -Path $folder | Out-Null
$profileDir = Join-Path $folder "profile"
New-Item -ItemType Directory -Path $profileDir | Out-Null
$settings = @{
    APPDATA = $profileDir
    MOBILE_UI = "1"
    TOUCH_CONTROLS = "1"
    QA_SIMULATE_IOS = "1"
    DRONE_NO_RECORD = "1"
    TERMINAL_SHOT_DIR = $folder
    MOBILE_CYCLE_DIR = "res://$relative/"
    QA_CYCLE_MAP = if ($Map -eq "all") { "" } else { $Map }
    QA_CYCLE_COUNT = "$Rounds"
}
$arguments = @("--rendering-method","mobile","--audio-driver","Dummy","--windowed","--resolution","1280x590","--path",".","--log-file","$relative/runtime.log")
$arguments += @("--rendering-driver",$Driver)
if ($VerboseGodot) { $arguments += "--verbose" }
if ($Scenario -eq "cycles") {
    $arguments += "res://test/qa_mobile_cycles.tscn"
} else {
    $arguments += @("res://test/qa_visual_decor.tscn","--","--airport","--render-terminal")
}
$csv = Join-Path $folder "memory.csv"
"elapsed_ms,working_set_bytes,private_bytes" | Set-Content -LiteralPath $csv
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
Write-Output "PID=$($process.Id) output=$folder"
$lastSize = -1
$lastProgress = 0
$log = Join-Path $folder "runtime.log"
while (-not $process.WaitForExit(1000)) {
    $process.Refresh()
    "$($clock.ElapsedMilliseconds),$($process.WorkingSet64),$($process.PrivateMemorySize64)" | Add-Content -LiteralPath $csv
    if (Test-Path -LiteralPath $log) {
        $size = (Get-Item -LiteralPath $log).Length
        if ($size -ne $lastSize) {
            $lastProgress = $clock.Elapsed.TotalSeconds
            $lastSize = $size
        }
    }
    if ($clock.Elapsed.TotalSeconds - $lastProgress -gt 240) {
        $process.Kill()
        throw "QA stalled for 240 seconds. See $log"
    }
}
if ($process.ExitCode -ne 0) { throw "QA exited with $($process.ExitCode). See $log" }
if (Select-String -LiteralPath $log -Pattern "^ERROR:|SCRIPT ERROR:|\] FAIL ") { throw "Godot reported errors. See $log" }
if ($Scenario -eq "cycles") {
    $rows = Get-Content -LiteralPath (Join-Path $folder "samples.jsonl")
    $expected = if ($Map -eq "all") { 4 * $Rounds } else { $Rounds }
    if ($rows.Count -ne $expected) { throw "Expected $expected transitions." }
} elseif (-not (Select-String -LiteralPath $log -SimpleMatch "[DECOR_QA] failures=0")) {
    throw "Missing terminal test summary."
}
Write-Output "PASS $Scenario in $($clock.Elapsed)"
