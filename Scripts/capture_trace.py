#!/usr/bin/env python3
"""Export retained subscription events for one paired device. No control commands.

Use the 1-based sample number in list_devices order. With Matter Desk running,
this joins its live watch. Standalone mode starts a new watch for this process.
The output includes timestamps and normalized readings. Keep it private.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

if __name__ == "__main__":
    sys.dont_write_bytecode = True  # Keep the packaged Scripts folder read-only.
from verify import Client, ToolError, check

CAPACITY = 16384
EVENT_FIELDS = {"sequence", "timeMS", "kind", "endpoint", "key", "value", "state", "cluster", "event"}


def collect(client, node, token):
    cursor = 0
    trace = None
    while True:
        args = dict(node_id=node, watch_id=token, after=cursor, limit=512)
        if trace is not None:
            args["through"] = through
        reply = client.read("get_watch_timeline", **args)
        check(reply["watch_id"] == token, "Subscription changed during capture")
        page = reply["page"]
        check(all(type(page[k]) is int and page[k] >= 0
                  for k in ("format", "startedMS", "capturedMS", "evicted", "through", "next")) and
              page["format"] == 1 and type(page["gap"]) is bool, "Invalid timeline metadata")
        if trace is None:
            trace = {k: page[k] for k in ("format", "startedMS", "capturedMS", "evicted")}
            check(type(page.get("clockWarning", False)) is bool, "Invalid clock warning")
            if page.get("clockWarning"):
                trace["clockWarning"] = True
            trace["events"] = []
            through = page["through"]
            cursor = trace["evicted"]
            check(0 < through - cursor <= CAPACITY,
                  "No events available or invalid timeline. Try --seconds 15.")
            check(page["gap"] is (cursor > 0), "Inconsistent initial gap")
        else:
            check(not page["gap"] and page["through"] == through and
                  page["startedMS"] == trace["startedMS"], "History rolled over. Capture again.")
        check(0 < len(page["events"]) <= 512, "Empty or oversized page")
        for event in page["events"]:
            cursor += 1
            check(set(event) <= EVENT_FIELDS and type(event["sequence"]) is int and
                  event["sequence"] == cursor and cursor <= through,
                  "Invalid timeline fields or sequence gap")
            trace["events"].append(event)
        check(page["next"] == cursor and page["complete"] is (cursor == through),
              "Inconsistent page cursor")
        if page["complete"]:
            return trace


def save(trace, path, binary):
    # Re-parse with the same validation as the desktop before publishing any file.
    raw = json.dumps(trace, separators=(",", ":"), allow_nan=False).encode() + b"\n"
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp, "trace.json")
        stage.write_bytes(raw)
        result = subprocess.run([str(binary), "--trace-summary", str(stage)], capture_output=True, timeout=30)
        check(result.returncode == 0 and json.loads(result.stdout)["retained"] == len(trace["events"]),
              "Replay validation failed. Check that both programs are on the same version.")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(fd, "wb") as out:
            out.write(raw)
    except BaseException:
        path.unlink(missing_ok=True)
        raise


def capture(options):
    check(not os.path.lexists(options.output), "Choose a new path. Existing files will not be replaced.")
    binary = options.binary.resolve()
    with Client(binary) as client:
        names = {t["name"] for t in client.request("tools/list", {})["tools"]}
        check("get_watch_timeline" in names, "Start Matter Desk 1.1 or later.")
        devices = client.read("list_devices")
        check(1 <= options.sample <= len(devices), "Sample number is outside the current device list.")
        node = devices[options.sample - 1]["node_id"]
        info = client.read("watch_device", node_id=node)
        token = info["watch_id"]
        try:
            initial = client.read("get_watch_health", node_id=node, watch_id=token)
            print(f"Sample {options.sample} · {initial['retained']} retained · wait {options.seconds} s", flush=True)
            if options.seconds:
                time.sleep(options.seconds)
            elif not initial["retained"]:
                deadline = time.monotonic() + 10
                while time.monotonic() < deadline:
                    time.sleep(0.25)
                    if client.read("get_watch_health", node_id=node, watch_id=token)["retained"]:
                        break
            trace = collect(client, node, token)
        finally:
            client.read("stop_watch", node_id=node)
    save(trace, options.output, binary)
    print(f"Saved {len(trace['events'])} events · {trace['evicted']} older events overwritten · private readings")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    binary = root / "swift-mcp-matter"
    if not binary.is_file():
        binary = root / ".build/release/swift-mcp-matter"
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="new, private JSON file")
    parser.add_argument("--sample", required=True, type=int, help="1-based device position from list_devices")
    parser.add_argument("--seconds", type=int, default=0, help="additional observation time, 0–3600 seconds")
    parser.add_argument("--binary", type=Path, default=binary)
    args = parser.parse_args()
    if not 0 <= args.seconds <= 3600:
        parser.error("--seconds must be in the range 0–3600")
    try:
        capture(args)
    except KeyboardInterrupt:
        sys.exit("Capture interrupted.")
    except (ToolError, OSError, RuntimeError, ValueError, TypeError, KeyError, subprocess.TimeoutExpired) as error:
        sys.exit(f"Capture failed: {error}")
