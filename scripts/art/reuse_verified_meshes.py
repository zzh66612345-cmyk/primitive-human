#!/usr/bin/env python3
"""Reuse exact already generated GLB meshes from the known prior run.
Never treat a failed run as approved art; only reuse its verified intermediate mesh files.
"""
import hashlib
import json
import pathlib
import sys
import zipfile
archive=pathlib.Path(sys.argv[1])
source=pathlib.Path(sys.argv[2])
out=pathlib.Path(sys.argv[3])
expected="a63e053e40a2c7d9140264d4faf267210300ebe691b3f19d63f6323fb6501f6e"
with archive.open("rb") as fp:
    assert hashlib.file_digest(fp,"sha256").hexdigest()==expected,"Intermediate artifact digest mismatch"
out.mkdir(parents=True,exist_ok=True)
required={f"{kind}_lod{lod}.glb" for kind in ("pine","broadleaf","rock") for lod in range(3)}
with zipfile.ZipFile(archive) as z:
    wanted=required|{"model-report.json","sources.json"}
    entries={}
    for info in z.infolist():
        name=pathlib.PurePosixPath(info.filename).name
        if not info.is_dir() and name in wanted:
            assert name not in entries,"Ambiguous archive member "+name
            entries[name]=info
    assert set(entries)==wanted,"Incomplete intermediate archive"
    old_sources=json.loads(z.read(entries["sources.json"]))
    current_sources=json.loads((source/"sources.json").read_text())
    assert old_sources==current_sources,"Source assets changed; regenerate instead"
    report=json.loads(z.read(entries["model-report.json"]))
    expected_models={row["file"]:row for row in report}
    assert set(expected_models)==required and len(report)==9,"Unexpected mesh report"
    for name in sorted(required):
        row=expected_models[name]
        data=z.read(entries[name])
        assert data[:4]==b"glTF" and hashlib.sha256(data).hexdigest()==row["sha256"],"GLB verification failed "+name
        assert 12<=row["triangles"]<=row["budget"]*1.15,"Mesh budget failed "+name
        (out/name).write_bytes(data)
    for name in ("model-report.json","sources.json"):
        (out/name).write_bytes(z.read(entries[name]))
print("V011_REUSED_VERIFIED_INTERMEDIATE_MESHES",len(required))
