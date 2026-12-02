#!/usr/bin/env bash
# Checks the native code in an APK or AAB (ADR-0026, PLAN §3.4):
#   - every shipped ABI (armeabi-v7a, arm64-v8a, x86_64) has native libraries
#   - no other ABI is present (Play would offer the app to devices it can't run on)
#   - every ABI has the same set of .so files (no plugin missing on one ABI)
#   - each --require'd library is present in every ABI
#
# Usage: tool/check_apk_abis.sh [--require libname.so]... <app.apk|app.aab>
# Needs: unzip. Exit code 0 = pass, 1 = check failed, 2 = usage error.
set -euo pipefail

readonly SHIPPED_ABIS=(armeabi-v7a arm64-v8a x86_64)

usage() {
  echo "Usage: $0 [--require libname.so]... <app.apk|app.aab>" >&2
  exit 2
}

required_libs=()
archive=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --require)
      [[ $# -ge 2 ]] || usage
      required_libs+=("$2")
      shift 2
      ;;
    -h | --help) usage ;;
    -*) usage ;;
    *)
      [[ -z "$archive" ]] || usage
      archive="$1"
      shift
      ;;
  esac
done
[[ -n "$archive" ]] || usage
[[ -f "$archive" ]] || { echo "error: '$archive' not found" >&2; exit 2; }

entries="$(unzip -Z1 "$archive")"

# APKs keep native code in lib/<abi>/, App Bundles in base/lib/<abi>/ (and <module>/lib/<abi>/).
prefix='lib/'
if grep -qE '^base/' <<<"$entries"; then
  prefix='[^/]+/lib/'
fi

# "<abi> <file>" for every .so directly inside an ABI folder.
libs="$(grep -E "^${prefix}[^/]+/[^/]+\.so$" <<<"$entries" \
  | sed -E "s#^${prefix}([^/]+)/([^/]+)\$#\1 \2#" | sort -u || true)"

failures=0
fail() {
  echo "FAIL: $*" >&2
  failures=$((failures + 1))
}

present_abis="$(awk '{print $1}' <<<"$libs" | sed '/^$/d' | sort -u)"

for abi in "${SHIPPED_ABIS[@]}"; do
  grep -qxF "$abi" <<<"$present_abis" || fail "no native libraries for $abi"
done

while IFS= read -r abi; do
  [[ -z "$abi" ]] && continue
  shipped=false
  for s in "${SHIPPED_ABIS[@]}"; do [[ "$abi" == "$s" ]] && shipped=true; done
  $shipped || fail "unexpected ABI folder '$abi' (ship only: ${SHIPPED_ABIS[*]})"
done <<<"$present_abis"

# Union of library names across ABIs; each ABI must have all of them.
all_names="$(awk '{print $2}' <<<"$libs" | sed '/^$/d' | sort -u)"
for abi in "${SHIPPED_ABIS[@]}"; do
  names="$(awk -v a="$abi" '$1 == a {print $2}' <<<"$libs" | sort -u)"
  missing="$(comm -23 <(echo "$all_names") <(echo "$names") | sed '/^$/d' || true)"
  if [[ -n "$missing" ]] && grep -qxF "$abi" <<<"$present_abis"; then
    fail "$abi is missing: $(tr '\n' ' ' <<<"$missing")"
  fi
  for lib in "${required_libs[@]+"${required_libs[@]}"}"; do
    grep -qxF "$lib" <<<"$names" || fail "$abi has no $lib"
  done
done

if [[ $failures -gt 0 ]]; then
  echo "check_apk_abis: $failures problem(s) in $archive" >&2
  exit 1
fi

count="$(grep -c . <<<"$all_names" || true)"
echo "check_apk_abis: OK: ${SHIPPED_ABIS[*]}, $count librar$([[ $count == 1 ]] && echo y || echo ies) each ($archive)"
