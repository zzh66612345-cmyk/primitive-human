#!/usr/bin/env bash
set -euo pipefail

version=${1:?请提供版本号，例如 V0.1}
if [[ ! "$version" =~ ^V(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,3})$ ]]; then
  echo "版本号格式应为 V<主版本>.<次版本>，例如 V0.1。" >&2
  exit 1
fi

version_code=$((BASH_REMATCH[1] * 10000 + BASH_REMATCH[2]))
if (( version_code < 1 || version_code > 2100000000 )); then
  echo "Android versionCode 超出允许范围。" >&2
  exit 1
fi
printf '%s\n' "$version_code"
