#!/usr/bin/env bash
set -euo pipefail

repo=${GITHUB_REPOSITORY:?}
# The ref is validated by the release job before calling this script.
version=${VERSION:?}
commit=$(git rev-parse HEAD)
ref_endpoint="repos/$repo/git/ref/tags/$version"
if ! target=$(gh api "$ref_endpoint" --jq .object); then
  gh api --method POST "repos/$repo/git/refs" -f "ref=refs/tags/$version" -f "sha=$commit" >/dev/null
  target=$(gh api "$ref_endpoint" --jq .object)
fi
while [[ "$(jq -r .type <<< "$target")" == tag ]]; do
  tag_object=$(jq -r .sha <<< "$target")
  target=$(gh api "repos/$repo/git/tags/$tag_object" --jq .object)
done
[[ "$(jq -r .sha <<< "$target")" == "$commit" ]] || {
  echo "::error::远端标签 $version 与本次构建提交不一致。"
  exit 1
}

find_release() {
  gh api --paginate "repos/$repo/releases?per_page=100" --jq '.[]' |
    jq -sc --arg version "$version" 'map(select(.tag_name == $version)) | first // empty'
}

release=$(find_release)
if [[ -z "$release" ]]; then
  gh release create "$version" --repo "$repo" --verify-tag --title "$TITLE" --draft --generate-notes
  release=$(find_release)
  [[ -n "$release" ]] || { echo "::error::未找到新建的 Release 草稿。"; exit 1; }
fi
release_id=$(jq -r .id <<< "$release")
draft=$(jq -r .draft <<< "$release")
[[ "$(jq -r .name <<< "$release")" == "$TITLE" ]] || {
  echo "::error::Release 标题与预期名称不一致。"
  exit 1
}

find_asset() {
  gh api --paginate "repos/$repo/releases/$release_id/assets?per_page=100" --jq '.[]' |
    jq -sc --arg name "$APK_NAME" '
      map(select(.state == "uploaded" and (.name == $name or .label == $name)))
      | if length > 1 then error("发现多份同名 APK") else first // empty end'
}

asset=$(find_asset)
if [[ -z "$asset" && "$draft" == true ]]; then
  apk="$RUNNER_TEMP/release/$APK_NAME"
  gh release upload "$version" "$apk#$APK_NAME" --repo "$repo"
  asset=$(find_asset)
  expected_sha=$(sha256sum "$apk" | cut -d' ' -f1)
fi
[[ -n "$asset" ]] || { echo "::error::未找到已上传的 APK。"; exit 1; }
asset_id=$(jq -r .id <<< "$asset")
asset_name=$(jq -r .name <<< "$asset")
asset_api="repos/$repo/releases/assets/$asset_id"
download="$RUNNER_TEMP/downloaded.apk"

download_apk() {
  gh api -H 'Accept: application/octet-stream' "$asset_api" > "$download"
  bash scripts/android/verify-apk.sh "$download" "$VERSION" "$VERSION_CODE"
}

# Check the uploaded bytes before making a draft visible.
download_apk
uploaded_sha=$(sha256sum "$download" | cut -d' ' -f1)
[[ "$uploaded_sha" == "${expected_sha:-$uploaded_sha}" ]]
if [[ "$draft" == true ]]; then
  gh release edit "$version" --repo "$repo" --draft=false
fi

release_url=$(gh api "repos/$repo/releases/tags/$version" --jq 'select(.draft | not) | .html_url')
[[ -n "$release_url" ]]
download_apk
[[ "$(sha256sum "$download" | cut -d' ' -f1)" == "$uploaded_sha" ]]
if [[ "$asset_name" != "$APK_NAME" ]]; then
  echo "::warning::GitHub 改写了附件存储名为 $asset_name；Release 展示名为 $APK_NAME。"
fi
{
  printf '## [%s](%s)\n\n' "$TITLE" "$release_url"
  printf -- '- APK 展示名 `%s`\n' "$APK_NAME"
  printf -- '- GitHub 附件存储名 `%s`\n' "$asset_name"
  printf -- '- SHA-256 `%s`\n' "$uploaded_sha"
  printf -- '- Android versionCode `%s`\n' "$VERSION_CODE"
  printf -- '- 签名证书 SHA-256 `%s`\n' "$ANDROID_SIGNING_CERT_SHA256"
} >> "${GITHUB_STEP_SUMMARY:?}"
