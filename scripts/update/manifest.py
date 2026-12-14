import base64
import hashlib
import json
import os
import re
import sys
from pathlib import Path


def encode(data):
    return base64.b64encode(data).decode("ascii")


def canonical(data):
    return json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode("utf-8")


def notes_for(version):
    changelog = Path("CHANGELOG.md").read_text()
    heading = version
    if os.environ.get("RELEASE_TAG") == "V0.2.1-r2":
        heading += " 修订版"
    match = re.search(rf"(?m)^## {re.escape(heading)}(?:[ \t]+·[^\n]+)?\n", changelog)
    if match:
        return changelog[match.end():].split("\n## ", 1)[0].strip()[:4_000]
    return f"原始人 {version} 资源更新。"


def write_payload(args):
    version, code, kind, base, url, artifact, output = args
    file = Path(artifact)
    with file.open("rb") as contents:
        digest = hashlib.file_digest(contents, "sha256").hexdigest()
    record = {
        "kind": kind,
        "version": version,
        "version_code": int(code),
        "base": base if kind == "pck" else "",
        "minimum": base if kind == "pck" else "V0.2",
        "package": "com.zzh66612345.primitivehuman",
        "url": url,
        "size": file.stat().st_size,
        "sha256": digest,
        "notes": notes_for(version),
    }
    Path(output).write_bytes(canonical({"format": 1, "updates": [record]}))


def unwrap(filename, payload, signature):
    document = json.loads(Path(filename).read_bytes())
    Path(payload).write_bytes(base64.b64decode(document["payload"], validate=True))
    Path(signature).write_bytes(base64.b64decode(document["signature"], validate=True))


def wrap(payload, signature, filename):
    document = {
        "payload": encode(Path(payload).read_bytes()),
        "signature": encode(Path(signature).read_bytes()),
    }
    Path(filename).write_bytes(canonical(document))


commands = {"payload": write_payload, "wrap": lambda args: wrap(*args), "unwrap": lambda args: unwrap(*args)}
commands[sys.argv[1]](sys.argv[2:])
