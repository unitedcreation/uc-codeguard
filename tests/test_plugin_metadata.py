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

def test_hooks_register_stop():
    data = _load("hooks/hooks.json")
    assert "Stop" in data["hooks"]
    cmd = json.dumps(data["hooks"]["Stop"])
    assert "quality_review.py" in cmd
    assert "CLAUDE_PLUGIN_ROOT" in cmd

def test_templates_present_and_nonempty():
    for rel in ("templates/security-patterns.yaml", "templates/claude-security-guidance.md"):
        with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
            assert f.read().strip(), f"{rel} empty"

def test_patterns_yaml_has_patterns_key():
    with open(os.path.join(ROOT, "templates/security-patterns.yaml"), encoding="utf-8") as f:
        text = f.read()
    assert "patterns:" in text
    assert "rule_name:" in text
