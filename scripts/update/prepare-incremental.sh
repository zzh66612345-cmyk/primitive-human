#!/usr/bin/env bash
set -euo pipefail
repo=${GITHUB_REPOSITORY:?}
work=${RUNNER_TEMP:?}
base=${BASE_VERSION:?}
target=${VERSION:?}
if [[ "$(printf '%s\n' V0.9 "$base" | sort -V | head -1)" != V0.9 ]]; then
  exit 0
fi
prior=$(gh api --paginate "repos/$repo/releases?per_page=100" --jq   '.[] | select(.draft | not) | .tag_name' |
  awk -v base="$base" -v target="$target" 'index($0, base ".")==1 && $0!=target' | sort -V | tail -1)
if [[ -z "$prior" ]]; then exit 0; fi
url="https://github.com/$repo/releases/download/$prior"
curl -fsSL --proto '=https' --proto-redir '=https' --max-time 80 "$url/update.json" -o "$work/previous-release.json"
python3 scripts/update/manifest.py unwrap "$work/previous-release.json" "$work/previous-release-payload" "$work/previous-release.sig"
openssl dgst -sha256 -verify updates/public-key.pem -signature "$work/previous-release.sig" "$work/previous-release-payload"
index_digest=$(jq -r --arg ver "$prior" --arg base "$base"   '.updates[] | select(.kind=="pck" and .version==$ver and .base==$base and (.from // "")=="") | .index_sha256 // empty'   "$work/previous-release-payload")
if [[ ! "$index_digest" =~ ^[a-f0-9]{64}$ ]]; then exit 0; fi
curl -fsSL --proto '=https' --proto-redir '=https' --max-time 80   "$url/resource-index.json" -o "$work/previous-resource-index.json"
printf '%s  %s\n' "$index_digest" "$work/previous-resource-index.json" | sha256sum -c
jq -e --arg version "$prior" --arg base "$base" '.version == $version and .base == $base'   "$work/previous-resource-index.json" >/dev/null
printf '%s\n' "$prior" > "$work/incremental-from.txt"
