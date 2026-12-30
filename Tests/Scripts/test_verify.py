"""Offline coverage for the opt-in stability runner. Never start a real controller."""
from pathlib import Path
import json
import subprocess
import sys
import unittest
from unittest.mock import patch, Mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts"))
import verify


def report():
    devices = []
    for node, latency in [(778811, 88), (778810, 11)]:
        sample = {"round": 1, "finished": "2026-12-30T10:00:01Z", "elapsed_ms": latency,
                  "outcome": "ok", "changed_values": 0, "extra": "private-reading"}
        devices.append({"node_id": node, "name": "private-name", "samples": [sample],
                        "checked": 1, "reachable": 1, "ok": 1, "failed_reads": 0,
                        "incomplete": 0, "topology_changes": 0, "timeouts": 0, "recoveries": 0,
                        "changed_values": 0, "p50_ms": latency, "p95_ms": latency, "max_ms": latency})
    return {"test_id": "private-id", "state": "completed", "started": "2026-12-30T10:00:00Z",
            "ended": "2026-12-30T10:00:02Z", "rounds": 1, "rounds_done": 1, "interval_seconds": 5,
            "checks_done": 2, "ok": 2, "total_checks": 2, "passed": True, "devices": devices,
            "storage_warning": "private-path", "recent_test_ids": ["private-test-id"]}


class StabilityTests(unittest.TestCase):
    devices = [{"node_id": 778810}, {"node_id": 778811}]

    def test_maps_by_local_id_then_discards_all_private_fields(self):
        result = verify.anonymous_stability(report(), self.devices)
        self.assertEqual([(d["sample"], d["p95_ms"]) for d in result["devices"]], [(1, 11), (2, 88)])
        exported = json.dumps(result)
        for key in ["node_id", "test_id", "private-", "77881", "name"]:
            self.assertNotIn(key, exported)
        self.assertIs(result["storage_warning"], True)

    def test_rejects_wrong_device_or_inconsistent_totals(self):
        for index in range(4):
            data = report()
            if index == 0:
                data["devices"][1]["node_id"] = 77
            elif index == 1:
                data["devices"][1]["samples"][0]["outcome"] = "timeout"
            elif index == 2:
                data["checks_done"] = 1
            else:
                data["state"] = "cancelled"
            with self.assertRaises(RuntimeError):
                verify.anonymous_stability(data, self.devices)

    @patch.object(verify.time, "sleep", side_effect=KeyboardInterrupt)
    def test_cancellation_only_stops_the_owned_run(self, _):
        client = Mock()
        client.start_sampling.return_value = dict(report(), state="running")
        with self.assertRaises(KeyboardInterrupt):
            verify.stability(client, self.devices, 1, 5)
        client.stop_sampling.assert_called_once_with("private-id")
        client.start_sampling.side_effect = verify.ToolError("Already running")
        with self.assertRaises(verify.ToolError):
            verify.stability(client, self.devices, 1, 5)
        client.stop_sampling.assert_called_once()

    def test_no_control_path_is_exposed(self):
        client = verify.Client.__new__(verify.Client)
        client.request = Mock()
        for action in ["set_level", "invoke_command", "forget_device", "save_device_baseline",
                       "open_commissioning_window", "run_light_test", "commission_device"]:
            with self.assertRaises(RuntimeError):
                client._call(action, {})
        client.request.assert_not_called()

    def test_cli_rejects_invalid_plans_before_launch(self):
        for values in [["--interval-seconds", "5"], ["--stability-rounds", "0"], ["--stability-rounds", "601"],
                       ["--stability-rounds", "2", "--interval-seconds", "0"],
                       ["--stability-rounds", "40", "--interval-seconds", "3600"]]:
            proc = subprocess.run([sys.executable, str(ROOT / "Scripts/verify.py"), "--binary",
                                   "/nonexistent", *values], capture_output=True)
            self.assertEqual(proc.returncode, 2)
            self.assertIn(b"usage:", proc.stderr)


if __name__ == "__main__":
    unittest.main()
