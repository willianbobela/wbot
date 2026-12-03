# WBOT

Auto-hunt bot for the Talisman Online client (Lua UI + a small Python helper), with quests, cave routes,
team/follow and a bestiary.

- `wbot/src/` - Lua source in modules (+ `dados/` generated tables and `frm_wbot.xml`, the window).
- `wbot/build.py` - joins the modules into `release/WBOT/ui/frm_wbot.lua` and checks them.
- `wbot/testes/` - simulator (Python world + one Lua 5.1 per character). Needs `pip install lupa`.
  `python wbot/testes/rodar.py` runs all scenarios.
- `wbot/fila/` - login queue helper window.
- `release/WBOT/` - what goes to players: `WBOT.bat`, `wbot_client.py`, `ui/` (see `README.txt`).
  The zip also carries an embedded Python (not in this repository): WBOT.bat falls back to the system `python`/`py`.

Code comments are in Portuguese.
