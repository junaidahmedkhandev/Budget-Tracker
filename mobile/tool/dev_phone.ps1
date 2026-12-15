<#
.SYNOPSIS
  Connects the development phone to the API running on this PC (2C plan, section 4).

.DESCRIPTION
  The dev build calls http://localhost:8080 (config/dev.json). Over USB, `adb reverse` makes the phone's
  localhost:8080 this PC's port 8080 (the API from docker compose) and localhost:8025 Mailpit's web page,
  where the emails' links can be opened on the phone. The reverse is lost when the phone is unplugged or
  adb restarts: run this again after each reconnect.

  Then it checks, in order, that the API answers on this PC and through the phone
  (GET /health/ready, with the phone's curl, or toybox nc where there's no curl). It exits 1 if either
  doesn't answer.

  Start the API first: docker compose -f infra/docker-compose.yml --profile api up -d --build

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tool/dev_phone.ps1
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tool/dev_phone.ps1 -Device 88594fbf
#>
[CmdletBinding()]
param(
  # The phone's serial (adb devices). May be left out when one phone is connected.
  [string]$Device,
  [int]$ApiPort = 8080,
  [int]$MailpitPort = 8025
)

$ErrorActionPreference = 'Stop'

# adb from PATH, else from the Android SDK (ANDROID_HOME, then Android Studio's default place).
function Find-Adb {
  $onPath = Get-Command adb -ErrorAction SilentlyContinue
  if ($onPath) { return $onPath.Source }
  foreach ($sdk in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android\Sdk'))) {
    if (-not $sdk) { continue }
    $candidate = Join-Path $sdk 'platform-tools\adb.exe'
    if (Test-Path -LiteralPath $candidate) { return $candidate }
  }
  throw 'adb was not found: add the SDK platform-tools folder to PATH, or set ANDROID_HOME.'
}

$adb = Find-Adb

if (-not $Device) {
  $attached = @(& $adb devices | Select-Object -Skip 1 | Where-Object { $_ -match '^(\S+)\s+device$' } |
      ForEach-Object { ($_ -split '\s+')[0] })
  if ($attached.Count -ne 1) {
    throw "Connect exactly one phone, or pass -Device <serial>. Found $($attached.Count) (see: adb devices)."
  }
  $Device = $attached[0]
}

function Invoke-Adb { & $adb -s $Device @args }

foreach ($port in @($ApiPort, $MailpitPort)) {
  Invoke-Adb reverse "tcp:$port" "tcp:$port" | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "adb reverse tcp:$port failed (is USB debugging allowed for this PC?)." }
}
Write-Output "Phone $Device`: localhost:$ApiPort is the API and localhost:$MailpitPort is Mailpit, on this PC."

$failed = $false

# 1. On this PC.
try {
  $local = Invoke-WebRequest -UseBasicParsing -TimeoutSec 10 -Uri "http://127.0.0.1:$ApiPort/health/ready"
  Write-Output "API on this PC: $($local.StatusCode) $($local.Content)"
} catch {
  Write-Output "API on this PC: no answer on port $ApiPort. Start it with: docker compose -f infra/docker-compose.yml --profile api up -d --build"
  $failed = $true
}

# 2. Through the phone. The command runs in the phone's shell; its output is the HTTP status line.
$hasCurl = ((Invoke-Adb shell 'command -v curl || true') -join '').Trim()
$probe = if ($hasCurl) {
  "curl -s -o /dev/null -w 'HTTP %{http_code}' --max-time 10 http://localhost:$ApiPort/health/ready"
} else {
  "printf 'GET /health/ready HTTP/1.0\r\nHost: localhost\r\n\r\n' | toybox nc -w 10 localhost $ApiPort | head -n 1"
}
$answer = ((Invoke-Adb shell $probe) -join ' ').Trim()
if ($answer -match 'HTTP(/1\.[01])? 200') {
  Write-Output "API through the phone: $answer"
} else {
  Write-Output "API through the phone: no answer ($answer). Check the reverse with: adb -s $Device reverse --list"
  $failed = $true
}

if ($failed) { exit 1 }
Write-Output 'Ready: flutter run --flavor dev --dart-define-from-file=config/dev.json'
