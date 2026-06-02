#!/usr/bin/env bash
# tests/test_pre_push.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"
HOOK="$HERE/../scripts/pre-push"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cd "$WORK"; git init -q; git config user.email t@t.de; git config user.name t
echo "ok" > a.txt; git add a.txt; git commit -qm "c1"
ZERO="0000000000000000000000000000000000000000"
LOCAL_SHA="$(git rev-parse HEAD)"

export UC_CODEGUARD_DIR="$HERE/.."
# New-branch push (remote zeros), clean content -> exit 0
echo "refs/heads/main $LOCAL_SHA refs/heads/main $ZERO" | bash "$HOOK"; rc=$?
assert_eq "$rc" "0" "clean new-branch push passes"

# Existing-branch push with a leak -> exit 1
PREV="$LOCAL_SHA"
echo 'token = "ghp_0123456789abcdefghijklmnopqrstuvwx"' >> a.txt
git add a.txt; git commit -qm "leak"
NEW="$(git rev-parse HEAD)"
echo "refs/heads/main $NEW refs/heads/main $PREV" | bash "$HOOK"; rc=$?
assert_eq "$rc" "1" "leak blocks push"

# New-branch push that CONTAINS a leak in history -> exit 1 (empty-tree scan)
echo "refs/heads/feat $NEW refs/heads/feat $ZERO" | bash "$HOOK"; rc=$?
assert_eq "$rc" "1" "new-branch full-content scan catches leak"

echo "ALL PASS"
