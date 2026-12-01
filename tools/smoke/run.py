#!/usr/bin/env python3
"""Smoke tests in a real CraftOS-PC: install every role on a blank computer, boot it,
and drive its screens (taps, keys, Ctrl+T) to check that each program starts, its
menus answer, games open and close, and nothing crashes.

  python3 tools/smoke/run.py                 every scenario, files from this checkout
  python3 tools/smoke/run.py arcade disco    just these
  python3 tools/smoke/run.py --base https://raw.githubusercontent.com/Arcadesys/cc-binaries/BRANCH
                                             install from a branch on GitHub instead
  python3 tools/smoke/run.py --list          the scenarios

The installer downloads from --base exactly as it would in Minecraft. Without --base,
this checkout is served on 127.0.0.1, so a pull request is tested with its own files
(and its own install/index.json: a stale index fails here like it would in game).

Needs CraftOS-PC: on Ubuntu `sudo add-apt-repository ppa:jackmacwindows/ppa &&
sudo apt-get install craftos-pc`; on a Mac the app in /Applications. Set CRAFTOS to
use another copy. Results (log, screen pictures) go to smoke-results/ (--out).
"""
import argparse
import functools
import http.server
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import threading
import time

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parent.parent
SCENARIOS = HERE / "scenarios"
CANDIDATES = [
    os.environ.get("CRAFTOS", ""),
    shutil.which("craftos") or "",
    "/Applications/CraftOS-PC.app/Contents/MacOS/craftos",
]


def craftos():
    for c in CANDIDATES:
        if c and os.path.exists(c):
            return c
    sys.exit("CraftOS-PC not found. Install it (see the top of this file) or set CRAFTOS.")


def serve(folder):
    """Serve folder on a free localhost port; returns the base URL."""
    class Quiet(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def do_GET(self):
            # Pine Tube's converter answers /health; the THEATER install knocks on it.
            if self.path.startswith("/health"):
                body = b"pinetube smoke-test stand-in"
                self.send_response(200)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            return super().do_GET()
    handler = functools.partial(Quiet, directory=str(folder))
    httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    return "http://127.0.0.1:%d" % httpd.server_address[1]


def roles_without_scenario(names):
    """Every role on the installer's main menu needs a smoke scenario."""
    missing = []
    for path in sorted((REPO / "install" / "roles").glob("*.json")):
        role = json.loads(path.read_text())
        if role.get("more"):
            continue
        jobs = [j["key"] for j in role.get("jobs", [])] or [None]
        for job in jobs:
            name = path.stem + ("-" + job if job else "")
            if name not in names:
                missing.append(name)
    return missing


def run_one(exe, name, base, out, timeout):
    data = pathlib.Path(tempfile.mkdtemp(prefix="smoke-craftos-"))
    results = out / name
    shutil.rmtree(results, ignore_errors=True)
    (results / "shots").mkdir(parents=True)
    cmd = [exe, "--headless", "--directory", str(data), "--id", "0",
           "--mount-ro", "/smoke=" + str(HERE), "--mount-rw", "/results=" + str(results),
           "--script", str(HERE / "smoke.lua"), "--args", "%s %s" % (name, base)]
    began = time.time()
    try:
        env = dict(os.environ)
        # No sound card on a CI machine: SDL plays the speakers into /dev/null.
        env.setdefault("SDL_AUDIODRIVER", "disk")
        env.setdefault("SDL_DISKAUDIOFILE", os.devnull)
        proc = subprocess.run(cmd, capture_output=True, text=True, errors="replace", timeout=timeout, env=env)
        (results / "screen.txt").write_text(proc.stdout[-200000:])
        (results / "stderr.txt").write_text(proc.stderr[-50000:])
        crashed = proc.returncode not in (0, None) and "exit code %s: %s" % (
            proc.returncode, " / ".join(l for l in proc.stderr.splitlines()[-6:] if "ALSA" not in l))
    except subprocess.TimeoutExpired as e:
        (results / "screen.txt").write_text((e.stdout or b"").decode("utf-8", "replace")[-200000:]
                                            if isinstance(e.stdout, bytes) else (e.stdout or "")[-200000:])
        crashed = "timed out after %ds" % timeout
    shutil.rmtree(data, ignore_errors=True)
    took = time.time() - began
    result_file = results / "result.json"
    if result_file.exists():
        result = json.loads(result_file.read_text())
    else:
        result = {"ok": False, "failures": ["CraftOS-PC stopped without a result" +
                                           (" (%s)" % crashed if crashed else "")]}
    if crashed and result.get("ok"):
        result = {"ok": False, "failures": ["CraftOS-PC exited badly: %s" % crashed]}
    result["seconds"] = round(took, 1)
    return result


def pictures(out):
    """PNG beside every screen dump, if pillow is installed."""
    try:
        sys.path.insert(0, str(REPO / "cc-arcade" / "tools" / "screens"))
        import png  # noqa: F401
        from PIL import ImageFont  # noqa: F401
    except ImportError:
        return
    face = png.font()
    for path in sorted(out.glob("*/shots/*.json")):
        png.render(json.loads(path.read_text()), face).save(path.with_suffix(".png"))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("names", nargs="*", help="scenarios to run (default: all)")
    ap.add_argument("--base", help="install from this URL instead of this checkout")
    ap.add_argument("--out", default=str(REPO / "smoke-results"))
    ap.add_argument("--timeout", type=int, default=300, help="seconds per scenario")
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()

    every = sorted(p.stem for p in SCENARIOS.glob("*.lua"))
    if a.list:
        print("\n".join(every))
        return 0
    missing = roles_without_scenario(every)
    names = a.names or every
    unknown = [n for n in names if n not in every]
    if unknown:
        sys.exit("No scenario called: " + ", ".join(unknown))

    exe = craftos()
    base = (a.base or serve(REPO)).rstrip("/")
    out = pathlib.Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    print("CraftOS-PC: %s\nInstalling from: %s\n" % (exe, base), flush=True)

    failed = []
    for name in names:
        print("== %s" % name, flush=True)
        r = run_one(exe, name, base, out, a.timeout)
        if r["ok"]:
            print("   ok (%ss)" % r["seconds"], flush=True)
        else:
            failed.append(name)
            for f in r["failures"]:
                print("   FAIL %s" % f, flush=True)
            log = out / name / "log.txt"
            if log.exists():
                print("   --- last of %s" % log)
                for line in log.read_text().splitlines()[-25:]:
                    print("   " + line)
            screen = out / name / "screen.txt"
            if screen.exists():
                lines = [l.rstrip() for l in screen.read_text().splitlines() if l.strip()]
                print("   --- last of the computer's screen")
                for line in lines[-20:]:
                    print("   | " + line)
    pictures(out)
    if missing:
        failed.append("missing scenarios")
        print("\nFAIL these installer roles have no smoke scenario in tools/smoke/scenarios: " + ", ".join(missing))
    print("\n%s (%d scenarios). Screens and logs: %s" % ("ALL PASSED" if not failed else "FAILED: " + ", ".join(failed),
                                                        len(names), out))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
