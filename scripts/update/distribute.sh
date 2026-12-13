#!/usr/bin/env bash
set -euo pipefail
public_repo=zzh66612345-cmyk/primitive-human-updates
kind=${UPDATE_KIND:?}
version=${VERSION:?}

if [[ -z "${UPDATE_DISTRIBUTION_TOKEN:-}" ]]; then
  if [[ "$kind" == apk ]]; then
    echo "::warning::私有仓库 APK 已发布。配置 UPDATE_DISTRIBUTION_TOKEN 后可重跑以发布应用内更新。"
    exit 0
  fi
  echo "::error::PCK 发布需要 UPDATE_DISTRIBUTION_TOKEN。"
  exit 1
fi

export GH_TOKEN="$UPDATE_DISTRIBUTION_TOKEN"
unset UPDATE_DISTRIBUTION_TOKEN
gh api "repos/$public_repo" --jq 'select(.private == false) | .full_name' | grep -Fqx "$public_repo"

umask 077
work=$(mktemp -d "${RUNNER_TEMP:?}/update-channel.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
cert_key=updates/public-key.pem
fallback="$work/fallback.json"
if [[ "$kind" == pck ]]; then
  artifact="$RUNNER_TEMP/resources.pck"
  asset=resources.pck
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --max-time 60 \
    "https://github.com/$public_repo/releases/download/$BASE_VERSION/update.json" -o "$work/base.json"
  python3 scripts/update/manifest.py unwrap "$work/base.json" "$fallback" "$work/base.sig"
  openssl dgst -sha256 -verify "$cert_key" -signature "$work/base.sig" "$fallback"
else
  asset=primitive-human.apk
  # Mirror the verified private Release bytes, including when rerunning to configure distribution.
  artifact="$RUNNER_TEMP/downloaded.apk"
fi

cp "$artifact" "$work/$asset"
python3 scripts/update/manifest.py payload "$version" "$VERSION_CODE" "$kind" "$BASE_VERSION" \
  "https://github.com/$public_repo/releases/download/$version/$asset" "$work/$asset" "$fallback" "$work/payload.json"
printf '%s' "${ANDROID_KEYSTORE_BASE64:?}" | base64 --decode > "$work/release.p12"
unset ANDROID_KEYSTORE_BASE64
java scripts/update/ManifestSignature.java "$work/release.p12" "$work/payload.json" "$work/payload.sig"
openssl dgst -sha256 -verify "$cert_key" -signature "$work/payload.sig" "$work/payload.json"
python3 scripts/update/manifest.py wrap "$work/payload.json" "$work/payload.sig" "$work/update.json"

# Do not roll back the public feed if an older workflow is retried.
latest=$(gh api "repos/$public_repo/releases" --jq '.[] | select(.draft | not) | .tag_name')
while IFS= read -r tag; do
  if [[ "$tag" =~ ^V[0-9]+\.[0-9]+(\.[0-9]+)?$ && "$tag" != "$version" ]]; then
    highest=$(printf '%s\n' "$tag" "$version" | sort -V | tail -1)
    [[ "$highest" == "$version" ]] || { echo "::error::公开更新渠道已有更高版本 $tag。"; exit 1; }
  fi
done <<< "$latest"

releases=$(gh api --paginate "repos/$public_repo/releases?per_page=100")
release=$(jq -sc --arg version "$version" 'add | map(select(.tag_name == $version)) | first // empty' <<< "$releases")
if [[ -z "$release" ]]; then
  notes=$(jq -r '.updates[0].notes' "$work/payload.json")
  release=$(gh api --method POST "repos/$public_repo/releases" -f "tag_name=$version" -f "name=$TITLE" -f "body=$notes" -F draft=true)
fi
release_id=$(jq -er '.id | numbers' <<< "$release")
draft=$(jq -r '.draft' <<< "$release")
for name in "$asset" update.json; do
  existing=$(gh api "repos/$public_repo/releases/$release_id/assets" |
    jq -r --arg name "$name" '.[] | select(.state == "uploaded" and .name == $name) | .id')
  if [[ -z "$existing" && "$draft" == true ]]; then
    response=$(curl --fail-with-body --silent --show-error --max-time 300 \
      --config <(printf 'header = "Authorization: Bearer %s"\n' "$GH_TOKEN") \
      --header 'Content-Type: application/octet-stream' --data-binary "@$work/$name" \
      "https://uploads.github.com/repos/$public_repo/releases/$release_id/assets?name=$name")
    existing=$(jq -er '.id | numbers' <<< "$response")
  fi
  gh api -H 'Accept: application/octet-stream' "repos/$public_repo/releases/assets/$existing" > "$work/remote-$name"
  cmp "$work/$name" "$work/remote-$name"
done
if [[ "$draft" == true ]]; then
  gh api --method PATCH "repos/$public_repo/releases/$release_id" -F draft=false -f make_latest=true --jq .html_url
fi
for name in "$asset" update.json; do
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --max-time 120 \
    "https://github.com/$public_repo/releases/download/$version/$name" -o "$work/public-$name"
  cmp "$work/$name" "$work/public-$name"
done
