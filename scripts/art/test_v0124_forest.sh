#!/usr/bin/env bash
set -euo pipefail

output=${1:?}
mkdir -p "$output"
output=$(realpath "$output")
check_log() {
  if grep -Ei 'SCRIPT ERROR|SHADER ERROR|Program linking failed|^FAIL ' "$1"; then exit 1; fi
}
for test in v0124_forest_smoke v0122_woodland_smoke v012_terrain_smoke v012_audio_smoke v012_models_smoke v011_climate_smoke settings_smoke performance_smoke map_smoke v09_catalog_smoke; do
  mkdir -p "$output/data-$test"
  XDG_DATA_HOME="$output/data-$test" timeout 160 godot --headless --script "res://tests/$test.gd" 2>&1 | tee "$output/$test.log"
  check_log "$output/$test.log"
done
grep -F 'V011_CLIMATE_RESULT failures=0' "$output/v011_climate_smoke.log"
python3 tests/test_delta.py
timeout 100 bash tests/v012_patch_chain.sh 2>&1 | tee "$output/patch-chain.log"
check_log "$output/patch-chain.log"
grep -F 'PASS signed incremental layer reuses old bytes and mounts in order' "$output/patch-chain.log"
grep -F 'PASS corrupt incremental layer rolls back to last verified version' "$output/patch-chain.log"
if [[ "${V0124_GRAPHICS:-1}" == 1 ]]; then
  export PRIMITIVE_ART_CANDIDATE=1 LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=2
  for test in v011_integrated_art v0124_forest_render; do
    export PRIMITIVE_MAP_CAPTURE="$output/$test"
    mkdir -p "$PRIMITIVE_MAP_CAPTURE"
    timeout 340 xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-method gl_compatibility --audio-driver Dummy --script "res://tests/$test.gd" 2>&1 | tee "$PRIMITIVE_MAP_CAPTURE/render.log"
    check_log "$PRIMITIVE_MAP_CAPTURE/render.log"
  done
  grep -F 'V011_INTEGRATED_RESULT failures=0' "$output/v011_integrated_art/render.log"
  grep -F 'V0124_FOREST_RENDER failures=0' "$output/v0124_forest_render/render.log"
fi
