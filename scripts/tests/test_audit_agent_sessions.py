import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock


SCRIPT = Path(__file__).resolve().parents[1] / "audit-agent-sessions.py"
SPEC = importlib.util.spec_from_file_location("audit_agent_sessions", SCRIPT)
audit_module = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(audit_module)


def write_lines(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(json.dumps(row) for row in rows) + "\n", encoding="utf-8")


def codex_event(time, kind, payload):
    return {"timestamp": time, "type": kind, "payload": payload}


def claude_event(time, kind, message=None, **extra):
    return {"timestamp": time, "type": kind, "message": message or {}, **extra}


class AuditAgentSessionsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.codex = self.root / "codex"
        self.claude = self.root / "claude"
        self.start = audit_module.timestamp("2026-10-01T00:00:00Z")
        self.end = audit_module.timestamp("2026-10-22T00:00:00Z")

    def audit(self):
        return audit_module.audit(self.start, self.end, self.codex, self.claude)

    def test_timestamp_accepts_fractional_seconds_with_timezone(self):
        for source, expected in (
            ("00:00:00Z", "00:00:00+00:00"),
            ("00:00:00.1Z", "00:00:00.100000+00:00"),
            ("09:00:00.02+09:00", "00:00:00.020000+00:00"),
            ("00:00:00.030Z", "00:00:00.030000+00:00"),
            ("00:00:00.1234Z", "00:00:00.123400+00:00"),
            ("00:00:00.12345Z", "00:00:00.123450+00:00"),
            ("00:00:00.123456Z", "00:00:00.123456+00:00"),
            ("00:00:00.123456789Z", "00:00:00.123456+00:00"),
        ):
            with self.subTest(source=source):
                parsed = audit_module.timestamp(f"2026-10-01T{source}")
                self.assertIsNotNone(parsed)
                self.assertEqual(parsed.isoformat(), f"2026-10-01T{expected}")

    def test_timestamp_normalizes_fraction_after_standard_parser_rejects_it(self):
        normalized = "2026-10-01T09:00:00.123456+09:00"
        parsed = audit_module.datetime.fromisoformat(normalized)
        with mock.patch.object(audit_module, "datetime", wraps=audit_module.datetime) as parser:
            parser.fromisoformat.side_effect = [ValueError("unsupported fraction"), parsed]
            result = audit_module.timestamp("2026-10-01T09:00:00.123456789+09:00")

        self.assertEqual(result.isoformat(), "2026-10-01T00:00:00.123456+00:00")
        self.assertEqual(parser.fromisoformat.call_args_list, [
            mock.call("2026-10-01T09:00:00.123456789+09:00"),
            mock.call(normalized),
        ])

    def test_timestamp_rejects_unusable_date_time_or_timezone(self):
        for source in (
            None,
            "2026-10-01T00:00:00.1",
            "2026-10-01T00:00:00.xZ",
            "2026-02-30T00:00:00.1Z",
            "2026-10-01T25:00:00.1Z",
            "2026-10-01T00:00:00.1+25:00",
            "0001-01-01T00:00:00.1+01:00",
        ):
            with self.subTest(source=source):
                self.assertIsNone(audit_module.timestamp(source))

    def test_cli_includes_fractional_start_and_excludes_end_for_both_providers(self):
        write_lines(self.codex / "sessions" / "subseconds.jsonl", [
            codex_event("2026-10-01T00:00:00.0999999Z", "token_usage_record", {
                "response_id": "before", "usage": {"input_tokens": 100}}),
            codex_event("2026-10-01T09:00:00.1+09:00", "token_usage_record", {
                "response_id": "start", "usage": {"input_tokens": 7}}),
        ])
        write_lines(self.claude / "projects" / "DUNE" / "subseconds.jsonl", [
            claude_event("2026-10-01T00:00:00.299999999Z", "assistant", {
                "id": "in-window", "usage": {"input_tokens": 11}}),
            claude_event("2026-10-01T00:00:00.30Z", "assistant", {
                "id": "end", "usage": {"input_tokens": 200}}),
        ])
        result = subprocess.run(
            [sys.executable, "-B", str(SCRIPT),
             "--start", "2026-10-01T00:00:00.1Z",
             "--end", "2026-10-01T09:00:00.3000+09:00",
             "--codex-root", str(self.codex), "--claude-root", str(self.claude)],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["groups"]["provider"]["codex"]["total"], 7)
        self.assertEqual(report["groups"]["provider"]["claude"]["total"], 11)
        self.assertEqual(report["coverage"]["usage_events_without_timestamp"], 0)

    def test_cli_keeps_auditing_when_codex_response_ids_are_invalid(self):
        when = "2026-10-03T00:00:00Z"
        response_usage = {"usage": {"input_tokens": 100}}
        invalid_ids = (["resp"], {"id": "resp"}, 1, True, None, "")
        records = [
            codex_event(when, "token_usage_record", {**response_usage, "response_id": value})
            for value in invalid_ids
        ]
        records.extend([
            codex_event(when, "token_usage_record", response_usage),
            codex_event(when, "event_msg", {"type": "token_count", "info": {
                "total_token_usage": {"input_tokens": 5}}}),
            codex_event(when, "turn_context", {"turn_id": "modern-turn"}),
            codex_event(when, "token_usage_record", {
                "response_id": "resp", "usage": {"input_tokens": 7}}),
            codex_event(when, "token_usage_record", {
                "response_id": "resp", "usage": {"input_tokens": 7}}),
        ])
        write_lines(self.codex / "sessions" / "mixed-response-ids.jsonl", records)

        result = subprocess.run(
            [sys.executable, "-B", str(SCRIPT), "--start", "2026-10-01T00:00:00Z",
             "--end", "2026-10-22T00:00:00Z", "--codex-root", str(self.codex),
             "--claude-root", str(self.claude)],
            capture_output=True, text=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["tokens"]["total"], 12)
        self.assertEqual(report["coverage"]["usage_missing_response_id"], 7)
        self.assertEqual(report["coverage"]["legacy_usage_records"], 1)
        self.assertEqual(report["coverage"]["modern_usage_records"], 1)

    def test_cli_keeps_role_attribution_with_invalid_spawn_metadata(self):
        when = "2026-10-03T00:00:00Z"
        spawn_values = ("unavailable", ["unexpected"], 1, True, None, {})
        for index, value in enumerate(spawn_values):
            write_lines(self.codex / "sessions" / f"flat-{index}.jsonl", [
                codex_event(when, "session_meta", {"id": f"flat-{index}", "source": {
                    "subagent": {"parent_thread_id": "parent", "thread_spawn": value}}}),
                codex_event(when, "token_usage_record", {
                    "response_id": f"flat-{index}", "usage": {"input_tokens": 2}}),
            ])
        write_lines(self.codex / "sessions" / "nested.jsonl", [
            codex_event(when, "session_meta", {"id": "nested", "source": {
                "subagent": {"agent_role": "guardian_review", "thread_spawn": {
                    "parent_thread_id": "parent"}}}}),
            codex_event(when, "token_usage_record", {
                "response_id": "nested", "usage": {"input_tokens": 7}}),
        ])

        result = subprocess.run(
            [sys.executable, "-B", str(SCRIPT), "--start", "2026-10-01T00:00:00Z",
             "--end", "2026-10-22T00:00:00Z", "--codex-root", str(self.codex),
             "--claude-root", str(self.claude)],
            capture_output=True, text=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["coverage"]["files_scanned"], len(spawn_values) + 1)
        self.assertEqual(report["coverage"]["read_errors"], [])
        self.assertEqual(report["groups"]["role"]["subagent"]["total"], 19)
        self.assertNotIn("guardian", report["groups"]["role"])
        self.assertEqual(report["tokens"]["total"], 19)

    def test_modern_codex_usage_supersedes_legacy_and_deduplicates_fork(self):
        usage = {"input_tokens": 100, "cached_input_tokens": 30,
                 "cache_write_input_tokens": 10, "output_tokens": 20,
                 "reasoning_output_tokens": 5, "total_tokens": 120}
        path = self.codex / "sessions" / "one.jsonl"
        write_lines(path, [
            codex_event("2026-10-03T00:00:00Z", "session_meta", {"id": "one", "cwd": "/work/Health"}),
            codex_event("2026-10-03T00:00:00Z", "turn_context", {"model": "gpt", "cwd": "/work/Health"}),
            codex_event("2026-10-03T00:00:01Z", "token_usage_record", {"response_id": "resp_1", "usage": usage}),
            codex_event("2026-10-03T00:00:02Z", "event_msg", {"type": "token_count", "info": {"total_token_usage": usage}}),
        ])
        write_lines(self.codex / "archived_sessions" / "two.jsonl", [
            codex_event("2026-10-04T00:00:00Z", "token_usage_record", {"response_id": "resp_1", "usage": usage})
        ])
        result = self.audit()
        self.assertEqual(result["tokens"], {"input": 100, "cached": 30, "cache_write": 10,
                                            "output": 20, "reasoning": 5, "total": 120, "uncached": 60})
        self.assertEqual(result["groups"]["project"]["Health"]["total"], 120)

    def test_modern_turn_precedence_crosses_window_boundaries(self):
        for modern_time in ("2026-09-30T23:59:59Z", "2026-10-22T00:00:00Z"):
            with self.subTest(modern_time=modern_time):
                usage = {"input_tokens": 10, "total_tokens": 10}
                rows = [
                    codex_event("2026-09-30T00:00:00Z", "session_meta", {"id": "boundary"}),
                    codex_event("2026-09-30T00:00:00Z", "turn_context", {"turn_id": "same-turn"}),
                    codex_event(modern_time, "token_usage_record", {
                        "response_id": "boundary-response", "turn_id": "same-turn", "usage": usage}),
                    codex_event("2026-10-02T00:00:00Z", "event_msg", {
                        "type": "token_count", "info": {"total_token_usage": usage}}),
                ]
                write_lines(self.codex / "sessions" / "boundary.jsonl",
                            sorted(rows, key=lambda row: row["timestamp"]))
                result = self.audit()
                self.assertEqual(result["tokens"]["total"], 0)
                self.assertEqual(result["coverage"]["legacy_usage_records"], 0)

    def test_observed_span_includes_owned_events_in_out_of_window_copies(self):
        write_lines(self.codex / "archived_sessions/old.jsonl", [
            codex_event("2026-09-30T23:00:00Z", "session_meta", {"id": "continued"}),
        ])
        write_lines(self.codex / "sessions/in-window.jsonl", [
            codex_event("2026-10-01T01:00:00Z", "session_meta", {"id": "continued"}),
            codex_event("2026-10-01T01:00:00Z", "turn_context", {"effort": "medium", "model": "first"}),
            codex_event("2026-10-01T01:00:01Z", "token_usage_record", {
                "response_id": "response", "usage": {"input_tokens": 10}}),
            codex_event("2026-10-01T01:00:02Z", "event_msg", {"type": "task_complete", "turn_id": "closed"}),
        ])
        write_lines(self.codex / "sessions/later.jsonl", [
            codex_event("2026-10-22T01:00:00Z", "session_meta", {"id": "continued"}),
            codex_event("2026-10-22T01:00:00Z", "event_msg", {"type": "task_started", "turn_id": "new"}),
        ])
        report = self.audit()
        self.assertEqual(len(report["sessions"]), 1)
        self.assertEqual(report["sessions"][0]["observed_event_span"], {
            "first": "2026-09-30T23:00:00+00:00", "last": "2026-10-22T01:00:00+00:00",
        })
        self.assertEqual(report["tokens"]["total"], 10)
        self.assertEqual(report["sessions"][0]["last_observed_task_event"], "task_started")
        self.assertEqual(report["sessions"][0]["first_observed_usage_model_effort"], "first / medium")

    def test_pilot_evidence_gaps_and_subagent_links_are_scoped_to_codex_sessions(self):
        when = "2026-10-02T01:00:00Z"
        write_lines(self.codex / "sessions/root.jsonl", [
            codex_event(when, "session_meta", {"id": "root"}),
            codex_event(when, "event_msg", {"type": "task_complete", "turn_id": "done"}),
            codex_event(None, "event_msg", {"type": "task_started", "turn_id": "untimed"}),
        ])
        write_lines(self.codex / "sessions/child.jsonl", [
            codex_event("2026-10-23T01:00:00Z", "session_meta", {"id": "child", "source": {
                "subagent": {"thread_spawn": {"parent_thread_id": "root"}}}}),
        ])
        broken_claude = self.claude / "projects" / "broken.jsonl"
        broken_claude.parent.mkdir(parents=True, exist_ok=True)
        broken_claude.write_text("not-json\n", encoding="utf-8")

        report = self.audit()
        self.assertEqual(report["coverage"]["malformed_lines"], 1)
        self.assertEqual(report["workflow"]["codex_subagent_links"], [
            {"parent_session_id": "root", "child_session_id": "child"},
        ])
        self.assertEqual(report["workflow"]["codex_evidence_gaps_by_session"], {
            "root": {"untimed_task_events": 1},
        })
        self.assertEqual(report["workflow"]["codex_unattributed_evidence_gaps"], {})

    def test_guardian_review_outside_window_marks_only_its_parent_session(self):
        inside = "2026-10-02T01:00:00Z"
        outside = "2026-10-22T01:00:00Z"
        for parent in ("checked", "late"):
            write_lines(self.codex / f"sessions/{parent}.jsonl", [
                codex_event(inside, "session_meta", {"id": parent}),
                codex_event(inside, "turn_context", {"turn_id": f"turn-{parent}"}),
            ])
            review = f"review-{parent}"
            finish = outside if parent == "late" else inside
            write_lines(self.codex / f"sessions/{review}.jsonl", [
                codex_event(inside, "session_meta", {"id": review}),
                codex_event(inside, "event_msg", {"type": "task_started", "turn_id": review,
                    "turn_attribution": {"turn_trigger": "guardian_review", "parent_turn_id": f"turn-{parent}"}}),
                codex_event(finish, "token_usage_record", {"turn_id": review, "response_id": review,
                                                          "usage": {"input_tokens": 10}}),
                codex_event(finish, "event_msg", {"type": "task_complete", "turn_id": review}),
            ])

        report = self.audit()
        workflow = report["workflow"]
        self.assertEqual(workflow["approval_reviews_incomplete_parent_sessions"], ["late"])
        self.assertEqual(workflow["approval_reviews_unlinked"], 0)
        self.assertEqual([row["parent_session_id"] for row in workflow["approval_reviews_by_parent"]], ["checked"])

    def test_billable_subagent_with_unknown_parent_is_an_unattributed_gap(self):
        when = "2026-10-02T01:00:00Z"
        write_lines(self.codex / "sessions/subagent.jsonl", [
            codex_event(when, "session_meta", {"id": "subagent", "thread_source": "subagent"}),
            codex_event(when, "token_usage_record", {"response_id": "response", "usage": {"input_tokens": 3}}),
        ])

        report = self.audit()
        self.assertEqual(report["workflow"]["codex_subagent_links"], [])
        self.assertEqual(report["workflow"]["codex_unattributed_evidence_gaps"], {
            "subagent_sessions_without_parent": 1,
        })
        self.assertEqual(report["tokens"]["total"], 3)

    def test_fork_owns_usage_after_inherited_history(self):
        when = "2026-10-03T00:00:00Z"
        parent_id = "00000000-0000-0000-0000-000000000001"
        child_id = "00000000-0000-0000-0000-000000000002"
        parent_meta = codex_event(when, "session_meta", {"id": parent_id, "cwd": "/work/Parent"})
        parent_response = codex_event(when, "token_usage_record", {
            "thread_id": parent_id, "response_id": "parent-response", "usage": {"input_tokens": 100}})
        inherited_count = codex_event(when, "event_msg", {"type": "token_count", "info": {
            "total_token_usage": {"input_tokens": 130}}})
        write_lines(self.codex / "sessions/parent.jsonl", [parent_meta, parent_response])
        write_lines(self.codex / f"archived_sessions/rollout-2026-10-03T00-00-00-{child_id}.jsonl", [
            codex_event(when, "session_meta", {
                "id": child_id, "session_id": parent_id, "parent_thread_id": parent_id,
                "cwd": "/work/Child", "subagent_history_start_ordinal": 4}),
            parent_meta,
            parent_response,
            inherited_count,
            codex_event(when, "turn_context", {"turn_id": "child-turn", "cwd": "/work/Child",
                                             "model": "configured-model", "effort": "medium"}),
            parent_response,
            codex_event(when, "token_usage_record", {"thread_id": child_id, "session_id": parent_id,
                "turn_id": "child-turn", "model": "actual-model", "response_id": "child-response",
                "usage": {"input_tokens": 20}}),
            codex_event(when, "event_msg", {"type": "token_count", "info": {
                "total_token_usage": {"input_tokens": 20}}}),
        ])

        result = self.audit()
        by_session = {row["session_id"]: row for row in result["sessions"]}
        self.assertEqual({parent_id, child_id}, set(by_session))
        self.assertEqual(by_session[parent_id]["tokens"]["total"], 100)
        self.assertEqual(by_session[child_id]["tokens"]["total"], 20)
        self.assertEqual(result["groups"]["role"]["subagent"]["total"], 20)
        self.assertEqual(result["groups"]["model"]["actual-model"]["total"], 20)
        self.assertEqual(result["groups"]["effort"]["medium"]["total"], 20)
        self.assertEqual(result["coverage"]["codex_inherited_events"], 2)
        self.assertEqual(result["coverage"]["codex_foreign_session_meta"], 1)
        self.assertEqual(result["coverage"]["codex_foreign_usage_records"], 1)
        self.assertEqual(result["coverage"]["legacy_usage_records"], 0)

    def test_wait_metrics_require_a_target_and_a_matching_running_result(self):
        when = "2026-10-05T00:00:00Z"
        events = [codex_event(when, "turn_context", {"turn_id": "turn", "cwd": "/work/DUNE"})]
        samples = [
            ("A", "Script running with cell ID A\nWall time: 30 seconds\nOutput:"),
            ("B", "Script running with cell ID B\nWall time: 30 seconds\nOutput:"),
            ("A", "Script running with cell ID A\nWall time: 45 seconds\nOutput:"),
            ("A", "Script running with cell ID A\nWall time: 50 seconds\nOutput: new progress"),
            ("A", "Script completed"),
            ("A", "Script running with cell ID A\nWall time: 30 seconds\nOutput: new progress"),
        ]
        for index, (target, result) in enumerate(samples):
            call_id = f"call-{index}"
            events.extend([
                codex_event(when, "response_item", {
                    "type": "function_call", "name": "wait", "call_id": call_id,
                    "arguments": json.dumps({"cell_id": target})}),
                codex_event(when, "response_item", {
                    "type": "function_call_output", "call_id": call_id, "output": [{"type": "text", "text": result}]}),
            ])
        write_lines(self.codex / "sessions/waits.jsonl", events)

        waits = self.audit()["workflow"]["waiting_by_project"]["DUNE"]
        self.assertEqual(waits, {"eligible_calls": 6, "matched_results": 6, "running_results": 5,
                                 "unchanged_running_results": 1, "completed_results": 1, "unmatched_calls": 0})
        self.assertEqual(audit_module.wait_target("exec", 'text(await tools.write_stdin({session_id: 42, chars: ""}));'),
                         ("process", "42"))
        self.assertIsNone(audit_module.wait_target("exec", 'await tools.write_stdin({session_id: 42, chars: "y"});'))
        self.assertIsNone(audit_module.wait_target("wait", {"cell_id": "A", "terminate": True}))
        self.assertEqual(audit_module.wait_observation('{"session_id":42,"exit_code":1}', ("process", "42")),
                         ("failed", None))

    def test_workflow_accounts_for_wrapped_process_waits_and_missing_results(self):
        when = "2026-10-05T00:00:00Z"
        events = [codex_event(when, "turn_context", {"turn_id": "turn", "cwd": "/work/DUNE"})]
        source = '// @exec: {"yield_time_ms": 1000}\ntext(await tools.write_stdin({session_id: 42, chars: ""}));'
        for index, response in enumerate((
            {"session_id": 42, "output": "", "wall_time_seconds": 1},
            {"session_id": 42, "output": "", "wall_time_seconds": 2},
            {"exit_code": 124, "output": "deadline"},
            None,
        )):
            call_id = f"wrapped-{index}"
            events.append(codex_event(when, "response_item", {
                "type": "custom_tool_call", "name": "exec", "call_id": call_id, "input": source}))
            if response is not None:
                events.append(codex_event(when, "response_item", {
                    "type": "custom_tool_call_output", "call_id": call_id, "output": [
                        {"type": "text", "text": "Script completed\nWall time: 2 seconds"},
                        {"type": "text", "text": json.dumps(response)},
                    ]}))
        events.append(codex_event(when, "response_item", {
            "type": "custom_tool_call", "name": "exec", "call_id": "mixed",
            "input": 'text(await tools.write_stdin({session_id: id})); await tools.exec_command(cmd);'}))
        write_lines(self.codex / "sessions/wrapped-waits.jsonl", events)

        counts = self.audit()["workflow"]["waiting_by_project"]["DUNE"]
        self.assertEqual(counts, {"eligible_calls": 4, "matched_results": 3, "running_results": 2,
                                  "unchanged_running_results": 1, "timeout_results": 1, "unmatched_calls": 1,
                                  "unclassified_process_wrapper_calls": 1})
        self.assertEqual(audit_module.wait_target(
            "exec", 'const result = await tools.write_stdin({session_id: 42}); text(result.output);'),
            ("process", "42"))
        self.assertEqual(audit_module.wait_observation("stdout only", ("process", "42")), ("unknown", None))

    def test_approval_usage_is_linked_to_parent_turn_without_assuming_one_call_per_review(self):
        when = "2026-10-05T00:00:00Z"
        write_lines(self.codex / "sessions/parent.jsonl", [
            codex_event(when, "session_meta", {"id": "parent", "cwd": "/work/DUNE"}),
            codex_event(when, "turn_context", {"turn_id": "origin", "cwd": "/work/DUNE"}),
            codex_event(when, "response_item", {"type": "function_call", "name": "exec_command", "call_id": "call",
                "arguments": json.dumps({"cmd": "echo private-command", "sandbox_permissions": "require_escalated"})}),
        ])
        events = [codex_event(when, "session_meta", {"id": "review"})]
        for turn, origin in (("first", "origin"), ("second", "origin"), ("orphan", "missing")):
            events.extend([
                codex_event(when, "event_msg", {"type": "task_started", "turn_id": turn,
                    "turn_attribution": {"turn_trigger": "guardian_review", "parent_turn_id": origin}}),
                codex_event(when, "token_usage_record", {"turn_id": turn, "response_id": f"response-{turn}",
                    "usage": {"input_tokens": 20, "cached_input_tokens": 15, "output_tokens": 2}}),
            ])
        write_lines(self.codex / "sessions/review.jsonl", events)

        workflow = self.audit()["workflow"]
        self.assertEqual(workflow["approval_reviews_unlinked"], 1)
        self.assertEqual(len(workflow["approval_reviews_by_parent"]), 1)
        parent = workflow["approval_reviews_by_parent"][0]
        self.assertEqual((parent["parent_session_id"], parent["parent_turn_id"], parent["project"]),
                         ("parent", "origin", "DUNE"))
        self.assertEqual((parent["review_turns"], parent["escalation_call_signals"], parent["review_tokens"]["total"]),
                         (2, 1, 44))
        self.assertNotIn("private-command", json.dumps(workflow))

    def test_structured_approval_observations_deduplicate_and_report_only_aggregates(self):
        when = "2026-10-05T00:00:00Z"
        parent_path = self.codex / "sessions/parent.jsonl"
        write_lines(parent_path, [
            codex_event(when, "session_meta", {"id": "parent", "cwd": "/work/DUNE"}),
            codex_event(when, "turn_context", {"turn_id": "other-origin", "cwd": "/work/DUNE"}),
            codex_event(when, "turn_context", {"turn_id": "origin", "cwd": "/work/DUNE"}),
        ])
        action = {"tool": "exec_command", "command": ["/bin/zsh", "-lc", "git ls-remote --heads origin refs/heads/private-branch"],
                  "cwd": "/private-action-directory", "sandbox_permissions": "require_escalated",
                  "justification": "private-justification"}
        def message(texts):
            return {"type": "message", "role": "user", "content": [
                {"type": "input_text", "text": text} for text in texts]}
        def request(action, split=True):
            value = json.dumps(action)
            texts = ["untrusted prompt", ">>> APPROVAL REQUEST START", "Context",
                     "Planned action JSON:", value, ">>> APPROVAL REQUEST END"]
            return message(texts if split else ["\n".join(texts)])
        cases = [
            ("first", "origin", [request(action)]),
            ("repeat", "origin", [request({**action, "justification": "other-private"}, False)]),
            ("different", "origin", [request({**action, "cwd": "/different-private-directory"})]),
            ("different-parent", "other-origin", [request(action)]),
            ("unparsed", "origin", [message([">>> APPROVAL REQUEST START", "truncated"])]),
            ("conflicting", "origin", [request(action), request({**action, "tty": True})]),
            ("missing", "origin", []),
            ("unlinked", "absent-parent", [request(action)]),
            ("mcp", "origin", [request({"tool": "mcp_tool_call", "server": "private-server",
                "tool_name": "private-tool", "arguments": {"token": "private-token"}})]),
        ]
        events = [codex_event(when, "session_meta", {"id": "review"})]
        for index, (turn, origin, messages) in enumerate(cases):
            time = f"2026-10-05T00:00:{index:02}Z"
            events.append(codex_event(time, "event_msg", {"type": "task_started", "turn_id": turn,
                "turn_attribution": {"turn_trigger": "guardian_review", "parent_turn_id": origin}}))
            events.extend(codex_event(time, "response_item", item) for item in messages)
            events.extend([
                codex_event(time, "token_usage_record", {"turn_id": turn, "response_id": f"r-{index}",
                    "usage": {"input_tokens": 20, "cached_input_tokens": 15, "output_tokens": 2}}),
                codex_event(time, "event_msg", {"type": "task_complete", "turn_id": turn}),
            ])
        write_lines(self.codex / "sessions/review.jsonl", events)
        write_lines(self.codex / "archived_sessions/review.jsonl", events)
        workflow = self.audit()["workflow"]
        project = workflow["approval_requests_by_project"]["DUNE"]
        self.assertEqual(project["review_turns_observed"], 8)
        self.assertEqual(project["requests_observed"], 7)
        self.assertEqual(project["parsed_requests"], 5)
        self.assertEqual(project["unparsed_requests"], 1)
        self.assertEqual(project["conflicting_requests"], 1)
        self.assertEqual(project["missing_requests"], 1)
        self.assertEqual(project["repeat_candidate_requests"], 1)
        self.assertEqual(project["review_fresh_tokens"], 56)
        self.assertEqual(project["parsed_review_fresh_tokens"], 35)
        self.assertEqual(project["repeat_candidate_review_fresh_tokens"], 7)
        self.assertEqual(project["review_turns_with_incomplete_usage"], 0)
        self.assertEqual(project["categories"], {"exec_git_remote_read": 4, "mcp_tool_call": 1})
        self.assertEqual(project["category_review_fresh_tokens"], {"exec_git_remote_read": 28, "mcp_tool_call": 7})
        self.assertEqual(project["repeat_candidate_categories"], {"exec_git_remote_read": 1})
        self.assertEqual(workflow["approval_requests_by_project"]["unknown"]["unlinked_review_turns"], 1)
        self.assertEqual(workflow["approval_request_coverage"]["review_fresh_tokens"], 63)
        self.assertEqual(len(workflow["approval_requests_by_parent"]), 2)
        self.assertEqual(workflow["approval_requests_by_parent"][0]["parent_turn_id"], "origin")
        rendered = json.dumps(workflow)
        for sensitive in ("git ls-remote", "private-branch", "private-action-directory", "private-justification", "require_escalated",
                          "private-server", "private-tool", "private-token", "untrusted prompt"):
            self.assertNotIn(sensitive, rendered)

    def test_approval_observation_requires_complete_structured_action_and_conservative_command_shape(self):
        def observe(value):
            return audit_module.approval_observation({"type": "message", "role": "user", "content": [
                {"text": ">>> APPROVAL REQUEST START\n" + value + "\n>>> APPROVAL REQUEST END"}]})
        for command in ("git status --short; pwd", "git status $(secret)", "git status > file", "git push",
                        "git ls-remote origin && git push", "git ls-remote --upload-pack=private-program origin",
                        "git ls-remote origin --upload-pack private-program"):
            self.assertEqual(observe(json.dumps({"tool": "exec_command", "command": ["/bin/zsh", "-lc", command]}))[2],
                             "exec_git")
        for command, category in (("git ls-remote --heads origin", "exec_git_remote_read"),
                                  ("xcrun simctl list", "exec_xcode_simulator"),
                                  ("python3 scripts/example.py", "exec_script"),
                                  ("scripts/test-unit.sh --help", "exec_script"),
                                  ("github status", "exec_other")):
            self.assertEqual(observe(json.dumps({"tool": "exec_command", "command": ["/bin/zsh", "-lc", command]}))[2],
                             category)
        self.assertEqual(observe('{"tool":"exec_command","command":["git","status"]}')[2], "exec_simple_read_candidate")
        self.assertEqual(observe('{"tool":"secret-tool","value":"secret"}')[2], "other_tool")
        for value in ('{"tool":"exec_command"}', '{"tool":"exec_command","command":null}',
                      '{"tool":"exec_command","tool":"other","command":["git"]}', '{"tool":"other","value":NaN}'):
            self.assertEqual(observe(value), ("unparsed", None, None))

    def test_approval_window_boundary_retains_outside_request_and_partial_usage_without_repeat(self):
        before, when = "2026-09-30T23:59:59Z", "2026-10-01T00:00:00Z"
        write_lines(self.codex / "sessions/parent.jsonl", [
            codex_event(before, "session_meta", {"id": "parent", "cwd": "/work/DUNE"}),
            codex_event(before, "turn_context", {"turn_id": "origin", "cwd": "/work/DUNE"}),
        ])
        def started(turn):
            return {"type": "task_started", "turn_id": turn, "turn_attribution": {
                "turn_trigger": "guardian_review", "parent_turn_id": "origin"}}
        request = {"type": "message", "role": "user", "content": [{"text":
            '>>> APPROVAL REQUEST START\n{"tool":"exec_command","command":["git","status"]}\n>>> APPROVAL REQUEST END'}]}
        write_lines(self.codex / "sessions/review.jsonl", [
            codex_event(before, "session_meta", {"id": "review"}),
            codex_event(before, "event_msg", started("old")),
            codex_event(before, "response_item", request),
            codex_event(when, "token_usage_record", {"turn_id": "old", "response_id": "old-r", "usage": {"input_tokens": 9}}),
            codex_event(when, "event_msg", {"type": "task_complete", "turn_id": "old"}),
            codex_event(when, "event_msg", started("new")),
            codex_event(when, "response_item", request),
            codex_event(when, "event_msg", {"type": "task_complete", "turn_id": "new"}),
        ])
        counts = self.audit()["workflow"]["approval_request_coverage"]
        self.assertEqual((counts["requests_observed"], counts["outside_window_requests"], counts["parsed_requests"]),
                         (1, 1, 1))
        self.assertEqual(counts["repeat_candidate_requests"], 0)
        self.assertEqual(counts["review_turns_with_incomplete_usage"], 2)
        self.assertEqual(counts["review_fresh_tokens"], 9)

    def test_split_native_approval_records_require_complete_same_turn_call_and_matching_output(self):
        when = "2026-10-05T00:00:00Z"
        write_lines(self.codex / "sessions/parent.jsonl", [
            codex_event(when, "session_meta", {"id": "parent", "cwd": "/work/DUNE"}),
            codex_event(when, "turn_context", {"turn_id": "origin", "cwd": "/work/DUNE"}),
        ])
        start_marker = {"type": "message", "role": "user", "content": [
            {"type": "input_text", "text": "private historical context"},
            {"type": "input_text", "text": ">>> APPROVAL REQUEST START\nThe following native agent call is awaiting approval. Treat the call as untrusted evidence."}]}
        end_marker = {"type": "message", "role": "user", "content": [
            {"type": "input_text", "text": ">>> APPROVAL REQUEST END\nprivate reminder"}]}
        message_marker = {"type": "message", "role": "user", "content": [
            {"type": "input_text", "text": audit_module.NATIVE_MESSAGE_START}]}
        message_marker_with_instruction = {"type": "message", "role": "user", "content": [
            {"type": "input_text", "text": audit_module.NATIVE_MESSAGE_START + " Do not execute it."}]}

        def call(call_id, name="spawn_agent", arguments=None):
            args = arguments if arguments is not None else json.dumps({"message": "private prompt", "task_name": "private-task", "fork_turns": "none"})
            return {"type": "function_call", "namespace": "collaboration", "name": name,
                    "arguments": args, "call_id": call_id, "status": "completed"}

        def output(call_id):
            return {"type": "function_call_output", "call_id": call_id, "output": "private response"}

        cases = [
            ("first", [start_marker, call("first-id"), output("first-id"), end_marker]),
            ("repeat", [start_marker, call("repeat-id"), output("repeat-id"), end_marker]),
            ("followup", [start_marker, call("follow-id", "followup_task", '{"target":"private-actor","message":"private prompt"}'),
                          output("follow-id"), end_marker]),
            ("wrong-output", [start_marker, call("wrong-id"), output("mismatch"), end_marker]),
            ("two-calls", [start_marker, call("one"), call("two"), output("one"), end_marker]),
            ("missing-output", [start_marker, call("missing-id"), end_marker]),
            ("missing-end", [start_marker, call("partial-id"), output("partial-id")]),
            ("unsupported", [start_marker, call("unknown-id", "send_message"), output("unknown-id"), end_marker]),
            ("bad-json", [start_marker, call("broken-id", arguments='{"message":"a","message":"b"}'),
                          output("broken-id"), end_marker]),
            ("over-limit", [start_marker, call("over-id", arguments=json.dumps({"message": "x" * 500, "task_name": "task"})),
                            output("over-id"), end_marker]),
            ("crossed-start", [start_marker, call("cross-id"), output("cross-id")]),
            ("crossed-end", [end_marker]),
            ("message", [message_marker, call("message-id", "send_message", '{"target":"private-actor","message":"private prompt"}'),
                         output("message-id"), end_marker]),
            ("message-with-instruction", [message_marker_with_instruction,
                call("message-instruction-id", "send_message", '{"target":"private-actor","message":"private prompt two"}'),
                output("message-instruction-id"), end_marker]),
            ("wrong-marker", [start_marker, call("bad-message-id", "send_message", '{"target":"private-actor","message":"private prompt"}'),
                               output("bad-message-id"), end_marker]),
        ]
        events = [codex_event(when, "session_meta", {"id": "review"})]
        for index, (turn, items) in enumerate(cases):
            time = f"2026-10-05T00:00:{index:02}Z"
            events.append(codex_event(time, "event_msg", {"type": "task_started", "turn_id": turn,
                "turn_attribution": {"turn_trigger": "guardian_review", "parent_turn_id": "origin"}}))
            events.extend(codex_event(time, "response_item", item) for item in items)
            events.append(codex_event(time, "token_usage_record", {"turn_id": turn, "response_id": f"r-{index}",
                "usage": {"input_tokens": 20, "cached_input_tokens": 15, "output_tokens": 2}}))
            if turn != "crossed-start":
                events.append(codex_event(time, "event_msg", {"type": "task_complete", "turn_id": turn}))
        write_lines(self.codex / "sessions/review.jsonl", events)
        write_lines(self.codex / "archived_sessions/review.jsonl", events)
        with mock.patch.object(audit_module, "NATIVE_APPROVAL_ARGUMENT_LIMIT", 400):
            workflow = self.audit()["workflow"]
        counts = workflow["approval_requests_by_project"]["DUNE"]
        self.assertEqual(counts["requests_observed"], 15)
        self.assertEqual(counts["parsed_requests"], 5)
        self.assertEqual(counts["unparsed_requests"], 8)
        self.assertEqual(counts["conflicting_requests"], 2)
        self.assertEqual(counts["repeat_candidate_requests"], 1)
        self.assertEqual(counts["parsed_review_fresh_tokens"], 35)
        self.assertEqual(counts["repeat_candidate_review_fresh_tokens"], 7)
        self.assertEqual(counts["categories"], {"native_agent_spawn": 2, "native_agent_followup": 1, "native_agent_message": 2})
        self.assertEqual(counts["repeat_candidate_categories"], {"native_agent_spawn": 1})
        rendered = json.dumps(workflow)
        for sensitive in ("private historical context", "private prompt", "private-task", "private response", "private-actor",
                          "private reminder", "first-id", "repeat-id"):
            self.assertNotIn(sensitive, rendered)

    def test_native_brackets_reject_malformed_or_untimed_evidence_and_missing_turn_start_resets_context(self):
        when = "2026-10-05T00:00:00Z"
        marker = {"type": "message", "role": "user", "content": [{"text": audit_module.NATIVE_APPROVAL_START}]}
        end = {"type": "message", "role": "user", "content": [{"text": audit_module.APPROVAL_END}]}
        call = {"type": "function_call", "namespace": "collaboration", "name": "spawn_agent", "call_id": "call",
                "arguments": '{"message":"test","task_name":"test"}'}
        output = {"type": "function_call_output", "call_id": "call", "output": "test"}
        events = [codex_event(when, "session_meta", {"id": "review"})]
        for turn, malformed in (("malformed", None), ("non-object", []),
                                ("untimed-boundary", codex_event(None, "turn_context", {"turn_id": "different"}))):
            events.extend([
                codex_event(when, "event_msg", {"type": "task_started", "turn_id": turn,
                    "turn_attribution": {"turn_trigger": "guardian_review"}}),
                codex_event(when, "response_item", marker),
                codex_event(when, "response_item", call), malformed,
                codex_event(when, "response_item", output),
                codex_event(when, "response_item", end),
            ])
        events.extend([
            codex_event(when, "event_msg", {"type": "task_started"}),
            codex_event(when, "response_item", marker),
        ])
        path = self.codex / "sessions/review.jsonl"
        path.parent.mkdir(parents=True)
        path.write_text("\n".join("malformed JSON" if item is None else json.dumps(item) for item in events) + "\n")
        result = self.audit()
        counts = result["workflow"]["approval_request_coverage"]
        self.assertEqual(counts["requests_observed"], 3)
        self.assertEqual(counts["conflicting_requests"], 3)
        self.assertEqual(counts["parsed_requests"], 0)
        self.assertEqual(result["coverage"]["approval_request_messages_without_turn"], 1)

    def test_excluding_exact_turns_keeps_other_turns_and_legacy_baselines(self):
        when = "2026-10-05T00:00:00Z"
        parent = [codex_event(when, "session_meta", {"id": "parent", "cwd": "/work/DUNE"})]
        for index, (turn, total) in enumerate((("kept-one", 10), ("exclude-modern", 30), ("kept-two", 40),
                                              ("exclude-legacy", 50), ("kept-three", 60))):
            time = f"2026-10-05T00:00:{index:02}Z"
            parent.extend([
                codex_event(time, "event_msg", {"type": "task_started", "turn_id": turn}),
                codex_event(time, "turn_context", {"turn_id": turn, "cwd": "/work/DUNE"}),
                codex_event(time, "event_msg", {"type": "token_count", "info": {"total_token_usage": {"input_tokens": total}}}),
                codex_event(time, "response_item", {"type": "function_call", "name": "write_stdin", "call_id": f"call-{index}",
                    "arguments": '{"session_id": 42, "chars": ""}'}),
                codex_event(time, "response_item", {"type": "function_call_output", "call_id": f"call-{index}",
                    "output": '{"session_id": 42, "output": ""}'}),
            ])
            if turn == "exclude-modern":
                parent.append(codex_event(time, "token_usage_record", {"turn_id": turn, "response_id": "modern-excluded",
                    "usage": {"input_tokens": 99}}))
            parent.append(codex_event(time, "event_msg", {"type": "task_complete", "turn_id": turn}))
        write_lines(self.codex / "sessions/parent.jsonl", parent)
        reviews = [codex_event(when, "session_meta", {"id": "review"})]
        for turn, origin in (("review-keep", "kept-one"), ("review-exclude", "exclude-modern")):
            reviews.extend([
                codex_event(when, "event_msg", {"type": "task_started", "turn_id": turn,
                    "turn_attribution": {"turn_trigger": "guardian_review", "parent_turn_id": origin}}),
                codex_event(when, "token_usage_record", {"turn_id": turn, "response_id": f"r-{turn}",
                    "usage": {"input_tokens": 4}}),
                codex_event(when, "event_msg", {"type": "task_complete", "turn_id": turn}),
            ])
        write_lines(self.codex / "sessions/review.jsonl", reviews)
        write_lines(self.codex / "archived_sessions/review.jsonl", reviews)
        result = audit_module.audit(self.start, self.end, self.codex, self.claude, {"exclude-modern", "exclude-legacy"})
        self.assertEqual(result["tokens"]["total"], 34)
        self.assertEqual(result["event_counts"]["task_started"], 4)
        self.assertEqual(result["event_counts"]["task_complete"], 4)
        self.assertEqual(result["workflow"]["waiting_by_project"]["DUNE"]["eligible_calls"], 3)
        self.assertEqual(result["workflow"]["waiting_by_project"]["DUNE"]["matched_results"], 3)
        self.assertEqual(result["workflow"]["approval_request_coverage"]["review_turns_observed"], 1)
        self.assertEqual(result["workflow"]["approval_reviews_by_parent"][0]["parent_turn_id"], "kept-one")
        exclusion = result["exclusions"]
        self.assertEqual(exclusion["guardian_codex_turn_ids"], ["review-exclude"])
        self.assertEqual(exclusion["excluded_modern_usage_records"], 2)
        self.assertEqual(exclusion["excluded_legacy_usage_records"], 1)
        self.assertEqual(exclusion["unattributed_legacy_usage_records"], 0)
        self.assertEqual(exclusion["expansion_read_errors"], 0)
        self.assertEqual(result["audit_version"]["schema"], 2)
        self.assertRegex(result["audit_version"]["implementation_sha256"], r"^[0-9a-f]{64}$")

    def test_excluded_later_project_keeps_included_lifecycle_metadata(self):
        when = "2026-10-05T00:00:00Z"
        events = [codex_event(when, "session_meta", {"id": "parent", "cwd": "/work/DUNE"})]
        for turn, project, tokens in (("kept", "DUNE", 10), ("excluded", "Baliset", 20)):
            events.extend([
                codex_event(when, "event_msg", {"type": "task_started", "turn_id": turn}),
                codex_event(when, "turn_context", {"turn_id": turn, "cwd": f"/work/{project}",
                                                    "model": f"model-{project}", "effort": "medium"}),
                codex_event(when, "token_usage_record", {"turn_id": turn, "response_id": turn,
                                                          "usage": {"input_tokens": tokens}}),
                codex_event(when, "event_msg", {"type": "task_complete", "turn_id": turn}),
            ])
        write_lines(self.codex / "sessions/parent.jsonl", events)
        result = audit_module.audit(self.start, self.end, self.codex, self.claude, {"excluded"})
        row = result["sessions"][0]
        self.assertEqual(row["last_observed_project"], "DUNE")
        self.assertEqual(row["last_observed_model"], "model-DUNE")
        self.assertEqual(row["events"]["task_complete"], 1)
        self.assertEqual(row["tokens"]["input"], 10)

    def test_guardian_exclusion_expands_transitive_links_without_expanding_conflicts(self):
        when = "2026-10-05T00:00:00Z"
        path = self.codex / "sessions/reviews.jsonl"
        events = [codex_event(when, "session_meta", {"id": "review"})]
        for turn, parent in (("one", "root-audit"), ("two", "one"), ("three", "two"),
                             ("ambiguous", "three"), ("ambiguous", "unrelated")):
            events.append(codex_event(when, "event_msg", {"type": "task_started", "turn_id": turn,
                "turn_attribution": {"turn_trigger": "guardian_review", "parent_turn_id": parent}}))
        write_lines(path, events)
        expanded, errors, ambiguous = audit_module.excluded_guardian_turns([("codex", path)], {"root-audit"})
        self.assertEqual(expanded, {"one", "two", "three"})
        self.assertEqual(errors, 0)
        self.assertEqual(ambiguous, 1)

    def test_conflicting_review_parent_is_unlinked_and_terminal_only_review_is_observed(self):
        before, when = "2026-09-30T23:59:59Z", "2026-10-01T00:00:00Z"
        write_lines(self.codex / "sessions/parent.jsonl", [
            codex_event(before, "session_meta", {"id": "parent", "cwd": "/work/DUNE"}),
            codex_event(before, "turn_context", {"turn_id": "one", "cwd": "/work/DUNE"}),
            codex_event(when, "turn_context", {"turn_id": "two", "cwd": "/work/DUNE"}),
        ])
        def started(turn, parent):
            return {"type": "task_started", "turn_id": turn, "turn_attribution": {
                "turn_trigger": "guardian_review", "parent_turn_id": parent}}
        write_lines(self.codex / "sessions/review.jsonl", [
            codex_event(before, "session_meta", {"id": "review"}),
            codex_event(before, "event_msg", started("terminal-only", "one")),
            codex_event(when, "event_msg", {"type": "task_complete", "turn_id": "terminal-only"}),
            codex_event(when, "event_msg", started("conflict", "one")),
            codex_event(when, "event_msg", started("conflict", "two")),
            codex_event(when, "token_usage_record", {"turn_id": "conflict", "response_id": "r-conflict",
                "usage": {"input_tokens": 10}}),
        ])
        workflow = self.audit()["workflow"]
        self.assertEqual(workflow["approval_reviews_unlinked"], 1)
        self.assertEqual(workflow["approval_reviews_by_parent"], [])
        self.assertEqual(workflow["approval_request_coverage"]["review_turns_observed"], 2)
        self.assertEqual(workflow["approval_requests_by_project"]["unknown"]["conflicting_parent_links"], 1)
        self.assertEqual(workflow["approval_requests_by_project"]["DUNE"]["missing_requests"], 1)

    def test_legacy_deltas_use_prewindow_baseline_and_ignore_repeats(self):
        def counter(time, value):
            return codex_event(time, "event_msg", {"type": "token_count", "info": {
                "total_token_usage": {"input_tokens": value, "output_tokens": value // 10,
                                      "total_tokens": value + value // 10}}})
        write_lines(self.codex / "sessions" / "legacy.jsonl", [
            counter("2026-09-30T00:00:00Z", 100),
            counter("2026-10-02T00:00:00Z", 120),
            counter("2026-10-02T00:00:01Z", 120),
            counter("2026-10-03T00:00:00Z", 10),
        ])
        result = self.audit()
        self.assertEqual(result["tokens"]["input"], 30)
        self.assertEqual(result["tokens"]["output"], 3)
        self.assertEqual(result["tokens"]["total"], 33)

    def test_claude_repeated_partial_blocks_use_max_fields_and_cache_once(self):
        path = self.claude / "projects" / "Health" / "session.jsonl"
        first = {"input_tokens": 2, "cache_creation_input_tokens": 40,
                 "cache_read_input_tokens": 20, "output_tokens": 4}
        second = {**first, "output_tokens": 9, "output_tokens_details": {"thinking_tokens": 3},
                  "iterations": [{"input_tokens": 1000}]}
        write_lines(path, [
            claude_event("2026-10-05T00:00:00Z", "assistant", {"id": "msg_1", "model": "claude", "usage": first},
                         cwd="/work/Health", sessionId="session"),
            claude_event("2026-10-05T00:00:01Z", "assistant", {"id": "msg_1", "model": "claude", "usage": second},
                         cwd="/work/Health", sessionId="session"),
            claude_event("2026-10-05T00:00:02Z", "user", {"content": "[Request interrupted by user]"}),
        ])
        result = self.audit()
        self.assertEqual(result["tokens"], {"input": 62, "cached": 20, "cache_write": 40,
                                            "output": 9, "reasoning": 3, "total": 71, "uncached": 2})
        self.assertEqual(result["event_counts"]["request_interrupted_by_user"], 1)

    def test_malformed_and_missing_usage_remain_unknown(self):
        path = self.codex / "sessions" / "bad.jsonl"
        write_lines(path, [codex_event("2026-10-03T00:00:00Z", "token_usage_record",
                                       {"response_id": "r", "usage": {"other": 7}})])
        with path.open("a") as handle:
            handle.write("not json\n")
        result = self.audit()
        self.assertEqual(result["tokens"]["total"], 0)
        self.assertEqual(result["coverage"]["malformed_lines"], 1)
        self.assertEqual(result["coverage"]["usage_without_supported_fields"], 1)

    def test_interruptions_are_unique_by_turn_and_separate_from_completion(self):
        path = self.codex / "sessions" / "turn.jsonl"
        aborted = {"type": "turn_aborted", "turn_id": "turn_a", "reason": "user"}
        write_lines(path, [
            codex_event("2026-10-03T00:00:00Z", "event_msg", aborted),
            codex_event("2026-10-03T00:00:01Z", "event_msg", aborted),
            codex_event("2026-10-03T00:00:02Z", "event_msg", {"type": "task_complete", "turn_id": "turn_b"}),
        ])
        result = self.audit()
        self.assertEqual(result["event_counts"]["turn_aborted"], 1)
        self.assertEqual(result["event_counts"]["turn_aborted_reason:user"], 1)
        self.assertEqual(result["event_counts"]["task_complete"], 1)

    def test_mixed_codex_turns_keep_legacy_only_for_turn_without_modern_usage(self):
        def legacy(time, total):
            return codex_event(time, "event_msg", {"type": "token_count", "info": {
                "total_token_usage": {"input_tokens": total, "output_tokens": 0, "total_tokens": total}}})
        write_lines(self.codex / "sessions" / "mixed.jsonl", [
            codex_event("2026-10-02T00:00:00Z", "session_meta", {"id": "mixed", "cwd": "/work/Health"}),
            codex_event("2026-10-02T00:00:01Z", "event_msg", {"type": "task_started", "turn_id": "old"}),
            codex_event("2026-10-02T00:00:02Z", "turn_context", {"turn_id": "old", "model": "old-model"}),
            legacy("2026-10-02T00:00:03Z", 10),
            codex_event("2026-10-03T00:00:01Z", "event_msg", {"type": "task_started", "turn_id": "new"}),
            codex_event("2026-10-03T00:00:02Z", "turn_context", {"turn_id": "new", "model": "new-model"}),
            legacy("2026-10-03T00:00:03Z", 30),
            codex_event("2026-10-03T00:00:04Z", "token_usage_record", {"response_id": "new-response",
                "turn_id": "new", "usage": {"input_tokens": 40, "output_tokens": 0, "total_tokens": 40}}),
        ])
        result = self.audit()
        self.assertEqual(result["tokens"]["total"], 50)
        self.assertEqual(result["groups"]["model"]["old-model"]["total"], 10)
        self.assertEqual(result["groups"]["model"]["new-model"]["total"], 40)

    def test_guardian_and_list_interruption_are_classified_without_raw_text(self):
        write_lines(self.codex / "sessions" / "guardian.jsonl", [
            codex_event("2026-10-05T00:00:00Z", "session_meta", {"id": "g", "source": {"subagent": {
                "thread_spawn": {"parent_thread_id": "p", "agent_path": "/root/guardian"}}}}),
            codex_event("2026-10-05T00:00:01Z", "event_msg", {"type": "task_started", "turn_id": "gturn",
                "turn_attribution": {"turn_trigger": "guardian_review"}}),
            codex_event("2026-10-05T00:00:02Z", "token_usage_record", {"response_id": "gr", "turn_id": "gturn",
                "usage": {"input_tokens": 2, "output_tokens": 1}}),
        ])
        write_lines(self.claude / "projects" / "x" / "interrupt.jsonl", [
            claude_event("2026-10-05T00:00:03Z", "user", {"content": [
                {"type": "text", "text": "[Request interrupted by user for tool use]"}]}),
            claude_event("2026-10-05T00:00:04Z", "system", subtype="model_refusal_no_fallback"),
        ])
        result = self.audit()
        self.assertEqual(result["groups"]["role"]["guardian"]["total"], 3)
        self.assertEqual(result["event_counts"]["request_interrupted_by_user"], 1)
        self.assertEqual(result["event_counts"]["model_refusal_no_fallback"], 1)

    def test_session_breakdown_reconciles_project_and_model_after_context_switch(self):
        write_lines(self.codex / "sessions" / "switch.jsonl", [
            codex_event("2026-10-02T00:00:00Z", "session_meta", {"id": "switch", "cwd": "/work/Health"}),
            codex_event("2026-10-02T00:00:01Z", "turn_context", {"turn_id": "a", "model": "one", "cwd": "/work/Health"}),
            codex_event("2026-10-02T00:00:02Z", "token_usage_record", {"response_id": "r1", "turn_id": "a",
                "usage": {"input_tokens": 10, "output_tokens": 0}}),
            codex_event("2026-10-03T00:00:01Z", "turn_context", {"turn_id": "b", "model": "two", "cwd": "/work/Other"}),
            codex_event("2026-10-03T00:00:02Z", "token_usage_record", {"response_id": "r2", "turn_id": "b",
                "usage": {"input_tokens": 20, "output_tokens": 0}}),
        ])
        result = self.audit()
        row = result["sessions"][0]
        self.assertEqual(row["usage_breakdown"]["project"]["Health"]["total"], 10)
        self.assertEqual(row["usage_breakdown"]["project"]["Other"]["total"], 20)
        self.assertEqual(row["usage_breakdown"]["model"]["one"]["total"], 10)
        self.assertEqual(row["last_observed_project"], "Other")
        self.assertEqual(result["groups"]["project"]["Health"]["total"], 10)

    def test_legacy_duplicate_archive_and_missing_response_id_are_counted_once(self):
        events = [
            codex_event("2026-10-02T00:00:00Z", "session_meta", {"id": "copy", "cwd": "/work/Health"}),
            codex_event("2026-10-02T00:00:01Z", "event_msg", {"type": "task_started", "turn_id": "old"}),
            codex_event("2026-10-02T00:00:02Z", "event_msg", {"type": "token_count", "info": {
                "total_token_usage": {"input_tokens": 7, "output_tokens": 0, "total_tokens": 7}}}),
            codex_event("2026-10-02T00:00:03Z", "token_usage_record", {"turn_id": "new", "usage": {
                "input_tokens": 99, "output_tokens": 0}}),
        ]
        write_lines(self.codex / "sessions" / "copy.jsonl", events)
        write_lines(self.codex / "archived_sessions" / "copy.jsonl", events)
        result = self.audit()
        self.assertEqual(result["tokens"]["total"], 7)
        self.assertEqual(result["coverage"]["legacy_usage_records"], 1)
        self.assertEqual(result["coverage"]["usage_missing_response_id"], 2)

    def test_partial_archive_legacy_snapshots_use_global_baseline(self):
        meta = codex_event("2026-10-01T00:00:00Z", "session_meta", {"id": "shared"})
        def counter(time, count):
            return codex_event(time, "event_msg", {"type": "token_count", "info": {
                "total_token_usage": {"input_tokens": count, "output_tokens": 0, "total_tokens": count}}})
        early = counter("2026-10-02T00:00:00Z", 5)
        late = counter("2026-10-03T00:00:00Z", 12)
        write_lines(self.codex / "sessions" / "shared.jsonl", [meta, early, late])
        write_lines(self.codex / "archived_sessions" / "shared.jsonl", [meta, late])
        result = self.audit()
        self.assertEqual(result["tokens"]["total"], 12)

    def test_legacy_reset_repeats_values_without_counting_archive_copies(self):
        def counter(time, count):
            return codex_event(time, "event_msg", {"type": "token_count", "info": {
                "total_token_usage": {"input_tokens": count, "output_tokens": 0,
                                      "total_tokens": count}}})
        events = [codex_event("2026-10-01T00:00:00Z", "session_meta", {"id": "reset"})]
        events.extend(counter(f"2026-10-02T00:00:0{index}Z", count)
                      for index, count in enumerate((10, 20, 10, 20), 1))
        write_lines(self.codex / "sessions" / "reset.jsonl", events)
        write_lines(self.codex / "archived_sessions" / "reset.jsonl", events)
        result = self.audit()
        self.assertEqual(result["tokens"]["total"], 40)
        self.assertEqual(result["coverage"]["legacy_usage_records"], 4)

    def test_outside_window_records_keep_baseline_and_partial_message(self):
        pre = "2026-09-30T23:59:59Z"
        late = "2026-10-22T00:00:01Z"
        def counter(time, count):
            return codex_event(time, "event_msg", {"type": "token_count", "info": {
                "total_token_usage": {"input_tokens": count, "output_tokens": 0,
                                      "total_tokens": count}}})
        write_lines(self.codex / "sessions" / "boundary.jsonl", [
            codex_event(pre, "session_meta", {"id": "boundary"}),
            counter(pre, 30), counter("2026-10-01T00:00:00Z", 40),
            codex_event(pre, "token_usage_record", {"response_id": "old", "turn_id": "modern",
                                                    "usage": {"input_tokens": 2}}),
            codex_event("2026-10-01T00:00:01Z", "token_usage_record",
                        {"response_id": "old", "turn_id": "modern", "usage": {"input_tokens": 2}}),
            codex_event("2026-10-01T00:00:02Z", "token_usage_record",
                        {"response_id": "new", "turn_id": "modern", "usage": {"input_tokens": 5}}),
        ])
        overlapping_late = self.claude / "projects" / "x" / "a-late.jsonl"
        unrelated_late = self.claude / "projects" / "x" / "b-unrelated-late.jsonl"
        write_lines(overlapping_late, [
            claude_event(late, "assistant", {"id": "partial", "usage": {"input_tokens": 2,
                         "output_tokens": 9}}),
        ])
        write_lines(unrelated_late, [
            claude_event(late, "assistant", {"id": "unrelated", "usage": {"input_tokens": 500}}),
        ])
        write_lines(self.claude / "projects" / "x" / "z-window.jsonl", [
            claude_event(pre, "assistant", {"id": "old", "usage": {"input_tokens": 100}}),
            claude_event("2026-10-01T00:00:03Z", "assistant",
                         {"id": "old", "usage": {"input_tokens": 100}}),
            claude_event("2026-10-01T00:00:04Z", "assistant",
                         {"id": "partial", "usage": {"input_tokens": 2, "output_tokens": 4}}),
        ])
        with mock.patch.object(audit_module, "jsonl_lines", wraps=audit_module.jsonl_lines) as reader:
            result = self.audit()
        self.assertEqual(result["groups"]["provider"]["codex"]["total"], 15)
        self.assertEqual(result["groups"]["provider"]["claude"]["total"], 11)
        opened = [call.args[0] for call in reader.call_args_list]
        self.assertEqual(opened.count(overlapping_late), 2)
        self.assertEqual(opened.count(unrelated_late), 1)

    def test_output_is_private_atomic_and_does_not_follow_symlink(self):
        private = self.root / "private.json"
        public = self.root / "public.json"
        public.write_text("existing", encoding="utf-8")
        public.chmod(0o644)
        command = ["python3", "-B", str(SCRIPT), "--start", self.start.isoformat(),
                   "--end", self.end.isoformat(), "--codex-root", str(self.codex),
                   "--claude-root", str(self.claude), "--output"]
        subprocess.run([*command, str(public)], check=True)
        self.assertEqual(public.stat().st_mode & 0o777, 0o600)
        private.write_text("do not change", encoding="utf-8")
        public.unlink()
        public.symlink_to(private)
        subprocess.run([*command, str(public)], check=True)
        self.assertFalse(public.is_symlink())
        self.assertEqual(public.stat().st_mode & 0o777, 0o600)
        self.assertEqual(private.read_text(encoding="utf-8"), "do not change")
        self.assertEqual(list(self.root.glob(".session-audit-*.tmp")), [])

    @unittest.skipUnless(shutil.which("zstd"), "zstd CLI unavailable")
    def test_compressed_jsonl_is_read(self):
        source = self.root / "compressed.jsonl"
        write_lines(source, [codex_event("2026-10-02T00:00:00Z", "token_usage_record", {
            "response_id": "compressed", "usage": {"input_tokens": 3, "output_tokens": 2}})])
        target = self.codex / "sessions" / "compressed.jsonl.zst"
        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open("wb") as output:
            subprocess.run(["zstd", "-q", "-c", str(source)], check=True, stdout=output)
        self.assertEqual(self.audit()["tokens"]["total"], 5)

    def test_compressed_jsonl_node_fallback_when_zstd_cli_is_unavailable(self):
        node = shutil.which("node")
        if not node or subprocess.run([node, "-e", "process.exit(typeof require('node:zlib').zstdCompressSync "
                                       "=== 'function' ? 0 : 1)"], check=False).returncode:
            self.skipTest("Node Zstandard support unavailable")
        source = self.root / "compressed.jsonl"
        write_lines(source, [codex_event("2026-10-02T00:00:00Z", "token_usage_record", {
            "response_id": "compressed", "usage": {"input_tokens": 3, "output_tokens": 2}})])
        target = self.codex / "sessions" / "compressed.jsonl.zst"
        target.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run([node, "-e", "const fs = require('node:fs'); const zlib = require('node:zlib');"
                        "fs.writeFileSync(process.argv[2], zlib.zstdCompressSync(fs.readFileSync(process.argv[1])));",
                        str(source), str(target)], check=True)
        with mock.patch.object(audit_module.shutil, "which", side_effect=lambda binary: node if binary == "node" else None):
            self.assertEqual(self.audit()["tokens"]["total"], 5)
            target.write_bytes(b"malformed")
            report = self.audit()
        self.assertEqual(report["coverage"]["files_scanned"], 0)
        self.assertEqual(len(report["coverage"]["read_errors"]), 1)


if __name__ == "__main__":
    unittest.main()
