"""Create cumulative and step overlays without repackaging unchanged models/audio."""
import json, pathlib, sys, zipfile
from delta import files, digest

base,target,prior_path,cumulative,step,index=map(pathlib.Path,sys.argv[1:])
previous=json.loads(prior_path.read_text())
assert previous["base"]=="V0.12" and previous["version"]=="V0.12.2"
old_prefixes=("src/map/shaders/ground.gdshader","src/map/shaders/water.gdshader","src/map/terrain_mesh.")
new_prefixes=("src/map/nature_meshes.","src/map/source_art.","src/map/world_data.","src/map/flora_instances.","src/map/map_catalog.",".godot/imported/valley.png-")
preview_prefix="assets/terrain/v09/previews/valley.png"
def selected(p):
    return p=="updates/content.json" or p.startswith(old_prefixes+new_prefixes+(preview_prefix,))
with zipfile.ZipFile(base) as a, zipfile.ZipFile(target) as b:
    old,new=files(a,True),files(b,False)
    assert json.loads(a.read(old["updates/content.json"]))=={"version":"V0.12","base":"V0.12","format":1}
    assert json.loads(b.read(new["updates/content.json"]))=={"version":"V0.12.3","base":"V0.12","format":1}
    base_inventory={p:digest(a,i).hex() for p,i in old.items()}
    prior=previous["files"]
    assert set(prior)==set(base_inventory), "Unexpected prior resource inventory"
    assert all(prior[p]==base_inventory[p] for p in prior if not (p=="updates/content.json" or p.startswith(old_prefixes+new_prefixes+(preview_prefix,)))), "Unexpected prior changed files"
    assert not any(selected(p) and p not in new for p in old)
    desired={p:digest(b,i).hex() for p,i in new.items() if selected(p)}
    effective=dict(base_inventory)
    effective.update(desired)
    full=sorted(p for p in desired if base_inventory.get(p)!=desired[p])
    diff=sorted(p for p in desired if prior.get(p)!=desired[p])
    assert all(any(p.startswith(prefix) for p in full) for prefix in old_prefixes+new_prefixes)
    step_prefixes=("src/map/nature_meshes.","src/map/source_art.")
    assert all(any(p.startswith(prefix) for p in diff) for prefix in step_prefixes)
    assert all(p=="updates/content.json" or p.startswith(step_prefixes) for p in diff),diff
    for output,paths in ((cumulative,full),(step,diff)):
        with zipfile.ZipFile(output,"w",compression=zipfile.ZIP_DEFLATED) as archive:
            for p in paths: archive.writestr(p,b.read(new[p]))
    index.write_text(json.dumps({"base":"V0.12","version":"V0.12.3","files":effective},separators=(",",":")))
    print(json.dumps({"cumulative":full,"step":diff,"base_bytes":base.stat().st_size},indent=2))
