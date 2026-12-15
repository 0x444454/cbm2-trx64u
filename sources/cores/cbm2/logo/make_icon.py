#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Convert the approved 32x32 PNG to the TRX64 RGB565 menu tile (requires Pillow)."""
from pathlib import Path
import struct
from PIL import Image

root = Path(__file__).resolve().parent
with Image.open(root / "icon.png") as source:
    image = source.convert("RGB")
    if image.size != (32, 32):
        raise ValueError("Expected a 32x32 icon")
    data = b"".join(struct.pack("<H", ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)) for r, g, b in image.getdata())
(root / "icon.rgb565").write_bytes(data)
