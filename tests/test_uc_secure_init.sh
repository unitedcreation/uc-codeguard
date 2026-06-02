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

# Preflight: bad PLUGIN_DIR exits 2
WORK_PRE="$(mktemp -d)"; trap 'rm -rf "$WORK_PRE"' EXIT
( cd "$WORK_PRE"; git init -q; bash "$INIT" "/nonexistent/plugin/dir" >/dev/null 2>&1; echo "rc_preflight=$?" )
PRE_OUT="$( cd "$WORK_PRE"; bash "$INIT" "/nonexistent/plugin/dir" 2>/dev/null; echo "rc=$?" )"
assert_eq "$(echo "$PRE_OUT" | grep -o 'rc=.')" "rc=2" "bad plugin dir exits 2"

# Foreign existing hook: our gate is appended, content preserved, and idempotent
WORK2="$(mktemp -d)"; trap 'rm -rf "$WORK2"' EXIT
APPEND_OUT="$(
  cd "$WORK2"
  git init -q
  printf '#!/bin/sh\necho existing-hook\nexit 0\n' > .git/hooks/pre-push
  chmod +x .git/hooks/pre-push
  # First install: should append
  bash "$INIT" "$PLUGIN_DIR" >/dev/null 2>&1
  grep -q "existing-hook" .git/hooks/pre-push; echo "rc_preserve=$?"
  grep -q "uc-codeguard hard gate" .git/hooks/pre-push; echo "rc_marker=$?"
  # Second install: must NOT append again
  bash "$INIT" "$PLUGIN_DIR" >/dev/null 2>&1
  echo "appends=$(grep -c 'appended by uc-secure-init' .git/hooks/pre-push)"
)"
assert_eq "$(echo "$APPEND_OUT" | grep -o 'rc_preserve=.')"  "rc_preserve=0" "foreign hook content preserved"
assert_eq "$(echo "$APPEND_OUT" | grep -o 'rc_marker=.')"    "rc_marker=0"   "uc-codeguard marker present"
assert_eq "$(echo "$APPEND_OUT" | grep -o 'appends=.')"      "appends=1"     "separator appended exactly once"

echo "ALL PASS"
