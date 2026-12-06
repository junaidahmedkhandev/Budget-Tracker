#!/usr/bin/env bash
# Tests for .github/scripts/check_invisible_chars.pl. The fixtures are written as byte escapes with
# printf, so this file itself contains no raw invisible characters.
# Usage: .github/scripts/test/check_invisible_chars_test.sh
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/check_invisible_chars.pl"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

passed=0
failed=0

# check <exit code> <description> <output pattern or ''> <fixture bytes (printf format)>
check() {
  local want="$1" desc="$2" pattern="$3" bytes="$4"
  local file="$work/fixture.dart"
  # shellcheck disable=SC2059 # the fixture is a printf format on purpose
  printf "$bytes" >"$file"
  local got=0
  perl "$script" "$file" >"$work/out" 2>&1 || got=$?
  if [[ "$got" != "$want" ]]; then
    failed=$((failed + 1))
    echo "not ok - $desc (exit $got, expected $want)"
    sed 's/^/    /' "$work/out"
  elif [[ -n "$pattern" ]] && ! grep -qE "$pattern" "$work/out"; then
    failed=$((failed + 1))
    echo "not ok - $desc (output didn't match /$pattern/)"
    sed 's/^/    /' "$work/out"
  else
    passed=$((passed + 1))
  fi
}

check 0 "plain ASCII passes" "OK \(1 file\)" 'void main() {}\n'
check 0 "visible non-ASCII passes (Urdu, minus sign)" "" "const a = '\xd8\xa7\xd8\xb1\xd8\xaf\xd9\x88 \xe2\x88\x92';\n"
check 0 "escapes written as text pass" "" "const nbsp = '\\\\u00a0';\nconst lri = '\\\\u2066';\n"
check 0 "a BOM at the very start passes" "" '\xef\xbb\xbfvoid main() {}\n'
check 1 "a BOM later in the file fails" ":2:3: raw U\+FEFF" 'a\nbc\xef\xbb\xbf\n'
check 1 "no-break space fails" ":1:12: raw U\+00A0 NO-BREAK SPACE" "const s = '\xc2\xa0';\n"
check 1 "soft hyphen fails" "raw U\+00AD SOFT HYPHEN" 'ab\xc2\xadcd\n'
check 1 "zero width space fails" "raw U\+200B ZERO WIDTH SPACE" 'a\xe2\x80\x8bb\n'
check 1 "zero width joiner fails" "raw U\+200D ZERO WIDTH JOINER" 'a\xe2\x80\x8db\n'
check 1 "right-to-left mark fails" "raw U\+200F RIGHT-TO-LEFT MARK" 'a\xe2\x80\x8fb\n'
check 1 "right-to-left override fails (Trojan Source)" "raw U\+202E RIGHT-TO-LEFT OVERRIDE" \
  'if (isAdmin) { /* \xe2\x80\xae } \xe2\x81\xa6 begin admins only */\n'
check 1 "left-to-right embedding fails" "raw U\+202A" 'x\xe2\x80\xaay\n'
check 1 "isolates fail" "raw U\+2066 LEFT-TO-RIGHT ISOLATE" 'x\xe2\x81\xa6y\xe2\x81\xa9\n'
check 1 "pop directional isolate fails" "raw U\+2069 POP DIRECTIONAL ISOLATE" 'xy\xe2\x81\xa9\n'
check 1 "invalid UTF-8 fails" "not valid UTF-8" 'abc\xff\n'
check 1 "every occurrence is reported" "^check_invisible_chars: 3 problem" 'a\xe2\x80\x8bb\xe2\x80\x8bc\nd\xc2\xa0\n'
check 0 "an empty file passes" "" ''

# A missing file is reported, not ignored.
got=0
perl "$script" "$work/missing.dart" >"$work/out" 2>&1 || got=$?
if [[ "$got" == 1 ]] && grep -q "can't read" "$work/out"; then
  passed=$((passed + 1))
else
  failed=$((failed + 1))
  echo "not ok - a missing file fails (exit $got)"
fi

# With no arguments the script lists files itself: tracked ones, and untracked ones that aren't ignored,
# so a new file fails before anyone adds it (2A: an untracked test file once slipped through).
repo="$work/repo"
mkdir -p "$repo"
git -C "$repo" init --quiet
printf 'void main() {}\n' >"$repo/tracked.dart"
git -C "$repo" add tracked.dart
printf 'const s = "Phone\xe2\x80\xaegnp.exe";\n' >"$repo/untracked.cs"
got=0
(cd "$repo" && perl "$script") >"$work/out" 2>&1 || got=$?
if [[ "$got" == 1 ]] && grep -q "untracked.cs:1:.*raw U+202E" "$work/out"; then
  passed=$((passed + 1))
else
  failed=$((failed + 1))
  echo "not ok - an untracked file with a raw U+202E fails (exit $got)"
  sed 's/^/    /' "$work/out"
fi

# An ignored file isn't the repository's, so it isn't checked.
printf 'untracked.cs\n' >"$repo/.gitignore"
got=0
(cd "$repo" && perl "$script") >"$work/out" 2>&1 || got=$?
if [[ "$got" == 0 ]]; then
  passed=$((passed + 1))
else
  failed=$((failed + 1))
  echo "not ok - an ignored file isn't checked (exit $got)"
  sed 's/^/    /' "$work/out"
fi

echo "check_invisible_chars_test: $passed passed, $failed failed"
[[ $failed -eq 0 ]]
