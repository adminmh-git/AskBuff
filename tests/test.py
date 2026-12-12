"""Run Ask Buff's Lua tests in an embedded Lua 5.1 (lupa) with a WoW API mock.

    pip install lupa luaparser
    python -I tests/test.py [extra-site-packages-dir]

Every addon file is syntax-checked with luaparser first. Then three runs, each in a fresh Lua state:
  plain   no EllesmereUI (Blizzard look)
  early   EllesmereUI's skinner arrives before login
  late    EllesmereUI's skinner arrives after the windows were built
The embedded libraries (Libs\\) are upstream code; the mock fakes LibStub, LDB and LibDBIcon.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ADDON = os.path.join(ROOT, "AskBuff")
if len(sys.argv) > 1 and sys.argv[1]:
    sys.path.insert(0, sys.argv[1])
from lupa import lua51  # noqa: E402
from luaparser import ast  # noqa: E402


def toc_files():
    files = []
    for line in open(os.path.join(ADDON, "AskBuff.toc"), encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            files.append(line.replace("\\", "/"))
    return files


def read(path):
    return open(path, encoding="utf-8").read()


def own_files():
    return [f for f in toc_files() if not f.startswith("Libs/")]


def syntax_check():
    for f in own_files():
        ast.parse(read(os.path.join(ADDON, f)))
    for f in toc_files():
        assert os.path.exists(os.path.join(ADDON, f)), "missing file " + f
    print("syntax OK:", ", ".join(own_files()))


def run(eui=None):
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    load = lua.eval(
        "function(code, name, ...) local f, err = loadstring(code, '@' .. name); "
        "if not f then error(err) end; return f(...) end")
    load(read(os.path.join(HERE, "mock.lua")), "mock.lua")
    if eui:
        load(read(os.path.join(HERE, "fake_eui.lua")), "fake_eui.lua")
    ns = lua.table()
    for f in own_files():
        load(read(os.path.join(ADDON, f)), f, "AskBuff", ns)
    lua.globals().ADDON_NS = ns
    lua.globals().EUI = eui
    failed = load(read(os.path.join(HERE, "run_tests.lua")), "run_tests.lua")
    prints = lua.globals().MOCK.prints
    for i in range(1, len(prints) + 1):
        line = prints[i]
        if line.startswith("FAIL") or "failed:" in line:
            print("   ", line)
    print("run", eui or "plain", "->", prints[len(prints)])
    return failed


if __name__ == "__main__":
    syntax_check()
    total = 0
    for mode in (None, "early", "late"):
        total += run(mode)
    sys.exit(1 if total else 0)
