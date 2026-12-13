#!/usr/bin/env bash
# SHARED (see .github/workflows/ci.yml): edit in jdbway/HomeLab, then run common/repo-ci/sync.sh.
# Review gate for auto-merge. Reads a PR body on stdin.
# Exit 0 if it has a line `Review: done - <detail>` or `Review: not needed - <reason>`
# (case-insensitive, CRLF ok) and none that says pending. Otherwise exit 1 and print the reason on stdout.
set -u
body=$(tr -d '\r')
if ! printf '%s\n' "$body" | grep -iqE '^[[:space:]]*Review:[[:space:]]*pending' && printf '%s\n' "$body" | grep -iqE '^[[:space:]]*Review:[[:space:]]*(done|not needed)[[:space:]]*(-|–|—)[[:space:]]*[^<[:space:]]'; then
  exit 0
fi
line=$(printf '%s\n' "$body" | grep -iE -m1 '^[[:space:]]*Review:' || true)
if [ -z "$line" ]; then
  echo "no 'Review:' line in the PR body"
else
  echo "'Review:' line is not complete: \`$(tr -d '`' <<<"$line" | cut -c1-200)\`"
fi
echo "Add 'Review: done - <who reviewed, what happened to the findings>' or 'Review: not needed - <reason>'."
exit 1
