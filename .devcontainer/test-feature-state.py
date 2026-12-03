import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("feature-state.sh")


class FeatureStateTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        self.home = root / "home"
        self.home.mkdir()
        self.root = root / "features"
        self.root.mkdir()
        self.bin = root / "bin"
        self.bin.mkdir()
        self.command("sudo", 'test "${MOCK_NO_SUDO:-0}" != 1 || exit 1; shift; exec "$@"')
        self.command("mountpoint", 'test "$2" = "${MOCK_MOUNT:-}"')

    def command(self, name, body):
        path = self.bin / name
        path.write_text("#!/bin/sh\n" + body + "\n")
        path.chmod(0o755)

    def run_script(self, *names, **extra):
        env = {
            **os.environ,
            "HOME": str(self.home),
            "FEATURE_STATE_ROOT": str(self.root),
            "PATH": f"{self.bin}:{os.environ['PATH']}",
            **extra,
        }
        return subprocess.run(["bash", str(SCRIPT), *names], env=env, text=True, capture_output=True)

    def persistent(self, name):
        return self.home / ".local/state/devcontainer-features" / name

    def test_links_to_private_home_state_and_is_idempotent(self):
        for _ in range(2):
            self.assertEqual(self.run_script("gh", "git").returncode, 0)
        for name in ("gh", "git"):
            self.assertEqual((self.root / name).resolve(), self.persistent(name).resolve())
            self.assertEqual(self.persistent(name).stat().st_mode & 0o777, 0o700)

    def test_empty_directory_is_replaced_and_data_survives_relink(self):
        (self.root / "gh").mkdir()
        self.assertEqual(self.run_script("gh").returncode, 0)
        (self.persistent("gh") / "hosts.yml").write_text("keep")
        (self.root / "gh").unlink()
        self.run_script("gh")
        self.assertEqual((self.root / "gh/hosts.yml").read_text(), "keep")

    def test_mounted_state_is_untouched(self):
        (self.root / "gh").mkdir()
        result = self.run_script("gh", MOCK_MOUNT=str(self.root / "gh"))
        self.assertEqual(result.returncode, 0)
        self.assertFalse((self.root / "gh").is_symlink())

    def test_nonempty_directory_is_preserved(self):
        (self.root / "gh").mkdir()
        (self.root / "gh/existing").write_text("keep")
        result = self.run_script("gh")
        self.assertEqual(result.returncode, 0)
        self.assertIn("preserve and migrate", result.stderr)
        self.assertEqual((self.root / "gh/existing").read_text(), "keep")

    def test_missing_sudo_fails_soft(self):
        result = self.run_script("gh", MOCK_NO_SUDO="1")
        self.assertEqual(result.returncode, 0)
        self.assertIn("sudo unavailable", result.stderr)
        self.assertFalse((self.root / "gh").exists())


if __name__ == "__main__":
    unittest.main()
