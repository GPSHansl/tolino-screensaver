"""ADB controller for Tolino e-readers via adb binary."""

import logging
import subprocess
import time

logger = logging.getLogger(__name__)

TOLINO_MODELS = {
    "vision6": (1264, 1680),
    "vision5": (1264, 1680),
    "shine4": (1072, 1448),
    "shine3": (1072, 1448),
    "page2": (758, 1024),
    "epos3": (1440, 1920),
}


class TolinoController:
    def __init__(self, host: str, port: int = 5555,
                 screensaver_path: str = "/sdcard/screensaver/screen_saver.png",
                 timeout: float = 15.0):
        self.host = host
        self.port = port
        self.target = f"{host}:{port}"
        self.screensaver_path = screensaver_path
        self.timeout = timeout
        self._wifi_lock_ensured = False

    def _adb(self, *args: str, check: bool = True) -> str:
        cmd = ["adb", "-s", self.target, *args]
        logger.debug("Running: %s", " ".join(cmd))
        result = subprocess.run(
            cmd, capture_output=True, text=True, timeout=self.timeout
        )
        if check and result.returncode != 0:
            raise RuntimeError(f"adb {args[0]} failed: {result.stderr.strip()}")
        return result.stdout.strip()

    def connect(self) -> None:
        logger.info("Connecting to Tolino at %s", self.target)
        result = subprocess.run(
            ["adb", "connect", self.target],
            capture_output=True, text=True, timeout=self.timeout
        )
        output = result.stdout.strip()
        if "connected" not in output.lower() and "already" not in output.lower():
            raise RuntimeError(f"ADB connect failed: {output}")
        logger.info("Connected: %s", output)

    def disconnect(self) -> None:
        try:
            subprocess.run(
                ["adb", "disconnect", self.target],
                capture_output=True, text=True, timeout=5
            )
        except Exception:
            pass

    def ensure_wifi_stays_on(self) -> None:
        """Keep WiFi active during sleep so ADB stays reachable."""
        if self._wifi_lock_ensured:
            return
        # wifi_sleep_policy: 0=default, 1=when plugged in, 2=never sleep
        self._adb("shell", "settings", "put", "global",
                  "wifi_sleep_policy", "2", check=False)
        # Disable WiFi optimization that may disconnect in sleep
        self._adb("shell", "settings", "put", "global",
                  "wifi_networks_available_notification_on", "0", check=False)
        self._wifi_lock_ensured = True
        logger.info("WiFi sleep policy set to 'never'")

    def is_screen_on(self) -> bool:
        try:
            result = self._adb("shell", "dumpsys", "power", check=False)
            if "mWakefulness=" in result:
                return "Awake" in result
            if "mScreenOn=" in result:
                return "mScreenOn=true" in result
        except Exception as e:
            logger.warning("Could not determine screen state: %s", e)
        return False

    def wake(self) -> None:
        logger.info("Waking Tolino")
        self._adb("shell", "input", "keyevent", "KEYCODE_WAKEUP")
        time.sleep(2)

    def sleep(self) -> None:
        logger.info("Putting Tolino to sleep")
        self._adb("shell", "input", "keyevent", "KEYCODE_SLEEP")

    def push_image(self, local_path: str) -> None:
        remote_dir = "/".join(self.screensaver_path.split("/")[:-1])
        self._adb("shell", "mkdir", "-p", remote_dir, check=False)

        logger.info("Pushing image: %s -> %s", local_path, self.screensaver_path)
        self._adb("push", local_path, self.screensaver_path)
        logger.info("Image pushed")

    def update_screensaver(self, local_image_path: str, max_retries: int = 3) -> bool:
        """Full cycle: connect -> ensure wifi -> wake -> push -> sleep -> disconnect.

        KEYCODE_WAKEUP/SLEEP steuern das gesamte Geraet (CPU + Display),
        nicht nur das Display. Der Screensaver wird erst beim Einschlafen
        angezeigt. WiFi-Sleep-Policy wird auf 'never' gesetzt, damit ADB
        beim naechsten Zyklus erreichbar bleibt.
        """
        for attempt in range(1, max_retries + 1):
            try:
                self.connect()
                self.ensure_wifi_stays_on()
                self.wake()
                time.sleep(1)
                self.push_image(local_image_path)
                time.sleep(1)
                self.sleep()
                logger.info("Screensaver update complete")
                return True
            except Exception as e:
                logger.error("Attempt %d/%d failed: %s", attempt, max_retries, e)
                if attempt < max_retries:
                    wait = attempt * 5
                    logger.info("Retrying in %ds...", wait)
                    time.sleep(wait)
            finally:
                self.disconnect()

        logger.error("All %d attempts failed", max_retries)
        return False
