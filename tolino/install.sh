#!/bin/bash
# Einmal-Installation: vom PC auf den Tolino uebertragen.
# Voraussetzungen:
#   - Tolino mit gepatchtem Boot-Image (tools/patch_boot.py): Root-Dienste
#     "rootcmd" (per setprop debug.rootcmd 1) und "tolinoboot" (Autostart)
#   - ADB ist verbunden (USB oder WiFi)
#   - busybox liegt auf dem Tolino unter /system/bin/busybox (Stock-Firmware)
#
# Aufruf (Git Bash unter Windows geht auch):
#   ./install.sh                    # USB-verbundener Tolino
#   ./install.sh 192.168.1.100      # WiFi-ADB
#   ADB=/pfad/zu/adb ./install.sh   # anderes adb

set -e
export MSYS_NO_PATHCONV=1

ADB="${ADB:-adb}"
TOLINO_DIR="/data/local/tmp/tolino-screensaver"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ -n "$1" ]; then
    echo "Verbinde mit Tolino via WiFi: $1:5555"
    "$ADB" connect "$1:5555"
    sleep 2
    ADB_DEV=(-s "$1:5555")
else
    ADB_DEV=(-d)
fi
adb_() { "$ADB" "${ADB_DEV[@]}" "$@"; }

# Lokale Pfade fuer adb (unter Git Bash braucht adb.exe Windows-Pfade)
local_path() { if command -v cygpath > /dev/null; then cygpath -w "$1"; else echo "$1"; fi; }

# Fuehrt Befehle als root aus (Dienst "rootcmd" aus dem Boot-Image)
root_() {
    local tmp
    tmp="$(mktemp)"
    printf 'O=/data/local/tmp/rootcmd.out\n{\n%s\n} > $O.tmp 2>&1\nchmod 644 $O.tmp\nmv $O.tmp $O\n' "$1" > "$tmp"
    adb_ push "$(local_path "$tmp")" /data/local/tmp/rootcmd.sh > /dev/null
    rm -f "$tmp"
    adb_ shell "rm -f /data/local/tmp/rootcmd.out; setprop debug.rootcmd 0; setprop debug.rootcmd 1"
    for _ in $(seq 1 20); do
        sleep 1
        if adb_ shell "[ -f /data/local/tmp/rootcmd.out ] && echo ok" | grep -q ok; then
            adb_ shell cat /data/local/tmp/rootcmd.out
            return 0
        fi
    done
    echo "FEHLER: Root-Dienst antwortet nicht (Boot-Image gepatcht?)"
    return 1
}

if ! adb_ get-state > /dev/null 2>&1; then
    echo "FEHLER: Kein Tolino gefunden (USB-Debugging aktiv? Fuer WiFi-ADB erst per USB: adb tcpip 5555)"
    exit 1
fi

if ! adb_ shell "[ -x /system/bin/busybox ] && echo ok" | grep -q ok; then
    echo "FEHLER: /system/bin/busybox fehlt (wird fuer wget, od, awk ... gebraucht)"
    exit 1
fi

echo "Pruefe Root-Dienst..."
root_ "id" | grep -q "uid=0" || { echo "FEHLER: kein Root"; exit 1; }

echo "Installiere nach $TOLINO_DIR ..."
adb_ shell "mkdir -p $TOLINO_DIR/bin"
for f in config.sh update.sh service.sh; do
    adb_ push "$(local_path "$SCRIPT_DIR/$f")" "$TOLINO_DIR/$f" > /dev/null
done
adb_ push "$(local_path "$SCRIPT_DIR/boot.sh")" /data/local/tmp/boot.sh > /dev/null
adb_ shell "chmod 755 $TOLINO_DIR/*.sh /data/local/tmp/boot.sh; /system/bin/busybox --install -s $TOLINO_DIR/bin"

# Waker-App (optional): APK aus android/build.sh oder dem GitHub-Actions-Build
APK="${APK:-$SCRIPT_DIR/../android/build/tolino-waker.apk}"
if [ -f "$APK" ]; then
    echo "Installiere Waker-App ($APK)..."
    out="$(adb_ install -r "$(local_path "$APK")" 2>&1 || true)"
    if echo "$out" | grep -q INCONSISTENT_CERTIFICATES; then
        echo "  anderer Signaturschluessel - deinstalliere alte Version"
        adb_ uninstall de.gpshansl.tolinowaker > /dev/null
        out="$(adb_ install "$(local_path "$APK")" 2>&1 || true)"
    fi
    echo "$out" | grep -q Success || { echo "FEHLER bei der App-Installation:"; echo "$out"; exit 1; }
else
    echo "Keine Waker-App gefunden ($APK) - Service nutzt Dauer-Wakelock"
fi

echo "Starte Service (laufende Instanz wird ersetzt)..."
root_ "
if [ -f $TOLINO_DIR/.service.pid ]; then
  P=\$(cat $TOLINO_DIR/.service.pid)
  kill \$P 2>/dev/null
  for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 \$P 2>/dev/null || break; sleep 1; done
  kill -9 \$P 2>/dev/null
  rm -f $TOLINO_DIR/.service.pid
fi
$TOLINO_DIR/bin/setsid sh $TOLINO_DIR/service.sh > /dev/null 2>&1 < /dev/null &
sleep 2
cat $TOLINO_DIR/.service.pid
"

echo ""
echo "=== Installation abgeschlossen ==="
echo "Log:     $ADB shell cat $TOLINO_DIR/update.log"
echo "Stoppen: siehe README (Abschnitt 'Service stoppen')"
