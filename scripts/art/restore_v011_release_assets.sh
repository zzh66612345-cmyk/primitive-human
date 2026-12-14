#!/usr/bin/env bash
set -euo pipefail
# The exact archive used in the released APK is permanent, not an expiring Actions artifact.
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
curl --fail --silent --show-error --location --retry 3 --proto '=https' --proto-redir '=https' \
  "https://github.com/zzh66612345-cmyk/primitive-human/releases/download/V0.11/v011-reviewed-art.zip" -o "$work/art.zip"
python3 scripts/art/freeze_validated_assets.py "$work/art.zip" e654445e3e357892f5b18c59550e072b5bfa6ca7e22142bfa1d9ccddb4e2df15
python3 scripts/art/verify_frozen_assets.py
