#!/usr/bin/env bash
set -euo pipefail
repo=${GITHUB_REPOSITORY:?}
api="repos/$repo"
kind=${UPDATE_KIND:?}
version=${VERSION:?}
tag=${RELEASE_TAG:-$version}
base_url="https://github.com/$repo/releases/download"
gh api "$api" --jq 'select(.private == false) | .full_name' | grep -Fqx "$repo"

umask 077
work=$(mktemp -d "${RUNNER_TEMP:?}/update-channel.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
cert_key=updates/public-key.pem
# Query concrete JSON pages; do not stream a possibly empty pagination response.
echo "Looking up release $tag"
released=""
page=1
while :; do
  listing=$(gh api "$api/releases?per_page=100&page=$page")
  jq -e 'type=="array"' <<< "$listing" >/dev/null
  released=$(jq -c --arg version "$tag" 'map(select(.tag_name==$version)) | if length>1 then error("duplicate release") else first // empty end' <<< "$listing")
  if [[ -n "$released" ]] || [[ "$(jq 'length' <<< "$listing")" -lt 100 ]]; then break; fi
  page=$((page+1))
done
if [[ -z "$released" ]]; then
  [[ "$kind" == pck ]]
  echo "Creating draft release $tag"
  gh api --method POST "$api/releases" -f "tag_name=$tag" -f "target_commitish=$SOURCE_COMMIT" \
    -f "name=$TITLE" -F draft=true -F generate_release_notes=true > "$work/created.json"
  if [[ -s "$work/created.json" ]] && jq -e --arg tag "$tag" '.tag_name==$tag and .draft==true and (.id|type)=="number"' "$work/created.json" >/dev/null; then
    released=$(cat "$work/created.json")
  else
    released=$(gh api "$api/releases/tags/$tag")
  fi
fi
release_id=$(jq -er '.id | numbers' <<< "$released")
echo "Release record verified: $release_id"
jq -e --arg tag "$tag" '.tag_name==$tag' <<< "$released" >/dev/null
draft=$(jq -r '.draft' <<< "$released")

if [[ "$kind" != pck ]]; then
  apk_asset=$(jq -er --arg name "$APK_NAME" '
    [.assets[] | select(.state == "uploaded" and (.name == $name or .label == $name))]
    | if length == 1 then (.[0].name | @uri) else error("找不到 APK") end' <<< "$released")
  apk_url="$base_url/$tag/$apk_asset"
  python3 scripts/update/manifest.py payload "$version" "$VERSION_CODE" apk "$BASE_VERSION" \
    "$apk_url" "$RUNNER_TEMP/downloaded.apk" "$work/apk.json"
else
  echo "Verifying base APK feed"
  base_feed="$BASE_APK_RELEASE"
  # Keep the main V0.2.x feed readable by the original V0.2.1 updater.
  if [[ "$base_feed" == V0.2.1-r2 ]]; then base_feed=V0.2.1; fi
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --max-time 60 \
    "$base_url/$base_feed/update.json" -o "$work/base.json"
  python3 scripts/update/manifest.py unwrap "$work/base.json" "$work/base-payload.json" "$work/base.sig"
  openssl dgst -sha256 -verify "$cert_key" -signature "$work/base.sig" "$work/base-payload.json"
  jq -ce --arg version "$base_feed" '
    {format:1,updates:[.updates[] | select(.kind == "apk" and .version == $version)]}
    | select(.updates | length == 1)' "$work/base-payload.json" > "$work/apk.json"
fi

names=()
if [[ "$kind" != apk ]]; then
  cp "$RUNNER_TEMP/resources.pck" "$work/resources.pck"
  python3 scripts/update/manifest.py payload "$version" "$RESOURCE_VERSION_CODE" pck "$BASE_VERSION" \
    "$base_url/$tag/resources.pck" "$work/resources.pck" "$work/pck.json"
  if [[ -s "$RUNNER_TEMP/resource-index.json" ]]; then
    cp "$RUNNER_TEMP/resource-index.json" "$work/resource-index.json"
    inventory_hash=$(sha256sum "$work/resource-index.json" | cut -d' ' -f1)
    jq -c --arg sha "$inventory_hash" '.updates[0].index_sha256 = $sha' "$work/pck.json" > "$work/pck-index.json"
    mv "$work/pck-index.json" "$work/pck.json"
    names+=(resource-index.json)
  fi
  entries=("$work/pck.json" "$work/apk.json")
  if [[ -s "$RUNNER_TEMP/incremental.pck" && -s "$RUNNER_TEMP/incremental-from.txt" ]]; then
    from=$(cat "$RUNNER_TEMP/incremental-from.txt")
    patch="resources-from-$from.pck"
    cp "$RUNNER_TEMP/incremental.pck" "$work/$patch"
    python3 scripts/update/manifest.py payload "$version" "$RESOURCE_VERSION_CODE" pck "$BASE_VERSION" \
      "$base_url/$tag/$patch" "$work/$patch" "$work/step.json"
    jq -c --arg from "$from" '.updates[0].from = $from' "$work/step.json" > "$work/step-from.json"
    entries+=("$work/step-from.json")
    names+=("$patch")
  fi
  if [[ -d "$RUNNER_TEMP/incremental-extra" ]]; then
    shopt -s nullglob
    for extra in "$RUNNER_TEMP/incremental-extra/"resources-from-V*.pck; do
      patch=$(basename "$extra")
      from=${patch#resources-from-}; from=${from%.pck}
      [[ "$from" =~ ^V[0-9]+\.[0-9]+\.[0-9]+$ && "$from" != "${version}" ]]
      [[ ! -e "$work/$patch" ]] || { echo "Duplicate extra predecessor" >&2; exit 1; }
      cp "$extra" "$work/$patch"
      python3 scripts/update/manifest.py payload "$version" "$RESOURCE_VERSION_CODE" pck "$BASE_VERSION" \
        "$base_url/$tag/$patch" "$work/$patch" "$work/extra-$from.json"
      jq -c --arg from "$from" '.updates[0].from = $from' "$work/extra-$from.json" > "$work/extra-from-$from.json"
      entries+=("$work/extra-from-$from.json")
      names+=("$patch")
    done
    shopt -u nullglob
  fi
  jq -cs '{format:1,updates:map(.updates)|add}' "${entries[@]}" > "$work/payload.json"
  names+=(resources.pck)
else
  cp "$work/apk.json" "$work/payload.json"
fi

printf '%s' "${ANDROID_KEYSTORE_BASE64:?}" | base64 --decode > "$work/release.p12"
unset ANDROID_KEYSTORE_BASE64
sign_feed() {
  local payload=$1 output=$2
  java scripts/update/ManifestSignature.java "$work/release.p12" "$payload" "$work/payload.sig"
  openssl dgst -sha256 -verify "$cert_key" -signature "$work/payload.sig" "$payload"
  python3 scripts/update/manifest.py wrap "$payload" "$work/payload.sig" "$output"
}
if [[ "$kind" == hybrid ]]; then
  sign_feed "$work/pck.json" "$work/legacy-v0.2.json"
  names+=(legacy-v0.2.json)
fi
echo "Signing update manifest"
sign_feed "$work/payload.json" "$work/update.json"
names+=(update.json)

for name in "${names[@]}"; do
  echo "Staging and checking $name"
  existing=$(gh api "$api/releases/$release_id/assets" |
    jq -r --arg name "$name" '.[] | select(.state == "uploaded" and .name == $name) | .id')
  if [[ -z "$existing" ]]; then
    response=$(curl --fail-with-body --silent --show-error --max-time 300 \
      --config <(printf 'header = "Authorization: Bearer %s"\n' "$GH_TOKEN") \
      --header 'Content-Type: application/octet-stream' --data-binary "@$work/$name" \
      "https://uploads.github.com/repos/$repo/releases/$release_id/assets?name=$name")
    existing=$(jq -er '.id | numbers' <<< "$response")
  fi
  gh api -H 'Accept: application/octet-stream' "$api/releases/assets/$existing" > "$work/remote-$name"
  cmp "$work/$name" "$work/remote-$name"
done
if [[ "$draft" == true ]]; then
  gh api --method PATCH "$api/releases/$release_id" -F draft=false -f make_latest=true --jq .html_url
fi
public_download() {
  curl --fail --silent --show-error --location --retry 3 --retry-all-errors \
    --proto '=https' --proto-redir '=https' --max-time 120 "$@"
}
for name in "${names[@]}"; do
  public_download "$base_url/$tag/$name" -o "$work/public-$name"
  cmp "$work/$name" "$work/public-$name"
done
if [[ "$tag" != V0.2.1-r2 ]]; then
  public_download "https://github.com/$repo/releases/latest/download/update.json" -o "$work/latest.json"
  cmp "$work/update.json" "$work/latest.json"
fi
while IFS= read -r download_url; do
  partial_status=$(public_download --range 0-31 -o "$work/partial" -w '%{http_code}' "$download_url")
  [[ "$partial_status" == 206 && "$(wc -c < "$work/partial")" == 32 ]]
done < <(jq -r 'if any(.updates[];.kind=="pck") then .updates[]|select(.kind=="pck")|.url else .updates[0].url end' "$work/payload.json")
echo "公开 HTTPS 渠道验证通过，支持分段下载。"
