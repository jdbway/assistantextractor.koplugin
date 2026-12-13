#!/usr/bin/env bash
# SHARED (see ci.yml). Merge a PR only once its checks have passed on top of
# the default branch it lands on (BASE_BRANCH, default main; "main" below).
# Usage: fresh_merge.sh <pr number> <base the checks ran on> <head the checks ran on> <checks command...>
#
# Two PRs can each pass alone and still break together (one renames what the
# other calls). Private repos on the free plan get no "require up to date"
# branch rule or merge queue, so this does that job: if main moved since the
# checks ran, the PR is merged onto the new main here and the checks run again
# on the result. It merges only the head the checks ran on (--match-head-commit)
# and only while main is still the commit it tested. Any git or gh failure
# stops it: it never merges on a guess. The workflow runs one at a time
# (concurrency group), so two of these cannot race each other.
# Exit 0 merged, 1 failed or main kept moving, 2 conflict with main,
# 3 a newer push exists (its own run decides; nothing merged).
set -uo pipefail
pr=$1; tested=$2; tested_head=$3; shift 3
GH=${GH:-gh}
branch=${BASE_BRANCH:-main}
repo=${GITHUB_REPOSITORY:?}
[ -n "$pr" ] && [ -n "$tested_head" ] || { echo "missing PR number or tested head"; exit 1; }
main() { local s; s=$(git ls-remote origin "refs/heads/$branch" | cut -f1) && [ -n "$s" ] && echo "$s"; }

for try in 1 2 3; do
  base=$(main) || { echo "could not read main"; exit 1; }
  head=$($GH pr view "$pr" -R "$repo" --json headRefOid -q .headRefOid) && [ -n "$head" ] || { echo "could not read the PR head"; exit 1; }
  if [ "$head" != "$tested_head" ]; then
    echo "the PR has a newer push ($head) than the one these checks ran on; its own run decides"
    exit 3
  fi
  if [ "$base" != "$tested" ]; then
    echo "main is not the commit the checks ran on (${tested:-unknown} -> $base): checking the PR on top of it"
    git fetch -q origin "$base" "pull/$pr/head" || { echo "fetch failed"; exit 1; }
    git checkout -q --detach "$base" || { echo "checkout failed"; exit 1; }
    [ "$(git rev-parse HEAD)" = "$base" ] || { echo "not on main after checkout"; exit 1; }
    if ! git -c user.name=ci -c user.email=ci@localhost merge -q --no-edit "$head" >/dev/null 2>&1; then
      git merge --abort 2>/dev/null
      echo "conflict with main"
      exit 2
    fi
    "$@" || { echo "checks failed on top of current main"; exit 1; }
    tested=$base
  fi
  now=$(main) || { echo "could not read main"; exit 1; }
  if [ "$now" = "$tested" ]; then
    $GH pr merge "$pr" --squash --delete-branch --match-head-commit "$head" -R "$repo" && exit 0
    exit 1
  fi
done
echo "main kept moving; not merged this time (the next push or body edit retries)"
exit 1
