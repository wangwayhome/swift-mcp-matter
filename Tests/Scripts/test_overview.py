"""Offline checks for watch isolation, anonymous counts and the verifier's local mode."""
from pathlib import Path
from types import SimpleNamespace
import subprocess
import sys
import unittest
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts"))
import verify


def overview(full=True):
    totals = dict(watching=0, reachable=0, unreachable=0, unknown=0, at_capacity=0, reports=0, changes=0,
                  latest=0, retained=0, evicted=0, offline_events=0, recoveries=0)
    rows = []
    if full:
        row = dict(reports=12000, changes=16380, latest=16395, retained=16384, evicted=11,
                   offline_events=1, recoveries=1)
        totals.update(row, watching=1, reachable=1, at_capacity=1)
        rows.append(dict(row, state="reachable", node_id=67891,
                         activity=dict(reboot_counter_rises=2, reboot_counter_falls=0, uptime_drops=1,
                                       on_off_changes=2, device_events=0, invalidations=0)))
    return dict(capacity_per_watch=16384, totals=totals, devices=rows)


def check_result(data, nodes=(67891,)):
    client = Mock()
    client.read.return_value = data
    result = verify.check_overview(client, nodes)
    client.read.assert_called_once_with("get_watch_overview")
    return result


class OverviewTests(unittest.TestCase):
    def test_accepts_empty_and_wrapped_watches(self):
        self.assertEqual(check_result(overview(False), [])["watching"], 0)
        counts = check_result(overview())
        self.assertEqual(counts["evicted"], 11)
        self.assertNotIn("node_id", counts)
        self.assertNotIn("devices", counts)

    def test_rejects_another_sessions_watches_and_missing_watches(self):
        for data, nodes in [(overview(), []), (overview(), [81]), (overview(False), [67891])]:
            with self.assertRaisesRegex(RuntimeError, "session"):
                check_result(data, nodes)

    def test_rejects_invalid_totals_and_unsanitized_export(self):
        for key, value in [("latest", 16396), ("at_capacity", 0), ("reachable", False),
                           ("unknown", -1), ("node_id", 67891), ("watch_id", "private")]:
            data = overview()
            data["totals"][key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                check_result(data)

    def test_rejects_bad_rows_even_if_totals_match(self):
        for key, value in [("retained", 16385), ("state", "invalid"), ("changes", -1), ("events", []),
                           ("watch_id", "private"), ("activity", None), ("recoveries", 2)]:
            data = overview()
            data["devices"][0][key] = value
            if key in data["totals"]:
                data["totals"][key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                check_result(data)
        for value in [True, 99999, -1]:
            data = overview()
            data["devices"][0]["activity"]["uptime_drops"] = value
            with self.assertRaises(RuntimeError):
                check_result(data)

    @patch.object(verify.subprocess, "check_output", return_value="1.2.0\n")
    @patch.object(verify, "Client")
    @patch.object(verify, "protocol", return_value=36)
    def test_local_mode_must_refuse_all_calls(self, _, constructor, binary_version):
        opts = SimpleNamespace(binary=ROOT / "example", report=None, live=False)
        client = constructor.return_value.__enter__.return_value
        client.info = {"version": "1.2.0"}
        with self.assertRaisesRegex(RuntimeError, "accepted"):
            verify.run(opts)
        client.read.side_effect = verify.ToolError("disabled")
        self.assertEqual(verify.run(opts), 0)
        constructor.assert_called_with(opts.binary, schema_only=True)
        binary_version.assert_called_with([str(opts.binary), "--version"], text=True, timeout=15)
        client.read.assert_called_with("get_watch_overview")

    @patch.object(verify.subprocess, "check_output", return_value="1.2.0\n")
    @patch.object(verify, "Client")
    def test_version_mismatch_fails_before_live_calls(self, constructor, _):
        opts = SimpleNamespace(binary=ROOT / "example", report=None, live=True)
        client = constructor.return_value.__enter__.return_value
        client.info = {"version": "1.1.0"}
        with self.assertRaisesRegex(RuntimeError, "versions differ"):
            verify.run(opts)
        constructor.assert_called_once_with(opts.binary, schema_only=False)
        client.read.assert_not_called()

    def test_failed_version_probe_has_no_traceback(self):
        result = subprocess.run([sys.executable, str(ROOT / "Scripts/verify.py"), "--binary", "/usr/bin/false"],
                                capture_output=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn(b"Verification failed", result.stderr)
        self.assertNotIn(b"Traceback", result.stderr)


if __name__ == "__main__":
    unittest.main()
