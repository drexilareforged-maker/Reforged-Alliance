# (TODO 327) judges the pictures of rim327.lua: rim327.py <folder> <first name> <the game's log> [<a picture of the strips with strong contrast>]. Each
# piece of the frame's glowing strip laid flat, the eight frames; "shapes": the places that differ from
# the picture without ray tracing otherwise than the strip 3 units along from them; "flicker": those that change over the frames. The fault gave up to 1,900 and
# 9,200 of them (1600x900), the picture as it should be up to 10 and 75
import glob, re, sys
import numpy as np
from PIL import Image
def Blur(a, s):  # (along the strip)
    r = int(3 * s) + 1
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2)
    p = np.pad(a, [(0, 0), (r, r), (0, 0)], mode="edge")
    return np.apply_along_axis(np.convolve, 1, p, k / k.sum(), "valid")
folder, first, log = sys.argv[1:4]
bad, views, sheet = 0, 0, []
for n, edge, distance, places in re.findall(r"STRIP (\d+) (\d) (\d+)((?: -?[\d.]+,-?[\d.]+)+)", open(log, encoding="utf-8", errors="replace").read()):
    if any(v[0] == n for v in sheet): continue  # (the log has each line twice)
    files = sorted(glob.glob(f"{folder}/{first}-{int(n):02d}_[0-7].png")) + glob.glob(f"{folder}/{first}-{int(n):02d}_off.png")
    if len(files) < 9: print("FAIL", n, "no pictures"); bad += 1; continue
    p = np.array([tuple(map(float, q.split(","))) for q in places.split()]).reshape(-1, 2, 2)
    per = 8  # (samples a unit)
    long = int(32 * int(distance) / 40 * per)
    t = np.linspace(0, len(p) - 1.001, long); i = t.astype(int); f = (t - i)[:, None, None]
    sides = p[i] * (1 - f) + p[i + 1] * f
    s = np.linspace(0, 1, 40)[:, None, None]
    at = sides[None, :, 0] * (1 - s) + sides[None, :, 1] * s
    x, y = at[..., 0].round().astype(int), at[..., 1].round().astype(int)
    flat = []
    for file in files:
        a = np.asarray(Image.open(file).convert("RGB")).astype(np.float32)
        seen = (x >= 0) & (y >= 0) & (x < a.shape[1]) & (y < a.shape[0])
        flat.append(Blur(a[y.clip(0, a.shape[0] - 1), x.clip(0, a.shape[1] - 1)], 2))
    flat, without = np.stack(flat[:8]), flat[8]
    mean = flat.mean(0)
    good = seen & (mean[..., 1] > 70)  # (not where the ground hides the strip)
    good &= Blur(good[..., None].astype(float), 24)[..., 0] > 0.98
    more = mean - without
    shape = np.abs(more - Blur(more, 24)).max(-1) * good
    flick = (flat.max(0) - flat.min(0)).max(-1) * good
    shapes, flicker = int((shape > 1.5).sum()), int((flick > 2).sum())
    views += good.sum() > 2000
    wrong = shapes > 50 or flicker > 200
    bad += wrong
    print("FAIL" if wrong else "ok  ", f"{int(n)} edge {edge} from {distance}: seen {int(good.sum()):6}, shapes {shapes:5} (most {shape.max():4.1f}), flicker {flicker:5} (most {flick.max():4.1f})")
    sheet.append((n, np.hstack([np.where(good[..., None], 128 + 8 * more, 0), np.repeat((flick * 20)[..., None], 3, 2)])))
if len(sys.argv) > 4 and sheet:
    wide = max(s.shape[1] for _, s in sheet)
    Image.fromarray(np.vstack([np.pad(s, [(0, 6), (0, wide - s.shape[1]), (0, 0)]) for _, s in sheet]).clip(0, 255).astype("uint8")).save(sys.argv[4])
print(f"done: {bad} failed; {views} strips seen")
sys.exit(bool(bad > 0 or views < 4))
