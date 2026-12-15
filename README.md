# Tolino Screensaver Updater

Shell-Script das **auf dem Tolino selbst** läuft und periodisch das Schlafbild von Home Assistant aktualisiert.
Getestet mit Tolino Shine 2 HD, Firmware 16.1.0.

## Ablauf

```
Home Assistant erzeugt alle 2 min /config/www/tolino/screensaver.jpg
    ↓
Tolino (Service als root, Intervall INTERVAL)
    ↓  WiFi an (falls aus), Bild per wget holen, WiFi wieder aus
    ↓  default_suspend*.jpg der Reader-App überschreiben
    ↓  falls der Tolino schläft: kurz wecken und wieder schlafen legen
Tolino zeigt das neue Schlafbild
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

## Akkuverbrauch

Der Service hält dauerhaft einen partiellen Wakelock: Der Kernel geht nicht in den Deep Sleep,
die CPU läuft im Leerlauf, der Bildschirm zeigt trotzdem das Schlafbild. Ein RTC-Weckalarm
(`/sys/class/rtc/rtc0/wakealarm`) funktioniert auf dem Tolino nicht – der Android-Alarmtreiber
überschreibt ihn beim Einschlafen mit seinem eigenen nächsten Termin.
Jedes Update weckt den schlafenden Tolino kurz, damit das neue Schlafbild gezeichnet wird.

| Intervall | Geschätzte Akkulaufzeit |
|---|---|
| 2 Minuten | nur am Ladekabel sinnvoll |
| 1 Stunde | wenige Tage (Wakelock, nicht gemessen) |
| Am Ladekabel | unbegrenzt |

## Konfiguration

Alle Einstellungen in [`tolino/config.sh`](tolino/config.sh):

| Einstellung | Beschreibung |
|---|---|
| `IMAGE_URL` | URL zum Schlafbild (JPEG) auf Home Assistant |
| `HA_TOKEN` | HA Access Token (leer: `/local/` braucht keine Anmeldung) |
| `SCREENSAVER_DIR` / `SCREENSAVER_FILES` | Schlafbilder der Reader-App (`default_suspend*.jpg`) |
| `REDRAW` | Tolino nach dem Update kurz wecken, damit das neue Bild erscheint |
| `INTERVAL` | Update-Intervall in Sekunden |
| `WIFI_TIMEOUT` | Max. Wartezeit für WiFi-Verbindung |

Die Reader-App liest `/data/data/de.telekom.epub/files/suspend*.jpg`. Das sind Symlinks auf
`default_suspend*.jpg`, die sie bei jedem Start neu anlegt – deshalb werden die `default_*`-Dateien
überschrieben (am Ladekabel nutzt sie `*_charging` bzw. `*_batteryfull`).

## Home Assistant Einrichtung

Siehe [`ha_examples/package.yaml`](ha_examples/package.yaml):

1. `ha_config/generate_screensaver.py` nach `/config/scripts/` kopieren
2. `ha_examples/package.yaml` als `/config/packages/tolino_screensaver.yaml` ablegen, Entity-IDs anpassen
3. HA neu starten

Die Automation ruft alle 2 Minuten `shell_command.tolino_screensaver` auf. Die Werte werden per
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
