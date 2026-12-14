#!/usr/bin/env python3
"""Fetch documented CC0 surface materials before Godot import. No archive extraction."""
import hashlib
import json
import pathlib
import re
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
expected = {
    "grass_color": "b9b6d61bc3b6137b868a3447eef18737896acd26d58fe2f4b83ce8c0e9d3f8ad",
    "grass_normal": "eef0b56db5f00a6fcb3d0e0f8463e4e141e88aa85b26527a04d617b75a4ab5d2",
    "soil_color": "d92bec8a35b9cb16ec79b421ca0f572a7400286eae109beafa266629ef49a6cf",
    "soil_normal": "ea59dbdcfa5bf2f28bdd4aa896d4e5f96c4cce5939100dcc6db4bbbcdebfe38d",
    "rock_color": "1dca8a336518ce0adca4b5cbe2ab30819c8769388f1c15278082a99f022c615a",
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
                if hashlib.sha256(data).hexdigest() != expected[target]:
                    raise RuntimeError("Material bytes changed: "+target)
                texture = output / f"{target}.jpg"
                texture.write_bytes(data)
                # The runtime binds texture paths dynamically, so the editor's 3D
                # usage detector cannot be relied on to enable mipmaps.
                sidecar = texture.with_suffix(".jpg.import")
                import_text = sidecar.read_text() if sidecar.exists() else (
                    '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n'
                    f'source_file="res://assets/terrain/v07/{target}.jpg"\n\n[params]\n'
                )
                for key, value in {"compress/mode": "2", "mipmaps/generate": "true",
                                   "detect_3d/compress_to": "0", "compress/normal_map": "1" if target.endswith("normal") else "0"}.items():
                    field = "^" + re.escape(key) + "=.*$"
                    if re.search(field, import_text, re.M):
                        import_text = re.sub(field, f"{key}={value}", import_text, flags=re.M)
                    else:
                        import_text += f"{key}={value}\n"
                sidecar.write_text(import_text)
                report.append({"asset": asset, "source": url, "license": "CC0", "archive_sha256": archive_hash,
                               "file": target + ".jpg", "sha256": hashlib.sha256(data).hexdigest()})
(output / "manifest.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
print("SURFACE_MAPS_READY", len(report), "maps")
