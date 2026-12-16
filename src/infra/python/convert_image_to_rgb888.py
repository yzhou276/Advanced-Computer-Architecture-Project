"""
Convert a JPG or PNG image to an H by V RGB888 image.

The script prompts for:
  - input JPG/PNG using a file-selection dialog
  - horizontal size H, default 640
  - vertical size V, default 480
  - output basename

Outputs:
  - <basename>_<H>x<V>_rgb888.png: viewable resized RGB image
  - <basename>_<H>x<V>_rgb888.raw: raw RGB888 bytes, row-major order
"""

from pathlib import Path
from tkinter import Tk, filedialog

from PIL import Image


DEFAULT_HSIZE = 640
DEFAULT_VSIZE = 480
SUPPORTED_EXTENSIONS = {".jpg", ".jpeg", ".png"}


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


def prompt_image_path() -> Path:
    root = Tk()
    root.withdraw()
    root.attributes("-topmost", True)

    try:
        selected_path = filedialog.askopenfilename(
            parent=root,
            title="Select a JPG or PNG image",
            filetypes=[
                ("Image files", "*.jpg *.jpeg *.png"),
                ("JPEG images", "*.jpg *.jpeg"),
                ("PNG images", "*.png"),
            ],
        )
    finally:
        root.destroy()

    if not selected_path:
        raise SystemExit("No image selected. Conversion canceled.")

    image_path = Path(selected_path)
    if image_path.suffix.lower() not in SUPPORTED_EXTENSIONS:
        raise SystemExit("Selected file must be a JPG or PNG image.")

    return image_path


def prompt_output_base(input_path: Path, hsize: int, vsize: int) -> Path:
    default_name = f"{input_path.stem}_{hsize}x{vsize}_rgb888"
    value = input(f"Output basename [{default_name}]: ").strip().strip('"')
    output_base = Path(value) if value else input_path.with_name(default_name)

    if output_base.suffix:
        output_base = output_base.with_suffix("")

    output_base.parent.mkdir(parents=True, exist_ok=True)
    return output_base


def convert_image(input_path: Path, hsize: int, vsize: int, output_base: Path) -> None:
    """Write a preview and packed RGB bytes from the same resized image."""
    with Image.open(input_path) as image:
        rgb_image = image.convert("RGB")
        resized_image = rgb_image.resize((hsize, vsize), Image.Resampling.LANCZOS)

    png_path = output_base.with_suffix(".png")
    raw_path = output_base.with_suffix(".raw")

    resized_image.save(png_path)
    raw_path.write_bytes(resized_image.tobytes())

    print(f"Saved RGB888 PNG: {png_path}")
    print(f"Saved raw RGB888 bytes: {raw_path}")
    print(f"Resolution: H={hsize}, V={vsize}")
    print(f"Raw byte count: {raw_path.stat().st_size} bytes")


def main() -> None:
    print("JPG/PNG to RGB888 Converter")
    input_path = prompt_image_path()
    hsize = prompt_int("Horizontal size H", DEFAULT_HSIZE)
    vsize = prompt_int("Vertical size V", DEFAULT_VSIZE)
    output_base = prompt_output_base(input_path, hsize, vsize)
    convert_image(input_path, hsize, vsize, output_base)


if __name__ == "__main__":
    main()
