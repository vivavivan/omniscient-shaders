#!/usr/bin/env python3
"""Render offline previews of shader functions with the real Apple driver (gltest --render).

  tools/render_previews.py sky      -> build/previews/sky.png (5 times of day stacked)

Previews use identity view matrices, so "view space" == "player space" and uniforms like
sunPosition are given directly as player-space vectors.
"""
import math
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check  # noqa: E402  (reuses the OptiFine-like expander)

ROOT = check.ROOT
OUT = os.path.join(ROOT, "build", "previews")
IDENT = ",".join(str(float(i % 5 == 0)) for i in range(16))


def expand(path):
    ex = check.Expander({}, check.collect_options())
    return ex.build(path, check.gl_extensions())


def read_ppm(path):
    with open(path, "rb") as fh:
        data = fh.read()
    parts = data.split(b"\n", 3)
    w, h = map(int, parts[1].split())
    return w, h, parts[3]


def write_ppm(path, w, h, pix):
    with open(path, "wb") as fh:
        fh.write(b"P6\n%d %d\n255\n" % (w, h) + pix)


def sky():
    fsh = os.path.join(OUT, "sky_preview.fsh")
    with open(fsh, "w") as fh:
        fh.write(expand(os.path.join(ROOT, "tests", "sky_preview.fsh")))
    vsh = os.path.join(ROOT, "tests", "fullscreen.vsh")
    rows = []
    # (label, sun elevation in degrees); sun azimuth fixed at 90 deg (image x = 25%)
    for label, deg in [("noon", 65), ("afternoon", 25), ("sunset", 2), ("dusk", -4), ("night", -40)]:
        e = math.radians(deg)
        sun = (100 * math.cos(e), 100 * math.sin(e), 0.0)
        light = sun if deg > 0 else tuple(-x for x in sun)
        ppm = os.path.join(OUT, f"sky_{label}.ppm")
        args = [check.GLTEST_BIN, "--render", ppm, "720", "200", vsh, fsh,
                "sunPosition=%f,%f,%f" % sun, "shadowLightPosition=%f,%f,%f" % light,
                "upPosition=0,100,0", "gbufferModelViewInverse=" + IDENT,
                "cameraPosition=0,70,0", "frameTimeCounter=10", "rainStrength=0", "far=160",
                "fogColor=0.7,0.8,1.0"]
        r = subprocess.run(args, capture_output=True, text=True)
        if r.returncode != 0:
            sys.exit(r.stdout + r.stderr)
        rows.append(read_ppm(ppm))
    w = rows[0][0]
    sep = b"\xff\xff\xff" * w * 2
    pix = sep.join(r[2] for r in rows)
    h = sum(r[1] for r in rows) + 2 * (len(rows) - 1)
    out = os.path.join(OUT, "sky.ppm")
    write_ppm(out, w, h, pix)
    png = out[:-4] + ".png"
    subprocess.run(["sips", "-s", "format", "png", out, "--out", png], capture_output=True)
    print(png)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    check.ensure_gltest()
    {"sky": sky}[sys.argv[1] if len(sys.argv) > 1 else "sky"]()
