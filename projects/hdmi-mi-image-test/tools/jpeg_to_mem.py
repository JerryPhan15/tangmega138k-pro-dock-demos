#!/usr/bin/env python3
"""
Convert JPEG/PNG image to RGB565 byte stream for Gowin memory init files.

Outputs:
- .mem  : plain hex bytes, 1 byte/line
- .mi   : Gowin Memory Initialization format (with header)

Board design assumptions:
- Source image is resized to 160x120
- Each pixel uses RGB565 (2 bytes)
- Byte order in memory: low byte, then high byte
- Total payload region: 65536 bytes (rest padded with 0x00)
"""

from __future__ import annotations

import argparse
import pathlib
import sys


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Convert JPEG to Gowin .mem/.mi (RGB565).")
    parser.add_argument("input_image", type=pathlib.Path, help="Input JPEG/PNG file")
    parser.add_argument("output_mem", type=pathlib.Path, help="Output .mem file")
    parser.add_argument("--output-mi", type=pathlib.Path, default=None, help="Output .mi file (default: same stem as .mem)")
    parser.add_argument("--width", type=int, default=160, help="Resized width (default: 160)")
    parser.add_argument("--height", type=int, default=120, help="Resized height (default: 120)")
    parser.add_argument("--depth", type=int, default=65536, help="Total bytes in .mem (default: 65536)")
    parser.add_argument("--payload-bytes", type=int, default=512, help="Packet payload bytes (default: 512)")
    return parser.parse_args()


def rgb888_to_rgb565(r: int, g: int, b: int) -> int:
    r5 = (r >> 3) & 0x1F
    g6 = (g >> 2) & 0x3F
    b5 = (b >> 3) & 0x1F
    return (r5 << 11) | (g6 << 5) | b5


def main() -> int:
    args = parse_args()
    output_mi = args.output_mi if args.output_mi is not None else args.output_mem.with_suffix(".mi")

    try:
        from PIL import Image
    except ImportError:
        print("ERROR: Pillow is not installed. Run: pip install pillow", file=sys.stderr)
        return 2

    if args.width <= 0 or args.height <= 0 or args.depth <= 0:
        print("ERROR: width/height/depth must be positive integers.", file=sys.stderr)
        return 2

    if not args.input_image.exists():
        print(f"ERROR: input file not found: {args.input_image}", file=sys.stderr)
        return 2

    image = Image.open(args.input_image).convert("RGB")
    image = image.resize((args.width, args.height), Image.LANCZOS)

    raw_bytes = bytearray()
    for y in range(args.height):
        for x in range(args.width):
            r, g, b = image.getpixel((x, y))
            pix565 = rgb888_to_rgb565(r, g, b)
            raw_bytes.append(pix565 & 0xFF)         # low byte first
            raw_bytes.append((pix565 >> 8) & 0xFF)  # high byte

    frame_size = len(raw_bytes)
    if frame_size > args.depth:
        print(
            f"ERROR: frame bytes ({frame_size}) exceed mem depth ({args.depth}). "
            "Reduce resolution or increase depth.",
            file=sys.stderr,
        )
        return 2

    raw_bytes.extend([0] * (args.depth - frame_size))
    args.output_mem.parent.mkdir(parents=True, exist_ok=True)
    output_mi.parent.mkdir(parents=True, exist_ok=True)

    data_lines = [f"{byte:02X}" for byte in raw_bytes]
    args.output_mem.write_text("\n".join(data_lines) + "\n", encoding="ascii")

    mi_lines = [
        "#File_format=Hex",
        f"#Address_depth={args.depth}",
        "#Data_width=8",
        *data_lines,
        "",
    ]
    output_mi.write_text("\n".join(mi_lines), encoding="ascii")

    payload_bytes = max(1, args.payload_bytes)
    packets = (frame_size + payload_bytes - 1) // payload_bytes

    print("Done.")
    print(f"Input       : {args.input_image}")
    print(f"Output      : {args.output_mem}")
    print(f"Output MI   : {output_mi}")
    print(f"Resolution  : {args.width}x{args.height}")
    print(f"Frame bytes : {frame_size}")
    print(f"Packets     : {packets} (payload {payload_bytes} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
