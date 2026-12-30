# (TODO 154) judges the pictures of horizon154.lua: horizon154.py <folder> <first name>. The pixels of the far wall's rows (120 to 280 of 720)
# that go to and fro between neighbouring frames, by more than 10 of 255; the fault gave 2,600 to 7,500 of them, the picture as it should be 0 to 10. For SCMP_009: on a map with other ground in those rows the count says nothing
import collections, glob, re, sys
import numpy as np
from PIL import Image, ImageFilter
# (TODO 154, the turn: horizon154.lua with /edge154_turn) horizon154.py turn <folder> <first name> <the game's log>. The walls' pixels (their places from the
# log) that are darker or lighter by more than a quarter with the fog of war than with it lifted, one view at a time
def Turn(folder, first, log):
    walls = collections.defaultdict(list)
    for n, places in re.findall(r"WALL (\d+) \d+((?: [-\d.,]+)*)", open(log, encoding="utf-8", errors="replace").read()):
        walls[int(n)].append([p != "-" and tuple(map(float, p.split(","))) for p in places.split()])
    def Light(f): return np.asarray(Image.open(f).convert("L").filter(ImageFilter.BoxBlur(1))).astype(float)
    bad = seen = 0
    for n in sorted(walls):
        free, fog = (Light(f"{folder}/{first}-{s}_{n:02d}.png") for s in ("free", "fog"))
        mask = np.zeros(free.shape, bool)
        for edge in walls[n]:
            for (x0, t0, f0), (x1, t1, f1) in ((min(p, q), max(p, q)) for p, q in zip(edge, edge[1:]) if p and q):
                for x in range(max(int(x0), 0), min(int(x1), free.shape[1])):
                    k = (x - x0) / (x1 - x0)
                    mask[max(int(t0 + (t1 - t0) * k), 0):max(int(f0 + (f1 - f0) * k), 0), x] = True
        off = int((mask & ((fog < 0.75 * free) | (free < 0.75 * fog))).sum())
        seen += int(mask.sum())
        bad += off > 200
        print("FAIL" if off > 200 else "ok  ", n, off, "of", int(mask.sum()))
    print(f"done: {bad} failed of {len(walls)}")
    sys.exit(bad > 0 or seen < 100000)
if sys.argv[1] == "turn": Turn(*sys.argv[2:5])
series = collections.defaultdict(list)
for f in sorted(glob.glob(f"{sys.argv[1]}/{sys.argv[2]}-t1*[12]_*.png")): series[re.sub(r"_\d+\.png$", "", f)].append(f)
bad = 0
for name, files in series.items():
    a = [np.asarray(Image.open(f).convert("L"))[120:280].astype(int) for f in files]
    d = [q - p for p, q in zip(a, a[1:])]
    n = int(np.any([((p > 10) & (q < -10)) | ((p < -10) & (q > 10)) for p, q in zip(d, d[1:])], 0).sum())
    bad += n > 200
    print("FAIL" if n > 200 else "ok  ", re.split(r"[\\/]", name)[-1], n)
print(f"done: {bad} failed of {len(series)}")
sys.exit(bad > 0 or not series)
