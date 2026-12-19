# Tests the meminfo parsers in tool/memory_check.ps1. The Android 7 and Android 14 fixtures follow the
# documented formats; meminfo_api33.txt is real output from the development phone (Android 13, the
# release build on Home at 720x1600, stop point 2).
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tool/test/memory_check_parser_test.ps1 (or pwsh)
$ErrorActionPreference = 'Stop'
# The PowerShell running this test: Windows PowerShell here, pwsh on the Linux CI runner.
$shell = (Get-Process -Id $PID).Path
$script = Join-Path (Split-Path -Parent $PSScriptRoot) 'memory_check.ps1'
$fixtures = Join-Path $PSScriptRoot 'fixtures'
$cases = @{ 'meminfo_api24.txt' = '87654'; 'meminfo_api34.txt' = '123456'; 'meminfo_api33.txt' = '89361' }
$passed = 0
$failed = 0
foreach ($name in $cases.Keys) {
  $got = (& $shell -NoProfile -ExecutionPolicy Bypass -File $script -SampleFile (Join-Path $fixtures $name)) -join ''
  if ($got -eq $cases[$name]) { $passed++ } else { Write-Output "not ok - $name gave '$got', expected $($cases[$name])"; $failed++ }
}

# The App Summary's PSS column and the table's Dalvik Heap row, from the real Android 13 output.
$expected = 'Java Heap=1948;Native Heap=18100;Code=20672;Stack=672;Graphics=25208;Private Other=13340;' +
  'System=9421;Dalvik Heap=1324'
$got = (& $shell -NoProfile -ExecutionPolicy Bypass -File $script -SampleFile (Join-Path $fixtures 'meminfo_api33.txt') -Breakdown) -join ''
if ($got -eq $expected) { $passed++ } else { Write-Output "not ok - breakdown gave '$got', expected '$expected'"; $failed++ }

# The screen check before measuring: Home, onboarding, or neither (nothing readable, risk R8). The
# fixtures follow `uiautomator dump`'s format, with Flutter's semantics identifiers as resource-ids.
$screens = @{ 'window_home.xml' = 'home'; 'window_onboarding.xml' = 'onboarding'; 'window_unreadable.xml' = 'unknown' }
foreach ($name in $screens.Keys) {
  $got = (& $shell -NoProfile -ExecutionPolicy Bypass -File $script -ScreenFile (Join-Path $fixtures $name)) -join ''
  if ($got -eq $screens[$name]) { $passed++ } else { Write-Output "not ok - $name gave '$got', expected $($screens[$name])"; $failed++ }
}

$empty = Join-Path ([IO.Path]::GetTempPath()) 'kitaab_meminfo_empty.txt'
Set-Content -Path $empty -Value 'No process found for: com.example.kitaab.dev'
& $shell -NoProfile -ExecutionPolicy Bypass -File $script -SampleFile $empty | Out-Null
if ($LASTEXITCODE -eq 1) { $passed++ } else { Write-Output 'not ok - a missing process must exit 1'; $failed++ }
Remove-Item $empty
Write-Output "memory_check_parser_test: $passed passed, $failed failed"
if ($failed -gt 0) { exit 1 }
