#!/usr/bin/env bash
# SHARED (see .github/workflows/ci.yml): edit in jdbway/HomeLab, then run common/repo-ci/sync.sh.
# Dependency gate (ready.yml, HomeLab#560). Reads a PR body on stdin; REPO=owner/name.
# The PR's issues are the ones named with Fixes/Closes/Resolves #N or "Part of #N".
# Exit 1 (reason on stdout) if any of them is "blocked by" an issue that is still open.
# Exit 0 otherwise. An API error never blocks: it prints a ::warning:: on stderr and passes.
# DEP_GATE_API overrides the API command (tests); default `gh api`.
set -u
api=${DEP_GATE_API:-gh api}
issues=$(tr -d '\r' | grep -ioE '\b((close[sd]?|fix(e[sd])?|resolve[sd]?)|part of)[[:space:]]*:?[[:space:]]+#[0-9]+' \
  | grep -oE '[0-9]+$' | sort -un)
reasons=""
for n in $issues; do
  if ! out=$($api "repos/$REPO/issues/$n/dependencies/blocked_by" --jq '.[] | select(.state=="open") | .number' 2>/dev/null); then
    echo "::warning::dependency gate: could not read blockers of #$n; not blocking" >&2
    continue
  fi
  for m in $out; do reasons+="#$n is blocked by #$m (open): finish that first. "; done
done
if [ -n "$reasons" ]; then
  echo "${reasons% }"
  exit 1
fi
exit 0
