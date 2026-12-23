#!/usr/bin/env bash
# SHARED (see .github/workflows/ci.yml): edit in jdbway/HomeLab, then run common/repo-ci/sync.sh.
# Run: bash .github/scripts/test_review_gate.sh
gate="$(dirname "$0")/review_gate.sh"
fail=0
t() { # want name body
  printf '%b' "$3" | "$gate" >/dev/null; rc=$?
  if [ "$rc" = "$1" ]; then echo "ok   $2"; else echo "FAIL $2 (rc=$rc, want $1)"; fail=1; fi
}
t 1 missing          'Summary\nnothing here\n'
t 1 empty            ''
t 1 pending          'x\nReview: pending\n'
t 1 pending-and-done 'Review: done - a\nReview: pending\n'
t 1 template         'Review: <pending | done - who | not needed - reason>\n'
t 1 placeholder      'Review: done - <who reviewed, what happened to findings>\n'
t 1 no-detail        'Review: done\n'
t 1 done-empty       'Review: done -   \n'
t 1 dash-no-detail   'Review: done –\n'
t 1 mid-line         'see Review: done - me\n'
t 0 done             'x\nReview: done - nemotron reviewed, 2 findings fixed\n'
t 0 not-needed       'Review: not needed - docs typo\n'
t 0 case             'review: DONE - jon looked; nothing found\n'
t 0 crlf             'x\r\nReview: not needed - trivial\r\ny\r\n'
t 0 en-dash          'Review: done – claude; fixed\n'

# stuck_prs.sh: which waiting PRs get a comment. 10:00 = now, limit 2 hours.
pr() { # number draft updated label comment body
  jq -nc --argjson n "$1" --argjson d "$2" --arg u "2026-12-12T$3:00Z" --arg l "$4" --arg c "$5" --arg b "$6" \
    '{number:$n,isDraft:$d,updatedAt:$u,body:$b,isCrossRepository:false,labels:(if $l=="" then [] else [{name:$l}] end),comments:(if $c=="" then [] else [{body:$c}] end)}'
}
got=$({
  pr 1 false 07:00 '' '' 'no line'                        # stuck: nobody wrote the line
  pr 2 true  07:00 '' '' $'x\r\nReview: pending\r\n'     # stuck: reviewer never came back
  pr 3 false 07:00 '' '' 'Review: done - a, fixed'        # ready: only waiting for Jon to merge
  pr 10 false 07:00 '' '' 'bump' | jq -c '.author.login="app/dependabot"'  # so is a version bump
  pr 4 false 09:30 '' '' 'no line'                        # still moving
  pr 5 true  07:00 '' '' 'just a draft'                   # parked on purpose
  pr 6 false 07:00 hold '' 'no line'                      # held on purpose
  pr 8 true  07:00 '' '' 'old draft' | sed 's/12-12T07/12-10T07/'  # a draft forgotten for days
  pr 9 false 07:00 '' '' '' | jq -c '.labels=null | .comments=null'  # missing fields are not silence
  pr 7 false 07:00 '' '<!-- review-stuck-notice -->x' ''  # already told
} | jq -s . | NOW=$(date -ud 2026-12-12T10:00:00Z +%s) bash "$(dirname "$0")/stuck_prs.sh" | cut -f1 | xargs)
if [ "$got" = "1 2 8 9" ]; then echo "ok   stuck-prs"; else echo "FAIL stuck-prs (got: $got)"; fail=1; fi
exit $fail
