#!/usr/bin/env bash
# Tests for tool/check_apk_abis.sh and tool/check_manifest_reach.sh.
# Builds small fake APKs and AABs with Perl's core IO::Compress::Zip, so it needs only bash, perl and
# unzip (all present in Git Bash and on GitHub's Ubuntu runners).
# Usage: tool/test/check_scripts_test.sh
set -euo pipefail

tool_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

passed=0
failed=0

# make_zip <out> <entry>... : a zip whose entries each hold one byte.
make_zip() {
  local out="$1"
  shift
  perl -MIO::Compress::Zip=zip,'$ZipError' -e '
    my $out = shift @ARGV;
    my $z = IO::Compress::Zip->new($out, Name => shift @ARGV) or die $ZipError;
    $z->print("x");
    for my $name (@ARGV) { $z->newStream(Name => $name) or die $ZipError; $z->print("x"); }
    $z->close;
  ' "$out" "$@"
}

# expect <exit code> <description> <command>...
expect() {
  local want="$1" desc="$2"
  shift 2
  local got=0
  "$@" >"$work/out" 2>&1 || got=$?
  if [[ "$got" == "$want" ]]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "not ok - $desc (exit $got, expected $want)"
    sed 's/^/    /' "$work/out"
  fi
}

# expect_output <pattern> <description> : the last command's output matches.
expect_output() {
  if grep -qE "$1" "$work/out"; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "not ok - $2 (output didn't match /$1/)"
    sed 's/^/    /' "$work/out"
  fi
}

abis=(armeabi-v7a arm64-v8a x86_64)
full_apk=()
for a in "${abis[@]}"; do
  full_apk+=("lib/$a/libflutter.so" "lib/$a/libapp.so" "lib/$a/libsqlite3mc.so")
done

# --- check_apk_abis.sh ---
make_zip "$work/good.apk" AndroidManifest.xml classes.dex "${full_apk[@]}"
expect 0 "complete APK passes" \
  "$tool_dir/check_apk_abis.sh" --require libflutter.so --require libapp.so "$work/good.apk"
expect_output "OK: armeabi-v7a arm64-v8a x86_64, 3 libraries each" "reports the library count"

make_zip "$work/no32.apk" AndroidManifest.xml \
  lib/arm64-v8a/libflutter.so lib/arm64-v8a/libapp.so lib/x86_64/libflutter.so lib/x86_64/libapp.so
expect 1 "APK without armeabi-v7a fails" "$tool_dir/check_apk_abis.sh" "$work/no32.apk"
expect_output "no native libraries for armeabi-v7a" "names the missing ABI"

make_zip "$work/x86.apk" AndroidManifest.xml "${full_apk[@]}" lib/x86/libflutter.so
expect 1 "APK with an extra x86 folder fails" "$tool_dir/check_apk_abis.sh" "$work/x86.apk"
expect_output "unexpected ABI folder 'x86'" "names the extra ABI"

make_zip "$work/partial.apk" AndroidManifest.xml "${full_apk[@]}" lib/arm64-v8a/libsentry.so
expect 1 "a library on only one ABI fails" "$tool_dir/check_apk_abis.sh" "$work/partial.apk"
expect_output "armeabi-v7a is missing: libsentry.so" "names the ABI and the library"

make_zip "$work/debug.apk" AndroidManifest.xml \
  lib/armeabi-v7a/libflutter.so lib/arm64-v8a/libflutter.so lib/x86_64/libflutter.so
expect 0 "debug APK passes without --require libapp.so" "$tool_dir/check_apk_abis.sh" "$work/debug.apk"
expect 1 "debug APK fails with --require libapp.so" \
  "$tool_dir/check_apk_abis.sh" --require libapp.so "$work/debug.apk"
expect_output "x86_64 has no libapp.so" "names the missing required library"

make_zip "$work/none.apk" AndroidManifest.xml classes.dex
expect 1 "APK with no native code fails" "$tool_dir/check_apk_abis.sh" "$work/none.apk"

aab=(BundleConfig.pb base/manifest/AndroidManifest.xml)
for a in "${abis[@]}"; do aab+=("base/lib/$a/libflutter.so" "base/lib/$a/libapp.so"); done
make_zip "$work/good.aab" "${aab[@]}"
expect 0 "complete AAB passes" \
  "$tool_dir/check_apk_abis.sh" --require libflutter.so --require libapp.so "$work/good.aab"

make_zip "$work/bad.aab" BundleConfig.pb base/manifest/AndroidManifest.xml \
  base/lib/arm64-v8a/libflutter.so base/lib/x86_64/libflutter.so
expect 1 "AAB without armeabi-v7a fails" "$tool_dir/check_apk_abis.sh" "$work/bad.aab"

expect 2 "missing file is a usage error" "$tool_dir/check_apk_abis.sh" "$work/nope.apk"
expect 2 "no arguments is a usage error" "$tool_dir/check_apk_abis.sh"

# --- check_manifest_reach.sh (aapt2 badging fixtures) ---
cat >"$work/good.txt" <<'EOF'
package: name='com.example.kitaab.dev' versionCode='1' versionName='0.1.0' platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36' compileSdkVersionCodename='16'
sdkVersion:'24'
targetSdkVersion:'36'
uses-permission: name='android.permission.INTERNET'
uses-feature-not-required: name='android.hardware.camera'
uses-feature-not-required: name='android.hardware.fingerprint'
feature-group: label=''
  uses-feature: name='android.hardware.faketouch'
  uses-implied-feature: name='android.hardware.faketouch' reason='default feature for all apps'
native-code: 'arm64-v8a' 'armeabi-v7a' 'x86_64'
EOF
expect 0 "only faketouch required passes" "$tool_dir/check_manifest_reach.sh" --badging "$work/good.txt"

sed "s/^sdkVersion:'24'/sdkVersion:'26'/" "$work/good.txt" >"$work/sdk26.txt"
expect 1 "minSdk 26 fails" "$tool_dir/check_manifest_reach.sh" --badging "$work/sdk26.txt"
expect_output "minSdk is 26, expected 24" "names both minSdk values"

cat "$work/good.txt" >"$work/camera.txt"
cat >>"$work/camera.txt" <<'EOF'
  uses-feature: name='android.hardware.camera'
  uses-implied-feature: name='android.hardware.camera' reason='requested android.permission.CAMERA permission, and targetSdkVersion > 4'
EOF
expect 1 "an implied camera requirement fails" "$tool_dir/check_manifest_reach.sh" --badging "$work/camera.txt"
expect_output "required feature android.hardware.camera \(implied: requested android.permission.CAMERA" \
  "names the feature and why it's implied"

printf "uses-feature: name='android.hardware.telephony'\n" | cat "$work/good.txt" - >"$work/tel.txt"
expect 1 "a declared required feature fails" "$tool_dir/check_manifest_reach.sh" --badging "$work/tel.txt"

grep -v "^uses-permission: name='android.permission.INTERNET'" "$work/good.txt" >"$work/nonet.txt"
expect 1 "a release APK without INTERNET fails" "$tool_dir/check_manifest_reach.sh" --badging "$work/nonet.txt"
expect_output "missing permission android.permission.INTERNET" "names the missing permission"

sed "s/^uses-permission: name='android.permission.INTERNET'.*/uses-permission: name='android.permission.INTERNETX'/" \
  "$work/good.txt" >"$work/lookalike.txt"
expect 1 "a look-alike permission name doesn't count" \
  "$tool_dir/check_manifest_reach.sh" --badging "$work/lookalike.txt"

grep -v '^sdkVersion' "$work/good.txt" >"$work/nosdk.txt"
expect 1 "missing sdkVersion fails" "$tool_dir/check_manifest_reach.sh" --badging "$work/nosdk.txt"

expect 2 "no input is a usage error" "$tool_dir/check_manifest_reach.sh"

echo "check_scripts_test: $passed passed, $failed failed"
[[ $failed -eq 0 ]]
