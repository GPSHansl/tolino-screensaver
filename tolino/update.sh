#!/system/bin/sh
# Einzelner Update-Zyklus: WiFi an -> Bild holen -> WiFi aus
# Wird von service.sh aufgerufen oder kann manuell gestartet werden.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/config.sh"

LOG="$SCRIPT_DIR/update.log"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG"
}

# Log rotieren wenn zu gross
if [ -f "$LOG" ]; then
    LOG_SIZE=$(wc -c < "$LOG" 2>/dev/null || echo 0)
    if [ "$LOG_SIZE" -gt "$MAX_LOG_SIZE" ]; then
        tail -50 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
    fi
fi

log "--- Update gestartet ---"

# WiFi einschalten
WIFI_STATE=$(settings get global wifi_on 2>/dev/null)
svc wifi enable
log "WiFi eingeschaltet (vorher: $WIFI_STATE)"

# Auf WiFi-Verbindung warten
CONNECTED=false
WAITED=0
while [ "$WAITED" -lt "$WIFI_TIMEOUT" ]; do
    # Pruefen ob wlan0 eine IP hat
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
    svc wifi disable
    exit 1
fi

# Bild herunterladen
TMP_FILE="$SCRIPT_DIR/.screensaver_tmp.png"
SCREENSAVER_DIR="$(dirname "$SCREENSAVER_PATH")"
mkdir -p "$SCREENSAVER_DIR" 2>/dev/null

WGET_OPTS="-q -T 15 -O $TMP_FILE"
if [ -n "$HA_TOKEN" ]; then
    WGET_OPTS="$WGET_OPTS --header=Authorization:\ Bearer\ $HA_TOKEN"
fi

if wget $WGET_OPTS "$IMAGE_URL" 2>/dev/null; then
    # PNG-Signatur pruefen (89 50 4E 47)
    MAGIC=$(od -A n -t x1 -N 4 "$TMP_FILE" 2>/dev/null | tr -d ' ')
    if [ "$MAGIC" = "89504e47" ]; then
        mv "$TMP_FILE" "$SCREENSAVER_PATH"
        log "Bild aktualisiert: $SCREENSAVER_PATH"
    else
        rm -f "$TMP_FILE"
        log "FEHLER: Heruntergeladene Datei ist kein gueltiges PNG"
    fi
else
    rm -f "$TMP_FILE"
    log "FEHLER: Download fehlgeschlagen ($IMAGE_URL)"
fi

# WiFi ausschalten
svc wifi disable
log "WiFi ausgeschaltet"
log "--- Update beendet ---"
