#!/usr/bin/env bash
set -euo pipefail

version=${1:?请提供版本号，例如 V0.1}
mode=${2:-apk}
if [[ "$mode" == apk ]]; then
  case "$version" in
    V0.2.1) echo 3; exit 0 ;;
    V0.2.1-r2) echo 4; exit 0 ;;
  esac
fi
if [[ ! "$version" =~ ^V(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,3})$ ]]; then
  echo "版本号格式应为 V<主版本>.<次版本>，例如 V0.1。" >&2
  exit 1
fi

version_code=$((BASH_REMATCH[1] * 10000 + BASH_REMATCH[2]))
# Reserve codes 3 and 4 for the two V0.2.1 APKs, while resource metadata retains legacy base codes.
if [[ "$mode" == apk ]] && (( version_code >= 3 )); then
  version_code=$((version_code + 2))
fi
if (( version_code < 1 || version_code > 2100000000 )); then
  echo "Android versionCode 超出允许范围。" >&2
  exit 1
fi
printf '%s\n' "$version_code"
