import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("facilitator-state.sh")


class FacilitatorStateTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        self.home = root / "home"
        self.home.mkdir()
        self.state = root / "feature" / "facilitator"
        self.bin = root / "bin"
        self.bin.mkdir()
        self.command("sudo", 'shift; exec "$@"')
        self.command("mountpoint", 'test "${MOCK_MOUNT:-0}" = 1')
        self.command(
            "facilitator-setup",
            'if [ "${MOCK_SETUP_FAIL:-0}" != 1 ]; then mkdir -p "$FACILITATOR_HOME"; '
            'echo anchor > "$FACILITATOR_HOME/anchors"; fi',
        )

    def command(self, name, body):
        path = self.bin / name
        path.write_text("#!/bin/sh\n" + body + "\n")
        path.chmod(0o755)

    def run_setup(self, function="configure_facilitator_state", **extra):
        env = {
            **os.environ,
            "HOME": str(self.home),
            "FACILITATOR_HOME": str(self.state),
            "PATH": f"{self.bin}:{os.environ['PATH']}",
            **extra,
        }
        return subprocess.run(
            ["bash", "-c", 'source "$1"; "$3" "$2" "$2"',
             "test", str(SCRIPT), str(self.state), function],
            env=env, text=True, capture_output=True,
        )

    def test_unmounted_state_persists_in_home(self):
        self.assertEqual(self.run_setup("prepare_facilitator_state").returncode, 0)
        self.assertTrue(self.state.is_symlink())
        self.assertEqual(self.run_setup().returncode, 0)
        anchor = self.home / ".local/state/devcontainer-features/facilitator/anchors"
        self.assertTrue(anchor.is_file())
        (anchor.parent / "existing").write_text("keep")
        self.state.unlink()
        self.assertEqual(self.run_setup().returncode, 0)
        self.assertEqual((self.state / "existing").read_text(), "keep")

    def test_mounted_state_is_not_replaced(self):
        self.state.mkdir(parents=True)
        (self.state / "existing").write_text("keep")
        self.assertEqual(self.run_setup(MOCK_MOUNT="1").returncode, 0)
        self.assertFalse(self.state.is_symlink())
        self.assertEqual((self.state / "existing").read_text(), "keep")

    def test_unmounted_existing_data_is_not_replaced(self):
        self.state.mkdir(parents=True)
        (self.state / "existing").write_text("keep")
        result = self.run_setup()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("preserve and migrate", result.stderr)
        self.assertEqual((self.state / "existing").read_text(), "keep")

    def test_setup_failure_is_not_reported_as_success(self):
        result = self.run_setup(MOCK_SETUP_FAIL="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("did not initialize", result.stderr)


if __name__ == "__main__":
    unittest.main()
