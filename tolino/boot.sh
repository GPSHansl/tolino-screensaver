#!/system/bin/sh
# Wird beim Booten vom Dienst "tolinoboot" (gepatchtes Boot-Image) als root gestartet.
# install.sh legt diese Datei unter /data/local/tmp/boot.sh ab.
DIR=/data/local/tmp/tolino-screensaver
sleep 60
# PID-Datei vom letzten Lauf ist nach dem Neustart ungueltig
rm -f "$DIR/.service.pid"
echo "$(/system/bin/date '+%Y-%m-%d %H:%M:%S') Autostart nach Boot" >> "$DIR/update.log"
exec sh "$DIR/service.sh" >> "$DIR/boot.err" 2>&1
