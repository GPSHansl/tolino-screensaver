# Tolino Screensaver Updater

Shell-Script das **auf dem Tolino selbst** läuft und periodisch das Screensaver-Bild von Home Assistant aktualisiert.

## Ablauf

```
Tolino schläft
    ↓ (Intervall abgelaufen)
Wakelock setzen, WiFi einschalten
    ↓
Auf WiFi-Verbindung warten
    ↓
Neues Bild von Home Assistant herunterladen
    ↓
Screensaver-Bild ersetzen
    ↓
WiFi ausschalten, Wakelock freigeben
    ↓
Tolino schläft weiter (zeigt neues Bild)
```

WiFi ist nur für wenige Sekunden pro Update aktiv.

## Voraussetzungen

- **Tolino**: gerootet, ADB aktiviert
- **busybox**: auf dem Tolino installiert (für `wget`) — z.B. via F-Droid
- **Home Assistant**: generiert das Screensaver-Bild und stellt es per HTTP bereit

## Installation

```bash
# 1. Repo klonen
git clone https://github.com/GPSHansl/tolino-screensaver.git
cd tolino-screensaver/tolino

# 2. config.sh anpassen (IMAGE_URL, SCREENSAVER_PATH, INTERVAL)
nano config.sh

# 3. Auf den Tolino übertragen (USB oder WiFi)
chmod +x install.sh
./install.sh                    # via USB
./install.sh 192.168.1.100      # via WiFi-ADB

# 4. Testen
adb shell sh /sdcard/tolino-screensaver/update.sh
adb shell cat /sdcard/tolino-screensaver/update.log

# 5. Service starten
adb shell 'nohup sh /sdcard/tolino-screensaver/service.sh > /dev/null 2>&1 &'
```

Autostart-Anleitung wird von `install.sh` ausgegeben.

## Akkuverbrauch

WiFi wird nur kurz eingeschaltet (wenige Sekunden pro Update). Zwischen den Updates gibt das Script den Wakelock frei, sodass der Tolino normal schlafen kann.

| Intervall | Geschätzte Akkulaufzeit |
|---|---|
| 1 Stunde | 3–5 Tage |
| 6 Stunden | 1–2 Wochen |
| 12 Stunden | 2–3 Wochen |
| Am Ladekabel | unbegrenzt |

## Konfiguration

Alle Einstellungen in [`tolino/config.sh`](tolino/config.sh):

| Einstellung | Beschreibung |
|---|---|
| `IMAGE_URL` | URL zum Screensaver-Bild auf Home Assistant |
| `HA_TOKEN` | HA Access Token (falls Auth nötig) |
| `SCREENSAVER_PATH` | Pfad auf dem Tolino für das Screensaver-Bild |
| `INTERVAL` | Update-Intervall in Sekunden |
| `WIFI_TIMEOUT` | Max. Wartezeit für WiFi-Verbindung |

## Home Assistant Einrichtung

Das Bild muss von HA generiert und als lokale Datei bereitgestellt werden.

### Option A: Lovelace-Dashboard + Screenshot

HA rendert ein Dashboard als Bild. Siehe [`ha_examples/package.yaml`](ha_examples/package.yaml).

### Option B: Eigenes HTML-Template

Nutze [`templates/screensaver.html`](templates/screensaver.html) als Vorlage und passe es an deine Entitäten an.

### Tolino-Auflösungen

| Modell | Breite × Höhe |
|---|---|
| Vision 6/5 | 1264 × 1680 |
| Shine 4/3 | 1072 × 1448 |
| Page 2 | 758 × 1024 |
| Epos 3 | 1440 × 1920 |

## Dateien

```
tolino/
├── config.sh       Konfiguration
├── update.sh       Einzelner Update-Zyklus
├── service.sh      Hintergrund-Service (Dauerschleife)
└── install.sh      Einmal-Installation vom PC via ADB
ha_examples/        Home Assistant Konfigurationsbeispiele
templates/          HTML-Vorlage für Screensaver-Bild
```

## Logs

```bash
adb shell cat /sdcard/tolino-screensaver/update.log
```

## Service stoppen

```bash
adb shell 'kill $(cat /sdcard/tolino-screensaver/.service.pid)'
```
