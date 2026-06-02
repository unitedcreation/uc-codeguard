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
