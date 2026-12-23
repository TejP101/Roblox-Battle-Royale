"""Connect real game source to the Luau test fixtures. No game rules live here."""
import json
from pathlib import Path
import unittest

import test_session2
import test_session3

ROOT = Path(__file__).resolve().parents[1]
TESTS = ROOT / "tests"
SPECS = {
    "Waiting": ("A", 6),
    "Countdown": ("B", 6),
    "EdgeCases": ("C", 7),
    "MatchStatus": ("D", 5),
}
GROUPS = {**SPECS, **test_session2.SPECS, **test_session3.SPECS}
CASES = {f"{letter}{n:02}": name for name, (letter, count) in GROUPS.items()
         for n in range(1, count + 1)}
CASES.update(test_session2.HUD_CASES)


def spec_path(name):
    session = "session1" if name in SPECS else "session2"
    if name in test_session3.SPECS:
        session = "session3"
    return TESTS / session / f"{name}.spec.luau"


def source_bundle():
    """Wrap unchanged files with explicit Roblox globals and preserve lazy require."""
    expected = {spec_path(name) for name in GROUPS}
    found = set(TESTS.rglob("*.spec.luau"))
    if found != expected:
        raise ValueError(f"Missing or unregistered specs: {sorted(map(str, found ^ expected))}")

    lines = ["local sources = {}"]
    for file in ("server/init.server", "client/init.client", "server/MatchService", "server/DevelopmentConfig",
                 *test_session2.MODULES, *test_session3.MODULES):
        source = ROOT / "src" / (file + ".luau")
        name = {"server/init.server": "Server", "client/init.client": "Client"}.get(file, Path(file).name)
        lines.extend([f"sources.{name} = function(game, workspace, task, Instance, script, require, print, "
                      "Enum, Vector3, Vector2, Color3, UDim2, warn, UDim, TweenInfo, NumberSequence, NumberSequenceKeypoint, CFrame)",
                      source.read_text(encoding="utf-8"), "end"])
    for lib in ("VirtualClock", "CharacterFakes", "RobloxFakes"):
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
    for name in GROUPS:
        spec = spec_path(name)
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
