#!/bin/bash
# Einmal-Installation: vom PC auf den Tolino uebertragen.
# Voraussetzungen:
#   - Tolino ist gerootet
#   - ADB ist verbunden (USB oder WiFi)
#   - busybox ist auf dem Tolino installiert (fuer wget)
#
# Aufruf:
#   ./install.sh                    # USB-verbundener Tolino
#   ./install.sh 192.168.1.100      # WiFi-ADB

set -e

TOLINO_DIR="/sdcard/tolino-screensaver"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# WiFi-ADB Verbindung wenn IP angegeben
if [ -n "$1" ]; then
    echo "Verbinde mit Tolino via WiFi: $1:5555"
    adb connect "$1:5555"
    sleep 2
fi

# ADB-Verbindung pruefen
if ! adb devices | grep -q "device$"; then
    echo "FEHLER: Kein Tolino gefunden."
    echo ""
    echo "Stelle sicher, dass:"
    echo "  1. Entwickleroptionen aktiviert sind (Build-Nummer 7x tippen)"
    echo "  2. USB-Debugging aktiviert ist"
    echo "  3. Der Tolino per USB angeschlossen oder WiFi-ADB aktiv ist"
    echo ""
    echo "Fuer WiFi-ADB: erst per USB verbinden, dann:"
    echo "  adb tcpip 5555"
    echo "  ./install.sh <TOLINO-IP>"
    exit 1
fi

# busybox pruefen
echo "Pruefe busybox..."
if ! adb shell "which busybox" > /dev/null 2>&1; then
    if ! adb shell "which wget" > /dev/null 2>&1; then
        echo "WARNUNG: Weder busybox noch wget gefunden."
        echo "busybox wird fuer wget benoetigt."
        echo "Installiere busybox z.B. ueber den F-Droid Store."
        echo ""
        read -p "Trotzdem fortfahren? (j/N) " CONFIRM
        [ "$CONFIRM" != "j" ] && exit 1
    fi
fi

echo "Installiere auf Tolino..."

# Verzeichnis erstellen
adb shell "mkdir -p $TOLINO_DIR"

# Scripts uebertragen
adb push "$SCRIPT_DIR/config.sh"  "$TOLINO_DIR/config.sh"
adb push "$SCRIPT_DIR/update.sh"  "$TOLINO_DIR/update.sh"
adb push "$SCRIPT_DIR/service.sh" "$TOLINO_DIR/service.sh"

# Ausfuehrbar machen
adb shell "chmod 755 $TOLINO_DIR/*.sh"

# Screensaver-Verzeichnis erstellen
SCREENSAVER_DIR=$(adb shell "sh -c '. $TOLINO_DIR/config.sh && dirname \$SCREENSAVER_PATH'" | tr -d '\r')
adb shell "mkdir -p $SCREENSAVER_DIR"

echo ""
echo "=== Installation abgeschlossen ==="
echo ""
echo "Naechste Schritte:"
echo "  1. Konfiguration anpassen:"
echo "     adb shell vi $TOLINO_DIR/config.sh"
echo "     (IMAGE_URL auf deine Home Assistant Instanz setzen)"
echo ""
echo "  2. Einmalig testen:"
echo "     adb shell sh $TOLINO_DIR/update.sh"
echo "     adb shell cat $TOLINO_DIR/update.log"
echo ""
echo "  3. Service starten:"
echo "     adb shell 'nohup sh $TOLINO_DIR/service.sh > /dev/null 2>&1 &'"
echo ""
echo "  4. Fuer Autostart bei Neustart:"
echo "     adb shell 'su -c \"mount -o rw,remount /system\"'"
echo "     adb shell 'su -c \"mkdir -p /system/etc/init.d\"'"
echo "     adb shell 'su -c \"echo \\\"#!/system/bin/sh\\\" > /system/etc/init.d/99-screensaver\"'"
echo "     adb shell 'su -c \"echo \\\"sleep 60 && sh $TOLINO_DIR/service.sh &\\\" >> /system/etc/init.d/99-screensaver\"'"
echo "     adb shell 'su -c \"chmod 755 /system/etc/init.d/99-screensaver\"'"
echo "     adb shell 'su -c \"mount -o ro,remount /system\"'"
