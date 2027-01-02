[CmdletBinding()]
param(
    [ValidateSet('pc', 'mobile', 'checks', 'pc_maps', 'mobile_maps', 'lis')]
    [string[]]$Cases = @('checks', 'mobile', 'pc', 'mobile_maps', 'pc_maps'),
    [switch]$Package,
    [string]$Godot = 'qa_shots\g48\Godot_v4.8-stable_win64_console.exe'
)

$ErrorActionPreference = 'Stop'
Push-Location "$PSScriptRoot\..\.."
$backup = @{}
foreach ($key in 'APPDATA', 'PARITY_OUTPUT', 'MOBILE_UI', 'QA_SIMULATE_IOS', 'TOUCH_CONTROLS', 'QA_UNLOCK_ALL', 'DRONE_NO_RECORD') {
    $backup[$key] = [Environment]::GetEnvironmentVariable($key)
}
try {
    if ($Package -and !$PSBoundParameters.ContainsKey('Cases')) { $Cases = @('checks', 'pc', 'pc_maps') }
    $root = Join-Path $PWD ('qa_shots\pc_parity\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    Write-Output $root
    foreach ($case in $Cases) {
        $out = Join-Path $root $case
        $env:APPDATA = Join-Path $out 'profile'
        New-Item -ItemType Directory -Path $env:APPDATA | Out-Null
        $env:PARITY_OUTPUT = $out.Replace('\','/')
        $env:DRONE_NO_RECORD = '1'
        $env:QA_UNLOCK_ALL = '1'
        $method = 'forward_plus'
        $phone = $null
        if ($case.StartsWith('mobile')) {
            $phone = '1'
            $method = 'mobile'
        }
        $env:MOBILE_UI = $phone
        $env:QA_SIMULATE_IOS = $phone
        $env:TOUCH_CONTROLS = $phone
        if (!$phone -and (Test-Path Env:MOBILE_UI)) { throw 'Unexpected phone flag' }
        $options = @()
        if ($case.EndsWith('_maps')) { $options = @('--', '--maps') }
        if ($case -eq 'lis') { $options = @('--', '--maps', '--lis') }
        if ($case -eq 'checks') { $options = @('--', '--checks') }
        $project = @('--path', '.')
        $scene = 'res://tools/pc/qa.tscn'
        if ($Package -and !$phone) {
            $project = @('--main-pack', (Resolve-Path 'exports/SkyHorizon/SkyHorizon.pck').Path)
            # Test the actual release data without shipping the QA entry point.
            $scene = "$out/qa.tscn"
            $script = "$PSScriptRoot/qa.gd".Replace('\','/')
            (Get-Content "$PSScriptRoot/qa.tscn" -Raw).Replace('res://tools/pc/qa.gd', $script) | Set-Content $scene
        }
        $process = $null
        $log = Join-Path $out 'stdout.log'
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & $Godot @project --windowed --resolution 1280x720 --audio-driver Dummy --rendering-method $method --rendering-driver vulkan --log-file "$out/engine.log" --quit-after 16000 $scene @options 2>&1 |
            ForEach-Object {
                $line = "$_"
                Add-Content -LiteralPath $log -Value $line -Encoding utf8
                if ($line -match '^PROCESS (\d+)') {
                    $process = Get-Process -Id ([int]$Matches[1]) -ErrorAction SilentlyContinue
                }
                if ($line.StartsWith('SAMPLE ') -and $process -and !$process.HasExited) {
                    $process.Refresh()
                    Add-Content -LiteralPath "$out/ram.log" -Value "$($process.WorkingSet64) $($process.PeakWorkingSet64) $line"
                }
            }
        $ErrorActionPreference = $prevEap
        if ($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath $log -Pattern '^(PARITY|CHECKS|MAPS) failures=0' -Quiet) -or
            (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|CHECK FAILED' -Quiet)) {
            throw "Failed $case - $log"
        }
        Write-Output "PASS $case"
    }
} finally {
    foreach ($key in $backup.Keys) {
        if ($null -eq $backup[$key]) {
            Remove-Item -LiteralPath "Env:$key" -ErrorAction SilentlyContinue
        } else {
            [Environment]::SetEnvironmentVariable($key, $backup[$key])
        }
    }
    Pop-Location
}
