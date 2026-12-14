#!/usr/bin/env python3
"""Extract only explicitly reviewed model/texture bytes from a verified CI artifact.

Usage: python3 scripts/art/freeze_validated_assets.py artifact.zip expected_zip_sha256
Writes a manifest for a future candidate. Does not promote a branch or publish.
"""
import hashlib
import json
import pathlib
import re
import sys
import zipfile

archive=pathlib.Path(sys.argv[1])
expected=sys.argv[2].lower()
assert re.fullmatch("[0-9a-f]{64}",expected),"Expected SHA-256 required"
def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()
assert digest(archive)==expected,"Artifact archive digest mismatch"
out=pathlib.Path("assets/art/v011/candidates")
out.mkdir(parents=True,exist_ok=True)
names={f"{kind}_lod{lod}.glb" for kind in ("pine","broadleaf","rock") for lod in range(3)}
names.add("ground_variation.png")
reports={"model-report.json","crown-report.json","sources.json"}
with zipfile.ZipFile(archive) as z:
    selected={}
    for info in z.infolist():
        if info.is_dir():
            continue
        basename=pathlib.PurePosixPath(info.filename).name
        if basename in names|reports:
            if basename in selected:
                raise ValueError("Ambiguous artifact member: "+basename)
            selected[basename]=info
    if set(selected)!=names|reports:
        raise ValueError("Missing required reviewed artifact files: "+str((names|reports)-set(selected)))
    model_report=json.loads(z.read(selected["model-report.json"]))
    crown_report=json.loads(z.read(selected["crown-report.json"]))
    source_report=json.loads(z.read(selected["sources.json"]))
    expected_models={row["file"]:row["sha256"] for row in model_report}
    for row in crown_report:
        expected_models[f'{row["kind"]}_lod{row["lod"]}.glb']=row["sha256"]
    if set(expected_models)!=names-{"ground_variation.png"}:
        raise ValueError("Unexpected model report inventory")
    if len(crown_report)!=6:
        raise ValueError("Missing crown models")
    manifest={"artifact_sha256":expected,"files":{}}
    for name in sorted(names|reports):
        data=z.read(selected[name])
        sha=hashlib.sha256(data).hexdigest()
        if name.endswith(".glb"):
            if data[:4]!=b"glTF" or sha!=expected_models[name]:
                raise ValueError("GLB format/hash mismatch: "+name)
        elif name.endswith(".png") and data[:8]!=b"\x89PNG\r\n\x1a\n":
            raise ValueError("PNG header mismatch")
        (out/name).write_bytes(data)
        manifest["files"][name]={"sha256":sha,"bytes":len(data)}
    (out/"validated-assets.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n")
print("V011_FROZEN_ARTIFACT",expected,"files",len(manifest["files"]))
