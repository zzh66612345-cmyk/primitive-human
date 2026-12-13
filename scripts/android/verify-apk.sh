#!/usr/bin/env bash
set -euo pipefail

apk=${1:?需要 APK 路径}
version=${2:?需要版本名}
version_code=${3:?需要 versionCode}
build_tools=${ANDROID_BUILD_TOOLS:?需要 Android Build-Tools 路径}
expected_cert=${ANDROID_SIGNING_CERT_SHA256:?需要签名证书 SHA-256 指纹}
expected_cert=${expected_cert,,}

if [[ ! "$expected_cert" =~ ^[0-9a-f]{64}$ ]]; then
  echo "证书指纹必须是无分隔符的 64 位十六进制字符。" >&2
  exit 1
fi

signature=$("$build_tools/apksigner" verify --print-certs "$apk")
actual_cert=$(sed -n 's/^Signer #1 certificate SHA-256 digest: //p' <<< "$signature")
signer_count=$(grep -c '^Signer #[0-9]* certificate SHA-256 digest: ' <<< "$signature")
if [[ "$signer_count" != 1 || "$actual_cert" != "$expected_cert" ]]; then
  echo "APK 的签名证书与配置的发行证书不匹配。" >&2
  exit 1
fi

"$build_tools/zipalign" -c -P 16 4 "$apk"
badging=$("$build_tools/aapt" dump badging "$apk")
expected_package="package: name='com.zzh66612345.primitivehuman' versionCode='$version_code' versionName='$version'"
grep -Fq "$expected_package" <<< "$badging"
grep -Fxq "application-label:'原始人'" <<< "$badging"
grep -Fxq "native-code: 'arm64-v8a' 'armeabi-v7a'" <<< "$badging"
echo "已验证 $version（versionCode=$version_code），签名证书 SHA-256 为 $actual_cert"
