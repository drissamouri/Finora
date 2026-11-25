#!/usr/bin/env bash
set -euo pipefail
umask 077

package=com.glassledger.app
if [[ -e android/key.properties || -L android/key.properties ]]; then
    echo 'Refusing to replace existing local signing settings.' >&2
    exit 1
fi
: "${VERSION_NAME:?Missing release version}"
: "${VERSION_CODE:?Missing release build number}"
: "${ANDROID_KEYSTORE_BASE64:?Configure the durable Android keystore in the release environment}"
: "${ANDROID_KEYSTORE_PASSWORD:?Configure the Android keystore password}"
: "${ANDROID_KEY_ALIAS:?Configure the Android key alias}"
: "${ANDROID_KEY_PASSWORD:?Configure the Android key password}"
: "${ANDROID_SIGNER_SHA256:?Configure the pinned Android signing certificate SHA-256}"

signing_dir="$(mktemp -d "$RUNNER_TEMP/glassledger-signing.XXXXXX")"
trap 'rm -f -- "$signing_dir/release.p12" android/key.properties; rmdir -- "$signing_dir"' EXIT
export GLASSLEDGER_SIGNING_DIR="$signing_dir"
python - <<'PY'
import base64
import os
from pathlib import Path

directory = Path(os.environ["GLASSLEDGER_SIGNING_DIR"])
archive = directory / "release.p12"
archive.write_bytes(base64.b64decode(os.environ["ANDROID_KEYSTORE_BASE64"], validate=True))

def property_value(value):
    if "\n" in value or "\r" in value:
        raise SystemExit("Signing settings must be single-line values.")
    return "".join("\\" + char if char in "\\ =:#!\t" else char for char in value)

values = {
    "storeFile": str(archive),
    "storePassword": os.environ["ANDROID_KEYSTORE_PASSWORD"],
    "keyAlias": os.environ["ANDROID_KEY_ALIAS"],
    "keyPassword": os.environ["ANDROID_KEY_PASSWORD"],
}
with Path("android/key.properties").open("x", encoding="ascii") as stream:
    for name, value in values.items():
        stream.write(f"{name}={property_value(value)}\n")
PY
unset ANDROID_KEYSTORE_BASE64 ANDROID_KEYSTORE_PASSWORD ANDROID_KEY_ALIAS ANDROID_KEY_PASSWORD

# Release regenerates native registration without the integration test plugin.
flutter build apk --release \
    --target-platform android-arm,android-arm64,android-x64
git diff --exit-code -- pubspec.lock
mkdir -p release/android
apk="release/android/GlassLedger.apk"
cp build/app/outputs/flutter-apk/app-release.apk "$apk"

tools="$ANDROID_HOME/build-tools/36.0.0"
expected="$(printf '%s' "$ANDROID_SIGNER_SHA256" | tr -d ':[:space:]' | tr '[:upper:]' '[:lower:]')"
[[ $expected =~ ^[0-9a-f]{64}$ ]]
signature="$("$tools/apksigner" verify --verbose --print-certs "$apk")"
fingerprint="$(printf '%s\n' "$signature" | sed -n 's/^Signer #1 certificate SHA-256 digest: //p')"
[[ "$fingerprint" == "$expected" ]]
grep -Fx 'Number of signers: 1' <<< "$signature"
grep -F 'Verified using v2 scheme (APK Signature Scheme v2): true' <<< "$signature"

metadata="$("$tools/aapt" dump badging "$apk")"
grep -F "package: name='$package' versionCode='$VERSION_CODE' versionName='$VERSION_NAME'" <<< "$metadata"
grep -Fx "sdkVersion:'24'" <<< "$metadata"
grep -Fx "application-label:'GlassLedger'" <<< "$metadata"
for abi in armeabi-v7a arm64-v8a x86_64; do
    grep '^native-code:' <<< "$metadata" | grep -F "'$abi'" > /dev/null
done
if grep -q '^application-debuggable' <<< "$metadata"; then
    echo 'The APK is debuggable.' >&2
    exit 1
fi

# The integration check deploys a debug-signed fixture first. Remove only that
# package on this disposable emulator before installing the actual release.
adb uninstall "$package"
adb install "$apk"
python scripts/ci/android_smoke.py

{
    echo "Android $VERSION_NAME (build $VERSION_CODE)"
    echo "Runner $ImageOS $ImageVersion"
    echo "Package $package, minimum API 24, ARMv7, ARM64, x86-64"
    echo 'Android platform integration and signed release install, setup, force-stop, and restart passed on an API 35 emulator.'
    echo "Signing certificate SHA-256 $fingerprint"
    printf 'GlassLedger.apk SHA-256 '
    sha256sum "$apk" | cut -d ' ' -f 1
} > release/android/android-verification.txt
