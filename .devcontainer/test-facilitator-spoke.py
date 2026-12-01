import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("facilitator-spoke.sh")


class FacilitatorSpokeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        self.mesh = root / "state" / "mesh.yml"
        self.log = root / "calls"
        self.bin = root / "bin"
        self.bin.mkdir()
        (self.bin / "facilitator").write_text(
            '#!/bin/sh\necho "$*" >> "$CALLS"\n'
            'case "$1" in "$MOCK_FAIL") exit 1 ;; esac\n'
        )
        (self.bin / "facilitator").chmod(0o755)

    def run_spoke(self, *args, **extra):
        env = {
            **os.environ,
            "FACILITATOR_MESH_FILE": str(self.mesh),
            "CALLS": str(self.log),
            "MOCK_FAIL": "",
            "PATH": f"{self.bin}:{os.environ['PATH']}",
            **extra,
        }
        return subprocess.run(["bash", str(SCRIPT), *args], env=env, text=True, capture_output=True)

    def test_seed_writes_a_private_spoke_exposing_only_the_handle(self):
        result = self.run_spoke("seed", "0-node", "main")
        self.assertEqual(result.returncode, 0, result.stderr)
        text = self.mesh.read_text()
        self.assertIn("role: spoke\n", text)
        self.assertIn("policies: starter\n", text)
        self.assertIn("  id: 0-node\n", text)
        self.assertIn("  cluster.local: private\n", text)
        self.assertIn('  "*": local\n  main: private\n', text)
        self.assertEqual(self.mesh.stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.run_spoke("seed", "0-node", "main").stderr, "")

    def test_seed_never_replaces_an_existing_file(self):
        self.mesh.parent.mkdir(parents=True)
        self.mesh.write_text("policies: starter\nrole: standalone\nexpose:\n  mesh: private\n")
        result = self.run_spoke("seed", "0-node", "main")
        self.assertEqual(result.returncode, 0)
        self.assertEqual(self.mesh.read_text(), "policies: starter\nrole: standalone\nexpose:\n  mesh: private\n")
        self.assertIn("is not role: spoke", result.stderr)
        self.assertIn("does not expose main at private", result.stderr)

    def test_seed_names_the_starter_in_a_file_without_policies(self):
        self.mesh.parent.mkdir(parents=True)
        before = "preset: team\nrole: spoke\nhub: joined\nexpose:\n  main: private\n"
        self.mesh.write_text(before)
        self.mesh.chmod(0o600)
        result = self.run_spoke("seed", "0-node", "main")
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stderr, "")
        self.assertEqual(self.mesh.read_text(), "policies: starter\n" + before)
        self.assertEqual(self.mesh.stat().st_mode & 0o777, 0o600)

    def test_start_brings_infra_up_then_registers_the_handle(self):
        self.assertEqual(self.run_spoke("start", "main").returncode, 0)
        self.assertEqual(self.log.read_text(), "infra up\nregister main\n")

    def test_start_failures_warn_without_failing(self):
        for failing, said in (("infra", "infra up failed"), ("register", "register main failed")):
            self.log.unlink(missing_ok=True)
            result = self.run_spoke("start", "main", MOCK_FAIL=failing)
            self.assertEqual(result.returncode, 0)
            self.assertIn(said, result.stderr)
            self.assertEqual(self.log.read_text(), "infra up\nregister main\n")

    def test_bad_usage_exits_2(self):
        self.assertEqual(self.run_spoke("seed", "0-node").returncode, 2)
        self.assertEqual(self.run_spoke().returncode, 2)


if __name__ == "__main__":
    unittest.main()
