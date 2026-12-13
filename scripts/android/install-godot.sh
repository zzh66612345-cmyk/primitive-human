#!/usr/bin/env bash
set -euo pipefail

tools=${RUNNER_TEMP:?}/primitive-human-godot
data=${XDG_DATA_HOME:?}/godot/export_templates/4.7.2.stable
base=https://github.com/godotengine/godot/releases/download/4.7.2-stable
editor=Godot_v4.7.2-stable_linux.x86_64
templates=Godot_v4.7.2-stable_export_templates.tpz

mkdir -p "$tools" "$data"
cd "$tools"
curl --fail --silent --show-error --location --retry 3 --output "$editor.zip" "$base/$editor.zip"
curl --fail --silent --show-error --location --retry 3 --output "$templates" "$base/$templates"
sha256sum --check <<SUMS
cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4  $editor.zip
f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011  $templates
SUMS
unzip -qo "$editor.zip" "$editor" -d "$tools"
install -m 755 "$tools/$editor" "$tools/godot"
unzip -qjo "$templates" templates/android_debug.apk templates/android_release.apk templates/version.txt -d "$data"
printf '%s\n' "$tools" >> "${GITHUB_PATH:?}"
