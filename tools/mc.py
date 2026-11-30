#!/usr/bin/env python3
"""Drive the running Minecraft (Lunar 1.8.9) window for shader tests via AppleScript.

Every keystroke first brings the game ("java" process) to the front and verifies it is
frontmost; if not, it aborts, so input never lands in another app.
Requires: iTerm allowed under Privacy & Security -> Device Control and Data Access.

  tools/mc.py shot NAME            screenshot -> build/shots/NAME.png (game window region)
  tools/mc.py key esc|f1|f3|...    press a key
  tools/mc.py cmd "/time set 1000" type a chat command (needs cheats in the world)
  tools/mc.py scene NAME           run a predefined test scene and take a screenshot
"""
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "build", "shots")
GAME_PROCESS = "java"

KEYCODES = {"esc": 53, "f1": 122, "f2": 120, "f3": 99, "return": 36, "t": 17, "slash": 44, "space": 49}


def osa(script):
    r = subprocess.run(["osascript", "-e", script], capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(f"osascript failed: {r.stderr.strip()}")
    return r.stdout.strip()


def focus_game():
    osa(f'tell application "System Events" to set frontmost of process "{GAME_PROCESS}" to true')
    time.sleep(0.9)                  # the game lives in its own Space: wait for the switch
    front = osa('tell application "System Events" to get name of first process whose frontmost is true')
    if front != GAME_PROCESS:
        sys.exit(f"abort: frontmost app is '{front}', not the game")


def key(name):
    focus_game()
    osa(f'tell application "System Events" to key code {KEYCODES[name]}')
    time.sleep(0.25)


def type_text(text):
    focus_game()
    escaped = text.replace("\\", "\\\\").replace('"', '\\"')
    osa(f'tell application "System Events" to keystroke "{escaped}"')


def cmd(command):
    key("t")                     # open chat
    time.sleep(0.4)
    type_text(command)
    time.sleep(0.2)
    key("return")
    time.sleep(0.5)


def click(px, py, ref_width=1280):
    """Click at a position given in screenshot pixels (screenshots are scaled to ref_width)."""
    import ctypes
    import ctypes.util
    focus_game()
    x, y, w, h = window_bounds()
    sx, sy = x + px * w / ref_width, y + py * w / ref_width
    cg = ctypes.cdll.LoadLibrary(ctypes.util.find_library("CoreGraphics"))

    class CGPoint(ctypes.Structure):
        _fields_ = [("x", ctypes.c_double), ("y", ctypes.c_double)]

    cg.CGEventCreateMouseEvent.restype = ctypes.c_void_p
    cg.CGEventCreateMouseEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint32, CGPoint, ctypes.c_uint32]
    cg.CGEventPost.argtypes = [ctypes.c_uint32, ctypes.c_void_p]
    cg.CFRelease.argtypes = [ctypes.c_void_p]
    for etype in (5, 1, 2):          # mouseMoved, leftMouseDown, leftMouseUp
        ev = cg.CGEventCreateMouseEvent(None, etype, CGPoint(sx, sy), 0)
        cg.CGEventPost(0, ev)
        cg.CFRelease(ev)
        time.sleep(0.08)
    time.sleep(0.35)


def window_bounds():
    # During a Space switch macOS briefly reports no window: retry.
    script = (f'tell application "System Events" to tell process "{GAME_PROCESS}" to '
              f'get {{position, size}} of front window')
    for _ in range(10):
        r = subprocess.run(["osascript", "-e", script], capture_output=True, text=True)
        if r.returncode == 0:
            break
        time.sleep(0.3)
    else:
        sys.exit(f"cannot get game window: {r.stderr.strip()}")
    out = r.stdout.strip()
    x, y, w, h = [int(v.strip()) for v in out.split(",")]
    return x, y, w, h


def shot(name):
    os.makedirs(SHOTS, exist_ok=True)
    focus_game()
    time.sleep(0.3)
    x, y, w, h = window_bounds()
    path = os.path.join(SHOTS, name + ".png")
    subprocess.run(["screencapture", "-x", "-o", f"-R{x},{y},{w},{h}", path], check=True)
    # keep files small for review
    subprocess.run(["sips", "-Z", "1280", path], capture_output=True)
    print(path)
    return path


# name -> list of chat commands, then wait seconds before the screenshot
SCENES = {
    "noon":    (["/time set 6000", "/weather clear"], 2.0),
    "morning": (["/time set 1000", "/weather clear"], 2.0),
    "sunset":  (["/time set 12500", "/weather clear"], 2.0),
    "night":   (["/time set 18000", "/weather clear"], 2.0),
    "rain":    (["/time set 6000", "/weather rain"], 4.0),
}


def scene(name):
    commands, wait = SCENES[name]
    for c in commands:
        cmd(c)
    time.sleep(wait)
    return shot("scene_" + name)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    action, args = sys.argv[1], sys.argv[2:]
    if action == "shot":
        shot(args[0] if args else "shot")
    elif action == "key":
        key(args[0])
    elif action == "cmd":
        cmd(" ".join(args))
    elif action == "scene":
        scene(args[0])
    elif action == "focus":
        focus_game()
    elif action == "click":
        click(float(args[0]), float(args[1]))
    else:
        sys.exit(__doc__)
