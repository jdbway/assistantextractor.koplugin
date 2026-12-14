#!/usr/bin/env bash
# SHARED (see ci.yml). The checks every PR runs, and fresh_merge.sh runs again
# on top of the current default branch: the gate's own tests, then this repo's
# checks in .github/scripts/ci_checks.sh if it has any. Run from the repo root.
set -uo pipefail
rc=0

# Secret scan on the new commits only (never the whole history: old findings
# are handled by rotation/scrub, not by CI). GITLEAKS_RANGE may be passed in
# explicitly; otherwise the range is inferred. Values are never printed
# (--redact), the download is checksum-pinned, and GH_TOKEN is unset so a
# tampered download cannot use it. Guard failures exit 1 on purpose: a wrong
# range must never look like a clean pass.
GITLEAKS="$(command -v gitleaks || true)"
if [ -z "$GITLEAKS" ]; then
  GL_VERSION=8.30.1
  GL_SHA256=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
  GL_DIR="$(mktemp -d)"
  curl -sSfL "https://github.com/gitleaks/gitleaks/releases/download/v${GL_VERSION}/gitleaks_${GL_VERSION}_linux_x64.tar.gz" \
    -o "$GL_DIR/gl.tar.gz" \
    || { echo "gitleaks download failed" >&2; exit 1; }
  echo "$GL_SHA256  $GL_DIR/gl.tar.gz" | sha256sum -c - >/dev/null \
    || { echo "gitleaks checksum mismatch" >&2; exit 1; }
  tar xzf "$GL_DIR/gl.tar.gz" -C "$GL_DIR" gitleaks
  GITLEAKS="$GL_DIR/gitleaks"
fi
if [ -n "${GITLEAKS_RANGE:-}" ]; then
  RANGE="$GITLEAKS_RANGE"
elif git rev-parse -q --verify HEAD^2 >/dev/null 2>&1; then
  RANGE="HEAD^1..HEAD^2"
elif git rev-parse -q --verify HEAD^1 >/dev/null 2>&1; then
  # PR checkouts are merge commits; fresh_merge fast-forwards land here, where
  # the range is only the last commit — safe, because the checks job already
  # scanned every commit of that same PR head in its own run.
  RANGE="HEAD^1..HEAD"
else
  RANGE=""   # a repo's first commit: scan everything (it is tiny)
fi
# Only a shallow clone can have a range end without a parent; a full clone
# whose HEAD^1 is the repo's first commit is fine and must not error.
if [ -n "$RANGE" ] && [ "$(git rev-parse --is-shallow-repository 2>/dev/null || echo true)" = "true" ]; then
  for e in HEAD^2 HEAD^1; do
    if git rev-parse -q --verify "$e" >/dev/null 2>&1 && ! git rev-parse -q --verify "$e^" >/dev/null 2>&1; then
      echo "gitleaks: $e is a shallow boundary — the checks job must fetch full history (fetch-depth: 0)" >&2
      exit 1
    fi
  done
fi
if [ -n "$RANGE" ]; then
  N=$(git rev-list --count "$RANGE" 2>/dev/null) \
    || { echo "gitleaks: bad range $RANGE" >&2; exit 1; }
  [ "$N" -gt 0 ] \
    || { echo "gitleaks: range $RANGE resolves to 0 commits — refusing to report an empty pass" >&2; exit 1; }
  echo "gitleaks: scanning $N commit(s) in $RANGE"
  env -u GH_TOKEN "$GITLEAKS" detect -c .github/scripts/gitleaks.toml --verbose --redact --log-opts="$RANGE" || rc=1
else
  env -u GH_TOKEN "$GITLEAKS" detect -c .github/scripts/gitleaks.toml --verbose --redact || rc=1
fi

bash .github/scripts/test_review_gate.sh || rc=1
bash .github/scripts/test_fresh_merge.sh || rc=1
if [ -f .github/scripts/ci_checks.sh ]; then
  bash .github/scripts/ci_checks.sh || rc=1
else
  echo "no .github/scripts/ci_checks.sh: only the gate's own tests ran"
fi
exit $rc
