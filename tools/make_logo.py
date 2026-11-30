#!/usr/bin/env python3
"""Makes src/port/logo.c, the start-up screen's logo, from
docs/images/bmatarist-logo.svg (by Xavier Pichard, Akze:
https://github.com/akze-rulez/BMAtariST-Logo).

The SVG is drawn by rsvg-convert (librsvg: `brew install librsvg`, or the
librsvg2-bin package) at LOGO_W pixels wide, on white, and written as RGB565
pixels. The build doesn't run it: run it again after changing the logo.

    python3 tools/make_logo.py

This file is part of BMAtariST, a bare metal Atari ST emulator for the
Raspberry Pi. See LICENSE for licensing details.
"""

import os
import struct
import subprocess
import sys
import zlib

LOGO_W = 576  # of the menu's 640 pixels
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SVG = os.path.join(ROOT, 'docs', 'images', 'bmatarist-logo.svg')
OUT = os.path.join(ROOT, 'src', 'port', 'logo.c')


def decode_png(data):
    """Width, height, bytes a pixel and rows of an 8-bit RGB or RGBA PNG
    (rsvg-convert's)."""
    assert data[:8] == b'\x89PNG\r\n\x1a\n'
    pos, idat = 8, b''
    while pos < len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        if kind == b'IHDR':
            w, h, depth, colour, _, _, interlace = struct.unpack('>IIBBBBB', body)
            assert depth == 8 and colour in (2, 6) and interlace == 0, 'not 8-bit RGB(A)'
            bpp = 4 if colour == 6 else 3
        elif kind == b'IDAT':
            idat += body
        pos += 12 + length
    raw, stride, rows, prev = zlib.decompress(idat), w * bpp, [], bytearray(w * bpp)
    for y in range(h):
        kind, line = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if kind == 1:
                line[i] = (line[i] + a) & 255
            elif kind == 2:
                line[i] = (line[i] + b) & 255
            elif kind == 3:
                line[i] = (line[i] + (a + b) // 2) & 255
            elif kind == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line)
        prev = line
    return w, h, bpp, rows


def main():
    png = subprocess.run(['rsvg-convert', '-w', str(LOGO_W), '-b', 'white', SVG],
                         check=True, capture_output=True).stdout
    w, h, bpp, rows = decode_png(png)
    pixels = []
    for line in rows:
        for x in range(w):
            r, g, b = line[x * bpp], line[x * bpp + 1], line[x * bpp + 2]
            pixels.append(((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3))
    with open(OUT, 'w') as f:
        f.write('/*\n * logo.c - the start-up screen\'s logo, made by tools/make_logo.py from\n'
                ' * docs/images/bmatarist-logo.svg. Don\'t edit it: run the script.\n *\n'
                ' * The logo is by Xavier Pichard (Akze), made for BMAtariST and used with\n'
                ' * permission: https://github.com/akze-rulez/BMAtariST-Logo\n */\n\n'
                '#include <stdint.h>\n\n')
        f.write('const int bmatarist_logo_w = %d;\nconst int bmatarist_logo_h = %d;\n\n' % (w, h))
        f.write('/* RGB565, %d x %d, row by row. */\nconst uint16_t bmatarist_logo[%d] = {\n' % (w, h, w * h))
        for i in range(0, len(pixels), 12):
            f.write('\t' + ', '.join('0x%04x' % p for p in pixels[i:i + 12]) + ',\n')
        f.write('};\n')
    print('wrote %s (%d x %d)' % (os.path.relpath(OUT, ROOT), w, h))


if __name__ == '__main__':
    sys.exit(main())
