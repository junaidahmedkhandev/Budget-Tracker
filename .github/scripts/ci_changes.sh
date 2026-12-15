#!/usr/bin/env bash
# Which CI areas a change touches, for .github/workflows/ci.yml. Prints "backend=true|false",
# "mobile=true|false" and "app_api=true|false", one per line, for $GITHUB_OUTPUT. app_api runs the
# app's tests against the API (mobile.yml's "App against the API" job): any change to either side, or
# to what they share (contracts/, infra/, CI itself), can break the two together.
#
# Usage: .github/scripts/ci_changes.sh <range>
#   <range> is a git diff range: "BASE...HEAD" for a pull request (changes since the merge base), or
#   "BEFORE..AFTER" for a push. When the range is empty, has a zero SHA (a new branch), or git can't
#   compute it (a commit that isn't fetched), every area runs: skipping a check by mistake is worse
#   than running one for nothing.
#
# The patterns are the paths the backend and mobile workflows used to filter on. A change to CI itself
# (ci.yml or this script) or to contracts/ runs both. Renames count as a delete plus an add
# (--no-renames), so a file moved out of an area still runs that area. Tests:
# .github/scripts/test/ci_changes_test.sh
set -euo pipefail

range="${1:-}"

everything() {
  echo "Running every area: $1." >&2
  echo "backend=true"
  echo "mobile=true"
  echo "app_api=true"
  exit 0
}

[[ -n "$range" ]] || everything "no range"
[[ "$range" != *0000000000000000000000000000000000000000* ]] || everything "a zero SHA in $range"
files="$(git diff --name-only --no-renames "$range" 2>/dev/null)" || everything "git can't diff $range"

backend=false
mobile=false
while IFS= read -r file; do
  case "$file" in
    .github/workflows/ci.yml | .github/scripts/ci_changes.sh | contracts/*)
      backend=true
      mobile=true
      ;;
    backend/* | infra/* | .editorconfig | .dockerignore | .github/workflows/backend.yml)
      backend=true
      ;;
    mobile/* | .github/actions/setup-flutter/* | .github/workflows/mobile.yml)
      mobile=true
      ;;
  esac
done <<<"$files"

app_api=false
if [[ "$backend" == true || "$mobile" == true ]]; then
  app_api=true
fi

echo "backend=$backend"
echo "mobile=$mobile"
echo "app_api=$app_api"
