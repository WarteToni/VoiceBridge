#!/usr/bin/env python3
"""Install and enable the VoiceBridge one-shot translation rule in Karabiner-Elements."""

import json
import os
import shutil
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
RULE_SRC = REPO_ROOT / "docs" / "karabiner-voicebridge.json"
KARABINER_DIR = Path.home() / ".config" / "karabiner"
ASSETS_DIR = KARABINER_DIR / "assets" / "complex_modifications"
KARABINER_JSON = KARABINER_DIR / "karabiner.json"

RULE_MARKER = "VoiceBridge"


def main() -> None:
    if not RULE_SRC.exists():
        raise FileNotFoundError(f"Missing rule file: {RULE_SRC}")

    rule_doc = json.loads(RULE_SRC.read_text(encoding="utf-8"))
    new_rules = rule_doc.get("rules", [])
    if not new_rules:
        raise ValueError("No rules found in karabiner-voicebridge.json")

    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(RULE_SRC, ASSETS_DIR / "voicebridge.json")
    print(f"Copied rule asset to {ASSETS_DIR / 'voicebridge.json'}")

    if not KARABINER_JSON.exists():
        print("karabiner.json not found yet; creating default structure.")
        config = {
            "global": {"show_in_menu_bar": True},
            "profiles": [
                {
                    "name": "Default profile",
                    "selected": True,
                    "complex_modifications": {"rules": []},
                }
            ],
        }
    else:
        backup_path = KARABINER_DIR / "karabiner.json.bak-voicebridge"
        if not backup_path.exists():
            shutil.copy2(KARABINER_JSON, backup_path)
            print(f"Backed up existing karabiner.json to {backup_path}")
        config = json.loads(KARABINER_JSON.read_text(encoding="utf-8"))

    profiles = config.get("profiles", [])
    if not profiles:
        profiles = [
            {
                "name": "Default profile",
                "selected": True,
                "complex_modifications": {"rules": []},
            }
        ]
        config["profiles"] = profiles

    target_profile = next((p for p in profiles if p.get("selected")), profiles[0])
    cm = target_profile.setdefault("complex_modifications", {})
    existing_rules = cm.setdefault("rules", [])

    # Idempotently replace any previous VoiceBridge rule
    filtered = [
        r for r in existing_rules if RULE_MARKER not in str(r.get("description", ""))
    ]
    filtered.extend(new_rules)
    cm["rules"] = filtered

    tmp_path = KARABINER_JSON.with_suffix(".json.tmp")
    tmp_path.write_text(json.dumps(config, ensure_ascii=False, indent=4) + "\n", encoding="utf-8")
    os.replace(tmp_path, KARABINER_JSON)

    print(
        f"Enabled VoiceBridge rule in Karabiner profile '{target_profile.get('name')}' "
        f"(total complex rules: {len(filtered)})."
    )


if __name__ == "__main__":
    main()
