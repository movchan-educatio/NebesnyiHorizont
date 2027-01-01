[CmdletBinding()]
param(
    [ValidateSet('pc', 'mobile', 'checks', 'pc_maps', 'mobile_maps')]
    [string[]]$Cases = @('checks', 'mobile', 'pc', 'mobile_maps', 'pc_maps'),
    [string]$Godot = 'qa_shots\g48\Godot_v4.8-stable_win64_console.exe'
)

$ErrorActionPreference = 'Stop'
Push-Location "$PSScriptRoot\..\.."
$backup = @{}
foreach ($key in 'APPDATA', 'PARITY_OUTPUT', 'MOBILE_UI', 'QA_SIMULATE_IOS', 'TOUCH_CONTROLS', 'QA_UNLOCK_ALL', 'DRONE_NO_RECORD') {
    $backup[$key] = [Environment]::GetEnvironmentVariable($key)
}
try {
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
        if ($case -eq 'checks') { $options = @('--', '--checks') }
        $process = $null
        $log = Join-Path $out 'stdout.log'
        & $Godot --path . --windowed --resolution 1280x720 --audio-driver Dummy --rendering-method $method --rendering-driver vulkan --log-file "$out/engine.log" --quit-after 16000 res://tools/pc/qa.tscn @options 2>&1 |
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
