#!/usr/bin/env bash
# Exports, signs and verifies the Android release package. Run it through `make apk`.
#
#   KEY_DIR       directory with release.ks and release.properties (default: ../apk_key)
#   GODOT         see build_common.sh
#   ANDROID_HOME  Android SDK, see tools/BUILD_ANDROID.md for its packages (default: ~/Android/Sdk)
#   JAVA_HOME     JDK 17 or newer (default: the JDK that provides javac on PATH)
source "$(dirname "${BASH_SOURCE[0]}")/build_common.sh"

key_dir=$(realpath -m "${KEY_DIR:-../apk_key}")
keystore=$key_dir/release.ks
properties=$key_dir/release.properties
for file in "$keystore" "$properties"; do
    [[ -r $file ]] || fail "missing signing file $file, set KEY_DIR to its directory"
done
property() {
    sed -n "s/^$1=//p" "$properties" | tr -d '\r'
}
store_pass=$(property releaseKeystorePassword)
key_pass=$(property releaseKeyPassword)
[[ -n $store_pass && -n $key_pass ]] ||
    fail "releaseKeystorePassword or releaseKeyPassword is missing in $properties"

export ANDROID_HOME=${ANDROID_HOME:-$HOME/Android/Sdk}
if [[ -z ${JAVA_HOME:-} ]]; then
    javac=$(command -v javac) || fail "JDK not found, set JAVA_HOME"
    JAVA_HOME=$(dirname "$(dirname "$(readlink -f "$javac")")")
fi
export JAVA_HOME

find_godot
# Godot 4.8 refuses to export unless exactly these SDK packages are present.
for package in platform-tools build-tools/36.1.0 platforms/android-36 cmdline-tools/latest; do
    [[ -d $ANDROID_HOME/$package ]] || missing+=" '${package/\//;}'"
done
[[ -z ${missing:-} ]] || fail "missing SDK packages, run: sdkmanager --sdk_root=$ANDROID_HOME$missing"
tools=$ANDROID_HOME/build-tools/36.1.0

name=$(sed -n 's/^version\/name="\([0-9.]*\)"$/\1/p' export_presets.cfg)
code=$(sed -n 's/^version\/code=\([0-9]*\)$/\1/p' export_presets.cfg)
[[ -n $name && -n $code ]] || fail "no Android version in export_presets.cfg"

open_output android
apk=TunShiTianDi-HD2D-v$name-Android.apk
unsigned=unsigned-$$.apk
signed=signed-$$.apk
trap 'rm -f "$out/$unsigned" "$out/$signed"' EXIT

echo "Importing resources with Godot $godot_version"
godot_step import --import
echo "Exporting v$name ($code)"
godot_step export --export-release Android "$out/$unsigned"
[[ -s $out/$unsigned ]] || fail "no package was exported, check the 4.8 export templates and $out/export.log"

cd "$out"
# The passwords reach apksigner through its environment, so they show up in neither ps nor a log.
STORE_PASS=$store_pass KEY_PASS=$key_pass \
    "$tools/apksigner" sign --ks "$keystore" --ks-key-alias release \
    --ks-pass env:STORE_PASS --key-pass env:KEY_PASS --v4-signing-enabled false \
    --out "$signed" "$unsigned"
"$tools/apksigner" verify --verbose --print-certs "$signed" >verify.log || fail "signature check failed"
"$tools/zipalign" -c -P 16 4 "$signed" || fail "alignment check failed"
"$tools/aapt" dump badging "$signed" >badging.txt || fail "unreadable package"
grep -q "^package: name='com.quantumlinks.tunshitiandi' versionCode='$code' versionName='$name'" badging.txt ||
    fail "unexpected package name or version, see $out/badging.txt"
! grep -q '^application-debuggable' badging.txt || fail "the package is debuggable"
[[ $(grep '^native-code:' badging.txt) =~ ^native-code:\ +\'arm64-v8a\'\ *$ ]] || fail "expected an ARM64-only package"

mv "$signed" "$apk"
sha256sum "$apk" >"$apk.sha256"
echo "Verified $out/$apk"
grep 'certificate SHA-256' verify.log
cat "$apk.sha256"
