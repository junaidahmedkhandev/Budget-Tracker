# Tests the PSS parser in tool/memory_check.ps1 against dumpsys meminfo layouts. The fixtures follow
# the Android 7 and Android 14 formats; the real output is checked at Phase 1 stop point 2.
# Usage: powershell -ExecutionPolicy Bypass -File tool/test/memory_check_parser_test.ps1 (or pwsh)
$ErrorActionPreference = 'Stop'
# The PowerShell running this test: Windows PowerShell here, pwsh on the Linux CI runner.
$shell = (Get-Process -Id $PID).Path
$script = Join-Path (Split-Path -Parent $PSScriptRoot) 'memory_check.ps1'
$fixtures = Join-Path $PSScriptRoot 'fixtures'
$cases = @{ 'meminfo_api24.txt' = '87654'; 'meminfo_api34.txt' = '123456' }
$failed = 0
foreach ($name in $cases.Keys) {
  $got = (& $shell -NoProfile -ExecutionPolicy Bypass -File $script -SampleFile (Join-Path $fixtures $name)) -join ''
  if ($got -ne $cases[$name]) { Write-Output "not ok - $name gave '$got', expected $($cases[$name])"; $failed++ }
}
$empty = Join-Path ([IO.Path]::GetTempPath()) 'kitaab_meminfo_empty.txt'
Set-Content -Path $empty -Value 'No process found for: com.example.kitaab.dev'
& $shell -NoProfile -ExecutionPolicy Bypass -File $script -SampleFile $empty | Out-Null
if ($LASTEXITCODE -ne 1) { Write-Output 'not ok - a missing process must exit 1'; $failed++ }
Remove-Item $empty
Write-Output "memory_check_parser_test: $(3 - $failed) passed, $failed failed"
if ($failed -gt 0) { exit 1 }
