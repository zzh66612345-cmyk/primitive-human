#!/usr/bin/env bash
set -euo pipefail

work=${RUNNER_TEMP:?}
evidence="$work/v0125-evidence"
mkdir -p "$evidence"
repo=zzh66612345-cmyk/primitive-human
base_url="https://github.com/$repo/releases/download"
fetch() {
  curl -fsSL --retry 3 --proto '=https' --proto-redir '=https' "$1" -o "$2"
}
if [[ ! -s "$work/base.apk" ]]; then
  fetch "$base_url/V0.12/V0.12.apk" "$work/base.apk"
fi
export ANDROID_SIGNING_CERT_SHA256=90f33b2422246322aff9c00e444064b098d6065935690afec210ae65968e400e
bash scripts/android/verify-apk.sh "$work/base.apk" V0.12 14 | tee "$evidence/base-apk.log"
for name in update.json resource-index.json resources.pck; do
  fetch "$base_url/V0.12.4/$name" "$work/prior-$name"
done
python3 scripts/update/manifest.py unwrap "$work/prior-update.json" "$work/prior-payload" "$work/prior-sig"
openssl dgst -sha256 -verify updates/public-key.pem -signature "$work/prior-sig" "$work/prior-payload"
apk_hash=$(jq -er '.updates[]|select(.kind=="apk" and .version=="V0.12")|.sha256' "$work/prior-payload")
printf '%s  %s\n' "$apk_hash" "$work/base.apk" | sha256sum -c
jq -cer '.updates[]|select(.kind=="pck" and .version=="V0.12.4" and .base=="V0.12" and (.from//"")=="")' "$work/prior-payload" > "$work/prior-record"
printf '%s  %s\n' "$(jq -er .sha256 "$work/prior-record")" "$work/prior-resources.pck" | sha256sum -c
printf '%s  %s\n' "$(jq -er .index_sha256 "$work/prior-record")" "$work/prior-resource-index.json" | sha256sum -c
[[ "$(stat -c %s "$work/prior-resources.pck")" == "$(jq -er .size "$work/prior-record")" ]]

[[ "$(git rev-parse 'V0.12.4^{commit}')" == 416722d2de04d9c079215ae1cb83efa079c84908 ]]
git diff --quiet V0.12.4 -- project.godot export_presets.cfg android_bridge src/update updates/public-key.pem
[[ "$(git diff --name-only V0.12.4 -- src/ui)" == "src/ui/map_selection.gd" ]]
godot --headless --export-pack Android "$work/target.zip"
python3 scripts/update/valley_delta.py "$work/base.apk" "$work/target.zip" "$work/prior-resources.pck" \
  "$work/prior-resource-index.json" "$work/changed.zip" "$work/incremental.zip" "$work/resource-index.json" | tee "$evidence/changed.json"
godot --headless --script scripts/update/pack_delta.gd -- "$work/changed.zip" "$work/resources.pck"
godot --headless --script scripts/update/pack_delta.gd -- "$work/incremental.zip" "$work/incremental.pck"
printf '%s\n' V0.12.4 > "$work/incremental-from.txt"
test "$(stat -c %s "$work/incremental.pck")" -lt "$(stat -c %s "$work/resources.pck")"
test "$(stat -c %s "$work/resources.pck")" -lt "$(stat -c %s "$work/base.apk")"
python3 scripts/update/apk_test_pack.py "$work/base.apk" "$work/base-test.zip" tests/v0125_valley_mount.gd
cd "$work"
for mode in cumulative step; do
  mkdir -p "$work/forest-test-$mode"
  args=("$work/resources.pck" V0.12 V0.12.5)
  if [[ "$mode" == step ]]; then args=("$work/prior-resources.pck" V0.12 V0.12.5 "$work/incremental.pck"); fi
  XDG_DATA_HOME="$work/forest-test-$mode" timeout 150 godot --headless --main-pack "$work/base-test.zip" --script res://v081_release_mount.gd -- "${args[@]}" 2>&1 | tee "$evidence/mount-$mode.log"
  grep -F 'PASS V0.12.5 published APK patch mount and menu' "$evidence/mount-$mode.log"
  if grep -Ei 'SCRIPT ERROR|SHADER ERROR|^FAIL ' "$evidence/mount-$mode.log"; then exit 1; fi
done
stat -c '%n %s bytes' "$work/base.apk" "$work/resources.pck" "$work/incremental.pck" | tee "$evidence/sizes.txt"
