"""Remove an entirely opaque RGBA8 PNG alpha channel without changing RGB samples.

Used only for technical App Store file-format compliance. Retain native originals.
No resize, crop, color correction, compositing or generated pixels are performed.
"""
import struct
import sys
import zlib
from pathlib import Path


def chunk(kind, data):
    # PNG chunks carry a big-endian length and a CRC covering type plus payload.
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def convert(source, destination):
    original = Path(source).read_bytes()
    assert original[:8] == b"\x89PNG\r\n\x1a\n"
    chunks = []
    offset = 8
    while offset < len(original):
        count = struct.unpack(">I", original[offset:offset + 4])[0]
        kind = original[offset + 4:offset + 8]
        data = original[offset + 8:offset + 8 + count]
        chunks.append((kind, data))
        offset += 12 + count
    header = chunks[0][1]
    width, height, depth, color, compression, filtering, interlace = struct.unpack(">IIBBBBB", header)
    assert depth == 8 and interlace == 0 and color in (2, 6)
    if color == 2:
        Path(destination).write_bytes(original)
        return
    raw = zlib.decompress(b"".join(data for kind, data in chunks if kind == b"IDAT"))
    stride = width * 4
    previous = bytearray(stride)
    output = bytearray()
    for row in range(height):
        # Undo PNG's byte prediction before inspecting alpha or copying RGB.
        # Each reconstructed row is also needed to decode the row beneath it.
        start = row * (stride + 1)
        method = raw[start]
        current = bytearray(raw[start + 1:start + stride + 1])
        for i in range(stride):
            # PNG predictors work on bytes. For RGBA8, the previous pixel's same
            # channel is four bytes back; the first pixel has no left neighbor.
            left = current[i - 4] if i >= 4 else 0
            up = previous[i]
            upper_left = previous[i - 4] if i >= 4 else 0
            if method == 0:
                predictor = 0
            elif method == 1:
                predictor = left
            elif method == 2:
                predictor = up
            elif method == 3:
                predictor = (left + up) // 2
            else:
                assert method == 4
                # Paeth picks the neighbor nearest its linear estimate, not the
                # estimate itself. The ordered list also preserves its tie order.
                estimate = left + up - upper_left
                distances = [abs(estimate - left), abs(estimate - up), abs(estimate - upper_left)]
                predictor = [left, up, upper_left][distances.index(min(distances))]
            current[i] = (current[i] + predictor) & 255
        assert all(value == 255 for value in current[3::4]), "Nonopaque pixels require investigation"
        # Re-encode with filter 0 and three channels; decoded RGB values survive
        # unchanged, and nonopaque input is rejected rather than composited.
        output.append(0)
        for i in range(0, stride, 4):
            output.extend(current[i:i + 3])
        previous = current
    result = bytearray(original[:8])
    written = False
    for kind, data in chunks:
        if kind == b"IHDR":
            data = struct.pack(">IIBBBBB", width, height, 8, 2, compression, filtering, interlace)
        if kind == b"IDAT":
            if written:
                continue
            data = zlib.compress(output, 6)
            written = True
        result.extend(chunk(kind, data))
    Path(destination).write_bytes(result)


if __name__ == "__main__":
    convert(sys.argv[1], sys.argv[2])
