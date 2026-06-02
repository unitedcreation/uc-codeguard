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

# Preflight: verify PLUGIN_DIR contains all required files before doing any work.
for required in "scripts/pre-push" "templates/security-patterns.yaml" "templates/claude-security-guidance.md"; do
  if [ ! -f "$PLUGIN_DIR/$required" ]; then
    echo "uc-secure-init: PLUGIN_DIR looks wrong — missing $required under '$PLUGIN_DIR'" >&2
    exit 2
  fi
done

GITDIR="$(git rev-parse --git-dir)"
HOOK="$GITDIR/hooks/pre-push"

# 1) Build the hook body with the plugin dir substituted.
TMP_HOOK="$(mktemp)"
trap 'rm -f "$TMP_HOOK"' EXIT
sed "s#__UC_CODEGUARD_DIR__#$PLUGIN_DIR#g" "$PLUGIN_DIR/scripts/pre-push" > "$TMP_HOOK"

if [ ! -f "$HOOK" ]; then
  cp "$TMP_HOOK" "$HOOK"
  echo "uc-secure-init: pre-push gate installed at $HOOK"
elif grep -q "$MARKER" "$HOOK"; then
  echo "uc-secure-init: pre-push gate already present — skipping (idempotent)"
else
  # Existing hook without our marker: append our body, stripping its shebang line.
  {
    echo ""
    echo "# --- $MARKER (appended by uc-secure-init) ---"
    grep -v '^#!/' "$TMP_HOOK"
  } >> "$HOOK"
  echo "uc-secure-init: pre-push gate appended to existing hook at $HOOK"
fi
chmod +x "$HOOK"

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

# 3) Ensure transient state file is gitignored.
# .security-audit-state.json is written by the official security-guidance plugin, not by uc-codeguard
touch .gitignore
grep -q '\.security-audit-state\.json' .gitignore 2>/dev/null || \
  printf '\n# uc-codeguard transient\n.security-audit-state.json\n' >> .gitignore

# 4) Summary + reminder.
echo ""
echo "uc-secure-init: done. For full security depth (layer 2), install the official plugin:"
echo "  /plugin install security-guidance@claude-plugins-official"
exit 0
