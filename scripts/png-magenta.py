#!/usr/bin/env python3
"""Count magenta in 8-bit RGB/RGBA non-interlaced PNGs; stdlib only."""
import struct
import sys
import zlib


def ratio(path):
    with open(path, 'rb') as source:
        data = source.read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError('invalid PNG')
    offset = 8
    compressed = bytearray()
    header = None
    ended = False
    while offset < len(data):
        length, = struct.unpack_from('>I', data, offset)
        kind = data[offset + 4:offset + 8]
        body = data[offset + 8:offset + 8 + length]
        crc, = struct.unpack_from('>I', data, offset + 8 + length)
        if zlib.crc32(kind + body) & 0xffffffff != crc:
            raise ValueError('invalid CRC')
        if kind == b'IHDR':
            header = struct.unpack('>IIBBBBB', body)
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
    count = 0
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
            if row[i] >= 247 and row[i + 1] <= 8 and row[i + 2] >= 247 and (channels == 3 or row[i + 3] >= 247):
                count += 1
        previous = row
    return count / (width * height)


if __name__ == '__main__':
    try:
        print(f'{ratio(sys.argv[1]):.8f}')
    except (OSError, ValueError, IndexError, struct.error, zlib.error):
        sys.exit(1)
