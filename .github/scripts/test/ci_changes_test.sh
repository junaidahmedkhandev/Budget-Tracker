#!/usr/bin/env bash
# Tests for .github/scripts/ci_changes.sh, on a throwaway git repository.
# Usage: .github/scripts/test/ci_changes_test.sh
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/ci_changes.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

passed=0
failed=0

git -C "$work" init --quiet --initial-branch=main
git -C "$work" config user.email "ci@example.invalid"
git -C "$work" config user.name "CI test"
git -C "$work" config commit.gpgsign false
git -C "$work" config core.autocrlf false
echo "start" >"$work/README.md"
git -C "$work" add README.md
git -C "$work" commit --quiet --message "start"
base="$(git -C "$work" rev-parse HEAD)"

# commit_files <file>... : a commit on top of base touching these files; prints its SHA.
commit_files() {
  git -C "$work" checkout --quiet --detach "$base"
  local file
  for file in "$@"; do
    mkdir -p "$work/$(dirname "$file")"
    echo "$RANDOM" >>"$work/$file"
    git -C "$work" add "$file"
  done
  git -C "$work" commit --quiet --message "change"
  git -C "$work" rev-parse HEAD
}

# move_range <from> <to> : a commit adding <from>, then one moving it to <to>; prints "ADDED...MOVED".
move_range() {
  local from="$1" to="$2" added
  added="$(commit_files "$from")"
  mkdir -p "$work/$(dirname "$to")"
  git -C "$work" mv "$from" "$to"
  git -C "$work" commit --quiet --message "move"
  echo "$added...$(git -C "$work" rev-parse HEAD)"
}

# check <description> <expected output> <range>
check() {
  local desc="$1" want="$2" range="$3" got
  got="$(cd "$work" && bash "$script" "$range" 2>/dev/null | tr '\n' ' ')" || got="(script failed)"
  if [[ "$got" == "$want" ]]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "not ok - $desc: got '$got', expected '$want'"
  fi
}

check "backend code runs backend only" "backend=true mobile=false app_api=true " \
  "$base...$(commit_files backend/src/Program.cs)"
check "infra runs backend only" "backend=true mobile=false app_api=true " \
  "$base...$(commit_files infra/docker-compose.yml)"
check "the editorconfig runs backend" "backend=true mobile=false app_api=true " \
  "$base...$(commit_files .editorconfig)"
check "the backend workflow runs backend" "backend=true mobile=false app_api=true " \
  "$base...$(commit_files .github/workflows/backend.yml)"
check "mobile code runs mobile only" "backend=false mobile=true app_api=true " \
  "$base...$(commit_files mobile/lib/main.dart)"
check "the Flutter setup action runs mobile" "backend=false mobile=true app_api=true " \
  "$base...$(commit_files .github/actions/setup-flutter/action.yml)"
check "contracts run both" "backend=true mobile=true app_api=true " \
  "$base...$(commit_files contracts/openapi.json)"
check "the CI workflow itself runs both" "backend=true mobile=true app_api=true " \
  "$base...$(commit_files .github/workflows/ci.yml)"
check "this script runs both" "backend=true mobile=true app_api=true " \
  "$base...$(commit_files .github/scripts/ci_changes.sh)"
check "docs alone run neither" "backend=false mobile=false app_api=false " \
  "$base...$(commit_files docs/PROGRESS.md)"
check "the security workflow alone runs neither" "backend=false mobile=false app_api=false " \
  "$base...$(commit_files .github/workflows/security.yml)"
check "both areas in one change run both" "backend=true mobile=true app_api=true " \
  "$base...$(commit_files backend/a.cs mobile/b.dart)"
check "a two-dot push range works too" "backend=false mobile=true app_api=true " \
  "$base..$(commit_files mobile/c.dart)"
check "a file moved out of backend/ runs backend" "backend=true mobile=false app_api=true " \
  "$(move_range backend/src/Old.cs docs/old.md)"
check "a file moved out of mobile/ runs mobile" "backend=false mobile=true app_api=true " \
  "$(move_range mobile/lib/old.dart docs/old.md)"
check "no range runs everything" "backend=true mobile=true app_api=true " ""
check "a zero 'before' SHA runs everything" "backend=true mobile=true app_api=true " \
  "0000000000000000000000000000000000000000..$base"
check "an unknown commit runs everything" "backend=true mobile=true app_api=true " \
  "$base...1234567890123456789012345678901234567890"
check "a backend-only change runs the app against the API, not the mobile checks" \
  "backend=true mobile=false app_api=true " "$base...$(commit_files backend/src/Api/Auth.cs)"
check "infra alone runs the app against the API" "backend=true mobile=false app_api=true " \
  "$base...$(commit_files infra/.env.example)"
check "the mobile workflow runs mobile and the app against the API" \
  "backend=false mobile=true app_api=true " "$base...$(commit_files .github/workflows/mobile.yml)"
check "the website alone runs nothing" "backend=false mobile=false app_api=false " \
  "$base...$(commit_files website/index.html)"

echo "ci_changes: $passed passed, $failed failed"
[[ "$failed" == 0 ]]
