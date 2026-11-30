#!/usr/bin/env python3
"""Show shader-relevant lines from the live Lunar 1.8.9 log since the last call.

  tools/lunarlog.py          new lines since last call (position stored in build/.logpos)
  tools/lunarlog.py --all    whole current latest.log
  tools/lunarlog.py --mark   just remember the current end of the log

Filters Lunar's own UI shader noise ([LC GameUI] ... 'ClipSize'), which is not ours.
"""
import os
import re
import sys

LOG = os.path.expanduser("~/.lunarclient/profiles/1.8/logs/latest.log")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
POS = os.path.join(ROOT, "build", ".logpos")

KEEP = re.compile(r"\[Shaders\]|\[OptiFine\].*(shader|option|Invalid|Unknown)|ERROR: |WARNING: |"
                  r"Validation|Link error|not supported|GL error|OpenGL Error", re.I)
# Exceptions only when they come from the shader code path.
KEEP_EXC = re.compile(r"(Exception|Error).*(shader|optifine)|optifine\.shaders", re.I)
NOISE = re.compile(r"\[LC GameUI\]|ClipSize|ConnectedTextures|CustomColors|mixin|Ichor|^\s+at |^\s+\.\.\. \d+ more")


def main():
    if not os.path.exists(LOG):
        sys.exit(f"no log at {LOG} (is the game running?)")
    os.makedirs(os.path.dirname(POS), exist_ok=True)
    size = os.path.getsize(LOG)
    start = 0
    if "--all" not in sys.argv and os.path.exists(POS):
        with open(POS) as fh:
            ino, off = fh.read().split()
        # a new game session rotates latest.log -> different inode or smaller file
        if int(ino) == os.stat(LOG).st_ino and int(off) <= size:
            start = int(off)
    if "--mark" not in sys.argv:
        with open(LOG, "rb") as fh:
            fh.seek(start)
            text = fh.read().decode("utf-8", "replace")
        prev_kept = False
        for line in text.splitlines():
            # compiler errors are multi-line; keep indented/ERROR continuation lines after a kept line
            cont = prev_kept and (line.startswith(("ERROR", "WARNING", "\t", " ")) and not line.startswith("["))
            if (KEEP.search(line) or KEEP_EXC.search(line) or cont) and not NOISE.search(line):
                print(line)
                prev_kept = True
            else:
                prev_kept = False
    with open(POS, "w") as fh:
        fh.write(f"{os.stat(LOG).st_ino} {size}")


if __name__ == "__main__":
    main()
