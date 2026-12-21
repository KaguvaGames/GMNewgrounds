# Builds the demo with Igor (a copy of the project) and runs its self-test on this Windows machine. The pretend gateway
# must be listening (node tools\run_tests.mjs -- powershell ... runs both).
#   powershell -ExecutionPolicy Bypass -File tools\windows\run_windows.ps1 [-Work <build folder>] [-Gateway http://127.0.0.1:18950/gateway_v3.php] [-Demo]
param([string]$Work = "$env:TEMP\GMNewgrounds\win", [string]$Gateway = 'http://127.0.0.1:18950/gateway_v3.php', [int]$Seconds = 400, [switch]$Demo, [switch]$NoBuild)
$ErrorActionPreference = 'Continue'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$rtRoot = 'C:\ProgramData\GameMakerStudio2\Cache\runtimes'
$rt = (Get-ChildItem $rtRoot -Directory -Filter 'runtime-*' | Sort-Object { [version]($_.Name -replace 'runtime-', '') } -Descending | Select-Object -First 1).FullName
$bin = "$Work\bin"
if (-not $NoBuild) {
    $igor = Join-Path $rt 'bin\igor\windows\x64\Igor.exe'
    $uf = Get-ChildItem "$env:APPDATA\GameMakerStudio2" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'licence.plist') } | Select-Object -First 1
    Remove-Item -Recurse -Force "$Work\cache", "$Work\temp", $bin, "$Work\game.zip", "$Work\project" -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $Work, $bin | Out-Null
    robocopy "$repo\source\GMNewgrounds_gml" "$Work\project" /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
    Push-Location $Work
    $p = Start-Process $igor -ArgumentList '-j=4', "--project=$Work\project\GMNewgrounds.yyp", "--rp=$rt", "--uf=$($uf.FullName)", "--cache=$Work\cache", "--temp=$Work\temp", "--of=$bin\game.win", "--tf=$Work\game.zip", '-r=VM', '--', 'windows', 'PackageZip' -RedirectStandardOutput "$Work\igor.log" -RedirectStandardError "$Work\igor_err.log" -PassThru -NoNewWindow
    if (-not $p.WaitForExit(1200 * 1000)) { Stop-Process -Id $p.Id -Force; 'IGOR TIMEOUT' }
    Pop-Location
    if (-not (Test-Path "$Work\game.zip")) { 'COMPILE FAILED'; Select-String -Path "$Work\igor.log" -Pattern 'error' | Select-Object -First 30 | ForEach-Object { $_.Line }; Get-Content "$Work\igor.log" -Tail 25; exit 1 }
    'build ok'
    Expand-Archive "$Work\game.zip" -DestinationPath $bin -Force
}
$runner = Join-Path $rt 'windows\x64\Runner.exe'
$env:NEWGROUNDS_TEST_GATEWAY = $Gateway
if (-not $Demo) { $env:NEWGROUNDS_AUTOTEST = '1' }
$g = Start-Process -FilePath $runner -ArgumentList "-game `"$bin\data.win`" -debugoutput `"$Work\runner.log`"" -WorkingDirectory $bin -PassThru
if (-not $g.WaitForExit($Seconds * 1000)) { Stop-Process -Id $g.Id -Force; 'GAME TIMEOUT' }
"game exit code: $($g.ExitCode)"
Select-String -Path "$Work\runner.log" -Pattern 'ERROR|exception|GMNewgrounds\] (a callback|reading)' | Select-Object -First 30 | ForEach-Object { $_.Line }
