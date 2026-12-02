#!/usr/bin/env bash
# Gold Hunter 3D — Android debug APK üretimi (Godot 4.3, gradle'sız şablon).
# Gerekenler: godot (4.3) PATH'te, 4.3 export şablonları kurulu, ANDROID_HOME (build-tools + platform-tools), JDK 17.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ANDROID_HOME:?ANDROID_HOME tanımlı olmalı}"
KS="$HOME/.android/debug.keystore"
if [ ! -f "$KS" ]; then
  mkdir -p "$HOME/.android"
  keytool -genkeypair -v -keystore "$KS" -storepass android -alias androiddebugkey -keypass android \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
fi
JAVA_DIR="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
mkdir -p "$HOME/.config/godot"
cat > "$HOME/.config/godot/editor_settings-4.3.tres" <<TRES
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$JAVA_DIR"
export/android/debug_keystore = "$KS"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
TRES
mkdir -p build
godot --headless --import >/dev/null 2>&1 || true
godot --headless --export-debug "Android" build/GoldHunter3D.apk
ls -la build/GoldHunter3D.apk
