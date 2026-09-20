#!/usr/bin/env python3
"""
bin2logisim.py — Converts a flat binary file (produced by objcopy -O binary)
into Logisim Evolution's "v2.0 raw" hex text format, one 32-bit little-endian
word per line.

Usage: python3 bin2logisim.py input.bin output.txt
"""
import sys

def main():
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <input.bin> <output.txt>", file=sys.stderr)
        sys.exit(1)

    in_path, out_path = sys.argv[1], sys.argv[2]

    with open(in_path, "rb") as f:
        data = f.read()

    # Pad to a multiple of 4 bytes with zeros, in case the binary
    # doesn't end on a word boundary
    remainder = len(data) % 4
    if remainder != 0:
        data += b"\x00" * (4 - remainder)

    with open(out_path, "w") as f:
        f.write("v2.0 raw\n")
        for i in range(0, len(data), 4):
            word_bytes = data[i:i+4]
            # RISC-V is little-endian: byte 0 is the least significant byte
            word = int.from_bytes(word_bytes, byteorder="little")
            f.write(f"{word:08x}\n")

    n_words = len(data) // 4
    print(f"Wrote {n_words} words ({len(data)} bytes) to {out_path}")

if __name__ == "__main__":
    main()