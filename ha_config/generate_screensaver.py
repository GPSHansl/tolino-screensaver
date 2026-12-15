#!/usr/bin/env python3
"""Tolino Screensaver Generator fuer Home Assistant.

Ruft Sensordaten von der HA REST API ab und erzeugt ein
E-Ink-optimiertes PNG (1072x1448) fuer den Tolino Shine 2 HD.

Installation:
    pip3 install Pillow

Aufruf:
    python3 generate_screensaver.py                    # holt Werte per REST (HA_TOKEN noetig)
    python3 generate_screensaver.py --data-b64 <B64>   # Werte als Base64-JSON (kein Token noetig)

Einrichtung in HA: siehe ha_examples/package.yaml (uebergibt die Werte per --data-b64).
Endet OUTPUT_PATH auf .jpg, wird ein JPEG geschrieben (Tolino-Schlafbilder sind JPEGs).
"""

import base64
import json
import os
import sys
import urllib.request
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

# ============================================================
# KONFIGURATION - an deine Installation anpassen
# ============================================================

HA_URL = os.environ.get("HA_URL", "http://localhost:8123")
HA_TOKEN = os.environ.get("HA_TOKEN", "DEIN_LONG_LIVED_ACCESS_TOKEN")
OUTPUT_PATH = os.environ.get("OUTPUT_PATH", "/config/www/tolino/screensaver.jpg")

# Entity-IDs - muessen zu deiner HA-Installation passen
# (bei --data-b64 legt ha_examples/package.yaml die Zuordnung fest)
ENTITIES = {
    "weather":          "weather.met_no_47_9527261_10_1620104",
    "pv_power":         "sensor.rct_power_storage_all_generators_power",
    "consumption":      "sensor.rct_power_storage_consumer_power",
    "battery_soc":      "sensor.rct_power_storage_battery_state_of_charge",
    "temp_outdoor":     "sensor.luxtronik_210530_0d6_outdoor_temperature",
    "temp_wohnzimmer":  "sensor.wohnzimmertemperatur_temperature",
    "temp_waschkueche": "sensor.waschkuchetemperatur_temperature",
    "temp_garage":      "sensor.garagentemperatur_temperature",
    "hum_wohnzimmer":   "sensor.wohnzimmertemperatur_humidity",
    "hum_waschkueche":  "sensor.waschkuchetemperatur_humidity",
    "hum_garage":       "sensor.garagentemperatur_humidity",
    "door_garage":      "binary_sensor.turkontakt_holzgarage_schiebetor_contact",
}

# Display-Aufloesung Tolino Shine 2 HD
WIDTH = 1072
HEIGHT = 1448

# ============================================================
# AB HIER NICHTS AENDERN (ausser du weisst was du tust)
# ============================================================

WEATHER_DE = {
    "clear-night": "Klare Nacht",
    "cloudy": "Bewölkt",
    "fog": "Nebel",
    "hail": "Hagel",
    "lightning": "Gewitter",
    "lightning-rainy": "Gewitter & Regen",
    "partlycloudy": "Teilw. bewölkt",
    "pouring": "Starkregen",
    "rainy": "Regen",
    "snowy": "Schnee",
    "snowy-rainy": "Schneeregen",
    "sunny": "Sonnig",
    "windy": "Windig",
    "windy-variant": "Windig, bewölkt",
    "exceptional": "Ungewöhnlich",
}

WEEKDAYS = ["Montag", "Dienstag", "Mittwoch", "Donnerstag",
            "Freitag", "Samstag", "Sonntag"]
MONTHS = ["Januar", "Februar", "März", "April", "Mai", "Juni",
          "Juli", "August", "September", "Oktober", "November", "Dezember"]

FONT_PATHS = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/TTF/DejaVuSans.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
]
FONT_BOLD_PATHS = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
]


# Im HA-Container gibt es keine Systemschriften, aber Python-Pakete bringen welche mit:
# Roboto im Frontend (immer vorhanden), DejaVu in aioslimproto.
SITE_FONTS = [
    ("hass_frontend/static/fonts/roboto/Roboto-Regular.woff2",
     "hass_frontend/static/fonts/roboto/Roboto-Bold.woff2"),
    ("aioslimproto/font/DejaVu-Sans.ttf",
     "aioslimproto/font/DejaVu-Sans-Bold.ttf"),
]


def find_font(paths):
    for p in paths:
        if os.path.exists(p):
            return p
    return None


def find_site_fonts():
    import site
    for regular, bold in SITE_FONTS:
        for root in site.getsitepackages():
            r, b = os.path.join(root, regular), os.path.join(root, bold)
            if os.path.exists(r) and os.path.exists(b):
                try:
                    ImageFont.truetype(r, 10)
                    return r, b
                except OSError:
                    break
    return None, None


def load_fonts():
    regular = find_font(FONT_PATHS)
    bold = find_font(FONT_BOLD_PATHS)
    if not (regular and bold):
        regular, bold = find_site_fonts()

    if regular and bold:
        return {
            "title":    ImageFont.truetype(bold, 68),
            "weekday":  ImageFont.truetype(regular, 40),
            "time":     ImageFont.truetype(regular, 36),
            "section":  ImageFont.truetype(bold, 30),
            "value_lg": ImageFont.truetype(bold, 56),
            "value":    ImageFont.truetype(regular, 38),
            "label":    ImageFont.truetype(regular, 32),
            "small":    ImageFont.truetype(regular, 24),
        }

    # Pillow >= 10.1 bringt eine skalierbare Standardschrift mit (ohne Umlaute)
    sizes = {"title": 68, "weekday": 40, "time": 36, "section": 30,
             "value_lg": 56, "value": 38, "label": 32, "small": 24}
    return {k: ImageFont.load_default(size=s) for k, s in sizes.items()}


# --- Home Assistant API ---

def ha_get(entity_id):
    try:
        req = urllib.request.Request(
            f"{HA_URL}/api/states/{entity_id}",
            headers={
                "Authorization": f"Bearer {HA_TOKEN}",
                "Content-Type": "application/json",
            },
        )
        with urllib.request.urlopen(req, timeout=10) as resp:
            return json.loads(resp.read())
    except Exception as e:
        print(f"  Warnung: {entity_id} nicht erreichbar: {e}", file=sys.stderr)
        return None


def fetch_all():
    data = {}
    for key, entity_id in ENTITIES.items():
        result = ha_get(entity_id)
        if result:
            data[key] = {
                "state": result.get("state", "?"),
                "attributes": result.get("attributes", {}),
                "unit": result.get("attributes", {}).get("unit_of_measurement", ""),
            }
        else:
            data[key] = {"state": "?", "attributes": {}, "unit": ""}
    return data


# --- Hilfsfunktionen ---

def format_value(val, unit="", precision=1):
    try:
        num = float(val)
        if unit in ("W", "kW"):
            if unit == "W" and num >= 1000:
                return f"{num/1000:.1f} kW"
            return f"{num:.{precision}f} {unit}"
        return f"{num:.{precision}f}{' ' + unit if unit else ''}"
    except (ValueError, TypeError):
        if val in ("?", "unknown", "unavailable", "None", ""):
            return "—"
        return f"{val} {unit}".strip()


def draw_separator(draw, y, margin=60):
    draw.line([(margin, y), (WIDTH - margin, y)], fill=0, width=2)


def draw_section_header(draw, fonts, y, text):
    draw.text((60, y), text, font=fonts["section"], fill=80)
    return y + 45


def draw_row(draw, fonts, y, label, value, unit=""):
    draw.text((80, y), label, font=fonts["label"], fill=60)
    formatted = format_value(value, unit)
    draw.text((WIDTH - 80, y), formatted, font=fonts["value"], fill=0, anchor="rt")
    return y + 55


# Rechte Kanten der Spalten Temperatur | Feuchte, damit die Werte untereinander stehen
TEMP_COL_RIGHT = WIDTH - 290
HUM_COL_RIGHT = WIDTH - 80


def draw_temp_header(draw, fonts, y):
    draw.text((TEMP_COL_RIGHT, y), "Temp.", font=fonts["small"], fill=100, anchor="rt")
    draw.text((HUM_COL_RIGHT, y), "Feuchte", font=fonts["small"], fill=100, anchor="rt")
    return y + 35


def draw_temp_row(draw, fonts, y, label, temp, humidity):
    draw.text((80, y), label, font=fonts["label"], fill=60)
    draw.text((TEMP_COL_RIGHT, y), format_value(temp, "°C"),
              font=fonts["value"], fill=0, anchor="rt")
    if humidity is not None:
        draw.text((HUM_COL_RIGHT, y), format_value(humidity, "%", precision=0),
                  font=fonts["value"], fill=0, anchor="rt")
    return y + 55


# --- Dashboard zeichnen ---

def draw_dashboard(data, fonts):
    img = Image.new("L", (WIDTH, HEIGHT), 255)
    draw = ImageDraw.Draw(img)
    now = datetime.now()

    # --- Header: Datum & Uhrzeit ---
    y = 55
    weekday = WEEKDAYS[now.weekday()]
    draw.text((WIDTH // 2, y), weekday.upper(),
              font=fonts["weekday"], fill=80, anchor="mt")
    y += 55

    date_str = f"{now.day}. {MONTHS[now.month - 1]} {now.year}"
    draw.text((WIDTH // 2, y), date_str,
              font=fonts["title"], fill=0, anchor="mt")
    y += 95

    draw_separator(draw, y)
    y += 35

    # --- Wetter ---
    y = draw_section_header(draw, fonts, y, "WETTER")

    weather_state = data["weather"]["state"]
    weather_de = WEATHER_DE.get(weather_state, weather_state)
    temp = data["temp_outdoor"]["state"]
    temp_unit = data["temp_outdoor"].get("unit", "°C")

    temp_str = format_value(temp, "")
    draw.text((80, y), f"{temp_str}°C", font=fonts["value_lg"], fill=0)
    draw.text((WIDTH - 80, y + 12), weather_de,
              font=fonts["label"], fill=60, anchor="rt")
    y += 75

    attrs = data["weather"]["attributes"]
    details = []
    if "humidity" in attrs:
        details.append(f"Feuchte: {attrs['humidity']}%")
    if "wind_speed" in attrs:
        details.append(f"Wind: {attrs['wind_speed']} km/h")
    if details:
        draw.text((80, y), "   ".join(details),
                  font=fonts["small"], fill=100)
        y += 35

    y += 10
    draw_separator(draw, y)
    y += 35

    # --- Solar / PV ---
    y = draw_section_header(draw, fonts, y, "SOLAR")

    pv_unit = data["pv_power"].get("unit", "W")
    cons_unit = data["consumption"].get("unit", "W")

    y = draw_row(draw, fonts, y, "Erzeugung",
                 data["pv_power"]["state"], pv_unit)
    y = draw_row(draw, fonts, y, "Verbrauch",
                 data["consumption"]["state"], cons_unit)

    # Batterie mit Balken
    soc_str = data["battery_soc"]["state"]
    draw.text((80, y), "Batterie", font=fonts["label"], fill=60)

    try:
        soc = int(float(soc_str))
    except (ValueError, TypeError):
        soc = 0

    # Balken zeichnen
    bar_x = 420
    bar_w = 400
    bar_h = 32
    bar_y_top = y + 5

    draw.rectangle(
        [(bar_x, bar_y_top), (bar_x + bar_w, bar_y_top + bar_h)],
        outline=0, width=2,
    )
    fill_w = int(bar_w * min(soc, 100) / 100)
    if fill_w > 0:
        draw.rectangle(
            [(bar_x + 2, bar_y_top + 2),
             (bar_x + fill_w - 2, bar_y_top + bar_h - 2)],
            fill=40,
        )

    soc_text = f"{soc}%" if soc > 0 else "—"
    draw.text((bar_x + bar_w + 15, y), soc_text,
              font=fonts["label"], fill=0)
    y += 55

    y += 10
    draw_separator(draw, y)
    y += 35

    # --- Temperaturen ---
    y = draw_section_header(draw, fonts, y, "TEMPERATUREN")

    draw_temp_header(draw, fonts, y - 40)
    y = draw_temp_row(draw, fonts, y, "Außen", data["temp_outdoor"]["state"], None)
    y = draw_temp_row(draw, fonts, y, "Wohnzimmer", data["temp_wohnzimmer"]["state"],
                      data["hum_wohnzimmer"]["state"])
    y = draw_temp_row(draw, fonts, y, "Waschküche", data["temp_waschkueche"]["state"],
                      data["hum_waschkueche"]["state"])
    y = draw_temp_row(draw, fonts, y, "Garage", data["temp_garage"]["state"],
                      data["hum_garage"]["state"])

    y += 10
    draw_separator(draw, y)
    y += 35

    # --- Sensoren ---
    y = draw_section_header(draw, fonts, y, "SENSOREN")

    door_state = data["door_garage"]["state"]
    if door_state == "off":
        door_text = "Geschlossen"
        dot_fill = 0
    elif door_state == "on":
        door_text = "OFFEN"
        dot_fill = 0
    else:
        door_text = "—"
        dot_fill = 120

    draw.text((80, y), "Holzgarage Tor", font=fonts["label"], fill=60)

    # Status-Punkt
    dot_x = WIDTH - 80 - draw.textlength(door_text, font=fonts["value"]) - 25
    dot_r = 8
    if door_state == "off":
        draw.ellipse(
            [(dot_x - dot_r, y + 14 - dot_r),
             (dot_x + dot_r, y + 14 + dot_r)],
            fill=dot_fill,
        )
    else:
        draw.ellipse(
            [(dot_x - dot_r, y + 14 - dot_r),
             (dot_x + dot_r, y + 14 + dot_r)],
            outline=0, width=2,
        )

    draw.text((WIDTH - 80, y), door_text,
              font=fonts["value"], fill=0, anchor="rt")
    y += 55

    # --- Footer ---
    draw_separator(draw, HEIGHT - 60)
    draw.text(
        (WIDTH // 2, HEIGHT - 35),
        f"Aktualisiert: {now.strftime('%H:%M')}",
        font=fonts["small"], fill=140, anchor="mt",
    )

    return img


# --- Main ---

def main():
    print("Tolino Screensaver Generator")
    print(f"  HA: {HA_URL}")
    print(f"  Ausgabe: {OUTPUT_PATH}")

    if "--data-b64" in sys.argv:
        print("  Daten aus --data-b64 lesen...")
        raw = json.loads(base64.b64decode(sys.argv[sys.argv.index("--data-b64") + 1]))
        data = {key: {"state": "?", "attributes": {}, "unit": ""} for key in ENTITIES}
        for key, val in raw.items():
            data[key] = {"state": str(val.get("state", "?")),
                         "attributes": val.get("attributes") or {},
                         "unit": val.get("unit") or ""}
    else:
        if HA_TOKEN == "DEIN_LONG_LIVED_ACCESS_TOKEN":
            print("FEHLER: HA_TOKEN nicht konfiguriert!", file=sys.stderr)
            print("Setze HA_TOKEN in der Datei oder als Umgebungsvariable.", file=sys.stderr)
            sys.exit(1)
        print("  Daten abrufen...")
        data = fetch_all()

    print("  Bild generieren...")
    fonts = load_fonts()
    img = draw_dashboard(data, fonts)

    output_dir = os.path.dirname(OUTPUT_PATH)
    if output_dir:
        os.makedirs(output_dir, exist_ok=True)

    tmp_path = OUTPUT_PATH + ".tmp"
    if OUTPUT_PATH.lower().endswith((".jpg", ".jpeg")):
        img.save(tmp_path, "JPEG", quality=90)
    else:
        img.save(tmp_path, "PNG")
    os.replace(tmp_path, OUTPUT_PATH)
    size_kb = os.path.getsize(OUTPUT_PATH) / 1024
    print(f"  Fertig: {OUTPUT_PATH} ({size_kb:.0f} KB)")


if __name__ == "__main__":
    main()
