"""Pack only changed valley model resources against the APK players already have."""
import json
from pathlib import Path
import sys
from zipfile import ZipFile, ZIP_DEFLATED

from delta import digest, files

base_path, candidate_path, delta_path, index_path = map(Path, sys.argv[1:])


def candidate_path_allowed(name):
    return (
        name in {"updates/content.json", "src/map/map_page.gdc", "src/map/map_page.gd.remap"}
        or name.startswith("assets/people/")
        or name.startswith(".godot/imported/valley_adult_male")
    )


with ZipFile(base_path) as old, ZipFile(candidate_path) as new:
    old_files, new_files = files(old, True), files(new, True)
    assert json.loads(old.read(old_files["updates/content.json"])) == {
        "format": 1, "version": "V0.13", "base": "V0.13"
    }
    assert json.loads(new.read(new_files["updates/content.json"])) == {
        "format": 1, "version": "V0.13.1", "base": "V0.13"
    }
    inventory = {p: digest(old, f).hex() for p, f in old_files.items()}
    changed = {}
    for path, entry in new_files.items():
        if not candidate_path_allowed(path):
            continue
        sha = digest(new, entry).hex()
        if sha != inventory.get(path):
            changed[path] = entry
            inventory[path] = sha
    assert {"updates/content.json", "src/map/map_page.gdc"} <= changed.keys()
    assert any(p.startswith("assets/people/valley_adult_male.glb") for p in changed)
    assert any(p.startswith(".godot/imported/valley_adult_male") and p.endswith(".scn") for p in changed)
    with ZipFile(delta_path, "w", ZIP_DEFLATED) as delta:
        for path, entry in sorted(changed.items()):
            delta.writestr(path, new.read(entry))
    index_path.write_text(json.dumps({
        "base": "V0.13", "version": "V0.13.1", "files": dict(sorted(inventory.items()))
    }, separators=(",", ":")), encoding="utf-8")
    print(json.dumps({"changed": sorted(changed)}, indent=2))
