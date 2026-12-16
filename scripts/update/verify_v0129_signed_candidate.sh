#!/usr/bin/env bash
set -euo pipefail

work=${RUNNER_TEMP:?}
evidence="$work/v0129-return-evidence"
repository=zzh66612345-cmyk/primitive-human
url="https://github.com/$repository/releases/download/V0.12.9"
umask 077
signing=$(mktemp -d "$work/forest-signing.XXXXXX")
trap 'rm -rf -- "$signing"' EXIT
python3 scripts/update/manifest.py payload V0.12.9 12 pck V0.12 "$url/resources.pck" "$work/resources.pck" "$signing/full.json"
python3 scripts/update/manifest.py payload V0.12.9 12 pck V0.12 "$url/resources-from-V0.12.8.pck" "$work/incremental.pck" "$signing/step.json"
index_hash=$(sha256sum "$work/resource-index.json" | cut -d' ' -f1)
jq -cer '.updates[]|select(.kind=="apk" and .version=="V0.12")' "$work/prior-payload" > "$signing/apk.json"
jq -cs --arg inventory "$index_hash" '{format:1,updates:[(.[0].updates[0]+{index_sha256:$inventory}),.[2],(.[1].updates[0]+{from:"V0.12.8"})]}' \
  "$signing/full.json" "$signing/step.json" "$signing/apk.json" > "$signing/payload.json"
printf '%s' "${ANDROID_KEYSTORE_BASE64:?}" | base64 --decode > "$signing/key.p12"
unset ANDROID_KEYSTORE_BASE64
java scripts/update/ManifestSignature.java "$signing/key.p12" "$signing/payload.json" "$signing/payload.sig"
openssl dgst -sha256 -verify updates/public-key.pem -signature "$signing/payload.sig" "$signing/payload.json"
python3 scripts/update/manifest.py wrap "$signing/payload.json" "$signing/payload.sig" "$work/candidate-update.json"
python3 scripts/update/apk_test_pack.py "$work/base.apk" "$work/signed-base-test.zip" tests/v0129_return_menu_update.gd
cd "$work"
for variant in base step corrupt; do
  XDG_DATA_HOME="$work/signed-forest-$variant" timeout 150 godot --headless --main-pack "$work/signed-base-test.zip" --script res://v081_release_mount.gd -- "$work" "$variant" 2>&1 | tee "$evidence/signed-$variant.log"
  grep -Fx "V0129_SIGNED_STARTUP passed $variant" "$evidence/signed-$variant.log"
  if grep -Ei 'SCRIPT ERROR|SHADER ERROR|^FAIL ' "$evidence/signed-$variant.log"; then exit 1; fi
done
