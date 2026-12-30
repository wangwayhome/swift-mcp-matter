#!/usr/bin/env python3
"""Create a standalone, offline chart from a Matter Desk stability or verify.py JSON report."""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import sys

OUTCOMES = ("ok", "incomplete", "topologyChanged", "timeout", "readFailed")
STATES = ("completed", "interrupted", "cancelled", "running")


def require(condition):
    if not condition:
        raise ValueError("Invalid or inconsistent stability report")


def number(value, low, high):
    require(type(value) is int and low <= value <= high)
    return value


def stamp(value):
    require(isinstance(value, str) and len(value) <= 40)
    time = datetime.fromisoformat(value.replace("Z", "+00:00"))
    require(time.tzinfo is not None)
    return int(time.astimezone(timezone.utc).timestamp())


def percentile(ordered, rank):
    if not ordered:
        return None
    return ordered[(len(ordered) * rank + 99) // 100 - 1]


def summarize(row, sample, rounds):
    require(row["sample"] == sample and isinstance(row["samples"], list))
    count = number(row["checked"], 0, rounds)
    require(len(row["samples"]) == count)
    points = []
    reachable = []
    changes = recoveries = good = 0
    previous_failed = False
    for index, point in enumerate(row["samples"], 1):
        require(point["round"] == index and point["outcome"] in OUTCOMES)
        elapsed = number(point["elapsed_ms"], 0, 2**31 - 1)
        changed = number(point["changed_values"], 0, 1_000_000)
        outcome = point["outcome"]
        failed = outcome in ("timeout", "readFailed")
        if not failed:
            reachable.append(elapsed)
            recoveries += int(previous_failed)
        previous_failed = failed
        good += int(outcome == "ok")
        changes += changed
        # Never forward the original dictionaries, even if they have extra fields.
        points.append([stamp(point["finished"]), elapsed, outcome, changed])
    reachable.sort()
    summary = {
        "ok": good, "reachable": len(reachable), "failed_reads": count - len(reachable),
        "recoveries": recoveries, "changed_values": changes, "p50_ms": percentile(reachable, 50),
        "p95_ms": percentile(reachable, 95), "max_ms": percentile(reachable, 100),
        "incomplete": sum(p[2] == "incomplete" for p in points),
        "timeouts": sum(p[2] == "timeout" for p in points),
        "topology_changes": sum(p[2] == "topologyChanged" for p in points),
    }
    require(all(row[key] == value and type(row[key]) is type(value) for key, value in summary.items()))
    return dict(summary, sample=sample, points=points)


def compact(raw):
    data = raw.get("stability", raw)
    state = data["state"]
    require(state in STATES)
    rounds = number(data["rounds"], 1, 600)
    interval = number(data["interval_seconds"], 5, 3600)
    require((rounds - 1) * interval <= 86400)
    require(isinstance(data["devices"], list) and 1 <= len(data["devices"]) <= 32)
    devices = [summarize(row, idx, rounds) for idx, row in enumerate(data["devices"], 1)]
    lengths = [len(d["points"]) for d in devices]
    require(max(lengths) - min(lengths) <= 1)
    target = len(devices) * rounds
    checked, good = sum(lengths), sum(d["ok"] for d in devices)
    passed = state == "completed" and good == target
    require(checked == data["checks_done"] and good == data["ok"] and target == data["total_checks"]
            and data["passed"] is passed and min(lengths) == data["rounds_done"])
    ended = stamp(data["ended"]) if data.get("ended") is not None else None
    if state == "completed":
        require(ended is not None and checked == target)
    return dict(devices=devices, rounds=rounds, interval=interval, target=target, checked=checked,
                good=good, passed=passed, state=state, started=stamp(data["started"]), ended=ended)


def generate(source, output):
    limit = 16 * 1024 * 1024
    if not source.is_file() or source.stat().st_size > limit:
        raise ValueError("Select a JSON report up to 16 MiB")
    with source.open("rb") as file:
        data = file.read(limit + 1)
    require(len(data) <= limit)
    payload = compact(json.loads(data))
    text = json.dumps(payload, ensure_ascii=True, allow_nan=False, separators=(",", ":"))
    # Only whitelisted enum strings, timestamps, numbers and booleans reach the template.
    require("<" not in text and ">" not in text and "&" not in text)
    template = Path(__file__).with_name("stability-report.html").read_text(encoding="utf-8")
    require(template.count("/*REPORT_DATA*/") == 1)
    html = template.replace("/*REPORT_DATA*/", text)
    with os.fdopen(os.open(output, os.O_CREAT | os.O_WRONLY | os.O_EXCL, 0o600), "w", encoding="utf-8") as file:
        file.write(html)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="stability JSON with samples, or verify.py report with stability")
    parser.add_argument("output", type=Path, help="new offline HTML file")
    args = parser.parse_args()
    try:
        generate(args.input, args.output)
        print("Created offline stability report")
    except FileExistsError:
        sys.exit("Choose a new output file. Existing files are not overwritten.")
    except (ValueError, KeyError, IndexError, TypeError, AttributeError, OSError, OverflowError, RecursionError):
        sys.exit("Could not render the report. Check file permissions and export complete sample details.")
