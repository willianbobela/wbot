WBOT - built-in auto-hunt for Talisman Online clients (v3.30)
===========================================================================

Requirements
------------
- One of these client.exe builds (wbot_client.py checks the bytes and does nothing on any other client):
    * Nimbus client.exe (2020, UPX packed, plain-text ui/*.lua and ui/*.xml) - tested.
    * Official client.exe 13,127,680 bytes (2026-10-27, compiled UI .dat files) - window tested in game.
    * Official client.exe 13,066,240 bytes (2023) - same code, not tested in game.
- Windows 10 or newer: nothing to install, a portable Python 3.14 comes in the "python" folder.
  Older Windows (7/8): install Python 3 from python.org; WBOT.bat uses it automatically.

Changes in v3.30
- Warehouse: an item is put on a stored stack only if the whole stack from the bag fits (maximum of the item). If not, it goes to the first empty slot, lowest number first. Before, the bot kept trying the same stack and left the item in the bag.

Changes in v3.29
- Teams panel: "Update panel" now really loads the new version (it only refreshed the drawing). Coming from an older version, close the client that shows the panel and open another one once.

Changes in v3.28
- Teams panel: new "Active team" box on each team. Check it and the Windows taskbar groups those characters; in the game they leave the team they are in and join this one, following its leader. Who is inside a cave changes after leaving it.

Changes in v3.27
- New "Guilds" tab: ranking of guild activity. WBOT reads the game's guild ranking once per hour and shows who gained more prosperity in the last day, 3 days, 7 days or since the first reading, the gain per day and when each guild last gained.

Changes in v3.26
- Snake Cave guild quest / chosen bosses: the team now always kills the mobs standing on the way back from the entrance (two Jungle Boas in the corridor, and the ghosts before the Ghost Wind Tao), so who dies can run back.

Changes in v3.25
- Fixed a freeze of the client ("not responding", closed by WBOT.bat after 90 s), mostly while fighting or opening bodies.

Changes in v3.24
- Quest tab: one Start button for each kind of quest: my quests (the checked ones), dailies, new quests (route) and reputation / repeatable. Each one does only its own quests. Only the running one shows Stop; clicking another one switches.
- Start reputation: does the repeatable quests over and over, and goes back to the NPC if it lost them.
- If there is nothing to do, the bot says why in the chat instead of just hunting.
- Team: the leader no longer waits for members on quests the leader did not check (it stayed hunting around for 5 minutes).

Changes in v3.23
- Teams panel: a character saved in more than one team always goes to the team you opened (window title, taskbar and in-game team).
- "TEAM 17" is always number 17, even after another team is deleted.
- On the other teams' cards the character shows "in TEAM 17" while it plays there.
- ENTER ALL TEAMS: each character enters only once, in the last team you opened with it.

Changes in v3.22
- Caves without a Fay: a team member on Hold (or stuck) inside the cave asking for potions no longer makes the leader
  enter and leave the cave again and again.

Changes in v3.21
- Teams panel: the account names are hidden ("Account 1", "Account 2"...) every time the game opens. "Show accounts" shows them.

Changes in v3.20
- "Leader" in the teams panel also works when the current leader entered with "Enter alone" (his bot ignored the click).

Changes in v3.19
- Teams panel: "Leader" button on every character of a team: click it and he becomes the leader in the game. The panel says if it worked.

Changes in v3.18
- Team leader: click the icon of a character in the teams panel and he becomes the leader in the game too (followers follow him). Changing the leader by hand in the game is no longer undone by the bot. New "Leader" button in the menu next to the team portraits.
- Teams panel: the "Cancel login" and "Close team" buttons were removed from the team cards.
- Follow: on the way to a cave, followers no longer stop (or teleport back) to take a quest the leader already had, like the one of White Eagle in Sky Village.
- WBOT.bat no longer gets stuck when a frozen client is still being closed by Windows (the panel said "WBOT.bat is closed").
- Open the new WBOT.bat, press Update panel and reload all bots.

Changes in v3.17
- World 2: the bot now knows the real ground of the map. It measures the walking distance and no longer picks quests, shops or NPCs on the islands when it cannot get there (the island flights are not used by the bot yet).
- A teleport planned before Stop, or before you changed map by yourself, is no longer followed: this was sending characters away from Moon Dragon Village.
- "Fighting" potions: the message now says where they are sold (Torn Land / Wuhua, level 85+).
- Bag full: if a trip frees fewer than 4 slots, the next one is only after 15 minutes, with a warning.

Changes in v3.16
- A frozen client that takes minutes to close is now opened again (it was left closed without a message).
- WBOT.bat writes in ui/wbot_ajudante.txt when this PC loses the internet and when it comes back, and saves where a frozen client was stuck (ui/wbot_travou_*.txt).
- Open the new WBOT.bat.

Changes in v3.15
- Quest tab: new box "Moon Dragon Village" (daily quests, level 61+). The bot takes the 5 "Find..." quests at the Bulletin Board, does them all and delivers them.
- Quest tab reorganized; quest kinds and blocked NPCs moved to "Filters / NPCs".
- -wbotr / Reload bot: the WBOT window stays open, in the same tab.

Changes in v3.14
- No Fay in the team: after 2 deaths (or 3 minutes without filling HP) the team only leaves the cave to buy potions when someone has less than half of "Quantity per potion". Otherwise it keeps going and everybody refills after the cave.
- All team members need this version: reload the bots.

Changes in v3.13
- Cave entry when the server is full ("Scenario just reached maximum amount limit"): the bot asks much faster, using only the way that really opens the NPC dialog, and the status says there is no place yet.
- Followers standing at the cave door now ask to enter together with the leader. When one gets in, the others join the same cave.
- Team without Fay: while followers buy potions, the leader goes ahead to the cave and waits inside before starting.
- Reload the bot on all team members.

Changes in v3.12
- Quest tab: new "BLOCKED NPCS" list. "Block target" blocks the selected NPC; "Block route" blocks where the bot is going right now.
- Flower Faerie (friendship quests): only in a team with someone from your friend list.

Changes in v3.11
- After a disconnect (or a bot reload), a character that was following goes back to following. It no longer starts the cave mode that was checked in the Caves tab.
- Cave run: 3 deaths in a row alone, without moving on, and the bot gives up the cave (follows the team leader, goes to the hunt point, or stops) and tells you in the chat.
- Buying potions: the way back is now counted too, so the shop on the map where you hunt comes first (World 2 included).
- Reload all bots to get this version.

Changes in v3.10
- Weapon change is now an option (Gear tab, "Change the weapon too"), OFF by default. When on, only for a weapon of the same kind.
- Enhance: your own items go first, up to the maximum level for your character. The bag is used only after all of them are at the maximum.
- Auto sell: new Weapon row. Only weapons that were never enhanced are sold (Lv 1, +0, no gem).
- Teams panel: a new account shows an empty character line, so you can enter with it or put it in a team.
- Teams panel: the X (take out of the team) is always there, even for characters logging in or in the game.
- Open the new WBOT.bat and reload all bots.

Changes in v3.9
- Opening WBOT.bat now closes the old WBOT.bat window by itself (also old windows left at "Press any key").

Changes in v3.8
- Worlds are now separated: characters with the same name on different worlds no longer share settings and files. Each world starts with a copy of the settings you had.
- Teams panel: "World" button. The list, the teams, ENTER ALL TEAMS and FORM ALL TEAMS follow the selected world. A team cannot mix worlds.
- The world is also found when you log in by hand.
- On start list: new tasks Warehouse, Send spares to keeper and Enhance.
- Team card warns "no tank" (no Monk in the team).
- Two new options after entering: bot back as it was, or everybody idle.
- Open the new WBOT.bat and reload the bot on ALL characters: old versions cannot see the new team files.

Changes in v3.7
- Teams panel: characters of the same team now form the team by themselves after login, no matter how they logged in (reconnection, manual login), not only with ENTER TEAM.
- New button "Form team" on the team card: shown when the characters are in the game but not in the same team. The leader invites everybody again and the bot of each one is not changed.
- New button "FORM ALL TEAMS".
- "Enter alone" keeps the character out of the panel team.
- Open the new WBOT.bat and reload the bot on characters already in the game.

Changes in v3.6
- Teams panel: "Reload bot" (same as -wbotr) for a team, for one character or for everybody in the game. Who was running keeps running.
- Teams panel: "Update panel" loads a new version of the panel without closing the client (open the new WBOT.bat first).
- "Close team", "Delete team" and "Copy to all teams" now ask in a separate window (Yes / No).
- A client that crashes (memory error) is opened again; before, WBOT.bat could think that you had left on purpose. The log now also shows the memory in use at that moment.
- Weapons: the bot now wears the strongest weapon at this moment (enhanced level, + and color), at any level when it is already bound.

Changes in v3.5
- Teams panel: "On start" list. Click it on the team card and choose what the team does by itself after entering: guild quests, caves (with number of runs), quest route, sort items, buy potions, hunt.
- On entering, each character checks the mail, stores items in the warehouse, sends spares to the keeper and sells the rest.
- If somebody is missing, the others hunt at the leader's hunt point ("Set here") and start the list when he arrives. "Start now" does not wait.
- Stop on the leader pauses the list. Continue, Pause, Skip and Restart in the panel. -wbotr and a connection drop continue at the same task; a new server day starts again.
- Only WBOT.bat is left in the folder: the 3 .py files moved to wbot_app (WBOT.bat runs them by itself).

Changes in v3.4
- Teams panel: the team now forms by itself in the game. The leader you chose invites the others, pick mode goes to Free and the members follow him (the leader stands still).
- Works for characters that never teamed before. If somebody else is the captain, the leadership goes to the leader chosen in the panel.
- WBOT opens by itself on characters that enter as a team.
- Team > Edit: choose "members follow the leader" or "only form the team".
- With everybody already in the game, the team button puts them together.
- The panel shows warnings: bag full, no HP potion, gear score, and guild quests done.

Changes in v3.3


Changes in v3.1
- Fixed: the teams panel was placed off the screen and the login screen looked empty.
- The game login is only hidden when the panel is really on the screen.
- Clients opened with an older WBOT version are never chosen as the control client.

Changes in v3.0
- New login panel (official client): teams instead of the Accounts list. One client stays at the login screen as the control panel and opens the others.
- Characters of all accounts with class, level, search and filters; turning 3D character with items before entering.
- Teams of up to 5: ENTER TEAM / Complete team, live status of each character (opening, logging in, queue number, in game, dropped), Cancel login, Close team, ENTER ALL TEAMS, CANCEL ALL LOGINS.
- "From saved teams" makes the teams the bot already remembers. Click the class icon to choose the leader.
- Password is shown as * while typing (still saved as plain text on this PC).
- Windows taskbar: one group per team, with a coloured number (can be turned off).
- "Original login" shows the game login again. Without WBOT.bat the original login is used.
- Close the old WBOT.bat and open the new one before opening the clients.

Changes in v2.199
- Fix: the test commands -wt1/-wt2/-wt3 (and the Re-Login button) did not work in v2.198 (the official client has no Lua "debug" library).
- Enter the world again after updating, then try the commands.

Changes in v2.198
- Diagnostic commands to find why loading the WBOT disconnects (since 12/12 22:10): -wt1, -wt2, -wt3. Each writes ui/wbot_diag.txt.
- They work after entering the world with this version (relog first).

Changes in v2.197
- White Horse is kicking the extra characters of this PC about 1 minute after they enter the game, with or without the bot (only the first one stays). This is the server, not the bot.
- WBOT.bat no longer reopens a client in a loop: after 2 drops in a row less than 150 s after entering, it stops reopening that account.
- Run the new WBOT.bat.

Changes in v2.196
- After a drop inside the game the official client closes. WBOT.bat now opens a new client for the same account, enters the same world and character, and the bot starts again as it was (up to 5 times per account in 30 min). Needs the account password saved in the Accounts list.
- Run the new WBOT.bat.

Changes in v2.195
- Fixed: after reopening WBOT.bat, a drop at the world list stopped with "no saved password for None". WBOT.bat now remembers which account each open client is using (ui/wbot_clientes.txt).
- Run the new WBOT.bat.

Changes in v2.194
- Fixed: the client dropped when typing -wbotr (or -wbot) right after entering the world. The chat hook is now removed as soon as you enter the world, and -wbot/-wbotr are caught without it.
- Fixed: after a drop, the reconnect could go to the wrong world (the one highlighted on the list instead of the one the bot chose).
- Run the new WBOT.bat.

Changes in v2.193
- World list: the Ok is clicked in under 1 s (it took about 4 s).
- "Connecting to the server, please wait a moment (N)": if the client is not in the queue or on the character screen after 18 s, the bot presses Cancel and chooses the world + Ok again, until it gets in.
- Run the new WBOT.bat.

Changes in v2.192
- Disconnect fix: clients that were already in the game when WBOT.bat was opened now reconnect too (the account is found from the character name).
- The "Connection interrupted" box is now confirmed by the game itself (the background Enter did not close it).
- Run the new WBOT.bat.

Changes in v2.191
- Disconnect in the game ("Connection interrupted"): the client logs in again by itself with the saved password, keeps trying until it gets in (login queue, busy server) and starts the bot again exactly as it was (Start, quests or route). If the bot was stopped, it stays stopped.
- If the team leader dropped, whoever became leader gives the leadership back when he returns (or invites him again if he left the team).
- Run the new WBOT.bat.

Changes in v2.190
- Follow ("Take leader's quests"): followers now take a quest only after the followed character accepts it (before, opening the quest window was enough).

Changes in v2.290
- Login screen: "New panel (test)" button at the end of the Accounts list. Shows the saved character in 3D, turning, before the queue.
- "Hide original login" moves the game's login box off the screen; saved accounts still log in.
- "Taskbar by team": one group per team in the Windows taskbar, with a colored number icon and the character name.
- Close and open the new WBOT.bat before the login screen.

Changes in v2.289
- Team invites are now accepted automatically on a client that was just opened. Before, the invite box stayed open and blocked the next invites (Team memory, reconnect, Hell Print).
- A frozen client (window not responding for 90 seconds) is now closed and opened again by WBOT.bat, with the same rules as a connection drop.
- The leader gets a chat warning when a member does not accept the invite.
- Close and open the new WBOT.bat, then -wbotr on every character.

Changes in v2.288
- The team now notices when it has no Fay (offline, left the team, in another map).
- No Fay: healing potions are bought before entering a cave and after finishing it, when below half of "Quantity per potion".
- Fay lost inside the cave: after 2 deaths, or 3 minutes without filling HP, the team leaves, everyone buys potions and goes back in.
- Cave mode without a Fay: everyone revives alone instead of waiting.
- New box in Loot > Potions: "No Fay in team: stock up for caves" (on by default). Needs a healing potion on the hotkeys.
- Run WBOT.bat again and use -wbotr on all characters.

Changes in v2.287
- Snake Cave: the team now fights back when a mob shoots from far away (Elite Vampire Ghost at the Ghost Wind Tao altar, Elite Captain of Snake Head). They were standing still, taking damage without attacking.
- The "do not attack through walls" rule is now used only in the Snake Cave spiral, where the path is narrow.
- Snake Cave: the leader no longer gets stuck in the hall before the Ghost Wind Tao looking for a target.
- Ghost Wind Tao: the bot does not pull idle mobs from the corridor before talking to him.
- All team members need this version (-wbotr).

Changes in v2.286
- 2023 official client: WBOT.bat no longer crashes (KeyError 'cam_site') when it is opened again with the game already running.
- A problem in one client no longer closes WBOT.bat for the others.
- If the window says "no access (error 5)", the game is running as administrator: open WBOT.bat with "Run as administrator".
- Only WBOT.bat changed: close it and open the new one.

Changes in v2.285
- Gear tab redone: it now shows only what needs fixing on the selected character, one line per piece, with a button that solves it.
- Wear: puts on the better piece that is already in the bag (also works for your other open characters, bot running or not).
- Send: the character that has a spare piece goes to the mail now. The keeper passes it on.
- Collect: the piece already arrived by mail, go and get it.
- Where: nobody has one; opens the Cyclopedia on that item to show where it comes from.
- A piece its owner will still use is no longer offered to another character.
- Characters with something to fix come first in the list.
- Run WBOT.bat again and type -wbotr on all characters.

Changes in v2.284
- Caves: after -wbotr, Reset or Stop/Start inside a cave, the route goes on from where it was. It no longer walks back to bosses that are already dead.
- The memory is cleared when you leave the cave. The first -wbotr into this version still starts the route from the beginning.

Changes in v2.283
- New: Team memory (Team tab, on by default). After login, once the character has been online for 30 seconds without a team, the saved leader invites it back and sets the loot to Free.
- If the character (or the leader) is already in another team, nothing happens: it stays there.
- If you leave the team by hand, nobody invites you again until your next login.
- "Forget" clears the saved team of that character. Only characters with WBOT loaded from the same folder.
- All characters need this version. Run WBOT.bat again.

Changes in v2.282
- Reset cave: only the leader needs the "Reset cave" box. Characters following the leader (Follow on, bot running) now leave the team and join again by themselves.
- All team members need this version.

Changes in v2.281
- Bamboo Valley: new mode "All quests (best route)" (Caves tab). Takes every Bamboo Valley quest at the Wounded Panda and the White Cloud Master, does all of them in one single run by the shortest way, leaves by the Myth Stele next to the Evil Chieftain and delivers everything. Includes the two quests outside the cave (the letter and the Green Bamboo Snakes).
- Followers take, talk to the four people and deliver by themselves; the leader waits for them.
- Quests already done are skipped. Level 10+.
- All team members need this version: -wbotr.

Changes in v2.280
- Cave bosses: when a boss is already hitting someone of the team, the tank attacks it at once. Before, if the boss was hitting the Fays and not the tank, the tank kept dropping it ("boss: later") and stood still.
- Only -wbotr is needed.

Changes in v2.279
- Caves: nobody in the team attacks a mob on the other side of a wall any more (Snake Cave spiral). If a melee character cannot reach the target, the whole team lets it go and moves on.
- Guild quest + reputation quest: after the cave the guild quest is delivered first; the reputation quest is delivered on the way back to the cave.
- Cave exit: an old dialog left open no longer blocks leaving the cave.
- All team members need this version.

Changes in v2.278
- Gear: "Share gear by itself" (off by default, one box for all characters of the folder in that world). Free gear that someone else needs goes to the keeper; the keeper collects the letters and mails each piece to who gains the most; who receives it collects the letter and wears it.
- On the keeper, the button becomes "Collect and deliver".
- Auto sell no longer sells gear the character will still use.

Changes in v2.277
- Quests: the Accept click no longer gets lost (it was lost when many clients were open); it clicks again if the quest did not enter. The leader no longer waits for a member who cannot take the quest. Run the new WBOT.bat.
- Gear: the bot wears by itself the best piece that is in the bag (empty slot at any level; replacing up to level 30, you can change it).
- Gear: choose a keeper per world. "Send unused to keeper" mails the free gear the character will not use. "Send ALL (worn too)" also takes off and mails what is being worn, after a confirmation window.
- Bound items are never sent.

Changes in v2.276
- Loot: every body is checked before the next step (quest, Follow, cave). Bodies left behind and mobs killed by team members nearby are looted too, with the same rules (Never pick, Keep, No Auto Loot).
- Enhance: with the "ENHANCE these" list empty, the bot now enhances the weapon and assistants of part 1 (or the equipped weapon) instead of doing nothing.

Changes in v2.275
- Guild quests: a character without a guild no longer holds the team. After a few refused tries at the Janitor it waits outside, the leader does not wait for it at the Stone of Sword, and it joins the team for the cave.
- Follow: a dialog left open from before no longer freezes the follower at a cave entrance.
- Type -wbotr on all characters.

Changes in v2.274
- Fixed: WBOT.bat of v2.272 and v2.273 did not open ("No module named '_socket'").

Changes in v2.273
- Quest route: before going far away, asks the NPCs nearby for quests they may have, even when the game's quest list does not show them.
- After delivering, asks the same NPC once more; the log now shows every quest it offered and why it was not taken.
- Start now always chooses the next quest again (it kept the old far trip after Stop/Start). Checking a quest while the bot is going far makes it do that one first.
- The leader waits at the NPC while the team is still delivering.
- Fantasy Palace: the last boss can be unchecked (none checked = all).

Changes in v2.272
- Login: when the login server is offline, WBOT.bat waits for it and logs in again by itself when it is back, one client every 3 seconds (it used to keep clicking all night). The screen shows "Server offline: waiting...".
- Stuck on the world list with a dead connection: goes back to login and enters again. Never while you are in the queue.
- When everybody drops at the same time, the "too many reopens" limit no longer leaves clients behind.
- Close the old WBOT.bat and run the new one.

Changes in v2.271
- Fixed: with a slow mount (5 s) the bot thought the character was stuck while mounting, took the weapon off and cancelled the mount; the team then came to "defend" it. Characters could lose about a minute in town.
- Taking an item off no longer counts as being attacked.
- Gear tab: identified and bound now read from the game data (no more "?"); shows which Identify Gem is needed; defense now uses the real item level.
- Followers now take the right Transport Fay to the cave the leader entered (Rattan Cave: via Sky Village and Tiger Mountain, not West Suburb). Follow is unchanged everywhere else.

Changes in v2.270
- Fixed: the bot was closing clients by itself. When a character got stuck, an error stopped the bot from refreshing its position, and it wrongly decided the server was not answering.
- Unstick (taking one item off and on) now really works; before it failed every time in the game.
- The client is only reopened after 90 s stuck with no sign from the server at all.

Changes in v2.269
- New "Gear" tab: equipment report of all your characters, by world. For each part of the body: OK, low level (shows the item for the level), white, or empty.
- Shows when a better item is already in the bag of that character or of another one in the same world.
- "Save report" writes ui/wbot_report_<world>.html to see everyone at once in the browser.
- Each character shows up after it enters once with this version.

Changes in v2.268
- New box "Help team without quest" (Caves tab): the leader runs the cave even when the stone gives no quest to that character; followers still take and deliver theirs. With Repeat, it goes on until nobody can take the quest.

Changes in v2.267
- Daily counter of guild quests for every character (leader and followers), shown in the Team tab and the Caves tab. Resets at 00:00 server time.
- When a character reaches the daily limit, its cave mode is unchecked, also on followers.

Changes in v2.266
- Stuck characters: the bot now keeps trying until the position is refreshed (it used to give up after 2 tries), and alternates the weapon with boots, armguard, belt, cuff and kneepad.
- Bag full while stuck: swaps with a bound piece from the bag instead of needing a free slot. Inside caves the bot keeps the last bag slot free.
- Guild quest: stops when the leader reaches the daily limit, and unchecks that cave mode.
- Rattan Cave shortcut: also used by followers when the leader is already inside.

Changes in v2.265
- Rattan Cave: much shorter walk from the Tiger Mountain Transport Fay to the entrance, over the two village bridges (about 320 steps instead of 650). Followers take it too.

Changes in v2.264
- New cave: Rattan Cave (Caves tab). Modes: Full cave, Guild quest (kill list) and "Or only these bosses" (Golden Macaque Head, Tiger King, Aborigine Officer, Evil Tao Beard).
- Guild quest "Battle in Rattan Cave": "Guild: take and deliver" and "Repeat (guild: 3 a day)" work as in the Snake Cave. There is no reputation quest for this cave, so that box is hidden here.
- Caves: if the exit NPC is close but behind a wall, the bot walks around it.
- All characters must run this version: type -wbotr on all of them.

Changes in v2.263
- Queue to Login: the account name on the character card is now hidden by default. "Show" / "Hide" button next to it; your choice is remembered.
- Run the new WBOT.bat.

Changes in v2.262
- Queue to Login: the character card is now saved for every character that enters the world, even with WBOT closed (before, only with WBOT loaded).
- Card: item descriptions are shown when you hover the items (they were never saved before).
- The WBOT version is shown in the queue box.
- Run the new WBOT.bat. Each character has to enter the world once more to fill its card.

Changes in v2.261
- Guild window (G): new buttons next to it that walk the character there: Guild warehouse (opens it), Stone of Sword, Stone of Life, Guild shop and Leave demesne. Uses the Guild Token when you have one. The clicked button turns into "Cancel".
- If the bot is running, the button stops it first; press Start when you are done.
- Run the new WBOT.bat and type -wbotr.

Changes in v2.260
- Buying potions while resting (quest mode): on the way back the bot kept restarting its path and hardly moved. It now finishes resting where it is and then goes back to the quest.
- Type -wbotr to load it.

Changes in v2.259
- Mini game: the boss no longer flies out of the arena when the queue dropped and came back (the game kept two copies of the panel and both were moving it).
- Errors of the mini game and of the character card now go to ui/wbot_ajudante.txt.
- Run the new WBOT.bat. A client that is already in the queue keeps the old panel until it is reopened.

Changes in v2.258
- Queue to Login: new "Character" card. Shows who will enter with the worn items (hover for the item text), level, class, where it was last seen and the last team. Arrows show the other characters of the account.
- Each character has to play once with this version (WBOT loaded) to fill its card. Keep WBOT.bat open.
- Queue to Login: new "Mini game" button. Offline boss fight in the Senior PK Arena while you wait; click to walk, Strike / Heal / Dash. You can change the boss name and portrait. Nothing is sent to the server.
- Run the new WBOT.bat and type -wbotr on all characters.

Changes in v2.257
- "All" panel: new row only for the team leader.
- "Reset team": everyone leaves, the leader invites them again in the same order and pick mode goes to Free. Not while someone is inside a cave. Members without WBOT accept by hand.
- "Free / Dice / Lead": change the pick mode with one click.
- Run the new WBOT.bat and type -wbotr on all characters.

Changes in v2.256
- Cave: after dying, the leader waits for the team at the respawn place before going back (it was running back to the boss alone and dying again and again).
- Stuck character (the game shows it standing in one place while the server has it somewhere else): the bot takes the weapon off and puts it back on, which refreshes the position. Keep one free slot in the bag.
- If the server does not answer at all (dead connection), WBOT.bat closes that client and opens it again, same character and world (needs Reconnect on and a saved password).
- The leader gives more time to a team member who is far but on the way.
- Run the new WBOT.bat and type -wbotr on all characters.

Changes in v2.255
- Fay and leader now ignore a team member who is on another map (not healing, not reviving, not waiting for him); he counts again when he comes back.
- Team tab: a box next to each member. Unchecked = not with us, for all your characters (12 h).
- Cave mode: chat warning (Fay and leader) when the Fay has no "Revive key"; the dead character's status says why nobody revives.
- Run WBOT.bat again and type -wbotr on all characters.

Changes in v2.254
- Follow: when the leader takes two teleports in a row, the follower now takes both in order (it was walking to the second station).

Changes in v2.253
- "Login server is busy": WBOT.bat no longer closes the client. It keeps trying to log in on the same client (every 5 s, then 10 s) until it gets in.
- Close WBOT.bat and open the new one (no -wbotr needed for this fix).

Changes in v2.252
- Auto sell never sells what you are using: any item on a hotkey, potions of the same kind as the ones on your hotkeys, and pet food when "Feed pet" is on. Important with the new selling on every cave run (v2.251) if "Others" white is marked.

Changes in v2.251
- Cave run now sells: with "Reputation quest too" (Snake Cave, Happiness Hall) the team sells at the Reputation Merchant when taking the quest (before the cave) and when delivering it.
- Other caves: when leaving with the bag full or almost full (6 free slots or less) it sells at the nearest shop outside the door before going on.
- "Go sell" clicked inside a cave leaves through the door and sells at the nearest shop; no Guild Token spent.
- Followers sell together with the leader ("Sell items with followed" on the Team tab). Only what is marked on Auto sell is sold.

Changes in v2.250
- Hunt point after cave: when the guild quest ended inside the Guild Demesne (daily limit), the bot stayed there with "Failed to auto-path". Now it leaves through the Janitor first and then travels to the hunt point.
- Same fix for a normal Start inside the Guild Demesne with the hunt point on another map.

Changes in v2.249
- Bot frozen at "Cave: Ready" for more than a minute after the boss died (Snake Cave): fixed. Each -wbotr without closing the game made every NPC dialog be handled one more time, and the bot waited for all those repeated clicks.
- Taking / delivering quests, shops and teleport dialogs should also answer faster on clients reloaded many times.

Changes in v2.248
- Guild quest: characters that follow a follower (A follows B, B follows the leader) now take, deliver and answer the cave reset too. Before, the leader left the team and waited for them forever.
- Reset cave: the leader only breaks the team after every member answered. No answer in 30 s = the team is kept and the chat says who did not answer.
- Reset cave: if you put the team back by hand, the bot does not leave it again and goes on.
- Cave run: the leader also waits for and protects characters that follow a follower.

Changes in v2.247
- Attack intensity (LOW / MEDIUM / HIGH) now works in every mode: normal hunting, quests, caves and Follow.
- The "Target" tab is now "Attack": three cards explain what each intensity does.
- HIGH never stops for mana. MEDIUM rests between fights. LOW rests a few extra seconds before the next mob.
- Run the new WBOT.bat, then -wbotr on every character.

Changes in v2.246
- Team tab, Follow: new "Attack intensity" gauge. LOW saves mana, MEDIUM (default) hits the leader's target until it dies, HIGH hits together with the tank and ignores mana.
- Mana rest is no longer cut short: below the "MP rest pot" % the follower drinks, sits and stays until it is full or the 15 s are over. Only being attacked interrupts it. Works without a potion key too (just sits). Mana classes only.
- A resting Fay still heals whoever is in range, without moving.
- The leader running a cave waits for members resting mana ("Wait for team members").
- Run the new WBOT.bat, then -wbotr on every character.

Changes in v2.245
- Team tab: the Follow options now show only while Follow is on.
- The Guild Token / Return Charm keys moved to their own box (they work in every mode, not only in Follow).
- Run the new WBOT.bat, then -wbotr on every character.

Changes in v2.244
- Cave bosses: the tank no longer stops hitting a boss that dodges or blocks for a few seconds (it could stand still for a minute, mostly when alone).
- A boss killed early is marked as done at once; no more searching for it.
- Follow: when the leader leaves the cave by the exit NPC, the followers leave by the same NPC instead of spending the Guild Token and walking back from Stone City.
- If you skipped v2.243: run the new WBOT.bat, then -wbotr on every character.

Changes in v2.243
- Caves in Follow: the leader now counts the members that only follow. If a member is fighting he stops, goes back and helps; he waits for members left behind.
- A follower with the bot stopped: the leader tells you in the chat and waits 60 s once.
- The leader no longer pulls the next idle mob (or the boss) right after a kill or loot.
- Before a boss: everyone alive, 90% HP and Fays with 50% mana. Defends the team first if someone is attacked while waiting.
- After being revived the leader waits for the team to be healed before going on.
- Reset button and -wbotr now work every time (before, only the first time after opening WBOT.bat).
- Run the new WBOT.bat, then -wbotr on every character.

Changes in v2.242
- Happiness Hall: when the quest is done in the middle of the cave the bot no longer crosses the full rooms. It leaves with the Guild Token, or walks back the way it already cleared, and fights whatever attacks it.
- The tank no longer walks away right after a kill while other mobs are still on it.
- Before every cave boss the tank waits until the whole team is at 90% HP; the Fay heals everyone up.
- Happiness Hall entrance: the team goes around the corridor boss, as far from it as possible.
- Guild quest mode: the checked bosses are now killed too, even if the quest does not ask for them.
- Type -wbotr on every character.

Changes in v2.241
- Guild Demesne: followers now walk around the wall to the Stone of Sword (they were stuck against it).
- A character stuck in one place while going to an NPC now tries other ways: closes dialogs, steps aside, walks straight, dismounts.
- Guild quest: the mode no longer stops just because the way to the NPC took too long.
- Only -wbotr is needed, on every character.

Changes in v2.240
- Guild quest caves (Snake Cave, Happiness Hall): pressing Start in the middle of the cave now continues from where you are. It checks the quest counters of the whole team and only does what is still missing.
- It remembers the points, bosses and gates already done in this cave (also after Stop/Start and -wbotr), so it no longer walks back to a dead boss.
- If something was left behind, it goes back for it once, taking the shorter way.
- Only -wbotr is needed.

Changes in v2.239
- Fight back in caves: the tank no longer leaves a fight halfway when the mob takes a few seconds between hits.
- Follow in caves: followers now take the Snake Head Witch teleport right after the leader (they were walking all the way around and the leader waited 2 minutes).
- Recovering HP: the character sits (X) while resting and stands up before walking or fighting. Needs WBOT.bat open (official client).
- Only -wbotr is needed, on every character.

Changes in v2.238
- Snake Cave spiral: the tank no longer gets stuck aiming at mobs on the other side of the wall.
- Dropping a target now really works in the whole bot (the game ignores the "clear target" call): less time lost on unreachable or wrong mobs.
- Only -wbotr is needed.

Changes in v2.237
- Team menu: a third row of 5 blank buttons on each member and on the "All" panel (no function yet).
- Run the new WBOT.bat, then -wbotr.

Changes in v2.236
- Team menu: new "All" panel above the first member. The same 10 buttons, for the whole team at once.
- Follow, Mount, Start and Hold only change who is not in that state yet; the button becomes Unfollow / Dismount / Stop / Free when everyone is.
- Mail and Sell skip characters inside caves and tell you who was skipped.
- Mount right after Come now works at once.
- Run the new WBOT.bat, then -wbotr.

Changes in v2.235
- Team menu (next to each portrait), 7 new buttons: Attack (my selected target, also while holding), Follow, Mount, Start/Stop, Back (stop attacking, move away from the boss and hold), Mail and Sell (go to the NPC and come back).
- Mail and Sell are disabled while that character is inside a cave (they work in the Guild Demesne).
- Mail / Sell show Cancel during the trip. The other character answers in your chat when it cannot do it.
- Run the new WBOT.bat, then -wbotr on all characters.

Changes in v2.234
- Menu next to each team member: 3 buttons now work.
- "Come" (top left): that character comes to you from anywhere, without fighting on the way, and waits 15 seconds next to you.
- "Hold" (bottom left): that character stays at the position where it is now. It heals who is in range, uses potions and only fights back. The button changes to "Free" to release it.
- "Reset" (bottom right): reloads the WBOT of that character and presses Start.
- All characters need this version: close and open WBOT.bat, then -wbotr on all of them.

Changes in v2.233
- After a reopened client enters the world, the bot now really starts again as it was before the drop (Follow, quests or hunting). It was coming back stopped.
- If you had pressed Stop before the drop, it stays stopped.
- "Auto enter (login)" with "+ Start" now also starts the bot in a client that was just opened.
- Close and open WBOT.bat.

Changes in v2.232
- "Connection interrupted" in the game: the bot now closes the disconnected client by itself after 5 seconds and opens a new one with the same account, world and character; the bot starts again as it was. Before, the client stayed on that message until you closed it.
- Needs WBOT.bat open, the account password saved in the Accounts list and "Reconnect if the connection drops" ticked (Save tab). If you leave the game on purpose it is never reopened.
- Also works if you open WBOT.bat when the client is already on that message.

Changes in v2.231
- Going to the hunt point ("Set here") from far away now uses teleports (Transport Fay, Guild Token, Return Charm) instead of walking all the way. Economy mode still walks.

Changes in v2.230
- Guild Demesne: followers no longer get stuck on the wall between the Stone of Sword and the Janitor ("Failed to auto-path").
- Guild / Reputation quest boxes: changing them while the bot is running now takes effect on the next Start, so the leader does not leave the team halfway.

Changes in v2.229
- Happiness Hall redone like the Snake Cave: "Full cave" and "Speed run" find their own way around walls, and you can pick bosses by name.
- "Reputation quest too" (Happiness Hall and Snake Cave): also takes the Reputation Merchant quest for the same cave, delivers it on the way out. Optional.
- "Hunt point after cave" (Caves tab, all caves): when there is nothing left to do in the cave, the character goes to the point saved with "Set here" and hunts there. Guild quests: after the daily limit. Reset cave / speed run: when the server refuses more entries.
- The window changed: close and run WBOT.bat again, then -wbotr on every character of the team (all must run this version).

Changes in v2.228
- Faster combat: the bot now reacts about 5 times per second in fights, Follow, caves and as Fay (it was once per second). Dialogs, quests and shops keep the old pace. Close and run WBOT.bat again, then -wbotr.
- Team: followers attack the tank's target as soon as the tank reaches it. Bodies are looted after the fight, not in the middle of it.
- Fay: goes back to attacking right after healing, and attacks bosses with area damage from a safe distance.
- Fight back: two boxes now, "Fight back outside" and "in caves" (both on by default).
- New "Died: run back, no fight": after dying the character rides back to the team without stopping to fight. "leave rest at HP %" is used while the team is fighting.
- Guild Token is used before the Return Charm everywhere. The bot checks which item is really on each key.

Changes in v2.227
- Cave run: when the trip to the cave needs two teleports, the bot talks to the Transport Fay again as soon as it arrives. Before, it started walking to the cave, stopped and came back.

Changes in v2.226
- Going to the Snake Cave now uses the right teleport (Stone City > Sky Village > The Wounded Camp), chosen by the real walking distance.
- Cave run: Start no longer reuses the teleport planned before Stop.

Changes in v2.225
- Fixed: the leader's client closed by itself when "Reset cave" / guild quest repeat rebuilt the team (Pick Mode "Free").
- If a client closes by itself or drops while playing, WBOT.bat opens it again, logs in (saved password), enters the same world with the same character and the bot continues as it was. Turn it off in the Save tab ("Reconnect if the connection drops").
- If you leave with Exit Game (or the window X), it is never reopened.
- When the leader comes back, the leadership is given back to that character (and invited again if out of the team).
- Follow keeps following the same person when the leadership or the team order changes.
- Open the new WBOT.bat and type -wbotr on all characters.

Changes in v2.224
- Happiness Hall: new mode "Guild quests (kill list)". "Guild: take and deliver" and "Guild: repeat (3 per day)" work there too.
- Follow in caves: if there is a wall between the follower and the leader, the follower walks around it before attacking.
- Mount in caves: only when the mount is +7 or higher (or with Rider's Charm active).

Changes in v2.223
- Snake Cave guild quest, full cycle (Caves tab, Snake Cave): "Guild: take and deliver" goes to the Stone of Sword in the Guild Demesne, takes the quest, runs the cave, comes back with the Guild Token and delivers.
- Followers take and deliver the quest too; the followed character waits for all of them.
- "Guild: repeat (3 per day)": does it again until the Stone of Sword does not offer it any more. With a team, run it on the team captain (the cave is reset between runs).

Changes in v2.222
- Snake Cave (guild quest list / chosen bosses): the bot no longer wastes time targeting snakes on the other side of the wall in the spiral. Mobs of another group are ignored, and a target it cannot reach is dropped after 2.5 s (was 8 s).
- Snake Cave: moves on faster after clearing a group.

Changes in v2.221
- Quest tab: new box "Team: do leader's quests" (off by default). Off = in a team, "Start quests" does only the quests you checked. On = follows the leader and takes his quests, as before.

Changes in v2.220
- New box "Economy: walk, no teleport": in the same map the bot walks instead of paying the Transport Fay or using the Return Charm / Guild Token. Teleports are still used to reach another map, or if it gets stuck.

Changes in v2.219
- Going to a cave, quest or shop now uses the Transport Fay whenever it shortens the way (before, only when it saved a lot).

Changes in v2.218
- Snake Cave: new mode "Guild quest (kill list)" (Caves tab). Kills exactly the mobs of the guild quest with the whole team, waits for everyone, skips what everyone already finished and leaves when all are done.

Changes in v2.217
- Follow: slow mounts (more than 1 s to mount) are only used when the followed character is mounted or out of sight. Slow mounts are no longer cancelled by a second key press.

Changes in v2.216
- Team > Follow: new "Defend team members" box, and "Only when his HP is below %" (HP of the member under attack).

Changes in v2.215
- Team menu (+ beside each member): the buttons could stop answering after the WBOT window was clicked; they now come to the front under the mouse.

Changes in v2.214
- Nimbus client: the bot can now find NPCs and talk to them (cave bosses, cave teleports, stations). This client did not have the game functions the bot uses; WBOT.bat adds them. Run the new WBOT.bat.
- Snake Cave (both clients): after the talk, Avatar of Snake Demon and Ghost Wind Tao are attacked (the bot was dropping them as friendly NPCs). The talk is retried every 2 s until it works.

Changes in v2.213
- Snake Cave (Caves tab): choose the bosses by name under "Full cave": Dicephalous Snake, Avatar of Snake Demon, Ghost Wind Tao, Soul of Snake Demon. The bot goes straight to each checked boss, fights only what attacks it on the way, then leaves the cave.
- Ghost Wind Tao and Soul of Snake Demon also check the bosses that open the gates before them.

Changes in v2.212
- New: A* pathfinding inside Snake Cave, using the real wall map of the game. Used by Follow and by the Fay (heal / revive) when there is a wall in the way.
- Test commands in chat: "-wir x y" walks to a coordinate inside Snake Cave ("-wir" stops), "-wastar" switches the A* on and off.

Changes in v2.211
- New: a "+" button next to each team member that has WBOT loaded on this PC. It opens a small menu with 10 buttons (blank for now, layout preview).

Changes in v2.210
- Nimbus client: the login menu (Accounts list, saved password, Auto enter, world choice, Enter Game) now works there too and is part of the client files. Run the new WBOT.bat for saved passwords.

Changes in v2.209
- Auction: with "Price per unit (x stack)" the window now shows the total for the stack (e.g. "x99 = 7g 47s 45c").
- Each listing is written to the log (quantity and price sent).

Changes in v2.208
- Auction: "Read market" is now per character (each client keeps its own market file; before, all clients shared one).
- New box "Read only my Auction items": reads only the items in the "Auction items" grid (faster).

Changes in v2.207
- Fay: Revive is cast from where she is when the dead member is in range; if far, she walks only to the edge of the range (no longer on top of the body).

Changes in v2.206
- Follow in caves: the follower now walks along the path the followed character actually walked (his trail), instead of the drawn route. No more getting lost or looping on "Failed to auto-path".
- Follow: when a team member is hit and the bot does not know by which mob, it waits 4 s for him to hit back and then attacks the same mob. It no longer pulls the nearest idle mob.

Changes in v2.205
- New "Hell Print" tab (below Caves): farm Hell Prints in the Tide Cave with app accounts.
- Damage: "Go to the cave as Damage" + Start. Optional Teleport Stone to Green Scarp (sets the return spot at the Teleport Stele first). Enters the Tide Cave (keeps trying), opens the checked accounts (+ Open, saved password needed), invites up to 4 apps, kills what the Hell Prints summon. Pick Mode Free / Dice / Teamleader.
- Apps: take and deliver the Hell Print quest at the nearest Gentleman, join, use all Hell Prints, leave the team and close. The team is never left empty while more apps are coming (60 s without a team resets the cave).
- Collect Hell Print: the checked accounts log in 1, 2, 3, 4, 5 at a time or all at once (risky), take and deliver the quest and close.
- Run the new WBOT.bat.

Changes in v2.204
- Protection: set pieces (purple sets, e.g. the level 40 sets the game shows as white/green/blue) are never deleted (Keep table or Never pick grid) and never sold by Auto sell.

Changes in v2.203
- Bestiary "All chars": a mob killed together by the team (and its body) now counts once, not once per character. "This char" keeps what each character saw.

Changes in v2.202
- Never attacks "Santa Mushroom" (Christmas event mob that only fights back), in any mode.
- Follow / team defense: followers no longer pull passive mobs (they only attack if attacked) with TAB; they only hit the followed character's target or what is hitting them.

Changes in v2.201
- Fay: when walking to heal or revive a team member outside caves, she no longer gets stuck in a loop against rocks/walls. If she stops getting closer for 4 s, she uses the game's auto path to reach the member.

Changes in v2.200
- Built on v2.189 (the last stable one). Changes from v2.191 to v2.199 are not in this version.
- Enhance: the item is released (Stop) when enhancing ends, so it no longer stays "in use" (the Blacksmith takes it again).
- New button "Release items (stop enhancing)" in the Enhance tab: frees any item stuck "in use", also from older versions.
- Minimum energy now applies to every trigger: no more taking the weapon off with low energy every 30 minutes.
- The team no longer runs to guard whoever is enhancing. When following someone, the bot only enhances within 10 of them; if they move away, it stops, re-equips and follows.
- New Enhance tab layout: 1. Always equipped after enhancing (Weapon, Assistant 1, Assistant 2, "Use equipped"); 2. Enhance these (in order); 3. When; 4. Item stuck.

Changes in v2.189
- Fay: fixed the loop "going to revive / stopping to revive" next to the body; she now stops and casts Revive.

Changes in v2.188
- Potions: a shop on another map is only chosen when there is a real way to it (teleport stations). Before, using the Return Charm to Stone City made a shop on an unreachable map look close, and the bot kept trying the same path ("Failed to auto-path ... Violent Wind Valley").
- Any trip to an NPC (sell, warehouse, mail, auction, potions) with no way to the NPC's map now ends at once; that NPC is skipped for 30 min and the potion buyer picks another shop.

Changes in v2.187
- Bestiary is now separated by world and by character: "All chars" shows only the kills of the characters of this PC in the same world, and "This char" only yours in this world (characters with the same name in different worlds no longer share data).
- The old mixed Bestiary files are kept but no longer used: each world starts from zero.

Changes in v2.186
- Enhance: when the game stops enhancing an item right away (about 1 s), the bot skips that item for 30 min and tries the next one, instead of unequipping and equipping it every 10 s.
- An item the game does not start enhancing is also skipped for 30 min.
- The log now shows energy and item nimbus before/after each enhance.

Changes in v2.185
- System menu (Esc): the hidden official "Re-Login" button is back and works: it goes to the login screen, logs in again with the saved password and stops at the character select.
- Connection interrupted in the game: the client no longer closes. The bot presses Ok, goes back to login, logs in again (same world) and enters with the same character. The server login queue can still show up.
- New in the Save tab: "Reconnect if the connection drops" (on by default; off = the game default, the client closes) and a "Re-Login (char select)" button.
- Needs the saved password in the Accounts list. Run the new WBOT.bat.

Changes in v2.184
- Login: after a drop, the bot goes back to the world that client was using, not to a world where you only created a test character.
- The account world now comes from where the bot entered the game, then from the first world of the account.
- Auto Start after login only in the character's saved world (two characters with the same name in different worlds no longer start the bot by mistake). Press Start once in the right world to save it.
- Run the new WBOT.bat.

Changes in v2.183
- Enhance no longer starts while the bot is taking or delivering a quest (it was cutting quest chains, e.g. "The Test of Green Scarp").
- Enhance waits for the game to really finish (the weapon comes back on), instead of giving up after 60-90 s.
- While enhancing (or guarding a member who enhances) the quest timers pause, and a quest the bot went to take is always checked when accepted.

Changes in v2.182
- Accounts list: new "Open in:" button. Click to choose the world the "+ Open" accounts go into (right click goes back); "last world" = each account's last world.
- After choosing the world the bot now enters the game, using the existing Auto enter (marked character), or the last character used on that account and world.

Changes in v2.181
- Login: after a drop at the world list, WBOT.bat no longer presses Enter on the login screen (that sent an empty password: "User name or password error").
- The world of each account is saved only after the character really enters the game.
- More details in ui/wbot_ajudante.txt: what the client shows on the login and character screens, marked [game].

Changes in v2.180
- Login (official client): the saved password is no longer typed. WBOT.bat hands it to the login screen from inside the client, so it never goes wrong when you use the PC while the bot logs in (no keys, no clicks, no window brought to front).
- Accounts list rebuilt: one click fills the password (and logs in with "Auto enter on click"); "Retry if busy / disconnected" and the world choice after a drop work as before.
- Run the new WBOT.bat and reopen the clients (or go back to the login screen).

Changes in v2.179
- Login retries: before pressing Ok, the bot now checks that the password field got exactly the right number of characters. A lost or doubled key (PC in use) clears the field and types the password again (up to 3 times).
- Run the new WBOT.bat.

Changes in v2.178
- Potion buying no longer walks to a shop on another map with no known way (it was spamming "Failed to auto-path"). If no reachable shop has the potion, it warns and keeps hunting.
- Includes v2.177: the bot keeps running after -wbotr; Enhance (away) no longer gives the weapon back right away.

Changes in v2.177
- The bot keeps running after -wbotr when it was running before (Quest mode comes back as Quest mode).
- Enhance (away 5 min) no longer gives the weapon back right after taking it off: the HP drop from unequipping is not "being attacked".

Changes in v2.176
- The Accounts list was missing in v2.175 (empty file): fixed.
- Fixed "User name or password error" with the password queue: OK is pressed only after the whole password is typed.
- The relogin does not restart while the client is waiting its turn to get the password.
- The minimized Accounts bar also shows the WBOT version.
- Run the new WBOT.bat.

Changes in v2.175
- Fixed "User name or password error" with the password queue: OK is pressed only after the whole password is typed.
- The relogin does not restart while the client is waiting its turn to get the password.
- The minimized Accounts bar also shows the WBOT version.
- Run the new WBOT.bat.

Changes in v2.174
- Saved password is typed in one client at a time (8 s between clients), so many logins at once stop getting the password wrong.
- The Accounts list title shows the WBOT version.
- Run the new WBOT.bat.

Changes in v2.173
- Fixed again: after a drop at the world list some clients still re-logged with the account from config.ini (the wrong account). The account the bot typed in a client now stays until someone types another account in that client.

Changes in v2.172
- Fixed: after a drop at the world list, clients re-logged with the wrong account (the one shown in the Account field when the login screen opens), so the password was wrong. Each client now re-logs with the account it actually used.
- The world for the re-login comes from the account's game folder; the world marked on the list is only saved if the client really got in (no drop for 10 s).

Changes in v2.171
- Login retries no longer give up (no limit on drops, login tries or world tries); the world is picked again after 20 s instead of 60 s.
- Stuck on the world screen after "Connection interrupted": the bot keeps pressing Enter / closing the box / going back until it leaves the screen.
- The WBOT.bat window is also saved in ui/wbot_ajudante.txt.

Changes in v2.170
- Relogin picks the world of the account from the game's own folders (misc/account/<account>/<world>).
- "Connection interrupted": WBOT.bat presses Enter on it right away (back to login), no 6 s wait.
- Accounts list: a box on each account and "+ Open" at the top: opens one new client per checked account (same command line the launcher uses), logs in with the saved password and enters the account's world. Needs the account password saved and WBOT.bat open.

Changes in v2.169
- Saved password typing: each letter was typed twice. Fixed (needs the new WBOT.bat).

Changes in v2.168
- Accounts list (login screen): new "+ Add account" button (adds the account typed in Account; with text in the password box it saves the password too) and "Refresh" (reloads the list).

Changes in v2.167
- Saved password is typed in the background: the game window is never brought to the front.
- Trips to the NPC (potions, sell, warehouse, mail, auctioneer): no fighting on the way; after dying it goes on to the NPC at once, then back to the hunt point.
- "Fight back" and "Pull at HP% [60]" moved to the main column (above Start): with HP below the %, the bot does not pull new mobs; when attacked it fights back only with "Fight back" checked.

Changes in v2.165
- Saved password: typed again (the v2.164 insert gave "password error"), now fast, and your window and mouse go back where they were.
- Run the new WBOT.bat.

Changes in v2.164
- Saved password is now inserted inside the client: no typing, the game window is not brought to the front, you can keep using the PC.
- World list: use the Up/Down arrow keys to move the selection (WBOT.bat open).
- Run the new WBOT.bat.

Changes in v2.163
- Reconnect after "Connection interrupted": the world is now the one this account picked on the world list (saved per account), not the last world of any account. Fixes going to character creation in the wrong world.
- An account with no saved world goes back to login and enters again, but you choose the world.
- Run the new WBOT.bat.

Changes in v2.162
- Official client: when the connection drops while entering a world, the bot goes back to login, enters again with the saved password and picks the world.
- "Login server is busy": the login is retried by itself. New box "Retry if busy / disconnected".
- Cave entry: keeps trying until it gets in.

Changes in v2.161
- Stop during an automatic trip (out of potions / bag full) now cancels the trip and stops the character. Start again: it buys and comes back to the hunt point.

Changes in v2.160
- Fay inside a cave with a route: goes to heal/revive along the cave route instead of a straight line (no more "Failed to auto-path" between rooms).

Changes in v2.159
- Fay with Follow attacks again: she only stays back without attacking when the fight target is a boss with a known area attack. Healing still comes first.

Changes in v2.158
- Fay + Follow: the Fay never attacks. In a fight she keeps a safe distance from the followed character (the tank): out of the boss's area attack (radius from the game tables + 2) and within heal range (13). Happiness Hall Fa-Yuan: 7 to 13.
- After healing, a Fay in Follow no longer presses TAB.

Changes in v2.157
- Follow: the team still defends each other, but no longer opens fire on idle mobs after a fight. A member only counts as "under attack" for 2.5 s after a real hit, and only after the last kill; a mob that was just selected (full HP, not fighting) is dropped instead of attacked.
- Fay: "Heal nonstop" on a full-HP member no longer counts as a failed heal.

Changes in v2.156
- Cave mode (Team tab): when the team leader turns it on, nobody in the team revives alone (leader too). The dead wait for the Fay's revive and accept it at once (no need to click the box). Run the new WBOT.bat.
- Fay tab: "Revive key" (Revive Spell) and "Revive if healed HP % >=": the Fay walks to the dead, dismounts, stands still and revives; while healing someone below that %, she keeps healing first.

Changes in v2.155
- Several clients from different folders: each client now uses the WBOT files (ui/) of its own folder. Before, opening WBOT.bat in one folder made the client of the other folder load the WBOT and its settings from the wrong folder.

Changes in v2.154
- Saved password on the login screen: now typed with real key presses (the game window comes to the front for a moment). Before, the login said "password error".

Changes in v2.153
- Login accounts list: type the password in the box under the list and press Save (account = the one in the Account field). It is stored as PLAIN TEXT in ui/wbot_senhas.txt: not safe, your own risk. Clicking the account fills the password (WBOT.bat open). SENHA.bat and the encryption were removed.

Changes in v2.152
- Saving passwords: the game never keeps the real password in the login field, so it cannot be read. Run the new SENHA.bat, pick the account and type its password (hidden, twice); it is saved encrypted. Then clicking the account on the login screen fills it. The "Save password" box was removed.

Changes in v2.151
- Accounts list: clicking an account with no saved password now says "No saved password: type it + Ok". Type the password once with "Save password" checked and log in; next time the click fills it.

Changes in v2.150
- Login screen: "Save password" now reads the password even when WBOT.bat was opened after the login screen appeared. Run the new WBOT.bat, log in once with "Save password" checked.

Changes in v2.149
- Fix: "Save password" did not work when WBOT.bat was opened again while a client was already on the login screen.
- An account removed from the list (right click) comes back when you log in with it again.

Changes in v2.148
- Fix: "Save password" did not save: the game clears the password field right after OK, and WBOT.bat lost the password while the login was connecting. The WBOT.bat window now shows "password read from the field ..." and "password saved (encrypted) ...".

Changes in v2.147
- Fix: the saved password was stored as asterisks (the game only shows "****" to scripts). WBOT.bat now reads the real password from the field the same way the game's OK button does. Old saved passwords with only asterisks are deleted: log in once more with "Save password" checked.
- New "Auto enter on click" box (off by default): on = clicking an account with a saved password also presses OK; off = it only fills Account and Password.

Changes in v2.146
- Login account list: new "Save password" box. With it checked, the password you type is saved encrypted by Windows (only this Windows user on this PC can read it) after the login works. Accounts with a saved password show "*": one click fills the password and presses OK. Right click removes the account and its saved password. Needs WBOT.bat open.

Changes in v2.145
- Login account list: alphabetical order.
- Accounts already logged in on another client show in yellow-green (#CDDD22), updated every second.
- The account box can be minimized ("-") and starts minimized: click "+" to open it.

Changes in v2.144
- Official client: the login screen shows a list of the accounts already used on this PC (right of the login box). Click one to fill Account, then type the password. Right click removes an account from the list. Needs the new WBOT.bat open before the login screen appears.

Changes in v2.143
- Fix: after guarding a team member who was enhancing, the bot now goes back to its own hunt point (it stayed where the enhancer was).
- Fix: going back to the hunt point no longer gets stuck on an unreachable target ("Fighting while going back" / "Skipping unreachable target" loop).

Changes in v2.142
- New Loot > Potions tab: "Buy potions when out" goes to the shop, buys and puts the new potion on the hotkey. "Go buy now" button.
- Pet: feeds the pet when its happiness is below the %.
- Follow: followers defend any team member under attack nearby.

Changes in v2.141
- Weapon guard: if the main weapon is not equipped, the bot equips it before any fight.

Changes in v2.140
- Quests: dying 2 times on the same quest in 10 min sets the quest aside for 30 min. Bosses are also recognized by the Bestiary.
- Follow: when the followed character starts a fight, followers stop going to an NPC to take a quest and go help. A quest the NPC did not offer is not tried again for 30 min.
- After reviving, the bot no longer thinks it arrived halfway to the quest target.

Changes in v2.139
- Enhance: works while hunting. When the energy fills, the bot finishes the current fight, stops, enhances and goes back (before, it took the weapon off and put it back without enhancing).
- Enhance tab reorganized: "Auto enhance" on top; 1. What (equipped weapon, equipped assistants, 6 extra items, anything in the bag when all are full); 2. When (energy at least %, after dying, after a quest, away 5 min); 3. After.

Changes in v2.138
- Team bag trip: a follower with a full bag and "... items with followed" checked asks the followed player, who goes to the NPC (even with nothing to sell) and waits there for the team. Unchecked (or no answer in 30 s) = as before.
- Enhance: the item is found by type (equipped or in the bag) when its object id changed (after relog): no more "item not found" and 30 min without enhancing.
- Enhance: energy full retries every 15 s (was 2 min), waits for the fight to end, needs only 2 s standing still.
- Enhance tab: 5 more item boxes (used in order when the one above is full) and "All full: enhance any item in the bag".

Changes in v2.137
- Follow: after selling together with the followed character, followers no longer repeat his shop clicks (this opened the Buy window).
- Shop, warehouse, mail, auction and quest links are never copied by Follow.

Changes in v2.136
- Going to sell / store / mail (button or bag full): no longer goes back to help the team (Follow, Fay, Defend, Gather, Quest wait); if attacked on the way it fights there and then goes on.
- Includes v2.135: manual Cancel = no wait, done but still full = 2 min; Team > Follow: Sell / Warehouse / Mail items with followed.

Changes in v2.135
- Bag: manual Cancel = no wait; done but bag still full = 2 min; failure = 10 min.
- Team > Follow: "Sell / Warehouse / Mail items with followed": when the followed goes to sell/store/mail, you go too with your own items (Follow must be on).

Changes in v2.134
- Quest tab: new "QUEST OBJECTIVES" list. Check which quest types the bot may do (kill, items from monsters, items from NPC talk, use item, duel). Ground objects is in testing. Escort, capture and sneak are not supported yet and cannot be checked.

Changes in v2.133
- Team (Quest mode): the leader no longer waits forever for a member who never finishes a quest. The wait now really ends after 300 s (before, any pause of more than 10 s restarted it).

Changes in v2.132
- WBOT now writes "LOAD WBOT vX.Y loaded" to the log each time it is loaded or reloaded (-wbotr), so you can see which version each client runs.

Changes in v2.131
- Follow ("Take leader's quests"): when the leader waits for you to take a quest, you go to the quest NPC even when it is far, then follow again.
- Leader waiting for the team to finish a quest now waits at the quest's hunting place, not next to the NPC.

Changes in v2.130
- Follow inside caves: the follower walks in a straight line to the leader and only uses the cave route when the straight line is blocked; it reacts faster when the leader moves.

Changes in v2.129
- Follow is more careful: after the leader's target dies, followers no longer look for a new target unless the leader attacks again or someone is being hit.

Changes in v2.128
- Follow: followers take the leader's quest right after he clicks Accept (no more waiting for it to show in his list).
- Taking quests is faster: first try opens the NPC dialog directly, retries every 1.5 s, and auto-enhance waits until quest taking/delivery is done.

Changes in v2.127
- Follow: followers with a duel quest (Nanmu Guard, quest 559) now talk to the NPC, start their own duel and complete it.

Changes in v2.126
- Loot tab (Auto sell, Warehouse, Mail, Auction): while the bot is going to an NPC, the Go buttons (and Send) show "Cancel"; click it to stop and go back to what it was doing.

Changes in v2.125
- Quest route / "Next quests after delivery": Scenario and Myth quests are no longer taken when their box is unchecked (also for chain quests).

Changes in v2.124
- Quest mode: "Attack target if HP % >=" now works everywhere (not only in caves). Below that HP the bot waits before the next quest step and does not pull monsters; if attacked, it still fights back.

Changes in v2.123
- Auction: Read market now also searches by the name of each item in the Auction grid (the game returns at most 48 listings per search, so items like Medium Emerald were missed).
- Suggest: start price = cheapest start price on the market minus 5%.

Changes in v2.122
- Fay: when someone needs healing and is out of range, the Fay walks until she is in heal range (about 9 away, not on top of him) and heals. Mounted, she gets off the mount before healing (also with Follow).

Changes in v2.121
- Auction: items whose start price (or buy now price) is not above the auction fee are no longer listed. The fee seen appears in the price editor.

Changes in v2.120
- New Loot tab "Auction": drag items, click one and set its own start price, buy now price, time and "price per unit". Items without a price are never listed; prices below what an NPC pays are refused.
- "Read market" goes to the nearest Auctioneer and reads everything on sale; "Suggest" fills a price from the cheapest offer. "Go auctioneer" lists your items one by one (never automatic).

Changes in v2.119
- New side button "Cyclopedia" (below Save): every item of the game by category (weapons, assistants, armor by part, jewelry, potions, gems, refining, pets/mounts, packages, scrolls/charms, quest items, others), with search and level filter.
- Click an item: icon, description, quests that need / use / give it, and who drops it (quest drops, server drops on Nimbus, and drops seen in the Bestiary). Click a mob seen in the Bestiary to open it there.

Changes in v2.118
- Loot: Auto sell, Warehouse and Mail are now independent, each with its own "Use when bag is full".
- New Loot > Mail page: grid of items to mail when the bag is full (one per mail), Mail to and the mail box.
- A full warehouse no longer sends items by mail; only the Mail grid is mailed.
- Go sell, Go warehouse and Go mail buttons are now inside each section.

Changes in v2.117
- Loot > Auto sell: new "Go sell" button (goes now to the nearest NPC with Sell Item and sells the checked items).
- Loot > Warehouse: new "Go warehouse" button (goes now to the nearest warehouse and stores the grid items).
- Both work with the bot started or stopped; click again to cancel.

Changes in v2.116
- Auto sell: changing the table (or the grids) now checks the bag right away; before, after "nothing marked" the bot waited 10 minutes.
- The log now says why no bag item could be sold.

Changes in v2.115
- Loot > Auto sell: new "Never sell" grid. Drag items there and the bot never sells them (right click clears a slot).

Changes in v2.114
- Follow: members deliver the quest as soon as the leader clicks to deliver it (no more waiting for the quest to leave his list).

Changes in v2.113
- Team and Follow: members now take the leader's reputation quests too (also ones they did before).
- Mail box (Loot > Warehouse): on the official server Send now walks to the nearest Post Officer, opens the Mail and sends there.

Changes in v2.112
- Loot > Warehouse: new "Send mail from here" box (Subject, Text, attachment, gold/silver/copper, Send). It sends without the Post Officer and shows the result.
- Bag full with the warehouse full: tries to mail from where you are first; if the server does not answer, it walks to the Post Officer as before.

Changes in v2.111
- -wbotmail (mail test) now shows how far you are from the nearest Post Officer, warns when you are next to it, and only says OK if the Mail window stays open; otherwise it says whether the server did not answer or the client closed the window.

Changes in v2.110
- Bag full: the bot sells, stores and mails items by itself, then goes back to what it was doing.
- Loot tab has 3 sub-tabs: Pick / Keep, Auto sell, Warehouse.
- Auto sell: check part (Armor ... Amulet, Others) x color (W/G/B/Gd); only items the NPC buys. Weapons and talismans are never sold.
- Warehouse: drag items to the grid. Stackable items go on top of the same item in the warehouse, the rest into an empty slot. Warehouse full: mailed (1 item per mail, 1000 copper) to the "Mail to" character.
- Type -wbotmail to test opening the Mail window away from the Post Officer.

Changes in v2.109
- Quest mode: if a quest cannot be delivered at the NPC within 2 minutes, it is set aside for 15 minutes (with a chat message and the reason in the log) instead of trying forever.
- Enhance: if the weapon does not come off after 3 tries (bag full?), it waits 10 minutes instead of trying every 2 seconds.

Changes in v2.108
- Quest route: when the path to another map fails (e.g. another continent with no teleport for your level), the bot gives up on that map after 20 s and takes a quest it can reach.

Changes in v2.107
- Team: when a member is enhancing the weapon (automatic enhance), the others go to him and guard: they do not hunt, they only fight if someone in the team is attacked, then go back to normal. Never inside caves or cave runs.

Changes in v2.106
- Quest "The Power of Wolf King": the bot now hunts the Elite Wolf King at 413,626, where he really is.

Changes in v2.105
- Fay + Follow: a Fay no longer stays healing forever when the heal does not raise the HP (gives up on that member for 30 s), and follows the leader when he is far instead of healing.

Changes in v2.104
- Follow: followers now loot the body before following again (quest items were left on the ground). Needs "No Auto Loot" on.
- Follow: "deliver when he delivers" no longer loops at the NPC; the dialog is closed after clicking the quest, like in Quest mode.

Changes in v2.103
- New "Save" tab: save this character's settings with a name, and import any save (from any character on this PC) with the Import button next to it. New saves show up in every open WBOT window right away (no -wbotr).

Changes in v2.102
- Bestiary: "All chars" now lists every area with kills; "This char" lists only the areas this character has visited.

Changes in v2.101
- Bestiary: new button "All chars" / "This char". All chars = everything killed by the characters on this PC (as before); This char = only this character's kills.

Changes in v2.100
- Quest route: Lady Cristina (Stone City) is skipped; the bot no longer goes to her for quests.

Changes in v2.99
- Quests: quests in Darkness Valley are now ignored (like Golden Peak and Flowers Mountain).

Changes in v2.98
- Quests: the bot now knows where monsters that spawn in random areas appear (e.g. Aberrance Bamboo Snake) and moves between those spots.
- Enhance: after unequipping, the item is found again in the bag (no more "item not found").

Changes in v2.97
- Follow: inside a cave, followers now walk the cave route to the exit NPC (they got stuck on rocks before).

Changes in v2.96
- Team tab, Follow: new "Sync Sit Down (X)". When the followed character sits, followers sit too and do not attack; they stand up with him. Run the new WBOT.bat.

Changes in v2.95
- Quests: the bot now finds NPCs that stand away from their map point (e.g. Wounded Panda) and talks to them.

Changes in v2.94
- Team > Follow: new "Take leader's quests, deliver when he delivers" (only with Follow on; the leader needs WBOT loaded).

Changes in v2.93
- Team quests: the leader waits for slow members while they are coming closer, and until everyone has delivered the quest he delivered; members deliver before taking the next quest.
- Enhance: an item that is not found no longer stops the bot every 2 minutes.

Changes in v2.92
- Quests of Flowers Mountain (whole map) and of the Charm Shop NPC are now ignored.

Changes in v2.91
- Enhance when energy is full: no longer waits for minutes (mouse movement doesn't count while the bot waits to enhance).
- Team quests: members only deliver a quest together with the leader.
- Quests: a boss quest with no progress for 3 minutes (too many players on the boss) is set aside for 5 minutes.

Changes in v2.90
- Bestiary: NPCs you can't attack (merchants, quest NPCs, guards) no longer show up; the ones already recorded are removed.

Changes in v2.89
- Quest route: at the NPC it now takes the chain quest that leads to the next NPC, even if its type is unchecked, so it doesn't walk the same way twice.
- Quest route: extra quests are only taken from NPCs right next to you, and the trip to a far NPC no longer times out on arrival.

Changes in v2.88
- Team quests: members only take the leader's quests (no extra quests from the route batch, the same NPC or "Next quests after delivery").

Changes in v2.87
- Team quests: members far from the leader now take the same teleport stations (Transport Fay etc.) to catch up instead of walking.

Changes in v2.86
- Team quests: the leader now waits until every member has finished the quest objective before delivering or moving on; a member who still needs it does it on their own meanwhile.

Changes in v2.85
- Team: members following the leader no longer go back and forth (a half-written team file made them think the leader had stopped).

Changes in v2.84
- Quest route: at the quest NPC, it first takes the other quests that NPC offers that are one-time or daily (never reputation or endlessly repeatable ones), then the chosen quest.

Changes in v2.83
- Team quests: a quest someone accepted outside the bot (not checked in the Quest tab) no longer makes the whole team ignore it. Only unchecking it by clicking in the Quest tab does.

Changes in v2.82
- Quest route: "same map" now means the map area of the M window (Green Scarp, Sky Village...), not the whole continent. It takes quests in your current area first, and only goes to another area when there are none left.

Changes in v2.81
- Quest route: takes the extra quests only from the same map (giver, targets and turn-in all on your current map). If there are none, it takes the best quest anywhere, as before.

Changes in v2.80
- Quest route: takes up to 4 quests at once when their NPCs and targets are close, then does them all.

Changes in v2.79
- Quests in Golden Peak Mountain are ignored (quest route, "Take next quests" and checked quests).

Changes in v2.78
- Quests (dailies too): when no quest monster is left nearby, the bot moves to the other places where it spawns instead of waiting or giving up.
- Travel: skips teleport NPCs that are not in the game (Panda in Sky Village) and stops wasting time on them.

Changes in v2.77
- Official client: auto enter after the login queue. Mark "Auto enter after login queue" on your main character, or choose Auto / Left / Center / Right / Off inside the queue box. Keep the new WBOT.bat open.
- Optional: "then open WBOT and Start" (off by default).

Changes in v2.76
- Bestiary: players (you and your team) are never counted; old player entries are removed from the file.
- Bestiary: kills inside a cave always count for the cave's area.

Changes in v2.75
- Bestiary: fixed data loss when several clients save at the same time (safe save + backup file).
- Bestiary: players are no longer counted as mobs.

Changes in v2.74
- No path back to the hunt point (e.g. Floating Ice Area): the bot tries shorter steps and then hunts where it is, instead of retrying the same path forever.

Changes in v2.73
- "No Auto Loot" is now the main switch at the top of the Loot tab: off = the Never pick grid and Keep table do nothing.

Changes in v2.72
- Never pick grid and Keep table now work with the bot stopped too (items you already had, and items from shop/bank/trade/mail/quest, are never deleted).
- "No Auto Loot" moved into the Loot tab, below the Keep table.

Changes in v2.71
- "No Auto Loot" works just by checking it: with the bot stopped, the body of every target you kill is opened and looted (Never pick grid items stay on the ground).
- "No Auto Loot" moved to the top of the right column, in its own box.

Changes in v2.70
- Quest mode in a team: members take all the leader's quests and the leader waits until they have them.

Changes in v2.69
- Cave entrance/exit NPC: first tries to talk by proximity; if that fails, walks onto the NPC and right-clicks.

Changes in v2.68
- Cave entrance/exit NPC: the right click now also tries spots around the character (the NPC may stand behind you).

Changes in v2.67
- Cave route in a team: starts only when everyone is inside; the leader goes first and the others follow 4 s later. Same after each teleport (e.g. Secret Cemetery).

Changes in v2.66
- Reset cave: after the team is rebuilt, the leader sets Pick Mode to Free.

Changes in v2.65
- Cave teleport: the bot no longer fights or loots at the teleport NPC; it clicks right away.
- After a teleport, waiting for the team no longer walks back to the teleport spot.

Changes in v2.64
- Fix: v2.63 shipped a broken WBOT.bat helper. Use this version.

Changes in v2.63
- Reset cave: Nimbus clients get the new team-leave patch (old WBOT helpers are closed automatically).
- At the cave teleport NPC the bot no longer fights; it goes straight in.

Changes in v2.62
- Speed run: at the teleport it does not fight, even when attacked.
- Reset cave: leaving the team now works (same channel as the menu). Close WBOT.bat and open the new one; reopen Nimbus clients.
- Real cause of the chat disconnect on the official client fixed.

Changes in v2.61
- Speed run in a team: each character goes to the boss as if alone; the team only waits after a teleport and before attacking the boss.

Changes in v2.60
- Bestiary: each mob goes to the area where it spawns (old kills too); an area only shows after your character has been there.

Changes in v2.59
- Bestiary: list grouped by area (reborn areas); click an area to see its mobs, "< Areas" goes back. Old kills are under "Unknown area".

Changes in v2.58
- Bestiary: money box now shows the average; drop list scrolls (^ / v) to see all drops.

Changes in v2.57
- Fix: v2.55/v2.56 shipped the old wbot_client.py (chat disconnect fix and -wbotr missing). Close WBOT.bat and open the new one.

Changes in v2.56
- Fix: the Bestiary page stayed on screen when the window was minimized.

Changes in v2.55
- The bot pauses while you type in the chat and for 3 seconds after sending (fix for disconnects on the official server).

Changes in v2.55
- Fix: official client disconnected on every chat message. WBOT.bat now removes its chat hook as soon as WBOT is loaded (open the new WBOT.bat).

Changes in v2.54
- New "Bestiary" button (below Camera): list of the mobs and bosses you killed, with portrait and name. Click one to see the drops seen from it, the money per kill (gold/silver/copper box), level, life, stamina, damage type, weakness and immunities.
- Drops and money are recorded when the bot opens the body (turn on "No Auto Loot"). The bestiary is shared by all characters on the PC.

Changes in v2.53
- Quests: the bot uses teleport stations to get closer to the quest spot, and the Stone City Return Charm / Guild Token (keys in Team > Follow) when going through Stone City is faster.

Changes in v2.52
- Team: members now loot the bodies of the mobs they help kill (before only the leader picked up quest items).

Changes in v2.51
- Cave exit: the bot walks onto the exit NPC and opens its dialog (it stopped 6 away).
- Cave teleports (Altar Stone, Skull Herald...): goes straight in without killing the mobs around (fights only if attacked).

Changes in v2.50


Changes in v2.49
- Caves tab: new "Cave options" section with "Reset cave". Without a team it waits 65 s outside the cave; with a team everyone leaves the cave and the team, then the leader invites them again and the run repeats. Check it on every character (same PC) and run the new WBOT.bat.
- Quest mode: "Mystic Key" now goes to the Bewitcher Cave, and cave entrances open the NPC dialog like the Caves tab does.
- NPCs surrounded by players: the bot talks to the NPC by its id instead of relying only on the screen click.

Changes in v2.48
- Bewitcher Cave: new cave run "Last only (Blaze Skull Marshal)" (goes straight to the last boss through the Altar Stone teleport). The full cave route comes later.

Changes in v2.47
- Quests with a random item drop: the bot keeps hunting at the spot while it is killing the right mobs (gives up only after 15 min with no progress, instead of 4 min).

Changes in v2.46
- New command -wcam: free camera like on Nimbus (mouse scroll zooms out without limit, no vertical angle lock). Type it again to switch back. Run the new WBOT.bat first.

Changes in v2.45
- Cave route: a boss or "do not pull" mob behind a wall no longer holds the hunting spot (the bot moves on).

Changes in v2.44
- Cave exit: the bot now opens the exit NPC dialog the same way as the entrance (walks on top of the NPC and right-clicks), e.g. the Skull Herald at the end of the Fantasy Palace.

Changes in v2.43
- Cave routes: a target behind a wall that the bot cannot reach no longer keeps it stuck at a hunt point (Fantasy Palace speed run, Inner Hall): it is skipped and the route goes on to the boss.

Changes in v2.42
- Caves tab, Fantasy Palace: choose which bosses to do (Virulent Spider = 1st route, Ice Banshee = 2nd; Fire Boar / Evil Blade also check Virulent and Ice). The cave run only runs the chosen parts.

Changes in v2.41
- Cave gates: the bot no longer walks or clicks again while the gate is opening (the route does not "re-path" at the gate point, clicks are spaced 2.5 s), and it recognizes the selected gate even with 0 HP (Prison Gate).

Changes in v2.40
- Cave gates: if the click breaks the gate without selecting it (Nimbus client), the bot now checks the way every few clicks (waits for the gate to break and walks to the next route point) and goes on as soon as it can pass.

Changes in v2.39
- Cave gates: when the gate cannot be found by TAB (Ice Gate in the Nimbus client), the bot right-clicks around the character (in front first) until it selects the gate, then waits for it to break. Needs the click helper (WBOT.bat / launcher).

Changes in v2.38
- Cave gates (Ice Gate / Prison Gate, Fantasy Palace): the bot finds the gate (also with TAB), clicks it, waits standing still (no attacking) for it to break and only then goes on. If attacked it fights first and tries again.

Changes in v2.37
- Cave run entrance: the bot now also opens the entrance NPC dialog by standing on the NPC and right-clicking it (needs WBOT.bat open), alternating with the near-NPC interaction and the click packet. The Skull Herald change made in v2.28 (Nimbus client npc.csv) was undone.

Changes in v2.36
- Follow: the Return Charm / Guild Token now has time to be used: the bot dismounts, stops and waits to be standing still, presses the key and then does nothing (no walking, no potions) until the teleport. If the character moved during the use, it waits and tries again.

Changes in v2.35
- Follow: the Stone City Return Charm / Guild Token is used whenever going through Stone City is the shorter way to the followed player (him in Stone City, or in Moon Dragon Village / Jade City and you far from Stone City). The bot dismounts first (the item does not work mounted), and mounts again after arriving. Not used in combat; the Charm does not work inside caves.

Changes in v2.34
- New chat command -interface2: everything -interface does, plus Lower Right Shortcut 10/11/12 = F8 / F9 / W (second slot empty). Any other action using the same key loses it.

Changes in v2.33
- Follow in caves: when the followed player is far inside a cave, the follower walks along the cave route point by point (no more going back and forth).
- Team > Follow: new options "Stone City: Return Charm key" and "Stone City: Guild Token key". When the followed player goes to Stone City and you are far away, the bot uses the Return Charm (then the Guild Token if the charm did not teleport) with the hotkey you set.

Changes in v2.32
- Caves with a team: anyone (leader or member) stops the route and helps a teammate in combat nearby (attacks the same target; goes back along the route if the teammate is fighting behind).
- Caves with a team: if you are attacked on a pass-through point, you fight there instead of walking on.

Changes in v2.31
- Devil Realm: the bot waits while the Teleport Pillar flies the character to the next platform, then continues the route.

Changes in v2.30
- New cave route: Devil Realm (Caves tab, "Full cave"): from the entrance through all bosses (Wind Swordfish, Howling Wind Beast, Wind Turnip, Dew Flower Demon, Flower Aroma, Sha Xinyi, Wind Evil, Water Evil, Ding Yin) to the Cinnabar Asura, using the Wuhua Guides and Teleport Pillars on the way.
- Cave transports can choose which dialog link to click (the second Teleport Pillar takes you to the platform ahead).

Changes in v2.29
- Official client ver.6403 (new protected client.exe) supported: run the new WBOT.bat and type -wbot.

Changes in v2.28
- Fantasy Palace: Ice Gate and Prison Gate are now opened by right-clicking them on foot (the bot dismounts, clicks until the gate opens, then goes on).
- Cave routes: after killing the mobs the bot mounts before walking to the next point.
- Cave run entrance: the bot opens the entrance NPC dialog (talk) and clicks the entry link inside the dialog, like a player.

Changes in v2.27
- New option "Wait for team members" (main column, checked by default). Unchecked, the leader no longer waits for the team at cave route points/actions or in team Quest mode; members still follow and help the leader.

Changes in v2.26
- Caves tab: Fantasy Palace "Speed run (QG)" renamed to "Speed run (Only Bosses)".

Changes in v2.25
- Fixed: in a cave route the leader waited up to 40 s at every point for team members who had WBOT loaded but were not running the route (looked like "Looking for target" for a long time and the transport NPC not opening). Now it only waits for members running the same cave route.
- Transport NPCs in cave routes: the bot no longer dismounts to talk.

Changes in v2.24
- New: Fantasy Palace "Speed run (QG)" in the Caves tab. Same route as QG, but the bot stops only at the last hunting point before each boss (kills the mobs around, then the boss); everywhere else it just passes. After leaving it enters again.

Changes in v2.23
- Mount: the bot only dismounts when it has a live target or is being attacked; without a target it keeps looking while mounted.
- Mount: every path uses the mount (mount key set), now also inside cave routes; right after a fight it walks and mounts on the way.

Changes in v2.22
- Fixed: Lua error "attempt to compare number with nil" when the cave run talked to the cave entrance NPC (Fantasy Palace).

Changes in v2.21
- Caves tab: "Only with route" checkbox shows only the caves with a route (Bamboo Valley, Snake Cave, Happiness Hall, Laurel Wonderland, Fantasy Palace).
- Fantasy Palace, Chill Wind Cave and Purple Cloud Palace now appear in the cave list (entrance NPC found).

Changes in v2.20
- New route: Whorl Mountain Fantasy Palace, "QG (Normal cave)" (Caves tab). Poison area -> Virulent Spider -> Skull Herald teleport back to the entrance -> ice area -> Ice Banshee -> teleport -> Prison Gate -> Fire Boar -> palace -> Evil Blade -> teleport -> exit.
- Cave run: before leaving a cave the bot rests until HP (and MP, with a rest potion key) reaches "Back to fight %" (max 90 s); if attacked it fights first.

Changes in v2.19
- Ground-object quests (boxes, grass piles, fruits...) are no longer done: the quest route skips them and the bot skips them even when checked.

Changes in v2.18
- Ground objects: after 2 right-clicks on the character, the bot right-clicks around it (8 directions at ~50 px and ~100 px), so it also picks an object standing next to the character.
- Open the new WBOT.bat (its click helper does the clicks around the character).
- The "50 failures" limit now counts spots, not clicks.

Changes in v2.17
- Ground-object quests: the bot dismounts and waits 1 s on foot before every click, and walks on foot between nearby spots.
- Every spot where an item was picked is saved (wbot_coleta_pontos.txt) and visited first next time.
- 50 clicks without picking anything = the quest is unchecked and the bot moves on to the next one.

Changes in v2.16
- Ground-object quests (boxes, grass piles, fruits...) went back to the Lost Book method that worked:
  walk to each spawn spot, step onto it, dismount, right-click, "Pick up all", next spot.

Changes in v2.15
- Caves tab: Happiness Hall has a second mode, "QG (Normal cave)": full cave through Monk Mao Tai,
  Fa-Yuan, Callet Head Young, Green Robe Master and the last, Buddhist Monk Purple Moon, then exits.
- On that route the bot never pulls Zaton (next to Callet Head Young) with TAB; it only fights him if he attacks.

Changes in v2.14
- Ground objects with a fixed spawn (most of them, now read from all spawn files): the bot walks
  straight to each spawn spot, stands on it and clicks; empty spots are skipped right away.

Changes in v2.13
- Ground objects with only one known spot (spawned by scripts or at random places): the bot also
  searches rings around that spot until it sees one, then finds its exact position.

Changes in v2.12
- Ground objects: the bot now finds the object's exact position (5 distance measurements) and steps
  right on top of it before clicking; if it is still off, it measures again from there.

Changes in v2.11
- Ground object quests: when attacked while picking, the bot drops the object target, fights the
  attacker and then goes back to picking.

Changes in v2.10
- Ground objects that spawn at random spots (e.g. Fresh Wild Fruit): the bot searches the spawn area,
  finds the real position of the nearest object from the target distance and walks onto it before
  clicking. A picked object is detected and the bot moves on to the next one.

Changes in v2.9
- Quest items picked from objects on the ground (Lost Book chest style): the bot now steps onto the
  object, on foot, and alternates a direct click packet and a right click; it no longer clicks from a
  few steps away. A few more quests of this kind are recognized.

Changes in v2.8
- Loot tab: "Arrange" button at the top right of the "Never pick" grid packs the items to the
  start of the grid, keeping their order.

Changes in v2.7
- Loot tab: the "Keep" table now has Weapon and Assistant talisman rows (W G B Gd). They start
  checked (kept); uncheck a color to delete it when it drops.

Changes in v2.6
- Loot tab: the "Never pick" grid now has 60 slots (10 rows); the items already set stay where
  they were.

Changes in v2.5
- Quest tab: removed the dark box and the stray "Minimize" button that covered the quest list.

Changes in v2.4
- Title bar: "WBOT" next to the minimize/close buttons on the right, and no dark strip behind it
  when the window is minimized (like the Quest Trace).

Changes in v2.3
- New window in the Shop layout: tabs on the left (Quest, Team, Loot, Fay, Caves, Target,
  Enhance), the tab's page in the middle and the bot's base settings on the right; minimize keeps
  the status in the title.
- Caves tab: one card for every cave in the game (two columns, PgUp/PgDown); pick a cave to see its
  level, entrance, route and the cave-run modes the bot can do there.

Changes in v2.2
- Team members and Follow no longer resend the destination every second (each resend made the
  game re-plan the path and the character stood still far from the leader): they only ask again
  when the leader moved a good distance, when they arrived, or when they got stuck.

Changes in v2.1
- Team quest mode: a member's own pending trip to an NPC no longer blocks taking the leader's
  quest; when a member does not take the leader's quest, the reason is written in
  wbot_follow_<name>.txt ("QUEST team: ...").

Changes in v2.0
- Code reorganized into modules with automatic checks and a test simulator: a version is only
  released when every check and test passes.
- Team quest mode: members no longer flip between "helping the leader" and "fighting attackers"
  (the loop is gone), a member that gets hit far from the leader goes back to him instead of hunting
  alone, and members wait with the leader when he finishes.
- One owner for the target (team orders win over quest/lock filters) and a loop guard: if the bot
  flips between two states too often it writes "LOOP" in wbot_follow_<name>.txt and backs off.

Changes in v1.190
- Team quest mode: members no longer skip mobs whose objective they already finished (the leader
  still needs them); this fixes the follow loop.

Changes in v1.189
- Team quest mode: members mount like the leader (or when far) with the Mount / key, so they
  no longer stay behind on foot.

Changes in v1.188
- Team: a healer selecting an ally is no longer shared as the fight target; followers and
  team members never attack a team member.

Changes in v1.187
- Quest route and "Take next quests" skip exchange quests (items you cannot get on the way, ex. 50 Illustration
  for a pet at the Mount Admin) and quests without XP. The route keeps quests with XP and reachable items.

Changes in v1.186
- Enhance: dismounts first (the game only enhances on foot; uses the Mount / key). If the game does not start
  the enhancement after 2 tries, or it never ends (90 s), the bot gives up and equips the item again.
- The bot never goes back to fighting without the weapon/assistant it took off to enhance: it equips it first.

Changes in v1.185
- Team in quest mode (automatic in a team with WBOT): the team leader (captain) does the quest route; the members
  take the same quest when they can, otherwise they follow the leader and help him, so everybody ends up with
  the same quests. The leader waits for whoever is far (up to 40 s, like in caves).
- A quest that anyone of the team accepted but left unchecked in the Quest panel is ignored by everybody.

Changes in v1.184
- Cave route: the TAB no longer pulls the route bosses (ex.: Soul of Snake Demon) on the hunting points before
  their step; the team attacks the boss only at the boss step (or if the boss attacks first).

Changes in v1.183
- Team in caves: members no longer switch every second between helping the leader and "Target too far": the
  leader's target is kept.

Changes in v1.182
- Team in caves: the route point was not shared (members did not know where the leader was, the fairy went
  ahead alone). Fixed. A character that moved far ahead of its route point (fighting/following the team) goes
  on from where it is instead of walking all the way back.

Changes in v1.181
- Team together in caves (automatic when the team runs WBOT in the same cave): the team leader waits for
  everybody before leaving a hunting point and before bosses, talks and teleports; members never pass the
  leader, run along the route to catch up and attack the leader's target, so they kill together.

Changes in v1.180
- Cave route: when the route (re)starts, the bot begins at the route point next to it. Before it could pick an
  earlier point behind a rock (Snake Cave 301,-43 -> 319,-48: "Failed to auto-path" forever).
- The log is always on now (the -wbotlog command does not work in the official client): ui/wbot_follow_<char>.txt
  gets the bot states, the cave route, quests and follow.

Changes in v1.179
- Follow inside a cave: no more trying to mount ("key W did not work" every few seconds). When it gets stuck it
  walks along the cave route (shortest way through the drawn points) instead of the auto path, which does not
  work in caves.

Changes in v1.178
- Snake Cave route: every point drawn by the user is kept (they go around rocks that the block map does not
  show). Before, some were removed and the bot got stuck with "Failed to auto-path" (ex.: 301,-44 -> 319,-48).

Changes in v1.177
- Follow: entering a cave behind the followed character (ex.: Elite Ghost Captain, Snake Cave) did not click the
  link: the clicked link has the cave name translated and the dialog has it as a language key. Now it compares
  only the command and the parameters (RequestIntoEctype ... id=2).

Changes in v1.176
- Snake Cave: new route drawn by the user (cave run and quest mode): entrance -> Polluted Poison Mushroom (talk,
  Dicephalous Snake) -> spiral to the Avatar of Snake Demon (green part: it only fights if attacked) -> Snake Head
  Witch teleport -> Ghost Wind Tao (talk; waits for his creatures) -> Soul of Snake Demon.

Changes in v1.175
- Follow knows every NPC passage: entrances and exits of all caves, Janitor of Guild Demesne (enter/leave) and
  the learned ones. It opens the NPC by its type (inside the guild map the NPC was not found by name before) and
  chains passages (leave a cave, then go to another cave's entrance).

Changes in v1.174
- Follow: the followed character is already in another map (ex.: Guild Demesne) = the follower uses a known NPC
  to get there. Janitor of Guild Demesne (enter/leave) is built in; other NPCs are learned: when any character
  with WBOT uses an NPC and changes map, the route goes to ui/wbot_rotas.txt and every WBOT can use it.

Changes in v1.173
- Follow with any NPC (Janitor of Guild Demesne, cave entrances/exits, teleports...): the followed character's
  WBOT writes every dialog link he clicks; the follower goes to the same NPC and clicks the same links in the
  same order. Travel links are repeated at once; other links only if he moves to another place right after.

Changes in v1.172
- Team panel, Follow: new option "Sync Mount" (uses the "Mount / key" of the main window). Next to the followed
  character: he mounts = you mount, he dismounts = you dismount. On the way to him: always mounted.

Changes in v1.171
- Follow is faster after a teleport: the followed character's WBOT writes the teleport the moment he clicks it,
  and the follower goes to the same station right away (before, it waited until he appeared at the destination).
  Both clients need WBOT loaded (bot started or not).
- Station dialog opens on the first try (1 s between tries) and the destination is clicked only once.

Changes in v1.170
- Follow: your level was read as 0 in the official client, so no teleport line was allowed and the bot walked.
  Fixed (level from the character info). The level check of the zones now works too.

Changes in v1.169
- Follow writes its own log, always on: ui/wbot_follow_<character>.txt (station tries, dialog text, teleports).

Changes in v1.168
- Follow: never dismounts, except when the followed character is in battle (or you are attacked) and you are
  next to him. Attacked far from him = keeps following mounted.
- Follow teleport: opens the station NPC dialog and clicks the destination link that the NPC really offers
  (or the one closest to the followed character). The -wbotlog shows the links (FOLLOW station dialog).

Changes in v1.167
- Follow: the followed character was next to you and took a teleport = the bot takes the same teleport.
  Otherwise it plans the trip again right away (teleport or walk).
- Follow: teleports are used mounted (no dismount).
- Follow: walks in a straight line; if you do not move for 3 s while the followed character is standing still
  (blocked by an obstacle), it switches to the auto path until it arrives or he moves away.

Changes in v1.166
- Smart Follow: before going to the followed character, the bot checks the level of the zone where he is
  (monsters of the M map zone, or the cave level). Too high for you = it does not go and warns in the chat
  ("too dangerous"); inside the same cave as him it always follows.
- Follow uses teleport stations (Transport NPCs) when it is faster than walking: walks to the station, opens
  the dialog and clicks the destination. Followed in a cave: goes to the entrance and enters; you in a cave
  and he outside: leaves the cave.

Changes in v1.165
- Cave transport NPC (ex.: Snake Head Witch at the Snake Cave altar): before using the transport, the bot delivers
  every quest listed under "Quests could be finished" (ex.: Mysterious Altar) and takes every quest under
  "Quests could be accepted" (ex.: Ancient Statuary). Works in quest mode and in the cave run.

Changes in v1.164
- Quests: "Skipping X (done)" no longer gets stuck. When only monsters of finished objectives are around, the bot
  ignores them, counts it as "target not found" (with another free quest, this one is set aside) and walks to the
  nearest spawn of the quest that it has not visited yet.
- Cave route: corner points (no safe radius) are only passed when the character reaches them. Before, the bot cut
  the corner (Happiness Hall 368,188 -> 402,192) and "Failed to auto-path" repeated forever. If the same segment
  still fails 3 times, the bot skips that point.

Changes in v1.163
- Follow inside caves: the game gives a wrong position for team members inside a cave ("Failed to auto-path
  ... -> Black Wind Camp"). Now every client with WBOT loaded (bot started or not) saves its position, and
  Follow uses it. Inside a cave the member you follow must have WBOT loaded on the same PC (type -wbot once);
  without it the bot stays put instead of trying the wrong path. Also, a member with WBOT loaded but the bot
  stopped now counts as in battle while the monster he selected is losing HP.

Changes in v1.162
- Team window: new "Follow" box. Check Follow and choose the team member (First..Fourth; the names show
  when you are in a team). With Start, while that member is not in battle your character walks after him;
  when he is in battle, your character attacks his target. "Wait to attack (s)" = seconds to wait after he
  starts the fight before you attack. If a monster hits you, you fight back at once.
  The member's target is known when he also runs WBOT on the same PC; otherwise "in battle" = his HP going
  down and you attack the nearest enemy. Follow works with the normal Start (not with quests or cave runs).

Changes in v1.161
- Start with no quest running and no cave chosen in the Caves window = normal bot, also inside a cave: it
  stays hunting around the start point and does not walk the cave route anymore.

Changes in v1.160
- Map (M): in caves where the game already has its own map (like Happiness Hall) the game's map stays, without the
  WBOT cave map. The cave map only shows in caves without a game map (like Laurel Wonderland), or with -wbotmapa.
  Cave routes did not change.

Changes in v1.159
- Quest route and "Take next quests": now at most 1 level above your character (quest and its monsters).

Changes in v1.158
- Quest route and "Take next quests": only quests at most 2 levels above your character, and only if the
  monsters of the quest are also at most 2 levels above you.

Changes in v1.157
- Team window (read only): shows if you are the Leader, a Member or not in a team, your class, and each team
  member with class, level and who is the leader. Nothing to choose: the bot only learns who is what, for the
  team features that come next.

Changes in v1.156
- Team window emptied: it will be rebuilt in a new way. Sync characters, Defend team, Gather team here and the
  boss roles are off for now (the Team button still opens the empty box).

Changes in v1.155
- Cave map inside the game's Map window (M): in a cave, M opens the normal Map window and the cave map fills its
  map area (as big as fits, centered). Mouse (X,Y) and Player (X,Y) show the cave coordinates. If the game does
  not let the Map window open in the cave, the WBOT window (with - / +) is used as before.

Changes in v1.154
- Cave map: bigger by default (up to 960 px) and zoom buttons (- and +) in the title bar, from 512 to 1280 px.
  The zoom is saved per character. The red dot and the M key work as before.

Changes in v1.153
- Cave map: the map is zoomed to the largest size that fits the window, centered, and the window height follows
  the map (no big empty area). The red dot and the position work as before.

Changes in v1.152
- Caves window: the option names (Full cave / Speed run) show again under each cave; same font and colors as
  the other WBOT windows.

Changes in v1.151
- Caves window grouped by cave: each cave name is a title and its options (Full cave / Speed run) are below it
  (in v1.150 the cave names did not show).

Changes in v1.150
- Cave routes cleaned: groups of 3-4 pass-through points almost on top of each other became one point (the bot
  slowed down at each one). Happiness Hall: 85 -> 56 points; Laurel Wonderland: 120 -> 101 points.

Changes in v1.149
- New "Caves" button (next to Start) opens the Caves window, to the right of all panels. Check ONE cave and
  press Start: the bot walks to the cave entrance (no quest needed), enters, does the whole route and leaves.
  - Bamboo Valley / Snake Cave / Laurel Wonderland: Full cave = one run, then the bot stops.
  - Happiness Hall: Speed run = Green Robe Master (assistant) and Buddhist Monk Purple Moon (last), leaves by the
    Servant Child and enters again, in a loop. (Reset Team between runs comes in the next version.)
  - Laurel Wonderland speed run: in creation. Bewitcher Cave: only enters and hunts (route in construction).
  - "Start quests" ignores the Caves choice.
- Cave routes: on pass-through points (purple on the route map) the bot only walks; it does not attack anything,
  not even monsters hitting it. It fights only on the hunt points and bosses.

Changes in v1.148
- Team > Sync with quests: the members no longer go to their own targets. Each member stays with the leader,
  fights who hits it and the leader's target, takes the leader's quest, and delivers its finished quests when
  the reply NPC is close (the leader delivers at the same NPC). The leader only waits for members that are far.
- Team > Gather team here: on the same PC it works for every team member without checking names, and also with
  the bot stopped (the character walks to the spot). Checking names is only needed for orders that come through
  the team chat (another PC).

Changes in v1.147
- Target lock: with the lock on, the bot no longer attacks other monsters while looking for the locked one
  (also after dying and coming back). Only a monster that is really hitting the character (HP going down) is
  fought. Defend team does nothing while the lock is on.
- Range (lock option): now it is an area. When the range box is checked, the bot saves the character's position
  at that moment; it hunts the locked monster only inside that radius and walks back to that spot when it goes
  out (also after dying). "(now N)" shows the distance to that spot. Check the box again to set a new spot.

Changes in v1.146
- Cave route: pressing Start again (outside the cave) lets the bot enter and run the route again if the quest still
  needs something there (before, a finished route kept the quest set aside for a while).

Changes in v1.145
- Laurel Wonderland: if someone already killed the Poison Dragon Vitals (the fighting General is there, or the Vitals
  is gone), the bot goes straight on to the General.

Changes in v1.144
- Laurel Wonderland (official and Nimbus work the same here): after the Ochu Faerie dies, the Poison Dragon Vitals
  becomes attackable and must be KILLED; when it dies the fighting Poison Dragon General appears. The route now kills
  the Vitals and the boss step targets that General.
- Also in the Nimbus client (003): same route, Cave map and M map.

Changes in v1.143
- Laurel Wonderland route: the White Parrot, Pet Machine Monster and Poison Dragon Vitals points are now exactly on
  top of the NPC (the dialog only opens there).

Changes in v1.142
- Cave transports: the link is only used with the dialog OPEN, through the dialog's own link-click handler (sending
  it without the dialog disconnects; v1.141 did that). To open the dialog the bot selects the NPC and sends the
  click on it (the simulated click at the screen center hit the character, not the White Parrot).

Changes in v1.141
- Laurel Wonderland transports (White Parrot and Pet Machine Monster): the bot sends the transport link to the
  entrance itself (the dialog opened but the link was not clicked).

Changes in v1.140
- Cave route: after dying, the bot walks straight back along the route to the spot where it died, without stopping
  to hunt (it only fights if something hits it).
- Cave route: "Target locked" only counts for a monster of that cave (it was stuck "Locked: looking for ...").
- Cave route: NPCs that are not attacked (exit, transport, Poison Dragon Vitals) are dropped if TAB picks them.

Changes in v1.139
- Inside a cave with a drawn route (Laurel Wonderland, Snake Cave) the bot now follows the route to the end, in
  Quest mode and with the normal Start; the quest logic no longer sends it to the exit.
- The route starts at its beginning when you enter (the entrance appears again after the White Parrot teleport and
  the bot would skip the first 3 bosses). Dying after the teleport goes back from the entrance to the General part.

Changes in v1.138
- Inside a cave, a quest target that is a monster/boss of that cave counts as inside even when the quest link
  points to the outside map (it walked to the exit right after entering Laurel Wonderland).

Changes in v1.137
- Laurel Wonderland route (drawn by the player): entrance -> Ice Mirror Faerie -> Machine Master -> Ochu Faerie ->
  right-click Poison Dragon Vitals -> White Parrot (transport to the entrance) -> Poison Dragon General -> Pet Machine
  Monster (transport to the entrance). Stops at the marked spots to kill mobs; the path between points follows the
  walkable ground.
- Boss role (Team panel, cave route): Tank (goes and attacks first), Healer (stays at the spot, never attacks the
  boss; heals with Fay), Damage (attacks 5 s after the tank started), Carried (waits at the previous spot until the
  boss dies). The team only goes to the boss when nobody is being attacked. No role = attacks as before.

Changes in v1.136
- Cave map window: no "TitleBar" text over the title, and the close button is an X.

Changes in v1.135
- Cave map: the M key now opens/closes the WBOT "Cave map" window inside caves (the game's M did not open
  anything there, so v1.134 never saw it). Outside caves M works as usual.

Changes in v1.134
- Cave map without changing data.evp: inside a cave, pressing M also opens the WBOT "Cave map" window, built from
  the cave's minimap images (already in the game files), with a red dot at your position. Also -wbotmapa in chat.
  32 caves (e.g. Laurel Wonderland, Snake Cave, Bamboo Valley).

Changes in v1.133
- Map (M) for the Laurel Wonderland cave: ui/textures/honghuadong.dds (the game's map table already points to it,
  but the image did not exist, so M was empty). Extract the zip in the GAME folder so ui/textures/ goes with it.

Changes in v1.132
- Quest mode: the "Target locked" mob only counts if it is a target of the current quest; otherwise the quest
  decides (it was looking for the locked Machine Guard during "Fight for Justice").
- Quest target names: a monster no longer matches just by a common word ("Machine Guard" was accepted for
  "Guard of Wei's Village" because of "Guard").

Changes in v1.131
- Quest targets: when TAB picks the wrong monster, WBOT now selects the NEAREST monster of the quest (before it took
  the first one in the game's list, often far away or behind a wall, so it targeted, never hit it and switched).
  With no target, TAB (nearest enemy) is tried first.

Changes in v1.130
- Two buttons in the Act tab of the C window, right after the Normal Act icons: "WBOT" (Normal Attack icon,
  same as -wbot) and "Reload WBOT" (blue spiral, same as -wbotr). They show up after WBOT was loaded once in the
  client (-wbot).

Changes in v1.129
- Only the button that started the bot shows "Stop": "Start quests" (checked quests) or "Play" (quest route).
  The other one stays as it is.
- QUEST ROUTE section can be minimized inside the Quest panel (button at the right of its title).

Changes in v1.128
- Quest route skips quests whose NPC does not exist in the world (no spawn in the official data). If the bot
  reaches the NPC spot and the NPC is not there, it remembers that NPC as missing and never goes there again.
- "Repeat rep. / repeatable quests": besides reputation quests, it also takes again quests that can be repeated
  any time (not once-only, not daily), e.g. Sun Nan's "Fight for Justice". The route also counts them.
- New route option "Prefer current map" (on by default): only goes to another map when there is no quest here.

Changes in v1.127
- Sync: a member that already finished the leader's quest (or cannot take it) now goes along with the group: it
  stays near the leader and attacks the same monster the leader is fighting, instead of wandering off on its own
  quests. The leader sees it as being on the same quest and does not wait for it.

Changes in v1.126
- "Gather" by Team chat: the bot was not listening to the chat after "-wbotr" (the chat event was only registered on a
  fresh window). Fixed. The message is now read in more ways and from any line marked [team].
- When a Gather order arrives, the chat shows "WBOT: Gather from X accepted" (or "ignored", with the reason; or
  "press Start" if the bot is stopped).

Changes in v1.125
- Team panel: the member check boxes were unchecking themselves (the name was not saved). Fixed.

Changes in v1.124
- Team panel: a check box next to each team member. A bot only obeys "Gather team here" from the members checked
  there (on each character, check who can give orders). An order in the Team chat is also refused if the one who wrote
  it is not the name inside the order. Nobody is checked at first.
- Fixed the Team panel stopping to update when a member has no Sync.

Changes in v1.123
- "Gather team here" now also sends a message in the Team chat ("WBOT GATHER <name> <map> <x> <y>"; "WBOT RELEASE
  <name>" to release). Every client with the WBOT reads the Team chat and goes to the place, so it works even on
  different PCs.
- Fixed: bots that were hunting never went to the gather point (a selected target counted as a fight). Now only a real
  fight (hitting or being hit) makes them finish first.

Changes in v1.122
- Sync: fixed a member going back and forth (to the leader, to the quest monster, to the leader...). When both are on
  the same quest, a member only walks back to the leader if it is more than 45 away (the leader waits only past 50),
  so both can go after the quest monsters. A selected live target now counts as fighting: the bot no longer leaves a
  monster halfway to follow the leader.

Changes in v1.121
- Team panel: new "Gather team here" button. The other team bots (running, same PC) finish the fight they are in,
  walk to the place where you pressed it (even from another map) and wait there. Press it again ("Release team") to
  let them go back to what they were doing. The one who pressed it does not move.

Changes in v1.120
- Sync (quest mode): the leader now only moves on when ALL team members (with the WBOT running) are near AND on the
  same quest. A far member makes it wait with no time limit (the member walks to the leader, even from another map);
  a member without the same quest makes it wait up to 90 s while it goes to take that quest. When fighting, the leader
  fights.

Changes in v1.119
- Sync now works in quest mode (Team panel, "Sync characters", accounts on the same PC):
  - the leader (team captain) shares which quest it is doing;
  - members do the SAME quest; if they don't have it, they go take it from its NPC;
  - members follow the leader when they get far (same map, not fighting) and don't pick route quests of their own;
  - the leader waits (up to 30 s) for members left behind before moving on.
  The Team panel shows the quest of each member ("q25").

Changes in v1.118
- Quests: the bot now selects the quest monster by its type (official quest data) before using TAB. TAB always takes
  the nearest enemy, so with finished monsters around (e.g. "The Power of Wolf King": Guards of Wolf King 4/4 around
  the Elite Wolf King) the bot never reached the one it needed. Now it targets the Elite Wolf King directly when it is
  in sight.

Changes in v1.117
- QUEST ROUTE: new "Do checked quests first" (under "Pick quests by itself", on by default).
  Checked: the bot finishes the checked quests and only then picks new ones (as before).
  Unchecked: the bot first takes all the new quests the route finds (each one is checked when accepted), then does
  everything together. When there is nothing new to take, it looks again every 30 s.

Changes in v1.116
- Duel quests (official server): the NPC is friendly until you pick "duel" in its dialog. The bot now walks to the NPC,
  talks, clicks the duel link and fights it until the quest is complete. Example: "The Test of Green Scarp" (Nanmu
  Guard gives the Jade Nanmu Leaf when the duel starts). 11 quests: 507, 559, 605, 657, 1264, 1279, 1428-1432.

Changes in v1.115
- In a team, a character whose quest is done now goes to deliver it. Before, it kept helping the teammate that was
  still killing the same monsters ("Assisting") and never left. With a checked quest ready to deliver, the bot does not
  assist or defend the team anymore (it still fights back if it is hit), and it does not help on monsters whose quest
  target is already complete.

Changes in v1.114
- Quest route only picks quests the game says you can take right now: the same list as "Current Suitable Quests" in
  the T window. Quests already done, already taken or locked are not chosen anymore. The NPC position also comes from
  that list (right for the server you are playing).
- If none of the listed quests is in the official data table (e.g. quests made for another server), the bot takes the
  nearest one from the game list.

Changes in v1.113
- New QUEST ROUTE section in the Quest panel (own box and title): "Take next quests after delivering", the quest
  types in two lines (Scenario / Elite, Myth / Common; nothing cut anymore), "Pick quests by itself (most XP)", the
  next quest chosen and a Play button.
- Play starts the bot taking and doing quests by itself, even with no quest checked (turns the route on). Press again
  (Stop) to stop. Check at least one quest type first.

Changes in v1.112
- Quest types are now 4: Scenario, Elite, Myth and Common (the official data has exactly these). The type boxes in the
  Quest panel are used by "Take next quests" and by the new quest route.
- New "Quest route (most XP per time)" in the Quest panel. When there is no checked quest left to do, the bot picks the
  next quest itself from the official quest data (1300 quests): only your level (no red quests: 5+ levels above),
  only the checked types, prerequisites done and not done yet. It chooses the one with the most XP for the least work
  (walking to the NPC, to the monsters and back, number of monsters, extra cost for Scenario/Elite/Myth), goes to the
  NPC, accepts it, does it, delivers it and picks the next one again (with your new level). "Next:" shows the choice.
  Daily and repeatable reputation quests are not in the route. Keep WBOT.bat open (Accept is a real click).

Changes in v1.111
- The bot now knows the quest type: Scenario, Elite or other (common/myth), taken from the official quest data (and
  from the "(elite)" / "(scenario)" mark on the quest name).
- New in the Quest panel: "Take next quests:" with [Scenario] [Elite] [Others]. After delivering a quest, the bot talks
  again to that NPC and accepts the new quests of the checked types (opens the quest from the dialog and clicks
  Accept), one by one. Accepted quests are checked in the panel, so the bot does them next. Keep WBOT.bat open (the
  Accept is a real click).

Changes in v1.110
- Talking to the NPC to deliver/accept now tries every NPC type with that name nearby (e.g. there are two "Talisman
  Fairy (right-click me)", and only one of them takes "Birth Gift"), compares names without the "(right-click me)"
  part, and every second try sends the same packet as a right click on the NPC (by its object id), the way the cave
  exit NPC is opened. Keep WBOT.bat open.

Changes in v1.109
- Quests: the bot no longer attacks monsters unrelated to the task. Before, after 12 TABs without finding the quest
  monster it attacked anything for 60 s. Now it keeps looking for the right one; if another checked quest is free, it
  sets this one aside for 5 minutes and goes to the next. Monsters that are hitting you are still fought.
- Team "assist" (same monster as a teammate) in quest mode only helps on monsters of your quests.

Changes in v1.108
- Team panel opens on the right, after the Quest panel (or after Ext., or next to the window).
- Team fighting together (accounts on the same PC with the WBOT): with no target of its own, a bot now helps a
  teammate on the SAME monster the teammate is fighting, instead of TAB-ing a new one and pulling more monsters onto
  the team. A monster hitting a teammate still comes first. "Defend team" is now on by default, and the bot writes
  its state for the others whenever it is running (no need to check Sync). The panel shows "UNDER ATTACK" for a
  teammate being hit.

Changes in v1.107
- "Team" button now opens the panel (it failed with a Lua error before). The panel opens on the left, under the Fay
  panel.
- New "Defend team (attack who hits them)" in the Team panel. With your accounts on the same PC using the WBOT (same
  folder), each one writes which monster is hitting it; the others select that same monster and attack it (within 60
  of the member, same map). For a team member without the WBOT: when their HP drops, the bot TABs the nearest enemy.
  Works while the bot is running (Start), not in "Fay only".

Changes in v1.106
- The "Never pick" grid and the "Keep" table now delete ONLY drops. Before, unequipping an item (or taking it from
  the bank, buying it, getting it from mail/trade/quest) also deleted it. Now the bot remembers every item you already
  have in the bags or equipped (checked at Start and every 3 s) and never deletes those; a new item that arrives with a
  shop, bank, warehouse, mail, stall, trade or quest window open is kept too.

Changes in v1.105
- Log (-wbotlog): every item that goes into the bag is written with the decision (DELETED by the grid, DELETED by
  the Keep table, or kept and why: bot off, no rule...), with its name, type and color. Items that only add to a stack
  you already have show up as "bag_item_update" events (they are never deleted). Use it to check what happens in a team.

Changes in v1.104
- "range" (Target locked) is now a maximum distance: inside the range the character does NOT move (it only uses the
  skill keys; the normal attack, which walks to the monster, is not used there). Outside the range it attacks normally
  and walks in. The step back of v1.103 (that went to random spots) was removed.

Changes in v1.103
- "range" under "Target locked": the character fights the locked monster keeping this distance. When it gets closer
  than the range, it steps back along the way it came (or toward the start point). The current distance shows next to
  the field as "(now N)", so you can pick a good number (the unit is the game's target distance).
  Farther than the range, it attacks normally (the skill walks to its own range): use a range your skills can reach.

Changes in v1.102
- "Target locked" (new box under "Back to start after each kill", with the monster's portrait on the right):
  select the monster (click or TAB) and click the icon (or check the box with it selected). The bot then TABs only
  until it gets that monster (same name); monsters that are hitting you are still fought normally. Right click on the
  icon unlocks. The locked target is never skipped as "unreachable". Saved per character.

Changes in v1.101
- Attacked while delivering a quest (or walking to the next goal): the bot closes the dialogs, dismounts and fights
  until the attacker dies, then goes on with the delivery. Before, the fight ended 4 s after the last hit taken and the
  bot went back to walking/talking with the monster still alive behind it.

Changes in v1.100
- Quest target point that cannot be reached (e.g. "Far Temple Crisis", Evil Monk Defender): the bot kept
  "Going to ..." forever, 27 from the point, and cleared the target, so it never attacked. Now, if it does not get
  closer for 12 s and is already within 2x the hunt radius, it counts as arrived and hunts from where it stopped.

Changes in v1.99
- After leaving a cave the bot no longer walks back to it: some quests are delivered to an NPC that stands INSIDE
  the cave (Snake Cave: Polluted Mushroom, "Perish the Poison Mushroom"), but the game shows the cave entrance as
  its place. Now those deliveries are done while still inside the cave; outside, the bot delivers the other quests
  first and only goes back into the cave when that is the last delivery left.

Changes in v1.98
- Fix: leaving a cave never worked (an error stopped the bot next to the exit NPC).
- Exit NPC created during the cave (Soul in Durance at the end of the Snake Cave, it has no name over the head): the
  bot opens its dialog by clicking it (interaction packet, then a simulated click on top of it, then the talk
  function, in turns every 2 seconds) and clicks "Leave Snake Cave".

Changes in v1.97
- New "Team" button (title bar) opens the Team panel: "Sync characters" and the state of each team member.
- With "Sync characters" on, characters in the same team that run the WBOT on the SAME PC walk the cave route
  together: the team leader waits for the others to come close before leaving each hunting point and before the
  transport; the members follow the leader point by point and never go ahead of him (the leader talks to the bosses).
  Every character must check the box. Outside the cave route each character still goes its own way.

Changes in v1.96
- Snake Cave, "Perish the Poison Mushroom": the Mushroom Spore comes from the Polluted Mushrooms on the ground. On the
  cave route the bot stops at each mushroom, gets off the mount, right-clicks it (simulated mouse click, same as the
  chests outside) and presses "Pick up all", until the quest has the 5 spores.
- Ground quest objects inside any cave with a route are picked the same way.

Changes in v1.95
- Snake Cave: the bot knows the exit NPC that appears at the end (Soul in Durance, created when the Soul of Snake
  Demon dies) and talks to it to leave the cave.
- Cave route finished (10 s at the last point with nothing to kill) and the quest still not complete: the quest is
  set aside for 5 minutes and the bot leaves the cave for the next quest or delivery.
- Quests done (or all set aside) while inside a cave: the bot leaves the cave first.

Changes in v1.94
- Cave route (Quest mode): the bot only fights monsters that are practically in melee range. A far target, or one
  that loses no HP in 4 seconds (unreachable), is dropped and the bot keeps following the route (no ignore list).
  The attack range is learned in game from the distance at which the target starts losing HP.

Changes in v1.93
- Snake Cave route (Quest mode): sections in this order: entrance -> (389,-133) -> Dicephalous Snake area -> south
  (370,-192 to 294,-206) -> middle -> spiral and Avatar of Snake Demon -> Snake Head Witch transport -> north
  (200,-46) -> big room -> Ghost Wind Tao -> Soul of Snake Demon. The path avoids walls and the sealed doors.
- Bosses that need a talk first (Polluted Poison Mushroom -> Dicephalous Snake, Avatar, Ghost Wind Tao): the bot
  talks to them, clicks the dialog link and fights. The Witch transport is opened with a simulated click.
- A section whose monsters no checked quest still needs is just walked through (the bot only fights if attacked).

Changes in v1.92
- Quest mode: if monsters are hitting the character (HP dropped in the last seconds), the bot fights them where it
  is before any quest step (going to the next target, delivering, talking). Before, after finishing a task it ran
  to the next one with a bunch of monsters attacking. Inside caves, "Attack target if attacked" still decides.

Changes in v1.91
- Quest panel: the list now shows up to 15 quests (the ^/v scroll buttons were removed); the options moved down and
  the panel is taller. The XML changed: run WBOT.bat and type -wbotr.

Changes in v1.90
- Quest panel: with more than 10 accepted quests the list now scrolls (^ and v buttons next to the title, with
  "1-10/12"); before, the extra quests did not show. An "OPTIONS" line separates the list from the options, and
  the "CAVE" title was removed. The XML changed: run WBOT.bat and type -wbotr.

Changes in v1.89
- Optional quest rewards: Monk and Assassin no longer pick the option that gives mana (MP regen), e.g. "Arhat":
  Brass Ring with HP regen instead of the one with MP regen (6 official quests have this kind of choice). Other
  classes keep the first option.

Changes in v1.88
- Use-item quests: when the quest text has a place link, the bot went there and hunted the monsters around instead
  of using the item. Now, if the quest asks to use an item that is in the bag, using it comes first.

Changes in v1.87
- Use-item quests: the bot did not find the item because the search did not cover every bag tab. It now
  looks in every bag tab (like the item window does) and uses the item from there.

Changes in v1.86
- Quests where you must USE an item at a place (e.g. "Find Bonnie's Sister": use Fireworks at -710,-340): the bot
  now knows the item and the place for 111 official quests. With the item in the bag, it walks to the place, gets
  off the mount and uses the item (the same as using it from the bag). Items without a place are used where the
  character is.

Changes in v1.85
- Quests where you get the item by TALKING to an NPC (e.g. "Hide and Seek": Bell, Pinwheel and Candied Hawthorn
  from the three hidden kids around Bonnie): the bot now knows these NPCs and where they are (8 quests from the
  official server scripts), walks to each NPC whose item is still missing, gets off the mount and talks to it.
  Before, the quest had no target and the bot did not know what to do.

Changes in v1.84
- Mount: the bot checks the battle state before mounting for a path (you cannot mount in battle): if it fought
  or was hit in the last 8 s, it waits for the battle to end (up to 15 s; if something is hitting it, it walks
  instead and mounts later). After pressing the mount key it confirms the ride effect; no effect in 4 s = press
  again (up to 3 times), only then it walks and waits 30 s before trying again.

Changes in v1.83
- Repeat reputation quests faster: shorter waits between the dialog, opening the quest and the Accept click
  (about 1.5 s less per quest).

Changes in v1.82
- Repeat reputation quests: no more walking away from the NPC and coming back before taking the quest again (it
  was added when the bot accepted through a game function, which was what disconnected; Accept is now a real
  click). After delivering, the bot closes the windows and talks to the NPC again right away.

Changes in v1.81
- Enhance, 3 new boxes under "Equip it again after (use)" (they need "Away 5 min: enhance" checked and the item
  in the box):
  * "Enhance when energy is full": when the energy (the one used to enhance) is at the maximum.
  * "Enhance after dying": after reviving; then the bot goes back to the hunt point as usual.
  * "Enhance after a quest (not rep.)": after delivering a quest that is not a reputation quest.
  The game only starts enhancing with the character still, so the bot holds still for up to 20 s ("Waiting to
  enhance ..."); if a monster hits it, it fights. The window is 66 px taller. The XML changed: run WBOT.bat and
  type -wbotr.

Changes in v1.80
- Mount on the way: with "Mount / key" on, while walking the bot checks every 2 s if it is still mounted; if it
  got off (hit by a monster, map change...), it mounts again and asks for the path again. If mounting fails, it
  walks and only tries again after 30 s. (No mount inside cave paths, nor in the same area when "Mount in the
  same area" is off.)

Changes in v1.79
- Repeat reputation quests: the game could not tell where the quest link is inside the NPC dialog. Now the bot
  opens the quest window through the same handler the game runs when you click a dialog link, and then makes a
  real left click on the Accept button (keep the WBOT.bat window open: it makes the click).

Changes in v1.78
- Repeat reputation quests: the bot could not find the quest link in the NPC dialog, so it never clicked it. It
  now also looks the link up by the text shown in the dialog (e.g. "Sky Village Crisis"). If it still cannot find
  it, it writes once in the chat "WBOT: quest link not found ..." (send us that line).
  Remember: the clicks are made by the WBOT.bat window, which must stay open.

Changes in v1.77
- "Repeat reputation quests" is back, now with real clicks: after delivering, the bot opens the NPC dialog (the
  same as before, which the server accepts), then LEFT-CLICKS the quest link in the dialog and the Accept button
  of the quest window, like you would (taking the quest with game functions disconnected the client).
  The clicks are made by the WBOT.bat window (keep it open). The window says "<pid> left click x y".
- Quest panel: one more line (the box is back above "Mount in the same area"); the panel is 22 px taller.
  The XML changed: close the old WBOT.bat window, extract, run WBOT.bat again and type -wbotr.

Changes in v1.76
- Quest objects: after the click opens the box ("Searching" window), the bot presses "Pick up all" (the same
  function as the button), waits for the window to close with the item in the bag, and only then goes to the
  next box.

Changes in v1.75
- Click helper (WBOT.bat window): after WBOT.bat was run again on a client already patched (or after -wbotr), the
  helper kept watching the old patch and never clicked. Now it follows the new one ("patch changed, following
  the new counter").

Changes in v1.74
- Quest panel: "Mount in the same area" (checked by default = as before). Unchecked: when the quest target is in
  the same area (the zone of the world map, e.g. "Mushroom Village") as the character, the bot walks there
  without the mount; to another area it still mounts. The XML changed: run WBOT.bat and type -wbotr.
- Quest object clicks: the clicks are made by the WBOT.bat window; it must stay open while the bot picks objects
  (if it is closed, the bot asks for clicks and nothing happens).

Changes in v1.73
- Quest object click now works like UOPilot: the WBOT.bat window sends the right click to the game window in the
  background (no cursor move, no window switching), with the same message sequence UOPilot uses (cursor update
  before each mouse message). The window says "<pid> right click" for each click.
  If it still does not pick, run WBOT.bat with the old real-cursor click: wbot_client.py --wait --clique-real.
  Update: close the old WBOT.bat window, extract, run WBOT.bat again (keep it open) and type -wbotr.

Changes in v1.72
- Quest object click fixed: (1) the bot now always clicks when it stands on a spawn point (before, it looked for
  the object first and that search failed on the official client, so the click never happened); (2) the click is
  now a real mouse right-click: the WBOT.bat window brings that game window to the front, puts the cursor in the
  middle, right-clicks and puts the cursor and the window you were using back (a quick flicker).
  Update: close the old WBOT.bat window, extract, run WBOT.bat again (keep it open) and type -wbotr.

Changes in v1.71
- Picking quest objects (Wooden Box...): the bot gets off the mount first, stands on the object and a real right
  click is sent to the middle of the game window (the same as you right-clicking the box), then it waits 5 s for
  the pick. The click is sent by the WBOT.bat window, which now STAYS OPEN after patching ("Click helper
  running"): keep it open while the bot picks objects. It sends the click straight to that client's window (your
  mouse does not move, works with many clients; the game window must not be minimized).
  Update: close the old WBOT.bat window, extract, run WBOT.bat again and type -wbotr.

Changes in v1.70
- Picking quest objects no longer disconnects: the game function used in v1.69 to open the object dropped the
  connection ("Connection interrupted"). Now the bot does what a mouse click does: it finds the closest object of
  that kind (up to 8 away), selects it and sends ONE interact request (the same packet as the click), then waits
  5 s for the pick. No object there = next spawn point.
  This needs the new wbot_client.py: close nothing, just run WBOT.bat again and type -wbotr.

Changes in v1.69
- Quest items picked from objects on the ground (Wooden Box, Golden Lotus, Ancient Vessel...): the bot now knows
  where these objects spawn in the official game (155 quests, 168 objects). When the quest target is one of
  them, it walks to the closest spawn point it has not visited yet, clicks the object (same as your click), then
  goes to the next point, until the counter is complete. If something attacks it on the way, it fights first.
  Before: it stood at the quest link point pressing TAB, and TAB does not select objects.

Changes in v1.68
- Quest hunting picks the right monsters: a monster whose name shares a word (4+ letters) with the quest target
  now counts as a target (on the official client an item objective shows the ITEM name, e.g. "Mushroom Venom"
  dropped by "Poison Mushroom"; before, the bot did not find it, gave up and attacked any monster).
- Monsters of objectives that are already complete in all checked quests (e.g. "Kill Mobster 10/10") are
  skipped (TAB to the next), also in the "any monster" fallback. A monster that is hitting you is still fought.

Changes in v1.67
- Unreachable targets (behind a slope or wall: TAB selects it but the character cannot get there): if the target
  loses no HP for 8 s and nothing is hitting you, the bot ignores that monster for 60 s, drops it and presses TAB;
  if TAB selects an ignored monster again, it presses TAB again. Before: it waited 20 s and TAB usually picked the
  same monster again. A monster that is hitting you is never ignored.

Changes in v1.66
- "Repeat reputation quests" removed for now (taking the quest again still disconnects the client; to be
  revisited).
- Quest order while hunting: the bot keeps the quest it is doing until it is complete; then it first picks a
  checked quest that asks for the same monster it was killing (one kill counts for every quest that asks for
  that monster, so it kills as many as needed there before moving on); otherwise the quest whose target is
  closest to the character (same map first). Before: list order. The XML changed: run WBOT.bat and type -wbotr.

Changes in v1.65
- Quest delivery 3x faster: the waits between talking to the NPC, clicking the quest link, choosing the reward
  and finishing are now a third of before (dialog 1 s -> 0.33 s, finish 2 s -> 0.67 s, talk retry 3 s -> 1 s).
  If the server starts disconnecting you while delivering, tell us and we raise them again.

Changes in v1.64
- "Set here" moved to the main window, next to Start (the saved point shows beside it: map and x,y). The point
  is saved per character. With a point saved, Start walks to it and hunts there (instead of where the character
  is); the "Hunt point after quests" box (Quest panel) uses the same point. Click "Set here" again on the same
  spot to clear the point. The XML changed: run WBOT.bat and type -wbotr.

Changes in v1.63
- Quest panel: new "Hunt point after quests" box with a "Set here" button (saves where the character is now;
  the panel shows the saved map and x,y). With the box checked, when all checked quests are done the bot does
  not stop: it switches to the normal hunt with that point as the Start point, walks there (leaving the cave
  first if needed) and hunts inside the Hunt radius. The XML changed: run WBOT.bat and type -wbotr.

Changes in v1.62
- Quest delivery by distance: among the checked quests that are complete, the bot now delivers first the one
  whose reply NPC is closest to the character (same map first), then picks the closest again from there, until
  all are delivered (before: list order). The quest being delivered is kept until it is delivered, so the bot
  does not switch targets on the way.

Changes in v1.61
- Window in the Quest Trace style: dark see-through background (main window and the Ext., Fay and Quest
  panels) and a minimize button (-) on the title bar. Minimized, only the title, the bot status line and the
  restore (+) / close buttons stay on screen; restore brings back what was open. The window remembers if it was
  minimized (per character). This changed the XML: run WBOT.bat and type -wbotr to reload.

Changes in v1.60
- Faster cave entry. The server has no queue: each entry request is checked when it arrives, and when the
  "Scenario just reached maximum amount limit" message shows, whoever asks right after a slot opens gets in.
  The bot now saves the entry link of each cave (per character) the first time it opens the entrance dialog,
  and then sends the entry request directly every 1.5 s, without opening the dialog again (the dialog is
  reopened every 15 s to refresh the link). On the entrance map it already sends the request while walking to
  the NPC. Status shows "Entering cave: try N".
- Tip: in a team, the server puts you in the instance a team member already opened, without creating a new
  one (so the server limit does not apply). Keep one character of the team inside the cave and the others
  get in right away.

Changes in v1.59
- Quest mode now respects the rest % everywhere (v1.58 only covered the plain cave path): with no live target
  and HP/MP under the "rest" %, the bot stops where it is and uses the rest potions until "Back to fight %"
  before any quest step (cave path, walking to an NPC to talk, going to a target). Before, after each fight the
  quest mode asked for the next path right away and the character kept pulling monsters until it died.

Changes in v1.58
- Cave quests: the bot now rests inside the cave. With no live target and HP/MP under the "rest" %, it stops
  where it is and uses the rest potions until "Back to fight %" before pulling the next monster (before, it went
  from monster to monster and never rested, until it died). If something attacks it while resting, it fights.
- Fight potions are now used every tick, also while the bot waits between quest actions (talking to NPCs,
  dialog links); before, the bot could skip the potion in those moments.
- New: WBOT log. Type -wbotlog in chat to turn it on/off (saved per character). File: ui/wbot_log_<character>.txt
  next to frm_wbot.lua. It records what the client sends to the server through dialog links (also your own
  clicks, e.g. entering a cave), NPC talks, auto path, quest accept/finish, revive, the dialogs that arrive, the
  bot states, potions, and every 2 s HP/MP/position/target. Send this file when reporting a problem.

Changes in v1.57
- Bamboo Valley cave path: the bot now kills ALL 12 Barren Bladers first, right after the entrance
  (including the 8 in the Underground Treasure Room, entered by the passage near 698,91), and only then goes
  on to the Lurkers, Centipedes, Snakes and the Evil Chieftain. Before, most Barren Bladers were left for the end.

Changes in v1.56
- Fixed "Failed to auto-path" on the cave path (e.g. 585,147 -> 561,125): switching to the next point 7 away
  from a pass-through point cut wall corners. Now each point has its own safe switch distance, checked on the
  cave block map in both directions; at sharp corners the bot gets close to the point (3) before turning.

Changes in v1.55
- Cave path is smoother: the bot asks for the next point before reaching a pass-through point (no stop at
  each point), checks the position every 0.1 s while walking, sends the walk right away (no 0.2 s queue wait),
  and waits 1.5 s (was 3 s) at a monster spot with nothing to fight.

Changes in v1.54
- Fixed: inside the cave the bot sometimes walked straight to a quest target (e.g. Evil Chieftain at 562,64)
  instead of using the cave path ("Failed to auto-path"): the quest link of a target inside the cave can carry
  another map number. Now a target inside the cave area is always reached by the cave path, and the bot only
  leaves the cave when the destination is really outside.

Changes in v1.53
- Fixed: going to an NPC inside the cave, the bot walked back and forth between the path point and the NPC
  (e.g. Caravan Captain). Now, from the path point closest to the NPC, it walks to the NPC and talks to it.

Changes in v1.52
- Quests whose items are given by talking to NPCs inside the cave (e.g. Different Identities in Bamboo Valley:
  Scout of Cloud Mountain, Monk Huian, Caravan Survivor and Caravan Captain): the bot walks along the cave path
  to each NPC that is still missing and talks to it, then goes on with the other quests.

Changes in v1.51
- Bamboo Valley path: one stop for every monster of the cave (49 monster spots, before 14 groups), so no
  monster is left behind. At each spot the bot waits 3 s for a target before going on.

Changes in v1.50
- Cave path: after dying (revived at the cave start) the bot tried to walk straight to the point where it was
  ("Failed to auto-path"). Now it walks back along the path, point by point, to where it was, without stopping
  at the groups already cleared (it only fights if attacked), and goes on from there.

Changes in v1.49
- Quest panel: new CAVE section (used on the cave path):
  * "Attack target if attacked": when a monster hits the character, it stops and fights (on by default).
  * "Attack target if HP % >=": only looks for / attacks monsters with HP at this % or more; below it, the
    bot waits at the monster group (the normal rest with the rest potions can run) and does not pull monsters.
  Both start the normal hunting of the bot (the same as Start) where the character is.

Changes in v1.48
- Bamboo Valley path rebuilt from the cave's block map (the walls of the cave): the game auto path inside the
  cave only walks in a straight line ("Failed to auto-path" when something is in the way), so the path is now
  made of straight steps with no wall between them, through the 14 monster groups (Evil Chieftain included).
  The bot stops only at the monster groups; the other points are just passed through.

Changes in v1.47
- Caves have no game auto path. WBOT now has its own path inside Bamboo Valley (more caves later): a sequence
  of points through every monster group, from the entrance to the Evil Chieftain. Inside the cave the bot
  finds a monster, kills it, and walks to the next point (5 s with nothing to fight = next point). Monsters in
  caves do not respawn, so at the end it walks the path back until the quest is complete.

Changes in v1.46
- Caves: when the quest is complete (or the next target / the NPC to take a reputation quest again is outside),
  the bot walks to the nearest exit NPC of the cave, opens the dialog and clicks the link that leaves the cave.
  21 cave exits of the official client are known.

Changes in v1.45
- Quests inside caves (scenario), official client: the quest link points to the cave entrance NPC (e.g. Evil
  Chieftain [397,185] = White Cloud Master). The bot walks to that NPC, opens the dialog, clicks the link that
  enters the cave, and inside the cave hunts the target from where it came in. 25 cave entrances of the
  official client are known.

Changes in v1.44
- Quests on the official client: the bot now follows the quest text (targets with a location link, in the order
  of the text, each with its own n/m counter, and the reply NPC of "Quest Notify Spot"). The built-in quest table
  is only used when it matches the quest text (before, a quest with the same ID but other targets on the
  official server could send the bot to the wrong monster or NPC).
- Repeat reputation quests on the official client: a quest whose reward says "reputation N points" is taken
  again from its reply NPC.
- Fixed: going back to the NPC to take a reputation quest again used a wrong position.

Changes in v1.43
- "Away 5 min: enhance" works with the bot on or off: it counts 5 minutes with the mouse, the character and the
  HP still (a bot that is standing still counts). While enhancing, the bot waits.
- After Start quests finishes every checked quest (including reputation quests it can no longer take again), it
  starts enhancing right away (5 s standing still), without waiting the 5 minutes.
- New check box "Equip it again after (use)": when the enhancement ends, the item goes back to the slot it was
  taken from (or is used from the bag, which equips it).

Changes in v1.42
- Main window: new option "Away 5 min: enhance" with an item box. Drag your weapon or an assistant talisman
  into the box (from the bag or from the equipment). With the box checked and the bot stopped, if the mouse and
  the character do not move for 5 minutes, WBOT unequips that item (if it is equipped) and starts S > Enhance
  Talisman on it. Right click the box to clear it. An item that is not bound yet must be enhanced once by hand
  (the game asks to confirm the bind).

Changes in v1.41
- The Quest panel now opens on the right side (it was below the window and went off the screen): next to the
  Ext. panel when Ext. is open, right next to the window when it is closed.

Changes in v1.40
- Potions: HP and MP potions are used together (one right after the other). Pressed at the same instant the
  game ignored the second one and the bot waited 15 s to try the MP rest potion again. Now each potion use is
  checked by the cooldown of its shortcut and tried again if it did not go out.
- A potion key left empty stays empty when WBOT is opened again (before, it came back as 9 and 0).

Changes in v1.39
- Mount: when the character arrives at the spot riding (hunt spot, rest spot or quest target), the bot presses
  the mount key again to get off and waits for the riding effect to go away before hunting. It also gets off
  when it has to fight on the way back. If the key does not get it off after 3 tries, it goes on.

Changes in v1.38
- Main window: new check box "Back to start after each kill". After every monster it kills (and after the
  loot, if "No Auto Loot" is on), the bot walks back to the spot where Start was pressed and only then looks
  for the next target. Without it, the bot goes back only when it passes the hunt radius (as before).

Changes in v1.37
- Fixed: clients froze ("Not responding") after several -wbotr updates. The chat hook of v1.30/v1.31 could end
  up calling itself forever. Now WBOT recognizes the hooks of any old version, never calls them, and repairs
  the chat by itself. A client that is still running v1.31 or older must be reopened (or type -interface
  before -wbotr).
- Less work per client: settings are only sent to the game when they change.

Changes in v1.36
- Main window: new check box "Mount / key". Type the key of your mount (the key set in Keys for the shortcut
  slot where the mount is: letters like R, numbers or combos like SHIFT+R). Before each auto path walk
  (going back, rest spot, quests, after reviving), if the character is not riding, the bot presses that key and
  waits for the riding effect (Riding Skill) before walking. If the effect does not show in 8 s, it walks on foot.

Changes in v1.35
- Hunt radius: when the character goes past the radius, the bot drops the target and walks back to the start
  spot, and only starts hunting again when it arrives there (before, it attacked again halfway back).
- While going back the bot watches HP: fight potions keep working, and if the character is losing HP (a monster
  following), it stops, fights the attacker and then goes on walking back.

Changes in v1.34
- Auto path: the bot asked for the path again every 3 s while it was far away, and each new request restarted
  the walk. Now it asks once, follows the character while it walks and only asks again if the character stands
  still for 6 s without arriving (status shows "Walking" or "Stuck, path again (n)"). It stops when it
  arrives (going back to the hunt spot, going to the rest spot and quest targets).

Changes in v1.33
- Main window: new check box "Revive and keep trying". When the character dies while hunting, the bot revives
  (same as the button of the death window), rests where it was reborn (rest potions / Back to fight %) and walks
  back with auto path to the spot where Start was pressed, then keeps hunting. Without it, the bot stops when
  the character dies (as before). In Quest mode the box of the Quest panel is used.

Changes in v1.32
- With many clients open, some accounts could not open WBOT with -wbot:
  * WBOT.bat stopped after the first client it patched; clients still loading were left without the patch.
    Now it patches every open client (and waits for the ones still loading).
  * a client that had the old INTERFACE v1.0 was refused. Now WBOT replaces it (-interface is part of WBOT).
  * a client started as administrator cannot be patched by a normal WBOT.bat: the window now says so
    (run WBOT.bat as administrator).
- Fixed: after -wbotr, normal chat messages and -wbotr itself stopped working (the chat hook called itself).

Changes in v1.31
- Repeat reputation quests: accepting again right after delivering dropped the connection on the official
  server. Now, after delivering, the bot closes the dialogs, walks to a random spot nearby, stops for a few
  seconds, comes back and talks to the NPC normally. The direct accept request (without the NPC dialog open)
  was removed.

Changes in v1.30
- -interface is now part of WBOT (one program for -wbot, -bot and -interface): it applies the server default
  settings to the current character (Interface > Basic/Advanced and Keys: Main Hotkey Page1-3 with no key).
  The separate INTERFACE zips are no longer needed; do not install them together with WBOT.
- Fixed: after -interface, -wbot/-bot stopped working (the game reloads the chat script). The chat hook now
  reinstalls itself.

Changes in v1.29
----------------
- Quest panel: new check box "Do all first, then deliver". With more than one checked quest, the bot does all of
  them first and only then walks to the reply NPCs to deliver the complete ones. Without it, a complete quest is
  delivered right away (as before).

Changes in v1.28
----------------
- Quests: longer waits, the server still dropped the connection when delivering and taking the quest again:
  open NPC dialog 1 s, click the quest 1 s, choose reward 1 s, deliver 2 s, ask for the quest again 1 s,
  accept 1 s (other actions 0.2 s).
- Quests: if the character is being attacked (losing HP) when it reaches the quest spot, it fights the attacker
  first (any monster), then goes back to the quest target.

Changes in v1.27
----------------
- Settings are saved per character in a file next to frm_wbot.lua (ui\wbot_<character>.cfg), right when they
  change (text boxes every 2 s, check boxes on click). Before, the game kept them only until a normal logout,
  so a disconnect lost everything. -wbot / -wbotr load the file of the character that is logged in.

Changes in v1.26
----------------
- Quests: items that come from objects, not monsters (e.g. the Chest of Find Lost Goods), made the bot press TAB
  nonstop (TAB never selects an object). Now the bot walks to the object and clicks it every 2.5 s until the
  counter is complete; monsters are only hunted for the items they drop.

Changes in v1.25
----------------
- Quests: the bot stayed forever on the first checked quest. Now:
  * checked quests that are already complete are delivered first;
  * quest items are counted by the "n/m" counter in the quest text (the bag count is only the fallback), and
    the bot attacks any monster that drops a missing item;
  * after 4 minutes hunting with no counter changing, the bot leaves that quest for 5 minutes and goes to the
    next checked one (only when there is another one to do).

Changes in v1.24
----------------
- Quests: the server dropped the connection when the bot talked, clicked, accepted and finished quests too fast.
  Now every action sent to the server in quest mode (walk to target, talk to NPC, dialog links, accept, choose
  reward, finish, revive) goes through a queue with 200 ms between one and the next, and the bot does nothing
  else (no skills) while the queue is working.

Changes in v1.23
----------------
- Quest panel: new check box "Revive and keep trying". If the character dies while doing quests, the bot
  presses the revive button of the death window (as soon as the game allows), rests at the revive spot with the
  rest potions until "Back to fight %" and walks back to the quest target. Without the box, it stops when dead
  (as before). Normal hunting (Start) still stops when dead.

Changes in v1.22
----------------
- Smaller text in all bot windows (size 16 -> 13).

Changes in v1.21
----------------
- Repeat reputation quests: the NPC dialog did not open again right after the delivery. Now, when the same NPC
  receives and gives the quest, the bot asks for the quest directly (the same link as "Quests could be
  accepted") and accepts it, without opening the dialog. Talking to the NPC is only the fallback.

Changes in v1.20
----------------
- Quest panel: new check box "Repeat reputation quests". After delivering a reputation quest that is not a daily
  and not a one-time quest (e.g. Snow Mountain Monster of the Snow Village Reputation Merchant), the bot talks to
  the NPC that gives it, clicks the quest under "Quests could be accepted", accepts it and does it again. Keep
  the quest checked in the list. If the NPC dialog does not open ("Click <NPC> to accept again"), click the NPC
  yourself; after 2 minutes without accepting, the bot moves on to the next checked quest.

Changes in v1.19
----------------
- Quests with several targets: the bot reads each target's counter (n/m) and goes only to the ones not finished.
  While hunting, it attacks any monster of the targets still missing.
- The quest table now has 1577 quests (it was missing the quests of the main table, e.g. The Polluted Peach Forest).

Changes in v1.18
----------------
- Quests: kill and collect targets now come from a built-in quest table (monster, place, item and reply NPC),
  because the quest text has no place link for them. Fixes "nothing left to do" right after Start quests.
- Quests: when every checked quest is skipped for now, the bot no longer stops; it shows the reason and retries.

Changes in v1.17
----------------
- New "Quest" button (next to the title): opens a panel under the window with your accepted quests (the same
  list as the T window). Check the ones the bot should do and press "Start quests". For each checked quest, in
  order, the bot:
    1. walks to the quest target (the place links in the quest text), hunts there inside the hunt radius and
       attacks only monsters with the target's name (if none is found after a while, any monster for 60 s);
    2. when the quest is complete, walks to the reply NPC, opens the dialog, clicks the quest and finishes it
       (if a reward must be chosen, the first one is taken).
  If the bot cannot open the NPC dialog (status "Click <NPC> to deliver"), click the NPC yourself: the rest is
  automatic. Quest items: use an Auto Pick pet or "No Auto Loot". Quests with no target place in their text
  (talk-only, use-item, etc.) are skipped. Potions, rest and Fay work as usual.

Changes in v1.16
----------------
- Smoother window drag: once the bot finds the move method that works, it keeps it and stops checking every frame.

Changes in v1.15
----------------
- Moving the window: v1.14 did not let go of the mouse. The drag shadow now stays while dragging and is
  removed when you release the button.

Changes in v1.14
----------------
- Moving the window: the game's drag shadow (a copy of the title left on screen) is cancelled.

Changes in v1.13
----------------
- Moving the window: the official client never sends "mouse down" to the title, so the drag now starts with
  the drag-out event (hold the title and drag). The debug counters were removed from the title.

Changes in v1.12
----------------
- Moving the window: hold the title and drag. While testing, the title shows counters (d = mouse down,
  u = mouse up, c = click, m = frames moved, f = frames failed, last method) to find out what fails.

Changes in v1.11
----------------
- Moving the window, third try: click the title once and the window follows the mouse; click the title again
  to drop it. The status shows which method moved it (container / window / window abs) or "Move failed".

Changes in v1.10
----------------
- Moving the window, second try for the official client: hold the title bar and move the mouse; the window
  follows the mouse every frame (the status shows "Moving window"). On the official client the whole WBOT
  container is moved.

Changes in v1.9
---------------
- Fay: when a heal (Heal until %) or a buff is done, the bot drops the ally target and presses TAB
  (nearest enemy) instead of going back to the old target.

Changes in v1.8
---------------
- The window can be moved on the official client too: drag the title bar (the Ext. and Fay panels move with it).

Changes in v1.7
---------------
- Heal nonstop keeps every check on: super skill, the normal heal rules (Heal at / until / Switch below) for the
  whole team and the team buff. The chosen member is healed only when nobody else needs anything.

Changes in v1.6
---------------
- Fay heal keys rotate like the skill keys: after a key, the bot waits for its cooldown to start (max 2.5 s)
  and then tries the next key, skipping keys still on cooldown (before, only the first key was used).

Changes in v1.5
---------------
- "Heal nonstop" now heals one chosen member: Yourself / First / Second / Third / Fourth (team frame order).

Changes in v1.4
---------------
- Fay panel: "Heal nonstop (lowest HP)" checkbox and "Start Fay only" button.

Changes in v1.3
---------------
- "Fay (team healer)" checkbox: opens the Fay panel on the left (buff, heal and super skill for the team).

Changes in v1.2
---------------
- "Ext." panel: "Never pick" grid on top, "Keep" equipment table below (part x color, amulets by 1/2/7 stats).

Changes in v1.1
---------------
- First equipment filter (part + color, "Amulet: only 7 stats"). Replaced in v1.2.

Files
-----
  WBOT.bat           double-click to apply the patch (runs wbot_client.py --wait with the portable Python)
  python\            portable Python 3.14 (official embeddable package, PSF license in python\LICENSE.txt)
  wbot_app\          the 3 program files WBOT.bat runs by itself (nothing to open there)
  wbot_app\wbot_client.py  in-memory patch (TAB, window loader for the official client, open body for looting)
  ui/frm_wbot.xml    window
  ui/frm_wbot.lua    bot logic

Install - official client
-------------------------
1. Put the zip in the game folder and use "Extract Here" (no extra folder is created; it also works from any
   other folder, accents and spaces included).
2. Start the game, then double-click WBOT.bat (it runs everything it needs by itself).
   It also works if you run it before the game: it waits for client.exe.
3. In game, type -wbot in chat. The window and the Lua are loaded straight from the extracted folder
   (the client.exe on disk is never changed).
4. Update without restarting the game: replace the files, run WBOT.bat again and type -wbotr in chat.
Run WBOT.bat every time the game starts.

Install - Nimbus client
-----------------------
The Nimbus window is loaded by ui.xml at game start, so here the files go into the game:
1. Copy ui/frm_wbot.xml and ui/frm_wbot.lua into the client's ui/ folder.
2. Add this line as the LAST <File .../> entry of ui/ui.xml (it must load after chat_ex.xml):
       <File Name="frm_wbot.xml" />
3. Every time the game starts, run WBOT.bat. In game, type -wbot.

Use
---
Type -wbot (or -bot, once the window is loaded) in chat. The command is handled by the client and is
not sent to the server.
- Skill keys: main hotkey bar keys, in order, e.g. 1234 (key 0 = slot 10).
- HP / MP potion (fight): potions usable in combat, hotkey + "below %".
- HP / MP potion (rest): "wait" potions (e.g. Healing/Mana Potion lvl 7, +HP/MP per second for 15 s, stopped
  when you move or are attacked), hotkey + "below %". Leave the hotkey empty to disable.
- Back to fight at %: while resting, the bot waits until HP and MP (the ones with a rest hotkey) reach it.
- Hunt radius: distance from the spot where you pressed Start.
Press Start where you want to hunt.

What it does
------------
- Targets the nearest enemy with the game's own TAB logic (event "TargetNearestEnemy").
- Skill rotation: after each key it waits for that skill's cooldown to start (max 2.5 s,
  WBOT_ESPERA_SKILL), then tries the next key, skipping skills still on cooldown.
- Normal attack when no skill is ready.
- HP/MP fight potions by threshold (at most once per second each).
- Rest mode: with no living target and HP or MP below the rest %, walks back to the start spot, stands still and
  uses the rest potions (again only after their 15 s, WBOT_EFEITO_DESCANSO) until "Back to fight at %". If HP
  drops while resting (a monster attacked), it fights back first (8 s without resting, WBOT_REVIDAR).
- On Start, before the first attack: if HP or MP (the ones with a rest hotkey) is below "Back to fight at %",
  it rests first.
- Leaves the target and walks back (auto path) when it goes beyond the radius.
- Switches target if the current one takes no damage for 20 s.
- Stops when you die. Settings are saved per character.
- "Ext." button: opens a 6x5 grid next to the window. Drag items from your bag into it (the item stays in the
  bag; only its type is saved). While the bot is ON, any item of those types that lands in a NEW bag slot is
  deleted right away (the pet picks loot on the server, so the client cannot skip it). Right-click a slot to
  remove it. Items that stack into a pile you already had are not deleted.
- "Keep" table (below the "Ext." grid): rows Armor, Belt, Armguard, Kneepad, Boots, Cuff, Ring; columns
  W (white), G (green), B (blue), Gd (golden). Checked = kept, unchecked = deleted when it lands in your bag
  while the bot is ON. Everything starts checked. "Plus" colors have no box and are always kept.
  Amulets go by number of stats: 1 (white/green), 2 (Con + 1 resist) and 7 (Con + 5 resists + Max HP%).
  The 7-stat one is found by counting the element resists in the item text (4 or more).
- "Fay (team healer)" (checkbox above Start) opens a panel on the left. Team = you + up to 4 members
  (same data as the team frame). To cast on a member the bot targets him and presses the key; when done it
  presses TAB (nearest enemy).
  * Team buff (Robust Spell) + Buff key: any member (you included) without the Robust Spell effect
    (effect 424, +HP) gets the buff. Out-of-range members are tried again every 6 s.
  * Heal at HP % / Heal keys / Heal until HP %: when someone drops below the first %, the bot heals the one
    with the lowest HP until he reaches the second %. Heal keys rotate like the skill keys.
    Switch below %: while healing, if another member drops below it, the bot switches to him.
  * Super skill key / Members (2-5) / below HP %: used when at least that many members (you included) are
    below the %.
  * With Fay on and Skill keys empty, the bot does not hunt: it only takes care of the team.
  * Heal nonstop: shows the Team table (Yourself, First, Second, Third, Fourth = the order of the team
    frame; only one can be checked). Order every cycle: super skill -> normal heal rules for the whole team
    (Heal at / until / Switch below) -> team buff -> heal the chosen one. So the bot leaves the chosen one
    when someone else needs heal or buff, and comes back to him right after.
  * Start Fay only: starts just the Fay part (potions, buff, heal, super skill). No hunting, no walking
    back to the start spot, no looting. Any Stop button stops it.
- "No Auto Loot" checkbox (check it when you have no Auto Pick pet, or turn the pet Auto Pick off): after a kill the bot opens the body itself (the same
  request as clicking it), loots gold and every item that is NOT in the "Ext." grid (compared by icon and name)
  and closes the loot window. Blocked items stay on the ground. Gives up on a body after 3 s without a list or
  10 s in total (WBOT_LOOT_ESPERA / WBOT_LOOT_MAX).
- No looting: let your pet do it.

Settings in frm_wbot.lua
------------------------
  WBOT_NIVEL_MIN = 0      minimum GM level (uiGetMyInfo("Authority")) to use the bot.
                          0 = every player (default in this package); 9 = GM only.
  WBOT_ESPERA_SKILL = 2.5 max seconds to wait for a skill to fire before moving on.

Server side
-----------
The automatic anti-robot questions stop the bot. To turn them off, set
AutoAskFlag = 0 in local/common/config/anti_robot.lua on the game server
(GMs can still ask manually).

How the patch works
-------------------
TAB raises the local event "TargetNearestEnemy". wbot_client.py hooks uiSendTestEvent (unused by the game UI):
when the text starts with "TargetNe" it raises that event the same way uiSkill_NormalAttack raises its own.
Any other text follows the original code.
  Nimbus:   uiSendTestEvent 0xC38BC0, event 0x1340450, manager 0xA54A20 [vt+0x4C], raise 0xA5CA60
  Official: uiSendTestEvent 0xBE90E0, event 0x1136780, manager 0x9EA8B0 [vt+0x5C], raise 0x9F4CA0
Official only: uiChatSendChatMessage is hooked so "-wbot" loads ui/frm_wbot.xml with the "ui pushstring"
path (XML doc / ParseString / UI manager), with "enable same name" on. The loader treats the first XML node
as a widget, so everything goes inside one container widget (wbWBot); the Lua is loaded with dofile().
13,127,680-byte build: uiSendTestEvent 0xBF52D0, event 0x1145EF0, chat 0x93ED40, UI loader 0xC92F60.
Open body: uiSendTestEvent("WBOTV<id>") sends EV_C2S_ViewDropItem {'d', id} like the body-click handler
(Nimbus 0x12415F8/0x423D8A/0xA94E70, official 2023 0x105FB98/0x8829A0/0xA65990, 2026 0x106F230/0x88C680/0xA71B80).

Known limitations
-----------------
- In PK areas TAB may select a player.
- No resurrect / return after death, no buff keys yet.
- The radius uses map coordinates; 40 is a starting value.
