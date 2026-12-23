#!/usr/bin/env python3
"""Unit tests for template/checks/bsn-scan.py. Run: python3 -I tests/test_bsn_scan.py

The test numbers are built at run time, so this file holds no BSN-like literal for the guard or the scan to trip on.
"""
import importlib.util, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCAN = os.path.join(HERE, "..", "template", "checks", "bsn-scan.py")
spec = importlib.util.spec_from_file_location("bsn_scan", SCAN)
bsn_scan = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bsn_scan)

REAL = "111" + "222" + "333"   # passes the elfproef, does not start with 999: looks like a real BSN
TEST = "999" + "999" + "990"   # passes the elfproef but starts with 999: a test BSN
BAD = "111" + "222" + "334"    # fails the elfproef


def run(root):
    p = subprocess.run([sys.executable, "-I", SCAN, root], capture_output=True, text=True)
    return p.returncode, p.stdout


class ElfproefTest(unittest.TestCase):
    def test_numbers(self):
        self.assertTrue(bsn_scan.elfproef(REAL))
        self.assertTrue(bsn_scan.elfproef(TEST))
        self.assertFalse(bsn_scan.elfproef(BAD))

    def test_scan_text(self):
        self.assertEqual([n for _, n in bsn_scan.scan_text("patient bsn: " + REAL)], [REAL])
        self.assertEqual(list(bsn_scan.scan_text("patient bsn: " + TEST)), [])
        self.assertEqual(list(bsn_scan.scan_text("patient bsn: " + BAD)), [])
        self.assertEqual(list(bsn_scan.scan_text("order " + REAL + " shipped")), [], "no patient word nearby")
        self.assertEqual(list(bsn_scan.scan_text("cliënt " + "x" * 150 + REAL)), [], "keyword more than 120 chars away")
        self.assertEqual(list(bsn_scan.scan_text("bsn 1" + REAL)), [], "part of a longer number")


class ProjectScanTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.root = self.dir.name
        subprocess.run(["git", "init", "-q", self.root], check=True)

    def tearDown(self):
        self.dir.cleanup()

    def write(self, rel, text, track=True):
        path = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
        if track:
            subprocess.run(["git", "-C", self.root, "add", rel], check=True)

    def test_real_bsn_found_and_masked(self):
        self.write("data/patients.csv", "naam,bsn\nJan," + REAL + "\n")
        rc, out = run(self.root)
        self.assertEqual(rc, 1)
        self.assertIn("BSN001 error data/patients.csv:2:", out)
        self.assertIn("111******", out)
        self.assertNotIn(REAL, out, "the scan must not print the number")

    def test_test_bsn_passes(self):
        self.write("data/patients.csv", "naam,bsn\nJan," + TEST + "\n")
        self.assertEqual(run(self.root), (0, ""))

    def test_untracked_file_skipped(self):
        self.write("local.csv", "bsn " + REAL, track=False)
        self.assertEqual(run(self.root)[0], 0)

    def test_allowlist(self):
        self.write("data/patients.csv", "bsn " + REAL)
        self.write("checks/bsn-allowlist.txt", "# checked by test\ndata/patients.csv\n")
        self.assertEqual(run(self.root)[0], 0)


if __name__ == "__main__":
    unittest.main(verbosity=1)
