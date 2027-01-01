param(
    [string]$Jobs = "run_Lis,run_Airport,run_OilRig,run_Ruins,combat,combat2,launch,catapult,studio,exploded,workshop,hangar",
    [string]$Godot = "qa_shots/g48/Godot_v4.8-stable_win64.exe",
    [int]$TimeoutSec = 900
)
$ErrorActionPreference = "Stop"
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$work = "$root/qa_shots/trailer_work"
New-Item -ItemType Directory -Force "$work/appdata/Godot/app_userdata/Sky Horizon", "$work/frames", "$work/logs" | Out-Null

$env:APPDATA = "$work/appdata"
$env:MOBILE_UI = "1"
$env:DRONE_NO_RECORD = "1"
$env:QA_NO_AMBIENT = "1"
$env:QA_UNLOCK_ALL = "1"
$env:DRONE_QUALITY = "high"
$env:TRAILER_OUT = "$work/frames"

foreach ($job in $Jobs.Split(",")) {
    $env:TRAILER_JOB = $job
    $log = "$work/logs/$job.log"
    $flags = @("--path", ".", "--resolution", "1920x1080", "--windowed", "--audio-driver", "Dummy",
        "--fixed-fps", "30", "--disable-vsync", "--rendering-method", "mobile",
        "--log-file", "qa_shots/trailer_work/logs/$job.log", "res://tools/trailer40/director.tscn")
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $proc = Start-Process -FilePath $Godot -WorkingDirectory $root -ArgumentList $flags -WindowStyle Hidden -PassThru
    if (!$proc.WaitForExit($TimeoutSec * 1000)) {
        $proc.Kill()
        "$job TIMEOUT"
        continue
    }
    $ok = [bool](Select-String -Path $log -SimpleMatch "[TRAILER] done $job")
    $errors = @(Select-String -Path $log -Pattern "SCRIPT ERROR|Parse Error").Count
    "$job done=$ok errors=$errors seconds=$([int]$watch.Elapsed.TotalSeconds)"
}
