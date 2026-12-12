# Tolino Screensaver Updater

Aktualisiert automatisch das Screensaver-Bild eines Tolino E-Readers mit einem von Home Assistant generierten Bild.

## Ablauf

1. Bild von Home Assistant holen (per URL oder Dashboard-Screenshot)
2. Für E-Ink optimieren (Graustufen, Floyd-Steinberg Dithering, Kontrast)
3. Per ADB mit dem Tolino verbinden
4. Display aufwecken → Bild hochladen → Display schlafen legen

## Voraussetzungen

- **Tolino**: ADB über WiFi aktiviert (Entwickleroptionen → USB-Debugging → `adb tcpip 5555`)
- **Home Assistant**: Stellt das Screensaver-Bild bereit (z.B. als lokale Datei oder Dashboard-Screenshot)
- **Docker** (empfohlen) oder Python 3.12+

## Setup

```bash
# Konfiguration erstellen
mkdir -p data
cp config.example.yaml data/config.yaml
# config.yaml anpassen: Tolino-IP, HA-URL, Display-Auflösung

# Starten
docker compose up -d
```

## Konfiguration

Siehe [`config.example.yaml`](config.example.yaml) für alle Optionen.

**Wichtige Einstellungen:**

| Einstellung | Beschreibung |
|---|---|
| `tolino.host` | IP-Adresse des Tolino |
| `tolino.screensaver_path` | Pfad auf dem Tolino für das Screensaver-Bild |
| `display.width/height` | Auflösung des Tolino-Displays |
| `image.mode` | `url` (Bild abrufen) oder `screenshot` (Dashboard screenshotten) |
| `schedule.interval_minutes` | Update-Intervall in Minuten |

**Unterstützte Tolino-Modelle:**

| Modell | Auflösung |
|---|---|
| Vision 6/5 | 1264 × 1680 |
| Shine 4/3 | 1072 × 1448 |
| Page 2 | 758 × 1024 |
| Epos 3 | 1440 × 1920 |

## Bildquellen

### Option A: Bild per URL (Standard)

Home Assistant generiert das Bild und stellt es als lokale Datei bereit:

```yaml
image:
  mode: "url"
  url: "http://homeassistant.local:8123/local/tolino/screensaver.png"
```

Siehe [`ha_examples/package.yaml`](ha_examples/package.yaml) für eine HA-Automation, die das Bild per Chromium aus einem Lovelace-Dashboard rendert.

### Option B: Dashboard-Screenshot

Die App macht selbst einen Screenshot eines HA-Dashboards:

```yaml
image:
  mode: "screenshot"
  screenshot_url: "http://homeassistant.local:8123/lovelace/tolino"
```

Dafür muss Playwright im Docker-Image installiert sein:

```yaml
# docker-compose.yml
build:
  args:
    INSTALL_PLAYWRIGHT: "true"
```

## Home Assistant Einrichtung

Beispielkonfigurationen befinden sich in [`ha_examples/`](ha_examples/):

- `lovelace_view.yaml` – Lovelace-Dashboard optimiert für E-Ink
- `package.yaml` – HA-Package mit Automation für Bildgenerierung

## Ohne Docker

```bash
pip install -r requirements.txt
# ADB muss installiert sein: apt install android-tools-adb
python -m app.main data/config.yaml
```
