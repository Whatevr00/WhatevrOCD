import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from scripts.check_release_assets import expected_files, verify_archive


class ReleaseAssetsTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        files = {
            "WhatevrOCD.toc": "## Interface: 120105\nWhatevrOCD.lua\n",
            "WhatevrOCD.lua": "local _, core = ...\n",
            "Fonts/MyFont.ttf": "font data",
            "Textures/Normal.tga": "texture data",
            "local-addons/FarmHud/FarmHud.toc": "## Title: FarmHud\n",
            "local-addons/TestFlight/TestFlight.toc": "## Title: TestFlight\n",
            "local-addons/WhatevrProfs/WhatevrProfs.toc": "## Dependencies: WhatevrOCD\n",
        }
        for name, content in files.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)

    def package(self, omit=None, stale=None):
        archive = self.root / "release.zip"
        with ZipFile(archive, "w") as package:
            for member, source in expected_files(self.root):
                if member != omit:
                    package.writestr(member, b"outdated" if member == stale else source.read_bytes())
        return archive

    def test_addon_sources_match_toc(self):
        root = Path(__file__).resolve().parent.parent
        entries = [line.strip() for line in (root / "WhatevrOCD.toc").read_text(encoding="utf-8-sig").splitlines()
                   if line.strip() and not line.startswith("#")]
        self.assertEqual(len(entries), len(set(entries)), "TOC must not load a file twice")
        sources = {path.name for path in root.glob("Whatevr*.lua")}
        self.assertEqual(sources, {entry for entry in entries if entry.endswith(".lua")},
                         "Addon Lua files must be loaded once, without orphaned fragments")
        self.assertTrue(all((root / entry).is_file() for entry in entries))

    def test_complete_package(self):
        self.assertEqual(verify_archive(self.package(), self.root), 7)

    def test_missing_font(self):
        with self.assertRaisesRegex(ValueError, "Missing release file: .*MyFont.ttf"):
            verify_archive(self.package(omit="WhatevrOCD/Fonts/MyFont.ttf"), self.root)

    def test_stale_font(self):
        with self.assertRaisesRegex(ValueError, "differs from source: .*MyFont.ttf"):
            verify_archive(self.package(stale="WhatevrOCD/Fonts/MyFont.ttf"), self.root)

    def test_missing_toc_entry(self):
        with self.assertRaisesRegex(ValueError, "Missing release file: .*WhatevrOCD.lua"):
            verify_archive(self.package(omit="WhatevrOCD/WhatevrOCD.lua"), self.root)

    def test_missing_companion(self):
        with self.assertRaisesRegex(ValueError, "Missing release file: FarmHud"):
            verify_archive(self.package(omit="FarmHud/FarmHud.toc"), self.root)

    def test_missing_professions_bridge(self):
        with self.assertRaisesRegex(ValueError, "Missing release file: WhatevrProfs"):
            verify_archive(self.package(omit="WhatevrProfs/WhatevrProfs.toc"), self.root)


if __name__ == "__main__":
    unittest.main()
