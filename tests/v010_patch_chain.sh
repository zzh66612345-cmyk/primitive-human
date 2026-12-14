#!/usr/bin/env bash
set -euo pipefail
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
umask 077
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$fixture/local-test.pem" 2>/dev/null
openssl pkey -in "$fixture/local-test.pem" -pubout -out "$fixture/public.pem"
python3 - "$fixture" <<'PY'
from pathlib import Path
import json
import sys
import zipfile
root = Path(sys.argv[1])
for name, version, resources in (
    ("one", "V0.10.1", {"assets/probe-old.txt": "retained"}),
    ("two", "V0.10.2", {"assets/probe-new.txt": "changed"}),
    ("both", "V0.10.2", {"assets/probe-old.txt": "retained", "assets/probe-new.txt": "changed", "assets/padding.txt": "padding" * 1024}),
):
    with zipfile.ZipFile(root/f"{name}.zip", "w") as output:
        output.writestr("updates/content.json", json.dumps({"format":1, "base":"V0.10", "version":version}))
        for path, text in resources.items():
            output.writestr(path, text)
PY
for name in one two both; do
  godot --headless --script scripts/update/pack_delta.gd -- "$fixture/$name.zip" "$fixture/$name.pck"
done
printf 'bad patch' > "$fixture/corrupt.pck"
python3 scripts/update/manifest.py payload V0.10.1 10 pck V0.10 https://example.invalid/one.pck "$fixture/one.pck" "$fixture/payload1"
python3 scripts/update/manifest.py payload V0.10.2 10 pck V0.10 https://example.invalid/two.pck "$fixture/two.pck" "$fixture/step"
python3 scripts/update/manifest.py payload V0.10.2 10 pck V0.10 https://example.invalid/both.pck "$fixture/both.pck" "$fixture/full"
jq -cs '{format:1,updates:(.[1].updates + [.[0].updates[0] + {from:"V0.10.1"}])}' "$fixture/step" "$fixture/full" > "$fixture/payload2"
for number in 1 2; do
  openssl dgst -sha256 -sign "$fixture/local-test.pem" -out "$fixture/feed$number.sig" "$fixture/payload$number"
  python3 scripts/update/manifest.py wrap "$fixture/payload$number" "$fixture/feed$number.sig" "$fixture/feed$number.json"
done
for mode in apply rollback; do
  mkdir -p "$fixture/data-$mode"
  XDG_DATA_HOME="$fixture/data-$mode" godot --headless --script res://tests/v010_patch_chain.gd -- "$fixture" "$mode"
done
