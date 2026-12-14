#!/usr/bin/env bash
set -euo pipefail
out=$(realpath -m "${1:?validation output directory}")
mode=${2:?headless or graphical}
mkdir -p "$out"
run_godot() {
  local name=$1
  shift
  local flags=(--headless)
  if [[ "$name" == theme_smoke ]]; then flags+=(--fixed-fps 60); fi
  timeout 120 godot "${flags[@]}" --script "res://tests/$name.gd" "$@" 2>&1 | tee -a "$out/$name.log"
  if grep -Ei 'SCRIPT ERROR|SHADER ERROR|^FAIL ' "$out/$name.log"; then exit 1; fi
}
if [[ "$mode" == headless ]]; then
  data=$(mktemp -d)
  trap 'rm -rf -- "$data"' EXIT
  mkdir -p "$data/settings" "$data/map" "$data/catalog"
  export XDG_DATA_HOME="$data/settings"
  run_godot settings_smoke
  run_godot settings_smoke -- reload
  run_godot theme_smoke
  run_godot performance_smoke
  XDG_DATA_HOME="$data/map" run_godot map_smoke
  XDG_DATA_HOME="$data/catalog" run_godot v09_catalog_smoke
  python3 tests/test_delta.py 2>&1 | tee "$out/delta-unit.log"
  timeout 90 bash tests/v09_patch_chain.sh 2>&1 | tee "$out/patch-chain.log"
  if grep -Ei 'SCRIPT ERROR|SHADER ERROR|^FAIL ' "$out/patch-chain.log"; then exit 1; fi
elif [[ "$mode" == graphical ]]; then
  export LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=2
  export PRIMITIVE_MAP_CAPTURE="$out/visual"
  data=$(mktemp -d)
  trap 'rm -rf -- "$data"' EXIT
  export XDG_DATA_HOME="$data"
  mkdir -p "$PRIMITIVE_MAP_CAPTURE"
  timeout 275 godot --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/v09_catalog_render.gd 2>&1 | tee "$out/render.log"
  if grep -Ei 'shader (compilation|compile) (failed|error)|SHADER ERROR|SCRIPT ERROR|Program linking failed' "$out/render.log"; then exit 1; fi
  for image in 00-map-selection valley forest lake confluence canyon north weather-2 weather-3 weather-4 weather-5; do
    test -s "$PRIMITIVE_MAP_CAPTURE/$image.png"
  done
else
  exit 2
fi
