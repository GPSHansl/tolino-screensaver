#!/system/bin/sh
# Hintergrund-Service: fuehrt update.sh periodisch aus. Laeuft als root
# (Start ueber den Boot-Dienst im gepatchten Boot-Image, siehe README).
#
# Aufwachen aus dem Tiefschlaf (WAKE_MODE in config.sh):
#   app      - Die App "Tolino Waker" (android/) stellt einen Alarm beim
#              AlarmManager und haelt nach dem Weckruf kurz einen Wakelock.
#              Der Service merkt am Uhrzeit-Sprung, dass ein Update faellig
#              ist, und haelt waehrend des Updates seinen eigenen Wakelock.
#   wakelock - Ohne App: CPU bleibt dauerhaft wach.
#
# Ein Weckalarm per /sys/class/rtc/rtc0/wakealarm funktioniert nicht: Der
# Android-Alarmtreiber ueberschreibt den RTC-Alarm beim Einschlafen mit dem
# naechsten Termin des AlarmManagers. Deshalb der Umweg ueber die App.

# ${0%/*} statt dirname: dirname gibt es nur in busybox, PATH kommt erst aus config.sh
SCRIPT_DIR="$(cd "${0%/*}" && pwd)"
. "$SCRIPT_DIR/config.sh"

PIDFILE="$SCRIPT_DIR/.service.pid"
LOG="$SCRIPT_DIR/update.log"
WAKELOCK_NAME="tolino_screensaver"
# Abfrage-Takt im Wachzustand; im Tiefschlaf steht die Schleife still
POLL=5
# Update etwas vor dem naechsten Weckruf der App faellig machen
SLACK=15

# Pruefen ob schon eine Instanz laeuft
if [ -f "$PIDFILE" ]; then
    OLD_PID=$(cat "$PIDFILE")
    if grep -q service.sh "/proc/$OLD_PID/cmdline" 2>/dev/null; then
        echo "Service laeuft bereits (PID $OLD_PID)"
        exit 1
    fi
    rm -f "$PIDFILE"
fi

echo $$ > "$PIDFILE"

log() {
    echo "$(/system/bin/date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG"
}

wake_lock()   { echo "$WAKELOCK_NAME" > /sys/power/wake_lock 2>/dev/null; }
wake_unlock() { echo "$WAKELOCK_NAME" > /sys/power/wake_unlock 2>/dev/null; }

cleanup() {
    wake_unlock
    rm -f "$PIDFILE"
    exit 0
}

trap cleanup INT TERM

MODE="${WAKE_MODE:-auto}"
if [ "$MODE" = "auto" ]; then
    if [ -d "/data/data/$WAKER_PKG" ]; then MODE=app; else MODE=wakelock; fi
fi

APP_PREFS="/data/data/$WAKER_PKG/shared_prefs/waker.xml"
UPDATE_NOW="/data/data/$WAKER_PKG/files/update_now"

# Intervall aus der App (im Bedienfeld einstellbar), sonst aus config.sh
current_interval() {
    v=$(sed -n 's/.*name="interval" value="\([0-9]*\)".*/\1/p' "$APP_PREFS" 2>/dev/null)
    echo "${v:-$INTERVAL}"
}

if [ "$MODE" = "app" ]; then
    # Alarm (neu) planen; INTERVAL aus config.sh nur, solange die App noch keins hat
    if am startservice -n "$WAKER_PKG/.ControlService" --ei default_interval "$INTERVAL" --ez enabled true > /dev/null 2>&1; then
        sleep 2
        INTERVAL=$(current_interval)
        log "Service gestartet (PID $$, Intervall ${INTERVAL}s, Wecken per App)"
    else
        MODE=wakelock
        log "App $WAKER_PKG nicht erreichbar - weiter mit Dauer-Wakelock"
    fi
fi
if [ "$MODE" = "wakelock" ]; then
    log "Service gestartet (PID $$, Intervall ${INTERVAL}s, Dauer-Wakelock)"
    wake_lock
    SLACK=0
fi

LAST=0
while true; do
    NOW=$(date +%s)
    DUE=false
    if [ "$MODE" = "app" ]; then
        INTERVAL=$(current_interval)
        # "Jetzt aktualisieren" im Bedienfeld
        if [ -f "$UPDATE_NOW" ]; then
            rm -f "$UPDATE_NOW"
            log "Update aus der App angefordert"
            DUE=true
        fi
    fi
    [ "$NOW" -ge $((LAST + INTERVAL - SLACK)) ] && DUE=true
    if [ "$DUE" = "true" ]; then
        wake_lock
        LAST=$NOW
        sh "$SCRIPT_DIR/update.sh"
        [ "$MODE" = "app" ] && wake_unlock
    fi
    # sleep im Hintergrund + wait, damit kill (TERM) sofort greift
    sleep "$POLL" & wait $!
done
