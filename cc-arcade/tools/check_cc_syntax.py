"""Check that every Lua file the installer ships parses as Lua 5.2.

ComputerCraft's Lua is based on Lua 5.2, so newer syntax such as `//` (floor
division), bit operators (`&`, `|`, `~`, `<<`, `>>`) or `<const>` locals crashes
on load in game even though the tests (which run on Lua 5.3/5.4) pass.

Usage: python3 tools/check_cc_syntax.py [--luac luac5.2]
Run from anywhere. Checks every .lua file listed in cc-arcade/manifest.json and
install/index.json (everything either installer copies onto a computer), plus both
install.lua scripts.
"""
import argparse
import json
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPO = ROOT.parent


def shipped(manifest):
    paths = set()

    def walk(node):
        if isinstance(node, dict):
            for key in ('path', 'entry', 'src'):
                value = node.get(key)
                if isinstance(value, str) and value.endswith('.lua'):
                    paths.add(value)
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(manifest)
    return sorted(paths)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--luac', default='luac5.2')
    args = parser.parse_args()
    files = {ROOT / p for p in shipped(json.loads((ROOT / 'manifest.json').read_text()))}
    index = REPO / 'install' / 'index.json'
    if index.exists():
        files |= {REPO / p for p in shipped(json.loads(index.read_text()))}
    files |= {ROOT / 'install.lua', REPO / 'install.lua'}
    files = sorted(files)
    bad = []
    for path in files:
        if not path.exists():
            continue
        result = subprocess.run([args.luac, '-p', str(path)], capture_output=True, text=True)
        if result.returncode != 0:
            bad.append(result.stderr.strip())
    if bad:
        print('Lua 5.2 (ComputerCraft) cannot load:')
        print('\n'.join(bad))
        return 1
    print(f'PASS {len(files)} shipped files parse as Lua 5.2')
    return 0


if __name__ == '__main__':
    sys.exit(main())
