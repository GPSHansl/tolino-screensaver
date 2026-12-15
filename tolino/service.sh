#!/system/bin/sh
# Hintergrund-Service: fuehrt update.sh periodisch aus. Laeuft als root
# (Start ueber den Boot-Dienst im gepatchten Boot-Image, siehe README).
#
# Am Ladekabel bleibt ein partieller Wakelock gehalten, damit der Timer
# zuverlaessig laeuft. Im Akkubetrieb wird er freigegeben und ein RTC-Weckalarm
# gesetzt; der Timer laeuft im Deep Sleep nicht weiter, daher wird die
# Echtzeit in kurzen Abstaenden geprueft (best effort).

# ${0%/*} statt dirname: dirname gibt es nur in busybox, PATH kommt erst aus config.sh
SCRIPT_DIR="$(cd "${0%/*}" && pwd)"
. "$SCRIPT_DIR/config.sh"

PIDFILE="$SCRIPT_DIR/.service.pid"
WAKELOCK_NAME="tolino_screensaver"
BATTERY_STATUS="/sys/class/power_supply/mc13892_bat/status"
WAKEALARM="/sys/class/rtc/rtc0/wakealarm"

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

wake_lock()   { echo "$WAKELOCK_NAME" > /sys/power/wake_lock 2>/dev/null; }
wake_unlock() { echo "$WAKELOCK_NAME" > /sys/power/wake_unlock 2>/dev/null; }

on_charger() {
    case "$(cat "$BATTERY_STATUS" 2>/dev/null)" in
        Charging|Full) return 0 ;;
        *) return 1 ;;
    esac
}

cleanup() {
    wake_unlock
    rm -f "$PIDFILE"
    exit 0
}

trap cleanup INT TERM

echo "Tolino Screensaver Service gestartet (PID $$, Intervall ${INTERVAL}s)"

while true; do
    wake_lock
    sh "$SCRIPT_DIR/update.sh"

    NEXT=$(( $(date +%s) + INTERVAL ))
    while [ "$(date +%s)" -lt "$NEXT" ]; do
        # sleep im Hintergrund + wait, damit kill (TERM) sofort greift
        if on_charger; then
            wake_lock
            sleep 30 & wait $!
        else
            echo 0 > "$WAKEALARM" 2>/dev/null
            echo "$NEXT" > "$WAKEALARM" 2>/dev/null
            wake_unlock
            sleep 2 & wait $!
        fi
    done
done
