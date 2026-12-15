"""Run Water Counter's Lua tests in an embedded Lua 5.1 (lupa) with a WoW API mock.

    pip install lupa luaparser
    python -I tests/test.py [extra-site-packages-dir]

Every addon file is syntax-checked with luaparser first. Then two runs, each in a fresh Lua state:
  mage    counting, tooltips and commands on a mage
  other   a non-mage on an account where a mage already counted water
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ADDON = os.path.join(ROOT, "WaterCounter")
if len(sys.argv) > 1 and sys.argv[1]:
    sys.path.insert(0, sys.argv[1])
from lupa import lua51  # noqa: E402
from luaparser import ast  # noqa: E402


def toc_files():
    files = []
    for line in open(os.path.join(ADDON, "WaterCounter.toc"), encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            files.append(line.replace("\\", "/"))
    return files


def read(path):
    return open(path, encoding="utf-8").read()


def syntax_check():
    for f in toc_files():
        assert os.path.exists(os.path.join(ADDON, f)), "missing file " + f
        ast.parse(read(os.path.join(ADDON, f)))
    print("syntax OK:", ", ".join(toc_files()))


def run(mode):
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    load = lua.eval(
        "function(code, name, ...) local f, err = loadstring(code, '@' .. name); "
        "if not f then error(err) end; return f(...) end")
    load(read(os.path.join(HERE, "mock.lua")), "mock.lua")
    ns = lua.table()
    for f in toc_files():
        load(read(os.path.join(ADDON, f)), f, "WaterCounter", ns)
    lua.globals().ADDON_NS = ns
    lua.globals().MODE = mode
    failed = load(read(os.path.join(HERE, "run_tests.lua")), "run_tests.lua")
    prints = lua.globals().MOCK.prints
    for i in range(1, len(prints) + 1):
        if prints[i].startswith("FAIL"):
            print("   ", prints[i])
    print("run", mode, "->", prints[len(prints)])
    return failed


if __name__ == "__main__":
    syntax_check()
    total = 0
    for mode in ("mage", "other"):
        total += run(mode)
    sys.exit(1 if total else 0)
