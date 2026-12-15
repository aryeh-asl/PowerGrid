# Creates a desktop shortcut "PowerGrid" that opens MATLAB in this repository
# and starts the grid GUI (setup_powergrid; grid_gui), with the M.A.
# graduation-cap icon (tools\windows\powergrid.ico).
#
# Double-click tools\windows\install_shortcut.bat.  Options:
#   -Matlab "C:\...\bin\matlab.exe"   use this MATLAB (default: the newest installed)
#   -Name X                           shortcut name (default PowerGrid)
param([string]$Matlab = '', [string]$Name = 'PowerGrid')
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path

# --- repository root: the folder with setup_powergrid.m (two levels up)
$root = $here
while ($root -and -not (Test-Path (Join-Path $root 'setup_powergrid.m'))) {
    $root = Split-Path -Parent $root
}
if (-not $root) { throw "setup_powergrid.m not found above $here - keep this script in PowerGrid\tools\windows." }

# --- MATLAB: given, else the newest installation (registry, Program Files, PATH)
function Get-MatlabVersionKey($exe) {
    # R2026b -> 2026.2, R2026a -> 2026.1 (to pick the newest)
    if ($exe -match 'R(\d{4})([ab])') { return [double]$Matches[1] + ($(if ($Matches[2] -eq 'b') {0.2} else {0.1})) }
    return 0
}
if (-not $Matlab) {
    $found = @()
    foreach ($hive in @('HKLM:\SOFTWARE\MathWorks\MATLAB', 'HKCU:\SOFTWARE\MathWorks\MATLAB')) {
        if (Test-Path $hive) {
            foreach ($k in Get-ChildItem $hive -ErrorAction SilentlyContinue) {
                $r = (Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue).MATLABROOT
                if ($r) { $found += Join-Path $r 'bin\matlab.exe' }
            }
        }
    }
    foreach ($pf in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($pf -and (Test-Path (Join-Path $pf 'MATLAB'))) {
            $found += Get-ChildItem (Join-Path $pf 'MATLAB') -Directory -Filter 'R20*' -ErrorAction SilentlyContinue |
                ForEach-Object { Join-Path $_.FullName 'bin\matlab.exe' }
        }
    }
    $c = Get-Command matlab.exe -ErrorAction SilentlyContinue
    if ($c) { $found += $c.Source }
    $found = $found | Where-Object { Test-Path $_ } | Select-Object -Unique
    if ($found) {
        $Matlab = $found | Sort-Object { Get-MatlabVersionKey $_ } -Descending | Select-Object -First 1
        if (@($found).Count -gt 1) {
            Write-Host 'MATLAB installations found:'
            $found | ForEach-Object { Write-Host "    $_" }
        }
    }
}
if (-not $Matlab -or -not (Test-Path $Matlab)) {
    throw 'MATLAB was not found. Run again with  -Matlab "C:\Program Files\MATLAB\R2026b\bin\matlab.exe"'
}
Write-Host "MATLAB:     $Matlab"
Write-Host "Repository: $root"

# --- icon
$ico = Join-Path $here 'powergrid.ico'
if (-not (Test-Path $ico)) { throw 'powergrid.ico not found next to this script.' }

# --- the shortcut (Desktop also when it is redirected to OneDrive)
$desktop = [Environment]::GetFolderPath('Desktop')
$lnkPath = Join-Path $desktop "$Name.lnk"
$ws = New-Object -ComObject WScript.Shell
$lnk = $ws.CreateShortcut($lnkPath)
$lnk.TargetPath = $Matlab
$lnk.Arguments = "-sd `"$root`" -r `"setup_powergrid; grid_gui`""
$lnk.WorkingDirectory = $root
$lnk.IconLocation = "$ico,0"
$lnk.Description = 'PowerGrid - Israel grid model (MATLAB grid_gui)'
$lnk.WindowStyle = 1
$lnk.Save()
Write-Host ""
Write-Host "Created: $lnkPath"
Write-Host "  opens MATLAB in $root and runs:  setup_powergrid; grid_gui"
