# uc-codeguard — Design-Spec

- **Datum:** 2026-06-02
- **Autor:** United Creation / Andreas Lehnert
- **Status:** Design freigegeben, bereit für Umsetzungsplan
- **Repo (geplant):** `unitedcreation/uc-codeguard` (öffentlich)
- **Lizenz:** MIT (Default, änderbar)

## 1. Zweck & Abgrenzung

uc-codeguard ist ein Claude-Code-Plugin, das den von Claude Code erzeugten Code
**vor dem Deploy** auf Sicherheits- und Qualitätsprobleme prüft. Es ist eine
bewusste **Ergänzung** zum offiziellen Anthropic-Plugin
[`security-guidance`](https://code.claude.com/docs/de/security-guidance) und
**dupliziert dessen Funktionen nicht**.

Das offizielle Plugin deckt bereits ab (automatisch, über Hooks):
- Per-Edit-Mustersuche nach riskanten Aufrufen/Secrets (kein Modellaufruf)
- End-of-Turn-KI-Sicherheitsreview aller Änderungen (Stop-Hook)
- Tiefer agentischer Review bei Commit/Push

uc-codeguard füllt die **drei dokumentierten Lücken** des offiziellen Plugins:

1. **Kein hartes Blockieren** — das offizielle Plugin blockiert nie Schreibvorgänge
   oder Commits (laut Doku). uc-codeguard liefert einen **harten Deploy-Türsteher**.
2. **Keine Code-Qualität / kein „toter Code"** — das offizielle Plugin ist rein
   Security. uc-codeguard ergänzt Dead-Code-/Qualitäts-/Optimierungs-Prüfung.
3. **Keine auf den UC-Stack vorkonfigurierten Regeln** — uc-codeguard liefert
   fertige Regeldateien für Next.js, Astro, WordPress/PHP, Vercel/Supabase.

### Nicht-Ziele (YAGNI)
- Kein Ersatz für das offizielle Plugin (Security-Tiefenreview bleibt dort).
- Kein manueller On-Demand-Tiefenscan-Befehl in v1 (später ergänzbar, war Ansatz B).
- Keine eigene CVE-/Dependency-Prüfung (dafür existiert Yannis'
  `security-audit-agents` und CI-Tools).

## 2. Architektur — drei entkoppelte Ebenen

### Ebene 1 — In-Session Qualitäts-Review (automatisch, KI-getrieben)
Ein `Stop`-Hook startet nach jeder Claude-Session einen **frischen** Claude-Aufruf,
der den Git-Diff der Session auf **toten Code, ungenutzte Importe, Duplikate und
naheliegende Optimierungen** prüft. Befunde werden in die Session zurückgespielt;
Claude bietet Fixes an. Diese Ebene **blockiert nichts** (reines Melden, wie das
offizielle Plugin). Token-Kosten: ein Review-Aufruf pro Session, abschaltbar via
`UC_QUALITY_REVIEW=0`.

### Ebene 2 — UC-Regeldateien (erweitern das offizielle Plugin)
Mitgelieferte Vorlagen, die das **offizielle** `security-guidance`-Plugin
automatisch mitliest, wenn sie unter `.claude/` im Projekt liegen:
- `security-patterns.yaml` — UC-spezifische Secret-/Risiko-Muster
  (Vercel-/Supabase-Keys, WP-`wp-config`-Konstanten, `sk_live_`, `AKIA` …)
- `claude-security-guidance.md` — UC-Bedrohungsmodell & Checkliste für die
  KI-Reviews (Next.js Server Actions, Astro-Endpoints, WP-Nonces/Capabilities,
  Env-Var-Handling).

uc-codeguard erzeugt diese Dateien NICHT selbst zur Laufzeit; es kopiert die
Vorlagen beim Init ins Projekt. Wirkung entsteht nur, wenn das offizielle Plugin
installiert ist.

### Ebene 3 — Harter Deploy-Türsteher (git pre-push-Hook)
Ein deterministischer Secret-Scan (`secret_scan.sh`, nur `git` + `grep`/Regex)
prüft die zu pushenden Commits auf geleakte Secrets/Passwörter. Fund = **Push
blockiert** (Exit-Code ≠ 0). Bewusster Override: `git push --no-verify`. Kein
Token-Verbrauch; greift bei **jedem** Push (auch manuellen, nicht nur Claudes).
Scope der Blockade bewusst eng: nur die deploy-kritische Klasse „hardcodiertes
Secret/Passwort" blockiert — passend zur Entscheidung „nur Kritisches hart
blockieren, mit Override". Qualitäts-/Dead-Code-Funde (Ebene 1) blockieren nie.

### Entkopplung / Resilienz
- Fällt der `claude`-CLI-Aufruf in Ebene 1 aus (kein Login/Netz), läuft Ebene 3
  trotzdem (braucht nur `git`+`grep`). Nie bricht alles gleichzeitig.
- Ebene 3 respektiert bestehende pre-push-Hooks: **anhängen statt überschreiben**.

## 3. Komponenten / Dateistruktur

```
uc-codeguard/                            ← Repo-Wurzel (= Marketplace)
├── .claude-plugin/
│   ├── marketplace.json                 ← macht Repo installierbar
│   └── plugin.json                      ← Name, Version, Autor
├── README.md                            ← Install + Verwendung (Team/Community)
├── LICENSE                              ← MIT
├── hooks/
│   └── hooks.json                       ← registriert Stop-Hook → quality_review.py
├── scripts/
│   ├── quality_review.py                ← Ebene 1
│   ├── secret_scan.sh                   ← Ebene 3 (Scan-Logik)
│   └── pre-push                         ← git-Hook-Vorlage (ruft secret_scan.sh)
├── templates/
│   ├── security-patterns.yaml           ← Ebene 2
│   └── claude-security-guidance.md      ← Ebene 2
└── commands/
    └── uc-secure-init.md                ← /uc-secure-init (Installer)
```

| Komponente | Aufgabe | Abhängigkeit |
|---|---|---|
| `hooks/hooks.json` | „Nach jeder Session `quality_review.py` ausführen" | Claude Code Hooks |
| `quality_review.py` | Session-Diff → frischer Claude-Review (toter Code/ungenutzt/Duplikate/Optimierung) → Befunde in Session | Python 3.8+, `claude` CLI |
| `secret_scan.sh` | Regex-Scan der zu pushenden Commits nach Secret-Mustern; Exit≠0 = blockieren | `git`, `grep` |
| `scripts/pre-push` | git-Hook-Datei, ruft `secret_scan.sh`; wird von Init ins Projekt installiert | git |
| `templates/*.yaml,*.md` | UC-Regeln für das offizielle Plugin | offizielles security-guidance-Plugin |
| `commands/uc-secure-init.md` | `/uc-secure-init`: prüft offizielles Plugin, installiert pre-push-Hook, kopiert Regeldateien nach `.claude/`, ergänzt `.gitignore` | — |

### `/uc-secure-init` — Ablauf
1. Prüfen, ob aktuelles Verzeichnis ein Git-Repo ist (sonst Hinweis + Abbruch der
   Ebene-3-Installation; Ebene 1+2 funktionieren auch ohne).
2. Prüfen, ob offizielles `security-guidance`-Plugin aktiv ist; wenn nicht,
   Installationsanweisung ausgeben.
3. pre-push-Hook installieren (anhängen falls vorhanden), ausführbar machen.
4. `security-patterns.yaml` + `claude-security-guidance.md` nach `.claude/` kopieren
   (vorhandene Dateien nicht überschreiben, stattdessen `.uc-codeguard`-Suffix-Kopie
   ablegen + Hinweis).
5. `.gitignore` um transiente Dateien ergänzen (z.B. Logs).
6. Zusammenfassung ausgeben, was eingerichtet wurde.

## 4. Verteilung & Roll-out

GitHub-Marketplace, öffentlich, Repo `unitedcreation/uc-codeguard`.

Roll-out für neue Nutzer (in README):
1. `/plugin install security-guidance@claude-plugins-official` (offizielle Basis)
2. `/plugin marketplace add unitedcreation/uc-codeguard`
3. `/plugin install uc-codeguard@uc-codeguard`
4. Im Projekt einmalig: `/uc-secure-init`
5. Ab jetzt automatisch.

## 5. Fehlerbehandlung & Edge-Cases
- **Kein Git-Repo:** Ebene 3 wird übersprungen, klarer Hinweis; Ebene 1+2 laufen.
- **`claude` CLI fehlt / kein Login:** Ebene 1 wird übersprungen (Log-Hinweis),
  Ebene 3 unberührt.
- **Bestehender pre-push-Hook:** anhängen, nicht überschreiben.
- **Bestehende Regeldateien:** nicht überschreiben; Kopie mit Suffix + Hinweis.
- **Windows:** `secret_scan.sh` als POSIX-Shell; Hinweis in README zu Git-Bash.
  (Bestätigung der Windows-Strategie im Umsetzungsplan.)
- **False Positives im Secret-Scan:** Override `--no-verify` dokumentiert;
  Muster konservativ wählen (lieber wenige sichere Treffer als viele Fehlalarme).

## 6. Testen
- `secret_scan.sh`: Test-Repo mit (a) sauberem Commit → Exit 0, (b) Commit mit
  `sk_live_…`/Passwort → Exit ≠ 0. Bestehender-Hook-Anhäng-Fall.
- `/uc-secure-init`: Idempotenz (zweimal ausführen schadet nicht), bestehende
  Dateien werden nicht zerstört.
- `quality_review.py`: Diff mit totem Code → Befund; leerer Diff → kein Lärm;
  fehlender `claude`-CLI → sauberes Überspringen.
- Plugin-Installierbarkeit: `marketplace.json`/`plugin.json` valide, Plugin lädt.

## 7. Offene Punkte für den Umsetzungsplan
- Genaues Secret-Muster-Set für `secret_scan.sh` (Balance Treffer/Fehlalarm).
- Konkretes Prompt-Design für `quality_review.py` (knapp, JSON-Verdikt).
- Windows-Kompatibilität pre-push-Hook final festlegen.
- README-Texte für Team & Community.
