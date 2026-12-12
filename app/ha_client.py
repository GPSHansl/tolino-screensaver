"""Home Assistant API client for fetching screensaver images."""

import logging
from io import BytesIO

import requests
from PIL import Image

logger = logging.getLogger(__name__)


class HomeAssistantClient:
    def __init__(self, base_url: str, token: str = ""):
        self.base_url = base_url.rstrip("/")
        self.token = token
        self._session = requests.Session()
        if token:
            self._session.headers["Authorization"] = f"Bearer {token}"

    def fetch_image_from_url(self, url: str) -> Image.Image:
        """Fetch an image from any URL (HA local file, camera snapshot, etc.)."""
        full_url = url if url.startswith("http") else f"{self.base_url}{url}"
        logger.info("Fetching image from %s", full_url)

        resp = self._session.get(full_url, timeout=30)
        resp.raise_for_status()

        return Image.open(BytesIO(resp.content))

    def get_camera_snapshot(self, entity_id: str) -> Image.Image:
        """Get a snapshot from a camera entity via the HA API."""
        url = f"{self.base_url}/api/camera_proxy/{entity_id}"
        logger.info("Getting camera snapshot: %s", entity_id)

        resp = self._session.get(url, timeout=30)
        resp.raise_for_status()

        return Image.open(BytesIO(resp.content))

    def call_service(self, domain: str, service: str, data: dict | None = None) -> dict:
        """Call a Home Assistant service (e.g., to trigger image generation)."""
        url = f"{self.base_url}/api/services/{domain}/{service}"
        logger.info("Calling service: %s.%s", domain, service)

        resp = self._session.post(url, json=data or {}, timeout=30)
        resp.raise_for_status()

        return resp.json()

    def get_states(self, entity_id: str) -> dict:
        """Get the state of an entity."""
        url = f"{self.base_url}/api/states/{entity_id}"
        resp = self._session.get(url, timeout=15)
        resp.raise_for_status()
        return resp.json()
