# Tolino Screensaver Updater

Shell-Script das **auf dem Tolino selbst** läuft und periodisch das Schlafbild von Home Assistant aktualisiert.
Getestet mit Tolino Shine 2 HD, Firmware 16.1.0.

## Ablauf

```
Home Assistant erzeugt alle 30 s /config/www/tolino/screensaver.jpg
    ↓
Tolino (Service als root, Intervall INTERVAL)
    ↓  WiFi an (falls aus), Bild per wget holen, WiFi wieder aus
    ↓  default_suspend*.jpg der Reader-App überschreiben
    ↓  falls der Tolino schläft: Dashboard-App nach vorne, kurz wecken, wieder schlafen legen
Tolino zeigt das neue Bild (Dashboard-App bzw. Schlafbild)
```

## Voraussetzungen

- **Tolino** mit gepatchtem Boot-Image (siehe unten): Root-Dienste `rootcmd` und `tolinoboot`, ADB aktiv
- **busybox**: liegt bei der Stock-Firmware unter `/system/bin/busybox` (für `wget`, `od`, `awk`, ...)
- **Home Assistant**: erzeugt das Bild (`ha_config/generate_screensaver.py`) und stellt es unter `/local/` bereit

### Boot-Image patchen

Der `adbd` der Stock-Firmware ist ein Produktions-Build und läuft auch mit `ro.secure=0` nicht als root.
`tools/patch_boot.py` setzt deshalb zusätzlich zwei init-Dienste in die `init.rc`:

| Dienst | Start | führt aus (als root) |
|---|---|---|
| `rootcmd` | `setprop debug.rootcmd 0; setprop debug.rootcmd 1` | `/data/local/tmp/rootcmd.sh` |
| `tolinoboot` | nach dem Booten (`sys.boot_completed=1`) | `/data/local/tmp/boot.sh` |

```bash
python3 tools/patch_boot.py boot.img boot-patched.img
# Fastboot: USB anstecken, Tolino ausschalten, Power + Licht 5-10 s halten
fastboot flash boot boot-patched.img
fastboot reboot
```

Das Original-`boot.img` steckt im Firmware-Update (`update.zip`) des Tolino.

## Installation

```bash
cd tolino-screensaver/tolino

# 1. config.sh anpassen (IMAGE_URL, INTERVAL)

# 2. Auf den Tolino übertragen und Service starten (läuft auch unter Git Bash)
./install.sh                    # via USB
./install.sh 192.168.1.100      # via WiFi-ADB
ADB=/pfad/zu/adb ./install.sh   # adb nicht im PATH

# 3. Log ansehen
adb shell cat /data/local/tmp/tolino-screensaver/update.log
```

`install.sh` legt die Skripte nach `/data/local/tmp/tolino-screensaver/`, `boot.sh` nach
`/data/local/tmp/boot.sh` (Autostart) und startet den Service über `rootcmd`.

## Akkuverbrauch und Waker-App

Ein RTC-Weckalarm (`/sys/class/rtc/rtc0/wakealarm`) funktioniert auf dem Tolino nicht – der
Android-Alarmtreiber überschreibt ihn beim Einschlafen mit dem nächsten Termin des AlarmManagers.
Deshalb gibt es zwei Betriebsarten (`WAKE_MODE` in `config.sh`, Standard `auto`):

| Modus | Wie | Akku |
|---|---|---|
| `app` | Die App **Tolino Waker** (`android/`) stellt einen Alarm beim AlarmManager, weckt den Tolino und hält 20 s einen Wakelock. Der Service erkennt das fällige Update, hält währenddessen seinen eigenen Wakelock und lässt den Tolino danach wieder in den Tiefschlaf. | Tiefschlaf zwischen den Updates |
| `wakelock` | Ohne App: der Service hält dauerhaft einen Wakelock, die CPU bleibt im Leerlauf wach. | deutlich höher |

`auto` nimmt `app`, wenn die App installiert ist. Jedes Update weckt den schlafenden Tolino kurz,
damit das neue Schlafbild gezeichnet wird; WLAN wird pro Update an- und wieder ausgeschaltet.
Bei 2 Minuten Intervall bleibt das Ladekabel trotzdem die beste Lösung.

### Dashboard-Anzeige

Die App zeigt das zuletzt geholte Bild (`/data/local/tmp/tolino-screensaver/current.jpg`) im Vollbild
(App „Tolino Dashboard“ im App-Menü). Vor dem Neuzeichnen holt `update.sh` sie nach vorne, damit beim
kurzen Aufwachen das Dashboard statt der Thalia-Oberfläche erscheint. Tippen aufs Bild öffnet das
Bedienfeld:

- **Aktualisierung alle** 1 / 2 / 5 / 15 / 30 / 60 min – gilt sofort; `INTERVAL` aus `config.sh` ist nur
  der Startwert, solange in der App nichts gewählt wurde
- **Beim Einschlafen Dashboard statt Thalia zeigen** – aus: Thalia bleibt vorne (altes Verhalten)
- **Jetzt aktualisieren**, **Thalia öffnen** (zum Lesen), **Schließen**

### Waker-App bauen

Ohne Gradle, nur mit Android-SDK (build-tools, eine Plattform) und JDK ≥ 11:

```bash
ANDROID_HOME=/pfad/zum/sdk JAVA_HOME=/pfad/zum/jdk android/build.sh
# -> android/build/tolino-waker.apk, wird von install.sh mit installiert
```

Online: Der Workflow `.github/workflows/waker-apk.yml` baut die APK bei jedem Push auf `android/`
(oder manuell über *Actions → Run workflow*) und lädt sie als Artefakt `tolino-waker-apk` hoch.
Für eine gleichbleibende Signatur die Secrets `WAKER_KEYSTORE_B64` und `WAKER_KEYSTORE_PASS`
setzen; sonst deinstalliert `install.sh` bei neuem Schlüssel die alte App vorher.
Eine andere APK installieren: `APK=/pfad/tolino-waker.apk ./install.sh`.

Steuerung von der Shell (macht `service.sh` beim Start selbst):

```bash
adb shell am startservice -n de.gpshansl.tolinowaker/.ControlService --ei interval 120
adb shell am startservice -n de.gpshansl.tolinowaker/.ControlService --ez enabled false
adb shell dumpsys alarm | grep -A2 tolinowaker    # nächster Weckruf
```

## Konfiguration

Alle Einstellungen in [`tolino/config.sh`](tolino/config.sh):

| Einstellung | Beschreibung |
|---|---|
| `IMAGE_URL` | URL zum Schlafbild (JPEG) auf Home Assistant |
| `HA_TOKEN` | HA Access Token (leer: `/local/` braucht keine Anmeldung) |
| `SCREENSAVER_DIR` / `SCREENSAVER_FILES` | Schlafbilder der Reader-App (`default_suspend*.jpg`) |
| `REDRAW` | Tolino nach dem Update kurz wecken, damit das neue Bild erscheint |
| `INTERVAL` | Update-Intervall in Sekunden |
| `WAKE_MODE` | `auto`, `app` oder `wakelock` (siehe Akkuverbrauch) |
| `WIFI_TIMEOUT` | Max. Wartezeit für WiFi-Verbindung |

Die Reader-App liest `/data/data/de.telekom.epub/files/suspend*.jpg`. Das sind Symlinks auf
`default_suspend*.jpg`, die sie bei jedem Start neu anlegt – deshalb werden die `default_*`-Dateien
überschrieben (am Ladekabel nutzt sie `*_charging` bzw. `*_batteryfull`).

## Home Assistant Einrichtung

Siehe [`ha_examples/package.yaml`](ha_examples/package.yaml):

1. `ha_config/generate_screensaver.py` nach `/config/scripts/` kopieren
2. `ha_examples/package.yaml` als `/config/packages/tolino_screensaver.yaml` ablegen, Entity-IDs anpassen
3. HA neu starten

Die Automation ruft alle 30 Sekunden `shell_command.tolino_screensaver` auf (Rendern dauert etwa 1 s), so ist das Bild beim Abholen nie älter als 30 s. Die Werte werden per
Template als Base64-JSON übergeben, das Script braucht also keinen Token. Pillow ist im HA-Container
vorhanden; als Schrift dient Roboto aus dem HA-Frontend.

Das Bild liegt unter `/config/www/tolino/screensaver.jpg` und ist im Browser unter
`http://<ha-host>:8123/local/tolino/screensaver.jpg` abrufbar.

### Tolino-Auflösungen

| Modell | Breite × Höhe |
|---|---|
| Vision 6/5 | 1264 × 1680 |
| Shine 4/3, Shine 2 HD | 1072 × 1448 |
| Page 2 | 758 × 1024 |
| Epos 3 | 1440 × 1920 |

## Dateien

```
tolino/
├── config.sh       Konfiguration
├── update.sh       Einzelner Update-Zyklus
├── service.sh      Hintergrund-Service (Dauerschleife)
├── boot.sh         Autostart (über Dienst tolinoboot)
└── install.sh      Installation vom PC via ADB
android/            Waker-App (weckt den Tolino per AlarmManager)
├── build.sh        APK-Build ohne Gradle
└── src/            Java-Quellen
tools/
└── patch_boot.py   Boot-Image patchen (Root-Dienste)
ha_config/          Bild-Generator für Home Assistant
ha_examples/        Home Assistant Package
templates/          HTML-Vorlage für Screensaver-Bild
```

## Service stoppen

```bash
cat > rootcmd.sh <<'EOF'
kill $(cat /data/local/tmp/tolino-screensaver/.service.pid)
EOF
adb push rootcmd.sh /data/local/tmp/rootcmd.sh
adb shell "setprop debug.rootcmd 0; setprop debug.rootcmd 1"
```

Autostart dauerhaft abschalten: `adb shell rm /data/local/tmp/boot.sh`
