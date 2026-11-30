#!/usr/bin/env python3
"""Measure FPS with temporary shader-option overrides (written to OptiFine's option file,
then F3+R). The user's own option file is backed up first and restored at the end.

  tools/bench.py NAME [OPTION=VALUE ...]     (NAME starting with shot_ -> full screenshot, no F3)
"""
import os
import shutil
import subprocess
import sys
import time

OPT = os.path.expanduser("~/Library/Application Support/minecraft/shaderpacks/Omniscient Shaders.txt")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BACKUP = os.path.join(ROOT, "build", "user_options_backup.txt")


def mc(*args):
    subprocess.run([sys.executable, os.path.join(ROOT, "tools", "mc.py"), *args], check=True)


def main():
    name, overrides = sys.argv[1], dict(a.split("=", 1) for a in sys.argv[2:])
    os.makedirs(os.path.dirname(BACKUP), exist_ok=True)
    if not os.path.exists(BACKUP):
        shutil.copy(OPT, BACKUP)                     # keep the user's original once
    lines = [l for l in open(BACKUP).read().splitlines() if l and not l.startswith("#")]
    opts = dict(l.split("=", 1) for l in lines)
    opts.update(overrides)
    with open(OPT, "w") as fh:
        fh.write("".join(f"{k}={v}\n" for k, v in opts.items()))
    try:
        mc("reload")
        time.sleep(2)
        mc("shot" if name.startswith("shot_") else "fps", name)
    finally:
        shutil.copy(BACKUP, OPT)                     # always restore


if __name__ == "__main__":
    main()
