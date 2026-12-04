#!/usr/bin/env bash
# Tests for tool/check_16kb_alignment.pl and tool/coverage_gate.sh. Fixtures are built here with
# perl (ELF headers with pack, zips with the core IO::Compress::Zip), so it needs bash, perl and unzip.
# Usage: tool/test/ci_tools_test.sh
set -euo pipefail

tool_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
passed=0
failed=0

expect() {
  local want="$1" desc="$2" pattern="$3"
  shift 3
  local got=0
  "$@" >"$work/out" 2>&1 || got=$?
  if [[ "$got" != "$want" ]]; then
    failed=$((failed + 1)); echo "not ok - $desc (exit $got, expected $want)"; sed 's/^/    /' "$work/out"
  elif [[ -n "$pattern" ]] && ! grep -qE "$pattern" "$work/out"; then
    failed=$((failed + 1)); echo "not ok - $desc (no /$pattern/)"; sed 's/^/    /' "$work/out"
  else
    passed=$((passed + 1))
  fi
}

# elf <file> <align of each LOAD segment>...: a minimal 64-bit little-endian ELF header and program
# header table (two segments: PT_LOAD per argument, plus one PT_DYNAMIC that is ignored).
elf() {
  local out="$1"
  shift
  perl -e '
    my ($out, @aligns) = @ARGV;
    my @ph;
    push @ph, pack("V V Q< Q< Q< Q< Q< Q<", 1, 5, 0, 0, 0, 0x100, 0x100, $_) for @aligns;
    push @ph, pack("V V Q< Q< Q< Q< Q< Q<", 2, 6, 0, 0, 0, 0x10, 0x10, 8);
    my $header = "\x7fELF" . pack("C C C C", 2, 1, 1, 0) . ("\0" x 8)
      . pack("v v V Q< Q< Q< V v v v v v v", 3, 0xB7, 1, 0, 64, 0, 0, 64, 56, scalar(@ph), 64, 0, 0);
    open my $fh, ">:raw", $out or die; print $fh $header, @ph; close $fh;
  ' "$out" "$@"
}

# zipf <zip> <name>=<file>...
zipf() {
  local out="$1"
  shift
  perl -MIO::Compress::Zip=zip,'$ZipError' -e '
    my $out = shift @ARGV;
    my $z;
    for my $pair (@ARGV) {
      my ($name, $file) = split /=/, $pair, 2;
      open my $fh, "<:raw", $file or die; local $/; my $data = <$fh>; close $fh;
      if ($z) { $z->newStream(Name => $name) or die $ZipError } else { $z = IO::Compress::Zip->new($out, Name => $name) or die $ZipError }
      $z->print($data);
    }
    $z->close;
  ' "$out" "$@"
}

elf "$work/good.so" 16384 16384
elf "$work/big.so" 65536
elf "$work/bad.so" 16384 4096
printf 'not an elf at all, just text, long enough to pass the length check of the script....' >"$work/junk.so"

# --- check_16kb_alignment.pl ---
zipf "$work/good.apk" "AndroidManifest.xml=$work/junk.so" "lib/arm64-v8a/libflutter.so=$work/good.so" \
  "lib/x86_64/libflutter.so=$work/big.so" "lib/armeabi-v7a/libflutter.so=$work/junk.so"
expect 0 "64-bit libraries aligned to 16 KB or more pass; 32-bit ones are ignored" \
  "OK: 2 64-bit libraries" perl "$tool_dir/check_16kb_alignment.pl" "$work/good.apk"

zipf "$work/bad.apk" "lib/arm64-v8a/libflutter.so=$work/good.so" "lib/x86_64/libsqlite3mc.so=$work/bad.so"
expect 1 "a 4 KB-aligned LOAD segment fails" \
  "libsqlite3mc.so has a LOAD segment aligned to 4096" perl "$tool_dir/check_16kb_alignment.pl" "$work/bad.apk"

zipf "$work/good.aab" "base/lib/arm64-v8a/libapp.so=$work/good.so" "base/lib/x86_64/libapp.so=$work/good.so"
expect 0 "an App Bundle's base/lib folders are checked" "OK: 2" perl "$tool_dir/check_16kb_alignment.pl" "$work/good.aab"

zipf "$work/junk.apk" "lib/arm64-v8a/libjunk.so=$work/junk.so"
expect 1 "a file that isn't ELF fails" "is not an ELF file" perl "$tool_dir/check_16kb_alignment.pl" "$work/junk.apk"

zipf "$work/none.apk" "lib/armeabi-v7a/libflutter.so=$work/junk.so"
expect 1 "no 64-bit libraries at all fails" "no arm64-v8a or x86_64" perl "$tool_dir/check_16kb_alignment.pl" "$work/none.apk"

expect 2 "a missing file is a usage error" "" perl "$tool_dir/check_16kb_alignment.pl" "$work/nope.apk"

# --- coverage_gate.sh ---
cat >"$work/lcov.info" <<'EOF'
SF:lib/core/money/money.dart
LF:100
LH:95
end_of_record
SF:lib\core\time\local_date.dart
LF:100
LH:85
end_of_record
SF:lib/features/home/home_screen.dart
LF:100
LH:0
end_of_record
EOF
expect 0 "90% across the chosen folders passes; other folders don't count" \
  "90.0% of 200 lines in 2 files" bash "$tool_dir/coverage_gate.sh" "$work/lcov.info" 90 lib/core/money lib/core/time
expect 1 "below the minimum fails" "85.0%" bash "$tool_dir/coverage_gate.sh" "$work/lcov.info" 90 lib/core/time
expect 1 "no matching files fails" "no files" bash "$tool_dir/coverage_gate.sh" "$work/lcov.info" 90 lib/core/sync
expect 1 "a folder prefix doesn't match a longer folder name" "no files" \
  bash "$tool_dir/coverage_gate.sh" "$work/lcov.info" 90 lib/core/mon
expect 2 "missing arguments are a usage error" "" bash "$tool_dir/coverage_gate.sh" "$work/lcov.info"

echo "ci_tools_test: $passed passed, $failed failed"
[[ $failed -eq 0 ]]
