<#
.SYNOPSIS
  Measures the app's memory on a phone against the PLAN 3.4 budget (ADR-0027). All sizes are MiB
  (1 MiB = 1024 KiB; dumpsys meminfo reports KiB).

.DESCRIPTION
  1. Builds the release APK of the flavor, installs it and compiles it with
     `cmd package compile -m speed-profile`, as an install from Play would be.
     `adb install -r` keeps the app's data, so an install that finished onboarding opens on Home. The
     script checks that once before measuring: it starts the app and reads the screen with
     `uiautomator dump` (no taps), looking for the Home tab's semantics identifier `nav.home` (Android's
     resource-id). If it sees onboarding (`onboarding.step`) or can't tell, it stops and says to finish
     onboarding once on the phone. `flutter drive` uninstalls the app after the scenario, so each run
     needs that once.
  2. Home: cold starts with `am start -W`, then total PSS from `dumpsys meminfo` 8 s later. One start is
     discarded, then the median of three counts. Measured first at the phone's own screen size (recorded
     for information) and then at the test size, 720x1600 by default (judged against the budget).
  3. Scenario, at the test size: integration_test/memory_scenario_test.dart with
     `flutter drive --profile` and test_driver/memory_driver.dart. Total PSS is sampled every second;
     the test reports its peak RSS, and the driver the Dart heap peak (VM service). The PSS and RSS
     numbers are a regression alarm, not a user-facing budget (ADR-0027).
  4. Writes build/memory/<device>-<date>.md and exits 1 if the Home budget, the Dart heap budget or an
     alarm is exceeded, or the scenario test fails.

  The screen size and density are always reset, also when a step fails. On MIUI, adb may change them
  only with "USB debugging (Security settings)" on in Developer options, followed by `adb kill-server`.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tool/memory_check.ps1 -Device 88594fbf
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tool/memory_check.ps1 -SampleFile tool/test/fixtures/meminfo_api24.txt   # parser check only
#>
[CmdletBinding()]
param(
  [string]$Device,
  [ValidateSet('dev', 'staging', 'prod')]
  [string]$Flavor = 'dev',
  # The application ID: android/app/build.gradle.kts (baseApplicationId plus the flavor suffix).
  [string]$AppId,
  [int]$HomeBudgetMiB = 110,
  [int]$ScenarioPssAlarmMiB = 210,
  [int]$ScenarioRssAlarmMiB = 265,
  [int]$DartHeapBudgetMiB = 40,
  # Width x height in pixels, and the density that keeps the layout at about 393 dp wide.
  [string]$TestSize = '720x1600',
  [int]$TestDensity = 293,
  [string]$SampleFile,
  # With -SampleFile: print the breakdown (KiB) instead of the total, for the parser test.
  [switch]$Breakdown,
  # A `uiautomator dump` file: print what it shows (home, onboarding or unknown), for the parser test.
  [string]$ScreenFile
)

$ErrorActionPreference = 'Stop'

# Returns the total PSS in KiB from `dumpsys meminfo <package>` output, or $null.
# Android 10+ prints "TOTAL PSS:  98765"; Android 7-9 print "TOTAL:  98765" in the App Summary and a
# "TOTAL  98765 ..." row in the table.
function Get-TotalPssKb([string]$Text) {
  foreach ($pattern in @('TOTAL PSS:\s+(\d+)', '(?m)^\s*TOTAL:\s+(\d+)', '(?m)^\s*TOTAL\s+(\d+)')) {
    $match = [regex]::Match($Text, $pattern)
    if ($match.Success) { return [int]$match.Groups[1].Value }
  }
  return $null
}

# The App Summary's PSS column ("Native Heap:   24932   26028"), plus the table's Dalvik Heap row, in KiB.
function Get-BreakdownKb([string]$Text) {
  $parts = [ordered]@{}
  foreach ($label in @('Java Heap', 'Native Heap', 'Code', 'Stack', 'Graphics', 'Private Other', 'System')) {
    $match = [regex]::Match($Text, "(?m)^\s*$([regex]::Escape($label)):\s+(\d+)")
    $parts[$label] = if ($match.Success) { [int]$match.Groups[1].Value } else { $null }
  }
  $dalvik = [regex]::Match($Text, '(?m)^\s*Dalvik Heap\s+(\d+)')
  $parts['Dalvik Heap'] = if ($dalvik.Success) { [int]$dalvik.Groups[1].Value } else { $null }
  return $parts
}

function ConvertTo-MiB($Kb) { if ($null -eq $Kb) { return $null } return [math]::Round($Kb / 1024, 1) }

# What a `uiautomator dump` shows: 'home' (the Home tab's `nav.home`), 'onboarding' (`onboarding.step`) or
# 'unknown' (neither, or nothing readable: the app's semantics may be hidden, risk R8). Flutter gives a
# semantics identifier to Android as the node's resource-id.
function Get-ScreenState([string]$Xml) {
  if ($Xml -match 'resource-id="onboarding\.step"') { return 'onboarding' }
  if ($Xml -match 'resource-id="nav\.home"') { return 'home' }
  return 'unknown'
}

$onboardingMessage = "Onboarding is showing. Finish it once on the phone (choose 'No, thanks') and run the script again."

if ($ScreenFile) {
  Write-Output (Get-ScreenState (Get-Content -Raw -LiteralPath $ScreenFile))
  exit 0
}

if ($SampleFile) {
  $text = Get-Content -Raw -LiteralPath $SampleFile
  $kb = Get-TotalPssKb $text
  if ($null -eq $kb) { Write-Output 'no TOTAL PSS found'; exit 1 }
  if ($Breakdown) {
    $parts = Get-BreakdownKb $text
    Write-Output (($parts.Keys | ForEach-Object { "$_=$($parts[$_])" }) -join ';')
  } else { Write-Output $kb }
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
  function Get-MeminfoText { (Invoke-Adb shell dumpsys meminfo $AppId) -join "`n" }

  $model = (Invoke-Adb shell getprop ro.product.model).Trim()
  $sdk = (Invoke-Adb shell getprop ro.build.version.sdk).Trim()
  $abi = (Invoke-Adb shell getprop ro.product.cpu.abi).Trim()
  $memTotal = ((Invoke-Adb shell cat /proc/meminfo) | Select-String 'MemTotal').ToString().Trim()
  $physical = ((Invoke-Adb shell wm size) -join ' ') -replace '.*Physical size:\s*(\S+).*', '$1'
  Write-Output "Device: $model, API $sdk, $abi, $memTotal, screen $physical"

  Write-Output 'Building, installing and compiling the release APK...'
  & flutter build apk --release --flavor $Flavor "--dart-define-from-file=config/$Flavor.json"
  if ($LASTEXITCODE -ne 0) { throw 'flutter build apk --release failed.' }
  Invoke-Adb install -r "build/app/outputs/flutter-apk/app-$Flavor-release.apk" | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'adb install failed.' }
  Invoke-Adb shell cmd package compile -m speed-profile -f $AppId | Out-Null
  $component = ((Invoke-Adb shell cmd package resolve-activity --brief $AppId) | Select-Object -Last 1).Trim()

  # Home must be showing before anything is measured (no taps: the screen is only read).
  Invoke-Adb shell am force-stop $AppId | Out-Null
  Invoke-Adb shell am start -W -n $component | Out-Null
  Start-Sleep -Seconds 6
  $dumpPath = '/sdcard/kitaab_memory_check_window.xml'
  Invoke-Adb shell uiautomator dump $dumpPath | Out-Null
  $screen = Get-ScreenState ((Invoke-Adb exec-out cat $dumpPath) -join "`n")
  Invoke-Adb shell rm -f $dumpPath | Out-Null
  if ($screen -ne 'home') {
    Write-Output "Home isn't showing (the screen shows: $screen)."
    Write-Output $onboardingMessage
    exit 1
  }

  # One cold start: TotalTime from `am start -W`, then the meminfo text 8 s later.
  function Measure-ColdStart {
    Invoke-Adb shell am force-stop $AppId | Out-Null
    $start = (Invoke-Adb shell am start -W -n $component) -join "`n"
    $time = [regex]::Match($start, 'TotalTime:\s+(\d+)')
    Start-Sleep -Seconds 8
    $text = Get-MeminfoText
    return [pscustomobject]@{
      Ms = if ($time.Success) { [int]$time.Groups[1].Value } else { $null }
      Kb = Get-TotalPssKb $text
      Text = $text
    }
  }

  # One discarded start, then three; returns the median run and all totals.
  function Measure-Home([string]$Label) {
    Write-Output "Home ($Label)..." | Out-Host
    Measure-ColdStart | Out-Null
    $runs = @(1..3 | ForEach-Object { Measure-ColdStart })
    if (@($runs | Where-Object { $null -eq $_.Kb }).Count -gt 0) {
      throw "The app $AppId isn't running after a cold start ($component)."
    }
    $sorted = @($runs | Sort-Object Kb)
    return [pscustomobject]@{ Label = $Label; Median = $sorted[1]; Runs = $runs }
  }

  $homeNative = Measure-Home "release, $physical"
  $homeTest = $null
  $scenarioPeak = $null
  $driveOk = $false
  $responseFile = 'build/integration_response_data.json'
  $log = $null
  try {
    Invoke-Adb shell wm size $TestSize | Out-Null
    Invoke-Adb shell wm density $TestDensity | Out-Null
    if (-not ((Invoke-Adb shell wm size) -join ' ' -match "Override size:\s*$TestSize")) {
      throw "The screen size $TestSize wasn't applied (on MIUI: turn on 'USB debugging (Security settings)', then adb kill-server)."
    }
    $homeTest = Measure-Home "release, $TestSize"

    Write-Output "Memory scenario (flutter drive --profile, $TestSize)..."
    New-Item -ItemType Directory -Force -Path 'build/memory' | Out-Null
    $log = Join-Path (Resolve-Path 'build/memory') 'drive.log'
    if (Test-Path $responseFile) { Remove-Item $responseFile }
    $driveArgs = @('drive', '--profile', '--flavor', $Flavor, "--dart-define-from-file=config/$Flavor.json",
      '--driver=test_driver/memory_driver.dart', '--target=integration_test/memory_scenario_test.dart',
      '-d', $Device)
    $flutterCmd = (Get-Command flutter).Source
    $drive = Start-Process -FilePath $flutterCmd -ArgumentList $driveArgs -NoNewWindow -PassThru `
      -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    # Windows PowerShell 5.1 reports a null ExitCode for a -PassThru process unless its handle is
    # read while it runs; without this a passing scenario counted as failed (stop point 2).
    $null = $drive.Handle
    while (-not $drive.HasExited) {
      $text = Get-MeminfoText
      $kb = Get-TotalPssKb $text
      if ($null -ne $kb -and ($null -eq $scenarioPeak -or $kb -gt $scenarioPeak.Kb)) {
        $scenarioPeak = [pscustomobject]@{ Kb = $kb; Text = $text }
      }
      Start-Sleep -Seconds 1
    }
    $drive.WaitForExit()
    $driveOk = $drive.ExitCode -eq 0
  }
  finally {
    Invoke-Adb shell wm size reset | Out-Null
    Invoke-Adb shell wm density reset | Out-Null
    Write-Output "Screen reset: $((Invoke-Adb shell wm size) -join ' ')"
  }

  # The driver writes the test's reportData itself (not under "data"), plus "dartHeap".
  $data = if (Test-Path $responseFile) { Get-Content -Raw $responseFile | ConvertFrom-Json } else { $null }
  $homeMiB = ConvertTo-MiB $homeTest.Median.Kb
  $peakPssMiB = if ($scenarioPeak) { ConvertTo-MiB $scenarioPeak.Kb } else { $null }
  $peakRssMiB = if ($data) { $data.maxRssMb } else { $null }
  $dartHeapMiB = if ($data -and $data.dartHeap -and $data.dartHeap.samples -gt 0) {
    ConvertTo-MiB ($data.dartHeap.peakUsedBytes / 1024)
  } else { $null }

  $failures = @()
  if ($homeMiB -gt $HomeBudgetMiB) { $failures += "Home PSS $homeMiB MiB > $HomeBudgetMiB MiB" }
  if ($null -eq $peakPssMiB) { $failures += 'no PSS samples during the scenario' }
  elseif ($peakPssMiB -gt $ScenarioPssAlarmMiB) { $failures += "scenario peak PSS $peakPssMiB MiB > alarm $ScenarioPssAlarmMiB MiB" }
  if ($null -eq $peakRssMiB) { $failures += 'no peak RSS in the report' }
  elseif ($peakRssMiB -gt $ScenarioRssAlarmMiB) { $failures += "scenario peak RSS $peakRssMiB MiB > alarm $ScenarioRssAlarmMiB MiB" }
  if ($null -eq $dartHeapMiB) { $failures += 'no Dart heap samples in the report' }
  elseif ($dartHeapMiB -gt $DartHeapBudgetMiB) { $failures += "Dart heap peak $dartHeapMiB MiB > $DartHeapBudgetMiB MiB" }
  if (-not $driveOk) { $failures += "memory scenario test failed (see $log)" }

  function Format-Runs($Measure) {
    ($Measure.Runs | ForEach-Object { "$(ConvertTo-MiB $_.Kb) ($($_.Ms) ms)" }) -join ', '
  }
  $date = Get-Date -Format 'yyyy-MM-dd-HHmm'
  $safeDevice = $Device -replace '[^A-Za-z0-9._-]', '_'
  $out = "build/memory/$safeDevice-$date.md"
  $lines = @(
    "# Memory check: $model (API $sdk, $abi)", '',
    "- Date: $date; flavor $Flavor; app $AppId; screen $physical, test size $TestSize at $TestDensity dpi",
    "- $memTotal", '- Sizes in MiB (1 MiB = 1024 KiB). Budgets and alarms: ADR-0027, PLAN 3.4.', '',
    '| Measure | Result (MiB) | Budget or alarm (MiB) |', '|---|---|---|',
    "| Home, release after compile, $TestSize, total PSS (median of 3) | $homeMiB | budget 110 |",
    "| Home, release after compile, $physical (information) | $(ConvertTo-MiB $homeNative.Median.Kb) | - |",
    "| Scenario peak total PSS (profile, $TestSize) | $peakPssMiB | alarm $ScenarioPssAlarmMiB |",
    "| Scenario peak RSS inside the app | $peakRssMiB | alarm $ScenarioRssAlarmMiB |",
    "| Scenario peak Dart heap used (VM service) | $dartHeapMiB | budget $DartHeapBudgetMiB |"
  )
  if ($data) {
    $lines += "| Image cache limit | $($data.imageCacheMb) | 24, or 12 on a low-RAM phone |"
  }
  $lines += '', "Home runs, $TestSize`: $(Format-Runs $homeTest)", '',
    "Home runs, $physical`: $(Format-Runs $homeNative)", '',
    '## Breakdown (PSS, MiB)', '',
    '| Part | Home, test size | Home, phone screen | Scenario peak |', '|---|---|---|---|'
  $bTest = Get-BreakdownKb $homeTest.Median.Text
  $bNative = Get-BreakdownKb $homeNative.Median.Text
  $bPeak = if ($scenarioPeak) { Get-BreakdownKb $scenarioPeak.Text } else { $null }
  foreach ($part in $bTest.Keys) {
    $peakPart = if ($bPeak) { ConvertTo-MiB $bPeak[$part] } else { '' }
    $lines += "| $part | $(ConvertTo-MiB $bTest[$part]) | $(ConvertTo-MiB $bNative[$part]) | $peakPart |"
  }
  $lines += "| Total PSS | $homeMiB | $(ConvertTo-MiB $homeNative.Median.Kb) | $peakPssMiB |"
  if ($data) {
    $lines += '', '## Dart heap during the scenario (VM service, isolate group)', ''
    if ($data.dartHeap) {
      $lines += "- Peak used: $dartHeapMiB MiB; peak capacity: $(ConvertTo-MiB ($data.dartHeap.peakCapacityBytes / 1024)) MiB;" +
        " peak external: $(ConvertTo-MiB ($data.dartHeap.peakExternalBytes / 1024)) MiB; $($data.dartHeap.samples) samples"
    }
    $lines += '', '## RSS inside the app by step (MiB)', ''
    foreach ($step in $data.rssMbByStep.PSObject.Properties) { $lines += "- $($step.Name): $($step.Value)" }
  }
  $lines += '', '## Result', ''
  $lines += if ($failures.Count -eq 0) { 'Within the budget and the alarms.' } else { $failures | ForEach-Object { "- FAIL: $_" } }
  $lines | Set-Content -Encoding utf8 -Path $out
  Write-Output (Get-Content -Raw $out)

  if ($failures.Count -gt 0) { exit 1 }
}
finally {
  Pop-Location
}
