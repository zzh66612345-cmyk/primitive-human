#!/usr/bin/env bash
set -euo pipefail

umask 077
signing_dir=$(mktemp -d "${RUNNER_TEMP:?}/android-signing.XXXXXX")
trap 'rm -rf -- "$signing_dir"' EXIT
keystore="$signing_dir/release.p12"
if ! printf '%s' "${ANDROID_KEYSTORE_BASE64:?}" | base64 --decode > "$keystore"; then
  echo "::error::ANDROID_KEYSTORE_BASE64 无法解码为签名库。"
  exit 1
fi
unset ANDROID_KEYSTORE_BASE64

# Export only the public certificate for an independent check of the signed APK.
if ! keytool -exportcert -keystore "$keystore" -storetype PKCS12 \
  -alias "${ANDROID_KEY_ALIAS:?}" -storepass:env ANDROID_KEYSTORE_PASSWORD \
  > "$signing_dir/cert.der"; then
  echo "::error::无法从 PKCS12 签名库读取证书。请检查签名库密码和密钥别名。"
  exit 1
fi
export ANDROID_SIGNING_CERT_SHA256
ANDROID_SIGNING_CERT_SHA256=$(sha256sum "$signing_dir/cert.der" | cut -d' ' -f1)

mkdir -p "$RUNNER_TEMP/release"
apk="$RUNNER_TEMP/release/${APK_NAME:?}"
"${ANDROID_BUILD_TOOLS:?}/apksigner" sign \
  --ks "$keystore" --ks-type PKCS12 --ks-key-alias "$ANDROID_KEY_ALIAS" \
  --ks-pass env:ANDROID_KEYSTORE_PASSWORD --key-pass env:ANDROID_KEY_PASSWORD \
  --out "$apk" "$RUNNER_TEMP/unsigned.apk"

bash scripts/android/verify-apk.sh "$apk" "${VERSION:?}" "${VERSION_CODE:?}"
printf 'ANDROID_SIGNING_CERT_SHA256=%s\n' "$ANDROID_SIGNING_CERT_SHA256" >> "${GITHUB_ENV:?}"
