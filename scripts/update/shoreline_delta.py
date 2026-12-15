"""Build a narrowly scoped overlay from the exact published APK and Android export."""
import hashlib, json, pathlib, sys, zipfile
from delta import files, digest

base, target, output, index = map(pathlib.Path, sys.argv[1:])
prefixes = ("src/map/shaders/ground.gdshader", "src/map/shaders/water.gdshader", "src/map/terrain_mesh.")
def selected(p):
    return p == "updates/content.json" or p.startswith(prefixes)
with zipfile.ZipFile(base) as a, zipfile.ZipFile(target) as b:
    old, new = files(a, True), files(b, False)
    assert json.loads(a.read(old["updates/content.json"])) == {"version":"V0.12","base":"V0.12","format":1}
    assert json.loads(b.read(new["updates/content.json"])) == {"version":"V0.12.1","base":"V0.12","format":1}
    assert not any(selected(p) and p not in new for p in old), "Deleted shoreline resource"
    changed = sorted(p for p in new if selected(p) and (p not in old or digest(a,old[p]) != digest(b,new[p])))
    assert "updates/content.json" in changed
    assert all(any(p.startswith(prefix) for p in changed) for prefix in prefixes), changed
    with zipfile.ZipFile(output,"w",compression=zipfile.ZIP_DEFLATED) as patch:
        for p in changed:
            patch.writestr(p,b.read(new[p]))
    inventory = {p: digest(a, info).hex() for p, info in old.items()}
    inventory.update({p: digest(b,new[p]).hex() for p in changed})
    index.write_text(json.dumps({"base":"V0.12","version":"V0.12.1","files":inventory},separators=(",",":")),encoding="utf-8")
    print(json.dumps({"changed":changed,"base_apk_bytes":base.stat().st_size,"delta_zip_bytes":output.stat().st_size},indent=2))
