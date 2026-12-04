#!/usr/bin/env bash
# Line-coverage gate for the mobile domain code (PLAN §17.1: at least 90% on domain and sync).
# Sums the lcov LH/LF counts of every source file under the given folders.
#
# Usage: tool/coverage_gate.sh <lcov.info> <minimum percent> <folder>...
#   e.g. tool/coverage_gate.sh coverage/lcov.info 90 lib/core/money lib/core/time
# Exit code 0 = at or above the minimum, 1 = below, 2 = usage error.
set -euo pipefail

[[ $# -ge 3 ]] || { echo "Usage: $0 <lcov.info> <minimum percent> <folder>..." >&2; exit 2; }
lcov="$1"
minimum="$2"
shift 2
[[ -f "$lcov" ]] || { echo "error: '$lcov' not found" >&2; exit 2; }

# lcov written on Windows uses backslashes; normalise both sides to forward slashes.
awk -v minimum="$minimum" -v folders="$*" '
  BEGIN { n = split(folders, prefix, " ") }
  /^SF:/ {
    file = substr($0, 4); gsub(/\\/, "/", file); sub(/\r$/, "", file)
    keep = 0
    for (i = 1; i <= n; i++) if (index(file, prefix[i] "/") == 1) keep = 1
  }
  keep && /^LF:/ { lf = substr($0, 4) + 0; total += lf; files++ }
  keep && /^LH:/ { hit += substr($0, 4) + 0 }
  END {
    if (files == 0) { print "coverage_gate: no files under " folders; exit 1 }
    pct = 100 * hit / total
    printf "coverage_gate: %.1f%% of %d lines in %d files (minimum %s%%)\n", pct, total, files, minimum
    exit (pct + 1e-9 < minimum) ? 1 : 0
  }
' "$lcov"
