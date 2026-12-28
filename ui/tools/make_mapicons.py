#!/usr/bin/env py -3.12
"""[mapicons] (ours, 2026-12-27; wishes 181 and 188) Draws our own strategic icons, pixel by pixel, from the patterns below, and
writes them as uncompressed DDS. Nothing is read from the game or a mod.
  make_mapicons.py <folder for the .dds files> [<preview.png>]
The rules are those of the game's symbols: a frame that says the kind (hexagon: bot, square: structure, circle: experimental),
three white marks below for tier 3, a black glyph; grey is what the renderer paints in the player's colour. States: rest (black
edge), over (edge in the player's colour, white glyph), selected (two white pixels round the shape), selectedover."""
import os, struct, sys
from PIL import Image

GREY, BLACK, WHITE = (125, 125, 125, 255), (0, 0, 0, 255), (255, 255, 255, 255)

# name: (frame, glyph)
ICONS = {
 # the heavy tier 3 bots
 'icon_bot3_reforged_percival': ('bot', ["#####", "#####", "#####", ".###.", "..#.."]),
 'icon_bot3_reforged_brick':    ('bot', ["#######", "#######", "#######"]),
 # game enders
 'icon_structure3_reforged_salvation': ('structure', ["...#...", "..###..", "...#...", ".#...#.", "###.###", ".#...#."]),
 'icon_experimental_reforged_paragon': ('exp', ["....#....", ".#..#..#.", "..#...#..", "....#....", "##.###.##", "....#....", "..#...#..", ".#..#..#.", "....#...."]),
 'icon_experimental_reforged_yolona':  ('exp', ["...#...", "..###..", "..###..", "..###..", "..###..", "..###..", ".#####.", "##.#.##", "#..#..#"]),
 'icon_experimental_reforged_mavor':   ('exp', [".......#.", "......###", ".....###.", "....###..", "...###...", "..###....", ".#####...", "#######.."]),
 'icon_experimental_reforged_scathis': ('exp', ["##.......", "####.....", "..####...", "...#####.", "..#######", ".........", "##.###.##", "##.###.##"]),
 'icon_experimental_reforged_novax':   ('exp', ["#..#..#", "#.###.#", "#..#..#", ".......", "...#...", "..###..", ".#####.", "#######"]),
 'icon_experimental_reforged_satellite': ('exp', ["##.....##", "##..#..##", "##.###.##", "#########", "##.###.##", "##..#..##", "##.....##"]),
 # air
 'icon_experimental_reforged_czar':    ('exp', ["..#####..", ".#.....#.", "#..###..#", "#.#####.#", "#.#####.#", "#.#####.#", "#..###..#", ".#.....#.", "..#####.."]),
 'icon_experimental_reforged_ahwassa': ('exp', ["....#....", "...###...", "..#####..", ".#######.", "####.####", "##.....##"]),
 'icon_experimental_reforged_ripper':  ('exp', ["#.......#", "##..#..##", ".##.#.##.", "..#####..", "...###...", "..#.#.#..", "..#.#.#.."]),
 # land
 'icon_experimental_reforged_fatboy':  ('exp', ["..####...", "..#######", "..####...", ".........", "#########", "#.#.#.#.#", ".#######."]),
 'icon_experimental_reforged_monkeylord': ('exp', [".#.....#.", "#..#.#..#", "#.#####.#", ".#######.", "..#####..", ".#######.", "#..###..#", "#.......#"]),
 'icon_experimental_reforged_megalith': ('exp', ["#.#...#.#", "#.#...#.#", "###...###", ".#.....#.", ".#######.", "...###...", ".#######.", ".#.....#."]),
 'icon_experimental_reforged_colossus': ('exp', ["...###...", "....#....", "#########", "##.###.##", "#..###..#", "#..###..#", "..##.##..", "..##.##..", "..#...#.."]),
 'icon_experimental_reforged_ythotha': ('exp', ["#...#...#", "#..###..#", "##..#..##", ".#######.", "...###...", "...###...", "..#...#..", ".##...##."]),
 'icon_experimental_reforged_othuy':   ('exp', [".....##", "....##.", "...##..", "..#####", "....##.", "...##..", "..##...", ".##....", ".#....."]),
 # sea
 'icon_experimental_reforged_atlantis': ('exp', ["....##...", "....##...", ".#######.", "#########", "#########", ".#######."]),
 'icon_experimental_reforged_tempest': ('exp', ["...###...", "...#.#...", "...###...", "....#....", "#...#...#", "##..#..##", ".##.#.##.", "..#####..", "....#...."]),
}

def shape(frame, grow=0):
    """the frame's pixels (its edge with them), around (0, 0); grown by `grow` pixels"""
    out = set()
    for y in range(-12, 13):
        for x in range(-12, 13):
            if frame == 'exp': inside = x * x + y * y <= (6.5 + grow) ** 2
            elif frame == 'structure': inside = max(abs(x), abs(y)) <= 5 + grow
            elif frame == 'bot': inside = abs(y) <= 4 + grow and abs(x) + abs(y) <= 7 + grow
            if inside: out.add((x, y))
    return out

def inner(pixels):
    return {(x, y) for x, y in pixels if all((x + a, y + b) in pixels for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))}

def draw(frame, glyph, state):
    selected, over = state.startswith('selected'), state.endswith('over')
    img = {}
    body = shape(frame)
    fill = inner(body)
    if selected:   # white where the black edge was, and one more pixel round it
        for y in range(-13, 14):
            for x in range(-13, 14):
                if any((x + a, y + b) in body for a in (-1, 0, 1) for b in (-1, 0, 1) if a == 0 or b == 0): img[x, y] = GREY if over else WHITE
    else:
        for p in body: img[p] = GREY if over else BLACK
    for p in fill: img[p] = GREY
    w, h = max(len(r) for r in glyph), len(glyph)
    for j, row in enumerate(glyph):
        for i, c in enumerate(row):
            if c == '#':
                p = (i - w // 2, j - h // 2)
                if p not in fill: raise SystemExit('glyph over the edge of its frame: %s %s' % (glyph, p))
                img[p] = WHITE if over else BLACK
    if frame != 'exp':   # tier 3: three white marks on black below
        top = max(y for x, y in img)
        for k in range(2):
            for i in range(7): img[i - 3, top + 1 + k] = WHITE if i % 2 else BLACK
        for i in range(7): img[i - 3, top + 3] = BLACK
    # the canvas: the frame in the middle, even sizes as the game's (the renderer sets the middle by half the size)
    x0, y0 = min(x for x, y in img), min(y for x, y in img)
    W, H = max(x for x, y in img) - x0 + 2, max(y for x, y in img) - y0 + 1
    H += H % 2
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    for (x, y), c in img.items(): im.putpixel((x - x0, y - y0), c)
    return im

def dds(im):
    """an uncompressed 32-bit DDS (B, G, R, A), one level"""
    w, h = im.size
    head = struct.pack('<4s7I44x', b'DDS ', 124, 0x100f, h, w, w * 4, 0, 1) + struct.pack('<2I4s5I', 32, 0x41, b'\0' * 4, 32, 0xff0000, 0xff00, 0xff, 0xff000000)
    head += struct.pack('<5I', 0x1000, 0, 0, 0, 0)
    assert len(head) == 128
    r, g, b, a = im.split()
    return head + Image.merge('RGBA', (b, g, r, a)).tobytes()

STATES = ('rest', 'over', 'selected', 'selectedover')
if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, (frame, glyph) in ICONS.items():
        for s in STATES:
            with open(os.path.join(out, name + '_' + s + '.dds'), 'wb') as f: f.write(dds(draw(frame, glyph, s)))
    print(len(ICONS), 'icons,', len(ICONS) * 4, 'files')
    if len(sys.argv) > 2:
        cols = ((60, 120, 255), (230, 40, 30), (240, 220, 40), (40, 60, 90))
        pv = Image.new('RGB', (len(ICONS) * 24, len(STATES) * 24 + 48), (92, 100, 74))
        for i, (name, (frame, glyph)) in enumerate(ICONS.items()):
            for j in range(6):
                im = draw(frame, glyph, STATES[j] if j < 4 else 'rest').copy()
                col = cols[0] if j < 4 else cols[j - 2]
                im.putdata([(*col, a) if (r, g, b) == GREY[:3] else (r, g, b, a) for r, g, b, a in im.get_flattened_data()])
                pv.paste(im, (i * 24 + 3, j * 24 + 2), im)
        pv.resize((pv.width * 4, pv.height * 4), Image.NEAREST).save(sys.argv[2])
