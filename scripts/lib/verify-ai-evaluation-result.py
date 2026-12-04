#!/usr/bin/env python3
"""Require both model-backed evaluation tests to have actually passed."""

import json
from pathlib import Path
import sys


REQUIRED = {
    "AIFeatureEvaluationTests/evaluatesHealthDataQA()",
    "AIFeatureEvaluationTests/evaluatesWorkoutTemplateGeneration()",
}


def results_by_identifier(report: dict) -> dict[str, set[str]]:
    pending = list(report.get("testNodes", []))
    results: dict[str, set[str]] = {}
    while pending:
        node = pending.pop()
        pending.extend(node.get("children", []))
        identifier = node.get("nodeIdentifier")
        if node.get("nodeType") == "Test Case" and isinstance(identifier, str) and identifier in REQUIRED:
            status = node.get("result")
            results.setdefault(identifier, set()).add(status if isinstance(status, str) else "unknown")
    return results


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: verify-ai-evaluation-result.py RESULT_JSON", file=sys.stderr)
        return 2

    report = json.loads(Path(sys.argv[1]).read_text())
    results = results_by_identifier(report)
    incomplete = []
    for identifier in sorted(REQUIRED):
        statuses = results.get(identifier, {"missing"})
        if statuses != {"Passed"}:
            incomplete.append(f"Live AI evaluation {identifier}: {', '.join(sorted(statuses))}")
    if incomplete:
        print("\n".join(incomplete), file=sys.stderr)
        return 1

    print("Both model-backed AI evaluations passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
