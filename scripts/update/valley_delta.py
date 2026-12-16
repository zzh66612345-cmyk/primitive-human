"""Build the V0.12.5 step and cumulative overlays from authenticated resources."""
import hashlib
import json
import pathlib
import struct
import sys
import zipfile

from delta import digest, files

BASE = "V0.12"
PREVIOUS = "V0.12.4"
VERSION = "V0.12.5"
SCRIPTS = ("flora_instances", "forest_floor", "terrain_mesh", "world_data", "world_stream",
           "map_config", "map_catalog", "map_thumbnail", "strategy_camera")
TEXTURES = ("valley",)


def selected(path):
    if path in ("updates/content.json", "src/map/shaders/ground.gdshader", "src/map/shaders/sky.gdshader",
                "src/ui/map_selection.gdc", "src/ui/map_selection.gd.remap"):
        return True
    if any(path in (f"src/map/{name}.gd.remap", f"src/map/{name}.gdc") for name in SCRIPTS):
        return True
    if path in (
        "assets/terrain/v09/previews/valley.png.import",
    ):
        return True
    return path.startswith(tuple(f".godot/imported/{name}.png-" for name in TEXTURES))


def checksum(data):
    return hashlib.sha256(data).hexdigest()


def verified_prior(archive, expected):
    """Read the unencrypted Godot 4.7 PCK, checking the signed inventory."""
    data = archive.read_bytes()
    magic, layout, _, _, _, flags, base, directory = struct.unpack_from("<4s5I2Q", data)
    if magic != b"GDPC" or layout != 4 or flags != 2 or not 40 <= base <= directory < len(data):
        raise ValueError("Unexpected previous PCK header")
    count, = struct.unpack_from("<I", data, directory)
    if count != len(expected):
        raise ValueError("Previous PCK resource count does not match signed index")
    cursor = directory + 4
    entries = {}
    for _ in range(count):
        length, = struct.unpack_from("<I", data, cursor)
        cursor += 4
        path = data[cursor:cursor + length].rstrip(b"\0").decode().removeprefix("res://")
        cursor += length
        offset, size, _, entry_flags = struct.unpack_from("<QQ16sI", data, cursor)
        cursor += 36
        if entry_flags or base + offset + size > directory or path not in expected or path in entries:
            raise ValueError("Unexpected previous PCK resource " + path)
        value = data[base + offset:base + offset + size]
        if checksum(value) != expected[path]:
            raise ValueError("Previous PCK resource hash mismatch " + path)
        entries[path] = value
    return entries


def make_delta(base, target, prior_pck, prior_index, cumulative, incremental, index):
    previous = json.loads(prior_index.read_bytes())
    if previous["base"] != BASE or previous["version"] != PREVIOUS:
        raise ValueError("Incompatible previous inventory")
    with zipfile.ZipFile(base) as installed, zipfile.ZipFile(target) as candidate:
        old, new = files(installed, True), files(candidate, False)
        if json.loads(installed.read(old["updates/content.json"])) != {"version": BASE, "base": BASE, "format": 1}:
            raise ValueError("Incompatible APK resource base")
        if json.loads(candidate.read(new["updates/content.json"])) != {"version": VERSION, "base": BASE, "format": 1}:
            raise ValueError("Candidate resource version mismatch")
        base_hashes = {p: digest(installed, item).hex() for p, item in old.items()}
        prior_hashes = previous["files"]
        if base_hashes.keys() - prior_hashes.keys():
            raise ValueError("Previous inventory omits base resources")
        prior_changes = {p: sha for p, sha in prior_hashes.items() if sha != base_hashes.get(p)}
        carry = verified_prior(prior_pck, prior_changes)
        if any(selected(p) and p not in new for p in prior_hashes):
            raise ValueError("Forest changes may not delete mounted resources")
        changed = {}
        for path in sorted(p for p in new if selected(p)):
            source = candidate.read(new[path])
            if checksum(source) != prior_hashes.get(path):
                changed[path] = source
        expected_changes = {f"src/map/{name}.gdc" for name in SCRIPTS}
        expected_changes.update({"src/map/shaders/ground.gdshader", "src/map/shaders/sky.gdshader", "src/ui/map_selection.gdc", "updates/content.json"})
        for name in TEXTURES:
            if not any(p.startswith(f".godot/imported/{name}.png-") for p in changed):
                raise ValueError("Missing changed forest texture " + name)
        if expected_changes - changed.keys():
            raise ValueError("Missing changed forest scripts " + str(sorted(expected_changes - changed.keys())))
        effective = dict(prior_hashes)
        effective.update({p: checksum(contents) for p, contents in changed.items()})
        combined = carry | changed
        full = {p: combined[p] for p, sha in effective.items() if sha != base_hashes.get(p)}
        for output, contents in ((cumulative, full), (incremental, changed)):
            with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as archive:
                for path, data in sorted(contents.items()):
                    archive.writestr(path, data)
        index.write_text(json.dumps({"base": BASE, "version": VERSION, "files": dict(sorted(effective.items()))},
                                    separators=(",", ":")), encoding="utf-8")
        print(json.dumps({"cumulative": sorted(full), "step": sorted(changed)}, indent=2))


if __name__ == "__main__":
    make_delta(*map(pathlib.Path, sys.argv[1:]))
