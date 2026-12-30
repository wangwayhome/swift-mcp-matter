#!/usr/bin/env python3
"""Smoke-test the stdio MCP server. --live adds read-only hardware checks.

No credentials, device names, network addresses or node identifiers are written.
Run --multi with Matter Desk open to verify concurrent sessions.
Use --stability-rounds to run a finite read-only test. It adds one local history entry.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import select
import subprocess
import sys
import time

TOOLS = set("""
matter_status list_operational_devices list_commissionable_devices commission_device
list_devices get_device set_on_off set_level set_color read_attribute invoke_command
open_commissioning_window forget_device inspect_capabilities network_diagnostics
preview_target watch_device get_events stop_watch set_cover set_fan set_thermostat
audit_device run_light_test start_stability_test get_stability_report stop_stability_test
capture_device_profile save_device_baseline list_device_baselines compare_device_baseline compare_ha_snapshot
get_watch_health get_watch_timeline get_watch_overview compare_ha_history
""".split())
READS = set("""
matter_status list_devices get_device read_attribute inspect_capabilities
network_diagnostics preview_target watch_device get_events stop_watch audit_device get_stability_report
capture_device_profile list_device_baselines compare_device_baseline compare_ha_snapshot
get_watch_health get_watch_timeline get_watch_overview compare_ha_history
""".split())


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


class ToolError(Exception):
    """A tool explicitly refused an operation."""


class Client:
    def __init__(self, binary, schema_only=False):
        args = [str(binary)] + (["--schema-only"] if schema_only else [])
        self.process = subprocess.Popen(args, stdin=subprocess.PIPE,
                                        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        self.request_id = 0
        self.pending = b""

    def __enter__(self):
        try:
            hello = self.request("initialize", {
                "protocolVersion": "2025-11-25", "capabilities": {},
                "clientInfo": {"name": "matter-read-only-check", "version": "1"},
            })
            self.info = hello["serverInfo"]
            check(self.info["name"] == "swift-mcp-matter", "Unexpected MCP server")
            self.request("notifications/initialized", {}, notice=True)
            return self
        except BaseException:
            self.close()
            raise

    def __exit__(self, exc_type, *_):
        self.close()
        if exc_type is None:
            check(self.process.returncode == 0, "Server failed to exit cleanly")

    def close(self):
        try:
            self.process.stdin.close()
        except BrokenPipeError:
            pass
        try:
            self.process.wait(timeout=12)
        except subprocess.TimeoutExpired:
            self.process.terminate()
            self.process.wait(timeout=5)
        self.process.stdout.close()

    def request(self, method, params, notice=False):
        self.request_id += 1
        message = {"jsonrpc": "2.0", "method": method, "params": params}
        if not notice:
            message["id"] = self.request_id
        self.process.stdin.write(json.dumps(message).encode() + b"\n")
        self.process.stdin.flush()
        if notice:
            return None
        until = time.monotonic() + 180
        while True:
            while b"\n" not in self.pending:
                remaining = until - time.monotonic()
                check(remaining > 0 and select.select([self.process.stdout], [], [], remaining)[0],
                      f"Timed out waiting for {method}")
                chunk = os.read(self.process.stdout.fileno(), 65536)
                check(chunk, f"Server disconnected during {method}")
                self.pending += chunk
                check(len(self.pending) <= 32 * 1024 * 1024, "Unexpectedly large MCP reply")
            line, self.pending = self.pending.split(b"\n", 1)
            result = json.loads(line)
            if result.get("id") != self.request_id:
                continue
            check("result" in result, f"RPC error from {method}")
            return result["result"]

    def read(self, name, **kwargs):
        check(name in READS, "Only read-only tools are permitted")
        return self._call(name, kwargs)

    def start_sampling(self, rounds, interval):
        return self._call("start_stability_test", {"all_devices": True, "rounds": rounds,
                                                    "interval_seconds": interval})

    def stop_sampling(self, test_id):
        return self._call("stop_stability_test", {"test_id": test_id})

    def _call(self, name, kwargs):
        check(name in READS or name in {"start_stability_test", "stop_stability_test"}, "Control is prohibited")
        result = self.request("tools/call", {"name": name, "arguments": kwargs})
        if result.get("isError"):
            raise ToolError(f"{name} returned a tool error")
        return json.loads(result["content"][0]["text"])


def protocol(client):
    listing = client.request("tools/list", {})["tools"]
    tools = {t["name"]: t for t in listing}
    check(len(listing) == len(tools) and TOOLS == set(tools), "Tool inventory mismatch")
    for name, item in tools.items():
        schema = item["inputSchema"]
        check(schema["type"] == "object" and schema.get("additionalProperties") is False,
              f"{name} must have a closed object schema")
        check(set(schema.get("required", [])).issubset(schema["properties"]),
              f"Unknown required field on {name}")
        if name in READS:
            check(item.get("annotations", {}).get("readOnlyHint") is True, f"Missing read-only hint on {name}")
    for name in ["forget_device", "run_light_test", "open_commissioning_window"]:
        schema = tools[name]["inputSchema"]
        check("confirm" in schema["required"] and schema["properties"]["confirm"].get("const") is True,
              f"Missing confirmation on {name}")
    for name in ["get_watch_health", "get_watch_timeline", "compare_ha_history"]:
        check({"node_id", "watch_id"} <= set(tools[name]["inputSchema"]["required"]),
              f"Missing subscription identity on {name}")
    timeline = tools["get_watch_timeline"]["inputSchema"]["properties"]
    check(timeline["limit"]["maximum"] == 512 and "through" in timeline, "Unexpected timeline paging")
    history = tools["compare_ha_history"]["inputSchema"]
    check({"history_json", "key", "endpoint"} <= set(history["required"]) and
          history["properties"]["history_json"]["maxLength"] == 524288, "Unexpected history schema")
    check(tools["get_watch_overview"]["inputSchema"]["properties"] == {}, "Unexpected overview fields")
    print(f"MCP v{client.info['version']} · {len(tools)} schemas OK", flush=True)
    return len(tools)


def verify_profile(client, node, details, clusters):
    profile = client.read("capture_device_profile", node_id=node)
    check(set(profile) <= {"format", "captured", "vendorID", "productID", "firmware", "endpoints", "clusters"},
          "Unexpected hardware profile metadata")
    check(profile["format"] == 1 and profile.get("vendorID") == details["vendor_id"]
          and profile.get("productID") == details["product_id"] and profile.get("firmware") == details["firmware"],
          "Hardware profile identity mismatch")
    types = {e["endpoint"]: sorted(e["device_types"]) for e in details["endpoints"]}
    check({e["id"]: sorted(e["types"]) for e in profile["endpoints"]} == types,
          "Hardware profile topology mismatch")
    expected = {(c["endpoint"], c["cluster_id"]): c for c in clusters}
    check(len(profile["clusters"]) == len(expected), "Incomplete profile")
    for group in profile["clusters"]:
        cluster = expected.pop((group["endpoint"], group["cluster"]), None)
        check(cluster is not None, "Unexpected cluster in profile")
        check(group.get("revision") is not None and group.get("featureMap") is not None and
              group["revision"] == cluster["revision"] and group["featureMap"] == cluster["feature_map"],
              "Incomplete or inconsistent global metadata")
        for field, key in [("attributes", "attributes"), ("commands", "accepted_commands")]:
            check(cluster[key] is not None and group.get(field) == sorted(item["id"] for item in cluster[key]),
                  "Profile member mismatch")
    return True


def audit(client, device, index, samples, controllers, profiles):
    entry = {"sample": index, "reachable": device["reachable"], "read_only": device["read_only"],
             "attestation": device.get("attestation", "unknown"), "passed": False}
    if not device["reachable"]:
        return entry
    node = device["node_id"]
    details = client.read("get_device", node_id=node)
    check(details["reachable"], "Device became unreachable")
    access = device["mcp_access"]
    check(access in {"read_only", "control", "full"} and access == details["mcp_access"]
          and (not device["read_only"] or access == "read_only"), "Inconsistent MCP policy")
    entry["mcp_access"] = access
    endpoints = details["endpoints"]
    clusters = client.read("inspect_capabilities", node_id=node)["clusters"]
    diagnostics = client.read("network_diagnostics", node_id=node, include_controllers=controllers)
    if controllers:
        groups = diagnostics["controllers"]
        check(sum(1 for g in groups if g["includes_local"]) == 1, "Unclear local controller")
        check(diagnostics.get("controller_count_matches") is True, "Controller count mismatch")
        check(all(set(g) == {"vendor_id", "vendor", "count", "includes_local"} for g in groups),
              "Unexpected controller metadata")
        entry["controllers"] = groups
    else:
        check("controllers" not in diagnostics, "Controller list returned without opt-in")
    paths = {(e["endpoint"], cid) for e in endpoints for cid in e["clusters"]}
    found = {(c["endpoint"], c["cluster_id"]) for c in clusters}
    check(paths == found, "Inconsistent capabilities")
    if profiles:
        entry["profile_matches"] = verify_profile(client, node, details, clusters)
    entry.update({
        "types": [e["device_type_names"] for e in endpoints if e["endpoint"] != 0],
        "endpoints": len(endpoints), "clusters": len(clusters),
        "attributes": sum(len(c["attributes"] or []) for c in clusters),
        "commands": sum(len(c["accepted_commands"] or []) for c in clusters),
        "remaining_fabrics": diagnostics.get("remaining_fabrics"),
    })
    # Descriptor.ServerList is mandatory. Compare the low-level and typed read paths.
    raw = client.read("read_attribute", node_id=node, endpoint=0, cluster_id=29, attribute_id=1)
    root = next(e for e in endpoints if e["endpoint"] == 0)
    check(set(raw["values"][0]) == set(root["clusters"]), "Descriptor.ServerList mismatch")
    targets = [e["endpoint"] for e in endpoints if 6 in e["clusters"]]
    if targets:
        preview = client.read("preview_target", node_id=node, cluster_id=6)
        check(preview["sent"] is False and preview["matching_endpoints"] == targets,
              "Incorrect OnOff preview")
        check(("read_only" in preview["blockers"]) == device["read_only"], "Incorrect access policy")
        check(preview["mcp_access"] == access and
              ("mcp_read_only" in preview["blockers"]) == (access == "read_only" and not device["read_only"]),
              "Incorrect MCP preview")
        if len(targets) > 1:
            check(preview["selected_endpoint"] is None, "Ambiguous target was auto-selected")
            for endpoint in targets:
                selection = client.read("preview_target", node_id=node, cluster_id=6, endpoint=endpoint)
                check(not selection["sent"] and selection["selected_endpoint"] == endpoint, "Invalid explicit target")
    report = client.read("audit_device", node_id=node, samples=samples)
    entry["checks"] = [{"name": s["name"], "status": s["status"], "elapsed_ms": s["elapsed_ms"]}
                       for s in report["steps"]]
    entry["passed"] = report["passed"]
    return entry


def expect_denied(client, name, **args):
    try:
        client.read(name, **args)
    except ToolError:
        return
    raise RuntimeError(f"{name} accepted an invalid subscription")


def check_timeline(client, node, token):
    access = dict(node_id=node, watch_id=token)
    health = client.read("get_watch_health", **access)
    total = health["latest"]
    check(health["capacity"] == 16384 and health["retained"] == min(16384, total) and
          health["retained"] + health["evicted"] == total, "Inconsistent subscription retention")
    # Pin the most recent events, even while live values change on a busy sensor.
    first = max(0, total - 8)
    cursor = first
    pages = 0
    while True:
        reply = client.read("get_watch_timeline", after=cursor, through=total, limit=4, **access)
        page = reply["page"]
        end = min(total, cursor + 4)
        check(reply["watch_id"] == token and page["format"] == 1 and not page["gap"] and
              page["startedMS"] == health["started_ms"] and page["through"] == total and
              page["next"] == end and page["complete"] is (end == total) and
              [item["sequence"] for item in page["events"]] == list(range(cursor + 1, end + 1)),
              "Timeline is inconsistent with health or does not honor its upper cursor")
        pages += 1
        cursor = end
        if cursor == total:
            break
    for name in ("get_watch_health", "get_watch_timeline", "get_events"):
        expect_denied(client, name, node_id=node, watch_id="invalid")
    return {"retained": health["retained"], "evicted": health["evicted"],
            "checked": total - first, "pages": pages, "stale_token_denied": True}


def check_overview(client, nodes):
    result = client.read("get_watch_overview")
    rows, totals = result["devices"], result["totals"]
    counters = ("reports", "changes", "latest", "retained", "evicted", "offline_events", "recoveries")
    states = ("reachable", "unreachable", "unknown")
    activity = {"reboot_counter_rises", "reboot_counter_falls", "uptime_drops", "on_off_changes",
                "device_events", "invalidations"}
    # Only known, nonnegative counters may end up in the anonymous report.
    def count(value):
        return type(value) is int and value >= 0

    check(set(totals) == {*counters, *states, "at_capacity", "watching"} and
          all(map(count, totals.values())), "Unexpected overview counters")
    check(result["capacity_per_watch"] == 16384 and len(rows) == totals["watching"] == len(nodes)
          and {r["node_id"] for r in rows} == set(nodes), "Overview exposed a different session")
    for row in rows:
        check(all(count(row.get(key)) for key in counters) and row["state"] in states and
              row["changes"] <= row["latest"] and row["recoveries"] <= row["offline_events"],
              "Invalid overview row")
        measured = row.get("activity")
        check(isinstance(measured, dict) and set(measured) == activity and
              all(map(count, measured.values())) and sum(measured.values()) <= row["latest"],
              "Unexpected watch activity")
    for key in counters:
        check(totals[key] == sum(r[key] for r in rows), "Incorrect overview totals")
    check(all(r["latest"] == r["retained"] + r["evicted"] and r["retained"] == min(16384, r["latest"])
              and not ({"watch_id", "name", "room", "events", "values"} & set(r)) for r in rows),
          "Unexpected overview data")
    check(totals["at_capacity"] == sum(r["retained"] == 16384 for r in rows) and
          all(totals[k] == sum(r["state"] == k for r in rows) for k in states),
          "Incorrect overview capacity or state counts")
    return totals


def multi(binary, client, devices):
    with Client(binary) as second:
        check(second.read("matter_status")["desktop"], "Start Matter Desk before --multi")
        with ThreadPoolExecutor(2) as pool:
            results = list(pool.map(lambda c: c.read("list_devices"), [client, second]))
        check(all([d["node_id"] for d in result] == [d["node_id"] for d in devices] for result in results),
              "Concurrent lists differ")
        online = [d for d in devices if d["reachable"]]
        check(online, "No reachable device to watch")
        sensor = next((d for d in online if any(0x402 in ep["clusters"] for ep in d["endpoints"])), online[0])
        node = sensor["node_id"]
        check_overview(client, [])
        w1 = client.read("watch_device", node_id=node)
        check_overview(second, [])
        w2 = second.read("watch_device", node_id=node)
        check(w1["watch_id"] == w2["watch_id"], "Clients did not join the same subscription")
        check_overview(second, [node])
        others = [d["node_id"] for d in online if d["node_id"] != node]
        for other in others:
            client.read("watch_device", node_id=other)
        counts = check_overview(client, [node] + others)
        check_overview(second, [node])
        for other in others:
            client.read("stop_watch", node_id=other)
        check(not client.read("stop_watch", node_id=node)["watching"], "Failed to leave subscription")
        check_overview(client, [])
        check_overview(second, [node])
        for name in ("get_events", "get_watch_health", "get_watch_timeline"):
            expect_denied(client, name, node_id=node, watch_id=w1["watch_id"])
        timeline = check_timeline(second, node, w2["watch_id"])
        changes = 0
        start = time.monotonic()
        cursor = w2["latest"]
        while True:
            result = second.read("get_events", node_id=node, watch_id=w2["watch_id"], after=cursor, limit=256)
            check(result["watching"] and result["watch_id"] == w2["watch_id"] and not result["gap"],
                  "Second session lost its subscription")
            changes += sum(e["kind"] == "change" for e in result["events"])
            cursor = result["next"]
            if changes or time.monotonic() - start >= 8:
                break
            time.sleep(0.5)
        second.read("stop_watch", node_id=node)
        check_overview(second, [])
        print(f"Session isolation OK · {changes} natural changes after first client left")
        return {"isolated": True, "changes_after_stop": changes, "timeline": timeline, "overview": counts}


def anonymous_stability(report, devices):
    """Use the same sample numbers as the audit, even when the server's device order changed."""
    fields = ("state", "started", "ended", "rounds", "rounds_done", "interval_seconds",
              "total_checks", "checks_done", "ok", "passed")
    metrics = ("checked", "reachable", "ok", "failed_reads", "incomplete", "topology_changes",
               "timeouts", "recoveries", "changed_values", "p50_ms", "p95_ms", "max_ms")
    point = ("round", "finished", "elapsed_ms", "outcome", "changed_values")
    result = {key: report[key] for key in fields}
    indexed = {row["node_id"]: row for row in report["devices"]}
    check(len(indexed) == len(report["devices"]) == len(devices)
          and set(indexed) == {d["node_id"] for d in devices}, "Paired devices changed during verification")
    result["devices"] = []
    for sample, device in enumerate(devices, 1):
        row = indexed[device["node_id"]]
        entry = {key: row[key] for key in metrics}
        entry["sample"] = sample
        entry["samples"] = [{key: item[key] for key in point} for item in row["samples"]]
        check(len(entry["samples"]) == row["checked"] and
              sum(item["outcome"] == "ok" for item in entry["samples"]) == row["ok"],
              "Stability sample and summary counts differ")
        result["devices"].append(entry)
    check(result["checks_done"] == sum(d["checked"] for d in result["devices"])
          and result["ok"] == sum(d["ok"] for d in result["devices"])
          and result["total_checks"] == len(devices) * result["rounds"],
          "Inconsistent stability totals")
    if result["passed"]:
        check(result["state"] == "completed" and result["total_checks"] == result["ok"]
              and result["checks_done"] == result["total_checks"], "Incorrect stability verdict")
    result["storage_warning"] = bool(report.get("storage_warning"))
    return result


def stability(client, devices, rounds, interval):
    check(1 <= len(devices) <= 32, "Select 1–32 paired devices in Matter Desk for stability testing")
    current = client.start_sampling(rounds, interval)
    test_id = current["test_id"]
    last_round = -1
    try:
        while current["state"] == "running":
            if current["rounds_done"] != last_round:
                last_round = current["rounds_done"]
                print(f"Stability · {last_round}/{rounds} rounds · {current['ok']} OK", flush=True)
            # Only request the full sample list once, at the end.
            time.sleep(min(5, max(1, interval / 5)))
            current = client.read("get_stability_report", test_id=test_id)
            check(current["test_id"] == test_id, "Unexpected stability report")
        details = client.read("get_stability_report", test_id=test_id, details=True)
        check(details["test_id"] == test_id and details["rounds"] == rounds
              and details["interval_seconds"] == interval, "Unexpected stability plan")
        report = anonymous_stability(details, devices)
        print(f"Stability · {report['state']} · {report['ok']}/{report['total_checks']} OK", flush=True)
        if report["storage_warning"]:
            print("Local stability history could not be saved. Check the exported report.", file=sys.stderr)
        return report
    finally:
        if current["state"] == "running":
            try:
                client.stop_sampling(test_id)
            except (ToolError, RuntimeError, OSError):
                print("Could not confirm cancellation. Check the active test in Matter Desk.", file=sys.stderr)


def run(options):
    if options.report:
        check(not os.path.lexists(options.report), "Report path already exists. Choose a new file.")
    result = {"started_utc": datetime.now(timezone.utc).isoformat(), "mode": "live" if options.live else "protocol"}
    binary = options.binary.resolve()
    local = subprocess.check_output([str(binary), "--version"], text=True, timeout=15).strip()
    with Client(binary, schema_only=not options.live) as client:
        check(client.info["version"] == local,
              "The running desktop and CLI versions differ. Use the matching CLI for live checks.")
        result.update({"version": client.info["version"], "tools": protocol(client)})
        if not options.live:
            expect_denied(client, "get_watch_overview")
        if options.live:
            status = client.read("matter_status")
            check(status["running"], "Controller is not running")
            result["desktop"] = status["desktop"]
            devices = client.read("list_devices")
            check(devices, "No paired devices to verify")
            check(len(devices) == len(status["commissioned_nodes"]), "Inconsistent device count")
            modes = [d["mcp_access"] for d in devices]
            check(status.get("mcp_access_counts") == {mode: modes.count(mode) for mode in set(modes)},
                  "MCP access counts do not match listed devices")
            result["devices"] = []
            for index, device in enumerate(devices, 1):
                try:
                    entry = audit(client, device, index, options.samples, options.controllers, options.profiles)
                except (ToolError, RuntimeError) as error:
                    entry = {"sample": index, "passed": False, "reason": str(error)}
                result["devices"].append(entry)
                print(f"Sample {index} · {'PASS' if entry['passed'] else 'FAIL'} · "
                      f"{entry.get('clusters', 0)} clusters · {entry.get('attributes', 0)} attributes", flush=True)
            if options.multi:
                check(status["desktop"], "Start Matter Desk before --multi")
                result["multi"] = multi(options.binary.resolve(), client, devices)
            if options.stability_rounds:
                result["stability"] = stability(client, devices, options.stability_rounds, options.interval_seconds)
    result["passed"] = all(d["passed"] for d in result.get("devices", []))
    if "stability" in result:
        result["passed"] = result["passed"] and result["stability"]["passed"]
    result["ended_utc"] = datetime.now(timezone.utc).isoformat()
    if options.report:
        with os.fdopen(os.open(options.report, os.O_CREAT | os.O_WRONLY | os.O_EXCL, 0o600), "w") as out:
            json.dump(result, out, ensure_ascii=False, indent=2)
            out.write("\n")
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    root = Path(__file__).resolve().parents[1]
    default_binary = root / "swift-mcp-matter"
    if not default_binary.is_file():
        default_binary = root / ".build/release/swift-mcp-matter"
    parser.add_argument("--binary", type=Path, default=default_binary)
    parser.add_argument("--live", action="store_true", help="read paired devices without sending control commands")
    parser.add_argument("--multi", action="store_true", help="check overlapping sessions with Matter Desk running")
    parser.add_argument("--controllers", action="store_true", help="also check per-vendor fabric counts and the local entry")
    parser.add_argument("--profiles", action="store_true", help="compare live capability profiles against inspector reads without saving baselines")
    parser.add_argument("--stability-rounds", type=int, metavar="N",
                        help="also sample all paired devices for 1–600 rounds, saving local test history")
    parser.add_argument("--interval-seconds", type=int, metavar="N", help="wait 5–3600 seconds between rounds (default 30)")
    parser.add_argument("--samples", type=int, choices=range(1, 11), default=3)
    parser.add_argument("--report", type=Path, help="new file for a sanitized JSON report")
    args = parser.parse_args()
    if args.interval_seconds is not None and args.stability_rounds is None:
        parser.error("--interval-seconds requires --stability-rounds")
    if args.stability_rounds is not None:
        if args.interval_seconds is None:
            args.interval_seconds = 30
        if not (1 <= args.stability_rounds <= 600 and 5 <= args.interval_seconds <= 3600
                and (args.stability_rounds - 1) * args.interval_seconds <= 86400):
            parser.error("Use 1–600 rounds, 5–3600 seconds and at most 24 hours of planned waits")
    if args.multi or args.controllers or args.profiles or args.stability_rounds:
        args.live = True
    try:
        sys.exit(run(args))
    except KeyboardInterrupt:
        print("Verification interrupted.", file=sys.stderr)
        sys.exit(130)
    except (OSError, ValueError, KeyError, ToolError, RuntimeError, subprocess.SubprocessError) as err:
        print(f"Verification failed: {err}", file=sys.stderr)
        sys.exit(1)
