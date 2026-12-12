"""Configuration loading and validation."""

import os
from dataclasses import dataclass, field
from pathlib import Path

import yaml


@dataclass
class TolinoConfig:
    host: str = "192.168.1.100"
    port: int = 5555
    screensaver_path: str = "/sdcard/screensaver/screen_saver.png"


@dataclass
class DisplayConfig:
    width: int = 1264
    height: int = 1680
    rotation: int = 0
    grayscale: bool = True
    dither: str = "floyd-steinberg"
    gray_levels: int = 16
    contrast: float = 1.5


@dataclass
class ImageConfig:
    mode: str = "url"
    url: str = ""
    screenshot_url: str = ""
    screenshot_wait: int = 5


@dataclass
class HomeAssistantConfig:
    url: str = "http://homeassistant.local:8123"
    token: str = ""


@dataclass
class ScheduleConfig:
    interval_minutes: int = 60


@dataclass
class AppConfig:
    tolino: TolinoConfig = field(default_factory=TolinoConfig)
    display: DisplayConfig = field(default_factory=DisplayConfig)
    image: ImageConfig = field(default_factory=ImageConfig)
    homeassistant: HomeAssistantConfig = field(default_factory=HomeAssistantConfig)
    schedule: ScheduleConfig = field(default_factory=ScheduleConfig)
    log_level: str = "INFO"


def load_config(path: str | None = None) -> AppConfig:
    path = path or os.environ.get("CONFIG_PATH", "config.yaml")
    config_file = Path(path)

    if not config_file.exists():
        raise FileNotFoundError(f"Config file not found: {path}")

    with open(config_file) as f:
        raw = yaml.safe_load(f) or {}

    cfg = AppConfig()

    if t := raw.get("tolino"):
        cfg.tolino = TolinoConfig(**{k: v for k, v in t.items() if k in TolinoConfig.__dataclass_fields__})

    if d := raw.get("display"):
        cfg.display = DisplayConfig(**{k: v for k, v in d.items() if k in DisplayConfig.__dataclass_fields__})

    if i := raw.get("image"):
        cfg.image = ImageConfig(**{k: v for k, v in i.items() if k in ImageConfig.__dataclass_fields__})

    if h := raw.get("homeassistant"):
        cfg.homeassistant = HomeAssistantConfig(**{k: v for k, v in h.items() if k in HomeAssistantConfig.__dataclass_fields__})

    if s := raw.get("schedule"):
        cfg.schedule = ScheduleConfig(**{k: v for k, v in s.items() if k in ScheduleConfig.__dataclass_fields__})

    if log := raw.get("logging"):
        cfg.log_level = log.get("level", "INFO")

    return cfg
