<#
.SYNOPSIS
  Regenerates the golden images in a local Linux container (PLAN 17.1).

.DESCRIPTION
  Goldens are made and compared on Linux only. This builds tool/goldens/Dockerfile (Ubuntu and
  Flutter 3.50.1, both pinned) and runs `flutter test --tags golden --update-goldens` on the repo
  mounted into it. The usual way is the "Update goldens" workflow on GitHub; this script does the same
  locally once Docker Desktop is installed. Review the changed images before committing them.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tool/update_goldens.ps1
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tool/update_goldens.ps1 -Name 'AmountText'   # only tests whose name contains this
#>
[CmdletBinding()]
param([string]$Name)

$ErrorActionPreference = 'Stop'
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'Docker is not installed or not on PATH.' }

$mobile = Split-Path -Parent $PSScriptRoot
$repo = Split-Path -Parent $mobile
$image = 'kitaab-goldens:3.50.1'

& docker build -t $image -f (Join-Path $PSScriptRoot 'goldens/Dockerfile') (Join-Path $PSScriptRoot 'goldens')
if ($LASTEXITCODE -ne 0) { throw 'docker build failed.' }

$testArgs = @('test', '--tags', 'golden', '--update-goldens')
if ($Name) { $testArgs += @('--plain-name', $Name) }
# A named volume keeps the Linux pub cache between runs; the repo is mounted read-write.
& docker run --rm -v "${repo}:/work" -v kitaab-pub-cache:/root/.pub-cache $image `
  bash -c "flutter pub get && flutter $($testArgs -join ' ')"
if ($LASTEXITCODE -ne 0) { throw 'Updating the goldens failed.' }
Write-Output 'Goldens updated. Review them with: git status mobile/test/goldens'
