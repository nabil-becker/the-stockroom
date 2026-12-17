"""The tier check: what it accepts, and each thing it must refuse. No network."""
import contextlib
import io
import tempfile
import unittest
from pathlib import Path

import tiers


class TiersTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.skill("base", "primitive")
        self.skill("view", "experience", "base")
        (self.root / tiers.INDEX).write_text(f"# Skills\n\n{tiers.BEGIN}{tiers.END}\n\nAfter.\n")
        self.assertEqual(self.run_tool("index")[0], 0)

    def skill(self, name, tier=None, uses=None, parent="skills", body=""):
        path = self.root / parent / name / "SKILL.md"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(f"---\nname: {name}\ndescription: A skill.\nmetadata:\n  version: \"1.0.0\"\n"
                        + (f"  tier: {tier}\n" if tier else "") + (f'  uses: "{uses}"\n' if uses else "")
                        + f"---\n\n{body}\n")

    def run_tool(self, command="check"):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = tiers.main([command], self.root)
        return code, out.getvalue()

    def refused(self, message):
        code, out = self.run_tool()
        self.assertEqual(code, 1, out)
        self.assertIn(message, out)

    def test_accepts_inward_and_same_tier_use(self):
        self.skill("other-view", "experience", "view base")
        self.skill("other-base", "primitive", "base")
        self.assertEqual(self.run_tool("index")[0], 0)
        self.assertEqual(self.run_tool()[0], 0)
        text = (self.root / tiers.INDEX).read_text()
        self.assertIn("| [`other-view`](other-view/SKILL.md) | `view`, `base` |", text)
        self.assertTrue(text.startswith("# Skills\n") and text.endswith("\n\nAfter.\n"))

    def test_naming_a_skill_is_not_using_it(self):
        self.skill("base", "primitive", body="Drawn by `view` by default.")
        self.assertEqual(self.run_tool()[0], 0)

    def test_refuses_a_missing_tier(self):
        self.skill("base")
        self.refused("skills/base/SKILL.md: metadata.tier is missing")

    def test_refuses_an_invalid_tier(self):
        self.skill("base", "process")
        self.refused("metadata.tier is process")

    def test_refuses_outward_use(self):
        self.skill("view", "experience")
        self.skill("base", "primitive", "view")
        self.refused("a primitive skill uses view")

    def test_refuses_a_loop_through_others(self):
        self.skill("a", "primitive", "b")
        self.skill("b", "primitive", "c")
        self.skill("c", "primitive", "a")
        self.refused("loop: a -> b -> c -> a")

    def test_refuses_an_unknown_skill(self):
        self.skill("view", "experience", "gone")
        self.refused("uses gone, which is not a stockroom skill")

    def test_refuses_a_stale_index(self):
        self.skill("new", "primitive")
        self.refused("the index is stale")

    def test_covers_personal_skills(self):
        self.skill("mine", parent="personal/me/skills")
        self.refused("personal/me/skills/mine/SKILL.md: metadata.tier is missing")
        self.skill("mine", "experience", "base", parent="personal/me/skills")
        self.assertEqual(self.run_tool("index")[0], 0)
        self.assertIn("(../personal/me/skills/mine/SKILL.md)", (self.root / tiers.INDEX).read_text())


if __name__ == "__main__":
    unittest.main()
