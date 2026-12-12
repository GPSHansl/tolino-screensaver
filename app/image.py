"""Image processing for e-ink displays."""

import logging

import numpy as np
from PIL import Image, ImageEnhance

logger = logging.getLogger(__name__)


def process_for_eink(
    img: Image.Image,
    width: int,
    height: int,
    rotation: int = 0,
    grayscale: bool = True,
    dither: str = "floyd-steinberg",
    gray_levels: int = 16,
    contrast: float = 1.5,
) -> Image.Image:
    """Process an image for optimal e-ink display."""
    logger.info("Processing image: %dx%d -> %dx%d, dither=%s",
                img.width, img.height, width, height, dither)

    if rotation:
        img = img.rotate(rotation, expand=True)

    img = _resize_and_crop(img, width, height)

    if grayscale:
        img = img.convert("L")

    if contrast != 1.0:
        enhancer = ImageEnhance.Contrast(img)
        img = enhancer.enhance(contrast)

    if dither == "floyd-steinberg" and grayscale:
        img = _floyd_steinberg_dither(img, gray_levels)
    elif dither == "bw":
        img = img.convert("1")

    return img


def _resize_and_crop(img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    """Resize image to fill target dimensions, cropping if needed."""
    src_ratio = img.width / img.height
    tgt_ratio = target_w / target_h

    if src_ratio > tgt_ratio:
        # Source is wider: scale by height, crop width
        new_h = target_h
        new_w = int(img.width * (target_h / img.height))
    else:
        # Source is taller: scale by width, crop height
        new_w = target_w
        new_h = int(img.height * (target_w / img.width))

    img = img.resize((new_w, new_h), Image.LANCZOS)

    left = (new_w - target_w) // 2
    top = (new_h - target_h) // 2
    img = img.crop((left, top, left + target_w, top + target_h))

    return img


def _floyd_steinberg_dither(img: Image.Image, levels: int = 16) -> Image.Image:
    """Apply Floyd-Steinberg dithering for N gray levels."""
    arr = np.array(img, dtype=np.float64)
    h, w = arr.shape
    step = 255.0 / (levels - 1)

    for y in range(h):
        for x in range(w):
            old_val = arr[y, x]
            new_val = round(old_val / step) * step
            new_val = max(0.0, min(255.0, new_val))
            arr[y, x] = new_val
            error = old_val - new_val

            if x + 1 < w:
                arr[y, x + 1] += error * 7.0 / 16.0
            if y + 1 < h:
                if x - 1 >= 0:
                    arr[y + 1, x - 1] += error * 3.0 / 16.0
                arr[y + 1, x] += error * 5.0 / 16.0
                if x + 1 < w:
                    arr[y + 1, x + 1] += error * 1.0 / 16.0

    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="L")
