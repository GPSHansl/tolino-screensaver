#!/bin/bash
# Baut tolino-waker.apk ohne Gradle, nur mit Android-SDK (build-tools +
# eine Plattform) und einem JDK >= 11. Laeuft unter Linux (GitHub Actions)
# und unter Git Bash auf Windows.
#
#   ANDROID_HOME=/pfad/zum/sdk JAVA_HOME=/pfad/zum/jdk ./build.sh
#
# Signatur: KEYSTORE (+ KEYSTORE_PASS) wenn gesetzt, sonst wird einmalig
# build/waker.keystore erzeugt. Anderer Schluessel = vor dem Update
# "adb uninstall de.gpshansl.tolinowaker" (install.sh macht das selbst).

set -euo pipefail
cd "$(dirname "$0")"

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$SDK" ] && [ -n "${LOCALAPPDATA:-}" ]; then SDK="$LOCALAPPDATA/Android/Sdk"; fi
[ -d "$SDK" ] || { echo "FEHLER: Android-SDK nicht gefunden (ANDROID_HOME setzen)"; exit 1; }
if [ -n "${JAVA_HOME:-}" ]; then export PATH="$JAVA_HOME/bin:$PATH"; fi

BT="$SDK/build-tools/$(ls "$SDK/build-tools" | sort -V | tail -n 1)"
PLATFORM="$SDK/platforms/$(ls "$SDK/platforms" | sort -V | tail -n 1)"

# Windows-Tools (.exe/.bat) brauchen Windows-Pfade
winpath() { if command -v cygpath > /dev/null; then cygpath -w "$1"; else echo "$1"; fi; }
tool() { for ext in "" .exe .bat; do [ -f "$BT/$1$ext" ] && { echo "$BT/$1$ext"; return; }; done; echo "FEHLER: $1 fehlt in $BT" >&2; exit 1; }
AAPT="$(tool aapt)"; ZIPALIGN="$(tool zipalign)"
ANDROID_JAR="$(winpath "$PLATFORM/android.jar")"
# d8/apksigner direkt als Jar starten: die .bat-Wrapper scheitern an
# Leerzeichen im Pfad (z. B. C:\Users\Vorname Nachname)
D8() { java -cp "$(winpath "$BT/lib/d8.jar")" com.android.tools.r8.D8 "$@"; }
APKSIGNER() { java -jar "$(winpath "$BT/lib/apksigner.jar")" "$@"; }

echo "build-tools: $BT"
echo "Plattform:   $PLATFORM"

rm -rf build/classes build/dex build/*.apk
mkdir -p build/classes build/dex

# Java 8 Bytecode, nur API-19-Methoden verwenden (minSdk im Manifest)
javac -source 8 -target 8 -Xlint:-options -encoding UTF-8 \
    -bootclasspath "$ANDROID_JAR" -d build/classes \
    $(find src -name '*.java')

D8 --release --min-api 19 --lib "$ANDROID_JAR" --output build/dex \
    $(find build/classes -name '*.class')

"$AAPT" package -f -M AndroidManifest.xml -I "$ANDROID_JAR" -F build/unaligned.apk
(cd build/dex && "$AAPT" add ../unaligned.apk classes.dex > /dev/null)
"$ZIPALIGN" -f 4 build/unaligned.apk build/aligned.apk

if [ -z "${KEYSTORE:-}" ]; then
    KEYSTORE=build/waker.keystore
    KEYSTORE_PASS=android
    if [ ! -f "$KEYSTORE" ]; then
        keytool -genkeypair -keystore "$KEYSTORE" -storepass "$KEYSTORE_PASS" -keypass "$KEYSTORE_PASS" \
            -alias waker -keyalg RSA -keysize 2048 -validity 36500 \
            -dname "CN=Tolino Waker" > /dev/null 2>&1
    fi
fi
# v1-Signatur ist fuer Android 4.4 noetig, v2 schadet nicht
APKSIGNER sign --ks "$KEYSTORE" --ks-pass "pass:${KEYSTORE_PASS:-android}" \
    --min-sdk-version 19 --out build/tolino-waker.apk build/aligned.apk
rm -f build/unaligned.apk build/aligned.apk build/*.idsig

echo "Fertig: android/build/tolino-waker.apk"
