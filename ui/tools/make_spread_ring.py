# usage: py -3 ui/tools/make_spread_ring.py <out.dds>; makes ui/data/reforged/textures/spread_ring.dds: a clean ring (thin bright line + a soft inner glow + a faint fill),
# uncompressed 32-bit BGRA 512x512, no mips (ours, drawn by code; no game art)
import struct, math, sys
N = 512
px = bytearray()
for y in range(N):
    for x in range(N):
        dx, dy = (x + 0.5 - N / 2) / (N / 2), (y + 0.5 - N / 2) / (N / 2)
        r = math.sqrt(dx * dx + dy * dy)
        line = math.exp(-((r - 0.965) / 0.009) ** 2)
        glow = 0.10 * math.exp(-(0.965 - r) / 0.03) if r < 0.965 else 0.0
        fill = 0.0
        edge = 1.0 if r < 0.985 else max(0.0, 1 - (r - 0.985) / 0.015)
        a = min(1.0, line * 0.95 + glow + fill) * edge
        t = min(1.0, line)
        R, G, B = 255, int(150 + 80 * t), int(50 + 90 * t)
        px += bytes((B, G, R, int(a * 255)))
hdr = b'DDS ' + struct.pack('<7I', 124, 0x100F, N, N, N * 4, 0, 0) + b'\0' * 44
hdr += struct.pack('<8I', 32, 0x41, 0, 32, 0x00ff0000, 0x0000ff00, 0x000000ff, 0xff000000)
hdr += struct.pack('<5I', 0x1000, 0, 0, 0, 0)
assert len(hdr) == 128
open(sys.argv[1], 'wb').write(hdr + bytes(px))
print(len(hdr) + len(px))
