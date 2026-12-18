#!/usr/bin/env python3
"""Verify both CoreSimulator and the selected Xcode recognize a live destination."""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import time


MAX_STDERR_CHARS = 2000
STDERR_CONTROLS = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]")


def destination_fields(row: str) -> dict[str, str]:
    if not (row.startswith("{") and row.endswith("}")):
        return {}

    fields = {}
    parts = row[1:-1].split(",")
    for index, part in enumerate(parts):
        key, separator, value = part.partition(":")
        key = key.strip()
        if not separator or key in fields:
            return {}
        if key == "name":
            # Xcode prints the unescaped display name after the identity fields.
            fields["name"] = ",".join([value, *parts[index + 1:]]).strip()
            break
        fields[key] = value.strip()
    return fields


def object_entries(value: object, field: str) -> list[dict]:
    if not isinstance(value, list):
        raise ValueError(f"{field} must be an array")
    for index, entry in enumerate(value):
        if not isinstance(entry, dict):
            raise ValueError(f"{field}[{index}] must be an object")
    return value


def validate(devices: object, runtimes: object, destinations: str, udid: str, platform: str) -> dict:
    if not isinstance(devices, dict):
        raise ValueError("simctl devices response must be an object")
    device_groups = devices.get("devices")
    if not isinstance(device_groups, dict):
        raise ValueError("simctl devices field devices must be an object")

    matches = []
    for runtime, entries in device_groups.items():
        for device in object_entries(entries, "simctl devices runtime entries"):
            if device.get("udid") == udid:
                matches.append((runtime, device))
    if len(matches) != 1:
        raise ValueError("Expected exactly one matching simulator device")
    runtime_id, device = matches[0]
    if device.get("state") != "Booted" or device.get("isAvailable") is not True:
        raise ValueError(f"Simulator is not booted and available: {device.get('state')}")
    prefix = f"com.apple.CoreSimulator.SimRuntime.{platform}-"
    if not runtime_id.startswith(prefix):
        raise ValueError(f"Simulator runtime is not for {platform}: {runtime_id}")
    if not isinstance(runtimes, dict):
        raise ValueError("simctl runtimes response must be an object")
    runtime_entries = object_entries(runtimes.get("runtimes"), "simctl runtimes field runtimes")
    runtime_matches = [item for item in runtime_entries if item.get("identifier") == runtime_id]
    if len(runtime_matches) != 1 or runtime_matches[0].get("isAvailable") is not True:
        raise ValueError(f"Simulator runtime is unavailable: {runtime_id}")
    version = runtime_matches[0].get("version")
    if not isinstance(version, str) or not re.fullmatch(r"\d+(?:\.\d+)*", version):
        raise ValueError(f"Simulator runtime has no valid version: {version!r}")

    # CoreSimulator bootstatus alone can succeed while Xcode sees OS (null).
    # Require the same available ID, OS, and architecture in Xcode's readback.
    available = False
    for line in destinations.splitlines():
        row = line.strip()
        if re.fullmatch(r"(?:Ineligible destinations(?: for .+)?|Destinations incompatible with .+):", row):
            break
        if re.fullmatch(r"(?:Available destinations(?: for .+)?|Destinations compatible with .+):", row):
            available = True
            continue
        if not available:
            continue

        fields = destination_fields(row)
        name = fields.get("name", "")
        # Xcode also prints a trailing error after the name for ineligible rows.
        # Accept that delimiter as name text only when CoreSimulator confirms it.
        if "error" in fields or (re.search(r",\s*error\s*:", name)
                                 and name != device.get("name")):
            continue
        architecture = fields.get("arch", "")
        if (fields.get("id") == udid and fields.get("OS") == version
                and fields.get("platform") == f"{platform} Simulator"
                and re.fullmatch(r"[A-Za-z0-9_]+", architecture)):
            return {"udid": udid, "runtime": runtime_id, "version": version,
                    "state": device["state"], "architecture": architecture}
    raise ValueError(f"Selected Xcode does not expose a usable {platform} {version} destination for {udid}")


def output(command: list[str], timeout: int = 30) -> str:
    result = subprocess.run(command, capture_output=True, text=True, check=True, timeout=timeout)
    return result.stdout


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--udid", required=True)
    parser.add_argument("--platform", required=True, choices=("iOS", "watchOS"))
    parser.add_argument("--project", required=True)
    parser.add_argument("--scheme", required=True)
    parser.add_argument("--simctl-timeout", type=int, default=30)
    parser.add_argument("--destination-timeout", type=int, default=30)
    parser.add_argument("--retry-once", action="store_true")
    args = parser.parse_args()
    if args.simctl_timeout < 1 or args.destination_timeout < 1:
        parser.error("readiness command timeouts must be positive")

    attempts = 2 if args.retry_once else 1
    for attempt in range(attempts):
        try:
            devices = json.loads(output(["xcrun", "simctl", "list", "devices", "--json"],
                                        timeout=args.simctl_timeout))
            runtimes = json.loads(output(["xcrun", "simctl", "list", "runtimes", "--json"],
                                         timeout=args.simctl_timeout))
            destinations = output(["xcodebuild", "-showdestinations", "-project", args.project,
                                   "-scheme", args.scheme], timeout=args.destination_timeout)
            readiness = validate(devices, runtimes, destinations, args.udid, args.platform)
            print("Simulator readiness: " + json.dumps(readiness))
            return 0
        except (subprocess.SubprocessError, ValueError) as error:
            if attempt + 1 == attempts:
                raise
            print(f"Simulator readiness attempt failed: {error}. Retrying readback once.",
                  file=sys.stderr, flush=True)
            time.sleep(5)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"Simulator readiness failed: {error}", file=sys.stderr)
        if isinstance(error, (subprocess.CalledProcessError, subprocess.TimeoutExpired)):
            stderr = error.stderr
            # TimeoutExpired can retain bytes even when the command runs in text mode.
            if isinstance(stderr, bytes):
                stderr = stderr.decode("utf-8", errors="replace")
            detail = STDERR_CONTROLS.sub(
                lambda match: f"\\x{ord(match[0]):02x}", (stderr or "").strip())
            if len(detail) > MAX_STDERR_CHARS:
                detail = "…" + detail[-MAX_STDERR_CHARS:]
            for line in detail.splitlines():
                print(f"  | {line}", file=sys.stderr)
        sys.exit(2)
