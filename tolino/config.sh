#!/system/bin/sh
# Tolino Screensaver Updater - Konfiguration
# Diese Datei wird auf dem Tolino unter $TOLINO_DIR abgelegt.

# Installationsordner auf dem Tolino (per ADB beschreibbar, fuer den Root-Dienst sichtbar)
TOLINO_DIR="/data/local/tmp/tolino-screensaver"

# init-Dienste laufen mit umask 077 - Log sonst per "adb shell" nicht lesbar
umask 022

# init-Dienste kennen die Zeitzone nicht (Log-Zeiten sonst in UTC)
export TZ="$(getprop persist.sys.timezone)"

# busybox-Applets (wget, od, awk, ...) liegen als Symlinks in $TOLINO_DIR/bin
export PATH="$TOLINO_DIR/bin:$PATH"

# --- Home Assistant ---
# URL zum fertigen Screensaver-Bild (von HA generiert, JPEG)
IMAGE_URL="http://192.168.178.164:8123/local/tolino/screensaver.jpg"

# Long-Lived Access Token (leer lassen, /local/ ist ohne Anmeldung erreichbar)
HA_TOKEN=""

# --- Tolino Shine 2 HD (Firmware 16.1.0) ---
# Display: 1072 x 1448 Pixel, 300 ppi
DISPLAY_WIDTH=1072
DISPLAY_HEIGHT=1448

# Die Reader-App liest suspend*.jpg in diesem Ordner. Das sind Symlinks auf
# default_suspend*.jpg, die die App bei jedem Start neu anlegt - deshalb werden
# die default_*-Dateien ueberschrieben. Am Ladekabel nutzt sie *_charging bzw.
# *_batteryfull.
SCREENSAVER_DIR="/data/data/de.telekom.epub/files"
SCREENSAVER_FILES="default_suspend.jpg default_suspend_charging.jpg default_suspend_batteryfull.jpg"

# Schlafbild nach dem Update neu zeichnen (Tolino kurz wecken und wieder schlafen legen)
REDRAW=1

# --- Zeitplan ---
# Update-Intervall in Sekunden
#   120   = 2 Minuten (nur am Ladekabel sinnvoll)
#   1800  = 30 Minuten
#   3600  = 1 Stunde
#   21600 = 6 Stunden (empfohlen fuer Akkubetrieb)
INTERVAL=120

# Wie der Tolino zwischen den Updates wach wird:
#   auto     = App "Tolino Waker" nutzen, wenn installiert, sonst wakelock
#   app      = App weckt per AlarmManager, dazwischen echter Tiefschlaf
#   wakelock = CPU bleibt dauerhaft wach (ohne App, braucht viel mehr Akku)
WAKE_MODE=auto
WAKER_PKG="de.gpshansl.tolinowaker"

# --- WiFi ---
# Timeout fuer WiFi-Verbindungsaufbau (Sekunden)
WIFI_TIMEOUT=30

# --- Logging ---
# Maximale Log-Groesse in Bytes (wird danach gekuerzt)
MAX_LOG_SIZE=50000
