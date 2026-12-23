"""Run from any directory with python3 -B tests/run.py. Only scratch files are written."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
import xml.etree.ElementTree as ET

sys.dont_write_bytecode = True
from test_session2 import MODULES
from test_session3 import MODULES as SESSION3_MODULES
from test_session1 import CASES, ROOT, TESTS, Scenario, source_bundle

VERSION = "0.750"
SKIPS = {}  # Only for explicitly deferred cases. Map an ID to a reason.
LUAU_BIN = Path(os.environ.get("LUAU_BIN", Path.home() / ".local/share/luau" / VERSION))
MAC_HASH = {
    "luau": "9bb930cfa5af69cafe40dc51392129f091730e2676ab2f6c3752df1f13c143cf",
    "luau-compile": "465a0082fdaa9e1501f27bb65445abaf36372026d88208b1296ed66f6e87047a",
}


def fingerprint(paths):
    digest = hashlib.sha256()
    for path in sorted(paths):
        digest.update(path.relative_to(ROOT).as_posix().encode() + b"\0")
        digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def inputs():
    production = [ROOT / "default.project.json"]
    production.extend(p for p in (ROOT / "src").rglob("*") if p.is_file())
    suite = [p for p in TESTS.rglob("*") if p.suffix in {".luau", ".py"}]
    return fingerprint(production), fingerprint(suite)


def command(args, timeout=10):
    # Capture noisy failures on disk, keeping only their tail in memory.
    with tempfile.TemporaryFile() as log:
        try:
            result = subprocess.run(args, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT,
                                    timeout=timeout, check=False)
        except subprocess.TimeoutExpired:
            raise AssertionError(f"{Path(args[0]).name} timed out after {timeout}s") from None
        log.seek(max(0, log.tell() - 2048))
        output = log.read().decode(errors="replace").strip()
    if result.returncode:
        raise AssertionError(f"{Path(args[0]).name} exit {result.returncode}: {output}")
    return output


def tool(name):
    path = LUAU_BIN / name
    if not path.is_file() or not os.access(path, os.X_OK):
        raise OSError(f"Missing executable {path}")
    if sys.platform == "darwin" and hashlib.sha256(path.read_bytes()).hexdigest() != MAC_HASH[name]:
        raise OSError(f"{name} differs from the pinned macOS Luau {VERSION} binary")
    return path


def check_build(tmp):
    rojo = shutil.which("rojo")
    if not rojo or command([rojo, "--version"]) != "Rojo 7.8.0":
        raise OSError("Rojo 7.8.0 required on PATH")
    project = ROOT / "default.project.json"
    tree = json.loads(project.read_text())["tree"]

    def check_mappings(node):
        if isinstance(node, dict):
            if "$path" in node:
                path = (ROOT / node["$path"]).resolve()
                if path == TESTS or TESTS in path.parents or path in TESTS.parents:
                    raise AssertionError(f"Rojo includes tests through {path}")
            for child in node.values():
                check_mappings(child)

    check_mappings(tree)
    place = tmp / "check.rbxlx"
    command([rojo, "build", project, "-o", place], 60)
    root = ET.parse(place).getroot()
    # Check actual embedded sources as well as the Rojo mappings.
    test_sources = {p.read_text().strip() for p in TESTS.rglob("*.luau")}
    for script in root.iter("Item"):
        source = script.findtext("Properties/*[@name='Source']")
        if source is not None and source.strip() in test_sources:
            raise AssertionError("Test code shipped in built place")
    server = find_child(find_child(root, "ServerScriptService"), "Server", "Script")
    starter = find_child(find_child(root, "StarterPlayer"), "StarterPlayerScripts")
    shared = find_child(find_child(root, "ReplicatedStorage"), "Shared", "Folder")
    scripts = {
        "server/init.server": server,
        "server/MatchService": find_child(server, "MatchService", "ModuleScript"),
        "server/DevelopmentConfig": find_child(server, "DevelopmentConfig", "ModuleScript"),
        "client/init.client": find_child(starter, "Client", "LocalScript"),
        "shared/Hello": find_child(shared, "Hello", "ModuleScript"),
    }
    for file in (*MODULES, *SESSION3_MODULES):
        folder, name = file.split("/")
        parent = server if folder == "server" else scripts["client/init.client"]
        scripts[file] = find_child(parent, name, "ModuleScript")
    for file, instance in scripts.items():
        if instance.findtext("Properties/*[@name='Source']") != (ROOT / "src" / (file + ".luau")).read_text():
            raise AssertionError(f"Built source mismatch: {file}")


def find_child(parent, name, kind=None):
    kind = kind or name
    children = [child for child in parent.findall("Item")
                if child.findtext("Properties/*[@name='Name']") == name]
    if len(children) != 1 or children[0].get("class") != kind:
        raise AssertionError(f"Expected exactly one {kind} named {name}")
    return children[0]


def check(label, operation):
    try:
        operation()
    except OSError as error:
        print(f"BLOCKED {label}: {error}")
        return False
    except (AssertionError, ValueError, KeyError, ET.ParseError) as error:
        print(f"FAILED {label}: {error}")
        return False
    print(f"PASSED {label}")
    return True


def run_cases(tmp, timeout):
    bundle = tmp / "suite.luau"
    runtime = LUAU_BIN / "luau"

    def execute(case_id):
        output = command([runtime, bundle, "-a", case_id], timeout)
        if output != f"FINISHED {case_id}":
            raise AssertionError(f"Missing or unexpected completion output: {output!r}")

    def prepare():
        tool("luau")
        if not CASES:
            raise AssertionError("No cases registered")
        if set(SKIPS) - CASES.keys() or not all(reason.strip() for reason in SKIPS.values()):
            raise ValueError("Skip entries require a known ID and a reason")
        bundle.write_text(source_bundle(), encoding="utf-8")
        execute("manifest")

    if not check("Luau harness and case inventory", prepare):
        return {key: "blocked" for key in CASES}
    results = {}
    for key in CASES:
        if key in SKIPS:
            print(f"SKIPPED {key}: {SKIPS[key]}")
            results[key] = "skipped"
            continue
        case = Scenario(key, execute)
        result = unittest.TestResult()
        case.run(result)
        if result.errors or result.failures:
            detail = (result.errors + result.failures)[0][1]
            # An API outside the fake's scope requires investigation in Studio.
            outcome = "blocked" if "SIMULATION LIMIT:" in detail else "failed"
            results[key] = outcome
            print(f"{outcome.upper()} {case}\n{detail[-1800:]}")
        elif result.skipped:
            results[key] = "skipped"
            print(f"SKIPPED {case}: {result.skipped[0][1]}")
        elif result.testsRun == 1 and result.wasSuccessful():
            results[key] = "passed"
            print(f"PASSED {case}")
        else:
            results[key] = "blocked"
            print(f"BLOCKED {case}: no valid result")
    return results


def check_guide():
    guide = (TESTS / "README.md").read_text().split("## Regression evidence")[0]
    ranges = re.findall(r"\| ([A-Z])(\d{2})–\1(\d{2}) \|", guide)
    documented = [f"{group}{n:02}" for group, first, last in ranges
                  for n in range(int(first), int(last) + 1)]
    if sorted(documented) != sorted(CASES) or f"There are {len(CASES)} scenarios." not in guide:
        raise AssertionError("Update the scenario count and case ranges in tests/README.md")


def compare(suite, results):
    readme = TESTS / "README.md"
    content = readme.read_text() if readme.exists() else ""
    records = re.findall(r"<!-- verified-baseline: (.+?) -->", content)
    if not records:
        print("No baseline available")
        return
    baselines = [json.loads(record) for record in records]
    if sys.platform != "darwin" or not any(
        b["suite"] == suite and b["passed"] == list(CASES) for b in baselines
    ):
        print("No comparable baseline: suite, manifest or platform changed")
        return
    failures = [key for key, value in results.items() if value == "failed"]
    if failures:
        print("Previously passing cases now failed (investigate before attributing to gameplay):",
              ", ".join(failures))
    elif results and all(value == "passed" for value in results.values()):
        print("All baseline cases passed")
    else:
        print("Baseline comparison incomplete")


def memory():
    if sys.platform not in ("darwin", "linux"):
        return "Peak RSS unavailable"
    import resource
    scale = 1048576 if sys.platform == "darwin" else 1024
    runner = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / scale
    child = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss / scale
    return f"Peak RSS: runner {runner:.1f} MiB, largest child {child:.1f} MiB"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--timeout", type=int, default=10, help="seconds per Luau scenario")
    args = parser.parse_args()
    if args.timeout < 1:
        parser.error("timeout must be positive")
    start = time.perf_counter()
    production, suite = inputs()
    print(f"Source SHA-256 {production}\nSuite SHA-256  {suite}")
    files = sorted((ROOT / "src").rglob("*.luau")) + sorted(TESTS.rglob("*.luau"))
    with tempfile.TemporaryDirectory(prefix="deadzone-") as directory:
        tmp = Path(directory)
        compiled = check(f"Luau {VERSION} compilation ({len(files)} files)",
                         lambda: command([tool("luau-compile"), "--null", *files], 60))
        results = run_cases(tmp, args.timeout)
        built = check("Rojo 7.8.0 build and test exclusion", lambda: check_build(tmp))
    print("Cases:", ", ".join(f"{list(results.values()).count(k)} {k}"
                              for k in ("passed", "failed", "skipped", "blocked")))
    print(f"Elapsed {time.perf_counter()-start:.3f}s | {memory()}")
    if inputs() != (production, suite):
        print("INVALID: inputs changed during execution. Rerun for fresh evidence.")
        return 1
    documented = check("Testing guide case inventory", check_guide)
    compare(suite, results)
    success = compiled and built and documented and bool(results) and all(v == "passed" for v in results.values())
    print("Overall:", "PASS" if success else "NOT PASSED")
    return 0 if success else 1


if __name__ == "__main__":
    sys.exit(main())
