---
description: Richtet uc-codeguard im aktuellen Projekt ein (Push-Gate + UC-Regeldateien)
---

Führe den uc-codeguard-Installer für das aktuelle Projekt aus:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/uc-secure-init.sh" "${CLAUDE_PLUGIN_ROOT}"
```

Berichte dem Nutzer anschließend in einfachen Worten:
1. Ob der Push-Türsteher (pre-push-Hook) installiert wurde.
2. Ob die UC-Regeldateien nach `.claude/` kopiert wurden (oder als `.uc-codeguard`-Kopie, falls schon vorhanden — dann auf den Unterschied hinweisen).
3. Den Hinweis, das offizielle Plugin zu installieren, falls noch nicht geschehen: `/plugin install security-guidance@claude-plugins-official`.

Wenn das Verzeichnis kein Git-Repo ist, erkläre dem Nutzer, dass der Push-Türsteher ein Git-Repo braucht, und biete an, mit `git init` eines anzulegen.
