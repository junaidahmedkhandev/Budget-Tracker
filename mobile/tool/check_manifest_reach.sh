#!/usr/bin/env bash
# Checks what Google Play filters devices on, from the built APK (ADR-0026, PLAN §3.4):
#   - minSdk is exactly the expected value (24)
#   - no hardware feature is required, declared or implied, apart from the allowlist
#     (tool/allowed-required-features.txt)
#   - the permissions every build needs are present (INTERNET: the template adds it only to the
#     debug and profile manifests, so a release build could silently lose the network)
#   - optionally, the launcher name (--label; the flavors set it with a manifest placeholder,
#     ADR-0019)
#
# The format is aapt2's `dump badging`, read from its source (frameworks/base,
# tools/aapt2/dump/DumpManifest.cpp, 2026-12-04):
#   minSdkVersion:'24'                  (UsesSdkBadging; old aapt printed sdkVersion:'24', also accepted)
#   uses-permission: name='…'           (optionally followed by maxSdkVersion='…' and more)
#   application-label:'…'               (default locale; printed only when the APK has resources in
#                                        the default locale; application-label-<locale>:'…' for others)
#   application: label='…' icon='…'     (always printed)
#   feature-group: label=''             (the common group, or one block per <feature-group>)
#     uses-feature: name='…'            (required; uses-feature-sdk-23: when implied by
#     uses-feature-not-required: name='…'  uses-permission-sdk-23)
#     uses-implied-feature: name='…' reason='…'
# On any failure the whole badging output is printed, so a format change shows up in the log.
#
# Usage: tool/check_manifest_reach.sh [--min-sdk N] [--label NAME] <app.apk>
#        tool/check_manifest_reach.sh [--min-sdk N] [--label NAME] --badging <file>
#          (a file holding the output of `aapt2 dump badging`)
# aapt2 is taken from $AAPT2, or the newest build-tools in $ANDROID_HOME / $ANDROID_SDK_ROOT.
# Exit code 0 = pass, 1 = check failed, 2 = usage or setup error.
set -euo pipefail

readonly REQUIRED_PERMISSIONS=(android.permission.INTERNET)

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
allowlist="$script_dir/allowed-required-features.txt"
min_sdk=24
label=""
check_label=false
badging_file=""
apk=""

usage() {
  echo "Usage: $0 [--min-sdk N] [--label NAME] (<app.apk> | --badging <file>)" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --min-sdk) [[ $# -ge 2 ]] || usage; min_sdk="$2"; shift 2 ;;
    --label) [[ $# -ge 2 && -n "$2" ]] || usage; label="$2"; check_label=true; shift 2 ;;
    --badging) [[ $# -ge 2 ]] || usage; badging_file="$2"; shift 2 ;;
    -*) usage ;;
    *) [[ -z "$apk" ]] || usage; apk="$1"; shift ;;
  esac
done
[[ -n "$apk" || -n "$badging_file" ]] || usage
[[ -z "$apk" || -z "$badging_file" ]] || usage

if [[ -n "$badging_file" ]]; then
  [[ -f "$badging_file" ]] || { echo "error: '$badging_file' not found" >&2; exit 2; }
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
  badging="$("$aapt2" dump badging "$apk")" \
    || { echo "error: '$aapt2 dump badging' failed for '$apk'" >&2; exit 2; }
fi
# Tolerate CRLF line endings (a badging file saved on Windows).
badging="${badging//$'\r'/}"

failures=0
fail() {
  echo "FAIL: $*" >&2
  failures=$((failures + 1))
}

# minSdkVersion:'24' (aapt2), or sdkVersion:'24' (old aapt). A codename prints as text.
actual_min="$(sed -nE "s/^(minSdkVersion|sdkVersion):'([^']*)'.*/\2/p" <<<"$badging" | head -n 1)"
if [[ -z "$actual_min" ]]; then
  fail "no minSdkVersion (or sdkVersion) line in the badging output"
elif [[ "$actual_min" != "$min_sdk" ]]; then
  fail "minSdk is $actual_min, expected $min_sdk (raising it needs the owner's approval, ADR-0026)"
fi

# Required features appear as "uses-feature: name='…'" (or "uses-feature-sdk-23: …" when implied by
# a uses-permission-sdk-23), indented inside the feature-group blocks, whether declared or implied.
# Not-required ones are "uses-feature-not-required: …".
required="$(sed -nE "s/^[[:space:]]*uses-feature(-sdk-23)?: name='([^']+)'.*/\2/p" <<<"$badging" \
  | sort -u)"
allowed="$(sed -e 's/#.*//' -e 's/[[:space:]]//g' "$allowlist" | sed '/^$/d' | sort -u)"
while IFS= read -r feature; do
  [[ -z "$feature" ]] && continue
  if ! grep -qxF "$feature" <<<"$allowed"; then
    # A declared feature has no uses-implied-feature line; grep then fails, which pipefail and set -e
    # would turn into a silent exit.
    reason="$({ grep -E "uses-implied-feature(-sdk-23)?: name='${feature//./\\.}'" <<<"$badging" \
      || true; } | sed -nE "s/.*reason='([^']*)'.*/\1/p" | head -n 1)"
    fail "required feature $feature${reason:+ (implied: $reason)}; declare it android:required=\"false\""
  fi
done <<<"$required"

# uses-permission: name='android.permission.INTERNET' (sometimes followed by maxSdkVersion='…')
for permission in "${REQUIRED_PERMISSIONS[@]}"; do
  grep -qE "^uses-permission: name='${permission//./\\.}'( |$)" <<<"$badging" \
    || fail "missing permission $permission (add it to android/app/src/main/AndroidManifest.xml)"
done

# The launcher name: application-label:'…' (default locale) when present, else the always-printed
# application: label='…'. aapt2 escapes quotes and backslashes in both, so compare plain names only.
if $check_label; then
  actual_label="$(sed -nE "s/^application-label:'(.*)'$/\1/p" <<<"$badging" | head -n 1)"
  label_source="application-label"
  if [[ -z "$actual_label" ]]; then
    actual_label="$(sed -nE "s/^application: label='([^']*)'( .*)?$/\1/p" <<<"$badging" | head -n 1)"
    label_source="application: label"
  fi
  if [[ -z "$actual_label" ]]; then
    fail "no application-label or application: label line in the badging output"
  elif [[ "$actual_label" != "$label" ]]; then
    fail "the launcher name ($label_source) is '$actual_label', expected '$label'"
  fi
fi

if [[ $failures -gt 0 ]]; then
  {
    echo "check_manifest_reach: $failures problem(s). The full badging output follows."
    echo "----- aapt2 dump badging -----"
    printf '%s\n' "$badging"
    echo "----- end of badging -----"
  } >&2
  exit 1
fi
summary="minSdk $actual_min, ${REQUIRED_PERMISSIONS[*]} present, no required hardware beyond the allowlist"
if $check_label; then
  summary+=", launcher name '$label'"
fi
echo "check_manifest_reach: OK: $summary"
