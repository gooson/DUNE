import json
import subprocess
import unittest
from pathlib import Path


class WatchPrimaryIconTests(unittest.TestCase):

    def test_ios_icon_composer_documents_are_atomic_resources(self):
        root = Path(__file__).resolve().parents[2]
        icon_root = root / "DUNE/Resources/AppIcons"
        packages = {p.name for p in icon_root.glob("*.icon")}
        self.assertEqual(packages, {
            "AppIcon.icon", "AppIcon-ocean-desertWarm.icon", "AppIcon-flow-desertWarm.icon",
        })
        self.assertEqual(list((root / "DUNE/Resources/Assets.xcassets").glob("AppIcon*.appiconset")), [])
        project = (root / "DUNE/DUNE.xcodeproj/project.pbxproj").read_text()
        for name in packages:
            document = json.loads((icon_root / name / "icon.json").read_text())
            for group in document["groups"]:
                for layer in group["layers"]:
                    self.assertTrue((icon_root / name / "Assets" / layer["image-name"]).is_file())
            self.assertIn(f"/* {name} */ = {{isa = PBXFileReference; lastKnownFileType = folder.iconcomposer.icon;", project)

    def test_watch_ships_the_ios_primary_artwork(self):
        root = Path(__file__).resolve().parents[2]

        icon_set = root / "DUNEWatch/Resources/Assets.xcassets/AppIcon.appiconset"
        entries = json.loads((icon_set / "Contents.json").read_text())["images"]
        primary, = [entry for entry in entries if entry.get("platform") == "watchos"
                    and entry["size"] == "1024x1024" and "appearances" not in entry]
        self.assertEqual(primary["filename"], "AppIcon.png")
        # Watch keeps the approved opaque raster. Check that its extracted
        # foreground exactly matches the primary iOS Icon Composer layer.
        subprocess.run(
            ["swift", "scripts/generate-app-icon-assets.swift", "--verify-watch-primary"],
            cwd=root,
            check=True,
        )
