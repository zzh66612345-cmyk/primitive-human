#!/usr/bin/env bash
# Run from the repository root. The output is a disposable asset test, never a release.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export XDG_DATA_HOME="$work/data"
for path in V0.12/V0.12.apk V0.12.8/{update.json,resource-index.json,resources.pck}; do
  target="$work/${path#*/}"
  if [[ -n "${STUDY_CACHE:-}" ]]; then
    cp "$STUDY_CACHE/${path#*/}" "$target"
  else
    curl -fsSL --retry 3 --proto '=https' --proto-redir '=https' "https://github.com/zzh66612345-cmyk/primitive-human/releases/download/$path" -o "$target"
  fi
done
python3 scripts/update/manifest.py unwrap "$work/update.json" "$work/payload" "$work/sig"
openssl dgst -sha256 -verify updates/public-key.pem -signature "$work/sig" "$work/payload"
python3 - "$work" <<'PY'
import hashlib,json,sys,zipfile
from pathlib import Path
w=Path(sys.argv[1])
updates=json.loads((w/'payload').read_bytes())['updates']
apk,=[x for x in updates if x['kind']=='apk' and x['version']=='V0.12']
prior,=[x for x in updates if x['version']=='V0.12.8' and not x.get('from')]
for path,sha in [('V0.12.apk',apk['sha256']),('resources.pck',prior['sha256']),('resource-index.json',prior['index_sha256'])]:
    with (w/path).open('rb') as f:
        assert hashlib.file_digest(f,'sha256').hexdigest()==sha,path
old=json.loads((w/'resource-index.json').read_bytes())['files']
with zipfile.ZipFile(w/'study.zip','w') as z:
    z.writestr('updates/content.json',json.dumps(dict(format=1,base='V0.12',version='V0.12.9')))
    for key in ['male','female','boar']:
        path=Path('assets/studies/v0129')/(key+'.glb')
        sha=hashlib.sha256(path.read_bytes()).hexdigest()
        assert str(path) not in old and sha not in old.values()
        print('INPUT',key,sha)
        z.write(path)
PY
godot --headless --script scripts/update/pack_delta.gd -- "$work/study.zip" "$work/study.pck"
python3 scripts/update/apk_test_pack.py "$work/V0.12.apk" "$work/base.zip" tests/v0129_study_mount.gd
cd "$work"
godot --headless --main-pack "$work/base.zip" --script res://v081_release_mount.gd -- "$work/resources.pck" "$work/study.pck" | tee "$work/mount.log"
grep -q 'PASS study-only PCK' "$work/mount.log"
for key in male female boar; do
  grep -Fx "GLB $key $(sha256sum "$OLDPWD/assets/studies/v0129/$key.glb" | cut -d ' ' -f 1)" "$work/mount.log"
done
stat -c 'STUDY_PCK %s' "$work/study.pck"
