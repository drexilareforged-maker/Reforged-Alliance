# [ringfsr] Range rings that move under FSR 3 leave no dots behind them (Ranges::Mark, render/ranges.cpp). Drives the renderer's viewer, not a game:
#   ringfsr.py <moho64view.exe> <init.lua> <a new folder for the pictures>        (Python with numpy and PIL; take a game slot first)
# A commander's rings walk over dark ground for 120 frames, at Performance, Quality and full size, as it is and with --range-trails (as it was). The true line
# is the same frame without FSR; counted are ring-coloured pixels more than 4 from it, over the last 20 frames. The fault gave 237, 420 and 564 a frame on
# average (1600x900, RTX 3080), the repair 0. "FAIL" where the repair leaves over 20, or where the old way shows under 100 (the scene then proves nothing).
import os, subprocess, sys
import numpy as np
from PIL import Image, ImageFilter
exe, init, out = sys.argv[1:4]
def run(name, *more):
    folder = os.path.join(out, name)
    os.makedirs(folder)
    subprocess.run([exe, "--init", init, "--map", "/maps/SCMP_009/SCMP_009.scmap", "--size", "1600x900", "--noicons", "--time-of-day", "15", "--sun", "0.15", "--sky", "0.15",
                    "--cam", "760,250,42,77,0", "--range-commander", "--range-walk", "0.03,0.03", "--frames", "120", "--shots", "1",
                    "--screenshot", os.path.join(folder, "p.png"), *more], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300, check=True)
    def ring(n):
        a = np.asarray(Image.open(os.path.join(folder, f"p_{n:04d}.png")).convert("RGB").crop((0, 0, 1600, 720))).astype(int)
        r, g, b = a[..., 0], a[..., 1], a[..., 2]
        return (np.minimum(r, g) - b > 40) | (r - np.maximum(g, b) > 40)
    return [ring(n) for n in range(100, 120)]
near = [np.asarray(Image.fromarray((m * 255).astype("uint8")).filter(ImageFilter.MaxFilter(9))) > 0 for m in run("true")]
bad = 0
for share in ("0.5", "0.67", "1"):
    now, before = (np.mean([(m & ~t).sum() for m, t in zip(run(share + name, "--fsr3", "--fsr", share, *more), near)]) for name, more in (("", ()), ("-trails", ("--range-trails",))))
    good = now <= 20 and before >= 100
    bad += not good
    print(f"TEST {'ok  ' if good else 'FAIL'} FSR 3 at {share}: {now:.0f} stray pixels a frame, {before:.0f} as it was")
print(f"TEST done: {bad} failed")
sys.exit(bad)
