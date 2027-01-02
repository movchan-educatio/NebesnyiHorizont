# Reproducible 60 FPS benchmark runner (PowerShell 5.1 compatible).
# Measures Godot telemetry + Windows process WorkingSet / PrivateMemorySize64.
param(
    [string]$Godot = "qa_shots\g48\Godot_v4.8-stable_win64_console.exe",
    [ValidateSet("forward_plus", "mobile")][string]$Renderer = "forward_plus",
    [ValidateSet("vulkan", "d3d12")][string]$Driver = "vulkan",
    [string]$Quality = "medium",
    [ValidateSet("all", "menus", "maps", "lis_ab", "soak", "physics_hz", "geometry")][string]$Mode = "all",
    [string]$Tag = "baseline",
    [int]$Reps = 3,
    [int]$Frames = 180,
    [string]$Maps = "lis_forest_freestyle,ruins,airport,oilrig",
    [string]$Resolution = "1280x720",
    [string]$ForceScale = "",
    [switch]$Uncapped,
    [switch]$CaptureShots,
    [switch]$Package,
    [switch]$SimulateMobile,
    [switch]$DisablePcEntry,
    [switch]$DesktopMobileRenderer
)
$ErrorActionPreference = "Stop"
Push-Location (Split-Path $PSScriptRoot -Parent)

$backup = @{}
$envKeys = @(
    "APPDATA", "BENCH_OUT_DIR", "BENCH_MODE", "BENCH_UNCAPPED", "BENCH_REPS",
    "BENCH_FRAMES", "BENCH_MAPS", "BENCH_CAPTURE_SHOTS", "BENCH_USE_PC_ENTRY",
    "BENCH_RES", "DRONE_QUALITY", "DRONE_NO_RECORD", "QA_UNLOCK_ALL",
    "QA_FORCE_SCALE", "MOBILE_UI", "QA_SIMULATE_IOS", "TOUCH_CONTROLS"
)
foreach ($k in $envKeys) { $backup[$k] = [Environment]::GetEnvironmentVariable($k) }

try {
    $exe = (Resolve-Path -LiteralPath $Godot).Path
    $outRel = "qa_shots/perf_60fps/${Tag}_${Mode}_${Renderer}_${Quality}"
    if ($Uncapped) { $outRel += "_uncapped" }
    $outDir = Join-Path $PWD $outRel
    $profDir = Join-Path $outDir "profile"
    New-Item -ItemType Directory -Path $profDir -Force | Out-Null

    $env:APPDATA = $profDir
    $env:BENCH_OUT_DIR = $outDir.Replace("\", "/")
    $env:BENCH_MODE = $Mode
    $env:BENCH_UNCAPPED = if ($Uncapped) { "1" } else { "0" }
    $env:BENCH_REPS = "$Reps"
    $env:BENCH_FRAMES = "$Frames"
    $env:BENCH_MAPS = $Maps
    $env:BENCH_CAPTURE_SHOTS = if ($CaptureShots) { "1" } else { "0" }
    $useMobileUi = $SimulateMobile -or ($Renderer -eq "mobile" -and -not $DesktopMobileRenderer)
    $env:BENCH_USE_PC_ENTRY = if ($DisablePcEntry -or $useMobileUi) { "0" } else { "1" }
    $env:BENCH_RES = $Resolution
    $env:DRONE_QUALITY = $Quality
    $env:DRONE_NO_RECORD = "1"
    $env:QA_UNLOCK_ALL = "1"
    if (-not [string]::IsNullOrEmpty($ForceScale)) {
        $env:QA_FORCE_SCALE = $ForceScale
    } else {
        Remove-Item Env:QA_FORCE_SCALE -ErrorAction SilentlyContinue
    }
    if ($useMobileUi) {
        $env:MOBILE_UI = "1"
        $env:QA_SIMULATE_IOS = "1"
        $env:TOUCH_CONTROLS = "1"
    } else {
        Remove-Item Env:MOBILE_UI -ErrorAction SilentlyContinue
        Remove-Item Env:QA_SIMULATE_IOS -ErrorAction SilentlyContinue
        Remove-Item Env:TOUCH_CONTROLS -ErrorAction SilentlyContinue
    }

    $projectArgs = @("--path", ".")
    $sceneArg = "res://test/qa_perf_60fps_bench.tscn"
    if ($Package) {
        $pckPath = (Resolve-Path "exports/SkyHorizon/SkyHorizon.pck").Path
        $projectArgs = @("--main-pack", $pckPath)
        $tmpScene = Join-Path $outDir "bench.tscn"
        $scriptAbs = (Resolve-Path "test/qa_perf_60fps_bench.gd").Path.Replace("\", "/")
        (Get-Content "test/qa_perf_60fps_bench.tscn" -Raw).Replace("res://test/qa_perf_60fps_bench.gd", $scriptAbs) | Set-Content -LiteralPath $tmpScene
        $sceneArg = $tmpScene
    }

    $logFile = Join-Path $outDir "stdout.log"
    $engLog = Join-Path $outDir "engine.log"
    $ramLog = Join-Path $outDir "ram.csv"
    "working_set_mb,private_mb,peak_ws_mb,tag" | Set-Content -LiteralPath $ramLog -Encoding ASCII

    $argsList = @() + $projectArgs + @(
        "--windowed", "--resolution", $Resolution,
        "--audio-driver", "Dummy",
        "--rendering-method", $Renderer,
        "--rendering-driver", $Driver,
        "--log-file", $engLog,
        $sceneArg
    )

    $proc = $null
    $peakWs = 0L
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $exe @argsList 2>&1 | ForEach-Object {
        $line = "$_"
        Add-Content -LiteralPath $logFile -Value $line -Encoding utf8
        if ($line -match "^PROCESS (\d+)") {
            $proc = Get-Process -Id ([int]$Matches[1]) -ErrorAction SilentlyContinue
        }
        if ($line.StartsWith("SAMPLE ") -or $line.StartsWith("[BENCH60]") -or $line.StartsWith("=== GEOM") -or $line.StartsWith("  ")) {
            Write-Output $line
            if ($line.StartsWith("SAMPLE ") -and $proc -and (-not $proc.HasExited)) {
                $proc.Refresh()
                $ws = [long]$proc.WorkingSet64
                $priv = [long]$proc.PrivateMemorySize64
                $pws = [long]$proc.PeakWorkingSet64
                if ($pws -gt $peakWs) { $peakWs = $pws }
                $tagMatch = if ($line -match '"tag":"([^"]+)"') { $Matches[1] } else { "sample" }
                ("{0:F1},{1:F1},{2:F1},{3}" -f ($ws / 1MB), ($priv / 1MB), ($pws / 1MB), $tagMatch) | Add-Content -LiteralPath $ramLog -Encoding ASCII
            }
        }
    }
    $ErrorActionPreference = $prevEap
    Write-Output ("PEAK_WORKING_SET_MB={0:F1} EXIT={1} OUT={2}" -f ($peakWs / 1MB), $LASTEXITCODE, $outDir)
    if ($LASTEXITCODE -ne 0) {
        Write-Output "=== LAST 40 LINES OF STDOUT ==="
        Get-Content -LiteralPath $logFile -Tail 40
        throw "Benchmark failed with exit code $LASTEXITCODE"
    }
} finally {
    foreach ($k in $backup.Keys) {
        if ($null -eq $backup[$k]) {
            Remove-Item -LiteralPath "Env:$k" -ErrorAction SilentlyContinue
        } else {
            [Environment]::SetEnvironmentVariable($k, $backup[$k])
        }
    }
    if ($profDir -and (Test-Path -LiteralPath $profDir)) {
        python -c "import shutil, sys; shutil.rmtree('\\\\?\\' + sys.argv[1], ignore_errors=True)" "$profDir" 2>$null
    }
    Pop-Location
}
