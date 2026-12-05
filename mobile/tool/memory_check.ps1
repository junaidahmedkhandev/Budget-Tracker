<#
.SYNOPSIS
  Measures the app's memory on a phone or emulator against the PLAN 3.4 budget (ADR-0026).

.DESCRIPTION
  1. Builds and installs the profile APK of the flavor.
  2. Cold start: launches the app and samples its total PSS (adb shell dumpsys meminfo) for 10 s on
     Home.
  3. Scenario: runs integration_test/memory_scenario_test.dart with flutter drive --profile and samples
     the PSS every second while it runs. The test checks peak RSS inside the app.
  4. Writes build/memory/<device>-<date>.md and exits 1 if a budget is exceeded or the test fails.

  The Dart heap budget (40 MB) is read by hand in DevTools (Memory view) during the same scenario.

.EXAMPLE
  ./tool/memory_check.ps1 -Device emulator-5554
.EXAMPLE
  ./tool/memory_check.ps1 -SampleFile tool/test/fixtures/meminfo_api24.txt   # parser check only
#>
[CmdletBinding()]
param(
  [string]$Device,
  [ValidateSet('dev', 'staging', 'prod')]
  [string]$Flavor = 'dev',
  # The application ID: android/app/build.gradle.kts (baseApplicationId plus the flavor suffix).
  [string]$AppId,
  [int]$HomePssBudgetMb = 110,
  [int]$PeakPssBudgetMb = 150,
  [string]$SampleFile
)

$ErrorActionPreference = 'Stop'

# Returns the total PSS in KB from `dumpsys meminfo <package>` output, or $null.
# Android 10+ prints "TOTAL PSS:  98765"; Android 7-9 print "TOTAL:  98765" in the App Summary and a
# "TOTAL  98765 ..." row in the table.
function Get-TotalPssKb([string]$Text) {
  foreach ($pattern in @('TOTAL PSS:\s+(\d+)', '(?m)^\s*TOTAL:\s+(\d+)', '(?m)^\s*TOTAL\s+(\d+)')) {
    $match = [regex]::Match($Text, $pattern)
    if ($match.Success) { return [int]$match.Groups[1].Value }
  }
  return $null
}

if ($SampleFile) {
  $kb = Get-TotalPssKb (Get-Content -Raw -LiteralPath $SampleFile)
  if ($null -eq $kb) { Write-Output 'no TOTAL PSS found'; exit 1 }
  Write-Output $kb
  exit 0
}

if (-not $Device) { throw 'Pass -Device <serial> (see: adb devices).' }
if (-not $AppId) { $AppId = if ($Flavor -eq 'prod') { 'com.example.kitaab' } else { "com.example.kitaab.$Flavor" } }
foreach ($tool in @('adb', 'flutter')) {
  if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool is not on PATH." }
}

$mobile = Split-Path -Parent $PSScriptRoot
Push-Location $mobile
try {
  function Invoke-Adb { & adb -s $Device @args }
  function Get-PssMb {
    $kb = Get-TotalPssKb ((Invoke-Adb shell dumpsys meminfo $AppId) -join "`n")
    if ($null -eq $kb) { return $null }
    return [math]::Round($kb / 1024, 1)
  }

  $model = (Invoke-Adb shell getprop ro.product.model).Trim()
  $sdk = (Invoke-Adb shell getprop ro.build.version.sdk).Trim()
  $abi = (Invoke-Adb shell getprop ro.product.cpu.abi).Trim()
  $memTotal = ((Invoke-Adb shell cat /proc/meminfo) | Select-String 'MemTotal').ToString().Trim()
  Write-Output "Device: $model, API $sdk, $abi, $memTotal"

  Write-Output 'Building and installing the profile APK...'
  & flutter build apk --profile --flavor $Flavor "--dart-define-from-file=config/$Flavor.json"
  if ($LASTEXITCODE -ne 0) { throw 'flutter build apk failed.' }
  Invoke-Adb install -r "build/app/outputs/flutter-apk/app-$Flavor-profile.apk" | Out-Null

  Write-Output 'Cold start on Home...'
  Invoke-Adb shell am force-stop $AppId | Out-Null
  Invoke-Adb shell monkey -p $AppId -c android.intent.category.LAUNCHER 1 | Out-Null
  Start-Sleep -Seconds 5
  $homeSamples = @()
  for ($i = 0; $i -lt 5; $i++) {
    $pss = Get-PssMb
    if ($null -ne $pss) { $homeSamples += $pss }
    Start-Sleep -Seconds 1
  }
  if ($homeSamples.Count -eq 0) { throw "The app $AppId isn't running; check the app ID and the launch." }
  $homePss = ($homeSamples | Measure-Object -Maximum).Maximum
  Invoke-Adb shell am force-stop $AppId | Out-Null

  Write-Output 'Memory scenario (flutter drive --profile)...'
  New-Item -ItemType Directory -Force -Path 'build/memory' | Out-Null
  $log = Join-Path (Resolve-Path 'build/memory') 'drive.log'
  $responseFile = 'build/integration_response_data.json'
  if (Test-Path $responseFile) { Remove-Item $responseFile }
  $driveArgs = @('drive', '--profile', '--flavor', $Flavor, "--dart-define-from-file=config/$Flavor.json",
    '--driver=test_driver/integration_test.dart', '--target=integration_test/memory_scenario_test.dart',
    '-d', $Device)
  $flutterCmd = (Get-Command flutter).Source
  $drive = Start-Process -FilePath $flutterCmd -ArgumentList $driveArgs -NoNewWindow -PassThru `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  # Windows PowerShell 5.1 reports a null ExitCode for a -PassThru process unless its handle is
  # read while it runs; without this a passing scenario counted as failed (stop point 2).
  $null = $drive.Handle
  $scenarioSamples = @()
  while (-not $drive.HasExited) {
    $pss = Get-PssMb
    if ($null -ne $pss) { $scenarioSamples += $pss }
    Start-Sleep -Seconds 1
  }
  $drive.WaitForExit()
  $driveOk = $drive.ExitCode -eq 0
  $peakPss = if ($scenarioSamples.Count -gt 0) { ($scenarioSamples | Measure-Object -Maximum).Maximum } else { $null }
  $report = if (Test-Path $responseFile) { Get-Content -Raw $responseFile | ConvertFrom-Json } else { $null }

  $failures = @()
  if ($homePss -gt $HomePssBudgetMb) { $failures += "Home PSS $homePss MB > $HomePssBudgetMb MB" }
  if ($null -eq $peakPss) { $failures += 'no PSS samples during the scenario' }
  elseif ($peakPss -gt $PeakPssBudgetMb) { $failures += "peak PSS $peakPss MB > $PeakPssBudgetMb MB" }
  if (-not $driveOk) { $failures += "memory scenario test failed (see $log)" }

  $date = Get-Date -Format 'yyyy-MM-dd-HHmm'
  $safeDevice = $Device -replace '[^A-Za-z0-9._-]', '_'
  $out = "build/memory/$safeDevice-$date.md"
  $lines = @(
    "# Memory check: $model (API $sdk, $abi)", '',
    "- Date: $date; flavor $Flavor; app $AppId", "- $memTotal", '',
    '| Measure | Result | Budget (PLAN 3.4) |', '|---|---|---|',
    "| Total PSS on Home after a cold start | $homePss MB | $HomePssBudgetMb MB |",
    "| Peak total PSS during the scenario | $peakPss MB | $PeakPssBudgetMb MB |"
  )
  if ($report) {
    # The driver writes the test's reportData itself, not wrapped in "data".
    $data = $report
    $lines += "| Peak RSS inside the app | $($data.maxRssMb) MB | $($data.budgetMaxRssMb) MB |"
    $lines += "| Image cache limit | $($data.imageCacheMb) MB | 24 MB, or 12 MB on a low-RAM phone |"
    $lines += '', '## RSS by step (MB)', ''
    foreach ($step in $data.rssMbByStep.PSObject.Properties) { $lines += "- $($step.Name): $($step.Value)" }
  }
  $lines += '', '## Result', ''
  $lines += if ($failures.Count -eq 0) { 'Within budget.' } else { $failures | ForEach-Object { "- FAIL: $_" } }
  $lines | Set-Content -Encoding utf8 -Path $out
  Write-Output (Get-Content -Raw $out)

  if ($failures.Count -gt 0) { exit 1 }
}
finally {
  Pop-Location
}
