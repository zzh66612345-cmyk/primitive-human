"""Create a cumulative file-level delta against the exact installed APK base.

Only runtime-mountable paths are permitted. Old imported artifacts can remain
unreferenced; deleting an actual game resource requires a new APK.
"""
import argparse
import hashlib
import json
import pathlib
import zipfile

def allowed(path):
    return (path == "updates/content.json"
            or path.startswith(("src/map/", "assets/", ".godot/imported/", ".godot/exported/"))
            or path == ".godot/uid_cache.bin"
            or (path.startswith("src/ui/") and not path.startswith("src/ui/services/")
                and path not in ("src/ui/theme.gd", "src/ui/theme.gdc", "src/ui/theme.gd.remap",
                                 "src/ui/modal.gd", "src/ui/modal.gdc", "src/ui/modal.gd.remap")))

def files(archive, apk):
    result = {}
    for info in archive.infolist():
        if info.is_dir():
            continue
        name = info.filename
        if apk:
            if not name.startswith("assets/"):
                continue
            name = name[len("assets/"):]
        else:
            name = name.removeprefix("res://")
        if name.startswith("/") or "\\" in name or ".." in pathlib.PurePosixPath(name).parts:
            raise ValueError("Unsafe archive path: "+name)
        if not allowed(name):
            continue
        if name in result:
            raise ValueError("Duplicate resource: "+name)
        if info.file_size > 512 * 1024 * 1024:
            raise ValueError("Resource too large: "+name)
        result[name] = info
    if "updates/content.json" not in result or not any(p.startswith("src/map/") for p in result):
        raise ValueError("Archive does not expose expected Godot runtime resources")
    return result

def digest(z, info):
    with z.open(info) as f:
        return hashlib.file_digest(f, "sha256").digest()

def make_delta(base, target, output):
    with zipfile.ZipFile(base) as a, zipfile.ZipFile(target) as b:
        old, new = files(a, True), files(b, False)
        metadata_old = json.loads(a.read(old["updates/content.json"]))
        metadata_new = json.loads(b.read(new["updates/content.json"]))
        if metadata_old.get("version") != metadata_old.get("base") or metadata_new.get("base") != metadata_old.get("base"):
            raise ValueError("Wrong installed APK base")
        if metadata_new.get("version") == metadata_old.get("version") or metadata_new.get("format") != 1:
            raise ValueError("Invalid target resource version")
        deleted = sorted(p for p in old.keys() - new.keys() if p.startswith(("src/", "assets/")))
        if deleted:
            raise ValueError("Deletion requires a new APK: "+", ".join(deleted[:20]))
        changed = sorted(p for p in new if p not in old or digest(a, old[p]) != digest(b, new[p]))
        if "updates/content.json" not in changed or len(changed) < 2:
            raise ValueError("No actual resource changes")
        if not any(p.startswith(("src/", "assets/", ".godot/imported/", ".godot/exported/")) for p in changed if p != "updates/content.json"):
            raise ValueError("No game content changed")
        with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as patch:
            for p in changed:
                patch.writestr(p, b.read(new[p]))
        stats = {"base": metadata_old["base"], "target": metadata_new["version"], "changed": changed,
                 "unchanged_files": len(new)-len(changed), "patch_zip_bytes": pathlib.Path(output).stat().st_size}
        print(json.dumps(stats, ensure_ascii=False, indent=2))
        return stats

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    for name in ("base", "target", "output"):
        parser.add_argument(name)
    args = parser.parse_args()
    make_delta(args.base, args.target, args.output)
