import json
import re
import unittest
from pathlib import Path


class InterfaceSyncPolicyTests(unittest.TestCase):
    def test_runtime_allowlist_matches_reviewed_scope(self):
        root = Path(__file__).resolve().parents[1]
        audit = json.loads((root / "docs/AccountWide-cvar-audit.json").read_text(encoding="utf-8"))
        approved = {r["name"]: r for r in audit["rows"] if r["recommendation"] == "keep-approved"}
        text = (root / "WhatevrInterfaceSync.lua").read_text(encoding="utf-8")
        registry = text.split("local policies = {", 1)[1].split("\n}", 1)[0]
        names = re.findall(r'name="([^"]+)"', registry)
        self.assertEqual(len(names), 79)
        self.assertEqual(set(names), set(approved))
        removed_frames = {
            r["name"] for r in audit["rows"]
            if r["group"] == "raidFrames"
            and r["name"] not in {"threatWarning", "noBuffDebuffFilterOnTarget"}
        }
        self.assertTrue(set(names).isdisjoint(removed_frames))
        removed_pvp = {
            r["name"] for r in audit["rows"]
            if r["group"] in {"arenaFrames", "battlefieldMap"}
            or r["name"] in {"showHonorAsExperience", "calendarShowBattlegrounds"}
        }
        self.assertEqual(len(removed_pvp), 13)
        self.assertTrue(set(names).isdisjoint(removed_pvp))
        for forbidden in ("EditModeManagerFrame", "C_EditMode", "CompactPartyFrame", "CompactRaidFrame", "EDIT_MODE_LAYOUTS_UPDATED", "BattlefieldMapFrame", "Blizzard_BattlefieldMap"):
            self.assertNotIn(forbidden, text)
        self.assertEqual(registry.count('mode="capture-whutevr"'), 4)
        self.assertEqual(registry.count('mode="merge-seen"'), 2)
        for line in registry.splitlines():
            if 'mode="capture-whutevr"' in line:
                self.assertNotIn("seed=", line)
        for key, value in {
            "calendarShowResets": "1", "dragonRidingRacesFilter": "1",
            "showTamersWQ": "0", "digSites": "0", "assistAttack": "1",
            "stopAutoAttackOnTargetChange": "1",
        }.items():
            self.assertIn(f'name="{key}", seed="{value}"', registry)


if __name__ == "__main__":
    unittest.main()
