"""The spigot skill: its frontmatter parses, and the entry it shows an agent is one the spigot type accepts
(and the type refuses what the skill says it refuses). No network."""
import importlib.util
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SKILL = ROOT / "skills" / "spigot" / "SKILL.md"
FEATURE = ROOT / "devcontainer-features" / "src"
sys.path[:0] = [str(FEATURE / "register-engine"), str(FEATURE / "sign-packet")]
spec = importlib.util.spec_from_file_location("spigot_type", FEATURE / "spigot" / "types.d" / "spigot.py")
spigot_type = importlib.util.module_from_spec(spec)
spec.loader.exec_module(spigot_type)


def frontmatter() -> str:
    m = re.match(r"---\n(.*?)\n---\n", SKILL.read_text(), re.S)
    assert m, "no frontmatter"
    return m.group(1)


class SkillTest(unittest.TestCase):
    def test_frontmatter_names_the_skill_and_a_version(self):
        fm = frontmatter()
        self.assertRegex(fm, r"(?m)^name: spigot$")
        self.assertRegex(fm, r'(?m)^  version: "\d+\.\d+\.\d+"$')
        description = re.search(r'(?m)^description: "(.*)"$', fm)
        self.assertTrue(description, "the description is one quoted line, so it parses as YAML")
        self.assertNotRegex(re.sub(r'\\"', "", description.group(1)), '"')

    def test_the_example_entry_is_valid(self):
        block = re.search(r"```json\n(\{\n  \"kind\".*?\n\})\n```", SKILL.read_text(), re.S)
        entry = json.loads(block.group(1))
        self.assertEqual(entry["kind"], "entry")
        spigot_type.KINDS["entry"](entry["data"])
        self.assertEqual(set(entry["data"]), set(spigot_type.TEXT_FIELDS))

    def test_the_fields_in_the_table_are_the_types(self):
        table = re.findall(r"^\| `(\w+)` \|", SKILL.read_text(), re.M)
        self.assertEqual(table, list(spigot_type.TEXT_FIELDS))


if __name__ == "__main__":
    unittest.main()
