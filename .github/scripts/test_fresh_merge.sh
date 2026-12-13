#!/usr/bin/env bash
# SHARED (see .github/workflows/ci.yml): edit in jdbway/HomeLab, then run common/repo-ci/sync.sh.
# Run: bash .github/scripts/test_fresh_merge.sh  (local git only, gh is faked)
script="$(cd "$(dirname "$0")" && pwd)/fresh_merge.sh"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
g() { git -c user.name=t -c user.email=t@t -c init.defaultBranch=main "$@"; }
setup() {
  rm -rf "$tmp/o" "$tmp/w" "$tmp/c"
  g init -q --bare "$tmp/o"
  g clone -q "$tmp/o" "$tmp/w" 2>/dev/null; cd "$tmp/w"
  echo a >a; echo b >b; g add .; g commit -qm base; g push -q origin HEAD:main
  BASE0=$(git rev-parse HEAD)
  g checkout -qb pr; echo pr >>b; g commit -qam pr; PRHEAD=$(git rev-parse HEAD)
  g push -q origin HEAD:refs/pull/7/head
  g checkout -q main
  g clone -q "$tmp/o" "$tmp/c" 2>/dev/null
  # fake gh: reports the PR head, records the merge call
  cat >"$tmp/gh" <<G
#!/usr/bin/env bash
case "\$1 \$2" in
  "pr view") echo $PRHEAD ;;
  "pr merge") echo "\$*" >"$tmp/merged" ;;
esac
G
  chmod +x "$tmp/gh"; rm -f "$tmp/merged"
}
run() { local b=$1; shift; (cd "$tmp/c" && GH="$tmp/gh" GITHUB_REPOSITORY=x/y bash "$script" 7 "$b" "${HEAD_ARG:-$PRHEAD}" "$@" >/dev/null 2>&1); }
t() { if [ "$2" = "$1" ]; then echo "ok   $3"; else echo "FAIL $3 (rc=$2, want $1)"; fail=1; fi; }

setup; run "$BASE0" false; t 0 $? "main unchanged: merges without re-running checks"
[ -f "$tmp/merged" ] && grep -q -- "--match-head-commit $PRHEAD" "$tmp/merged" || { echo "FAIL merge call"; fail=1; }

setup; (cd "$tmp/w" && echo a2 >a && g commit -qam other && g push -q origin HEAD:main)
run "$BASE0" true; t 0 $? "main moved, combined checks pass: merges"

setup; (cd "$tmp/w" && echo a2 >a && g commit -qam other && g push -q origin HEAD:main)
run "$BASE0" false; t 1 $? "main moved, combined checks fail: not merged"
[ -f "$tmp/merged" ] && { echo "FAIL merged despite failing checks"; fail=1; }

setup; (cd "$tmp/w" && echo clash >>b && g commit -qam clash && g push -q origin HEAD:main)
run "$BASE0" true; t 2 $? "conflict with main: not merged"
[ -f "$tmp/merged" ] && { echo "FAIL merged despite conflict"; fail=1; }
setup; HEAD_ARG=0000000 run "$BASE0" true; t 3 $? "newer push than the tested head: not merged"
[ -f "$tmp/merged" ] && { echo "FAIL merged a head the checks never saw"; fail=1; }

setup; (cd "$tmp/w" && echo a2 >a && g commit -qam other && g push -q origin HEAD:main)
run "" false; t 1 $? "no tested base and main moved: re-tests, failing checks block"
[ -f "$tmp/merged" ] && { echo "FAIL merged with unknown tested base"; fail=1; }

setup; (cd "$tmp/c" && git remote set-url origin "$tmp/missing")
run "$BASE0" true; t 1 $? "cannot read main: not merged"
[ -f "$tmp/merged" ] && { echo "FAIL merged without reading main"; fail=1; }
exit $fail
