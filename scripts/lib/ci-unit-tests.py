#!/usr/bin/env python3
"""Run CI unit tests within the remaining job budget and retain diagnostics."""

import argparse
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time


ROOT = Path(__file__).resolve().parents[2]
XCTEST = re.compile(r"^Test Case '(.+)' (started|passed|failed|skipped)\b")
SWIFT_TEST = re.compile(r"^[◇✔✘➜━\U001007C8\U0010105B\U00100882\U00100884\U0010065F]\s+Test (.+?) (started|passed|failed|skipped|was cancelled)\b")


def remaining_budget(job_started, job_minutes, reserve_seconds, now):
    if job_started <= 0 or job_started > now or job_minutes <= 0 or reserve_seconds <= 0:
        raise ValueError("invalid job clock or budget")
    return max(0, int(job_minutes * 60 - reserve_seconds - (now - job_started)))


def write_progress(path, progress):
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(progress, indent=2) + "\n", encoding="utf-8")
    temporary.replace(path)


def track_line(progress, line, elapsed):
    line = line.strip()
    phase = None
    if line.startswith("Compiling ") and "unit tests before simulator boot" in line:
        phase = "build"
    elif line.endswith("test build succeeded."):
        phase = "simulator-readiness"
    elif line.startswith("Running ") and "unit tests with scheme" in line:
        phase = "test"
    if phase:
        progress["phase"] = phase
        progress["phase_started_seconds"][phase] = round(elapsed, 2)
    match = XCTEST.match(line) or SWIFT_TEST.match(line)
    if match:
        key = "last_started_test" if match[2] == "started" else "last_completed_test"
        progress[key] = {"name": match[1][-500:], "result": match[2],
                         "elapsed_seconds": round(elapsed, 2)}
    return bool(phase)


def run_unit_job(platform, job_started, job_minutes, reserve_seconds, log_dir, command):
    now = time.time()
    budget = remaining_budget(job_started, job_minutes, reserve_seconds, now)
    log_dir.mkdir(parents=True, exist_ok=True)
    log_path = log_dir / "unit-test-runner.log"
    progress_path = log_dir / "unit-test-progress.json"
    progress = {
        "platform": platform, "run_id": os.getenv("GITHUB_RUN_ID"),
        "run_attempt": os.getenv("GITHUB_RUN_ATTEMPT"),
        "job_budget_seconds": job_minutes * 60, "reserve_seconds": reserve_seconds,
        "setup_elapsed_seconds": round(now - job_started, 2),
        "runner_budget_seconds": budget, "status": "running", "phase": "setup",
        "phase_started_seconds": {"setup": 0}, "last_started_test": None,
        "last_completed_test": None,
    }
    started = time.monotonic()
    write_progress(progress_path, progress)
    if budget == 0:
        progress.update(status="budget_exhausted", exit_code=124, elapsed_seconds=0)
        log_path.write_text("CI unit test budget exhausted before runner start.\n")
        write_progress(progress_path, progress)
        print("CI unit test budget exhausted before runner start.", file=sys.stderr)
        return 124
    print(f"CI {platform} unit runner: {budget}s remaining, "
          f"{reserve_seconds}s reserved for diagnostics/upload", flush=True)
    watchdog = [sys.executable, str(ROOT / "scripts/lib/command-deadline.py"),
                "--seconds", str(budget), "--", *command]
    process = None
    exit_code = 1
    last_checkpoint = 0.0
    try:
        with log_path.open("w", encoding="utf-8") as log:
            process = subprocess.Popen(watchdog, stdout=subprocess.PIPE,
                                       stderr=subprocess.STDOUT, text=True,
                                       encoding="utf-8", errors="replace")
            assert process.stdout is not None
            with process.stdout:
                for line in process.stdout:
                    log.write(line)
                    print(line, end="", flush=True)
                    elapsed = time.monotonic() - started
                    phase_changed = track_line(progress, line, elapsed)
                    if phase_changed or elapsed - last_checkpoint >= 5:
                        log.flush()
                        progress["elapsed_seconds"] = round(elapsed, 2)
                        write_progress(progress_path, progress)
                        last_checkpoint = elapsed
            exit_code = process.wait()
            if exit_code < 0:
                exit_code = 128 - exit_code
    except KeyboardInterrupt:
        exit_code = 130
    except OSError as error:
        print(f"CI unit runner diagnostic/launch failure: {error}", file=sys.stderr)
    finally:
        if process is not None and process.poll() is None:
            # The existing watchdog handles SIGTERM and stops its owned group.
            process.terminate()
            try:
                process.wait(timeout=15)
            except subprocess.TimeoutExpired:
                print("CI unit watchdog did not finish cleanup", file=sys.stderr)
        progress.update(status={0: "success", 124: "timeout", 130: "interrupted"}.get(
            exit_code, "failed"), exit_code=exit_code,
            elapsed_seconds=round(time.monotonic() - started, 2))
        write_progress(progress_path, progress)
        print(f"CI unit runner result: {progress['status']} (exit {exit_code}), "
              f"phase {progress['phase']}", flush=True)
    return exit_code


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--platform", choices=("ios", "watch"), required=True)
    parser.add_argument("--job-minutes", type=int, required=True)
    parser.add_argument("--reserve-seconds", type=int, required=True)
    args = parser.parse_args()
    def interrupt(_signum, _frame):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, interrupt)
    try:
        job_started = int(os.environ["DUNE_CI_JOB_STARTED_EPOCH"])
        return run_unit_job(args.platform, job_started, args.job_minutes,
                            args.reserve_seconds, Path(".xcodebuild"),
                            [str(ROOT / "scripts/test-unit.sh"), f"--{args.platform}-only",
                             "--stream-log", "--build-before-boot"])
    except (KeyError, ValueError, OSError) as error:
        print(f"CI unit runner failed: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
