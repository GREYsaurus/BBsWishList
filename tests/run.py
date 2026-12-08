"""Offline tests for the addon. Needs lupa (pip install lupa); runs the game's Lua version, 5.1.

    python tests/run.py
"""
import pathlib
import re
import sys

import lupa.lua51 as lupa

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON = ROOT / "BBsWishList"


def lint_escapes() -> int:
    """Lua 5.1 quietly turns an unknown escape like "\\F" into "F": catch single backslashes in paths."""
    bad = 0
    for path in ADDON.rglob("*.lua"):
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            for string in re.findall(r'"((?:[^"\\]|\\.)*)"', line):
                if "\\" in re.sub(r'\\[\\nrt"\'0-9abfv]', "", string):
                    print(f"FAIL: bad escape in {path.relative_to(ROOT)}:{number}: {string}")
                    bad += 1
    return bad


def main() -> int:
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    assert lua.eval("_VERSION") == "Lua 5.1"
    failures = lint_escapes()
    chunk = lua.eval("loadfile")(str(ROOT / "tests" / "test_addon.lua"))
    if chunk is None:
        print("FAIL: tests/test_addon.lua does not compile")
        return 1
    failures += int(chunk(str(ADDON).replace("\\", "/")) or 0)
    print("OK" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
