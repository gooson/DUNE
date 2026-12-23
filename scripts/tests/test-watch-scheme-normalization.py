#!/usr/bin/env python3
"""Check Watch scheme normalization on Xcode and XcodeGen XML layouts."""

import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCHEMES = ROOT / "DUNE/DUNE.xcodeproj/xcshareddata/xcschemes"
NORMALIZER = ROOT / "scripts/lib/regen-project.sh"
CLEAN_FILTER = ROOT / "scripts/lib/xcscheme-clean-filter.sh"
WATCH_VERSIONS = {"DUNEWatch": "1.3", "DUNEWatchTests": "1.3", "DUNEWatchUITests": "1.7"}


def normalize(text, path):
    path.write_text(text)
    command = ["bash", "-c", 'source "$1"; normalize_xcscheme "$2"', "test", str(NORMALIZER), str(path)]
    subprocess.run(command, check=True)
    first = path.read_text()
    filtered = subprocess.run(
        ["bash", str(CLEAN_FILTER)], input=text, capture_output=True, text=True, check=True,
    ).stdout
    assert filtered == first, f"{path.name}: clean filter differs from generator"
    subprocess.run(command, check=True)
    assert path.read_text() == first, f"{path.name}: normalization is not idempotent"
    return first


with tempfile.TemporaryDirectory() as directory:
    for name, version in WATCH_VERSIONS.items():
        source = SCHEMES / f"{name}.xcscheme"
        path = Path(directory) / source.name
        canonical = source.read_text()
        assert ET.fromstring(canonical).get("version") == version
        assert ET.fromstring(canonical).find("BuildAction").get("buildArchitectures") == "Automatic"
        assert normalize(canonical, path) == canonical, f"{name}: Xcode layout changed"
        omitted = canonical.replace('\n      buildArchitectures = "Automatic"', '')
        assert normalize(omitted, path) == canonical, f"{name}: omitted default architecture changed"
        explicit = canonical.replace('buildArchitectures = "Automatic"', 'buildArchitectures = "Universal"')
        assert normalize(explicit, path) == explicit, f"{name}: explicit architecture changed"
        other_version = "1.3" if version == "1.7" else "1.7"
        alternate = canonical.replace(f'version = "{version}"', f'version = "{other_version}"')
        assert normalize(alternate, path) == canonical, f"{name}: version did not follow the test plan"

    source = SCHEMES / "DUNE.xcscheme"
    path = Path(directory) / source.name
    assert normalize(source.read_text(), path) == source.read_text(), "iOS scheme changed"

    source = SCHEMES / "DUNEWatchUITests.xcscheme"
    path = Path(directory) / source.name
    custom = source.read_text().replace('version = "1.7"', 'version = "2.1"')
    custom = custom.replace(
        'buildArchitectures = "Automatic">',
        'buildArchitectures = "Universal"'
        '\n      runPostActionsOnFailure = "YES">',
    )
    custom = custom.replace(
        'shouldUseLaunchSchemeArgsEnv = "YES">\n      <MacroExpansion>',
        'shouldUseLaunchSchemeArgsEnv = "YES"\n      onlyGenerateCoverageForSpecifiedTargets = "YES">'
        '\n      <MacroExpansion>',
    )
    custom = custom.replace('skipped = "NO">', 'skipped = "NO"\n            parallelizable = "YES">')
    custom = custom.replace(
        "</Testables>\n   </TestAction>",
        '</Testables>\n      <CommandLineArguments>\n         <CommandLineArgument argument = "-example"'
        ' isEnabled = "YES"/>\n      </CommandLineArguments>\n   </TestAction>',
    )
    assert normalize(custom, path) == custom, "Non-default options or newer scheme version changed"

    # A tracked project can be built on a machine without XcodeGen when regeneration is disabled.
    subprocess.run(
        ["/bin/bash", "-c", 'source "$1"; ensure_tooling_path() { :; }; '
         'PATH=/nonexistent; PROJECT_FILE="$2"; REGENERATE=0; regen_project',
         "test", str(NORMALIZER), directory],
        check=True,
    )

print("Passed: 3 Watch scheme round trips, iOS preservation, and explicit options.")
