"""
Open and display a raw RGB888 image.

Expected raw format:
  - no header or padding
  - 3 bytes per pixel in red, green, blue order
  - pixels stored left-to-right, then top-to-bottom
"""

from pathlib import Path
from tkinter import Tk, filedialog

from PIL import Image


DEFAULT_HSIZE = 640
DEFAULT_VSIZE = 480
BYTES_PER_PIXEL = 3


def prompt_int(prompt: str, default: int) -> int:
    while True:
        value = input(f"{prompt} [{default}]: ").strip()
        if not value:
            return default

        try:
            number = int(value)
        except ValueError:
            print("Please enter a whole number.")
            continue

        if number <= 0:
            print("Please enter a positive number.")
            continue

        return number


def prompt_raw_path() -> Path:
    root = Tk()
    root.withdraw()
    root.attributes("-topmost", True)

    try:
        selected_path = filedialog.askopenfilename(
            parent=root,
            title="Select a raw RGB888 image",
            filetypes=[
                ("Raw image files", "*.raw"),
                ("All files", "*.*"),
            ],
        )
    finally:
        root.destroy()

    if not selected_path:
        raise SystemExit("No raw file selected. Display canceled.")

    return Path(selected_path)


def parse_rgb888(raw_path: Path, hsize: int, vsize: int) -> Image.Image:
    """Require a whole, unpadded frame before interpreting the byte order."""
    raw_data = raw_path.read_bytes()
    expected_size = hsize * vsize * BYTES_PER_PIXEL

    if len(raw_data) != expected_size:
        raise SystemExit(
            f"Invalid raw file size: expected {expected_size:,} bytes for "
            f"{hsize} x {vsize} RGB888, but found {len(raw_data):,} bytes."
        )

    return Image.frombytes("RGB", (hsize, vsize), raw_data)


def main() -> None:
    print("Raw RGB888 Image Viewer")
    raw_path = prompt_raw_path()
    hsize = prompt_int("Horizontal size H", DEFAULT_HSIZE)
    vsize = prompt_int("Vertical size V", DEFAULT_VSIZE)
    image = parse_rgb888(raw_path, hsize, vsize)

    print(f"Displaying: {raw_path}")
    print(f"Resolution: H={hsize}, V={vsize}")
    image.show(title=f"{raw_path.name} - {hsize}x{vsize} RGB888")


if __name__ == "__main__":
    main()
