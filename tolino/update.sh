#!/system/bin/sh
# Einzelner Update-Zyklus: WiFi an -> Bild holen -> Schlafbild ersetzen -> WiFi zurueck
# Wird von service.sh (als root) aufgerufen oder kann manuell als root gestartet werden.

# ${0%/*} statt dirname: dirname gibt es nur in busybox, PATH kommt erst aus config.sh
SCRIPT_DIR="$(cd "${0%/*}" && pwd)"
. "$SCRIPT_DIR/config.sh"

LOG="$SCRIPT_DIR/update.log"

log() {
    # /system/bin/date: busybox-date kennt die Android-Zeitzonendaten nicht
    echo "$(/system/bin/date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG"
}

# Log rotieren wenn zu gross
if [ -f "$LOG" ]; then
    LOG_SIZE=$(wc -c < "$LOG" 2>/dev/null || echo 0)
    if [ "$LOG_SIZE" -gt "$MAX_LOG_SIZE" ]; then
        tail -50 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
    fi
fi

log "--- Update gestartet ---"

# WiFi nur einschalten (und danach wieder aus), wenn es aus war
WIFI_STATE=$(settings get global wifi_on 2>/dev/null)
WIFI_ENABLED_BY_US=false
if [ "$WIFI_STATE" != "1" ]; then
    svc wifi enable
    WIFI_ENABLED_BY_US=true
    log "WiFi eingeschaltet"
fi

wifi_restore() {
    if [ "$WIFI_ENABLED_BY_US" = "true" ]; then
        svc wifi disable
        log "WiFi ausgeschaltet"
    fi
}

# Auf WiFi-Verbindung warten
CONNECTED=false
WAITED=0
while [ "$WAITED" -lt "$WIFI_TIMEOUT" ]; do
    IP=$(ip addr show wlan0 2>/dev/null | grep 'inet ' | awk '{print $2}' | cut -d/ -f1)
    if [ -n "$IP" ]; then
        CONNECTED=true
        log "WiFi verbunden: $IP (nach ${WAITED}s)"
        break
    fi
    sleep 1
    WAITED=$((WAITED + 1))
done

if [ "$CONNECTED" = "false" ]; then
    log "FEHLER: WiFi-Timeout nach ${WIFI_TIMEOUT}s"
    wifi_restore
    exit 1
fi

# Bild herunterladen
TMP_FILE="$SCRIPT_DIR/.screensaver_tmp.jpg"
rm -f "$TMP_FILE"

if [ -n "$HA_TOKEN" ]; then
    wget -q -T 15 -O "$TMP_FILE" --header "Authorization: Bearer $HA_TOKEN" "$IMAGE_URL" 2>/dev/null
else
    wget -q -T 15 -O "$TMP_FILE" "$IMAGE_URL" 2>/dev/null
fi
WGET_RC=$?

wifi_restore

if [ "$WGET_RC" -ne 0 ]; then
    rm -f "$TMP_FILE"
    log "FEHLER: Download fehlgeschlagen ($IMAGE_URL)"
    exit 1
fi

# JPEG-Signatur pruefen (FF D8 FF)
MAGIC=$(od -A n -t x1 -N 3 "$TMP_FILE" 2>/dev/null | tr -d ' \n')
if [ "$MAGIC" != "ffd8ff" ]; then
    rm -f "$TMP_FILE"
    log "FEHLER: Heruntergeladene Datei ist kein gueltiges JPEG"
    exit 1
fi

# Per cat ueberschreiben, damit Besitzer/Rechte der Reader-App erhalten bleiben
for F in $SCREENSAVER_FILES; do
    cat "$TMP_FILE" > "$SCREENSAVER_DIR/$F"
done
# Lesbare Kopie fuer die Dashboard-App (mv, damit sie nie ein halbes Bild sieht)
chmod 644 "$TMP_FILE"
mv "$TMP_FILE" "$SCRIPT_DIR/current.jpg"
log "Bild aktualisiert: $SCREENSAVER_DIR ($SCREENSAVER_FILES)"

# Dashboard-App vor dem Aufwachen nach vorne holen (statt Thalia-Oberflaeche),
# ausser im Bedienfeld abgeschaltet
show_dashboard() {
    [ -d "/data/data/$WAKER_PKG" ] || return 0
    grep -q 'name="front" value="false"' "/data/data/$WAKER_PKG/shared_prefs/waker.xml" 2>/dev/null && return 0
    am start -n "$WAKER_PKG/.DisplayActivity" > /dev/null 2>&1
}

# Schlafbild neu zeichnen: nur wenn der Tolino gerade schlaeft
if [ "$REDRAW" = "1" ]; then
    if dumpsys power | grep -q 'mScreenOn=false'; then
        show_dashboard
        input keyevent 26
        sleep 4
        input keyevent 26
        log "Schlafbild neu gezeichnet"
    else
        log "Bildschirm an - neues Bild erscheint beim naechsten Einschlafen"
    fi
fi

log "--- Update beendet ---"
