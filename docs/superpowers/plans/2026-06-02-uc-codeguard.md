# uc-codeguard Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a shareable Claude Code plugin (`uc-codeguard`) that complements the official `security-guidance` plugin with a hard pre-push secret gate, an in-session dead-code/quality review, and pre-configured UC rule files.

**Architecture:** Three decoupled layers. Layer 1 = a `Stop` hook running a Claude-driven quality review (Python, zero-install). Layer 2 = template rule files (`security-patterns.yaml`, `claude-security-guidance.md`) that the *official* plugin auto-reads. Layer 3 = a deterministic `git pre-push` secret scanner (POSIX shell, `git`+`grep` only) that blocks pushes on leaked secrets, overridable with `--no-verify`. A `/uc-secure-init` command (backed by `scripts/uc-secure-init.sh`) installs layers 2+3 into a project.

**Tech Stack:** Claude Code plugin format (`.claude-plugin/`), POSIX shell, Python 3.8+ stdlib, JSON/YAML/Markdown config. Tests: plain bash assertion scripts for shell, `pytest` (stdlib only) for Python.

---

## File Structure

```
uc-codeguard/
├── .claude-plugin/
│   ├── marketplace.json          # makes the repo installable as a marketplace
│   └── plugin.json               # plugin name, version, author
├── README.md                     # install + usage (team/community)
├── LICENSE                       # MIT
├── hooks/
│   └── hooks.json                # registers Stop hook -> quality_review.py
├── scripts/
│   ├── secret_scan.sh            # Layer 3 scan logic (pure git+grep)
│   ├── pre-push                  # git hook template, calls secret_scan.sh
│   ├── quality_review.py         # Layer 1 in-session quality review
│   └── uc-secure-init.sh         # installer invoked by the slash command
├── templates/
│   ├── security-patterns.yaml    # Layer 2 UC secret/risk patterns
│   └── claude-security-guidance.md  # Layer 2 UC threat model
├── commands/
│   └── uc-secure-init.md         # /uc-secure-init slash command
└── tests/
    ├── lib.sh                    # tiny bash assert helpers
    ├── test_secret_scan.sh
    ├── test_uc_secure_init.sh
    ├── test_quality_review.py
    └── test_plugin_metadata.py
```

Responsibilities are split by layer so each file does one thing. Shell scripts stay dependency-free; the only token-spending component is `quality_review.py`.

---

## Task 1: Repo scaffolding + valid plugin metadata

**Files:**
- Create: `.claude-plugin/plugin.json`
- Create: `.claude-plugin/marketplace.json`
- Create: `LICENSE`
- Test: `tests/test_plugin_metadata.py`

- [ ] **Step 1: Write the failing test**

```python
# tests/test_plugin_metadata.py
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def _load(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return json.load(f)

def test_plugin_json_has_required_fields():
    data = _load(".claude-plugin/plugin.json")
    assert data["name"] == "uc-codeguard"
    assert "version" in data and data["version"]
    assert "description" in data and data["description"]
    assert data["author"]["name"]

def test_marketplace_lists_plugin():
    data = _load(".claude-plugin/marketplace.json")
    assert data["name"] == "uc-codeguard"
    names = [p["name"] for p in data["plugins"]]
    assert "uc-codeguard" in names
    src = next(p["source"] for p in data["plugins"] if p["name"] == "uc-codeguard")
    assert src in ("./", ".")
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd uc-codeguard && python3 -m pytest tests/test_plugin_metadata.py -v`
Expected: FAIL (files do not exist → FileNotFoundError)

- [ ] **Step 3: Create the metadata files**

```json
// .claude-plugin/plugin.json
{
  "name": "uc-codeguard",
  "version": "0.1.0",
  "description": "Hard pre-push secret gate + in-session dead-code/quality review. Complements the official security-guidance plugin.",
  "author": { "name": "United Creation", "url": "https://unitedcreation.de" }
}
```

```json
// .claude-plugin/marketplace.json
{
  "name": "uc-codeguard",
  "owner": { "name": "United Creation" },
  "plugins": [
    {
      "name": "uc-codeguard",
      "source": "./",
      "description": "Hard pre-push secret gate + in-session dead-code/quality review."
    }
  ]
}
```

```text
// LICENSE  (MIT — fill year 2026, copyright United Creation)
MIT License

Copyright (c) 2026 United Creation

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 -m pytest tests/test_plugin_metadata.py -v`
Expected: PASS (2 passed)

- [ ] **Step 5: Commit**

```bash
git add .claude-plugin/plugin.json .claude-plugin/marketplace.json LICENSE tests/test_plugin_metadata.py
git commit -m "feat: plugin + marketplace metadata, MIT license"
```

---

## Task 2: Layer 3 — secret_scan.sh (the hard gate logic)

**Files:**
- Create: `scripts/secret_scan.sh`
- Create: `tests/lib.sh`
- Test: `tests/test_secret_scan.sh`

Design: `secret_scan.sh [GIT_RANGE]` runs `git diff` for the range (default `HEAD`), looks only at **added** lines (those starting with `+`), and matches them against a curated pattern list. Prints offending file:line + rule name to stderr. Exit 0 = clean, exit 1 = secret found, exit 2 = usage/git error. Placeholders (`process.env`, `import.meta.env`, `your_`, `xxx`, `changeme`, `example`, `<`, empty value) are excluded to reduce false positives.

- [ ] **Step 1: Write the assert helper**

```bash
# tests/lib.sh
assert_eq() { # actual expected message
  if [ "$1" != "$2" ]; then
    echo "FAIL: $3 (got '$1', expected '$2')" >&2
    exit 1
  fi
  echo "ok: $3"
}
```

- [ ] **Step 2: Write the failing test**

```bash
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
"$SCAN" "HEAD~0..HEAD" >/dev/null 2>&1 || true
git diff-tree --no-commit-id HEAD >/dev/null 2>&1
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

echo "ALL PASS"
```

- [ ] **Step 3: Run test to verify it fails**

Run: `bash tests/test_secret_scan.sh`
Expected: FAIL (secret_scan.sh missing → non-zero / "No such file")

- [ ] **Step 4: Implement secret_scan.sh**

```bash
#!/usr/bin/env bash
# scripts/secret_scan.sh — deterministic leaked-secret scanner for uc-codeguard.
# Usage: secret_scan.sh [GIT_RANGE]   (default: HEAD)
set -u
RANGE="${1:-HEAD}"

if ! git rev-parse --git-dir >/dev/null 2>&1; then
  echo "secret_scan: not a git repository" >&2
  exit 2
fi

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
EXCLUDE='process\.env|import\.meta\.env|os\.environ|getenv|your_|YOUR_|xxx|XXX|changeme|CHANGEME|example|EXAMPLE|placeholder|<[^>]+>'

FOUND=0
while IFS='|' read -r name regex; do
  [ -z "$name" ] && continue
  HITS="$(printf '%s\n' "$ADDED" | grep -E "$regex" | grep -Ev "$EXCLUDE")" || true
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
```

- [ ] **Step 5: Make executable and run test to verify it passes**

Run: `chmod +x scripts/secret_scan.sh && bash tests/test_secret_scan.sh`
Expected: lines ending in "ok:" then `ALL PASS`

- [ ] **Step 6: Commit**

```bash
git add scripts/secret_scan.sh tests/lib.sh tests/test_secret_scan.sh
git commit -m "feat: deterministic secret scanner (layer 3 gate logic)"
```

---

## Task 3: Layer 3 — pre-push hook template

**Files:**
- Create: `scripts/pre-push`
- Test: extend `tests/test_secret_scan.sh` is enough for scan logic; add a focused range-from-stdin test inline here.
- Test: `tests/test_pre_push.sh`

Design: a git pre-push hook reads stdin lines `<local_ref> <local_sha> <remote_ref> <remote_sha>`, computes the range to scan (all commits for a new branch where remote_sha is zeros, else `remote_sha..local_sha`), and calls `secret_scan.sh`. It resolves `secret_scan.sh` relative to the uc-codeguard install path recorded at init time via the `UC_CODEGUARD_DIR` placeholder, which `uc-secure-init.sh` substitutes.

- [ ] **Step 1: Write the failing test**

```bash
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

# Point the hook at the real scanner for this test.
export UC_CODEGUARD_DIR="$HERE/.."
# New-branch push (remote zeros): clean -> exit 0
echo "refs/heads/main $LOCAL_SHA refs/heads/main $ZERO" | bash "$HOOK"; rc=$?
assert_eq "$rc" "0" "clean new-branch push passes"

# Add a leak, push existing branch -> exit 1
PREV="$LOCAL_SHA"
echo 'token = "ghp_0123456789abcdef012345"' >> a.txt
git add a.txt; git commit -qm "leak"
NEW="$(git rev-parse HEAD)"
echo "refs/heads/main $NEW refs/heads/main $PREV" | bash "$HOOK"; rc=$?
assert_eq "$rc" "1" "leak blocks push"
echo "ALL PASS"
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bash tests/test_pre_push.sh`
Expected: FAIL (pre-push missing)

- [ ] **Step 3: Implement scripts/pre-push**

```bash
#!/usr/bin/env bash
# scripts/pre-push — uc-codeguard hard gate. Installed into .git/hooks/pre-push.
# UC_CODEGUARD_DIR is substituted to the plugin path at install time.
set -u
UC_DIR="${UC_CODEGUARD_DIR:-__UC_CODEGUARD_DIR__}"
SCAN="$UC_DIR/scripts/secret_scan.sh"
ZERO="0000000000000000000000000000000000000000"

if [ ! -x "$SCAN" ] && [ ! -f "$SCAN" ]; then
  echo "uc-codeguard: secret_scan.sh not found at $SCAN — skipping gate" >&2
  exit 0
fi

STATUS=0
while read -r local_ref local_sha remote_ref remote_sha; do
  [ -z "${local_sha:-}" ] && continue
  [ "$local_sha" = "$ZERO" ] && continue   # branch deletion, nothing to scan
  if [ "$remote_sha" = "$ZERO" ]; then
    RANGE="$local_sha"                      # new branch: scan all reachable commits
  else
    RANGE="$remote_sha..$local_sha"
  fi
  bash "$SCAN" "$RANGE" || STATUS=1
done
exit "$STATUS"
```

- [ ] **Step 4: Run test to verify it passes**

Run: `bash tests/test_pre_push.sh`
Expected: `ALL PASS`

- [ ] **Step 5: Commit**

```bash
git add scripts/pre-push tests/test_pre_push.sh
git commit -m "feat: pre-push hook wiring (layer 3)"
```

---

## Task 4: Installer — uc-secure-init.sh

**Files:**
- Create: `scripts/uc-secure-init.sh`
- Test: `tests/test_uc_secure_init.sh`

Design: idempotent installer run inside a target project. It (1) verifies git repo, (2) installs the pre-push hook — substituting `UC_CODEGUARD_DIR` to the absolute plugin dir, appending to an existing hook instead of overwriting, (3) copies the two template files into `.claude/` without overwriting (existing → write `<name>.uc-codeguard` beside it + notice), (4) appends transient entries to `.gitignore`. Plugin dir is passed as `$1` (the command provides `${CLAUDE_PLUGIN_ROOT}`); defaults to the script's own parent.

- [ ] **Step 1: Write the failing test**

```bash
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bash tests/test_uc_secure_init.sh`
Expected: FAIL (installer missing)

- [ ] **Step 3: Implement scripts/uc-secure-init.sh**

```bash
#!/usr/bin/env bash
# scripts/uc-secure-init.sh — install uc-codeguard layers 2+3 into the current project.
# Usage: uc-secure-init.sh [PLUGIN_DIR]
set -u
PLUGIN_DIR="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
MARKER="uc-codeguard hard gate"

if ! git rev-parse --git-dir >/dev/null 2>&1; then
  echo "uc-secure-init: not a git repository. Layer 3 (push gate) needs git." >&2
  echo "Layers 1+2 still work; run this again inside a git repo to add the gate." >&2
  exit 1
fi
GITDIR="$(git rev-parse --git-dir)"
HOOK="$GITDIR/hooks/pre-push"

# 1) Build the hook body with the plugin dir substituted.
TMP_HOOK="$(mktemp)"
sed "s#__UC_CODEGUARD_DIR__#$PLUGIN_DIR#g" "$PLUGIN_DIR/scripts/pre-push" > "$TMP_HOOK"

if [ ! -f "$HOOK" ]; then
  cp "$TMP_HOOK" "$HOOK"
elif ! grep -q "$MARKER" "$HOOK"; then
  # Append our gate to an existing hook (preserve theirs).
  { echo ""; echo "# --- $MARKER (appended by uc-secure-init) ---"; \
    grep -v '^#!/' "$TMP_HOOK"; } >> "$HOOK"
fi
chmod +x "$HOOK"
rm -f "$TMP_HOOK"
echo "uc-secure-init: pre-push gate installed at $HOOK"

# 2) Copy template rule files into .claude/ without overwriting.
mkdir -p .claude
for f in security-patterns.yaml claude-security-guidance.md; do
  SRC="$PLUGIN_DIR/templates/$f"
  DST=".claude/$f"
  if [ ! -f "$DST" ]; then
    cp "$SRC" "$DST"
    echo "uc-secure-init: wrote $DST"
  else
    cp "$SRC" "$DST.uc-codeguard"
    echo "uc-secure-init: $DST exists — wrote $DST.uc-codeguard for comparison"
  fi
done

# 3) Ensure transient ignores.
touch .gitignore
grep -q '^\.security-audit-state.json$' .gitignore 2>/dev/null || \
  printf '\n# uc-codeguard transient\n.security-audit-state.json\n' >> .gitignore

# 4) Remind about the official plugin (layer 2 needs it).
echo ""
echo "uc-secure-init: done. For full security depth (layer 2), install the official plugin:"
echo "  /plugin install security-guidance@claude-plugins-official"
exit 0
```

- [ ] **Step 4: Run test to verify it passes**

Run: `chmod +x scripts/uc-secure-init.sh && bash tests/test_uc_secure_init.sh`
Expected: `ALL PASS`

- [ ] **Step 5: Commit**

```bash
git add scripts/uc-secure-init.sh tests/test_uc_secure_init.sh
git commit -m "feat: idempotent project installer (/uc-secure-init backend)"
```

---

## Task 5: Layer 1 — quality_review.py (testable core)

**Files:**
- Create: `scripts/quality_review.py`
- Test: `tests/test_quality_review.py`

Design: pure, unit-testable functions plus a thin `main()`. The script reads the Stop-hook JSON from stdin (for `cwd`), gathers `git diff HEAD` (uncommitted tracked changes as the session proxy), and if there is a diff and the `claude` CLI is available, calls `claude -p <prompt>` and prints the findings to stdout (non-blocking, informational). If no git / no diff / no `claude` CLI, it exits 0 silently (logged to `~/.claude/uc-codeguard.log`). Looping/auto-fix is intentionally out of scope for v1.

- [ ] **Step 1: Write the failing test**

```python
# tests/test_quality_review.py
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "scripts"))
import quality_review as qr

def test_should_skip_on_empty_diff():
    assert qr.should_skip("") is True
    assert qr.should_skip("   \n  ") is True
    assert qr.should_skip("+ real change") is False

def test_build_prompt_contains_diff_and_focus():
    p = qr.build_review_prompt("+ const unused = 1;")
    assert "+ const unused = 1;" in p
    for kw in ("toter Code", "ungenutzte", "Duplikate"):
        assert kw in p

def test_claude_available_uses_which(monkeypatch):
    monkeypatch.setattr(qr.shutil, "which", lambda name: "/usr/bin/claude")
    assert qr.claude_available() is True
    monkeypatch.setattr(qr.shutil, "which", lambda name: None)
    assert qr.claude_available() is False

def test_parse_cwd_from_hook_input():
    assert qr.parse_cwd('{"cwd": "/tmp/proj"}') == "/tmp/proj"
    assert qr.parse_cwd("not json") is None
    assert qr.parse_cwd("{}") is None
```

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 -m pytest tests/test_quality_review.py -v`
Expected: FAIL (module not found / functions undefined)

- [ ] **Step 3: Implement scripts/quality_review.py**

```python
#!/usr/bin/env python3
"""uc-codeguard Layer 1: in-session dead-code/quality review (non-blocking)."""
import json, os, shutil, subprocess, sys, datetime

LOG = os.path.expanduser("~/.claude/uc-codeguard.log")

def log(msg):
    try:
        with open(LOG, "a", encoding="utf-8") as f:
            f.write(f"{datetime.datetime.now().isoformat()} {msg}\n")
    except OSError:
        pass

def parse_cwd(stdin_text):
    try:
        data = json.loads(stdin_text)
    except (ValueError, TypeError):
        return None
    cwd = data.get("cwd") if isinstance(data, dict) else None
    return cwd or None

def claude_available():
    return shutil.which("claude") is not None

def should_skip(diff):
    return not diff or not diff.strip()

def get_diff(cwd):
    try:
        out = subprocess.run(
            ["git", "diff", "HEAD"], cwd=cwd, capture_output=True, text=True, timeout=30
        )
        return out.stdout if out.returncode == 0 else ""
    except (OSError, subprocess.SubprocessError):
        return ""

def build_review_prompt(diff):
    return (
        "Du bist ein Code-Qualitäts-Reviewer. Prüfe AUSSCHLIESSLICH den folgenden "
        "Git-Diff auf: toter Code, ungenutzte Importe/Variablen, Duplikate und "
        "naheliegende Optimierungen. Gib eine knappe Liste konkreter Befunde mit "
        "Datei und Zeile zurück. Wenn nichts zu beanstanden ist, antworte exakt "
        "'KEINE BEFUNDE'. Keine Sicherheits-Themen (das macht ein anderes Plugin).\n\n"
        f"```diff\n{diff}\n```"
    )

def run_review(prompt):
    proc = subprocess.run(
        ["claude", "-p", prompt], capture_output=True, text=True, timeout=180
    )
    return proc.stdout.strip()

def main():
    if os.environ.get("UC_QUALITY_REVIEW") == "0":
        log("disabled via UC_QUALITY_REVIEW=0"); return 0
    stdin_text = sys.stdin.read() if not sys.stdin.isatty() else ""
    cwd = parse_cwd(stdin_text) or os.getcwd()
    if not os.path.isdir(os.path.join(cwd, ".git")):
        log(f"no git repo at {cwd}, skip"); return 0
    if not claude_available():
        log("claude CLI not found, skip"); return 0
    diff = get_diff(cwd)
    if should_skip(diff):
        log("empty diff, skip"); return 0
    try:
        findings = run_review(build_review_prompt(diff))
    except (OSError, subprocess.SubprocessError) as e:
        log(f"review failed: {e}"); return 0
    if findings and "KEINE BEFUNDE" not in findings:
        print("\n🧹 uc-codeguard Qualitäts-Review:\n" + findings)
    return 0

if __name__ == "__main__":
    sys.exit(main())
```

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 -m pytest tests/test_quality_review.py -v`
Expected: PASS (4 passed)

- [ ] **Step 5: Commit**

```bash
git add scripts/quality_review.py tests/test_quality_review.py
git commit -m "feat: in-session quality review core (layer 1)"
```

---

## Task 6: Register the Stop hook

**Files:**
- Create: `hooks/hooks.json`
- Test: `tests/test_plugin_metadata.py` (extend with a hook-config check)

- [ ] **Step 1: Add failing test to test_plugin_metadata.py**

```python
def test_hooks_register_stop():
    data = _load("hooks/hooks.json")
    assert "Stop" in data["hooks"]
    cmd = json.dumps(data["hooks"]["Stop"])
    assert "quality_review.py" in cmd
    assert "CLAUDE_PLUGIN_ROOT" in cmd
```

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 -m pytest tests/test_plugin_metadata.py::test_hooks_register_stop -v`
Expected: FAIL (hooks/hooks.json missing)

- [ ] **Step 3: Create hooks/hooks.json**

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "python3 \"${CLAUDE_PLUGIN_ROOT}/scripts/quality_review.py\""
          }
        ]
      }
    ]
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 -m pytest tests/test_plugin_metadata.py -v`
Expected: PASS (all)

- [ ] **Step 5: Commit**

```bash
git add hooks/hooks.json tests/test_plugin_metadata.py
git commit -m "feat: register Stop hook for quality review"
```

---

## Task 7: Layer 2 — template rule files

**Files:**
- Create: `templates/security-patterns.yaml`
- Create: `templates/claude-security-guidance.md`
- Test: `tests/test_plugin_metadata.py` (extend: YAML parses if PyYAML present, else structural check; markdown non-empty)

- [ ] **Step 1: Add failing test**

```python
def test_templates_present_and_nonempty():
    for rel in ("templates/security-patterns.yaml", "templates/claude-security-guidance.md"):
        with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
            assert f.read().strip(), f"{rel} empty"

def test_patterns_yaml_has_patterns_key():
    with open(os.path.join(ROOT, "templates/security-patterns.yaml"), encoding="utf-8") as f:
        text = f.read()
    assert "patterns:" in text
    assert "rule_name:" in text
```

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 -m pytest tests/test_plugin_metadata.py -k templates -v`
Expected: FAIL (files missing)

- [ ] **Step 3: Create templates/security-patterns.yaml**

```yaml
# uc-codeguard — UC-spezifische Per-Edit-Muster für das offizielle security-guidance-Plugin.
# Liegt nach /uc-secure-init unter .claude/security-patterns.yaml.
patterns:
  - rule_name: vercel_or_generic_secret_inline
    regex: "(SECRET|TOKEN|API[_-]?KEY|PASSWORD)\\s*[:=]\\s*['\"][^'\"]{8,}['\"]"
    reminder: "Hardcodiertes Secret. Aus Vercel-/Supabase-Env laden, nicht inline."
  - rule_name: supabase_service_role
    substrings: ["service_role", "SUPABASE_SERVICE_ROLE_KEY"]
    reminder: "Supabase service_role-Key nie im Client-Code verwenden."
  - rule_name: wp_config_constant
    regex: "define\\(\\s*['\"](DB_PASSWORD|AUTH_KEY|SECURE_AUTH_KEY)['\"]"
    paths: ["**/wp-config*.php"]
    reminder: "wp-config-Secrets gehören nicht ins Repo."
  - rule_name: next_public_secret_leak
    regex: "NEXT_PUBLIC_[A-Z_]*(SECRET|KEY|TOKEN|PASSWORD)"
    reminder: "NEXT_PUBLIC_* ist im Browser sichtbar — keine Secrets so benennen."
```

- [ ] **Step 4: Create templates/claude-security-guidance.md**

```markdown
# UC-Sicherheits-Guidance (uc-codeguard)

Zusätzlicher Kontext für die KI-Reviews des offiziellen security-guidance-Plugins.
Liegt nach /uc-secure-init unter `.claude/claude-security-guidance.md`.

## Allgemein
- Secrets ausschließlich aus Umgebungsvariablen laden (Vercel/Supabase/`.env`), nie inline.
- `NEXT_PUBLIC_*` / `PUBLIC_*` sind clientseitig sichtbar — niemals Secrets so präfixen.

## Next.js (App Router)
- Server Actions und Route Handler: Eingaben validieren, Auth vor jedem DB-Zugriff prüfen.
- Keine Service-Keys in Client Components oder `use client`-Dateien.

## Astro
- `.astro`-Endpoints (`/pages/api`): Methoden whitelisten, Eingaben validieren.
- Server-only Secrets nicht über `import.meta.env.PUBLIC_*` ausgeben.

## WordPress / PHP
- Nonces (`wp_verify_nonce`) und Capability-Checks (`current_user_can`) vor Schreib-Aktionen.
- `$wpdb`-Queries immer mit `$wpdb->prepare()`; Ausgaben mit `esc_html`/`esc_attr` escapen.
```

- [ ] **Step 5: Run test to verify it passes**

Run: `python3 -m pytest tests/test_plugin_metadata.py -k templates -v`
Expected: PASS

- [ ] **Step 6: Commit**

```bash
git add templates/ tests/test_plugin_metadata.py
git commit -m "feat: UC rule templates (layer 2)"
```

---

## Task 8: /uc-secure-init slash command

**Files:**
- Create: `commands/uc-secure-init.md`

The command is a thin wrapper that runs the installer script with the plugin root and reports the outcome. No automated test (it is a Claude-instruction file); verified manually in Task 9.

- [ ] **Step 1: Create commands/uc-secure-init.md**

```markdown
---
description: Richtet uc-codeguard im aktuellen Projekt ein (Push-Gate + UC-Regeldateien)
---

Führe den uc-codeguard-Installer für das aktuelle Projekt aus:

\`\`\`bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/uc-secure-init.sh" "${CLAUDE_PLUGIN_ROOT}"
\`\`\`

Berichte dem Nutzer anschließend in einfachen Worten:
1. Ob der Push-Türsteher (pre-push-Hook) installiert wurde.
2. Ob die UC-Regeldateien nach `.claude/` kopiert wurden (oder als `.uc-codeguard`-Kopie,
   falls schon vorhanden — dann auf den Unterschied hinweisen).
3. Den Hinweis, das offizielle Plugin zu installieren, falls noch nicht geschehen:
   `/plugin install security-guidance@claude-plugins-official`.

Wenn das Verzeichnis kein Git-Repo ist, erkläre dem Nutzer, dass der Push-Türsteher
ein Git-Repo braucht, und biete an, mit `git init` eines anzulegen.
```

- [ ] **Step 2: Commit**

```bash
git add commands/uc-secure-init.md
git commit -m "feat: /uc-secure-init slash command"
```

---

## Task 9: README + manual end-to-end verification

**Files:**
- Create: `README.md`

- [ ] **Step 1: Write README.md**

Cover: what it is, the three layers, prerequisites (official plugin, Python 3.8+, git), install (marketplace add + plugin install), `/uc-secure-init`, how the gate behaves + `--no-verify` override, `UC_QUALITY_REVIEW=0` to disable layer 1, troubleshooting (`~/.claude/uc-codeguard.log`), and that it complements (not replaces) the official plugin. Base the prose on the spec §1–§4 and the existing draft README content patterns.

- [ ] **Step 2: Run the full test suite**

Run:
```bash
python3 -m pytest tests/ -v
bash tests/test_secret_scan.sh
bash tests/test_pre_push.sh
bash tests/test_uc_secure_init.sh
```
Expected: all pass.

- [ ] **Step 3: Manual smoke test in a scratch repo**

```bash
TMP=$(mktemp -d) && cd "$TMP" && git init -q
bash /path/to/uc-codeguard/scripts/uc-secure-init.sh /path/to/uc-codeguard
echo 'k="sk_live_zzzzzzzzzzzzzzzz"' > leak.js && git add . && git commit -qm x
git remote add origin "$TMP/remote.git" && git init --bare -q remote.git
git push origin main    # expect: BLOCKED by uc-codeguard
git push origin main --no-verify   # expect: succeeds (override)
```
Expected: first push blocked, override succeeds.

- [ ] **Step 4: Commit**

```bash
git add README.md
git commit -m "docs: README for install + usage"
```

---

## Task 10: Publish (gated on user go-ahead)

> Do NOT push to GitHub without explicit user confirmation — this is the outward-facing, hard-to-reverse step. Andreas chose a public repo; confirm at execution time.

- [ ] **Step 1: Create the public repo and push**

```bash
cd /path/to/uc-codeguard
gh repo create unitedcreation/uc-codeguard --public --source=. --remote=origin --push
```

- [ ] **Step 2: Verify install path works**

In a fresh Claude Code session:
```
/plugin marketplace add unitedcreation/uc-codeguard
/plugin install uc-codeguard@uc-codeguard
```
Expected: plugin installs and loads.

---

## Self-Review (completed)

- **Spec coverage:** Layer 1 → Task 5+6; Layer 2 → Task 7; Layer 3 → Task 2+3; installer/`/uc-secure-init` → Task 4+8; distribution → Task 1 (metadata) + Task 10; error/edge cases (no git, no claude CLI, existing hook, existing files) → covered by Task 4 + Task 5 logic and tests; README/roll-out → Task 9. All spec §2–§5 requirements map to a task.
- **Placeholder scan:** No TBD/TODO; every code step shows full code. `__UC_CODEGUARD_DIR__` is an intentional substitution token, defined and replaced in Task 4.
- **Type/name consistency:** `secret_scan.sh` range arg, `UC_CODEGUARD_DIR` env/token, function names (`should_skip`, `build_review_prompt`, `claude_available`, `parse_cwd`, `get_diff`) match between Task 5 implementation and `tests/test_quality_review.py`. Hook command path `${CLAUDE_PLUGIN_ROOT}/scripts/quality_review.py` matches the created file location.
```
