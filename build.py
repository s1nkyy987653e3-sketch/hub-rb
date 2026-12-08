#!/usr/bin/env python3
"""Сборщик TDS Hub.

Склеивает модули из src/ в один файл release/TDSHub.lua (его и раздаём в релизах),
а также собирает бандл для тестов в tests/generated/bundle.lua.

Запуск:
    python3 build.py
    python3 build.py --check      # только проверка синтаксиса модулей
"""

import os
import re
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
SRC_DIR = os.path.join(ROOT, "src")
RELEASE_DIR = os.path.join(ROOT, "release")
TEST_GEN_DIR = os.path.join(ROOT, "tests", "generated")

# Порядок важен только для читаемости бандла: зависимости разрешает __require.
MODULES = [
    "version",
    "core.util",
    "core.events",
    "core.json",
    "core.store",
    "core.config",
    "game.state",
    "game.orders",
    "game.tracker",
    "game.api",
    "game.lobby",
    "game.teleport",
    "game.autoplay",
    "ui.theme",
    "ui.widgets",
    "ui.notify",
    "ui.hud",
    "ui.farm",
    "ui.orders_ui",
    "ui.settings_ui",
    "ui.window",
    "ui.app",
    "init",
]


def module_path(name):
    return os.path.join(SRC_DIR, *name.split(".")) + ".lua"


def read_module(name):
    path = module_path(name)
    if not os.path.isfile(path):
        raise SystemExit("нет файла модуля: " + path)
    with open(path, "r", encoding="utf-8") as handle:
        return handle.read()


def wrap_module(name, code):
    code = code.rstrip("\n")
    return "MODULE_DEFS[%r] = function(require)\n%s\nend\n" % (name, code)


def read_version():
    code = read_module("version")
    match = re.search(r'version\s*=\s*"([^"]+)"', code)
    if not match:
        raise SystemExit("не могу найти version в src/version.lua")
    return match.group(1)


def read_info():
    code = read_module("version")
    info = {}
    for key in ("version", "name", "repo", "url", "channel"):
        match = re.search(r'%s\s*=\s*"([^"]*)"' % key, code)
        if match:
            info[key] = match.group(1)
    return info


def build_bundle(entry="init", expose=True):
    chunks = []
    for name in MODULES:
        chunks.append(wrap_module(name, read_module(name)))
    tail = [
        "local MODULE_CACHE = {}",
        "local function __require(name)",
        "  local cached = MODULE_CACHE[name]",
        "  if cached ~= nil then return cached end",
        "  local factory = MODULE_DEFS[name]",
        "  if factory == nil then error('TDSHub: module not found: ' .. tostring(name), 0) end",
        "  local result = factory(__require)",
        "  MODULE_CACHE[name] = result",
        "  return result",
        "end",
    ]
    if expose:
        tail.append("_G.TDSHUB_REQUIRE = __require")
        tail.append("return __require")
    else:
        tail.append("return __require(%r)" % entry)
    return "local MODULE_DEFS = {}\n\n" + "\n".join(chunks) + "\n" + "\n".join(tail) + "\n"


def header(info):
    return """--[[
  %s  v%s
  ------------------------------------------------------------------
  Хабы для Tower Defense Simulator: авто-загрузка после телепорта,
  живой баланс монет/гемов, статистика фарма и менеджер заказов.

  Репозиторий : https://github.com/%s
  Загрузка    : loadstring(game:HttpGet("%s"))()

  Скрипт работает на стороне клиента. Используй его только там,
  где это разрешено правилами игры/аккаунта.
]]
""" % (info.get("name", "TDS Hub"), info.get("version", "0.0.0"),
       info.get("repo", ""), info.get("url", ""))


def check_syntax():
    try:
        import lupa  # noqa: F401
    except Exception:
        print("lupa не установлена — пропускаю проверку синтаксиса")
        return 0
    from lupa import LuaRuntime

    lua = LuaRuntime()
    load = lua.eval("function(src, name) local fn, err = load(src, name) return err end")
    failed = 0
    for name in MODULES:
        err = load(read_module(name), "@" + name)
        if err:
            print("СИНТАКСИС: %s -> %s" % (name, err))
            failed += 1
    if failed == 0:
        print("Синтаксис: все %d модулей в порядке" % len(MODULES))
    return failed


def main(argv):
    info = read_info()
    if "--check" in argv:
        return 1 if check_syntax() else 0

    os.makedirs(RELEASE_DIR, exist_ok=True)
    os.makedirs(TEST_GEN_DIR, exist_ok=True)

    loader = read_module("loader").replace("{{URL}}", info.get("url", ""))
    bundle = header(info) + loader + "\n" + build_bundle("init", expose=False)
    out_path = os.path.join(RELEASE_DIR, "TDSHub.lua")
    with open(out_path, "w", encoding="utf-8") as handle:
        handle.write(bundle)

    test_bundle = build_bundle("init", expose=True)
    with open(os.path.join(TEST_GEN_DIR, "bundle.lua"), "w", encoding="utf-8") as handle:
        handle.write(test_bundle)

    print("Собрано: %s (v%s, %d модулей)" % (out_path, info.get("version"), len(MODULES)))
    print("Строк в релизе: %d" % bundle.count("\n"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
