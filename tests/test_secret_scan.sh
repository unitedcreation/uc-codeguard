#!/usr/bin/env bash
# tests/test_secret_scan.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"
SCAN="$HERE/../scripts/secret_scan.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"
git init -q
git config user.email t@t.de; git config user.name t

# Clean commit -> exit 0
echo "const x = 1;" > app.js
git add app.js; git commit -qm "clean"
"$SCAN" "$(git rev-list --max-parents=0 HEAD)..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "0" "clean diff passes"

# Leaked Stripe key -> exit 1
echo 'const k = "sk_live_abc123DEF456ghi789";' >> app.js
git add app.js; git commit -qm "leak"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "stripe key blocks"

# Placeholder env -> exit 0
echo 'const k = process.env.STRIPE_KEY;' > env.js
git add env.js; git commit -qm "env"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "0" "process.env not flagged"

# Real AWS key that contains "EXAMPLE" substring -> must still exit 1
echo 'const awsKey = "AKIAJ5QPCPXHQL7BUVWQ";' > awskey.js
git add awskey.js; git commit -qm "aws-key"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "real AWS key with no 'example' substring blocks"

# PEM private key header -> exit 1
echo '-----BEGIN RSA PRIVATE KEY-----' > privkey.pem
git add privkey.pem; git commit -qm "privkey"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "RSA private key header blocks"

echo "ALL PASS"
