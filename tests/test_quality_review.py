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

def test_in_git_repo(monkeypatch):
    class R:
        def __init__(self, rc, out): self.returncode=rc; self.stdout=out
    monkeypatch.setattr(qr.subprocess, "run", lambda *a, **k: R(0, "true\n"))
    assert qr.in_git_repo("/x") is True
    monkeypatch.setattr(qr.subprocess, "run", lambda *a, **k: R(128, ""))
    assert qr.in_git_repo("/x") is False

def test_run_review_returns_empty_on_nonzero_returncode(monkeypatch):
    class R:
        def __init__(self): self.returncode=1; self.stdout="garbage"; self.stderr="boom"
    monkeypatch.setattr(qr.subprocess, "run", lambda *a, **k: R())
    assert qr.run_review("x") == ""
