"""Offline tests only. No local controller or hardware required."""
import json
from pathlib import Path
import stat
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts"))
import capture_trace as capture
import verify


def page(first, last, through, evicted=0, **override):
    events = [dict(sequence=i, kind="availability", state="reachable", timeMS=i)
              for i in range(first, last + 1)]
    header = dict(format=1, startedMS=0, capturedMS=100, evicted=evicted, through=through,
                  next=last, complete=last == through, events=events, gap=first > 1 and first == evicted + 1)
    return {"watch_id": "private-token", "page": {**header, **override}}


class CaptureTests(unittest.TestCase):
    def test_capture_pins_upper_bound_and_records_initial_eviction(self):
        client = Mock()
        client.read.side_effect = [page(12, 13, 15, evicted=11), page(14, 15, 15, evicted=12, capturedMS=120)]
        trace = capture.collect(client, 17, "private-token")
        self.assertEqual(trace["evicted"], 11)
        self.assertEqual(trace["capturedMS"], 100)
        self.assertEqual([ev["sequence"] for ev in trace["events"]], [12, 13, 14, 15])
        self.assertNotIn("private-token", json.dumps(trace))
        self.assertNotIn("node_id", json.dumps(trace))
        client.read.assert_called_with("get_watch_timeline", node_id=17, watch_id="private-token",
                                       after=13, limit=512, through=15)

    def test_inconsistent_pages_never_produce_output(self):
        for corrupt in [dict(gap=True), dict(through=18), dict(startedMS=1), dict(next=2),
                        dict(format=True), dict(complete=False), dict(events=[]), dict(events=[{"sequence": 5}]),
                        dict(events=[dict(sequence=3, name="private")]), dict(events=[{"sequence": True}])]:
            client = Mock()
            reply = page(3, 3, 3)
            reply["page"].update(corrupt)
            client.read.side_effect = [page(1, 2, 3), reply]
            with self.subTest(corrupt=corrupt), self.assertRaises(RuntimeError):
                capture.collect(client, 17, "private-token")
        for reply in [page(1, 0, 0), page(1, 1, 16385), page(2, 2, 2, evicted=1, gap=False),
                      dict(page(1, 1, 1), watch_id="changed")]:
            client = Mock()
            client.read.return_value = reply
            with self.assertRaises(RuntimeError):
                capture.collect(client, 17, "private-token")

    @patch.object(capture.subprocess, "run")
    def test_validate_before_private_exclusive_creation(self, run):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory, "capture.json")
            raw = dict(events=[])
            run.return_value = SimpleNamespace(returncode=1)
            with self.assertRaises(RuntimeError):
                capture.save(raw, path, Path("offline"))
            self.assertFalse(path.exists())
            run.return_value = SimpleNamespace(returncode=0, stdout=b'{"retained":0}')
            capture.save(raw, path, Path("offline"))
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
            with self.assertRaises(FileExistsError):
                capture.save(dict(events=[], modified=True), path, Path("offline"))
            self.assertEqual(json.loads(path.read_text()), raw)
            link = Path(directory, "link")
            link.symlink_to(Path(directory, "absent"))
            with self.assertRaises(FileExistsError):
                capture.save(raw, link, Path("offline"))
            self.assertFalse(link.exists())

    @patch.object(capture, "Client")
    def test_capture_failure_releases_only_its_own_watch(self, factory):
        with tempfile.TemporaryDirectory() as directory:
            args = SimpleNamespace(sample=1, seconds=0, binary=Path("offline"), output=Path(directory, "trace.json"))
            client = factory.return_value.__enter__.return_value
            client.request.return_value = {"tools": [{"name": "get_watch_timeline"}]}
            client.read.side_effect = [[{"node_id": 17}], {"watch_id": "private-token"}, KeyboardInterrupt(), {}]
            with self.assertRaises(KeyboardInterrupt):
                capture.capture(args)
            self.assertFalse(args.output.exists())
            client.read.assert_called_with("stop_watch", node_id=17)
            self.assertEqual(client.read.call_count, 4)

    def test_health_and_paging_verifier_keeps_only_totals(self):
        health = dict(capacity=16384, retained=9, latest=9, evicted=0, started_ms=0)
        client = Mock()
        client.read.side_effect = [health, page(2, 5, 9), page(6, 9, 9)] + [verify.ToolError()] * 3
        result = verify.check_timeline(client, 17, "private-token")
        self.assertEqual(result, dict(retained=9, evicted=0, checked=8, pages=2, stale_token_denied=True))
        client.read.side_effect = [health, page(2, 5, 9, gap=True)]
        with self.assertRaises(RuntimeError):
            verify.check_timeline(client, 17, "private-token")


if __name__ == "__main__":
    unittest.main()
