"""Validate a 640 x 480 RGB888 PNG and print its corner pixels."""

import argparse
import struct
import sys
from pathlib import Path

from PIL import Image


WIDTH = 640
HEIGHT = 480
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def validate_png(path):
    """Validate the encoded pixel format and return a decoded RGB image."""
    with path.open("rb") as source:
        header = source.read(29)
        if len(header) != 29 or header[:16] != PNG_SIGNATURE + b"\0\0\0\rIHDR":
            raise ValueError("expected a PNG with an IHDR chunk")

        width, height, depth, color_type = struct.unpack(">IIBB", header[16:26])
        if (width, height) != (WIDTH, HEIGHT):
            raise ValueError(f"expected {WIDTH} x {HEIGHT} pixels, got {width} x {height}")
        # Inspect IHDR because the decoder can expose other PNG encodings as RGB.
        if (depth, color_type) != (8, 2):
            raise ValueError(
                f"expected RGB888 (8-bit truecolor), got bit depth {depth}, "
                f"PNG color type {color_type}"
            )

        source.seek(0)
        with Image.open(source, formats=["PNG"]) as image:
            if "transparency" in image.info:
                raise ValueError("expected opaque RGB888, found PNG transparency")
            if getattr(image, "is_animated", False):
                raise ValueError("expected a single PNG image, found animation")
            image.verify()

        # Reopen after verify() and force decoding to catch invalid pixel data.
        source.seek(0)
        with Image.open(source, formats=["PNG"]) as image:
            return image.copy()


def print_corner(image, label, x_start, y_start):
    """Print a 3 x 3 block of RGB tuples in row-major order."""
    print(f"{label} (x={x_start}..{x_start + 2}, y={y_start}..{y_start + 2})")
    for y in range(y_start, y_start + 3):
        pixels = [str(image.getpixel((x, y))) for x in range(x_start, x_start + 3)]
        print("  " + " ".join(pixels))


def main():
    """Run the command-line validator and return its exit status."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path, help="Path to the PNG file")
    args = parser.parse_args()

    try:
        image = validate_png(args.image)
    except (OSError, ValueError, SyntaxError, EOFError) as error:
        print(f"FAIL: {args.image}: {error}", file=sys.stderr)
        return 1

    with image:
        print(f"PASS: {args.image} is a {WIDTH} x {HEIGHT} RGB888 PNG")
        # Print opposite corners so orientation and RGB channel order can be checked.
        print_corner(image, "Top-left 3 x 3", 0, 0)
        print_corner(image, "Bottom-right 3 x 3", WIDTH - 3, HEIGHT - 3)
    return 0


if __name__ == "__main__":
    sys.exit(main())
