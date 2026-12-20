"""Connect real Session 1 source to the Luau test fixtures. No game rules live here."""
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
TESTS = ROOT / "tests"
SPECS = {
    "Waiting": ("A", 6),
    "Countdown": ("B", 6),
    "EdgeCases": ("C", 7),
    "MatchStatus": ("D", 5),
}
CASES = {f"{letter}{n:02}": name for name, (letter, count) in SPECS.items()
         for n in range(1, count + 1)}


def source_bundle():
    """Wrap unchanged files with explicit Roblox globals and preserve lazy require."""
    expected = {TESTS / "session1" / f"{name}.spec.luau" for name in SPECS}
    found = set(TESTS.rglob("*.spec.luau"))
    if found != expected:
        raise ValueError(f"Missing or unregistered specs: {sorted(map(str, found ^ expected))}")

    lines = ["local sources = {}"]
    for name, file in (("Server", "init.server"), ("MatchService", "MatchService"),
                       ("DevelopmentConfig", "DevelopmentConfig")):
        source = ROOT / "src/server" / (file + ".luau")
        lines.extend([f"sources.{name} = function(game, workspace, task, Instance, script, require, print)",
                      source.read_text(encoding="utf-8"), "end"])
    for lib in ("VirtualClock", "RobloxFakes"):
        source = TESTS / "support" / (lib + ".luau")
        lines.extend([f"local {lib} = (function()", source.read_text(encoding="utf-8"), "end)()"])
    lines.append("""
local cases = {}
local assertions = 0
local function check(...)
    assertions += 1
    return assert(...)
end
""")
    for name in SPECS:
        spec = TESTS / "session1" / (name + ".spec.luau")
        ids = [key for key, group in CASES.items() if group == name]
        lines.extend(["do", "local suite = (function(assert)", spec.read_text(encoding="utf-8"),
                      "end)(check)", "local expected = {}",
                      f"for _, id in ipairs({{{', '.join(map(json.dumps, ids))}}}) do",
                      '    assert(type(suite[id]) == "function", "Missing test " .. id)',
                      "    expected[id] = true", "    cases[id] = suite[id]", "end",
                      'for id in suite do assert(expected[id], "Unregistered test " .. tostring(id)) end',
                      "end"])
    lines.append("""
local id = ...
if id ~= "manifest" then
    local worlds = {}
    assertions = 0
    cases[id](function(...)
        local world = RobloxFakes.new(sources, ...)
        table.insert(worlds, world)
        return world
    end)
    assert(#worlds > 0, "No test world created")
    for _, world in worlds do
        assert(world.starts > 0, "Test did not run the server entry point")
    end
    assert(assertions > 0, "No assertion executed")
end
print("FINISHED " .. id)
""")
    return "\n".join(lines)


class Scenario(unittest.TestCase):
    """Each case runs in a fresh VM so module state never leaks across tests."""

    def __init__(self, case_id, execute):
        super().__init__()
        self.case_id = case_id
        self.execute = execute

    def runTest(self):
        self.execute(self.case_id)

    def __str__(self):
        return f"{self.case_id} {CASES[self.case_id]}"
