"""Fail closed if requested release and committed source metadata disagree."""
import json
import re
import subprocess
import sys
from pathlib import Path

version, kind, base = sys.argv[1:]
project = Path("project.godot").read_text(encoding="utf-8")
match = re.search(r'^config/version="([^"]+)"$', project, re.M)
content = json.loads(Path("updates/content.json").read_text(encoding="utf-8"))
assert match, "project version missing"
assert content.get("format") == 1, "resource format missing"
assert content.get("version") == version, "requested version differs from committed content version"
assert content.get("base") == base, "requested base differs from committed base"
assert match.group(1) == (base if kind == "pck" else version), "committed APK version differs from requested base/version"
# Ignore metadata-only commits: a new release must include an actual implementation or asset change.
previous = subprocess.run(["git", "tag", "--list", "V*", "--sort=-version:refname"], check=True,
                          text=True, capture_output=True).stdout.splitlines()
for tag in previous:
    if tag == version or not re.fullmatch(r"V\d+\.\d+(?:\.\d+)?", tag):
        continue
    numbers = lambda v: tuple(int(n) for n in v[1:].split(".")) + (0,) * (3-len(v[1:].split(".")))
    if numbers(tag) >= numbers(version):
        continue
    result = subprocess.run(["git", "diff", "--quiet", tag+"^{commit}", "HEAD", "--", "src", "assets", "android_bridge"])
    if result.returncode == 0:
        raise SystemExit("Refusing version-only release; no changed game source or assets versus "+tag)
    if result.returncode != 1:
        raise SystemExit("Cannot compare previous release: "+tag)
    break
print("Release version and source gate passed:", version, kind, base)
