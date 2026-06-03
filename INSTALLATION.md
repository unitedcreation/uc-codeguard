# uc-codeguard – Komplette Installations- & Verwendungsanleitung

**uc-codeguard ist ein Sicherheits- und Qualitäts-Plugin für Claude Code: Es verhindert, dass Geheimnisse wie API-Keys oder Passwörter versehentlich nach GitHub gepusht werden, und prüft den geschriebenen Code zusätzlich auf Schwachstellen und unsaubere Stellen.**

Diese Anleitung führt dich **von null bis „läuft"** – inklusive des offiziellen
Claude-`security-guidance`-Plugins, auf dem uc-codeguard aufbaut. Sie ist
bewusst Schritt für Schritt geschrieben, auch für Nicht-Entwickler.

> **Kurzfassung für Eilige** (Details siehe unten):
> ```
> /plugin install security-guidance@claude-plugins-official
> /reload-plugins
> /plugin marketplace add unitedcreation/uc-codeguard
> /plugin install uc-codeguard@uc-codeguard
> /reload-plugins
> ```
> Dann pro Projekt einmal: `/uc-secure-init`

---

## Inhalt

1. [Was wird hier installiert?](#1-was-wird-hier-installiert)
2. [Voraussetzungen](#2-voraussetzungen)
3. [Schritt 1 – Offizielles security-guidance-Plugin installieren](#3-schritt-1--offizielles-security-guidance-plugin-installieren)
4. [Schritt 2 – uc-codeguard installieren](#4-schritt-2--uc-codeguard-installieren)
5. [Schritt 3 – Plugin im Projekt einrichten (/uc-secure-init)](#5-schritt-3--plugin-im-projekt-einrichten-uc-secure-init)
6. [Schritt 4 – Funktioniert es? (Selbsttest)](#6-schritt-4--funktioniert-es-selbsttest)
7. [Was ab jetzt automatisch passiert](#7-was-ab-jetzt-automatisch-passiert)
8. [Wenn ein Push blockiert wird](#8-wenn-ein-push-blockiert-wird)
9. [Konfiguration & eigene Regeln](#9-konfiguration--eigene-regeln)
10. [Team-Rollout](#10-team-rollout)
11. [Deaktivieren / Deinstallieren](#11-deaktivieren--deinstallieren)
12. [Fehlersuche (Troubleshooting)](#12-fehlersuche-troubleshooting)
13. [FAQ](#13-faq)

---

## 1. Was wird hier installiert?

Zwei Plugins, die zusammenarbeiten:

| Plugin | Wer | Aufgabe |
|--------|-----|---------|
| **security-guidance** | Anthropic (offiziell) | Findet & fixt Sicherheitslücken im Code, während Claude schreibt (Injection, unsichere APIs, Secrets …). Läuft automatisch über Hooks. |
| **uc-codeguard** | United Creation (dieses Repo) | Ergänzt 3 Lücken des offiziellen Plugins: **(1)** harter Push-Türsteher gegen geleakte Secrets, **(2)** Dead-Code-/Qualitäts-Review, **(3)** vorkonfigurierte UC-Regeln (Next.js/Astro/WordPress/Vercel). |

**Wichtig:** uc-codeguard **ersetzt** das offizielle Plugin nicht – es **baut darauf
auf**. Ebene 2 von uc-codeguard (die UC-Regeln) wirkt nur, wenn das offizielle
Plugin installiert ist. Installiere deshalb **beide**.

---

## 2. Voraussetzungen

Bitte vorher sicherstellen:

- **Claude Code** ist installiert (Desktop-App, CLI oder IDE-Extension), Version **2.1.144 oder neuer**.
  - Version prüfen: in Claude Code `/status` eingeben, oder im Terminal `claude --version`.
- **Python 3.8 oder neuer** auf dem Rechner.
  - Prüfen: im Terminal `python3 --version` eingeben.
- **Git** ist installiert (für den Push-Türsteher).
  - Prüfen: `git --version`.
- **`claude`-CLI im PATH** (für den Qualitäts-Review von uc-codeguard).
  - Prüfen: `claude --version`.
- Du arbeitest in einem **Projektordner mit Code** (kein leerer Ordner), idealerweise einem **Git-Repository**.

> 💡 Wenn du etwas davon nicht hast: Claude Code installieren über
> <https://claude.com/claude-code>. Python gibt es über <https://www.python.org/downloads/>.

---

## 3. Schritt 1 – Offizielles security-guidance-Plugin installieren

Alle folgenden Befehle tippst du **direkt in Claude Code** (nicht ins normale Terminal).

1. Plugin installieren:
   ```
   /plugin install security-guidance@claude-plugins-official
   ```
   - Du wirst nach einem **Bereich (Scope)** gefragt. Wähle **„User"** (Benutzerbereich),
     damit es in **jedem** Projekt auf deinem Rechner aktiv ist.

   > ⚠️ Falls die Meldung kommt, dass der Marketplace nicht gefunden wird, führe zuerst aus:
   > ```
   > /plugin marketplace add anthropics/claude-plugins-official
   > ```
   > und wiederhole dann den `install`-Befehl.

2. Plugin in der laufenden Sitzung aktivieren (ohne Neustart):
   ```
   /reload-plugins
   ```

3. Fertig. Das offizielle Plugin läuft ab jetzt automatisch – es gibt **keinen**
   Befehl, den du dir merken musst. Es prüft Claudes Code-Änderungen bei jeder
   Bearbeitung, am Ende jeder Sitzung und bei jedem Commit/Push.

> 📄 Offizielle Doku: <https://code.claude.com/docs/de/security-guidance>

---

## 4. Schritt 2 – uc-codeguard installieren

Ebenfalls in Claude Code eingeben:

1. UC-Marketplace hinzufügen:
   ```
   /plugin marketplace add unitedcreation/uc-codeguard
   ```

2. Plugin installieren:
   ```
   /plugin install uc-codeguard@uc-codeguard
   ```
   - Auch hier **„User"**-Bereich wählen, damit es überall verfügbar ist.

3. Aktivieren:
   ```
   /reload-plugins
   ```

Ab jetzt steht in jedem Projekt der Befehl **`/uc-secure-init`** zur Verfügung,
und der automatische Qualitäts-Review (Ebene 1) läuft nach jeder Sitzung.

---

## 5. Schritt 3 – Plugin im Projekt einrichten (/uc-secure-init)

Der harte Push-Türsteher (Ebene 3) und die UC-Regeln (Ebene 2) müssen **einmal
pro Projekt** eingerichtet werden.

1. Öffne Claude Code **im Projektordner**, z. B. im Terminal:
   ```bash
   cd ~/pfad/zu/deinem/projekt
   claude
   ```
2. In Claude Code eingeben:
   ```
   /uc-secure-init
   ```
3. Das richtet automatisch ein:
   - ✅ einen **git pre-push-Hook** (`secret_scan.sh`) – der Türsteher
   - ✅ die Regeldateien `.claude/security-patterns.yaml` und
     `.claude/claude-security-guidance.md` (vom offiziellen Plugin mitgelesen)
   - ✅ einen Eintrag in `.gitignore`

> 🔁 Der Befehl ist **idempotent**: Du kannst ihn gefahrlos mehrfach ausführen.
> Bestehende Hooks werden **ergänzt, nie überschrieben**. Falls schon eine
> `security-patterns.yaml` existiert, legt er eine `*.uc-codeguard`-Vergleichskopie
> daneben, statt deine Datei zu überschreiben.

> ℹ️ Kein Git-Repo? Dann meldet der Befehl das und richtet nur die Teile ein,
> die ohne Git funktionieren. Für den Push-Türsteher brauchst du ein Git-Repo
> (`git init` anlegen, dann `/uc-secure-init` erneut).

---

## 6. Schritt 4 – Funktioniert es? (Selbsttest)

So prüfst du, dass der Türsteher wirklich greift. Im **Terminal** im Projektordner:

```bash
# Eine Datei mit einem (Fake-)Secret anlegen und committen
echo 'const key = "sk_live_test1234567890ABCDEF";' > _gate_test.js
git add _gate_test.js
git commit -m "gate test"

# Push versuchen -> sollte BLOCKIERT werden
git push
```

Erwartung: Der Push wird abgewiesen mit einer Meldung wie
`Push blocked by uc-codeguard. Remove the secret(s) above, or override with: git push --no-verify`.

Aufräumen:
```bash
git reset --hard HEAD~1   # den Test-Commit rückgängig machen
rm -f _gate_test.js
```

> Wenn der Push **nicht** blockiert wurde: siehe [Fehlersuche](#12-fehlersuche-troubleshooting).

---

## 7. Was ab jetzt automatisch passiert

| Ebene | Wann | Was |
|-------|------|-----|
| **1 – Qualität** | nach jeder Claude-Sitzung | Claude prüft die geänderten Dateien auf **toten Code, ungenutzte Importe, Duplikate, Optimierungen** und meldet Befunde in der Sitzung. *(Kostet pro Lauf etwas Token – wie das offizielle Plugin. Abschaltbar, siehe unten.)* |
| **2 – Security-Tiefe** | bei jeder Bearbeitung / Sitzung / Commit | Das **offizielle** Plugin nutzt zusätzlich die UC-Regeln aus `.claude/`. |
| **3 – Push-Türsteher** | bei `git push` | **Deterministischer Secret-Scan**. Findet er ein geleaktes Secret/Passwort → **Push blockiert**. Greift bei **jedem** Push (auch deinen eigenen). |

---

## 8. Wenn ein Push blockiert wird

Das ist **gewollt** – der Türsteher hat ein mögliches Secret gefunden.

1. **Normalfall:** Entferne das Secret aus dem Code (lade es stattdessen aus einer
   Umgebungsvariablen / `.env`), committe erneut und pushe.
2. **Du bist sicher, dass es KEIN echtes Secret ist** (z. B. ein Beispiel/Testwert):
   du kannst den Türsteher bewusst übergehen:
   ```bash
   git push --no-verify
   ```
   ⚠️ Nur verwenden, wenn du wirklich sicher bist – `--no-verify` umgeht den Schutz.

---

## 9. Konfiguration & eigene Regeln

### Qualitäts-Review (Ebene 1) abschalten
Setze die Umgebungsvariable:
```bash
export UC_QUALITY_REVIEW=0
```
(in deine Shell-Konfiguration eintragen, z. B. `~/.zshrc`, wenn dauerhaft).

### Eigene Secret-Muster ergänzen (Ebene 2)
Bearbeite im Projekt `.claude/security-patterns.yaml`. Beispiel:
```yaml
patterns:
  - rule_name: meine_interne_api
    substrings: ["mycorp_live_"]
    reminder: "Internen API-Key aus dem Secret-Manager laden, nicht inline."
```
Diese Datei liest das **offizielle** Plugin automatisch mit.

### Eigene Sicherheits-Guidance (Ebene 2)
Bearbeite `.claude/claude-security-guidance.md` – beschreibe dein Bedrohungsmodell
in einfacher Sprache. Auch diese liest das offizielle Plugin mit.

---

## 10. Team-Rollout

Damit **alle** im Team beide Plugins automatisch bekommen, sobald sie ein Projekt
klonen, trage sie in die eingecheckte Projekt-Konfiguration ein:

`.claude/settings.json` (ins Repo committen):
```json
{
  "enabledPlugins": {
    "security-guidance@claude-plugins-official": true,
    "uc-codeguard@uc-codeguard": true
  }
}
```

Jedes Team-Mitglied muss den UC-Marketplace einmalig kennen
(`/plugin marketplace add unitedcreation/uc-codeguard`) und im Projekt
`/uc-secure-init` ausführen (für den lokalen git-Hook).

> 🏢 Organisationsweit lässt sich `enabledPlugins` auch über **verwaltete
> Einstellungen** (Managed Settings) durch einen Admin erzwingen.

---

## 11. Deaktivieren / Deinstallieren

**Ebene 1 (Qualitäts-Review) abschalten:** `export UC_QUALITY_REVIEW=0`

**uc-codeguard pausieren / entfernen** (in Claude Code):
```
/plugin disable uc-codeguard@uc-codeguard
/plugin uninstall uc-codeguard@uc-codeguard
```

**Push-Türsteher aus einem Projekt entfernen:** lösche bzw. bereinige
`.git/hooks/pre-push` im Projekt.

**Offizielles Plugin** analog:
```
/plugin disable security-guidance@claude-plugins-official
/plugin uninstall security-guidance@claude-plugins-official
```
(oder einzelne Ebenen per Umgebungsvariablen, siehe offizielle Doku).

---

## 12. Fehlersuche (Troubleshooting)

| Problem | Ursache / Lösung |
|---------|------------------|
| Push wird **nicht** blockiert | Läuft der Hook? Prüfe, ob `.git/hooks/pre-push` existiert und ausführbar ist. Sonst `/uc-secure-init` erneut ausführen. Der Türsteher braucht ein **Git-Repo**. |
| Qualitäts-Review (Ebene 1) erscheint nicht | Brauchst die **`claude`-CLI** im PATH und ein **Git-Repo**. Logdatei prüfen: `~/.claude/uc-codeguard.log`. |
| „secret_scan.sh not found" beim Push | Der Hook wurde manuell (ohne `/uc-secure-init`) installiert. Setze `export UC_CODEGUARD_DIR=/pfad/zum/uc-codeguard-plugin`, oder führe `/uc-secure-init` aus. |
| Offizielle Regeln (Ebene 2) wirken nicht | Ist das **offizielle** `security-guidance`-Plugin installiert? Liegen `.claude/security-patterns.yaml` und `.claude/claude-security-guidance.md` im Projekt? |
| Marketplace nicht gefunden | Erst `/plugin marketplace add anthropics/claude-plugins-official` bzw. `... unitedcreation/uc-codeguard`, dann installieren. |
| Plugin lädt nach Install nicht | `/reload-plugins` ausführen oder Claude Code neu starten. |
| **GitHub blockiert deinen eigenen Push** mit „Push cannot contain secrets" | GitHubs Server-Scanner schlägt an. Echtes Secret entfernen; falls Fehlalarm (z. B. Testdaten), über den von GitHub angezeigten „Allow secret"-Link freigeben. |

---

## 13. FAQ

**Brauche ich beide Plugins?**
Für den vollen Funktionsumfang ja. uc-codeguard Ebene 2 setzt das offizielle Plugin
voraus. Ebene 1 (Qualität) und Ebene 3 (Push-Türsteher) funktionieren auch allein.

**Kostet das Geld / Token?**
Die Mustersuche (Ebene 2 Per-Edit) und der Push-Türsteher (Ebene 3) kosten **nichts**.
Der KI-Qualitäts-Review (Ebene 1) und die KI-Reviews des offiziellen Plugins
verbrauchen Modell-Nutzung wie jede andere Claude-Anfrage. Ebene 1 abschaltbar via
`UC_QUALITY_REVIEW=0`.

**Funktioniert es unter Windows?**
Ebene 1 und 2 ja. Der git-Hook (Ebene 3) ist ein POSIX-Shell-Skript – unter Windows
am zuverlässigsten in **Git Bash** / WSL.

**Werden meine bestehenden git-Hooks zerstört?**
Nein. `/uc-secure-init` **ergänzt** bestehende pre-push-Hooks, statt sie zu überschreiben.

**Wo ist der Quellcode?**
<https://github.com/unitedcreation/uc-codeguard> · Lizenz: MIT · Autor: United Creation
