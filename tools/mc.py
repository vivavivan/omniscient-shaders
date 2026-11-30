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
import re
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "build", "shots")
GAME_PROCESS = "java"

KEYCODES = {"esc": 53, "f1": 122, "f2": 120, "f3": 99, "return": 36, "t": 17, "slash": 44, "space": 49, "r": 15, "p": 35, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25, "w": 13, "a": 0, "s": 1, "d": 2}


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
    """Run a slash command. Opens chat with "/" (pre-fills the slash) and types the rest.

    Only the first step re-checks focus: re-focusing between keystrokes can cost a Space switch,
    and if chat is not open yet, typed letters become movement keys (w/a/s/d/e...).
    To keep that failure harmless, wait generously for the chat box before typing.
    """
    if not command.startswith("/"):
        sys.exit("only slash commands are supported")
    focus_game()
    osa(f'tell application "System Events" to key code {KEYCODES["slash"]}')
    time.sleep(1.0)
    front = osa('tell application "System Events" to get name of first process whose frontmost is true')
    if front != GAME_PROCESS:
        sys.exit(f"abort: frontmost app is '{front}', not the game")
    # Typing goes through the keyboard layout. On a German layout "~" and "@" are dead keys /
    # different keys and come out wrong, and Cmd+V paste is not seen by LWJGL 2. So only allow
    # characters that are safe on any layout: use absolute coordinates instead of "~".
    rest = command[1:]
    if not re.fullmatch(r"[A-Za-z0-9 ._\-]*", rest):
        sys.exit(f"unsafe characters in command (allowed: letters, digits, space . _ -): {rest!r}")
    osa(f'tell application "System Events" to keystroke "{rest}"')
    time.sleep(0.3)
    osa(f'tell application "System Events" to key code {KEYCODES["return"]}')
    time.sleep(0.6)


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


def scroll(lines):
    """Mouse wheel (positive = up). Only use while a menu is open."""
    import ctypes
    import ctypes.util
    focus_game()
    cg = ctypes.cdll.LoadLibrary(ctypes.util.find_library("CoreGraphics"))
    cg.CGEventCreateScrollWheelEvent.restype = ctypes.c_void_p
    cg.CGEventCreateScrollWheelEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_int32]
    cg.CGEventPost.argtypes = [ctypes.c_uint32, ctypes.c_void_p]
    cg.CFRelease.argtypes = [ctypes.c_void_p]
    step = 1 if lines > 0 else -1
    for _ in range(abs(lines)):
        ev = cg.CGEventCreateScrollWheelEvent(None, 1, 1, step)
        cg.CGEventPost(0, ev)
        cg.CFRelease(ev)
        time.sleep(0.05)
    time.sleep(0.3)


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


def key_combo(hold, press):
    """Hold key `hold` while pressing `press` (e.g. F3+R), via CoreGraphics keyboard events."""
    import ctypes
    import ctypes.util
    focus_game()
    cg = ctypes.cdll.LoadLibrary(ctypes.util.find_library("CoreGraphics"))
    cg.CGEventCreateKeyboardEvent.restype = ctypes.c_void_p
    cg.CGEventCreateKeyboardEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint16, ctypes.c_bool]
    cg.CGEventPost.argtypes = [ctypes.c_uint32, ctypes.c_void_p]
    cg.CFRelease.argtypes = [ctypes.c_void_p]
    for code, down in ((KEYCODES[hold], True), (KEYCODES[press], True),
                       (KEYCODES[press], False), (KEYCODES[hold], False)):
        ev = cg.CGEventCreateKeyboardEvent(None, code, down)
        cg.CGEventPost(0, ev)
        cg.CFRelease(ev)
        time.sleep(0.12)


def hold(name, seconds):
    """Hold a key (e.g. walk with w/a/s/d) for `seconds` via CoreGraphics key events."""
    import ctypes
    import ctypes.util
    focus_game()
    cg = ctypes.cdll.LoadLibrary(ctypes.util.find_library("CoreGraphics"))
    cg.CGEventCreateKeyboardEvent.restype = ctypes.c_void_p
    cg.CGEventCreateKeyboardEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint16, ctypes.c_bool]
    cg.CGEventPost.argtypes = [ctypes.c_uint32, ctypes.c_void_p]
    cg.CFRelease.argtypes = [ctypes.c_void_p]
    for down in (True, False):
        ev = cg.CGEventCreateKeyboardEvent(None, KEYCODES[name], down)
        cg.CGEventPost(0, ev)
        cg.CFRelease(ev)
        if down:
            time.sleep(seconds)


def reload_shaders():
    """Keyboard-only shader reload (F3+R). No mouse clicks: a click that misses a menu would
    attack/break blocks in the world."""
    key_combo("f3", "r")
    time.sleep(4.0)


def fps_shot(name, settle=4.0):
    """Show HUD + F3, let the FPS counter settle, capture the top-left corner (F3 text), hide again.
    Assumes the HUD is hidden (F1) when called."""
    os.makedirs(SHOTS, exist_ok=True)
    key("f1")
    key("f3")
    time.sleep(settle)
    x, y, w, h = window_bounds()
    path = os.path.join(SHOTS, name + "_f3.png")
    subprocess.run(["screencapture", "-x", "-o", f"-R{x},{y},{int(w * 0.45)},{int(h * 0.36)}", path], check=True)
    key("f3")
    key("f1")
    print(path)
    return path


LOG = os.path.expanduser("~/.lunarclient/profiles/1.8/logs/latest.log")


def place(x, y, z, block, inside_own_structure=False):
    """Place a block only where there is air (checked with /testforblock), so test setups never
    overwrite the player's terrain. inside_own_structure=True skips the check for blocks of a
    structure the tool built itself (e.g. the floating test room)."""
    if not inside_own_structure:
        size = os.path.getsize(LOG)
        cmd(f"/testforblock {x} {y} {z} air")
        time.sleep(0.4)
        with open(LOG, errors="replace") as fh:
            fh.seek(size)
            new = fh.read()
        if f"Successfully found the block at {x},{y},{z}" not in new:
            sys.exit(f"refusing to place {block} at {x} {y} {z}: not air")
    cmd(f"/setblock {x} {y} {z} {block}")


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
        # Only use right after a screenshot confirmed that a menu is open: in the world a
        # left click attacks/breaks blocks.
        click(float(args[0]), float(args[1]))
    elif action == "reload":
        reload_shaders()
    elif action == "hold":
        hold(args[0], float(args[1]))
    elif action == "place":
        place(args[0], args[1], args[2], " ".join(args[3:]))
    elif action == "scroll":
        scroll(int(args[0]))
    elif action == "combo":
        key_combo(args[0], args[1])
    elif action == "fps":
        fps_shot(args[0] if args else "fps")
    else:
        sys.exit(__doc__)
