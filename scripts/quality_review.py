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

def in_git_repo(cwd):
    try:
        out = subprocess.run(
            ["git", "rev-parse", "--is-inside-work-tree"],
            cwd=cwd, capture_output=True, text=True, timeout=10
        )
        return out.returncode == 0 and out.stdout.strip() == "true"
    except (OSError, subprocess.SubprocessError):
        return False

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
    if proc.returncode != 0:
        log(f"claude review exited {proc.returncode}: {proc.stderr.strip()[:200]}")
        return ""
    return proc.stdout.strip()

def main():
    if os.environ.get("UC_QUALITY_REVIEW") == "0":
        log("disabled via UC_QUALITY_REVIEW=0"); return 0
    stdin_text = sys.stdin.read() if not sys.stdin.isatty() else ""
    cwd = parse_cwd(stdin_text) or os.getcwd()
    if not in_git_repo(cwd):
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
