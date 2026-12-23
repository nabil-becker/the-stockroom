"""The seven document standards (liz-std-*) carry the same definition of stack, target state and change
marking. Each skill is delivered on its own, so each holds a copy; this keeps the copies the same."""
import re
import unittest
from pathlib import Path

SKILLS = Path(__file__).resolve().parents[2] / "skills"
# These liz-std-* skills hold a policy, the metamodel and the principles, not a standard for a document.
# A new liz-std-* skill fails the count until it gets a copy or is named here.
NOT_DOCUMENT_STANDARDS = {"liz-std-change-flow", "liz-std-metamodel", "liz-std-principles"}


class StandardsTest(unittest.TestCase):
    def test_the_shared_definition_is_identical(self):
        paths = sorted(p for p in SKILLS.glob("liz-std-*/SKILL.md") if p.parent.name not in NOT_DOCUMENT_STANDARDS)
        self.assertEqual(len(paths), 7)
        copies = {}
        for path in paths:
            section = re.search(r"^## Stack, target state and changes\n.*?(?=^## )", path.read_text("utf-8"), re.M | re.S)
            self.assertTrue(section, f"{path}: the shared definition is missing")
            copies.setdefault(section[0], []).append(path.parent.name)
        self.assertEqual(len(copies), 1, f"the copies differ: {list(copies.values())}")


if __name__ == "__main__":
    unittest.main()
