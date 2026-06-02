#!/usr/bin/env bash
# scripts/secret_scan.sh — deterministic leaked-secret scanner for uc-codeguard.
# Usage: secret_scan.sh [GIT_RANGE]   (default: HEAD)
set -u
RANGE="${1:-HEAD}"

if ! git rev-parse --git-dir >/dev/null 2>&1; then
  echo "secret_scan: not a git repository" >&2
  exit 2
fi

if ! git rev-parse "$RANGE" >/dev/null 2>&1; then
  echo "secret_scan: invalid git range '$RANGE'" >&2
  exit 2
fi

# NOTE: binary files are not scanned (text-diff approach).
# Added lines only (strip the leading '+', skip the +++ file header).
ADDED="$(git diff "$RANGE" 2>/dev/null | grep -E '^\+' | grep -Ev '^\+\+\+')" || true

# Curated patterns: "rule_name|regex"
PATTERNS='
stripe_live_key|sk_live_[0-9A-Za-z]{10,}
stripe_test_key|sk_test_[0-9A-Za-z]{10,}
aws_access_key|AKIA[0-9A-Z]{16}
google_api_key|AIza[0-9A-Za-z_-]{35}
github_token|gh[pousr]_[0-9A-Za-z]{20,}
github_pat|github_pat_[0-9A-Za-z_]{20,}
slack_token|xox[baprs]-[0-9A-Za-z-]{10,}
private_key_block|-----BEGIN [A-Z ]*PRIVATE KEY-----
generic_secret_assignment|(password|passwd|pwd|secret|api[_-]?key|access[_-]?token|auth[_-]?token)["'"'"' ]*[:=][ ]*["'"'"'][^"'"'"']{6,}["'"'"']
'

# Excludes that mark obvious placeholders / env references.
EXCLUDE='process\.env|import\.meta\.env|os\.environ|getenv|your_|\bYOUR_|\bxxx\b|\bXXX\b|changeme|CHANGEME|\bexample\b|\bEXAMPLE\b|\bplaceholder\b|<[^>]+>'

FOUND=0
while IFS='|' read -r name regex; do
  [ -z "$name" ] && continue
  HITS="$(printf '%s\n' "$ADDED" | grep -E -- "$regex" | grep -Ev -- "$EXCLUDE")" || true
  if [ -n "$HITS" ]; then
    echo "secret_scan: possible leaked secret ($name)" >&2
    printf '%s\n' "$HITS" | sed 's/^/  > /' >&2
    FOUND=1
  fi
done <<EOF
$PATTERNS
EOF

if [ "$FOUND" -ne 0 ]; then
  echo "" >&2
  echo "Push blocked by uc-codeguard. Remove the secret(s) above, or override with: git push --no-verify" >&2
  exit 1
fi
exit 0
