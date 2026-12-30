"""Use synthetic samples only. Rendering and validation never require Matter or a browser."""
from pathlib import Path
import json
import stat
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Scripts"))
import stability_report

TIME = "2026-01-01T02:05:05Z"


def fixture():
    samples = [
        {"round": i, "elapsed_ms": elapsed, "outcome": state,
         "changed_values": 0, "finished": TIME, "extra": "sensitive-json"}
        for i, (elapsed, state) in enumerate([(250, "ok"), (12000, "timeout"), (100, "ok")], 1)
    ]
    device = {"node_id": 887766, "name": "</script><b>sensitive</b>", "sample": 1, "samples": samples,
              "checked": 3, "ok": 2, "reachable": 2, "timeouts": 1, "failed_reads": 1,
              "recoveries": 1, "incomplete": 0, "topology_changes": 0, "changed_values": 0,
              "p50_ms": 100, "p95_ms": 250, "max_ms": 250}
    return {"state": "completed", "devices": [device], "started": TIME,
            "ended": "2026-01-01T02:06:30Z", "rounds": 3, "rounds_done": 3, "interval_seconds": 30,
            "checks_done": 3, "total_checks": 3, "passed": False, "ok": 2, "test_id": "sensitive-id"}


class ReportTests(unittest.TestCase):
    def test_direct_and_combined_reports_omit_identifiers_and_unknown_fields(self):
        raw = fixture()
        result = stability_report.compact(raw)
        self.assertEqual(result, stability_report.compact({"stability": raw, "other": "sensitive-extra"}))
        self.assertEqual(result["devices"][0]["recoveries"], 1)
        self.assertEqual(result["devices"][0]["max_ms"], 250)
        self.assertNotIn("887766", json.dumps(result))
        self.assertNotIn("sensitive", json.dumps(result))

    def test_incomplete_run_can_have_no_samples(self):
        raw = fixture()
        raw.update(state="interrupted", ended=None, rounds_done=0, checks_done=0, ok=0)
        raw["devices"][0].update(samples=[], checked=0, ok=0, reachable=0, recoveries=0,
                                 timeouts=0, failed_reads=0, p50_ms=None, p95_ms=None, max_ms=None)
        result = stability_report.compact(raw)
        self.assertIsNone(result["ended"])
        self.assertIsNone(result["devices"][0]["max_ms"])
        self.assertFalse(result["passed"])

    def test_refuses_invalid_data_or_a_false_pass(self):
        for key, value in [("started", "</script>"), ("state", "unexpected"), ("passed", True),
                           ("total_checks", 4), ("interval_seconds", 0), ("rounds", True)]:
            with self.assertRaises(ValueError):
                stability_report.compact(dict(fixture(), **{key: value}))
        for key, value in [("checked", 2), ("p95_ms", 12000), ("recoveries", 0), ("p50_ms", "bad")]:
            raw = fixture()
            raw["devices"][0][key] = value
            with self.assertRaises(ValueError):
                stability_report.compact(raw)
        for key, value in [("elapsed_ms", -10), ("outcome", "</script>"), ("round", 3)]:
            raw = fixture()
            raw["devices"][0]["samples"][0][key] = value
            with self.assertRaises(ValueError):
                stability_report.compact(raw)

    def test_html_is_private_and_existing_output_is_untouched(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory, "input.json")
            target = Path(directory, "result.html")
            source.write_text(json.dumps(fixture()), encoding="utf-8")
            stability_report.generate(source, target)
            self.assertEqual(stat.S_IMODE(target.stat().st_mode), 0o600)
            text = target.read_text(encoding="utf-8")
            self.assertEqual(text.count("</script>"), 1)
            self.assertIn("default-src 'none'", text)
            for unexpected in ["sensitive", "887766", "/*REPORT_DATA*/", "fetch(", "<script src="]:
                self.assertNotIn(unexpected, text)
            with self.assertRaises(FileExistsError):
                stability_report.generate(source, target)
            self.assertEqual(target.read_text(encoding="utf-8"), text)


if __name__ == "__main__":
    unittest.main()
