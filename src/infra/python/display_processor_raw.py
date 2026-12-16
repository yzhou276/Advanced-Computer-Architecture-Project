"""Display a 640 x 480 raw output from the grayscale and Sobel processor."""

import argparse
from pathlib import Path


WIDTH = 640
HEIGHT = 480
FRAME_BYTES = WIDTH * HEIGHT


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--type", choices=("gray", "sobel", "edge"), required=True)
    parser.add_argument("--raw_binary_path", type=Path, required=True, help="Input raw frame")
    parser.add_argument("--output_image", type=Path, help="Optional PNG output path")
    args = parser.parse_args()

    if args.output_image is not None and args.output_image.suffix.lower() != ".png":
        parser.error("--output_image must have a .png extension")

    try:
        with args.raw_binary_path.open("rb") as source:
            # Read one extra byte to detect trailing data without loading it all.
            pixels = source.read(FRAME_BYTES + 1)
        if len(pixels) > FRAME_BYTES:
            parser.error(f"expected exactly {FRAME_BYTES:,} raw bytes, found more")
        if len(pixels) != FRAME_BYTES:
            parser.error(f"expected exactly {FRAME_BYTES:,} raw bytes, found {len(pixels):,}")
    except OSError as error:
        parser.exit(1, f"Error reading raw frame: {error}\n")

    try:
        from PIL import Image
    except ImportError:
        parser.exit(1, "Pillow is required. Install it with python -m pip install Pillow.\n")

    # Preserve the processor's byte values for all three output types.
    with Image.frombytes("L", (WIDTH, HEIGHT), pixels) as image:
        try:
            if args.output_image is not None:
                if args.output_image.exists() and args.output_image.samefile(args.raw_binary_path):
                    parser.error("--output_image must differ from --raw_binary_path")
                image.save(args.output_image, format="PNG")
                print(f"Saved PNG to {args.output_image}")
            image.show(title=f"{args.type} - {args.raw_binary_path.name}")
        except OSError as error:
            parser.exit(1, f"Error displaying or saving image: {error}\n")


if __name__ == "__main__":
    main()
