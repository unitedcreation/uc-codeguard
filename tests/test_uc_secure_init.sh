#!/usr/bin/env bash
# tests/test_uc_secure_init.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"
INIT="$HERE/../scripts/uc-secure-init.sh"
PLUGIN_DIR="$(cd "$HERE/.." && pwd)"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cd "$WORK"; git init -q

bash "$INIT" "$PLUGIN_DIR" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "0" "init succeeds in git repo"
[ -f .git/hooks/pre-push ]; assert_eq "$?" "0" "pre-push installed"
[ -x .git/hooks/pre-push ]; assert_eq "$?" "0" "pre-push executable"
grep -q "$PLUGIN_DIR" .git/hooks/pre-push; assert_eq "$?" "0" "plugin dir substituted"
[ -f .claude/security-patterns.yaml ]; assert_eq "$?" "0" "patterns copied"
[ -f .claude/claude-security-guidance.md ]; assert_eq "$?" "0" "guidance copied"

# Idempotency: second run must not error or duplicate the hook body
bash "$INIT" "$PLUGIN_DIR" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "0" "second run ok"
COUNT="$(grep -c "uc-codeguard hard gate" .git/hooks/pre-push || true)"
assert_eq "$COUNT" "1" "hook not duplicated"

# Existing template file is preserved, not overwritten
echo "MINE" > .claude/security-patterns.yaml
bash "$INIT" "$PLUGIN_DIR" >/dev/null 2>&1
assert_eq "$(cat .claude/security-patterns.yaml)" "MINE" "existing file preserved"
[ -f .claude/security-patterns.yaml.uc-codeguard ]; assert_eq "$?" "0" "sidecar written"
echo "ALL PASS"
