#!/system/bin/sh
# Hintergrund-Service: fuehrt update.sh periodisch aus. Laeuft als root
# (Start ueber den Boot-Dienst im gepatchten Boot-Image, siehe README).
#
# Der Service haelt dauerhaft einen partiellen Wakelock: Die CPU bleibt im
# Leerlauf, der Bildschirm zeigt trotzdem das Schlafbild (E-Ink braucht dafuer
# keinen Strom). Ein Weckalarm per /sys/class/rtc/rtc0/wakealarm funktioniert
# nicht: Der Android-Alarmtreiber ueberschreibt den RTC-Alarm beim Einschlafen
# mit seinem eigenen naechsten Termin, und sleep-Timer stehen im Deep Sleep.

# ${0%/*} statt dirname: dirname gibt es nur in busybox, PATH kommt erst aus config.sh
SCRIPT_DIR="$(cd "${0%/*}" && pwd)"
. "$SCRIPT_DIR/config.sh"

PIDFILE="$SCRIPT_DIR/.service.pid"
LOG="$SCRIPT_DIR/update.log"
WAKELOCK_NAME="tolino_screensaver"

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

log "Service gestartet (PID $$, Intervall ${INTERVAL}s)"
wake_lock

while true; do
    sh "$SCRIPT_DIR/update.sh"
    # sleep im Hintergrund + wait, damit kill (TERM) sofort greift
    sleep "$INTERVAL" & wait $!
done
