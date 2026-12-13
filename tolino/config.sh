#!/system/bin/sh
# Tolino Screensaver Updater - Konfiguration
# Diese Datei wird auf dem Tolino unter /sdcard/tolino-screensaver/ abgelegt.

# --- Home Assistant ---
# URL zum fertigen Screensaver-Bild (von HA generiert)
IMAGE_URL="http://192.168.1.50:8123/local/tolino/screensaver.png"

# Long-Lived Access Token (leer lassen wenn HA ohne Auth erreichbar ist)
HA_TOKEN=""

# --- Tolino Shine 2 HD ---
# Display: 1072 x 1448 Pixel, 300 ppi
# Das Bild von HA sollte genau diese Aufloesung haben.
DISPLAY_WIDTH=1072
DISPLAY_HEIGHT=1448

# Pfad wo der Tolino das Screensaver-Bild liest
# Haeufige Pfade:
#   Stock (gerootet):  /sdcard/screensaver/screen_saver.png
#   KOReader:          /mnt/sdcard/koreader/screensaver.png
#   Tolino (aeltere):  /mnt/sdcard/Books/.tolino/screensaver/sleep.png
SCREENSAVER_PATH="/sdcard/screensaver/screen_saver.png"

# --- Zeitplan ---
# Update-Intervall in Sekunden
#   3600  = 1 Stunde
#   21600 = 6 Stunden (empfohlen fuer Akkubetrieb)
#   43200 = 12 Stunden
INTERVAL=3600

# --- WiFi ---
# Timeout fuer WiFi-Verbindungsaufbau (Sekunden)
WIFI_TIMEOUT=30

# --- Logging ---
# Maximale Log-Groesse in Bytes (wird danach gekuerzt)
MAX_LOG_SIZE=50000
