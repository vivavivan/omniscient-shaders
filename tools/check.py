#!/usr/bin/env python3
"""Static + real-driver check for the Omniscient Shaders pack.

For every dimension folder x every quality profile x every program it
1. expands the shader the way OptiFine M6_pre2 does (#include resolution with
   #line markers, injected MC_* macros after #version, option values from the
   selected profile written into the #define lines),
2. compiles + links it with the real Apple OpenGL 2.1 driver (tools/gltest),
3. runs glslangValidator on the same expanded source,
and maps error locations back to the original files.

Usage: tools/check.py [--profile NAME] [--dim DIR] [--no-glslang] [-v]
"""
import argparse
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHADERS = os.path.join(ROOT, "shaders")
BUILD = os.path.join(ROOT, "build")
GLTEST_SRC = os.path.join(ROOT, "tools", "gltest", "gltest.c")
GLTEST_BIN = os.path.join(BUILD, "gltest")
DIMS = ["", "world-1", "world1"]

# Macros OptiFine M6_pre2 injects after the #version line (see RESEARCH.md 1.3).
# Values mirror a typical session on the M4 Max (render/shadow quality 1.0, hand depth 0.125).
FIXED_MACROS = [
    ("MC_VERSION", "10809"),
    ("MC_GL_VERSION", "210"),
    ("MC_GLSL_VERSION", "120"),
    ("MC_OS_MAC", None),
    ("MC_GL_VENDOR_OTHER", None),
    ("MC_GL_RENDERER_OTHER", None),
    ("MC_RENDER_QUALITY", "1.0"),
    ("MC_SHADOW_QUALITY", "1.0"),
    ("MC_HAND_DEPTH", "0.125"),
    ("MC_NORMAL_MAP", None),
    ("MC_SPECULAR_MAP", None),
]

INCLUDE_RE = re.compile(r'^\s*#include\s+"([^"]+)"')
DEFINE_OPT_RE = re.compile(r'^(\s*)(//)?\s*#define\s+([A-Za-z_][A-Za-z0-9_]*)(\s+([^\s/]+))?(.*)$')
CONST_OPT_RE = re.compile(r'^(\s*)const\s+(int|float)\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*([^;]+);(.*)$')
GL_ERR_RE = re.compile(r'(ERROR|WARNING): (\d+):(\d+): (.*)')


def die(msg):
    print(msg, file=sys.stderr)
    sys.exit(2)


def ensure_gltest():
    os.makedirs(BUILD, exist_ok=True)
    if not os.path.exists(GLTEST_BIN) or os.path.getmtime(GLTEST_BIN) < os.path.getmtime(GLTEST_SRC):
        subprocess.check_call(["clang", "-O1", "-Wno-deprecated-declarations", "-o", GLTEST_BIN,
                               GLTEST_SRC, "-framework", "OpenGL"])


def gl_extensions():
    out = subprocess.check_output([GLTEST_BIN, "--extensions"], text=True)
    return [e for e in out.split() if e.startswith("GL_")]


# ---------------------------------------------------------------- options / profiles

def all_source_files():
    for d, _, files in os.walk(SHADERS):
        for f in files:
            if f.endswith((".glsl", ".vsh", ".fsh")):
                yield os.path.join(d, f)


def collect_options():
    """Return {name: (default_value_or_bool, [allowed values] or None)} for menu options."""
    opts = {}
    for path in all_source_files():
        with open(path) as fh:
            for line in fh:
                c = CONST_OPT_RE.match(line)
                if c:
                    allowed = re.search(r'//\s*\[([^\]]*)\]', c.group(5))
                    if allowed:
                        opts[c.group(3)] = (c.group(4).strip(), allowed.group(1).split())
                    continue
                m = DEFINE_OPT_RE.match(line)
                if not m:
                    continue
                commented, name, value, rest = m.group(2), m.group(3), m.group(5), m.group(6)
                allowed = re.search(r'//\s*\[([^\]]*)\]', rest or "")
                if value is not None and allowed:
                    opts[name] = (value, allowed.group(1).split())
                elif value is None and "//" in (rest or ""):
                    # boolean option: "#define X // comment" or "//#define X // comment"
                    opts[name] = (commented is None, None)
    return opts


def parse_profiles():
    props = os.path.join(SHADERS, "shaders.properties")
    raw = {}
    if os.path.exists(props):
        with open(props) as fh:
            for line in fh:
                line = line.strip()
                if line.startswith("profile.") and "=" in line:
                    k, v = line.split("=", 1)
                    raw[k[len("profile."):].strip()] = v.split()

    def resolve(name, seen=()):
        if name in seen:
            die(f"profile cycle: {name}")
        settings = {}
        for tok in raw[name]:
            if tok.startswith("profile."):
                settings.update(resolve(tok[len("profile."):], seen + (name,)))
            elif tok.startswith("!"):
                settings[tok[1:]] = False
            elif "=" in tok:
                k, v = tok.split("=", 1)
                settings[k] = v
            else:
                settings[tok] = True
        return settings

    return {name: resolve(name) for name in raw}


def lint_switches(options):
    """OptiFine M6_pre2 marks a boolean option as unused ("Invalid option") unless some line
    uses it as '#ifdef NAME' or '#ifndef NAME'; '#if defined(NAME)' does not count."""
    used = set()
    for path in all_source_files():
        with open(path) as fh:
            for line in fh:
                m = re.match(r'\s*#ifn?def\s+([A-Za-z_][A-Za-z0-9_]*)', line)
                if m:
                    used.add(m.group(1))
    fails = 0
    for name, (default, allowed) in sorted(options.items()):
        if allowed is None and name not in used:
            print(f"FAIL [lint] switch option {name} is never used as '#ifdef {name}' "
                  f"(OptiFine M6 would reject it as 'Invalid option')")
            fails += 1
    return fails


# ---------------------------------------------------------------- expansion

class Expander:
    def __init__(self, settings, options):
        self.settings = settings
        self.options = options
        self.files = []  # index -> repo-relative path

    def file_index(self, path):
        rel = os.path.relpath(path, ROOT)
        if rel not in self.files:
            self.files.append(rel)
        return self.files.index(rel)

    def apply_option(self, line):
        c = CONST_OPT_RE.match(line)
        if c and c.group(3) in self.settings and c.group(3) in self.options:
            want = self.settings[c.group(3)]
            allowed = self.options[c.group(3)][1]
            if allowed and want not in allowed:
                raise ValueError(f"profile sets {c.group(3)}={want}, not in {allowed}")
            return f"{c.group(1)}const {c.group(2)} {c.group(3)} = {want};{c.group(5)}"
        m = DEFINE_OPT_RE.match(line)
        if not m:
            return line
        indent, commented, name, value, rest = m.group(1), m.group(2), m.group(3), m.group(5), m.group(6) or ""
        if name not in self.settings or name not in self.options:
            return line
        want = self.settings[name]
        if isinstance(want, bool):
            return f"{indent}{'' if want else '//'}#define {name}{rest}"
        if value is None:
            return line
        allowed = self.options[name][1]
        if allowed and want not in allowed:
            raise ValueError(f"profile sets {name}={want}, not in {allowed}")
        return f"{indent}#define {name} {want}{rest}"

    def expand(self, path, depth=0):
        if depth > 20:
            raise ValueError(f"include depth exceeded at {path}")
        idx = self.file_index(path)
        out = []
        with open(path) as fh:
            lines = fh.read().split("\n")
        for n, line in enumerate(lines, 1):
            m = INCLUDE_RE.match(line)
            if m:
                inc = m.group(1)
                inc_path = os.path.join(SHADERS, inc.lstrip("/")) if inc.startswith("/") \
                    else os.path.join(os.path.dirname(path), inc)
                if not os.path.exists(inc_path):
                    raise ValueError(f"{os.path.relpath(path, ROOT)}:{n}: include not found: {inc}")
                out.extend(self.expand(inc_path, depth + 1))
                # GLSL 1.20: after "#line L S" the *next* line is numbered L+1.
                out.append(f"#line {n} {idx}")
            else:
                out.append(self.apply_option(line))
        return [f"#line 0 {idx}"] + out if depth > 0 else out

    def build(self, path, extensions):
        body = self.expand(path)
        if not body or not body[0].startswith("#version"):
            raise ValueError(f"{os.path.relpath(path, ROOT)}: first line must be #version")
        macros = [f"#define {k} {v}" if v is not None else f"#define {k}" for k, v in FIXED_MACROS]
        macros += [f"#define MC_{e}" for e in extensions]
        # OptiFine inserts its macros directly after #version; keep line numbers of the main file.
        return "\n".join([body[0]] + macros + ["#line 1 0"] + body[1:]) + "\n"


# ---------------------------------------------------------------- run

def map_location(files, fidx, line):
    fidx = int(fidx)
    return f"{files[fidx]}:{line}" if 0 <= fidx < len(files) else f"<src {fidx}>:{line}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", action="append", help="only these profiles (default: all + DEFAULT)")
    ap.add_argument("--dim", action="append", help="only these dimension folders ('' = overworld)")
    ap.add_argument("--no-glslang", action="store_true")
    ap.add_argument("-v", "--verbose", action="store_true")
    args = ap.parse_args()

    ensure_gltest()
    exts = gl_extensions()
    options = collect_options()
    lint_fail = lint_switches(options)
    profiles = {"DEFAULT": {}}
    profiles.update(parse_profiles())
    if args.profile:
        profiles = {k: v for k, v in profiles.items() if k in args.profile}
    dims = args.dim if args.dim is not None else DIMS
    glslang = None if args.no_glslang else shutil.which("glslangValidator")

    out_root = os.path.join(BUILD, "expanded")
    shutil.rmtree(out_root, ignore_errors=True)
    total_fail = lint_fail
    for prof, settings in profiles.items():
        for dim in dims:
            src_dir = os.path.join(SHADERS, dim)
            if not os.path.isdir(src_dir):
                continue
            progs = sorted(f[:-4] for f in os.listdir(src_dir) if f.endswith(".vsh"))
            out_dir = os.path.join(out_root, prof, dim or "world0")
            os.makedirs(out_dir, exist_ok=True)
            manifest, fmaps = [], {}
            for p in progs:
                fsh = os.path.join(src_dir, p + ".fsh")
                if not os.path.exists(fsh):
                    print(f"FAIL [{prof}/{dim or 'world0'}] {p}: missing .fsh")
                    total_fail += 1
                    continue
                paths = []
                for ext in ("vsh", "fsh"):
                    ex = Expander(settings, options)
                    try:
                        text = ex.build(os.path.join(src_dir, f"{p}.{ext}"), exts)
                    except ValueError as e:
                        print(f"FAIL [{prof}/{dim or 'world0'}] {p}: {e}")
                        total_fail += 1
                        break
                    op = os.path.join(out_dir, f"{p}.{ext}")
                    with open(op, "w") as fh:
                        fh.write(text)
                    fmaps[(p, ext)] = ex.files
                    paths.append(op)
                    if glslang:
                        r = subprocess.run([glslang, "-S", "vert" if ext == "vsh" else "frag", op],
                                           capture_output=True, text=True)
                        if r.returncode != 0:
                            total_fail += 1
                            print(f"FAIL [{prof}/{dim or 'world0'}] {p}.{ext} (glslang)")
                            for l in r.stdout.splitlines():
                                m = GL_ERR_RE.search(l)
                                if m:
                                    print(f"    {m.group(1)} {map_location(ex.files, m.group(2), m.group(3))}: {m.group(4)}")
                else:
                    manifest.append(f"{p}\t{paths[0]}\t{paths[1]}")
            mpath = os.path.join(out_dir, "manifest.txt")
            with open(mpath, "w") as fh:
                fh.write("\n".join(manifest) + "\n")
            r = subprocess.run([GLTEST_BIN, mpath], capture_output=True, text=True)
            if r.returncode == 255 or "passed" not in r.stdout:
                die(f"gltest crashed:\n{r.stdout}\n{r.stderr}")
            pending = []  # gltest prints a program's logs *before* its PASS/FAIL line
            for l in r.stdout.splitlines():
                if l.startswith(("PASS ", "FAIL ")):
                    status, name = l.split(" ", 1)
                    tag = f"[{prof}/{dim or 'world0'}] {name}"
                    if status == "FAIL":
                        total_fail += 1
                        print(f"FAIL {tag} (Apple GL)")
                    elif args.verbose:
                        print(f"pass {tag}")
                    for stage, msg in pending:
                        if status == "PASS" and not args.verbose:
                            continue  # driver warnings on passing programs only in -v
                        e = GL_ERR_RE.search(msg)
                        files = fmaps.get((name, stage))
                        if e and files:
                            print(f"    {e.group(1)} {map_location(files, e.group(2), e.group(3))}: {e.group(4)}")
                        else:
                            print(f"    [{stage}] {msg}")
                    pending = []
                elif l.startswith("    "):
                    m = re.match(r'\s+\[(vsh|fsh|link|lim|io)\] (.*)', l)
                    if m:
                        pending.append((m.group(1), m.group(2)))
    print(f"\n{'OK' if total_fail == 0 else 'FAILED'}: {total_fail} failure(s) across "
          f"{len(profiles)} profile(s) x {len(dims)} dimension(s)")
    return 1 if total_fail else 0


if __name__ == "__main__":
    sys.exit(main())
