#!/usr/bin/env python3
"""Check Watch scheme normalization on Xcode and XcodeGen XML layouts."""

import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCHEMES = ROOT / "DUNE/DUNE.xcodeproj/xcshareddata/xcschemes"
NORMALIZER = ROOT / "scripts/lib/regen-project.sh"
CLEAN_FILTER = ROOT / "scripts/lib/xcscheme-clean-filter.sh"
WATCH_VERSIONS = {"DUNEWatch": "1.3", "DUNEWatchTests": "1.3", "DUNEWatchUITests": "1.7"}


def generator_layout(text):
    # XcodeGen 2.49 writes 1.7 and emits these default attributes.
    text = text.replace('version = "1.3"', 'version = "1.7"')
    text = text.replace(
        'buildImplicitDependencies = "YES">',
        'buildImplicitDependencies = "YES"\n      buildArchitectures = "Automatic"'
        '\n      runPostActionsOnFailure = "NO">',
    )
    text = text.replace(
        'shouldUseLaunchSchemeArgsEnv = "YES">\n      <MacroExpansion>',
        'shouldUseLaunchSchemeArgsEnv = "YES"\n      onlyGenerateCoverageForSpecifiedTargets = "NO">'
        '\n      <MacroExpansion>',
    )
    if "<TestableReference" in text:
        text = text.replace('skipped = "NO">', 'skipped = "NO"\n            parallelizable = "NO">')
        text = text.replace(
            "</Testables>\n   </TestAction>",
            "</Testables>\n      <CommandLineArguments>\n      </CommandLineArguments>\n   </TestAction>",
        )
    text = re.sub(
        r"(<MacroExpansion>.*?</MacroExpansion>)(\s*)(<TestPlans>.*?</TestPlans>)",
        r"\3\2\1",
        text,
        flags=re.S,
    )
    text = re.sub(
        r'(reference = "[^"]+")\n            default = "YES"',
        r'default = "YES"\n            \1',
        text,
    )

    def add_watch_blueprint_name(match):
        block = match.group()
        if 'BuildableName = "DUNEWatch.app"' in block and "BlueprintName" not in block:
            block = block.replace(
                'BuildableName = "DUNEWatch.app"',
                'BuildableName = "DUNEWatch.app"\n            BlueprintName = "DUNEWatch"',
            )
        return block

    return re.sub(
        r"<BuildableProductRunnable\b.*?</BuildableProductRunnable>",
        add_watch_blueprint_name, text, flags=re.S,
    )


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
        assert normalize(canonical, path) == canonical, f"{name}: Xcode layout changed"
        assert normalize(generator_layout(canonical), path) == canonical, f"{name}: XcodeGen layout differs"

    source = SCHEMES / "DUNE.xcscheme"
    path = Path(directory) / source.name
    assert normalize(source.read_text(), path) == source.read_text(), "iOS scheme changed"

    source = SCHEMES / "DUNEWatchUITests.xcscheme"
    path = Path(directory) / source.name
    custom = source.read_text().replace('version = "1.7"', 'version = "2.1"')
    custom = custom.replace(
        'buildImplicitDependencies = "YES">',
        'buildImplicitDependencies = "YES"\n      buildArchitectures = "Universal"'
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

print("Passed: 3 Watch scheme round trips, iOS preservation, and explicit options.")
