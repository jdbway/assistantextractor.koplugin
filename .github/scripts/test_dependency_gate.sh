#!/usr/bin/env bash
# SHARED (see .github/workflows/ci.yml): edit in jdbway/HomeLab, then run common/repo-ci/sync.sh.
# Run: bash .github/scripts/test_dependency_gate.sh
gate="$(dirname "$0")/dependency_gate.sh"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
# Fake API: issue 541 blocked by open 559; 7 blocked by a closed one (prints nothing); 99 errors.
cat > "$tmp/api" <<'F'
#!/usr/bin/env bash
case "$1" in
  */issues/541/*) echo 559 ;;
  */issues/99/*) exit 1 ;;
  *) : ;;
esac
F
chmod +x "$tmp/api"
fail=0
t() { # want name body
  out=$(printf '%b' "$3" | REPO=o/r DEP_GATE_API="$tmp/api" "$gate" 2>/dev/null); rc=$?
  if [ "$rc" = "$1" ]; then echo "ok   $2"; else echo "FAIL $2 (rc=$rc, want $1: $out)"; fail=1; fi
}
t 0 no-refs        'Related: #541, see #559\n'
t 1 fixes-blocked  'Fixes #541\n'
t 1 part-of        'x\r\nPart of #541, stacked on #557\r\n'
t 1 closes-colon   'closes: #541\n'
t 0 closed-blocker 'Resolves #7\n'
t 0 api-error      'Fixes #99\n'
t 1 one-of-many    'Fixes #7\nFixes #541\n'
t 0 mention-only   'blocked work on #541 is elsewhere\n'
out=$(printf 'Fixes #541\n' | REPO=o/r DEP_GATE_API="$tmp/api" "$gate")
case "$out" in *"#541 is blocked by #559"*) echo "ok   message";; *) echo "FAIL message: $out"; fail=1;; esac
exit $fail
