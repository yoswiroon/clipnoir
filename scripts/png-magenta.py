#!/usr/bin/env python3
"""Inspect stored RGB colours in 8-bit, non-interlaced RGB/RGBA PNGs."""
from collections import Counter
import re
import struct
import sys
import zlib


def read_colors(path):
    with open(path, 'rb') as source:
        data = source.read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError('invalid PNG')
    offset = 8
    compressed = bytearray()
    header = None
    ended = False
    profile = "none"
    while offset < len(data):
        length, = struct.unpack_from('>I', data, offset)
        kind = data[offset + 4:offset + 8]
        body = data[offset + 8:offset + 8 + length]
        crc, = struct.unpack_from('>I', data, offset + 8 + length)
        if zlib.crc32(kind + body) & 0xffffffff != crc:
            raise ValueError('invalid CRC')
        if kind == b'IHDR':
            header = struct.unpack('>IIBBBBB', body)
        elif kind == b'iCCP':
            name, separator, payload = body.partition(b'\0')
            if not separator or not 1 <= len(name) <= 79 or len(payload) < 2 or payload[0] != 0:
                raise ValueError('invalid ICC profile')
            profile = name.decode('latin-1')
            if any(ord(character) < 32 or 127 <= ord(character) <= 160 for character in profile):
                raise ValueError('invalid ICC profile name')
            zlib.decompress(payload[1:])
        elif kind == b'IDAT':
            compressed.extend(body)
        elif kind == b'IEND':
            ended = True
            break
        offset += length + 12
    if header is None or not ended:
        raise ValueError('incomplete PNG')
    width, height, depth, color, compression, filtering, interlace = header
    if depth != 8 or color not in (2, 6) or compression or filtering or interlace or not width or not height:
        raise ValueError('unsupported PNG format')
    channels = 3 if color == 2 else 4
    stride = width * channels
    raw = zlib.decompress(compressed)
    if len(raw) != height * (stride + 1):
        raise ValueError('invalid image size')
    previous = bytearray(stride)
    colors = Counter()
    for y in range(height):
        start = y * (stride + 1)
        filter_type = raw[start]
        row = bytearray(raw[start + 1:start + 1 + stride])
        if filter_type > 4:
            raise ValueError('unsupported filter')
        for i in range(stride):
            left = row[i - channels] if i >= channels else 0
            above = previous[i]
            corner = previous[i - channels] if i >= channels else 0
            predictor = 0
            if filter_type == 1:
                predictor = left
            elif filter_type == 2:
                predictor = above
            elif filter_type == 3:
                predictor = (left + above) // 2
            elif filter_type == 4:
                p = left + above - corner
                distances = (abs(p - left), abs(p - above), abs(p - corner))
                predictor = (left, above, corner)[distances.index(min(distances))]
            row[i] = (row[i] + predictor) & 255
        for i in range(0, stride, channels):
            colors[tuple(row[i:i + 3])] += 1
        previous = row
    return colors, width * height, profile


def main(args):
    if len(args) == 2 and args[0] == 'dominant':
        colors, total, profile = read_colors(args[1])
        color, count = colors.most_common(1)[0]
        target = '#' + ''.join(f'{channel:02X}' for channel in color)
        print(f'target={target} share={count / total:.8f} icc={profile}')
    elif len(args) == 3 and args[0] == 'ratio' and re.fullmatch(r'#[0-9a-fA-F]{6}', args[2]):
        target = tuple(int(args[2][i:i + 2], 16) for i in (1, 3, 5))
        colors, total, _ = read_colors(args[1])
        count = sum(count for color, count in colors.items()
                    if all(abs(a - b) <= 8 for a, b in zip(color, target)))
        print(f'{count / total:.8f}')
    else:
        raise ValueError('expected dominant <png> or ratio <png> <#RRGGBB>')


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except (OSError, ValueError, IndexError, struct.error, zlib.error):
        sys.exit(1)
