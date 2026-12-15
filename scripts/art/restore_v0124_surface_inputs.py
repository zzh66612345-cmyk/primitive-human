"""Restore the exact CC0 terrain inputs already used by the V0.12 Android base."""
import hashlib
import json
from pathlib import Path
import zipfile

SOURCE = Path(__file__).with_name("cc0-v07-surfaces.zip")
SHA256 = "3fdca92d1f7d9bb034eff13071c46a9e3c19c506c1d05078144314ebbc61b277"
OUTPUT = SOURCE.parents[2] / "assets/terrain/v07"
TEXTURES = ("grass_color.jpg", "grass_normal.jpg", "rock_color.jpg", "soil_color.jpg", "soil_normal.jpg")


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def restore():
    if sha256(SOURCE.read_bytes()) != SHA256:
        raise SystemExit("Frozen surface bundle hash mismatch")
    with zipfile.ZipFile(SOURCE) as archive:
        permitted = {"manifest.json", *TEXTURES, *(name + ".import" for name in TEXTURES)}
        if len(archive.namelist()) != len(permitted) or set(archive.namelist()) != permitted:
            raise SystemExit("Unexpected contents in frozen surface bundle")
        proof = json.loads(archive.read("manifest.json"))
        if set(item["file"] for item in proof) != set(TEXTURES):
            raise SystemExit("Texture source records are incomplete")
        for item in proof:
            image = archive.read(item["file"])
            if item["license"] != "CC0" or sha256(image) != item["sha256"]:
                raise SystemExit("CC0 source or checksum mismatch: " + item["file"])
        OUTPUT.mkdir(parents=True, exist_ok=True)
        for name in sorted(permitted):
            (OUTPUT / name).write_bytes(archive.read(name))
    print("V0124_FROZEN_SURFACES", SHA256, len(TEXTURES))


if __name__ == "__main__":
    restore()
