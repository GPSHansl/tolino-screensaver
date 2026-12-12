"""Tolino Screensaver Updater - Main entry point."""

import logging
import signal
import sys
import tempfile
import time
from pathlib import Path

import schedule

from app.config import AppConfig, load_config
from app.ha_client import HomeAssistantClient
from app.image import process_for_eink
from app.tolino import TolinoController

logger = logging.getLogger("tolino-screensaver")

_running = True


def setup_logging(level: str) -> None:
    logging.basicConfig(
        level=getattr(logging, level.upper(), logging.INFO),
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S",
    )


def fetch_image(cfg: AppConfig, ha: HomeAssistantClient):
    """Fetch the screensaver image based on configured mode."""
    mode = cfg.image.mode

    if mode == "url":
        return ha.fetch_image_from_url(cfg.image.url)

    if mode == "screenshot":
        return _take_screenshot(cfg.image.screenshot_url, cfg.display.width,
                                cfg.display.height, cfg.image.screenshot_wait,
                                cfg.homeassistant.token)

    raise ValueError(f"Unknown image mode: {mode}")


def _take_screenshot(url: str, width: int, height: int, wait: int, token: str):
    """Take a screenshot of a web page using Playwright."""
    from PIL import Image
    from io import BytesIO

    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        raise RuntimeError(
            "Playwright not installed. Install with: pip install playwright && playwright install chromium"
        )

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        page = browser.new_page(viewport={"width": width, "height": height})

        if token:
            page.set_extra_http_headers({"Authorization": f"Bearer {token}"})

        page.goto(url, wait_until="networkidle")

        if wait > 0:
            page.wait_for_timeout(wait * 1000)

        screenshot = page.screenshot(full_page=False)
        browser.close()

    return Image.open(BytesIO(screenshot))


def update_cycle(cfg: AppConfig, ha: HomeAssistantClient) -> None:
    """Single update cycle: fetch image -> process -> push to Tolino."""
    logger.info("Starting update cycle")

    try:
        img = fetch_image(cfg, ha)
        logger.info("Image fetched: %dx%d", img.width, img.height)
    except Exception as e:
        logger.error("Failed to fetch image: %s", e)
        return

    try:
        img = process_for_eink(
            img,
            width=cfg.display.width,
            height=cfg.display.height,
            rotation=cfg.display.rotation,
            grayscale=cfg.display.grayscale,
            dither=cfg.display.dither,
            gray_levels=cfg.display.gray_levels,
            contrast=cfg.display.contrast,
        )
    except Exception as e:
        logger.error("Failed to process image: %s", e)
        return

    with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tmp:
        tmp_path = tmp.name
        img.save(tmp_path, "PNG")
        logger.info("Processed image saved: %s (%dx%d)", tmp_path, img.width, img.height)

    try:
        tolino = TolinoController(
            host=cfg.tolino.host,
            port=cfg.tolino.port,
            screensaver_path=cfg.tolino.screensaver_path,
        )
        success = tolino.update_screensaver(tmp_path)
        if success:
            logger.info("Update cycle complete")
        else:
            logger.error("Update cycle failed: could not push to Tolino")
    except Exception as e:
        logger.error("Failed to update Tolino: %s", e)
    finally:
        Path(tmp_path).unlink(missing_ok=True)


def main() -> None:
    global _running

    config_path = sys.argv[1] if len(sys.argv) > 1 else None
    cfg = load_config(config_path)
    setup_logging(cfg.log_level)

    logger.info("Tolino Screensaver Updater starting")
    logger.info("Tolino: %s:%d", cfg.tolino.host, cfg.tolino.port)
    logger.info("Display: %dx%d", cfg.display.width, cfg.display.height)
    logger.info("Image mode: %s", cfg.image.mode)
    logger.info("Update interval: %d min", cfg.schedule.interval_minutes)

    ha = HomeAssistantClient(cfg.homeassistant.url, cfg.homeassistant.token)

    def _shutdown(signum, frame):
        global _running
        logger.info("Shutting down...")
        _running = False

    signal.signal(signal.SIGTERM, _shutdown)
    signal.signal(signal.SIGINT, _shutdown)

    # Run immediately on start
    update_cycle(cfg, ha)

    schedule.every(cfg.schedule.interval_minutes).minutes.do(update_cycle, cfg, ha)

    while _running:
        schedule.run_pending()
        time.sleep(10)

    logger.info("Stopped")


if __name__ == "__main__":
    main()
