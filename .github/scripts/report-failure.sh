#!/usr/bin/env bash
# Posts a CI failure log to the pull request so it can be read without the Actions UI.
# Usage: report-failure.sh <job-name> <log-file> <pr-number>
set -uo pipefail
job="$1"; log="$2"; pr="$3"
[ -f "$log" ] || echo "(no log captured)" > "$log"

# Error lines first (TypeScript, Dart analyzer, Jest, Prisma), then the tail of the log.
errors=$(grep -E "error: schema|error TS[0-9]+|^\s*error •| error - |Error:|FAIL |✕|●|failed|Some tests failed|P[0-9]{4}" "$log" | head -n 400)
tail_part=$(tail -n 150 "$log")

body=$(printf '<!-- ci-report:%s -->\n### ❌ CI `%s` failed on `%s`\n\n<details open><summary>Error lines</summary>\n\n```\n%s\n```\n</details>\n\n<details><summary>Last 150 log lines</summary>\n\n```\n%s\n```\n</details>\n' \
  "$job" "$job" "${GITHUB_SHA:0:7}" "$errors" "$tail_part")

# GitHub comment limit is 65536 characters.
body="${body:0:64000}"
gh pr comment "$pr" --repo "$GITHUB_REPOSITORY" --body "$body"
