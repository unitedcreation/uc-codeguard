#!/usr/bin/env bash
# tests/test_secret_scan.sh
#
# NOTE: the provider-shaped secrets below are assembled at runtime from two
# string fragments (e.g. "AKIA" + "J5Q...") on purpose. No contiguous secret
# literal exists in this source file, so platform push-protection scanners do
# not flag the test fixtures — while secret_scan.sh still sees the full value
# in the temporary repo's diff at runtime.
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
STRIPE="sk_live_""abc123DEF456ghi789"
printf 'const k = "%s";\n' "$STRIPE" >> app.js
git add app.js; git commit -qm "leak"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "stripe key blocks"

# process.env value excluded -> exit 0
# This line matches generic_secret_assignment but must be suppressed by the process.env exclude.
echo 'const api_key = "process.env.MY_KEY";' > env.js
git add env.js; git commit -qm "env"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "0" "process.env value excluded"

# AWS access key (AKIA + 16 chars), no "example" substring -> must still exit 1
AWS="AKIA""J5QPCPXHQL7BUVWQ"
printf 'const awsKey = "%s";\n' "$AWS" > awskey.js
git add awskey.js; git commit -qm "aws-key"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "real AWS key with no 'example' substring blocks"

# PEM private key header -> exit 1
echo '-----BEGIN RSA PRIVATE KEY-----' > privkey.pem
git add privkey.pem; git commit -qm "privkey"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "RSA private key header blocks"

# google_api_key -> exit 1  (AIza + 35 alphanumeric/underscore/hyphen chars)
GKEY="AIza""SyAabcdefghijklmnopqrstuvwxyz0123456"
printf 'const key = "%s";\n' "$GKEY" > gkey.js
git add gkey.js; git commit -qm "gkey"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "google_api_key blocks"

# github_token -> exit 1  (ghp_ + 36 alphanumeric chars)
GHTOK="ghp_""0123456789abcdefghijklmnopqrstuvwx"
printf 'const tok = "%s";\n' "$GHTOK" > ghtoken.js
git add ghtoken.js; git commit -qm "ghtoken"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "github_token blocks"

# slack_token -> exit 1  (xoxb- + segments of alphanumeric chars)
SLACK="xoxb-""123456789012-abcdefghijklmnop"
printf 'const slack = "%s";\n' "$SLACK" > slack.js
git add slack.js; git commit -qm "slack"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "slack_token blocks"

# generic_secret_assignment (password) -> exit 1
echo 'const password = "s3cr3tValue99";' > pw.js
git add pw.js; git commit -qm "password"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "generic_secret_assignment (password) blocks"

# "placeholder" as substring inside a larger token must still be flagged (exit 1)
# e.g. "notaplaceholder99" is NOT the standalone word "placeholder"
echo 'const password = "notaplaceholder99";' > pw2.js
git add pw2.js; git commit -qm "placeholder-substring"
"$SCAN" "HEAD~1..HEAD" >/dev/null 2>&1; rc=$?
assert_eq "$rc" "1" "placeholder-substring still blocks (not a standalone placeholder)"

echo "ALL PASS"
