# Kör Snowball Vault-testerna utanför spelet: Python + lupa (pip install lupa) mot ett mockat WoW-API
# (mock_wow.lua från BylundUI). Addonen laddas i toc-ordning. Två delar, var och en i sin egen Lua-miljö:
#   1. run_tests.lua   köp, post, spårning, notis, värde och fönstret (väskor, vendor och post mockas där)
#   2. run_naowh.lua   Naowh Forever-utseendet med en mockad NaowhForever
#   python Tools/tests/run.py
import os, sys
from lupa import LuaRuntime
HERE = os.path.dirname(os.path.abspath(__file__))
ADDON_DIR = os.path.dirname(os.path.dirname(HERE))

def run(script):
    lua = LuaRuntime(unpack_returned_tuples=True)
    g = lua.globals()
    g.ADDON_DIR = ADDON_DIR.replace("\\", "/")
    g.ADDON_NAME = os.path.basename(ADDON_DIR)
    g.MOCK_PATH = os.path.join(HERE, "mock_wow.lua").replace("\\", "/")
    try:
        return bool(lua.execute(open(os.path.join(HERE, script), encoding="utf-8").read()))
    except Exception as e:
        print("LUA ERROR (%s):" % script, e)
        return False

results = [run("run_tests.lua"), run("run_naowh.lua")]
sys.exit(0 if all(results) else 1)
