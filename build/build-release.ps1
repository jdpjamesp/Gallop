# Builds the release artifacts into dist/:  Gallop-<version>.pl (r-code of src/) and
# Gallop-<version>.zip (the .pl, README, LICENSE, CHANGELOG, docs, examples). Run from anywhere:  pwsh build/build-release.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dlc  = if ($env:DLC) { $env:DLC } else { 'C:\Progress\OpenEdge' }
$ver  = ((Select-String -Path "$root\src\Gallop\Version.cls" -Pattern 'initial\s+"([^"]+)"').Matches[0].Groups[1].Value)
$dist = Join-Path $root 'dist'
if (Test-Path $dist) { Remove-Item -Recurse -Force $dist }
New-Item -ItemType Directory $dist | Out-Null
$pl = Join-Path $dist "Gallop-$ver.pl"

# R-code is what a procedure library can serve to the compiler and runtime (a .pl cannot supply *source* for COMPILE or
# type resolution), so compile src/ (build/CompileAll.p) and put the r-code in the library. The r-code is for the OpenEdge
# release it was built with (12.8); the zip also carries the source for anyone on another release.
$rc = Join-Path $dist 'rcode'
New-Item -ItemType Directory $rc | Out-Null
Push-Location $root
try {
    & "$dlc\bin\_progres.exe" -b -T "$root\ablunit" -p build\CompileAll.p -param $rc -cpinternal utf-8 -cpstream utf-8
    if ($LASTEXITCODE) { throw 'compile failed' }
} finally { Pop-Location }
Push-Location $rc
try {
    $files = Get-ChildItem -Recurse -Filter *.r | ForEach-Object { (Resolve-Path -Relative $_.FullName).Substring(2).Replace('\', '/') }
    & "$dlc\bin\prolib.exe" $pl -create | Out-Null
    foreach ($f in $files) { & "$dlc\bin\prolib.exe" $pl -add $f | Out-Null; if ($LASTEXITCODE) { throw "prolib failed on $f" } }
} finally { Pop-Location }
Remove-Item -Recurse -Force $rc

$stage = Join-Path $dist "Gallop-$ver"
New-Item -ItemType Directory $stage | Out-Null
Copy-Item $pl $stage
foreach ($f in 'README.md', 'LICENSE', 'CHANGELOG.md') { if (Test-Path "$root\$f") { Copy-Item "$root\$f" $stage } }
Copy-Item -Recurse "$root\docs" "$stage\docs"
Copy-Item -Recurse "$root\examples" "$stage\examples"
Copy-Item -Recurse "$root\src" "$stage\src"
Compress-Archive -Path $stage -DestinationPath (Join-Path $dist "Gallop-$ver.zip")
Remove-Item -Recurse -Force $stage
Write-Host "Built $pl ($((Get-Item $pl).Length) bytes) and Gallop-$ver.zip"
