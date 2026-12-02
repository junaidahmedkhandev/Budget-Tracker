#!/usr/bin/env bash
# Checks what Google Play filters devices on, from the built APK (ADR-0026, PLAN §3.4):
#   - minSdk is exactly the expected value (24)
#   - no hardware feature is required, declared or implied, apart from the allowlist
#     (tool/allowed-required-features.txt)
#   - the permissions every build needs are present (INTERNET: the template adds it only to the
#     debug and profile manifests, so a release build could silently lose the network)
#
# Usage: tool/check_manifest_reach.sh [--min-sdk N] <app.apk>
#        tool/check_manifest_reach.sh [--min-sdk N] --badging <file>   (output of `aapt2 dump badging`)
# aapt2 is taken from $AAPT2, or the newest build-tools in $ANDROID_HOME / $ANDROID_SDK_ROOT.
# Exit code 0 = pass, 1 = check failed, 2 = usage or setup error.
set -euo pipefail

readonly REQUIRED_PERMISSIONS=(android.permission.INTERNET)

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
allowlist="$script_dir/allowed-required-features.txt"
min_sdk=24
badging_file=""
apk=""

usage() {
  echo "Usage: $0 [--min-sdk N] (<app.apk> | --badging <file>)" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --min-sdk) [[ $# -ge 2 ]] || usage; min_sdk="$2"; shift 2 ;;
    --badging) [[ $# -ge 2 ]] || usage; badging_file="$2"; shift 2 ;;
    -*) usage ;;
    *) [[ -z "$apk" ]] || usage; apk="$1"; shift ;;
  esac
done
[[ -n "$apk" || -n "$badging_file" ]] || usage
[[ -z "$apk" || -z "$badging_file" ]] || usage

if [[ -n "$badging_file" ]]; then
  badging="$(cat "$badging_file")"
else
  [[ -f "$apk" ]] || { echo "error: '$apk' not found" >&2; exit 2; }
  aapt2="${AAPT2:-}"
  if [[ -z "$aapt2" ]]; then
    sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
    [[ -n "$sdk" ]] || { echo "error: set AAPT2 or ANDROID_HOME" >&2; exit 2; }
    newest="$(ls -1 "$sdk/build-tools" 2>/dev/null | sort -V | tail -n 1)"
    aapt2="$sdk/build-tools/$newest/aapt2"
  fi
  [[ -x "$aapt2" ]] || { echo "error: aapt2 not found at '$aapt2'" >&2; exit 2; }
  badging="$("$aapt2" dump badging "$apk")"
fi

failures=0
fail() {
  echo "FAIL: $*" >&2
  failures=$((failures + 1))
}

# sdkVersion:'24'
actual_min="$(sed -nE "s/^sdkVersion:'([0-9]+)'.*/\1/p" <<<"$badging" | head -n 1)"
if [[ -z "$actual_min" ]]; then
  fail "no sdkVersion line in the badging output"
elif [[ "$actual_min" != "$min_sdk" ]]; then
  fail "minSdk is $actual_min, expected $min_sdk (raising it needs the owner's approval, ADR-0026)"
fi

# Required features appear as "uses-feature: name='…'" (also indented inside feature-group blocks),
# whether declared or implied. Not-required ones are "uses-feature-not-required: …".
required="$(sed -nE "s/^[[:space:]]*uses-feature: name='([^']+)'.*/\1/p" <<<"$badging" | sort -u)"
allowed="$(sed -e 's/#.*//' -e 's/[[:space:]]//g' "$allowlist" | sed '/^$/d' | sort -u)"
while IFS= read -r feature; do
  [[ -z "$feature" ]] && continue
  if ! grep -qxF "$feature" <<<"$allowed"; then
    reason="$(grep -F "uses-implied-feature: name='$feature'" <<<"$badging" \
      | sed -nE "s/.*reason='([^']*)'.*/\1/p" | head -n 1)"
    fail "required feature $feature${reason:+ (implied: $reason)}; declare it android:required=\"false\""
  fi
done <<<"$required"

# uses-permission: name='android.permission.INTERNET' (sometimes followed by maxSdkVersion='…')
for permission in "${REQUIRED_PERMISSIONS[@]}"; do
  grep -qE "^uses-permission: name='${permission//./\\.}'" <<<"$badging" \
    || fail "missing permission $permission (add it to android/app/src/main/AndroidManifest.xml)"
done

if [[ $failures -gt 0 ]]; then
  echo "check_manifest_reach: $failures problem(s)" >&2
  exit 1
fi
echo "check_manifest_reach: OK: minSdk $actual_min, ${REQUIRED_PERMISSIONS[*]} present," \
  "no required hardware beyond the allowlist"
