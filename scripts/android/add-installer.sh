#!/usr/bin/env bash
set -euo pipefail
apk=$(realpath "${1:?需要未签名 APK}")
tools=${ANDROID_BUILD_TOOLS:?}
android_jar="${ANDROID_HOME:?}/platforms/android-36/android.jar"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/classes" "$work/dex"
javac --release 8 -classpath "$android_jar" -d "$work/classes" android_bridge/UpdateInstaller.java
mapfile -t class_files < <(find "$work/classes" -name '*.class' -type f | sort)
(("${#class_files[@]}" > 0))
"$tools/d8" --lib "$android_jar" --min-api 24 --output "$work/dex" "${class_files[@]}"
index=2
entries=$(unzip -Z1 "$apk")
while grep -Fxq "classes$index.dex" <<< "$entries"; do
  index=$((index + 1))
done
cp "$work/dex/classes.dex" "$work/classes$index.dex"
zip -q -0 -j "$apk" "$work/classes$index.dex"
"$tools/zipalign" -f -P 16 4 "$apk" "$work/aligned.apk"
mv "$work/aligned.apk" "$apk"
