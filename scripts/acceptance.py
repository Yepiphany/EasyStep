"""Run one EasyStep check. Store private build products outside the project."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def run(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def build(directory, scheme, *arguments):
    log = directory / "build.log"
    with log.open("w") as stream:
        result = subprocess.run(
            ["xcodebuild", "-project", "EasyStep.xcodeproj", "-scheme", scheme,
             "-derivedDataPath", directory / "dd", "-jobs", "2", "COMPILER_INDEX_STORE_ENABLE=NO",
             *arguments], cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT)
    if result.returncode:
        raise SystemExit(f"Xcode failed ({result.returncode}). Inspect {log} locally.")


def core(directory):
    source = sorted((ROOT / "EasyStep/Core").glob("*.swift"))
    binary = directory / "core"
    run("swiftc", *source, "scripts/CheckCore.swift", "-o", binary)
    return {"checks": run(binary).splitlines()}


def test_cases(nodes):
    for node in nodes:
        if node["nodeType"] == "Test Case":
            yield {"test": node["name"], "result": node["result"]}
        yield from test_cases(node.get("children", []))


def verify_tests(bundle, online):
    data = json.loads(run("xcrun", "xcresulttool", "get", "test-results", "tests", "--path", bundle))
    summary = json.loads(run("xcrun", "xcresulttool", "get", "test-results", "summary", "--path", bundle))
    cases = list(test_cases(data["testNodes"]))
    source = (ROOT / "EasyStepTests/EasyStepTests.swift").read_text()
    expected = {name + "()" for name in re.findall(r"func (test\w+)\(", source)
                if name.startswith("testOnline") == online}
    if (not expected or {case["test"] for case in cases} != expected
            or summary["passedTests"] != len(expected) or summary["skippedTests"]
            or summary["failedTests"] or summary["result"] != "Passed"
            or any(case["result"] != "Passed" for case in cases)):
        raise SystemExit(f"Missing, skipped or failed tests. Check {bundle} locally.")
    device = data["devices"][0]
    return {
        "scheme": summary["title"],
        "device": {field: device[field] for field in ("modelName", "platform", "osVersion")},
        "finished": datetime.fromtimestamp(summary["finishTime"], timezone.utc).isoformat(),
        "passed": summary["passedTests"], "skipped": summary["skippedTests"],
        "failed": summary["failedTests"], "tests": cases,
    }


def simulator(directory, online, simulator_name):
    result = directory / "tests.xcresult"
    common = ["-configuration", "Debug", "-destination", f"platform=iOS Simulator,name={simulator_name}",
              "-parallel-testing-enabled", "NO", "-resultBundlePath", result]
    if online:
        build(directory, "EasyStep-Online", *common, "EASYSTEP_EMBED_KEY=YES", "test")
    else:
        build(directory, "EasyStep", *common, "EASYSTEP_EMBED_KEY=NO",
              "-skip-testing:EasyStepTests/EasyStepTests/testOnline",
              "-skip-testing:EasyStepTests/EasyStepTests/testOnlineVoice", "test")
    return verify_tests(result, online)


def archive(directory):
    path = directory / "EasyStep.xcarchive"
    build(directory, "EasyStep", "-configuration", "Release", "-destination", "generic/platform=iOS",
          "-archivePath", path, "CODE_SIGNING_ALLOWED=NO", "EASYSTEP_EMBED_KEY=NO", "archive")
    info = plistlib.loads((path / "Info.plist").read_bytes())["ApplicationProperties"]
    app = path / "Products" / info["ApplicationPath"]
    arch = run("xcrun", "lipo", "-archs", app / "EasyStep")
    if arch != "arm64" or (app / "embedded.mobileprovision").exists() or (app / "_CodeSignature").exists():
        raise SystemExit("Unexpected archive architecture or signing state")
    bundle = run(sys.executable, "scripts/check-bundle.py", app, "offline")
    return {"configuration": "Release", "architecture": arch, "signed": False,
            "version": info["CFBundleShortVersionString"], "build": info["CFBundleVersion"],
            "bundleCheck": bundle}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("check", choices=["core", "offline", "online", "archive"],
                        help="Only online sends synthetic voice questions to Qwen.")
    parser.add_argument("--simulator", default="iPhone 17")
    args = parser.parse_args()
    directory = Path(tempfile.mkdtemp(prefix="easystep-acceptance-"))
    print(f"Private output: {directory}", flush=True)
    if args.check == "core":
        report = core(directory)
    elif args.check == "archive":
        report = archive(directory)
    else:
        report = simulator(directory, args.check == "online", args.simulator)
    (directory / "summary.json").write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n")
    print(f"{args.check} passed. Summary: {directory / 'summary.json'}")


if __name__ == "__main__":
    main()
