#!/usr/bin/env bash
# Posts a CI failure log to the pull request so it can be read without the Actions UI.
# Usage: report-failure.sh <job-name> <log-file> <pr-number>
set -uo pipefail
job="$1"; log="$2"; pr="$3"
[ -f "$log" ] || echo "(no log captured)" > "$log"

# Error lines first (TypeScript, Dart analyzer, Jest, Prisma), then the tail of the log.
# Compile/analyzer errors, then each failing Jest test (● block) and each failing Flutter test with its
# assertion (lines before the "[E]" marker), so the cause is readable without the full log.
sed 's/\x1b\[[0-9;]*m//g' "$log" > "$log.clean"
errors=$( {
  grep -E "error: schema|error TS[0-9]+|^\s*error •| error - |P[0-9]{4}:" "$log.clean" | head -n 150
  grep -A 25 -E "^\s+● " "$log.clean" | grep -vE "^\s*\[Nest\]" | head -n 250
  grep -B 60 -E "\[E\]$" "$log.clean" | grep -E "Expected:|Actual:|Which:|overflowed|relevant error-causing widget|^\s*(Row|Column|Flex)[ (].*file:|file:///.*/lib/.*\.dart:[0-9]+|package:pos_billing/.*\.dart [0-9]+:[0-9]+|Bad state|StateError:|_test\.dart[: ]line|_test\.dart:[0-9]+|\[E\]$|Exception" | awk '!seen[$0]++' | head -n 300
} )
# Full exception blocks of the first failing Flutter tests (message + app frames), when present.
exceptions=$(awk '/EXCEPTION CAUGHT BY/{n++; p=(n<=4); c=0} p{ if ($0 !~ /^#[0-9]+ +.*package:(flutter|flutter_test|stack_trace|matcher|test_api)\//) print; c++ } /^(The test description was|This was caught by)/{ if (p) print "-----" ; p=0 }' "$log.clean" | head -n 220)
tail_part=$(tail -n 80 "$log.clean")

body=$(printf '<!-- ci-report:%s -->\n### ❌ CI `%s` failed on `%s`\n\n<details open><summary>Error lines</summary>\n\n```\n%s\n```\n</details>\n\n<details><summary>Exceptions</summary>\n\n```\n%s\n```\n</details>\n\n<details><summary>Last 80 log lines</summary>\n\n```\n%s\n```\n</details>\n' \
  "$job" "$job" "${GITHUB_SHA:0:7}" "$errors" "$exceptions" "$tail_part")

# GitHub comment limit is 65536 characters.
body="${body:0:64000}"
gh pr comment "$pr" --repo "$GITHUB_REPOSITORY" --body "$body"
