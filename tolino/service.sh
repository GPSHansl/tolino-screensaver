#!/system/bin/sh
# Hintergrund-Service: fuehrt update.sh periodisch aus.
#
# Verwendet einen partiellen Wakelock waehrend des Updates,
# gibt ihn zwischen den Updates frei.
#
# Akkuverbrauch haengt vom Intervall ab:
#   1h  Intervall: ~3-5 Tage Akkulaufzeit
#   6h  Intervall: ~1-2 Wochen
#   12h Intervall: ~2-3 Wochen
# Bei Dauerstrom spielt das keine Rolle.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/config.sh"

PIDFILE="$SCRIPT_DIR/.service.pid"
WAKELOCK_NAME="tolino_screensaver"

# Pruefen ob schon eine Instanz laeuft
if [ -f "$PIDFILE" ]; then
    OLD_PID=$(cat "$PIDFILE")
    if kill -0 "$OLD_PID" 2>/dev/null; then
        echo "Service laeuft bereits (PID $OLD_PID)"
        exit 1
    fi
    rm -f "$PIDFILE"
fi

echo $$ > "$PIDFILE"

cleanup() {
    echo "$WAKELOCK_NAME" > /sys/power/wake_unlock 2>/dev/null
    rm -f "$PIDFILE"
    exit 0
}

trap cleanup INT TERM

echo "Tolino Screensaver Service gestartet (PID $$, Intervall ${INTERVAL}s)"

while true; do
    # Wakelock setzen: CPU bleibt an waehrend des Updates
    echo "$WAKELOCK_NAME" > /sys/power/wake_lock 2>/dev/null

    # Update ausfuehren
    sh "$SCRIPT_DIR/update.sh"

    # Wakelock freigeben: Geraet darf schlafen
    echo "$WAKELOCK_NAME" > /sys/power/wake_unlock 2>/dev/null

    # Warten bis zum naechsten Update
    # Hinweis: Im Deep Sleep kann der Timer ungenau werden.
    # Das ist akzeptabel - das Update kommt dann etwas spaeter.
    sleep "$INTERVAL"
done
