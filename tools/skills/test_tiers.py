"""The tier check: what it accepts, and each thing it must refuse. No network."""
import contextlib
import io
import tempfile
import unittest
from pathlib import Path

import tiers

try:
    import yaml
except ImportError:
    yaml = None


FLOW = """## Flow

```mermaid
stateDiagram-v2
    [*] --> Work
    Work --> [*]: tests pass
    Work --> Stuck: 2 tries failed
    Stuck --> Work: operator answers
```

| State | Done when | Next | On failure | Gate |
|---|---|---|---|---|
| `Work` | the tests exit 0 | `[*]` | `Work`, max 2, then `Stuck` | no |
| `Stuck` | the operator answers | `Work` | stay | yes |

## After
"""


class TiersTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.skill("base", "primitive")
        self.skill("view", "experience", "base")
        (self.root / tiers.INDEX).write_text(f"# Skills\n\n{tiers.BEGIN}{tiers.END}\n\nAfter.\n")
        self.assertEqual(self.run_tool("index")[0], 0)

    def skill(self, name, tier=None, uses=None, parent="skills", body="", runs=None):
        path = self.root / parent / name / "SKILL.md"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(f"---\nname: {name}\ndescription: A skill.\nmetadata:\n  version: \"1.0.0\"\n"
                        + (f"  tier: {tier}\n" if tier else "") + (f'  uses: "{uses}"\n' if uses else "")
                        + (f"  runs: {runs}\n" if runs else "")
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

    def test_refuses_unquoted_colon_in_front_matter(self):
        path = self.root / "skills" / "base" / "SKILL.md"
        path.write_text(path.read_text().replace("description: A skill.", "description: Makes a board: picks a visual."))
        self.refused("skills/base/SKILL.md: front matter `description` has an unquoted \": \"")

    @unittest.skipUnless(yaml, "PyYAML is not installed")
    def test_refuses_front_matter_yaml_cannot_parse(self):
        path = self.root / "skills" / "base" / "SKILL.md"
        path.write_text(path.read_text().replace("description: A skill.", "description: [A skill."))
        self.refused("skills/base/SKILL.md: front matter is not valid YAML")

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

    def test_uses_points_inward_through_all_four_tiers(self):
        self.skill("step", "transition", "base")
        self.skill("machine", "state-machine", "step base")
        self.skill("view", "experience", "machine")
        self.assertEqual(self.run_tool("index")[0], 0)
        self.assertIn("### State machine", (self.root / tiers.INDEX).read_text())
        self.skill("step", "transition", "machine")
        self.refused("a transition skill uses machine")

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

    def job(self, flow, tier="state-machine"):
        self.skill("view", tier, "base", body=flow, runs="job")
        self.run_tool("index")

    def test_accepts_a_complete_flow(self):
        self.job(FLOW.replace("the tests exit 0", "`task test \\| tail` exits 0"))
        code, out = self.run_tool()
        self.assertEqual(code, 0, out)

    def test_refuses_an_incomplete_flow(self):
        for old, new, message in [
            ("## Flow", "## Steps", "no `## Flow` section"),
            ("stateDiagram-v2", "flowchart TD", "no Mermaid stateDiagram-v2"),
            (" On failure |", " Failure |", "columns must be: state, done when, next, on failure, gate"),
            ("the tests exit 0", "", "state Work: fill in every column"),
            (", max 2,", ",", "state Work: on failure needs a retry limit"),
            ("| no |", "| maybe |", "state Work: gate is maybe"),
            ("| yes |", "| no |", "the flow has no gate"),
            ("then `Stuck`", "then `Lost`", "state Work: goes to Lost, which is not in the table"),
            ("    Work --> Stuck", "    Work --> Review", "differ on: Review"),
        ]:
            with self.subTest(message):
                self.assertIn(old, FLOW)
                self.job(FLOW.replace(old, new, 1))
                self.refused("skills/view/SKILL.md: ")
                self.refused(message)

    def test_a_skill_that_runs_no_job_needs_no_flow(self):
        self.skill("view", "experience", "base", body="One pass.")
        self.assertEqual(self.run_tool()[0], 0)

    def test_refuses_runs_on_a_primitive_or_with_another_value(self):
        self.skill("base", "primitive", body=FLOW, runs="job")
        self.refused("only a state-machine skill runs a job")
        self.skill("base", "primitive", runs="nightly")
        self.refused("metadata.runs is nightly")

    def test_refuses_a_flow_with_a_dead_end(self):
        for old, new, message in [
            ("    Stuck --> Work: operator answers\n", "    Stuck --> Lost\n", "state Lost has no exit"),
            ("    Stuck --> Work: operator answers\n", "    Stuck --> Stuck: operator answers\n",
             "state Stuck has no path to the end"),
            ("    Work --> [*]: tests pass\n", "", "the diagram has no end"),
        ]:
            with self.subTest(message):
                self.assertIn(old, FLOW)
                self.job(FLOW.replace(old, new, 1))
                self.refused(message)

    def test_checks_the_state_machines_outside_skills(self):
        path = self.root / tiers.MACHINES[0]
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(MACHINE)
        self.assertEqual(self.run_tool()[0], 0)
        path.write_text(MACHINE.replace("    Review --> Done\n", ""))
        self.refused(f"{tiers.MACHINES[0]}: state Review has no exit")


MACHINE = """## Flow

```mermaid
stateDiagram-v2
    [*] --> Plan
    state Plan {
        [*] --> Scope
        Scope --> Target
        Target --> Scope: going back
    }
    Target --> Build
    Build --> Review
    Plan --> Blocked
    Blocked --> Plan
    Review --> Done
    Done --> [*]
```

## After
"""


class DeadEndsTest(unittest.TestCase):
    def check(self, diagram):
        return tiers.dead_ends(diagram)

    def test_reads_nested_states_flat(self):
        edges = tiers.flat_edges(MACHINE.split("stateDiagram-v2\n")[1])
        self.assertIn(("Scope", "Blocked"), edges)  # out of Plan leaves from each state inside it
        self.assertIn(("Target", "Blocked"), edges)
        self.assertIn(("Blocked", "Scope"), edges)  # into Plan enters at its start
        self.assertNotIn("Plan", {state for edge in edges for state in edge})

    def test_accepts_a_complete_machine(self):
        self.assertEqual(self.check(MACHINE.split("stateDiagram-v2\n")[1].split("```")[0]), [])

    def test_a_nested_end_takes_the_composite_exits(self):
        self.assertEqual(self.check("[*] --> A\nstate A {\n[*] --> X\nX --> [*]\n}\nA --> B\nB --> [*]\n"), [])

    def test_refuses_each_kind_of_dead_end(self):
        for diagram, message in [
            ("[*] --> A\nA --> [*]\nB --> A\n", "state B cannot be reached from the start"),
            ("[*] --> A\nA --> [*]\nA --> B\n", "state B has no exit"),
            ("[*] --> A\nA --> [*]\nA --> B\nB --> C\nC --> B\n", "state B has no path to the end"),
            ("[*] --> A\nstate A {\nX --> Y\n}\nA --> [*]\n", "A has no start state"),
            ("A --> [*]\n", "the diagram has no start"),
        ]:
            with self.subTest(message):
                self.assertTrue(any(message in problem for problem in self.check(diagram)), message)


if __name__ == "__main__":
    unittest.main()
