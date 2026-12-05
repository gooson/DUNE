#!/usr/bin/env python3
"""Require both model-backed evaluation tests to have actually passed."""

import json
from pathlib import Path
import sys


REQUIRED = {
    "AIFeatureEvaluationTests/evaluatesHealthDataQA()",
    "AIFeatureEvaluationTests/evaluatesWorkoutTemplateGeneration()",
}


def results_by_identifier(report: object) -> dict[str, set[str]]:
    if not isinstance(report, dict):
        raise ValueError("root must be an object")
    pending = [("testNodes", report.get("testNodes"))]
    results: dict[str, set[str]] = {}
    while pending:
        location, nodes = pending.pop()
        if not isinstance(nodes, list):
            raise ValueError(f"{location} must be an array")
        for index, node in enumerate(nodes):
            node_location = f"{location}[{index}]"
            if not isinstance(node, dict):
                raise ValueError(f"{node_location} must be an object")
            if "children" in node:
                pending.append((f"{node_location}.children", node["children"]))
            identifier = node.get("nodeIdentifier")
            if node.get("nodeType") == "Test Case" and isinstance(identifier, str) and identifier in REQUIRED:
                status = node.get("result")
                results.setdefault(identifier, set()).add(status if isinstance(status, str) else "unknown")
    return results


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: verify-ai-evaluation-result.py RESULT_JSON", file=sys.stderr)
        return 2

    try:
        report = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
        results = results_by_identifier(report)
    except (OSError, ValueError, RecursionError) as error:
        print(f"Invalid AI evaluation result: {error}", file=sys.stderr)
        return 1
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
