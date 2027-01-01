[CmdletBinding()]
param(
    [string]$Godot = 'qa_shots\g48\Godot_v4.8-stable_win64_console.exe',
    [string]$Template = "$env:APPDATA\Godot\export_templates\4.8.stable\windows_release_x86_64.exe",
    [switch]$ReuseBake
)

$ErrorActionPreference = 'Stop'
Push-Location "$PSScriptRoot\..\.."
$backup = @{}
foreach ($key in 'APPDATA','PARITY_OUTPUT','QA_UNLOCK_ALL','MOBILE_UI','QA_SIMULATE_IOS','TOUCH_CONTROLS','DRONE_QUALITY') {
    $backup[$key] = [Environment]::GetEnvironmentVariable($key)
}
try {
    $work = "$PWD/qa_shots/pc_build".Replace('\','/')
    $dest = "$PWD/exports/SkyHorizon"
    if (!(Test-Path $Template)) { $Template = "$work/windows_release_x86_64.exe" }
    if ((Get-FileHash $Template).Hash -ne '582330ED96D4981BC408E6DB5CF2C46033C5E46C43254F229A6AB1EE1711F9EB') {
        throw 'Expected official Godot 4.8-stable Windows x86_64 release template'
    }
    New-Item -ItemType Directory -Force $dest, "$work/packer" | Out-Null
    $env:MOBILE_UI = $null
    $env:QA_SIMULATE_IOS = $null
    $env:TOUCH_CONTROLS = $null
    $env:DRONE_QUALITY = $null
    $env:QA_UNLOCK_ALL = '1'
    if (!$ReuseBake) {
        foreach ($stage in 'ground','bake') {
            $env:PARITY_OUTPUT = "$work/$stage"
            $env:APPDATA = "$work/$stage/profile-$(Get-Date -Format yyyyMMdd-HHmmss)"
            New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
            $options = @('--headless', 'res://tools/pc/forest_bake.tscn')
            $done = '^FOREST '
            if ($stage -eq 'bake') {
                $options = @('--windowed','--resolution','320x200','--rendering-method','forward_plus',
                    '--rendering-driver','vulkan','res://tools/pc/portraits.tscn')
                $done = '^BAKED 912$'
            }
            $log = "$work/$stage/build.log"
            & $Godot --path . --audio-driver Dummy --log-file $log --quit-after 16000 @options
            if ($LASTEXITCODE -ne 0 -or !(Select-String $done $log -Quiet) -or (Select-String 'SCRIPT ERROR' $log -Quiet)) {
                throw "Failed $stage - $log"
            }
            if ($stage -eq 'bake') {
                $textures = "$work/bake/textures"
                New-Item -ItemType Directory -Force $textures | Out-Null
                Copy-Item "$env:APPDATA/Godot/app_userdata/Sky Horizon/cache/workshop_tex_v1/*.raw" $textures
            }
        }
    }
    $env:APPDATA = "$work/pack_profile"
    $log = "$work/pack.log"
    & $Godot --headless --path "$work/packer" --script "$PSScriptRoot/pack.gd" --log-file $log -- "$PWD"
    if ($LASTEXITCODE -ne 0 -or !(Select-String '^PACK files=.*failed=false' $log -Quiet) -or
            (Select-String 'SCRIPT ERROR|PACK ERROR' $log -Quiet)) {
        throw "Failed Windows package - $log"
    }
    Copy-Item -LiteralPath $Template -Destination "$dest/SkyHorizon.exe"
    Get-ChildItem $dest | Select-Object Name, Length
} finally {
    foreach ($key in $backup.Keys) {
        [Environment]::SetEnvironmentVariable($key, $backup[$key])
    }
    Pop-Location
}
