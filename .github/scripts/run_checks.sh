#!/usr/bin/env bash
# SHARED (see ci.yml). The checks every PR runs, and fresh_merge.sh runs again
# on top of the current default branch: the gate's own tests, then this repo's
# checks in .github/scripts/ci_checks.sh if it has any. Run from the repo root.
set -uo pipefail
rc=0
bash .github/scripts/test_review_gate.sh || rc=1
bash .github/scripts/test_fresh_merge.sh || rc=1
if [ -f .github/scripts/ci_checks.sh ]; then
  bash .github/scripts/ci_checks.sh || rc=1
else
  echo "no .github/scripts/ci_checks.sh: only the gate's own tests ran"
fi
exit $rc
