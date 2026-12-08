#!/usr/bin/env python3
"""Прогон всех тестов на встроенном Lua (через lupa).

    python3 -m venv .venv && .venv/bin/pip install lupa
    .venv/bin/python tests/run.py
"""

import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    try:
        from lupa import LuaRuntime
    except ImportError:
        print("Нужна библиотека lupa: pip install lupa")
        return 2

    os.chdir(ROOT)
    lua = LuaRuntime(unpack_returned_tuples=True)

    print("=== Юнит-тесты ===")
    lua.execute(open("tests/run.lua", encoding="utf-8").read())

    print("\n=== Дымовой тест на мок-Roblox ===")
    lua.execute(open("tests/smoke_test.lua", encoding="utf-8").read())
    return 0


if __name__ == "__main__":
    sys.exit(main())
