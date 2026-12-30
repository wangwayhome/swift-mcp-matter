#!/usr/bin/env python3
"""Smoke-test the stdio MCP server. --live adds read-only hardware checks.

No credentials, device names, network addresses or node identifiers are written.
Run --multi with Matter Desk open to verify concurrent sessions.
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
audit_device run_light_test
""".split())
READS = set("""
matter_status list_devices get_device read_attribute inspect_capabilities
network_diagnostics preview_target watch_device get_events stop_watch audit_device
""".split())


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


class ToolError(Exception):
    """A tool explicitly refused an operation."""


class Client:
    def __init__(self, binary):
        self.process = subprocess.Popen([str(binary)], stdin=subprocess.PIPE,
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
    for name in ["forget_device", "run_light_test"]:
        schema = tools[name]["inputSchema"]
        check("confirm" in schema["required"] and schema["properties"]["confirm"].get("const") is True,
              f"Missing confirmation on {name}")
    print(f"MCP v{client.info['version']} · {len(tools)} schemas OK", flush=True)
    return len(tools)


def audit(client, device, index, samples, controllers):
    entry = {"sample": index, "reachable": device["reachable"], "read_only": device["read_only"],
             "attestation": device.get("attestation", "unknown"), "passed": False}
    if not device["reachable"]:
        return entry
    node = device["node_id"]
    details = client.read("get_device", node_id=node)
    check(details["reachable"], "Device became unreachable")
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
        w1 = client.read("watch_device", node_id=node)
        w2 = second.read("watch_device", node_id=node)
        check(w1["watch_id"] == w2["watch_id"], "Clients did not join the same subscription")
        check(not client.read("stop_watch", node_id=node)["watching"], "Failed to leave subscription")
        try:
            client.read("get_events", node_id=node)
        except ToolError:
            pass
        else:
            raise RuntimeError("Stopped client can still read the stream")
        changes = 0
        start = time.monotonic()
        cursor = w2["latest"]
        while True:
            result = second.read("get_events", node_id=node, after=cursor, limit=256)
            check(result["watching"] and result["watch_id"] == w2["watch_id"] and not result["gap"],
                  "Second session lost its subscription")
            changes += sum(e["kind"] == "change" for e in result["events"])
            cursor = result["next"]
            if changes or time.monotonic() - start >= 8:
                break
            time.sleep(0.5)
        second.read("stop_watch", node_id=node)
        print(f"Session isolation OK · {changes} natural changes after first client left")
        return {"isolated": True, "changes_after_stop": changes}


def run(options):
    result = {"started_utc": datetime.now(timezone.utc).isoformat(), "mode": "live" if options.live else "protocol"}
    with Client(options.binary.resolve()) as client:
        result.update({"version": client.info["version"], "tools": protocol(client)})
        if options.live:
            status = client.read("matter_status")
            check(status["running"], "Controller is not running")
            result["desktop"] = status["desktop"]
            devices = client.read("list_devices")
            check(devices, "No paired devices to verify")
            check(len(devices) == len(status["commissioned_nodes"]), "Inconsistent device count")
            result["devices"] = []
            for index, device in enumerate(devices, 1):
                try:
                    entry = audit(client, device, index, options.samples, options.controllers)
                except (ToolError, RuntimeError) as error:
                    entry = {"sample": index, "passed": False, "reason": str(error)}
                result["devices"].append(entry)
                print(f"Sample {index} · {'PASS' if entry['passed'] else 'FAIL'} · "
                      f"{entry.get('clusters', 0)} clusters · {entry.get('attributes', 0)} attributes", flush=True)
            if options.multi:
                check(status["desktop"], "Start Matter Desk before --multi")
                result["multi"] = multi(options.binary.resolve(), client, devices)
    result["passed"] = all(d["passed"] for d in result.get("devices", []))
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
    parser.add_argument("--samples", type=int, choices=range(1, 11), default=3)
    parser.add_argument("--report", type=Path, help="new file for a sanitized JSON report")
    args = parser.parse_args()
    if args.multi or args.controllers:
        args.live = True
    try:
        sys.exit(run(args))
    except (OSError, ValueError, KeyError, ToolError, RuntimeError, subprocess.TimeoutExpired) as err:
        print(f"Verification failed: {err}", file=sys.stderr)
        sys.exit(1)
