# Luau CLI with VISE's actual world_helpers library and a local, synthetic game.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$LuauTools,
    [Parameter(Mandatory)][string]$ViseRoot
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$scriptPath = Join-Path $root 'scripts\NightFeverVI.luau'
$clipPath = Join-Path $root 'scripts\lib\nfvi_bite.luau'
$def = Get-Content (Join-Path $ViseRoot 'sdk\luau\vise.d.luau') -Raw
$catalog = (Get-Content (Join-Path $ViseRoot 'profiles\natives.1.0.2.1.json') -Raw | ConvertFrom-Json).natives.name
$main = Get-Content $scriptPath -Raw
$names = [regex]::Matches($main,'call\("([A-Z]+::[A-Z_0-9]+)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
foreach ($name in $names) {
    if (!$def.Contains('"'+$name+'"')) { throw "Missing SDK name $name" }
    if (!$name.StartsWith("VISE::") -and $name -notin $catalog) { throw "Missing game native $name" }
}
Write-Host "Verified $($names.Count) direct native names against the installed VISE SDK and map."
& (Join-Path $LuauTools 'luau-compile.exe') --null $scriptPath $clipPath
if ($LASTEXITCODE) { throw 'Compilation failed' }
$dir = Join-Path ([IO.Path]::GetTempPath()) "nfvi-test-$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($dir)
$lint = Join-Path $dir 'standalone.luau'
$runner = Join-Path $dir 'simulate.luau'
[IO.File]::WriteAllText($lint,"local vise: any = {}" + [Environment]::NewLine + $main)
# Use the classic Luau solver for this 4 KLOC single-file VISE script.
# The new solver exceeds its type inference budget on the merged script.
& (Join-Path $LuauTools 'luau-analyze.exe') --solver=old $lint $clipPath
if ($LASTEXITCODE) { throw 'Luau lint failed' }
$code = @(
    (Get-Content (Join-Path $PSScriptRoot 'mock.luau') -Raw)
    'local function loadWorld()'
    (Get-Content (Join-Path $ViseRoot 'scripts\lib\world_helpers.luau') -Raw)
    'end'
    'local function loadBite()'
    (Get-Content $clipPath -Raw)
    'end'
    'local function require(name) if name=="world_helpers" then return loadWorld() end assert(name=="nfvi_bite") return loadBite() end'
    'local function loadSession()'
    $main
)
$runtime = ($code -join [Environment]::NewLine) + [Environment]::NewLine
$fresh = Get-Content (Join-Path $PSScriptRoot 'first-bite.luau') -Raw
foreach ($pad in @('false','true')) {
    foreach ($frameMs in @(16,33,67,100)) {
        [IO.File]::WriteAllText($runner,$runtime + "local coldPad,coldStep=$pad,$frameMs" + [Environment]::NewLine + $fresh + "`nend`nloadSession()")
        & (Join-Path $LuauTools 'luau.exe') $runner
        if ($LASTEXITCODE) { throw "First bite failed. Check $runner" }
    }
}
[IO.File]::WriteAllText($runner,$runtime + (Get-Content (Join-Path $PSScriptRoot 'scenarios.luau') -Raw) + "`nend`nloadSession()")
& (Join-Path $LuauTools 'luau.exe') $runner
if ($LASTEXITCODE) { throw "Simulation failed. Check $runner" }
Remove-Item -LiteralPath $lint,$runner
Remove-Item -LiteralPath $dir
