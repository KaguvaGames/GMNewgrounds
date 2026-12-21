# Builds the demo for HTML5 with Igor (a copy of the project) and runs the self-test in headless Edge against the pretend
# gateway, twice: a plain start, and a page that brings a signed-in session (?ngio_session_id=, as on newgrounds.com).
# The game page and the gateway are on different origins (127.0.0.1 and localhost), so the browser's CORS rules apply.
#   powershell -ExecutionPolicy Bypass -File tools\web\run_web.ps1 [-Work <build folder>] [-Port 18951] [-NoBuild]
param([string]$Work = "$env:TEMP\GMNewgrounds\web", [int]$Port = 18951, [switch]$NoBuild, [switch]$BuildOnly)
$ErrorActionPreference = 'Continue'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$site = "$Work\site"
if (-not $NoBuild) {
  for ($attempt = 1; $attempt -le 3; $attempt++) {
    $rtRoot = 'C:\ProgramData\GameMakerStudio2\Cache\runtimes'
    $rt = (Get-ChildItem $rtRoot -Directory -Filter 'runtime-*' | Sort-Object { [version]($_.Name -replace 'runtime-', '') } -Descending | Select-Object -First 1).FullName
    $igor = Join-Path $rt 'bin\igor\windows\x64\Igor.exe'
    $uf = Get-ChildItem "$env:APPDATA\GameMakerStudio2" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'licence.plist') } | Select-Object -First 1
    Remove-Item -Recurse -Force "$Work\cache", "$Work\temp", "$Work\build", "$Work\project", $site -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force "$Work\build" | Out-Null   # Igor zips the whole folder the zip goes to
    robocopy "$repo\source\GMNewgrounds_gml" "$Work\project" /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
    Push-Location $Work
    $p = Start-Process $igor -ArgumentList '-j=4', "--project=$Work\project\GMNewgrounds.yyp", "--rp=$rt", "--uf=$($uf.FullName)", "--cache=$Work\cache", "--temp=$Work\temp", "--of=$Work\build\web.zip", "--tf=$Work\build\web.zip", '-r=VM', '--', 'HTML5', 'zip' -RedirectStandardOutput "$Work\igor.log" -RedirectStandardError "$Work\igor_err.log" -PassThru -NoNewWindow
    if (-not $p.WaitForExit(1200 * 1000)) { Stop-Process -Id $p.Id -Force; 'IGOR TIMEOUT' }
    Pop-Location
    if (-not (Test-Path "$Work\build\web.zip")) { 'HTML5 COMPILE FAILED'; Select-String -Path "$Work\igor.log" -Pattern 'error' | Select-Object -First 30 | ForEach-Object { $_.Line }; Get-Content "$Work\igor.log" -Tail 25; exit 1 }
    Expand-Archive "$Work\build\web.zip" -DestinationPath $site -Force
    # the HTML5 export of runtime 2024.14.4 sometimes writes a runner function without its ( ): see docs/HANDOFF.md
    $js = Get-ChildItem $site -Recurse -Filter 'GMNewgrounds.js' | Where-Object { $_.DirectoryName -like '*html5game' } | Select-Object -First 1
    $check = & node -e "try{new Function(require('fs').readFileSync(process.argv[1],'utf8'));console.log('ok')}catch(e){console.log('BROKEN '+e.message)}" $js.FullName
    if ($check -eq 'ok') { 'html5 build ok'; break }
    "HTML5 BROKEN SCRIPT, build $attempt ($check)"; Select-String -Path $js.FullName -Pattern 'function _[A-Za-z0-9]+\{\}' -AllMatches | ForEach-Object { $_.Matches.Value } | Select-Object -First 3
    if ($attempt -eq 3) { exit 2 }
  }
  if ($BuildOnly) { exit 0 }
}
$index = Get-ChildItem $site -Recurse -Filter index.html | Select-Object -First 1
$root = $index.DirectoryName
$gw = [uri]::EscapeDataString("http://localhost:$Port/gateway_v3.php")
$bad = 0
foreach ($run in @(@{ name = 'plain'; extra = @() }, @{ name = 'page_session'; extra = @('--session') })) {
    "==== HTML5: $($run.name)"
    $prof = "$Work\profile_$($run.name)"
    Remove-Item -Force "$Work\edge_$($run.name).txt" -ErrorAction SilentlyContinue   # an old log would look like a new page error
    $args = @("$repo\tools\run_tests.mjs", '--port', $Port, '--site', $root, '--timeout', 600, '--cleanup', $prof, '--stop-on-errors-in', "$Work\edge_$($run.name).txt", '--log', "$Work\$($run.name).log") + $run.extra +
        @('--', 'node', "$repo\tools\web\edge.mjs", "http://127.0.0.1:$Port/site/index.html?autotest=1&gateway=$gw", $prof, "$Work\edge_$($run.name).txt")
    & node @args
    if ($LASTEXITCODE -ne 0) { $bad++ }
    Select-String -Path "$Work\edge_$($run.name).txt" -Pattern 'Uncaught|ERROR:CONSOLE|exception' -ErrorAction SilentlyContinue | Select-Object -First 20 | ForEach-Object { $_.Line }
}
if ($bad) { 'WEB=FAIL'; exit 1 } else { 'WEB=PASS' }
