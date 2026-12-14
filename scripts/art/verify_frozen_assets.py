#!/usr/bin/env python3
"""Verify exact reviewed asset bytes before Android import/export."""
import hashlib
import json
from pathlib import Path

root=Path("assets/art/v011/candidates")
manifest=json.loads((root/"validated-assets.json").read_text())
required={f"{kind}_lod{lod}.glb" for kind in ("pine","broadleaf","rock") for lod in range(3)}
required.update({"ground_variation.png","model-report.json","crown-report.json","sources.json"})
assert set(manifest["files"])==required,"Reviewed resource inventory differs"
for name,entry in manifest["files"].items():
    data=(root/name).read_bytes()
    assert len(data)==entry["bytes"],"Size mismatch "+name
    assert hashlib.sha256(data).hexdigest()==entry["sha256"],"SHA mismatch "+name
print("V011_ASSET_LOCK_VERIFIED",manifest["artifact_sha256"],len(required))
