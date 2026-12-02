"""Offline tests for scripts/helper.py: no TV and no network needed."""
import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / "scripts" / "helper.py"
XIAOMI = ROOT / "cleanyourtv" / "examples" / "xiaomi-mi-tv-4a" / "debloat.txt"


def run(*args):
    return subprocess.run([sys.executable, str(HELPER), *map(str, args)],
                          capture_output=True, text=True, check=False)


class HelperTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        # A fake TV: a few packages the Xiaomi list disables, its stock launcher, and a core package.
        self.packages = self.tmp / "packages.txt"
        self.packages.write_text("\n".join(
            "package:" + p for p in [
                "com.xiaomi.mitv.tvmanager", "com.mitv.tvhome", "com.android.systemui",
                "com.google.android.tungsten.setupwraith", "com.xiaomi.statistic",
                "com.mitv.mivideoplayer"]) + "\n")
        self.homes = self.tmp / "homes.txt"
        self.homes.write_text("com.mitv.tvhome/.MiTvHome\n")

    def test_match_finds_model(self):
        r = run("match", self.packages, "MiTV-MOOQ1", "tarzan", "Xiaomi")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("xiaomi-mi-tv-4a", r.stdout)

    def test_prepare_never_disables_home_or_wizard(self):
        out = self.tmp / "list.txt"
        r = run("prepare", out, self.packages, self.homes, XIAOMI)
        self.assertEqual(r.returncode, 0, r.stderr)
        active = [l.split()[0] for l in out.read_text().splitlines() if l and not l.startswith("#")]
        self.assertNotIn("com.mitv.tvhome", active)
        self.assertNotIn("com.google.android.tungsten.setupwraith", active)
        self.assertNotIn("com.android.systemui", active)
        # Only packages installed on the TV are listed.
        installed = {l.split(":", 1)[1] for l in self.packages.read_text().split()}
        self.assertTrue(set(active) <= installed)

    def test_drop_keeps_chosen_package(self):
        out = self.tmp / "list.txt"
        run("prepare", out, self.packages, self.homes, XIAOMI)
        first = run("show", out).stdout.split()[1]
        run("drop", out, "1")
        active = [l.split()[0] for l in out.read_text().splitlines() if l and not l.startswith("#")]
        self.assertNotIn(first, active)

    def test_suggest_runs(self):
        out = self.tmp / "suggest.txt"
        r = run("suggest", out, self.packages, self.homes)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(out.exists())

    def test_config(self):
        out = self.tmp / "config.json"
        r = run("config", out, "192.168.1.50", "Alex, Sam", "us")
        self.assertEqual(r.returncode, 0, r.stderr)
        cfg = json.loads(out.read_text())
        self.assertEqual(cfg["tvs"][0]["ip"], "192.168.1.50")
        self.assertEqual([p["name"] for p in cfg["people"]], ["Alex", "Sam"])
        self.assertEqual(cfg["country"], "US")
        self.assertNotIn("weather", cfg)

    def test_sha256(self):
        apk = self.tmp / "couch-tv-home.apk"
        apk.write_bytes(b"apk")
        sums = self.tmp / "SHA256SUMS.txt"
        sums.write_text(hashlib.sha256(b"apk").hexdigest() + "  couch-tv-home.apk\n")
        self.assertEqual(run("sha256", apk, sums).returncode, 0)
        sums.write_text("0" * 64 + "  couch-tv-home.apk\n")
        self.assertNotEqual(run("sha256", apk, sums).returncode, 0)


if __name__ == "__main__":
    unittest.main()
