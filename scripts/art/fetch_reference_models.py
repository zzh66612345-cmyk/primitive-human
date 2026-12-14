#!/usr/bin/env python3
"""Download named CC0 source assets for offline authoring, not in-game fetching.
Poly Haven API credit and source hashes are recorded. Never ship original high-poly scenes.
"""
import hashlib
import json
import pathlib
import sys
import urllib.parse
import urllib.request

ASSETS = {"pine": "pine_sapling_small", "broadleaf": "tree_small_02", "rock": "rock_moss_set_01"}
AGENT = "PrimitiveHuman-ArtPipeline/0.11 (github.com/zzh66612345-cmyk/primitive-human)"
root = pathlib.Path(sys.argv[1]).resolve()
root.mkdir(parents=True, exist_ok=True)
def request(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT}), timeout=120)
def download(info, target):
    url = info["url"]
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != "https" or not (parsed.hostname or "").endswith((".polyhaven.org", ".polyhaven.com")):
        raise ValueError("Unexpected asset host: " + url)
    target.parent.mkdir(parents=True, exist_ok=True)
    sha = hashlib.sha256()
    md5 = hashlib.md5()
    size = 0
    with request(url) as src, target.open("wb") as out:
        for block in iter(lambda: src.read(1024 * 1024), b""):
            size += len(block)
            if size > int(info["size"]):
                raise RuntimeError("Asset exceeded declared size")
            sha.update(block)
            md5.update(block)
            out.write(block)
    if size != int(info["size"]) or md5.hexdigest() != info["md5"].lower():
        raise RuntimeError("Source verification failed: " + str(target))
    return {"file":str(target.relative_to(root)), "url":url, "bytes":size, "sha256":sha.hexdigest()}
records = []
for kind, asset in ASSETS.items():
    with request("https://api.polyhaven.com/files/" + asset) as response:
        metadata = json.load(response)
    info = metadata["gltf"]["1k"]["gltf"]
    folder = root / kind
    filename = pathlib.PurePosixPath(urllib.parse.urlsplit(info["url"]).path).name
    files = [download(info, folder / filename)]
    for path, dep in info.get("include", {}).items():
        dest = (folder / path).resolve()
        if not dest.is_relative_to(folder):
            raise ValueError("Unsafe dependency path")
        files.append(download(dep, dest))
    records.append({"kind":kind,"asset":asset,"source":"https://polyhaven.com/a/"+asset,
                    "credit":"Poly Haven","license":"CC0","gltf":str((folder/filename).relative_to(root)),"files":files})
(root / "sources.json").write_text(json.dumps(records, indent=2)+"\n")
print("VERIFIED_CC0_SOURCE_ASSETS", len(records))
