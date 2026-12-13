#!/usr/bin/env bash
# SHARED (see .github/workflows/ci.yml): edit in jdbway/HomeLab, then run common/repo-ci/sync.sh.
# Finds PRs that wait on a review nobody is doing any more (the reviewer hung, or
# the session that asked for it ended). Reads `gh pr list --json
# number,author,body,isDraft,updatedAt,labels,comments,isCrossRepository` on stdin and
# prints "<number><TAB><why>" for each one to speak up about, once per PR.
# It never merges anything. NOW (epoch seconds) and HOURS can be set for tests.
set -uo pipefail
gate="$(dirname "$0")/review_gate.sh"
now=${NOW:-$(date +%s)}
limit=$(( now - ${HOURS:-2} * 3600 ))
jq -c --argjson limit "$limit" '.[]
  | select((.updatedAt | fromdate) < $limit)
  | select(.isCrossRepository | not)
  | select(any((.labels // [])[]; .name == "hold") | not)
  | select(any((.comments // [])[]; .body | startswith("<!-- review-stuck-notice -->")) | not)' |
while IFS= read -r pr; do
  number=$(jq -r .number <<<"$pr"); body=$(jq -r '.body // ""' <<<"$pr")
  if [ "$(jq -r .isDraft <<<"$pr")" = true ]; then
    if grep -iqE '^[[:space:]]*Review:[[:space:]]*pending' <<<"$body"; then
      why="it is a draft that still says the review is pending."
    else
      # Probably parked on purpose, so it gets a day instead of two hours.
      [ "$(jq '.updatedAt | fromdate' <<<"$pr")" -lt $(( now - 86400 )) ] || continue
      why="it is a draft nobody has touched for a day."
    fi
  elif [ "$(jq -r '.author.login // ""' <<<"$pr")" = app/dependabot ]; then
    why="it is a version bump whose checks did not pass."
  elif reason=$(printf '%s' "$body" | bash "$gate"); then
    why="its review line is fine but it did not merge. Look at its CI run, or re-run it."
  else
    why=$(head -n1 <<<"$reason").
  fi
  printf '%s\t%s\n' "$number" "$why"
done
