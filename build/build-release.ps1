# Builds dist/Gallop-<version>-oe11.zip: the 11.x source (no r-code), docs, examples and build/make-cert-store.sh.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$ver  = ((Select-String -Path "$root\src\Gallop\Version.cls" -Pattern 'initial\s+"([^"]+)"').Matches[0].Groups[1].Value)
$dist = Join-Path $root 'dist'
if (Test-Path $dist) { Remove-Item -Recurse -Force $dist }
New-Item -ItemType Directory $dist | Out-Null
$stage = Join-Path $dist "Gallop-$ver-oe11"
New-Item -ItemType Directory $stage | Out-Null
foreach ($f in 'README.md', 'LICENSE', 'CHANGELOG.md') { if (Test-Path "$root\$f") { Copy-Item "$root\$f" $stage } }
Copy-Item -Recurse "$root\docs" "$stage\docs"
Copy-Item -Recurse "$root\examples" "$stage\examples"
Copy-Item -Recurse "$root\src" "$stage\src"
# the docs and UntrustedCertificateError tell users to run this one
New-Item -ItemType Directory "$stage\build" | Out-Null
Copy-Item "$root\build\make-cert-store.sh" "$stage\build"
Compress-Archive -Path $stage -DestinationPath (Join-Path $dist "Gallop-$ver-oe11.zip")
Remove-Item -Recurse -Force $stage
Write-Host "Built Gallop-$ver-oe11.zip (source only)"
