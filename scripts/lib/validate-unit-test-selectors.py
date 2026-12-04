#!/usr/bin/env python3
"""Reject unit selectors that do not name a test type or method in its target."""

import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCES = {
    "DUNETests": (ROOT / "DUNETests",),
    "DUNEWatchTests": (ROOT / "DUNEWatchTests",),
}


TOP_LEVEL_TYPE = re.compile(
    r"^(?:(?:private|fileprivate|internal|public|open|final|indirect)\s+)*"
    r"(?:class|struct|enum|extension)\s+([A-Za-z_][A-Za-z_0-9]*)\b", re.MULTILINE
)


SWIFT_TEST = re.compile(r"@Test\b(?:(?!\bfunc\b)[\s\S])*?\bfunc\s+([A-Za-z_][A-Za-z_0-9]*)\s*\(")
XCTEST_METHOD = re.compile(r"\bfunc\s+(test[A-Za-z_0-9]*)\s*\(")


def scan_test_methods(target: str, suites: set[str]) -> dict[str, set[str]]:
    methods_by_suite: dict[str, set[str]] = {}
    for directory in SOURCES[target]:
        for path in directory.rglob("*.swift"):
            source = path.read_text(encoding="utf-8", errors="replace")
            declarations = list(TOP_LEVEL_TYPE.finditer(source))
            for index, declaration in enumerate(declarations):
                suite = declaration.group(1)
                if suite not in suites:
                    continue
                end = declarations[index + 1].start() if index + 1 < len(declarations) else len(source)
                section = source[declaration.end():end]
                header_end = source.find("{", declaration.end(), end)
                header = source[declaration.start():header_end if header_end >= 0 else declaration.end()]
                is_xctest = "XCTestCase" in header
                test_methods = {match.group(1) for match in SWIFT_TEST.finditer(section)}
                if is_xctest:
                    test_methods.update(match.group(1) for match in XCTEST_METHOD.finditer(section))
                if test_methods:
                    methods_by_suite.setdefault(suite, set()).update(test_methods)
    return methods_by_suite


def validate(selectors: list[str]) -> None:
    requested_suites: dict[str, set[str]] = {}
    requests = []
    for selector in selectors:
        parts = selector.split("/")
        target, suite = parts[:2]
        method = parts[2] if len(parts) == 3 else None
        requests.append((selector, target, suite, method))
        requested_suites.setdefault(target, set()).add(suite)

    methods_by_target: dict[str, dict[str, set[str]]] = {}
    for selector, target, suite, method in requests:
        if target not in methods_by_target:
            methods_by_target[target] = scan_test_methods(target, requested_suites[target])
        methods = methods_by_target[target].get(suite)
        if not methods:
            raise ValueError(f"unknown unit test suite: {selector}")
        if method and method not in methods:
            raise ValueError(f"unknown unit test method: {selector}")


def main() -> int:
    try:
        validate(sys.argv[1:])
    except (KeyError, IndexError, ValueError) as error:
        print(error, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
