# [fsrmarks] What the interface lays into the scene leaves no dots behind under FSR 3 when it moves (OverlayMarks, render/overlay_marks.cpp): the see-through
# building at the cursor with its site's outline, the disc of an aimed nuke, and the brackets round moving units. Drives the renderer's viewer, not a game:
#   overlayfsr.py <moho64view.exe> <init.lua> <a new folder for the pictures>        (Python with numpy and PIL; take a game slot first)
# Each scene plays 120 frames over dark ground, at Performance, Quality and full size, as it is and with --overlay-trails (as it was). The true place is the same
# frame without FSR; counted are pixels of the thing's colour more than 4 from it, over the last 20 frames. "FAIL" where the repair leaves more than a tenth of the
# old way's, or where the old way shows under 30, the disc 8 (the scene then proves nothing).
# The brackets do not leave dots so much as smear and go dim: there the share of the true bracket's pixels that still have its colour is measured, and must be at
# least 0.6 and a fifth more than the old way's.
import os, subprocess, sys
import numpy as np
from PIL import Image, ImageFilter
exe, init, out = sys.argv[1:4]
only = sys.argv[4:]
SCENES = {
    "ghost": (["--ghost", "ueb0101,752,244,8,8", "--overlay-walk", "0.05,0.03"], lambda r, g, b: (g - np.maximum(r, b) > 40)),
    "jumps": (["--ghost", "ueb0101,752,244,8,8", "--overlay-walk", "1,0", "--overlay-step", "6"], lambda r, g, b: (g - np.maximum(r, b) > 40)),
    "disc": (["--cursor-disc", "748,240,12,/textures/ui/common/game/AreaTargetDecal/nuke_icon_small.dds", "--overlay-walk", "0.2,0.1"], lambda r, g, b: (r > 90)),
    "brackets": (["--tracks-test", "UEL0201=12", "--select-units"], lambda r, g, b: (np.minimum(g, b) - r > 60)),
}
def run(name, scene, *more):
    folder = os.path.join(out, name)
    os.makedirs(folder)
    subprocess.run([exe, "--init", init, "--map", "/maps/SCMP_009/SCMP_009.scmap", "--size", "1600x900", *([] if scene == "brackets" else ["--noicons"]), "--time-of-day", "15", "--sun", "0.15", "--sky", "0.15",
                    "--cam", "760,250,42,77,0", *SCENES[scene][0], "--frames", "120", "--shots", "1",
                    "--screenshot", os.path.join(folder, "p.png"), *more], stdout=open(os.path.join(folder, "log.txt"), "w"), stderr=subprocess.STDOUT, timeout=300, check=True)
    def seen(n):
        a = np.asarray(Image.open(os.path.join(folder, f"p_{n:04d}.png")).convert("RGB").crop((0, 0, 1600, 720))).astype(int)
        return SCENES[scene][1](a[..., 0], a[..., 1], a[..., 2])
    got = [seen(n) for n in range(100, 120)]
    for n in range(1, 121):  # (4 MB each: only one of each run is kept to look at)
        p = os.path.join(folder, f"p_{n:04d}.png")
        if n != 110 and os.path.exists(p): os.remove(p)
    return got
bad = 0
for scene in only or SCENES:
    true = run(scene + "-true", scene)
    near = [np.asarray(Image.fromarray((m * 255).astype("uint8")).filter(ImageFilter.MaxFilter(9))) > 0 for m in true]
    print(f"{scene}: {np.mean([m.sum() for m in true]):.0f} pixels of it a frame")
    for share in ("0.5", "0.67", "1") if scene == "brackets" else ():
        now, before = (np.mean([(m & t).sum() / max(t.sum(), 1) for m, t in zip(run(f"{scene}-{share}{name}", scene, "--fsr3", "--fsr", share, *more), true)])
                       for name, more in (("", ()), ("-trails", ("--overlay-trails",))))
        good = now >= 0.6 and now >= before + 0.2
        bad += not good
        print(f"TEST {'ok  ' if good else 'FAIL'} {scene}, FSR 3 at {share}: {now:.2f} of the brackets there, {before:.2f} as it was", flush=True)
    for share in ("0.5", "0.67", "1") if scene != "brackets" else ():
        now, before = (np.mean([(m & ~t).sum() for m, t in zip(run(f"{scene}-{share}{name}", scene, "--fsr3", "--fsr", share, *more), near)])
                       for name, more in (("", ()), ("-trails", ("--overlay-trails",))))
        good = now <= before * 0.1 and before >= (8 if scene == "disc" else 30)
        bad += not good
        print(f"TEST {'ok  ' if good else 'FAIL'} {scene}, FSR 3 at {share}: {now:.1f} stray pixels a frame, {before:.1f} as it was", flush=True)
print(f"TEST done: {bad} failed")
sys.exit(bad)
