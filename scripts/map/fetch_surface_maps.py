#!/usr/bin/env python3
"""Fetch documented CC0 surface materials before Godot import. No archive extraction."""
import hashlib
import json
import pathlib
import subprocess
import tempfile
import zipfile

root = pathlib.Path(__file__).resolve().parents[2]
output = root / "assets/terrain/v07"
output.mkdir(parents=True, exist_ok=True)
assets = {
    "Grass001": {"Color": "grass_color", "NormalGL": "grass_normal"},
    "Ground037": {"Color": "soil_color", "NormalGL": "soil_normal"},
    "Rock030": {"Color": "rock_color"},
}
report = []
with tempfile.TemporaryDirectory(prefix="primitive-surfaces-") as temp:
    for asset, maps in assets.items():
        filename = f"{asset}_1K-JPG.zip"
        url = f"https://ambientcg.com/get?file={filename}"
        archive = pathlib.Path(temp) / filename
        subprocess.run(["curl", "--fail", "--silent", "--show-error", "--location", "--retry", "3",
                        "--max-time", "180", "--max-filesize", "80000000", "--output", str(archive), url], check=True)
        archive_hash = hashlib.sha256(archive.read_bytes()).hexdigest()
        with zipfile.ZipFile(archive) as z:
            for suffix, target in maps.items():
                matches = [info for info in z.infolist()
                           if pathlib.PurePosixPath(info.filename).name.lower() == f"{asset}_1K-JPG_{suffix}.jpg".lower()]
                if len(matches) != 1:
                    raise RuntimeError(f"{asset}: expected one {suffix} JPG, found {len(matches)}")
                if matches[0].file_size > 12000000:
                    raise RuntimeError("Unexpected image size")
                data = z.read(matches[0])
                if not data.startswith(b"\xff\xd8"):
                    raise RuntimeError("Not a JPEG")
                (output / f"{target}.jpg").write_bytes(data)
                report.append({"asset": asset, "source": url, "license": "CC0", "archive_sha256": archive_hash,
                               "file": target + ".jpg", "sha256": hashlib.sha256(data).hexdigest()})
(output / "manifest.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
print("SURFACE_MAPS_READY", len(report), "maps")
