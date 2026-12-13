import base64
import hashlib
import json
import re
import sys
from pathlib import Path


def encode(data):
    return base64.b64encode(data).decode("ascii")


def canonical(data):
    return json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode("utf-8")


def notes_for(version):
    changelog = Path("CHANGELOG.md").read_text()
    match = re.search(rf"(?m)^## {re.escape(version)}(?:\s+·[^\n]+)?\n", changelog)
    if match:
        return changelog[match.end():].split("\n## ", 1)[0].strip()[:4_000]
    return f"原始人 {version} 资源更新。"


def write_payload(args):
    version, code, kind, base, url, artifact, fallback, output = args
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
    entries = [record]
    if kind == "pck":
        old = json.loads(Path(fallback).read_bytes())
        matches = [
            item for item in old["updates"]
            if item["kind"] == "apk" and item["version"] == base
        ]
        if len(matches) != 1:
            raise ValueError("缺少对应基础版本的 APK 信息")
        entries.extend(matches)
    Path(output).write_bytes(canonical({"format": 1, "updates": entries}))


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
