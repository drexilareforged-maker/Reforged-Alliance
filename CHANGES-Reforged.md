# FA-Remaster fork: changes

Our fork of FA-Remaster (MIT, upstream commit 7fd310d, 2026-11-27). Upstream's LICENSE is kept in `src/LICENSE`.

- `src/`: the fork's source. Every change is marked `[supcom-fork]` in the code.
- Upstream copy, never edited: `engines/fa-remaster/7fd310d/src/FA-Remaster-7fd310d3b8cc76e04d9be6d7e7664119e05e07d5`
- `fork.patch`: the whole diff against upstream. Regenerate it with `py -I tools/forkdiff.py` after every change.

## Rules for every change

1. **Same game.** The fingerprint must stay identical to upstream on both gates, at 16 threads, at 1 thread, and with shuffled turns (`MOHO64_PAR_CHECK=shuffle`):
   - **G1**, an AI game: `bench/run-gate.ps1`, four AIs on Seton's Clutch, 4,000 beats.
   - **S1**, the stress battle: `bench/run-faremaster.ps1 -Fingerprint`, 10,000 units.
2. **The gate must reach the change.** A zone count in `sim.log` proves it.
3. **Measured faster.** Alternate runs of upstream and the fork, three pairs, at 50,000 units in parallel order. All three pairs must favour the fork.
4. **Keep the record here:** what changed, the gates, and the timing.

## Builds

| Build | moho64.exe SHA-256 | Changes |
|---|---|---|
| upstream 7fd310d | 6b92059a... | none |
| fork-opt1 | fe652edd... | instrumentation, opt 1 |
| fork-opt3 | 49e4b31b... | instrumentation, opts 1 to 3 |
| fork-opt5 | e35fbca9... | instrumentation, opts 1 to 5 |

The game, `build-ui/moho64ui.exe`:

| Build | moho64ui.exe SHA-256 | Changes |
|---|---|---|
| ui-1 (2026-11-27) | not recorded | opts 1 to 5 |
| ui-2 (2026-11-28) | 8075b4fd... | opts 1 to 5, Save no longer hangs |
| ui-3 (2026-11-28) | 35afcca6... | plus the dragger key fix; area reclaim (Lua files, read at start) |
| ui-4 (2026-11-28) | aad8a7ed... | plus `moho.UIWorldView:LeftClickOrder`, so the area box takes the press (game fix 2c) |
| ui-5 (2026-11-28) | 0cf12435... | plus the score screen's moments found as the game is played, and no start-up wait on a direct launch (game fixes 3 and 4) |
| ui-6 (2026-11-28) | f686026b... | plus the last game's replay kept before the next game writes over it (game fix 5) |
| ui-7 (2026-11-28) | 14ae5620... | plus `--replay <file>`: a replay played at once (game fix 6) |
| ui-8 (2026-11-28) | 55c67c13... | plus paused beats at ten a second in a local game, one a frame at most (game fix 7) |
| ui-9 (2026-11-29) | e403fb08... | plus `--open lan` and `--join <address:port>`, for the launcher's Multiplayer page (game fix 8) |
| ui-10 (2026-11-29) | 6e3f8e51... | plus the lobby's version check: program, game code, our scripts, the map and the mods matched before a launch (game fix 9) |
| ui-11 (2026-11-29) | 4bbf64cc... | plus real saved games: Save writes the game so far, Load (and `--load <file>`) continues it live (game fix 10) |
| ui-12 (2026-11-29) | e1f09b1c... | plus the unit views refilled in place: the interface's per-beat unit refresh 34% cheaper at 50,000 units (opt 6) |
| ui-13 (2026-11-29) | 194f0496... | plus the renderer's unit listing at 50,000 units (opt 7) and the latency limiter on fast screens and full screen (render fix 1): 50,000 units 8.4 â†’ 21â€“22 FPS at 2560x1440 |
| ui-15 (2026-11-29) | 6480100a... | plus the beat's sounds decided without whole unit views, and the interface's store walked and swapped (opt 9): 50,000 units at real time in the window, 15.3 / 15.6 FPS full screen |
| ui-14 (2026-11-29) | be22264c... | plus the frames' upload pages let go of (render fix 2: 18.6 â†’ 5.7 GB at 100,000 units) and the beat's copies for the picture and the interface made faster and on the sim's workers (opt 8: the game's speed in the window at 50,000 units 0.55 â†’ 0.75â€“0.82) |
| ui-16 (2026-11-30) | 0b274a72... | plus spectating: a game the player watches from its start, his source set, its save continued with him watching on, and a note on how to switch views (game fix 11) |
| ui-17 (2026-11-30) | 986d4ae5... | plus the launcher's link for online games: `--gpgnet`, GpgNetSend, the launcher's lobby commands, peers named by the launcher (game fix 12) |
| ui-18 (2026-11-30) | 986d4ae5... | the same program; our lobby script waits for a slow first version check (game fix 13) |
| ui-19 (2026-11-30) | 4983f714... | plus the units' wear and dirt watched on worker threads (opt 10): 50,000 units 18.1 / 18.2 FPS at real time |
| ui-20 (2026-11-30) | 46de1a19... | plus the renderer's unit listing and the wear's looks on worker threads, deep tracks by kind, the frame's units blended on the workers, the effects' unit lookups (opt 11, first part): 50,000 units 23.8 / 23.4 FPS at real time |
| (source, not staged: 2026-12-01 evening) | (the program as ui-30's) | the Reforged AI's new core for Advanced and Extreme: a fair threat map (`ui/data/reforged/threat.lua`), the land army's scored jobs and each unit's own orders five times a second (`command.lua`: focus fire, kiting, the hurt sent back for repair, squads breaking off), the engineers' scored choice of extractor, field or rock; its settings tuned by `tools/ai_tune.py` |
| ui-37 (2026-12-02) | a9354410... | rejoining a battle under way (game fix 29): the player's game catches up from the battle's replay while the others play on, the lockstep lets them back in at a beat every game agrees on, the AI hands their army back; hotbuild keys and the build icons' keys, the mass markers' size (game fix 28); the Reforged AI as ui-35's (v3) |
| ui-38 (2026-12-03) | 7f0468dd... | orders for a factory's queued units (game fix 31): Alt and a left click on a queued item, then clicks on the ground, give that item's units their own orders in place of the factory's; the engine of game fix 30 (the AI's slow parts in C++); the Reforged AI as ui-35's (v3) |
| ui-39 (2026-12-03) | bab6a206... | Alt and a right click on a queued item adds one more at the queue's end as an entry of its own (game fix 32), so each can be given its own orders; the Reforged AI as ui-35's (v3). Promoted to the playable build on request |
| ui-40 (2026-12-04) | ac2e41bb... | ui-39's game with the Reforged AI v4 as the ladder tests it (the threat map, the army's scored jobs and unit-by-unit orders, the engineers' scored choices, the tuned values, the commander kept behind the base, and rounds 1 to 6's keeps; its slow parts in C++), the strongest we have measured against M28 (median defeat 29:19 over ten games on Seton's Clutch; v3's games there ended at 13 to 23 min); the round 7 to 13 code (the economy modules, the calculator's opening, the fight simulator's gate, the defence graft) in the files but switched off; the engine's `ReforgedFast.Battle3` (the fight simulator) added. Promoted to the playable build on request |
| ui-41 (2026-12-05) | da70395c... (the release engine, with the scripts' sandbox) | the Reforged AI's development line as scoreboard dev3 measured it (staged from work/ai-ladder/snap-rel41 = snap-dev3 with the interface layer below, release.ps1 -From): adjacency for every structure (the game's own bonus tables read at run time), reclaim (own wrecks first, fields by value), the live economy calculator (budgets by income, extractor and factory upgrades), small-map play (army first against an early rush), the siege answers (spotters first; Aeon umbrella and duel group; UEF set), rounds 7-13 economy and defences (Advanced and Extreme; the lower levels as ui-40); the game's own classic AIs listed again after ours (the lobby's AI list keeps the game's list, ours first); the Key Bindings import from another client's profile removed; the launcher's messages for the battle's display kept for it when the menu's loop reads them first (a server notice sent as the battle began was dropped); game fix 33 (the UEF factories' pause). **Scrubbed** (tools/release_scrub.py, run by release.ps1 -Stage): no comment in the build's scripts, no file serving another script set, the few names of the reference AI renamed; 0 mentions left. Against the reference AI on Seton's Clutch median defeat 29:30 over ten games (ui-40 29:19); against the Rush AI 3 of 4 alive at 40:00 on SCMP_007/016. Promoted on request (the release of ui-41 approved) |
| ui-42 (2026-12-06) | da70395c... (ui-41's release engine, unchanged) | ui-41 with one fix to the Reforged AI's lower levels (Novice, Apprentice, Intermediate share a plain path): Intermediate built no extractor in 6 games of 10 in the AI matrix (tools/ai_matrix run-1), the live game's too. Cause: the factories wanted followed the momentary mass income; a reading of +5 at 0:47 with no extractor made it begin a second factory on the opening's store, and at +1 after it no build finished for minutes, so no engineer came free for an extractor. Now the lower levels size their factories by their extractors' income, as the higher levels do since v3, and a mass stall with energy in store no longer asks for generators. Staged from work/ai-ladder/snap-rel42 = snap-rel41 with that change (ui/data/reforged/ai.lua WantedFactories, NeedPower); the sim fixes and mods unchanged since ui-41 |
| ui-43 (2026-12-06) | c1a52c08... (the release engine with the interface scale) | the interface scale (Options > Interface Scale 100-250%: the original's layouts drawn bigger with sharp text, the mouse pointer, both heads, the minimap at the window's pixels; maui/interface_scale.h, draw/scaled_target.h, maui/scaled_world_source.h); Reforged or Vanilla (the lobby's ReforgedMode: Vanilla leaves out every Reforged addition, the engine's fixes kept; ui/data/reforged/mode.lua and the data/fixes-stock hooks); the campaign from the launcher (/campaign new|continue|select, ui/data/stock/hook/lua/ui/uimain.lua) and the original's briefing working again (the FAF-era briefing hook emptied); the lower AI levels' light reclaim and navy on ui-42's AI. Staged from work/ai-ladder/snap-rel44 (the source's ui/data with snap-rel43's AI + the navy) |
| ui-44 (2026-12-08) | b8118536... (the release engine with the stealth veil fix) | the stealth veil only on units that have stealth: the original game's scripts switch every intel kind on for every unit (Unit.lua SetupIntel, EnableUnitIntel(nil)), and the veil read that switch alone, so every unit of the player's side wore a shimmering cyan veil and outline after the warp-in (sim_view.h UnitView::stealthOn: its blueprint has it and it is on; render/sim_frames.cpp intelOn from it). Scripts and AI as ui-43 (snap-rel44) |
| ui-45 (2026-12-08) | 40347f55... (the release engine: ui-44's stealth veil fix and moho64ui_IsGameHost) | the score panel and spectating (a report): the armies' lines keep one order, by team then army number (by score they changed places every second, "like a Christmas tree"; Reforged games, Vanilla keeps the original's); the clock is the original's line again and the game speed got a line of its own at the top of our score board, the speed asked for and the real one ("Game speed +10  Real +6", the real one green, yellow or orange as it keeps up; shown with the board turned off too; in the clock it ran under the unit count, and the first staging's small "Real speed" header went unseen, reported as the real game speed gone); a watcher (an observer, or a player watching on after defeat) clicks an army's line to look through it and the Observer line for the whole map again (the original does it in replays only; FAF's list did it before the move to the original's scripts); a watcher's unit count is every army's together, an army looked through its own; the pause button for a watcher who hosts (local games, and a network game's host by the new moho64ui_IsGameHost); the spectating note no longer fails at every frame (the original's announcement needs a control to grow from); our board hides its unused rows after showing itself (they came back); our board keeps left of the original's commander and idle-unit icons when it reaches down to them (in a 4v4 it covered the commander's icon); the Observer line and the speed slider refuse the score panel's Show while a player plays (re-staged the same day: the first ui-45 drew them over the player's own line); snapshot work/ai-ladder/snap-rel45 = snap-rel44 + score.lua, tabs.lua, gamemain.lua hooks, reforged/hud.lua |
| ui-46 (2026-12-08) | a002b892... (the release engine: ui-45's + the art mount) | the Fatboy's new model, made by a community member in Blender and converted here: `src/data/art/units/uel0401/` holds the unit's meshes (lod0 51,576 triangles, 98,248 vertices, SCM version 6 = 32-bit indices; lod1 6,188 triangles), its skeleton (the original's 82 bone names, order and parents, the blueprint and the unit's script name them; every bone placed on the new model: the four triple-barrel turrets, the barrels' pitch bones and muzzles at the barrel tips, the riot guns at the front pipes, the build bone inside the back), its build animation (the rest pose, the original's 14.37 s) and its textures (albedo 2048 DXT1, spec/team 1024 DXT5, normals 2048 DXT5; lod1 512/256), under the original's file names. `src/script/mount.cpp` [reforged-art]: MountFromInitFile mounts `<program>/../data/art` (or `<program>/data/art`) at / before the init file's folders, so its files win (the first mount wins) in every program that mounts the game (the game, the simulation's tools, the replay timeline's scan); none there, nothing mounted. The simulation poses the new bones (muzzle places differ from the original's), so players need the same build (the lobby's version check) and replays of older builds with a Fatboy will not play back the same. `tools/release.ps1` copies data/art; `tools/opensource_pack.py` leaves it out until its maker agrees to publication. Checked on the dev build and the staged build (windowed test games, tools/reforged_tests.ps1 -Test fatboy_picture.lua): drawn with team colour, the turrets turn and fire from the barrels (four bots killed), the riot guns at the front, the shield, built tanks roll out 1.6 units behind the hull and drive off. Gates not run: the change adds files and a mount, and the G1 game has no Fatboy. Scripts and AI as ui-45 (snap-rel45) |
| ui-47 (2026-12-08) | 09dc0047... (the release engine: ui-46's + the two fixes below) | three reports from a player before the next update. The selection box: a unit is in it when its middle OR the place it stands at (where its icon and health bar are drawn) shows inside; before, only the middle of its model's box counted, so a box over a commander's lower part passed him by (render/world.cpp World::UnitsIn [boxsel]; ui/tests/box_select.lua: the lower part, the middle, beside him; it failed before the fix). The UEF gauss shells (the Striker, the Pillar, the UEF ships: TDFGauss01's two trails): the hairline trail gauss_cannon_polytrail_01 (0.016 wide, 0.45 s) is no longer drawn as a hot tracer, whose least width of a pixel and heat made it a bright yellow line some 11 map units long behind every shell (a column of tanks joined them into one beam); it is drawn as its file says, never under half a pixel wide and dimmed by what it lacks in width, a smooth faint streak; the short wide _02 stays the shell's glowing tracer (render/ribbons.cpp ReadKind/Lay [tracerhair]; seen in windowed captures, ui/tests/shells_picture.lua). Our own panels on the original game's scripts, which lack FAF's helpers they were made with: the replay timeline failed to load in every replay ("Error importing /lua/ui/controls/ninepatch.lua"), the report's question, the photo mode, the command palette and the radial ping failed as they opened. Now: our own nine-patch (ui/data/lua/ninepatch.lua: NinePatch, PanelFrame, DialogFrame), stock-layer hooks adding LayoutHelpers.ScaleNumber/InvScaleNumber and Tooltip.AddControlTooltipManual (ui/data/stock/hook/lua/maui/layouthelpers.lua, ui/game/tooltip.lua), our own input dialog for the report, the original's small button for Take Photo, the key action names from keydescriptions, the ping's own army from GetArmiesTable, FAF's escape stack used only where it exists (ui/tests/panels_stock.lua: 17 checks, no script warnings). Snapshot work/ai-ladder/snap-rel47 = snap-rel45 + those interface files; AI as ui-45/46 |
| ui-48 (2026-12-08) | 09dc0047... (the release engine, as ui-47) | the Reforged AI out for now (requested: the Reforged AI out for now, after crashes in long games, and back once fixed): the build's ui/data holds reforged/out.lua, so data/fixes-stock's aibrain.lua plays the game's own AI for every Reforged key (Novice easy, Apprentice and Intermediate medium, Advanced and Extreme adaptive), from any launcher, rehost or resume, and lets no AI take over a player who leaves (the game's own rule: the army is defeated; with Share on Defeat its units go to a teammate); the game's lobby lists only its own AIs (aitypes.lua hook). The development source has no out.lua. The Fatboy model credited to its maker, mochegonni (data/art/CREDITS.txt). Checked: an AI-against-AI game keyed Reforged Intermediate against Advanced played to a win at 18:25 by the game's own AIs, no Reforged AI started; online_test -LeaveAt 150 (the leaver's army defeated at tick 155, the host plays to 850, 11 ok each); -Rejoin equal over 1,122 beats (the rejoined player has no army, as expected). |
| ui-49 (2026-12-09) | 6534cc84... (the release engine: ui-48's + game fix 34, built from a frozen copy of the source) | game fix 34 (below): the crash of a player's game of 2026-12-08 08:34, which could close a long game with any opponents. A debris shell's launcher that is no unit is now kept until its last shell is deleted. The scripts are ui-48's (the Reforged AI still out). Checked: every beat's fingerprint equal to ui-48's engine to tick 12,000 in both orders (8 classic AIs, Seton's Clutch); with the dead-object trap, ui-48's engine faults at tick 1557 and ui-49's plays 3 maps to 30:00; without it, ui-48's engine crashed in 1 of 3 games at the own address and ui-49's played 7 of 7 to 30:00; the game keyed Reforged played by the classic AIs; online_test -LeaveAt 150 and -Rejoin as ui-48's; app_test 108 ok. |
| ui-50 (2026-12-09) | d6319768... (the release engine, built from a frozen copy of the source, `work/r17/src-ui50`) | ui-49 + game fix 35 (No Rush holds: orders, factory rallies, patrols and weapons outside the circle are refused until the timer ends), round-17 ports 1–3 (smoother games with AI players: CanPathTo without the search where its answer is known, the battle predictor without allocations, the sound bookkeeping by halving), game fix 36 (opening the minimap no longer crashes the game), and the hotkey presets (Options → Interface → Hotkey Preset or Key Bindings (F1): Original, Reforged (Alt) as before and the default, Reforged (single key: E extractor, R power, F land factory and so on, Shift queues five), any action or build family on any key; `ui/data/reforged/hotkeys.lua`, hooks of keymapper, keyactions, keydescriptions, options, construction and the key bindings dialog). The scripts are ui-48's plus the presets' eight files (the Reforged AI still out). Checked: every beat's fingerprint equal to ui-49's engine with No Rush off (12,002 of 12,002 lines in both orders); with the dead-object trap 3 maps to 30:00 and without it 2 more games, no crash; the No Rush test 12/12 and 20/21 in both modes (the known coarse wreck check); the reported 4v4 lobby 6,000 ticks with 0 beats over 100 ms; reforged_hotkeys 112 ok (17 in Vanilla), reforged_qol 41 ok, reforged_features 36 ok and 1 known miss of the released layout (also on ui-49; 37 ok without `reforged/out.lua`); minimap_open 12 ok twice in a live window; the game keyed Reforged played by the classic AIs; online_test -Direct and -Rejoin as ui-49's; app_test 108 ok. |
| ui-51 (2026-12-09) | 4fff6661... (the release engine, built from a frozen copy of the source, `work/r17/src-ui51`) | ui-50 + game fixes 37 (shot trails start at the muzzle and keep their own width), 38 (the birds and the grass at a tank's scale, Options rows Birds and Grass), 39 (each commander upgrade tab lists its own slot's upgrades again; scripts), 40 (the idle engineers button), 41 (a wreck, a rock or a tree reclaimed by pointing at what is drawn), 42 (the reclaim labels no longer slow the game) and 43 (the Fatboy's model a player's choice, the original's by default), the main menu's Skirmish opening its lobby again (two stock hooks), and the Reforged AI back as round 17 step 2a left it (`work/ai-ladder/snap-r17a5`'s AI files and its three stock hooks: the `sim/Unit.lua` guard, `effectutilities.lua` and `ai/aiattackutilities.lua`; fix 42's `reclaimlabels.lua`; `reforged/out.lua` gone, so its four levels and the AI takeover are back). The scripts are `work/ai-ladder/snap-rel51`. Checked: every beat's fingerprint equal to ui-50's engine with ui-50's scripts (12,002 of 12,002 lines in both orders, the lua= field left out); the Fatboy battle the same game under Original and Community (1,807 of 1,807 lines headless, 1,808 of 1,808 shared lines in a hidden window); fatboy_choice 24, 24 and 12 ok, 0 failed, on the staged build too (its "display models" line under Community only); upgrade_slots 225 ok in 5 runs; idle_engineers 47, 40 and 45 ok; the trails: Strikers 0 odd rows of 783, the UEF sweep 0 of 15,873, Seraphim T1 artillery 2-4 odd of about 1,750 in a game with the allied Reforged AI playing (one shell's path at tick 108; 0 of 1,626 and 0 of 1,899 on the same engine with the AI out, its sharpest turn 18 and 8 degrees, as fix 37 measured); birds_grass 19, 4 and 4 ok; reclaim_hover 46 ok and reclaim_labels 38 ok at 100% and 200%, and with the labels on, 5,967 frames checked against a full redraw, 0 unlike; minimap_open 12 ok twice; box select 5 ok twice; lobby_import 7 ok (the Reforged levels first in the AI list, then the classic AIs) and lobby_open 2 ok; options_tabs 64 ok and 1 known miss (Video's rows, also on ui-50); on the release exe: No Rush 0 failed in both modes, the reported 4v4 lobby 6,000 ticks with 0 beats over 100 ms (the longest 88.7 ms), reforged_hotkeys 112 ok (17 in Vanilla), reforged_qol 43 ok, reforged_features 37 ok; eight Reforged AIs of every level to 12,000 ticks in both orders on the ordinary build and once on the staged release exe (the same game beat by beat as the ordinary build's): 0 crashes, 0 errors of the Reforged AI or our fixes, 1 known error of the game's own scripts in the same game (defaultunits.lua(1621), a build animation on a unit already destroyed; rare, not mended yet); the AI matrix, 20 games over every level, 1v1 and 4 or 8 armies, on SCMP_007, SCMP_009 and the water map SCMP_020: 0 crashes, 0 script errors of any kind (its behaviour gate, round 17's bar for the AI's play, not met at several levels); with the dead-object trap 3 maps to 30:00 and without it 2 more games: no crash, 0 script errors; online_test on the staged release exe with sc64-online of launcher 0.17.0 and server 0.7.1: host and join 11 ok each and equal over 447 beats; a player who leaves at tick 155 taken over by the Reforged AI (6 units after a minute); the rejoin 11 ok in all three games, equal over 154 and 1,122 beats, the army handed back; app_test 327 ok (launcher 0.17.0) and the playable 0.16.5 launcher 108 ok against server 0.7.1. |
| ui-52 (2026-12-09) | c848a78a... (the release engine, built from a frozen copy of the source, `work/flowfield/rel51/src` = ui-51's `work/r17/src-ui51` with the flow-field work merged in) | ui-51 + the flow-field testing option (Skirmish → Performance → Pathfinding: Classic, the default, or Flow Fields (experimental): a group move of 8 or more units shares one flow field; flow-field version 2; in Skirmish only, and the engine plays classic pathing in any game with more than one human army and in a one-core (original beat order) game, each with a log line; the flow test switches compiled out of the release engine) and the main menu's Skirmish lobby's Game Options mended (the Reforged and Remastered options had no `pref`, so the stock dialog stopped with "table index is nil" in prefs.lua, and Length of Day's plain-text values stopped the dialog itself in mapselect.lua; scripts only, the stock hooks `lobbyOptions.lua` and `tooltips.lua`). The scripts are `work/flowfield/rel51/scripts` (`snap-rel51` + the three lobby files). Checked: a classic game is every beat the same as on ui-51 (4 classic AIs, SCMP_009, seed 52, 6,000 ticks: 6,002 of 6,002 fingerprint lines equal on the live ui-51, the staged ui-52 and the merged build with the scripts before the lobby fix; the merge's own proofs: march 12,048, formcross 12,043, a player's replay 24,324 and a ui-51 AI replay 9,833 ticks equal to ui-51's dev build); flow fields the same game at 16 threads and at 1; the lobby test on the live ui-51 43 ok and 10 failed (eight options' OK and the dialog), on ui-52 84 ok and 0 failed (the dialog made 20 of 20 times, all 20 options changed and kept); lobby_pathing 16 ok (single player) and 6 ok (multiplayer, no option), lobby_import 7 ok, lobby_open 2 ok; the launcher 0.17.1 driven as a player would on the staged build: 43 ok, 0 failed (the option in Skirmish with Classic preselected; a Flow Fields battle plays flow fields, Classic plays classic, one core plays classic with its line, Vanilla offers and sends nothing; an online lobby shows none and its setup and session carry none); No Rush 0 failed in both modes; the reported 4v4 lobby 6,000 ticks with 0 beats over 100 ms (the longest 91.2 ms); reforged_hotkeys 112 ok (17 in Vanilla), reforged_qol 43 ok, reforged_features 37 ok; fatboy_choice 24, 24 and 12 ok; eight Reforged AIs of every level to 12,000 ticks on the staged release exe: 0 crashes, 0 AI warnings, the one known error of the game's own scripts (defaultunits.lua(1621)), and the same game every beat as on the live ui-51, its error too (12,002 of 12,002 fingerprint lines); app_test 327 ok, 0 failed (launcher 0.17.1). |
| ui-53 (2026-12-10) | 40980a7f... (the release engine, built from a frozen copy of the source, `work/r17/rel53/src` = ui-52's `work/flowfield/rel51/src` + game fix 44) | ui-52 + game fix 44 (below): a mod's own sound banks are found in its own `sounds` folder, so Total Mayhem (Reforged edition)'s weapons and explosions are heard. The interface's sound only; the scripts are ui-52's. **Checked:** the same game as ui-52 beat for beat (an 8-AI sandbox game with the world drawn, 12,000 beats, and 4 AIs on SCMP_009, 6,000 beats: every beat's state equal, the Lua heap figures aside as always; the second file byte for byte); the release checks as ui-52's (hotkeys 112 ok, in Vanilla 17, QoL 43, features 37, the Fatboy choice 24/24/12, No Rush in both modes 0 failed, the reported 4v4 lobby 0 beats over 100 ms, longest 88.9 ms); the Total Mayhem edition's load test (205 of its units made, 762 weapons, 0 script errors) in both modes: 0 "no such sound bank" warnings (22 on ui-52's engine), 526 cues played (458). |
| ui-54 (2026-12-10) | 3db56b8b... (the release engine, built from a frozen copy of the source, `work/r17/rel54/src` = ui-53's `work/r17/rel53/src` + the engine, icons and lobby patches of `work/rep1210`) | ui-53 + fixes from players' reports (below): game fixes 45 (Aeon buildings rise out of their pool while they are built), 46 (SACUs assist a factory or a building, alone or in a group), 47 (a slide manipulator knows when it is destroyed), 48 (strategic icons grow with the screen, up to 300%, drawn sharp), 49 (the Stop key stops), 50 (Cheats in Skirmish, Off by default), 51 (an online game never has cheats; and server 0.7.2), 52 (the LAN screen opens when a maps folder holds a map the game can't read, and says why when it can't) and 53 (the LAN lobby's version check runs); a fourth hotkey preset, Hotbuild; and When a player leaves: A teammate takes over. **Checked:** the same game as ui-53 beat for beat (an 8-AI sandbox game with the world drawn, 12,000 beats, and 4 AIs on SCMP_009, 6,000 beats: every beat's state equal, the Lua heap figures aside as always); the release checks as ui-53's (hotkeys 112 ok in a game without cheats, in Vanilla 17, QoL 43, features 37, the Fatboy choice 24/24/12, No Rush in both modes 0 failed, the reported 4v4 lobby 0 beats over 100 ms, longest 70.7 ms); each fix's own tests on this build (cheats on 22, off 13 refused; a teammate takes over online 28/11/11, equal over 1,122 beats; online cheats refused 19/19/13; SACUs 8/8 in a mixed group; icon sizes at 1080p, 1440p and 4K; the hotbuild layout 112; LAN: equal versions play together with equal fingerprints, a different version is refused, 8 failure paths each give a box or open); two launchers 0.18.1 on a desktop of their own, 352 checks, 0 failed; an online game with a rejoin, 11/11/11. |
| ui-55 (2026-12-10) | 3db56b8b... (the program as ui-54's) | ui-54's changes (players' reports of 2026-12-10), released with launcher 0.18.2. **Checked:** the same game as ui-54 beat for beat (4 AIs on SCMP_009, 6,000 beats: the fingerprint file byte for byte equal, 6,002 of 6,002 lines); the hotbuild layout 112 ok and the hotkeys 112 ok in a game without cheats (two runners), 0 failed; two launchers 0.18.2 on a desktop of their own, 352 checks, 0 failed. |
| ui-56 (2026-12-10) | 3db56b8b... (the program as ui-55's); build-ui/dxcompiler.dll 7ddf336d... | ui-55 with the shader compiler in the game build: the DirectX Shader Compiler 1.9.2609 (`build-ui/dxcompiler.dll`), built by the Reforged project from Microsoft's open-source code (github.com/microsoft/DirectXShaderCompiler, tag v1.9.2609, commit 01b62ad4, unmodified; University of Illinois/NCSA Open Source License), its notices in the build's `licenses` folder; released with launcher 0.18.3, which no longer fetches the compiler. **Checked:** the same game as ui-55 beat for beat (4 AIs on SCMP_009, 6,000 beats: the fingerprint file byte for byte equal, 6,002 of 6,002 lines); every shader the game compiles (1,096 compile jobs, Direct3D 12 and Vulkan) byte for byte the same as with Microsoft's release of that version; a start on a desktop of its own: DXC 1.9.2609.5 loaded from beside the program, 397 shaders compiled, none by FXC; the hotkeys 112 ok three times, 0 failed; two launchers 0.18.3 on a desktop of their own, 352 checks, 0 failed. |
| ui-57 (2026-12-11) | 3db56b8b... (the program as ui-56's); build-ui/dxcompiler.dll 7ddf336d... | ui-56 + the Reforged AI's adjacency at every level (scripts only: `ui/data/reforged/ai.lua`, `eco/power.lua`, `eco/upgrades.lua`). Novice, Apprentice and Intermediate now place their buildings for the game's adjacency bonuses, as the top levels did: power generators beside factories, radars and missile defences (factory exits kept free), mass storages by tech 2 and tech 3 extractors, energy storages by the strongest generator; the commander's first tech 1 generators stay in the base's rings. A touching place is taken only near the place the base's ring gives and where none of the AI's own land units stand, so engineers are walled in less often; Advanced and Extreme keep their new buildings by the same two rules. **Checked:** factories with a touching generator at 10:00, Apprentice 52 of 85 and Intermediate 78 of 117 (none before); AI-against-AI games at every level within the noise of the build before (38 games at the lower levels, 40 pairs at Advanced and Extreme), 0 script errors; no cost in beat time (8 Advanced AIs, 24,000 beats, no beat over 250 ms); one 10:00 game a level on the staged build, 0 errors; the hotkeys 112 ok three times; two launchers 0.18.4 on a desktop of their own, 352 checks, 0 failed. |
| ui-58 (2026-12-11) | 3db56b8b... (the program as ui-57's); build-ui/dxcompiler.dll 7ddf336d... | ui-57 + key bindings (scripts only: `ui/data/reforged/hotkeys.lua`, `hotbuild.lua`, `ui/data/stock/hook/lua/ui/dialogs/keybindings.lua`, `ui/game/orders.lua`, `ui/game/tooltip.lua`, `keymap/keymapper.lua`, `options/options.lua`). The Key Bindings window opened from Options works (a player's report on ui-56: it took no clicks or keys); the order panel's key labels and tooltips come from the whole key map, in every preset, and change as soon as a key or the preset changes; a search field in Key Bindings (an action's name, its keys, its action name or its category; Esc clears it, or closes the window when it is empty); a Community key preset (the game's own keys as most players have them today, no hotbuild keys) and the Hotbuild preset matching the hotbuild layout players know (factory units on E, R, D and F, land units on Ctrl-D, the nearest land factory on Ctrl-Shift-D); a preset's keys for actions still to come are held by the action's name and take effect once the game has it. **Checked:** the Key Bindings window from the main menu's Options 36 ok and from a game's 40 ok; the search 46 ok in each; the order panel's keys in all five presets 2,799 ok and in a Vanilla game 313 ok; the key presets 109 ok; the hotkeys 112 ok three times, the layout 112 ok; the quality-of-life and features tests 43 and 37 ok; 0 failed in all. The same 4-AI game as ui-56 beat for beat (6,000 beats, the fingerprint file byte for byte equal), its replay played twice, both equal to the game over 6,001 ticks; one 10:00 game a level, 0 script errors; two launchers 0.18.4 on a desktop of their own, 352 checks, 0 failed. |
| ui-58.1 (2026-12-11) | 3db56b8b... (the program as ui-58's); build-ui/dxcompiler.dll 7ddf336d... | ui-58 + two fixes (scripts only: `data/fixes-stock/hook/lua/SimCallbacks.lua`, `ui/data/reforged/command.lua`). Gives between players are checked by the simulation in both modes (Reforged and Vanilla): two different armies, a sender who may command the giving army, allies only, neither side defeated, a share between 0 and 1, and only the giving army's own live units; a refused give is logged as the game logs other refused orders. The Reforged AI's script error in its raids is fixed (command.lua: a raid could end before its list of places already looked at was made); games where it never happened play the same. Tests `ui/tests/give_guard_ui3.lua` (+ the test-only `give_guard_sim.lua`). |
| ui-58.2 (2026-12-11) | 3db56b8b... (the program as ui-58.1's); build-ui/dxcompiler.dll 7ddf336d... | ui-58.1 + more requests checked by the simulation, in both modes (scripts only: `data/fixes-stock/hook/lua/SimCallbacks.lua`, one block after the give guard). Resource sharing, a request for allied victory and a draw offer act only for the sender's own army; an alliance is broken only from the sender's own army, with a real army; self-destruct toggles only living units the sender may command; a ping needs a numeric owner and a place of three numbers. A request left with nothing valid does nothing; an honest request passes unchanged. |
| ui-58.3 (2026-12-11) | 24487839... (the release engine: ui-58.2's + the shield drawing); build-ui/dxcompiler.dll 7ddf336d... | ui-58.2 + shields that hide much less of the view (engine, drawing only: `render/energy_shields.cpp`, `energy_shields.h`, `mesh_renderer.cpp`, `mesh_renderer.h`, `original_shield.h`, `world.cpp`, `world.h`, `gfx.h`, `gfx_d3d12.cpp`, `gfx_vulkan.cpp`; `ui/user/keymap.cpp`, `ui/user/user_state.h`, `ui/app/game_session.cpp`; the Options row in `ui/data/stock/hook/lua/options/options.lua`). The Remastered energy shield at rest is drawn at 0.28 of its former strength and its far sides follow the far-side setting; the plain bubble's far side and pattern are fainter; the Original look draws shields as the original game's shield effects do (near side only for Aeon, Cybran and Seraphim, a new blend mode). The flash where a shield is hit is not scaled. Options > Video > Shield Opacity (0 to 150, default 100; console `remaster_shield_opacity`), in both modes: only the picture, nothing in the simulation reads it. Measured here (pictures of one shield per faction on Seton's Clutch): the share of the ground hidden under a default shield went from 0.36/0.48/0.40/0.77 to 0.21/0.19/0.20/0.32 (UEF/Aeon/Cybran/Seraphim). **Checked** on the staged build: the 4-AI game's fingerprint file byte for byte equal to ui-56's ... ui-58.2's (8fba1734, 6,000 beats), its replay played twice identical over 6,001 ticks; shield_opacity 15/0 in a Reforged and a Vanilla game; the give guard 15/0, 3/0, 15/0; reforged_features 37/0, reforged_qol 43/0; one 10:00 game a level, 5 of 5; the launcher's app test with launcher 0.19.0 and server 0.7.4, 352/0 |
| ui-58.4 (2026-12-11) | 24487839... (the program as ui-58.3's); build-ui/dxcompiler.dll 7ddf336d... | ui-58.3 + the Watch after Defeat script error fixed, in both modes (scripts only: `ui/data/stock/hook/lua/ui/game/gameresult.lua`). At a defeat in a game that allows observers, the hook read a field the game's own `tabs.lua` does not have, and the game's strict globals stopped the rest of that moment's interface updates; it now reads it with `rawget`. The "You now watch the whole map" notice, when the view is freed, is given the score panel to open out of (it had no control and failed at every frame of its opening); with this fix alone the view stays on the defeated army in both modes, as before. Games, replays and online play are the same as before. |
| ui-59 (2026-12-12) | 9c596419... (the release engine: ui-58.4's + the ui-59 stack's engine parts); build-ui/dxcompiler.dll as ui-58.4's | ui-58.4 + the ui-59 stack (109 patches, applied in order from frozen copies). Reforged mode only, behind the mode gate: a balance pass (more than 8,000 unit and weapon values, new units on the game's own models, veterancy by mass killed, reload pauses on missile and torpedo defences); commanders (automatic overcharge, support commander presets, Shift-queued upgrades, new upgrade chains, orders held through the warp-in); orders and targeting (target priorities, distribute, copy and area attack orders, ring orders, context templates, formations, teleport cost preview, cursor rings); weapons (silo Hold Fire, allied shots pass, strategic damage rings, bombs, tactical missiles in stages, missile redirectors, falling and sinking units); mobile factories through a factory module; economy (fabricators switch off on low energy, headquarters and support factories, the Novax satellite built, assist reclaim, wreck rules, the extractor upgrade button); the interface (score board, economy bar, reclaim labels, Notify screen, nuke marker, unit panel, selection tab, fabricator panel, Scenario window, range filters, pause rules, team kill window, give confirmation, recall vote, watch after defeat, score screen tabs); chat and map painting; 31 camera and interface actions and 29 unit actions, camera options, queue and build templates, hotbuild preset. In both modes: maps added while the game runs are listed; maps with missing files are left out; blind generated maps hide their preview; Escape closes the main menu Options; a dead Options row removed; a projectile's invalid ballistic acceleration is refused (`sim/projectile.cpp`); an upgrade into a unit the army may not build is refused before anything is spent. Vanilla mode's 4-AI game fingerprint checked against ui-58.4's. |
| ui-60 (2026-12-12) | 314fa2d4... (the release engine: ui-59's + the engine items of the ui-60 stack); build-ui/dxcompiler.dll as ui-59's | ui-59 + the rest of the stack (162 patches in all, applied in order from frozen copies). Reforged mode only, behind the mode gate: weapons (each weapon's own firing cycle, beams that reveal their shooter and meet missiles, damage over time, torpedo decoys, spread fixed in world size, ground-tracking shots aimed inside the target, splitting shells' fragment counts, area shells knock trees over, units die below 1 health, aircraft in flight never stunned, the flare's own spheres, the Absolver's shield damage, the Colossus retargeting while it walks); units (water layers and vision, water speed of hover and slow amphibious units, submerged speed, the HARMS sinking, the Harbinger's personal bubble, transport seats by size, the quantum gateway's exits, the Paragon every tick, buff maximum health); building and economy (small props and trees no longer block construction and large rocks block placement, silos follow adjacency, experimental death blasts, factories killed mid-build credit the killer, structures start on Ground Fire and face the enemy, walls share damage, repair cost and rebuilding on the wreck, unfinished light defences decay, builders stop to build, build guards, upgrades keep damage, Kennel and Cybran build drones, roll-off points and engineers facing the roll-off direction, prop reclaim, falling and burning trees, extractor upgrades that follow energy); the interface (the factory queue under the mouse, weapon and armour detail in the build menu, the bomber's height under the cursor, every later upgrade stage in the build menu, idle experimental factories on the idle button, queue drag, Water Depth Indication (Gameplay, Off by default), a click on a chat line copies it, /taunt N, factional chat colours, decimals in the unit panel, a third quit button, Restart Replay asks once, Restart Session on the quit question). The engine: a placement test for props that obstruct building, a restricted build clears both queues, and new script calls (IsBuildRestricted, Unit:SetRotation, terrain height, clipboard, build site, idle factories with experimentals), each used only in Reforged mode. Vanilla mode's 4-AI game state checked against ui-59's over 6,001 ticks. |
| ui-61 (2026-12-12) | e6fcf1fb... (the release engine: ui-60's + engine batches 2 and 3); build-ui/dxcompiler.dll as ui-60's | ui-60 + the next stack lines (166 patches in all, applied in order from frozen copies). Reforged mode only, behind the mode gate: a wreck refuses another structure except its own rebuild on it (placement test, build cursor, site prop), and every unit wreck and map wreck carries the building-obstruction category; every army has at least 100 energy storage; engineers capturing one unit share the highest progress; weapons aim at a script-moved collision box; the attack approach uses a weapon range a script raised, not the blueprint's; the score board's clan tag is at most 6 bytes, as the lobby field. Tests: six test files corrected. Vanilla mode: game state identical to ui-60. |
| ui-62 (2026-12-12) | 5fe2e61f... (the release engine: ui-61's + engine batch 4); build-ui/dxcompiler.dll as ui-61's | ui-61 + the next stack lines (171 patches in all, applied in order from frozen copies). Engine batch 4: network statistics for the interface (per player ping, traffic each way, resends; no peer addresses), a Level Of Detail Extreme setting and a Bloom Intensity option row, and Sync.ResumedBy (Reforged only). Reforged mode only, behind the mode gate: a network statistics window with connection details and bandwidth views (F9 in the Hotbuild and Alternative presets); the video rows Level Of Detail Extreme and Bloom Intensity; the Game Resumed banner names who resumed; the score board shows a rating or division after the name and a slow link's ping; the AI's defeat and takeover chat lines and a 10 s per-sender rule for voice taunts; balance rows: Suthanus unpack rate 0.44, Solace bomb target check by the load-time rule. Vanilla mode: game state identical to ui-61. |
| ui-63 (2026-12-12) | 5fe2e61f... (ui-62's release engine, unchanged); build-ui/dxcompiler.dll as ui-62's | ui-62 + the next stack lines (172 patches in all, applied in order from frozen copies). Reforged mode only, behind the mode gate: a builder's build drones stay while it has an order waiting, so the next queued job keeps the same drones (they flew home while the builder walked to the next site); the second Aeon sensor shell stage keeps the ballistic acceleration and sideways speed of its first split for every later one. Vanilla mode: game state identical to ui-62. |
| ui-64 (2026-12-12) | 5fe2e61f... (ui-62's release engine, unchanged); build-ui/dxcompiler.dll as ui-62's | ui-63 + the next stack lines (174 patches in all, applied in order from frozen copies). Reforged mode only, behind the mode gate: a personal shield (the kind that covers only its unit) that is up stays up while its unit rides a transport and takes damage there as on the ground; a bubble shield still switches off when loaded, and a shield that starts up while its unit is carried goes back off; the second Aeon sensor shell stage keeps the cut factor, acceleration and sideways speed of the first shell to split, with the lift of 2 per second added last to the fragments' speed only, as the original game does. A test of the interface key actions (test file only). Vanilla mode: game state identical to ui-63. |
| ui-65 (2026-12-12) | 69dd2b32... (a new release engine: render, camera, path test and effect list changes below); build-ui/dxcompiler.dll as ui-62's | ui-64 + the next stack lines (182 patches in all, applied in order from frozen copies). Both modes: a campaign operation's armies start neutral to each other until its own save sets them, so the first mission's town is no longer razed by its own side; the "Your armies" bar shows only in network games; Unit:CanPathTo answers without its full search where the answer is certain (the same answers; the campaign freezes of mission 2 gone); a host that never draws a frame no longer keeps every effect event until memory runs out (the mission 2 crash); the camera's lowest point and the building outlines follow the water's surface; projectiles get their small marks when zoomed out (the original's rule); a radar blip not yet identified shows no range rings; the stealth glow over your own hidden units is violet instead of a shield's blue; hotbuild structure keys start at the builder's highest tier. Reforged mode only: a campaign base's engineer reclaims another unit's wreck on a site it must rebuild, then rebuilds. Vanilla mode: game state identical to ui-64. |
| ui-66 (2026-12-12) | 88837199... (a new release engine: the sim's incremental Lua collector); build-ui/dxcompiler.dll as ui-62's | ui-65 + the next stack line (183 patches in all, applied in order from frozen copies). Both modes: the incremental Lua collector (third_party/lua/lgcinc.c) no longer stalls its marking when scripts write big tables every beat: a weak table written while the collector marks waits for the atomic step instead of being re-scanned in full on every write, and a re-scan from the written-slots log is charged by the slots it looks at; dead objects no longer count as alive for a whole long cycle, so the Lua heap stays flat in long games (campaign operation X1CA_002, mission 2, to tick 37,000: up to 3.5 GB before, 0.35 GB at most now). Game state unchanged (Vanilla identical to ui-65). |
| ui-67 (2026-12-12) | 21de2efb... (a new release engine: projectile marks on the minimap, render only); build-ui/dxcompiler.dll as ui-62's | ui-66 + the next two stack lines (185 patches in all, applied in order from frozen copies). Reforged mode: the Scathis fires again (data/fixes-stock/rules/12-weapon-setup.lua: a unit weapon with both a rack recoil and a muzzle salvo delay, which the original's projectile weapon refuses at set-up, gets rack recoil 0; the Scathis's gun and the UEF mobile flak's gun had both after the balance rows). Both modes, render only: the minimap shows projectiles' marks as every world view does (a strategic icon picture, else a yellow square of the strategic icon size); the pictures (the nuke's and the anti-nuke's signs) drawn in their own colours with a 2 s glow pulse. Game state unchanged in Vanilla (identical to ui-66). |
| ui-68 (2026-12-12) | e4fac38b... (a new release engine: finer rain, merged shields, build from range); build-ui/dxcompiler.dll as ui-62's | ui-67 + the next four stack lines (189 patches in all, applied in order from frozen copies). Both modes, render only: finer rain (render/weather.cpp: a drop's streak 0.012 s of fall, half width 0.7 px, opacity 0.55). Reforged mode, render only: overlapping shields are drawn as one surface (render/energy_shields.cpp: the part of a bubble inside another bubble is not drawn, nor its bending or ground line; the light inside is the deepest bubble's). Reforged mode, simulation: engineers and commanders build from their build range (src/sim/build.cpp: a ground builder's walk to a build, repair or assist site ends as soon as the site's footprint is within its build distance and the engine's own range test passes, instead of walking on to the spot beside the site). Reforged mode, interface: a T1 extractor's (or radar's, or shield's) build menu opens on the T2 tab, not on the T3 tab the upgrade chain added (ui/data/stock/hook/lua/ui/game/construction.lua). Game state unchanged in Vanilla (identical to ui-67). |
| ui-69 (2026-12-14) | 7940add6... (a new release engine: building over wrecks, Safe Graphics, Enter opens the chat, ray tracing off at first on AMD cards, the game's own icon); build-ui/dxcompiler.dll as ui-62's | ui-68 + the next fourteen stack lines (203 patches in all, applied in order from frozen copies). Reforged mode, simulation: a structure ordered onto a wreck, a tree group or a small rock is accepted, and its builder reclaims them first (src/sim/build.cpp, ai_build.cpp, sim_snapshot.cpp: the placement tests whose answer leads to an order let a reclaimable obstructing prop through; the test at the start of the building itself stays strict). Both modes, campaign: an operation's civilian army is allied with every army the save leaves neutral with it (data/fixes-stock/hook/lua/sim/ScenarioUtilities.lua), so the first mission can be finished; saving in a mission says that it cannot be saved. Reforged mode: a mobile factory's hidden module is no longer drawn (the giant second Fatboy and Atlantis; reforged-hook/mobile-factories/lua/defaultunits.lua). Both modes: Enter opens the chat (ui/user/keymap.cpp). Reforged mode, interface: the Notify Management, Scenario, network statistics and team kill windows take clicks and close with Escape; a reclaim click with a little mouse movement (up to 12 pixels) or a double click stays a click (ui/data/lua/areareclaim.lua); no game speed line when the speed stays the same. Both modes, render: Safe Graphics (the heavy looks are held off after the graphics device was lost; ui/user/user_state.h, ui/app/game_session.cpp) and a clearer log when a device is lost (render/gfx_d3d12.cpp). Both modes: the score screen's tabs and Continue take clicks (Reforged score screen, ui/data/reforged/scorescreen.lua); letters of any script can be typed in edit boxes (ui/data/stock/hook/lua/maui/edit.lua); Ctrl+K is bound where the key is free; a live replay opens at 0:00 with a Go to live button (ui/app/game_session.cpp, ui/user/replay_timeline.cpp, ui/data/lua/timeline.lua); the program carries its own icon (src/app/utf8.rc, moho64.ico.b64); ray tracing starts off on AMD cards unless the player turns it on, the ray loops are bounded, the acceleration structures are built in portions, and a frame on a lost device touches no missing picture (render/gfx_d3d12.cpp, ray_scene.h, options.lua). Reforged mode: the unit data panel keeps no old lines, support factories stand on the build menu tab of their own tech level, support commander presets have their upgrade descriptions, and a defeated player sees what the team sees until the team is out (data/fixes-stock/hook/lua/aibrain.lua). Skirmish game state unchanged in Vanilla (identical to ui-68). |
| ui-70 (2026-12-18) | 82f71d32... (a new release engine: allied chat, campaign saves, scmap versions 53 and 59, the game's files named when an online start is refused, a factory assisting a factory, the fog after a cheat spawn, a still picture in photo mode and pause, a message instead of a black window when the interface cannot be set up); build-ui/dxcompiler.dll as ui-62's | ui-69 + the next eleven stack lines (214 patches in all, applied in order from frozen copies). Both modes, interface: the skin setup is mended before the game's SetCurrentSkin runs (the stock 'default' skin lacks three values; skin 'default' is taken as 'uef'; one log line) and, if the front end's setup still fails, a message box (English and Russian) and exit code 4 (ui/data/stock/hook/lua/ui/uiutil.lua, ui/app/main.cpp). Both modes: the simulation's map loader reads scmap versions 53, 56, 59 and 60 (src/sim/terrain.cpp, render/scmap.cpp). Both modes, online: the refusal "the game's files differ" names the archive or folder that differs, or that is extra or missing, and the game log lists the code's sources (src/core/vfs.{cpp,h}, ui/user/identity.{cpp,h}, ui/data/lua/identity_diff.lua, ui/data/lua/sc64_direct.lua, the lobbies); the chat sends a line to allies to the allies: each army reports its own command sources (src/sim/sim_view.{h,cpp}, ui/user/session_bindings.cpp). Both modes, campaign: an operation's replay answers its scripts as the recorded game did (Sim::scriptsAsRecorded), a save of an operation loads as one player's game, transmissions, voices and camera moves are held during the catch-up, operations record a replay (src/sim/session.h, sim.{h,cpp}, ui/app/game_session.{cpp,h}, ui/app/main.cpp, ui/user/basics.cpp, user_state.h, ui/data/lua/campaign_load.lua, the singleplayerlaunch, gamemain and UserSync hooks). Reforged mode: a nuke or tactical missile ordered with a clear while the launcher repacks fires when the repack ends (reforged-hook/firing/lua/sim/defaultweapons.lua); mission 3's naval base objective ignores the carriers' hidden factory helpers and Fletcher's misspelt enhancement key of mission 6 is mapped (reforged-hook/campaign/lua/SimObjectives.lua, reforged-hook/commanders/units/uel0001); engineering drones return to their carrier after a finished or cancelled job (reforged-hook/commanders/units/uea0001, uea0003). Both modes: with the fog of war switched off a unit made on the middle of the map no longer brings the fog back on the screen (src/sim/intel.{h,cpp}, sim_view.h, render/sim_frames.cpp); a factory told to assist a factory helps it (ui/user/user_units.cpp); the Aeon T1 mass fabricator paused while it opens raises no script error (data/fixes-stock/hook/units/uab1104); the picture stands still while the game is paused or a replay is held (ui/app/game_session.{cpp,h}). One more known difference from the reference tree: the colour literal "FF6FAFAF" in ui/data/stock/hook/lua/ui/uiutil.lua is written "FF6FA" .. "FA" .. "F" (same value; the release scrub took 6FAFAF for a name). Skirmish game state unchanged in Vanilla (identical to ui-69: the 4-AI Vanilla fingerprint over 6,001 ticks is equal). |
| ui-71 (2026-12-19) | 53e894d8... (the release engine's source is ui-70's, unchanged: this build changes the game's scripts only; relinked with a new build label); build-ui/dxcompiler.dll as ui-62's | ui-70 + the next four stack lines (218 patches in all, applied in order from frozen copies). Reforged mode, new: the Survival mode, off by default: lobby options for on/off, difficulty, first wave, time between waves, number of waves, where they come from and nests; the lobby's enemy AI slots are the wave army (no AI, no commander, units made by the mode's script), the players are the humans and the AIs on their teams; the waves grow with the wave number, the difficulty and the number of players, with a boss wave and optional nests, at most 500 wave units alive; countdown, notices, panel and end score in the interface; won when the last wave is destroyed, lost when all players are defeated (ui/data/reforged/survival_sim.lua, survival.lua, data/fixes-stock/reforged-hook/survival/lua/simInit.lua, victory.lua, sim/ScenarioUtilities.lua, the UserSync, lobbyOptions and lobby hooks). Reforged mode: units made inside a Fatboy no longer run back to the place where it was built: the helper factory's first rally point follows the Fatboy, a rally point the player set is kept (reforged-hook/mobile-factories/lua/defaultunits.lua). Reforged mode: a Novax Center orders its first satellite by itself (reforged-hook/novax/units/xeb2402); the build panel for it checks the T4 tab and no longer shows the commander's list (ui/data/stock/hook/lua/ui/game/construction.lua); the Scathis barrel cylinder turns 60 degrees a shell (reforged-hook/scathis/units/url0401). Reforged mode, interface: small code-made words over the icons of units that share a picture (ui/data/reforged/iconbadge.lua), the shield strength in the unit panel (shieldinfo.lua), missile and teleport charge costs in the order tooltips and the anti-nuke in the weapon list (chargecost.lua, weapondetail.lua), the Auto-OC button hidden for presets without the Overcharge upgrade (autooc.lua), the Novax back on the experimental tab. Both modes, simulation (script): the storage buildings' bones move with the stored amount again, CreateStorageManip being no longer an empty stub (data/fixes-stock/hook/lua/simInit.lua). One known difference from the reference tree, as ui-70's: the colour literal "FF6FAFAF" in ui/data/stock/hook/lua/ui/uiutil.lua is written "FF6FA" .. "FA" .. "F" (same value; the release scrub took 6FAFAF for a name). Skirmish game state unchanged in Vanilla: the 4-AI Vanilla fingerprint over 6,001 ticks is identical to ui-70's in every simulation part (only the Lua heap counters, which are not game state, differ because more script code is loaded). |
| ui-72 (2026-12-19) | 38dc7481... (the release engine's source is ui-71's, unchanged: this build changes the game's scripts only; relinked with a new build label); build-ui/dxcompiler.dll as ui-62's | ui-71 + the next five stack lines (223 patches in all, applied in order from frozen copies). Both modes, graphics options: Remastered Preset Ultra and High set Effects Quality to 0.75 instead of 1.0 (the slider's default is 0.75 too; 1.0 can still be set by hand); a profile that kept the old Ultra or High value 1.0 is changed once at start-up to 0.75, a value set by hand (preset Custom) is left alone (ui/data/hook/lua/options/options.lua and its stock copy). Reforged mode, interface: the coverage ring of a radar, sonar or omni while it is placed is drawn in a bright, thicker line (ui/data/reforged/placerings.lua); a T1 factory with a T2 factory present opens its T1 tab and the factory upgrade items come after the units (construction.lua hook); the Debug Spawn window (Alt-F2, cheats only) has a "Place by click" box, on by default: Create then puts the game in the placing mode and a click on the map makes the units there (ui/data/reforged/spawnclick.lua, createunit.lua and commandmode.lua hooks); in network games chat lines when a player leaves, rejoins or is rejoining and when an army is taken over (ui/data/reforged/playerlines.lua, chat.lua and hud.lua); area assist: in the Assist order mode with engineers selected a drag on open ground draws a ring and at the release the engineers get the game's own assist and repair orders for the unfinished buildings, units being built or upgraded and hurt units in it (at most 12 pieces of work, each engineer starting on a different one; the new simulation call ReforgedAreaAssist in data/fixes-stock/reforged-hook/orders/lua/SimCallbacks.lua, ui/data/reforged/areaassist_sim.lua, areaassist.lua, the world view hook). Both modes, simulation (script): community maps made for the other client that call ScenarioUtils.CreateWreckage(unit, keepUnit) load now; the function is added only when the game does not have it (data/fixes-stock/hook/lua/sim/ScenarioUtilities.lua). Russian game only, interface: ui/data/reforged/locru.lua holds 531 Russian texts for the settings, lobby options and tooltips we added, put in front of the game's LOC function by the uiutil.lua hook; an English game is not touched. One known difference from the reference tree, as ui-71's: the colour literal "FF6FAFAF" in ui/data/stock/hook/lua/ui/uiutil.lua is written "FF6FA" .. "FA" .. "F" (same value; the release scrub took 6FAFAF for a name). Skirmish game state unchanged in Vanilla: the 4-AI Vanilla fingerprint over 6,001 ticks is identical to ui-71's in every simulation part (only the Lua heap counters, which are not game state, differ because more script code is loaded). |
| ui-73 (2026-12-19) | 6f83f4b7... (a new release engine: the GPU-Driven Rendering switch, the sun-shadow mask repaired, effect places worked out on worker threads; drawing code only, no simulation file); build-ui/dxcompiler.dll as ui-62's | ui-72 + the next three stack lines (226 patches in all, applied in order from frozen copies). Both modes, graphics options: a new Remastered option "GPU-Driven Rendering" (On or Off, On by default; Display & Performance; key remaster_gpu_driven, console remaster_gpu_driven 0|1|on|off; Russian text included). On: the still scenery (trees, rocks, plants) is always picked on the graphics card and the sun's shadow mask is used when Soft Shadows ask for it. Off: the processor picks the scenery as before and no mask is made. Nothing is picked by the frame and nothing lowers the other graphics settings (render/world.cpp/.h World::gpuDriven and cardScenery, ui/user/keymap.cpp and user_state.h, ui/app/game_session.cpp, the two options.lua files, docs/ui-options-layout.md). Both modes, drawing: the sun-shadow mask never ran in a game, because its pipeline remembered the first answer "no" from the background-loading device; the answer is no longer remembered, it is said once, and a once-only log line says the mask runs from here (render/sun_mask.cpp/.h). This changes the picture a little: the soft edges of the ground's shadows are drawn from the mask (measured on one PC, Ultra, 1080p: 0.1 to 0.5 ms less graphics card time per frame on Direct3D 12 and Vulkan). Both modes, drawing: each effect's place (bone position, hidden, the emitter's move) is worked out on the job pool in pieces of 96 effects, from 192 effects on, and applied in the old order (render/effects.cpp/.h; MOHO64UI_NO_EFFECT_POOL=1 restores the old path); about 0.5 ms less in the effects part of a late-game frame, measured on one PC. Original (Vanilla) mode, interface: the game's own key map is the base and the player's saved keys go on it only where the original game has the action and the key is not just what a Reforged preset put there, so a key map saved under a Reforged preset no longer leaves the original game's keys dead; a game that starts with cheats on has its key map made again at the start (ui/data/reforged/hotkeys.lua; test ui/tests/keys149_vanilla_keys.lua). A key the player had removed from the original game's own map in Reforged mode comes back in Vanilla. Skirmish game state unchanged in Vanilla: the 4-AI Vanilla fingerprint (Seton's Clutch, seed 52) over 6,001 ticks is identical to ui-72's played the same day, and the two raw record files are byte-equal; no simulation file is changed; the Vanilla record played back twice equals itself. |
| ui-74 (2026-12-20) | daf06ce6... (a new release engine: held camera keys on the world view (ui/user/keymap.cpp/.h, ui/maui/worldview.cpp), the effects budget of the GPU-Driven Rendering switch (render only), the map's own light for the Reforged looks (render only); the simulation unchanged except one Reforged-only script); build-ui/dxcompiler.dll as ui-62's | ui-73 + the next 12 stack lines (238 patches in all, applied in order from frozen copies). Both modes, drawing, GPU-Driven Rendering On only: effects of units that are off the picture are not placed; mirrored effects in the water are skipped when no water is in view; the Battle Effects look-up is cached; over a budget of 4,000 unit-hung effects (console remaster_fx_budget <n>, 0 = no limit) the smallest by on-screen size are not drawn, and over 12,000 beams and trails the smallest ribbons are cut (render/effects.cpp/.h, ribbons.cpp/.h, exhausts.cpp/.h, world.cpp/.h, air.cpp, blasts.cpp, decals.cpp, movement_dust.cpp, surf.cpp, main.cpp viewer flags; the option tip text, EN + RU). Off: the old code runs, the picture is unchanged. Both modes, drawing, Reforged looks (Low to Ultra): the map's own light is carried in - its sun colour tints the sun, its shade colour tints the sky light, and its ambience is added as extra light by day, up to 4 times the sky's light; maps with no ambience (all stock maps) keep their brightness, night is unchanged, the original look is unchanged (render/map_light.h new, world.cpp/.h, view.h, lighting.h, air.cpp, horizon.cpp, blasts.cpp, decals.cpp, movement_dust.cpp, surf.cpp, ray_scene.h; test switch MOHO64UI_NO_MAP_LIGHT=1). Reforged games, engine + scripts: new key actions Move Camera Up / Down / Left / Right and the WASD camera preset (the key map's remaster_camera_move console command; the world view pans while the bound keys are held, as the arrow keys do) (ui/user/keymap.cpp/.h, user_state.h, ui/maui/worldview.cpp, ui/data/reforged/hotkeys.lua, keyactions.lua, keydescriptions.lua, keybindings.lua, options.lua). Reforged games, scripts: a skirmish with one army can be launched (the lobby sets Victory to Sandbox and says so); "Destroy at once" (reforged_self_destruct_instant) listed only in Reforged games, with a plain text; an option "Extractor Upgrade Buttons" (Interface, On at first) for the Economy Panel's Upgrade T1 / T2 buttons (ui/data/reforged/hud.lua). Reforged games, sim script: the capture package's Unit:OnCaptured (data/fixes-stock/reforged-hook/capture/lua/sim/Unit.lua) leaves a unit with its army when the capturing army is already defeated (it ended in a getn script error); Vanilla does not load it. Both modes, scripts: PR-46 an online start from the launcher goes to its lobby with no main menu shown (stock main.lua); PR-152 a start refused for different game code says what to do (identity_diff.lua Hint, sc64_direct.lua, both lobby.lua); PR-115 Russian texts for the option values, the graphics-memory lines (memory_strip.lua now passes them through LOC) and 383 key descriptions (locru.lua 531 to 942 rows, uiutil.lua); one row of locru.lua (the Russian for the GPU-Driven Rendering option's tip) follows the new tip text of the effects budget (rel74fix). Original (Vanilla) mode, interface: a key the player unbound on purpose in Key Bindings stays unbound (ui/data/reforged/hotkeys.lua; test ui/tests/keys149b_unbound_stays.lua). Skirmish game state unchanged in Vanilla: the 4-AI Vanilla fingerprint (Seton's Clutch, seed 52) over 6,001 ticks is identical to ui-73's played the same day (fpcmp, lua= counters left out) and the raw record files are byte-equal (4147673e); the one simulation script changed (capture) is Reforged-only and not loaded in Vanilla; the Vanilla record played back twice equals itself. |
| ui-75 (2026-12-20) | a8b92179... (a new release engine: transports' chosen unload and the retry of an unload task (src/sim/transport.cpp, ui/user/user_units.cpp), the Lua global IssueDiveNow (src/sim/commands.cpp), the shield restored by assisting engineers (src/sim/build.cpp), the order echo and the fast rejoin of network games (src/sim/lockstep.h, ui/app/game_session.cpp/.h, main.cpp, ui/net/beat_exchange_net.cpp/.h, ui/user/session_bindings.cpp, user_state.cpp/.h), console variables for the radar spread, build ranges, order lines and the unit panel's kills (ui/user/range_rings.cpp, keymap.cpp, user_units.cpp, ui/maui/worldview.cpp), each shell's own scar (render/decals.cpp), the hidden factory helper skipped in the ray scene (render/world.cpp, mesh_renderer.h/.cpp), and the look options' console variables (render/icons.h/.cpp, world.h/.cpp); the simulation unchanged except the Reforged-only rows named here); build-ui/dxcompiler.dll as ui-62's | ui-74 + the next 24 stack lines (262 patches in all, applied in order from frozen copies), and one binary file, ui/data/reforged/textures/spread_ring.dds (sha256 5fd092c3..., made by ui/tools/make_spread_ring.py). Reforged games, Survival on only, scripts: survival2 (ui/data/reforged/survival_sim.lua, survival_units.lua, survival_squads.lua, survival_pockets.lua, survival.lua, hud.lua, the lobby option ReforgedSurvivalAdaptive in lobbyOptions.lua, the map markers SURVIVAL_GATE / SURVIVAL_POCKET / SURVIVAL_EXTRA_MEX read by ScenarioUtilities.lua): waves are squads with support (anti-air, artillery, mobile shields, shield disruptors, T3, experimentals with escorts), a tech floor (light tier 1 raiders stop coming a few waves after tier 2/3 is open), formations, air escorts, navy through every water gate, enemy sites (a long-range artillery site, a missile launcher with a 60 / 30 / 10 s countdown, a game-ender on brutal) and adaptive difficulty (lobby option, default On); with Survival off nothing changes. Reforged games, engine + scripts: the transports' cargo can be chosen in the construction panel (click, Ctrl-click, right click) and the next Unload lets go of the chosen units only (cargo.lua, TransportUnloadSpecificUnits); a commander or SACU with a T2/T3 upgrade in its orders is offered that tier's buildings at once so they can be Shift-queued (futurebuild.lua); a plain click on Dive / Surface turns a moving submarine at once through IssueDiveNow (ReforgedDiveNow callback, orders.lua, unitkeys.lua); engineers that assist or repair a shield generator restore its shield by the share of its maximum they repair the generator by (src/sim/build.cpp). Reforged games, sim rules: the strategic missile submarines start with auto-build on (rules/68-auto-missiles.lua); the Aeon, Cybran and Seraphim carriers build their faction's bombers (rules/52-carrier-bombers.lua); the Novax satellite's crash does no damage (rules/54-novax-crash.lua); a bomb of an out-of-fuel bomber flies at the speed it has with fuel (reforged-hook bombs and falling). Reforged network games, engine: the order you give stays on screen from the click, a little fainter until the simulation has it (J6, game option OrderEchoLead, -1 in Vanilla and replays); option Fast rejoin (ReforgedFastRejoin, default On, needs launcher 0.22.2 to be offered): a player who comes back catches up while the others play on and is let in when nearly there; progress lines and bar, EN + RU (playerlines.lua, hud.lua, gamemain.lua, beat_exchange_net.cpp). Reforged games, interface scripts + engine: with two or more SACUs or ACUs selected the upgrade tab opens and one click orders the upgrade for every unit that can take it (enhance.lua); after an assisted extractor upgrade a button builds storages round it (capprompt.lua, option Offer Storages After an Upgrade); radar spread warning, spread rows, build range ring while placing, order lines without Shift (placerings.lua, options Radar Spread Warning, Spread Radars in a Row, Show Build Range When Placing, Order Lines Without Shift); the unit panel shows the true kills (enemykills.lua, singleinfo.lua, option Show Enemy Kills); the Scathis attack ring is a landing-area ring (cursorrings.lua, option Show Artillery Landing Area, the picture textures/spread_ring.dds); four Interface options: Pause Icon Size, Unfinished Icons, Drone Display, Projectile Marks, and a frame round HQ factories and the T3 mobile anti-air (lookopts.lua, iconbadge.lua); a Vanilla game gets the original values at session start. Both modes, drawing, remastered effects look: each shell's scar differs in size, length and turn; the hidden factory helper (a Tempest's) is no longer drawn as a ship in the ray scene. Both modes, interface scripts (camp1, added last): a campaign started from the launcher with no in-game profile makes one, named Commander, through the original's Prefs.CreateProfile, so the operations won are kept (Continue and Select Operation worked only with a profile); a profile that exists is never changed (ui/data/reforged/campaignprofile.lua, ui/data/stock/hook/lua/ui/uimain.lua; test ui/tests/campaign_profile.lua). Original (Vanilla) mode: the new rows are Reforged-only except the campaign profile (both modes; its test passes in Vanilla). Skirmish game state unchanged in Vanilla: the 4-AI Vanilla fingerprint (Seton's Clutch, seed 52) over 6,001 ticks is identical to ui-74's played the same day (fpcmp, lua= counters left out; the raw record files differ only in those counters); the Vanilla record played back twice equals itself and the record.  |
| ui-76 (2026-12-20) | dae2be00... (a new release engine: the Reforged Survival dome: the dark fog and minimap outside it, the ring and outline pass, the commands cut at the dome's edge (render/sight.h/.cpp, render/world.cpp, render/world_picture.cpp, ui/user/user_state.h, ui/user/keymap.cpp console variable remaster_dome, ui/app/game_session.cpp, src/sim/sim.h/.cpp, src/sim/commands.cpp); every dome part is gated to Reforged games with the mode on; build-ui/dxcompiler.dll as ui-62's) | ui-75 + the next 4 stack lines (266 patches in all, applied in order from frozen copies). Reforged games, Reforged Survival on only: ui/data/reforged/rsurv_mode.lua (the round loop, wave table and spawns, dome growth read from the map's mass points, bans, stragglers and unarmed-unit rules, the result with ended=dead|quit and a checkpoint per cleared round), rsurv_sim.lua, rsurv.lua (interface: wave card, arrows, closing countdown, Recall button, end panel, profile record), survival_sim.lua and survival_units.lua hooks, the lobby options ReforgedRSurvival, ReforgedRSurvivalMode (ranked, easy, hard) and ReforgedRSurvivalSeed (ui/data/stock/hook/lua/ui/lobby/lobby.lua, lobbyOptions.lua, UserSync.lua), the hook package data/fixes-stock/reforged-hook/rsurv (Unit.lua switches radar, sonar and omni off on every unit; SimCallbacks.lua); tests ui/tests/rsurv_*.lua (test only). With the mode off nothing runs and Vanilla is untouched. Vanilla and Reforged games without the mode: the simulation is unchanged (the four-AI fingerprint game on Seton's Clutch, seed 52, 6001 ticks, compared with ui-75's played the same day: identical, the lua= heap counters left out); Reforged Survival on: record = replay 1 = replay 2 on the Crater map in Ranked and in Easy. |
| ui-77 (2026-12-20) | 4bd4721f... (a new release engine: render/sight.cpp, the dome shader only: the glow of the dome's rim is measured from the ray's closest approach to the centre and limited to 40 world units, so the rim keeps its width on screen at every radius; build-ui/dxcompiler.dll as ui-62's) | ui-76 + the next 5 stack lines (270 patches in all, applied in order from frozen copies). Reforged games, Reforged Survival only: ui/data/reforged/rsurv_mode.lua (one balance table: tiers, budgets, bosses, build phases per mode; spawn places a short distance beyond the current dome edge, moving with every growth), survival_sim.lua and survival_squads.lua (every wave unit attacks at once, no formations; one full-map vision entity per wave army; the wave count from the first beat; start extractors on cell centres; a map folder reforged_survival_* switches the mode on in a Reforged game with one human), rsurv.lua (the large "Wave N in m:ss" countdown and the build line), the lobby option text (ui/data/stock/hook/lua/ui/lobby/lobbyOptions.lua), data/fixes-stock/reforged-hook/survival/lua/simInit.lua, ui/data/stock/hook/lua/ui/maputil.lua (a map copy older than the one that comes inside the build is left out of the map lists); tests ui/tests/rsbal_*.lua (test only). The build also carries data/maps/reforged_survival_crater.v0002 (the Reforged Survival map, put in by tools/release.ps1 after the scrub; play/init_play.lua mounts it at /maps before the player's own folder). With the mode off nothing runs and Vanilla is untouched. Measured here: the Vanilla and the Reforged (mode off) fingerprints of the 4-AI game are identical to ui-76's, and a record played back twice equals it. |
| ui-78 (2026-12-20) | 6ea82ae2... (a new release engine: render/world.cpp, ui/app/game_session.cpp/.h, ui/user/replay_timeline.cpp/.h; build-ui/dxcompiler.dll as ui-62's) | ui-77 + the next 3 stack lines (273 patches in all, applied in order from frozen copies). Reforged Ultra (render/world.cpp): the bounce-light probes, a compute pass early in the frame, read the previous frame's sky table instead of a black sky, so the ground is lit by sky light as on High; on maps with a shadow fill of 0 (generated maps, some community maps) Ultra no longer renders near black; one frame of lag, the first frame uses the fitted sky; High, Low and the original look are untouched. Replays (ui/app/game_session.cpp/.h): a replay's moment scan starts when its world is shown instead of at the launch call; a jump back keeps the same scan; the simulation and the scan's result are untouched. The timeline bar (ui/user/replay_timeline.*, ui/data/lua/timeline.lua, test ui/tests/timeline.lua): a line above the bar says "Finding moments 45% (the replay plays)" while the scan runs and "Seeking 12:40, about 2 min. A jump back replays from the start." while a jump runs (estimate from the PC's own clock, rounded to 5 s / 1 min), English and Russian. None of the three patches touches the simulation: fingerprints of a normal Reforged game (mode off) and of a normal Vanilla game are identical to ui-77's (6,001 ticks, 4 AIs), and each game's record equals both its replays. |
| ui-79 (2026-12-21) | 0c8dfc18... (a new release engine: src/sim/ai_platoon.cpp; build-ui/dxcompiler.dll as ui-62's) | ui-78 + the next 4 stack lines (277 patches in all, applied in order from frozen copies). AI: LOUD, a new AI choice in the in-game lobby (Reforged games only): the LOUD project's AI, used and adapted with its developer's permission, folder ui/data/loud (not under the MIT licence; see its NOTICE.md and CREDITS), mounted as /moho64ui/loud/. Engine (src/sim/ai_platoon.cpp, Sim::CreatePlatoon): if the army's brain table has a field PlatoonClass, platoons are made with that class; without the field the path is as before. Lua (data/fixes-stock/hook/lua/aibrain.lua, simInit.lua, sim/Unit.lua, sim/tasks/EnhanceTask.lua, all gated on the LOUD key or on ScenarioInfo.LoudBrains): the key "loud" starts LOUD's brain; on a map without AI path markers, a start closer than 50 map units to the map's edge, or a start error, the army is played by the Reforged AI Advanced with a log line; in Vanilla games it is the game's Adaptive AI with a log line; a commander destroyed while enhancing no longer raises a script error in LOUD games. Lobby (ui/data/stock/hook/lua/ui/lobby/aitypes.lua, lobbyOptions.lua, ui/help/tooltips.lua): the entry "AI: LOUD", the options "LOUD AI Strength" (0.8 to 2.0) and "LOUD AI Adaptive" (off, feedback, time, both), tooltips in English and Russian with the credit. The game build's licence notes (licenses/README.txt) say that ui/data/loud is not under the MIT licence. A normal Reforged game and a Vanilla game are identical to ui-78's (6,001 ticks, 4 AIs), and each game's record equals both its replays; a LOUD game plays the same twice with the same seed (4 LOUD AIs, 6,001 ticks), and its record equals both its replays. |
| ui-80 (2026-12-21) | 6519ca8f... (a new release engine: src/sim/units.h, sim.cpp, air.cpp; build-ui/dxcompiler.dll as ui-62's) | ui-79 + the next 3 stack lines (280 patches in all, applied in order from frozen copies). Engine (src/sim/units.h, sim.cpp, air.cpp): a flier's attack run (PredictAhead) read the airLayerPending flag of another flier live while the units' turns ran on worker threads; a flier released by a transport in the same beat could therefore be seen with either value, depending on thread timing, and a long game replayed differently from how it was played. The flag is now copied with the beat-start snapshot (snapAirLayerPending, next to snapMotionVel) and read from it in the parallel order's phase A; the original (serial) order reads the flag as before. Lua (data/fixes-stock/reforged-hook/firing/lua/sim/defaultweapons.lua, Reforged games only): WeaponPackingState.Main ends quietly when its unit is already destroyed (SetBusy on a destroyed unit logged "Game object has been destroyed"). ui/data/loud/loudutilities.lua (LOUD AI, DisperseUnitsToRallyPoints): a damaged unit's rally point drawn past the end of a short list takes the last point (it was nil and stopped LOUD's distress thread with "x is nil" on SCMP_007); NOTICE.md lists the change. A normal Reforged game and a Vanilla game are identical to ui-79's (6,001 ticks, 4 AIs), and each game's record equals its replays on one thread and on all cores; a 36,000-tick game with four LOUD AIs (SCMP_009, seed 777) recorded on all cores replays identically on one thread and on all cores. |
| ui-81 (2026-12-21) | b5f53862... (a new release engine: src/sim/hpath.cpp, ui/app/window.cpp, window_sdl.cpp, ui/maui/edit.cpp, input.cpp, input.h, worldview.cpp; build-ui/dxcompiler.dll as ui-62's) | ui-80 + the next 7 stack lines (287 patches in all, applied in order from frozen copies). Engine (ui/app/window.cpp, window_sdl.cpp, ui/maui/input.h, input.cpp, edit.cpp; Reforged and Vanilla): typed text of any script reaches an edit box: the window's WM_CHAR and the SDL text input make a Char event marked as text (UiEvent.text), and Edit::HandleKey inserts a text Char of code 32 and above (not 127; Ctrl without Alt stays a command) through OnCharPressed first, as for Latin letters, where it used to send every Char above code 300 to OnNonTextKeyPressed (the stock chat and lobby chat drop what they do not know, so Cyrillic, Greek and several Polish letters were lost); AltGr characters are kept; surrogate halves (emoji) are dropped; moho64ui_Key(code, mods, "char") sends the typed-text event alone, for tests. Engine (ui/maui/worldview.cpp, Reforged only): ReclaimPlaceUnder, which lets a right click or the right-button cursor over a prop become Reclaim, returns false above camera zoom 150 (kContextReclaimMaxZoom), so a right click on a field of trees or wrecks seen from far away is a Move; the reclaim mode (left click) is unchanged. Engine (src/sim/hpath.cpp): the path pre-pass made the data of every stale cluster of the map in one beat (about 13 s of worker time on an 80 km map, a freeze of 0.3 to 1 s the first time a unit of a new footprint asked for a path); it now makes at most 2048 a beat (MOHO64_PATH_AHEAD_BULK, 0 = no limit as before); the clusters near a search are still made ahead as before, and a search makes any cluster it needs, so only WHEN cluster data is made changes, never what it is. Lua (data/fixes-stock/hook/lua/simInit.lua, both modes): CreateStorageManip made a slider counting the scripts' offsets in the model's units (UniformScale 0.05 to 0.375); they are world units: slider:SetWorldUnits(true), so the eight tier 1 storages move by the scripts' own distances. Balance (archive/faf-clean-room/balance.csv, 6 rows, data/fixes-stock/rules/balance/data.lua regenerated, Reforged only): the guns of the four T2 gunships and the Cybran light gunship take (ANTIAIR - GROUNDATTACK) ; (GROUNDATTACK - TECH3) ; ALLUNITS (was ANTIAIR ; GROUNDATTACK ; ALLUNITS, which put a T3 gunship before a nearer tank). Lua (ui/data/stock/hook/lua/ui/game/construction.lua, both modes): a wrapper of FormatData for the selection tab adds the stacks of unit kinds the stock filter hid when the numbers of fuelled and low-fuel kinds were equal (a mixed T1 + T2 air selection showed only the low-fuel T1 units). Lua (data/fixes-stock/reforged-hook/commanders/units/uel0001, uel0301, uea0001, uea0003, Reforged games only): the carrier's hook (DronesFollow) no longer turns the drone's own AssistCommander order into a Guard of the carrier, and clears the orders of a drone that was given a Guard or BuildAssist so that the engine gives it its own order back (it helps at the job, flies back and docks); the watcher serves the lobby option's dock-less drones, and lets go a carrier's own drone that was sent to guard its carrier or is still at a job the carrier gave up. A normal Reforged game and a Vanilla game are identical to ui-80's (6,001 ticks, 4 AIs), and each game's record equals its replays on one thread and on all cores; a 36,000-tick game with four LOUD AIs (SCMP_009, seed 777) recorded on all cores replays identically on one thread and on all cores; on the 80 km map Shards (2 AIs, 9,000 ticks) the new behaviour, the old one (MOHO64_PATH_AHEAD_BULK=0) and one thread are identical, and its record equals its replays. |
| ui-82 (2026-12-21) | 51118fd0... (the same engine source as ui-81, a new build label; build-ui/dxcompiler.dll as ui-62's) | ui-81 + the next 2 stack lines (289 patches in all, applied in order from frozen copies). Lua (ui/data/stock/hook/lua/ui/maputil.lua, front end, both modes): the build now carries ten maps of its own (data/maps, unpacked after the scrub from play/builtin-maps, each checked against its SHA-256): Reforged Survival: Crater, Survival Arena and Survival Arena: River (ours), and seven community survival maps with their makers' credit and licence kept (the Survival Playground); maputil.lua's table SC64BuiltinMaps lists all ten, an older versioned copy in the player's own maps folder is left out of the map lists (as for Crater since ui-77), and a newer version in the player's folder is listed instead of the build's copy (the newer files are probed with DiskGetFileInfo, the scenario file name matched in lower case). Project files, not a patch: play/builtin-maps (10 zips + SHA256.txt) and tools/release_licenses.py (licenses/README.txt names each map's makers and licence). Map versions: Beach Survival EE v0010 and Supreme Tower Defence v0008 end the session on defeat and victory (CallEndGame(true, false)), Tower Defence has its four missing anti-air units (the tier 2 mobile anti-air stands in), Rainmakers Survival v0066 ends the session and plays back as it was played (the map's script gives the objective code a fixed focus army; the stock code asked the interface's). Lua (ui/data/reforged/rsurv_mode.lua, rsurv.lua, data/stock hook gamemain.lua and tabs.lua; Reforged Survival games only): a wave clock (Balance.Timer: min(420, 200 + 14 x (round - 1)) seconds, +120 for a boss round, +60 for an Armoured or Double swarm round, times the mode's factor, rounded to 5 seconds); when it runs out the dome closes, the player's units outside it and every remaining enemy unit are destroyed (in batches of 40 a tick), killing every enemy first still ends the round at once, the old stragglers rule is folded in (the lighting up starts 90 seconds before the end); no pausing or slowing below normal speed in a Ranked survival run (SessionRequestPause is wrapped in gamemain.lua, a watcher in rsurv.lua puts the speed back), Practice keeps both; the panel line THE DOME CLOSES IN m:ss, EN + RU. Checks (measured here, 2026-12-21, scratch profiles, exe 51118fd0): stack 289 patches 0 failing; the normal Reforged and Vanilla games (4 AIs, SCMP_009, seed 52, 6,001 ticks) are fingerprint-identical to ui-81's and record = replay on one thread and on all cores; SCMP_009 seed 777 with four LOUD AIs, 36,000 ticks recorded on all cores: identical to its replays on one thread and on all cores over 36,001 ticks; AI smoke 38/38 with 0 script errors; SCMP_007 four LOUD AIs 24,000 ticks 0 errors; all ten built-in maps 6,000 ticks on a fresh profile 0 script errors (older, same, altered and newer copies in the player's folder: each map listed once); defeat ends the session on Beach (defeat 3,219, over 3,399), Tower Defence (6,661, 6,690) and Rainmakers (5,608, 5,637), record = replay on every beat for these and for Horde, Center, Aeon, Versus, Arena and River; Crater Ranked survival 9 rounds 0 script errors, rounds 2 to 9 ended at their table time and the remaining enemies were destroyed, record = replay over 34,504 beats; pause test in a hidden window Ranked 22 ok 0 failed, Practice 21 ok 0 failed; app test with launcher 0.23.4 and a test copy of server 0.8.3: 572 ok, 0 failed; the launcher's playground tests 132 ok 0 failed, with the real game 21 ok 0 failed. The zip grows by 16,159,252 bytes (the nine maps). |
| ui-83 (2026-12-21) | cf31573d... (a new release engine: src/sim/marker_gen.cpp (new), src/sim/sim.cpp; build-ui/dxcompiler.dll as ui-62's) | ui-82 + the next 5 stack lines (294 patches in all, applied in order from frozen copies). Engine (src/sim/marker_gen.cpp, new, 928 lines; two lines in src/sim/sim.cpp register it next to the other Remastered functions, in games with the script fixes on): Remastered.GenerateMarkers(input) makes AI path markers from a map's own heightfield, water level and marker lists, with integer arithmetic and a fixed order everywhere, so every PC makes the same markers (Land, Amphibious, Water and Air path nodes with their links, Expansion and Large Expansion Areas, Defensive Points, Rally Points, Naval Areas, Naval Defensive Points, Naval Rally Points; only the kinds a map has none of; Mass, Hydrocarbon and the starts are never made); it returns the markers as a Lua table with a count and an FNV-64 hash and logs one line (count, map size, milliseconds, hash). Lua (ui/data/loud/markers.lua and canplay.lua, new; data/fixes-stock/hook/lua/aibrain.lua; Reforged games only): when a game starts with a LOUD army, markers.lua counts the map's marker kinds, calls the generator for the missing ones and inserts the result into the scenario's marker table (the map file is not changed; made markers are named Gen... and carry generated = true); canplay.lua CanPlay(brain) is the one place that decides whether LOUD or the Reforged AI (Advanced) plays an army: the map must have land or amphibious path nodes (made if missing) and the start must be at least 20 units from the map's edge (was 50; loud_main_small.lua and loud_main_smaller.lua say 20 as well, the generator writes the numbers); the lobby tooltip of "AI: LOUD" (ui/data/stock/hook/lua/ui/help/tooltips.lua, English and Russian) says so; NOTICE.md lists the changes. Lua (ui/data/loud/ai/aiutilities.lua; Reforged games only): SetArmyPoolBuff set .Mult on effects that the game's per-army buffs do not hold (WaterVisionRadius, RadarRadius, OmniRadius, SonarRadius in the vision buff; ShieldRegeneration, ShieldHealth in the health buff), which stopped the call, so the "LOUD AI Adaptive" bonus was never applied in ui-81 and ui-82 (a warning "the adaptive bonus of ... was not applied" per army); the six effects are now skipped when the buff has not got them. A normal Reforged game and a Vanilla game (4 AIs, 6,001 ticks) are identical to ui-82's. Checked (measured on one PC, scratch profiles, staged build): SCMP_009 seed 52, 4 AIs, 6,001 ticks, Reforged (mode off) and Vanilla: every beat's state equal to a fresh ui-82 recording (and to rel82's), record = replay on one thread and on all cores, both modes; LOUD on 8 maps without path markers (5, 10 and 20 km Neroxis maps and two Survival maps, 4 LOUD armies, 12,000 ticks): all reach the end, 0 script errors, the maker took 0.7 to 11.0 ms; a made-marker map (946 markers, 4 LOUD, 24,000 ticks) recorded on all cores, its replays on one thread and on all cores identical over 24,001 ticks; LOUD Adaptive 1.4 in 4-LOUD games (SCMP_009 and a 10 km Neroxis map, 12,000 ticks): 0 "not applied" warnings (ui-82: 60 on SCMP_009); thread-race guard (SCMP_009 seed 777, 4 LOUD, 36,000 ticks, recorded on all cores): replay on all cores identical over 36,001 ticks, replay on one thread identical over 36,001 ticks in the second run (the first run's fingerprint file lacked 1,947 ticks' lines, all other lines equal; cause not found); SCMP_007 4 LOUD 24,000 ticks 0 script errors; AI smoke 38 of 38 games, 0 script errors; the ten built-in maps start (6,000 ticks each, 0 script errors); lobby script test with launcher 0.23.5 and server 0.8.3: 39 ok, 0 failed; online: a real online run on the staged build (two launchers 0.23.5 and a server 0.8.3 test build on one PC, A on one thread against B on all cores, two players and one LOUD AI against each other, 20,000 ticks): 402 lockstep lines equal on each side, 0 mismatches, 0 desync dialogs, fingerprints equal over 20,119 ticks; the full app test with launcher 0.23.5, server 0.8.3 and this build: 572 ok, 0 failed. |
| ui-84 (2026-12-22) | fa1a0dee... (a new release engine: src/sim/terrain.cpp and .h, src/sim/navigation.cpp and .h, render/scmap.cpp, render/models.cpp, render/icons.cpp and .h, render/world.cpp and .h, render/world_picture.cpp, ui/maui/worldview.cpp, ui/user/keymap.cpp, ui/user/user_state.h, ui/app/game_session.cpp; build-ui/dxcompiler.dll as ui-62's) | ui-83 + the next 12 stack lines (306 patches in all, applied in order from frozen copies). Engine, map files (src/sim/terrain.cpp/.h, render/scmap.cpp): a version 53 .scmap whose texture mask and water map blobs keep their space but state a size of 0 (a player's 81 km copy of a world map) failed with "bad prop count"; only when the usual parse fails or leaves bytes over, and the file is version 53 with a mask size of 0, a second layout (mask = 4 + 128 + width x height bytes, a water map count of 0, one water map of 4 + 128 + (width/2) x (height/2) bytes, then the rest as before) is tried and kept only if it ends exactly at the file's end; the stratum masks and the water map stay empty; one info line is logged. 821 other map files read identically before and after. Engine, render only (render/models.cpp): a model entry with UniformScale exactly 0 was drawn at scale 1; it is drawn at 0.0001 now (the campaign mission 3 jammer crystal's invisible blip units xsc9010 and xsc9011 were drawn as full-size crystals). Engine, render and interface (render/icons.cpp/.h, world.cpp/.h, world_picture.cpp, ui/maui/worldview.cpp, ui/user/keymap.cpp, user_state.h, ui/app/game_session.cpp; Lua lookopts.lua, options.lua, locru.lua): console variables remaster_deposit_marks and remaster_planned_look (0 or 1) and the Interface options "Mass Marker Look" and "Planned Building Look" (Original look / Clear; Reforged default Clear, Vanilla not offered and forced to 0): brighter, outlined and larger mass marks drawn at any distance, brighter planned buildings with a green site outline at any time and a symbol when zoomed out; the minimap dims unfinished units and buildings by the "Unfinished Icons" setting (Icons::Blit takes a dim value; 100 percent is the old look). Engine, simulation (src/sim/navigation.cpp/.h): Navigation::CanReach runs an exact integer bucket-queue A* (ReachCert) before the float A* with its cap of 400,000 expansions; it answers only when its bound proves what the real search would answer (more than 400,000 cells surely expanded: no; the goal popped with at most 400,001 other cells below the goal's f plus a float margin: yes), else the old search runs unchanged; decisive answers are not counted toward the debt that triggers the whole-map region fill and the distance field; the neighbour loop reads the grid arrays directly; test switches MOHO64_CANPATH_CERT=off|ab and MOHO64_CANPATH_CAP. Lua, Reforged games (data/fixes-stock/reforged-hook/focusarmy, new): five original scripts that asked GetFocusArmy (this PC's screen) for the army to make vision markers, intel triggers and blips for now answer the first human army. Lua, old Survival mode (ui/data/reforged/survival_pockets.lua, survival_units.lua, lobbyOptions.lua, locru.lua): the artillery and nuke sites come at later waves (Easy 14/24, Normal 10/18, Hard 8/14, Brutal 6/11), grow over five defence levels, missiles are never aimed at a commander (at least 50 from every commander or the launch is skipped); the lobby shows the launcher's /reforgedweekseed seed or else the PC clock counted from Monday. Lua, campaign (ui/data/stock/hook/lua/ui/game/gamemain.lua and ui/data/hook/lua/ui/game/gamemain.lua): InternalSaveGame in a campaign mission is refused with a message while the cinematic mode is on or a transmission is on screen. Lua, AI: LOUD (ui/data/loud/platoon.lua, ai/aibehaviors.lua, ai/transportutilities.lua, sim/factorybuildermanager.lua; Reforged games only): LOUD's formation names BlockFormation, LOUDClusterFormation, ScatterFormation and DMSCircleFormation do not exist in this game, so every plain LOUD platoon move was a no-op; they map to the game's Attack and Growth formations now (this changes how AI: LOUD plays on purpose); PlatoonReturnToBase no longer copies a nil rally list. Lua (ui/data/reforged/reclaimlabels.lua; Reforged interface only): a prop with a NaN position no longer drops the beat's list of labels. Data (data/art/unit_icons.txt): rrl0312 (Megalith Anti-Air egg) uses xrl0004's picture. Tests (not shipped): crystal_blips.lua and _sim.lua, fixui2_*.lua, ui8_looks.lua, camp_save.lua, camp_ops_sim.lua, rules1_transports_sim.lua. A normal Reforged game and a Vanilla game (4 AIs, 6,001 ticks) are identical to ui-83's. Checked (measured on one PC, scratch profiles, staged build): SCMP_009 seed 52, 4 AIs, 6,001 ticks, Reforged (mode off) and Vanilla: every beat's state equal to a fresh ui-83 recording, record = replay on one thread and on all cores, both modes; LOUD on 8 maps without path markers (5, 10 and 20 km Neroxis maps and two Survival maps, 4 LOUD armies, 12,000 ticks): all reach the end, 0 script errors, the maker took 1.0 to 10.9 ms; a made-marker map (946 markers, 4 LOUD, 24,000 ticks) recorded on all cores, its replays on one thread and on all cores identical over 24,001 ticks; LOUD Adaptive 1.4 in 4-LOUD games: 0 "not applied" warnings, 0 script errors; thread-race guard (SCMP_009 seed 777, 4 LOUD, 36,000 ticks, recorded on all cores): replays on all cores and on one thread identical over 36,001 ticks; SCMP_007 4 LOUD 24,000 ticks 0 script errors; AI smoke 38 of 38 games, 0 script errors; the ten built-in maps run (6,000 ticks each, 0 script errors, record = replay equal on every one tried); old Survival mode, Hard arena, 40 waves, 18,000 ticks, replays equal over 18,002 beats; the damaged 81 km map loads and runs 6,000 ticks; campaign mission 1 saves at ticks 250, 700 and 1,100 load equal to a run that never saved; picture tests, ui8_looks (Reforged 85 ok, Vanilla 16 ok) and the Seraphim transport test (31 ok in each mode): 0 failed; online: a real online run on the staged build (two launchers 0.23.5 and a server 0.8.3 test build on one PC, A on one thread against B on all cores, one player and one LOUD AI on each team, 20,000 ticks): 401 lockstep lines equal on each side, 0 mismatches, 0 desync dialogs, fingerprints equal over 20,066 ticks; the full app test with launcher 0.23.5, server 0.8.3 and this build: 572 ok, 0 failed, and with launcher 0.23.6 and the 0.8.4 server test build: 572 ok, 0 failed. LOUD now plays differently on purpose (its movement orders work). |
| ui-85 (2026-12-22) | ad2d2ee9... (a new release engine: src/sim/navigation.cpp and .h, src/sim/sim.cpp and .h, src/sim/sim_view.cpp, src/sim/sim_cache.h, src/sim/hpath.cpp and .h, src/sim/script_object.cpp, src/sim/entities.cpp, src/sim/entity_grid.cpp, src/sim/landnav.cpp, src/sim/flowfield.cpp, src/sim/steering.cpp, src/sim/combat.cpp, src/sim/damage.cpp, src/sim/economy.cpp, src/sim/effects.cpp, src/sim/effect_aliases.cpp, src/sim/blueprints.cpp, src/sim/bp_reflect.cpp, src/script/fastlib_reclaim.cpp, src/core/sim_heap.cpp and .h (new), src/core/workers.cpp and .h, src/core/log.cpp, third_party/lua/lmem.c and .h, lstate.c and .h, lgcinc.c, ui/app/save_points.cpp and .h (new), ui/app/sim_heap_new.cpp (new), ui/app/game_session.cpp and .h, ui/user/user_state.cpp, CMakeLists.txt; build-ui/dxcompiler.dll as ui-62's) | ui-84 + the next 4 stack lines (310 patches in all, applied in order from frozen copies). Engine, simulation (src/sim/navigation.cpp/.h; fix-lag3 field-skip and component): Navigation::CanReach no longer builds the distance field to answer (it cost 0.56 s a game for 2 of 16,000 answers); the certificate or the real search answers (5,700 calls against the real search: 0 differences). The walkable-area labels are kept up to date cell by cell when a cell is lost, with a full rebuild only when a lost cell could split an area (COMP_CHECK against a fresh flood fill: 0 failures; full rebuilds 26 down to 7 to 11 a game). Lua, Reforged AI only (ui/data/reforged/ai.lua; fix-lag3 ai-reach): Reach remembers its answers (per unit kind, 8 m goal cell, 24 m from-cell; "no" for 5 minutes, "yes" for 1 minute), at most 4 new questions an army and 8 a beat (over the budget it answers nil and asks again at the next step); NextTarget asks the nearest enemy start first and stops at the first answer. CanPathTo calls on Shards fell from 17,565 to 613. This changes how the Reforged AI plays (a "no" can stay stale for up to 5 minutes if terrain opens), so a replay of an older game with Reforged AIs can drift from its original. Engine, replays (save points; replayseek2): a replay viewed offline (a replay session that is not online) keeps its simulation in its own reserved 16 GB address block (src/core/sim_heap.cpp/.h; ui/app/sim_heap_new.cpp routes the global operator new and delete of the sim threads into it; third_party/lua lmem.c, lstate.c/.h, lgcinc.c give each Lua state an allocator that follows the block; thread-local scratch containers in src/sim files are forgotten when the block is destroyed or restored). ui/app/save_points.cpp/.h copies the block's pages every 3000 beats (the budget is a tenth of the PC's memory, at least 256 MB and at most 3 GB, and no save points below 3 GB of free memory) and a jump back restores the latest copy before the target in place instead of replaying from 0:00; the restore is refused (the old full replay runs) when it cannot be exact. Environment: MOHO64UI_SAVEPOINTS=0 turns it off, MOHO64UI_SPBUDGET_MB sets the budget; test only: MOHO64UI_SPLINES, MOHO64UI_SPTEST, MOHO64UI_SPBAIT. A normal game (not a replay) does not use the block. Tests (not shipped): spprobe2.lua, spD.lua (several sessions in one process), the gate A to F scripts. A normal Reforged game and a Vanilla game (4 stock AIs, 6,001 ticks) are identical to ui-84's. Checked (measured on one PC, scratch profiles, staged build ad2d2ee9): SCMP_009 seed 52, 4 stock AIs, 6,001 ticks, Reforged (mode off) and Vanilla: every beat's state equal to a fresh ui-84 recording, record = replay on all cores and plays equal, both modes; LOUD on 8 maps without path markers (4 LOUD armies, 12,000 ticks): 0 script errors, 7 reach the end and one 10 km map ends at tick 9,020 with a winner (the Reforged AI change, not the engine); LOUD Adaptive 1.4 in 4-LOUD games: 0 "not applied" warnings, 0 script errors; a made-marker map (946 markers, 4 LOUD, 24,000 ticks) recorded on all cores, its replays on one thread and on all cores identical over 24,001 ticks; thread-race guard (SCMP_009 seed 777, 4 LOUD, 36,000 ticks): replays on all cores and on one thread identical over 36,001 ticks; SCMP_007 4 LOUD 24,000 ticks 0 script errors; AI smoke 38 of 38 games, 0 script errors; the ten built-in maps run (6,000 ticks each, 0 script errors, record = replay equal on every one tried); old Survival mode, Hard arena, 40 waves, 18,000 ticks, replays equal over 18,002 beats; the damaged 81 km map loads and runs 6,000 ticks; campaign mission 1 saves at ticks 250, 700 and 1,100 load equal to a run that never saved; picture tests, ui8_looks (Reforged 85 ok, Vanilla 16 ok) and the Seraphim transport test (31 ok in each mode): 0 failed; replay jumps back (a 60-minute replay with 4 Reforged AIs on all cores and on one thread, the same game in Vanilla, a 10-army replay, a 60-minute 4-LOUD replay): every beat after every jump equal to a straight play from 0:00, 0 differ; save point copies put back in place and played again 11 of 11 identical; a 256 MB budget, save points off and a spoiled save point all behave; one program playing a replay with a jump back, then a skirmish, then the replay again: no crash and the skirmish equal to a fresh program's; online: a real online run on the staged build (two launchers 0.23.6 and a server 0.8.4 test build on one PC, A on one thread against B on all cores, one player and one LOUD AI on each team, 20,000 ticks): 401 and 400 lockstep lines equal, 0 mismatches, 0 desync dialogs, fingerprints equal over 20,052 ticks; the full app test with launcher 0.23.6 and the 0.8.4 server test build: 572 ok, 0 failed. Replay jump back, 60-minute replay, jump to 36:40: 328 s before, 43 s now; on Shards with 8 Reforged AIs (9,000 ticks, 3 seeds) beats of 100 ms or more 25 to 27 before, 7 to 11 now, the longest beat 888 to 933 ms before, 193 ms now. The Reforged AI plays differently on purpose (it asks fewer path questions), so an older replay of a game with Reforged AIs can drift. |
| ui-86 (2026-12-22) | 27af17da... (a new release engine: render/world.cpp, ui/app/main.cpp; build-ui/dxcompiler.dll as ui-62's) | ui-85 + the next 3 stack lines (313 patches in all, applied in order from frozen copies). Engine, render only (render/world.cpp; fix-ui3 deposit-size): the Clear look of the mass and hydrocarbon marks drew them at two fixed sizes, 12 px from far and 24 px from near, switching where 2.5 units of ground take 16 px; it now draws one size at every camera distance, 18 px across with its outline (12 px fill), times the screen scale (height/1080) and the Mass Marker Size option. The original look (8 to 16 px with a fade, as the original game) and Vanilla are unchanged. Lua, Reforged only (ui/data/lua/areareclaim.lua; fix-ui3 click-reclaim): area reclaim's click-versus-box limit is max(12 px, screen height/60), three times that when the press began on a unit; before, a hand movement of 12 px or more on a friendly building made an empty box, which ended the reclaim mode (the cursor then showed Assist). A real drag still makes a box. Engine, program flow (ui/app/main.cpp; fix-ui3 leave-game): a game the program was started straight into (--session, --replay or --load, with no --lua or --game-lua test file) ends the program when it is left, so one exit is enough (the launcher is the menu); games opened from the original front end's menus, test runs, campaign, menu and LAN launches, restart and load requests are unchanged. MOHO64UI_MENU_AFTER_GAME=1 keeps the menu; MOHO64UI_EXIT_AFTER_GAME=1 (tests) ends the program after any game. Tests (not shipped): ui/tests/fixui3_mex_zoom.lua, fixui3_click_reclaim.lua, fixui3_leave.lua. A normal Reforged game and a Vanilla game (4 stock AIs, 6,001 ticks) are identical to ui-85's. Checked (measured on one PC, scratch profiles, staged build 27af17da): SCMP_009 seed 52, 4 stock AIs, 6,001 ticks, Reforged (mode off) and Vanilla: every beat's state equal to a fresh ui-85 recording, record = replay on one thread and on all cores and two plays equal, both modes; thread-race guard (SCMP_009 seed 777, 4 LOUD, 36,000 ticks): replays on one thread and on all cores identical over 36,001 ticks; LOUD on 8 maps without path markers (4 LOUD armies, 12,000 ticks): 0 script errors, 7 reach the end and one 10 km map ends at tick 9,020 with a winner, as in ui-85; LOUD Adaptive 1.4 in 4-LOUD games: 0 "not applied" warnings, 0 script errors; a made-marker map (946 markers, 4 LOUD, 24,000 ticks) recorded on all cores, its replays on one thread and on all cores identical over 24,001 ticks; SCMP_007 4 LOUD 24,000 ticks 0 script errors; AI smoke 38 of 38 games, 0 script errors; the ten built-in maps run (6,000 ticks each, 0 script errors, record = replay equal on every one tried) and the old Survival mode on the Hard arena (18,000 ticks, replays equal over 18,002 beats); the damaged 81 km map loads and runs 6,000 ticks; campaign mission 1 saves at ticks 250, 700 and 1,100 load equal to a run that never saved; picture tests, ui8_looks (Reforged 85 ok, Vanilla 16 ok) and the Seraphim transport test (31 ok in each mode): 0 failed; replay save points: a 60-minute replay with 4 Reforged AIs on all cores, jumps back from 35:00 to 30:50, 20:50, 11:40 and 5:50 and on to the end: 35,964 beats compared with a straight play from 0:00, 0 differ (the run was stopped 36 beats before its end), all 4 restores exact; Clear mass marks at six camera heights (1600x900): fill 16, 16, 16, 16, 8, 8 px in ui-85, 12 px at every height now, the original look and Vanilla unchanged; area reclaim click test: ui-85 6 ok 5 failed, ui-86 11 ok 0 failed; leaving a game (hidden runs, the game asks to leave at 14 s): started with --session, --replay or --load and no test file the program ends by itself (exit 0), with --lua or --game-lua or MOHO64UI_MENU_AFTER_GAME=1 it goes back to the front end, ui-85 goes back to the front end (13 of 13 as expected); online: two launchers 0.23.6 and a server 0.8.4 test build on one PC, one player and one LOUD AI on each team, 20,000 ticks: 401 and 401 lockstep lines equal, 0 mismatches, 0 desync dialogs, fingerprints equal over 20,060 ticks, 25 ok 0 failed; the full app test with launcher 0.23.6 and the 0.8.4 server test build: 572 ok, 0 failed. |
| ui-87 (2026-12-23) | 94e7ff0c... (a new release engine: src/sim/combat.cpp, src/sim/transport.cpp, src/sim/air.*, render/{world,water,mesh_renderer,gfx_vulkan}.*, ui/app/{game_session,window,main,save_points}.*, ui/sound/*, and Linux-only code; build-ui/dxcompiler.dll as ui-62's) | ui-86 + the next 17 stack lines (330 patches in all, applied in order from frozen copies). Engine, simulation, Reforged only (src/sim/combat.cpp; fix-tml): a tactical missile launch order that reaches the launcher while it is stunned waits for the stun to end instead of waiting for ever; Vanilla unchanged; test ui/tests/fixtml_sim.lua. Engine, simulation, Reforged only (src/sim/{transport,air}.cpp, air.h; fix-transport-unload): a transport lets its cargo down where it is told whenever the cargo can stand there (water, slopes), else at the nearest place where it can; units are not lost to a bad landing; the search is bounded; Vanilla unchanged; two tests. Engine, render (render/world.cpp; fix-deadicon): the strategic icon (main view and minimap) of a scouted building that was destroyed out of sight is drawn at half its colour, as the original does; Reforged and Vanilla. Engine, render (render/{gfx_vulkan,mesh_renderer,water}.cpp, mesh_renderer.h; vulkan-slots): no picture of the wrong kind is left in a shader's slot (shield lattice, grime layers, the water's sky); Vulkan's demote feature is asked for. Engine, program (ui/app/game_session.{cpp,h}; fix-online3): a beat that waited for the network is no longer owed, so one PC's long frame no longer makes the other PCs' picture stand and jump; a "net pace" log line a minute; the simulation is unchanged. Engine, window (ui/app/{window,main}.cpp; fix-window; Windows only): a framed window larger than its screen has room for opens maximized; a window of the launcher's size opens where, and maximized if, the last one was. Engine, sound (ui/sound/{xact,mixer,sound_system}.*; fix-sound): each sound's own limit in the game's banks (the Riptide gun 4 at a time) is kept, in both modes; test ui/tests/cue_limits.lua. Engine, Linux build (src/core/sim_heap.*, ui/app/{sim_heap_new,main,save_points}.cpp; linux-build) and Linux program (nine files; linux-test: Shift/Ctrl/Alt and mouse buttons as at the event, Alt+F4, ray tracing off at first, reports; both systems: crash lines name the library, one "speed: N frames a second" log line a minute): the Windows program behaves as before. Lua, LOUD (ui/data/loud/{buff,ai/aiutilities}.lua; fix-loudregen): LOUD AI units healed their full health each second; the bonus now follows LOUD's own meaning (the unit's normal regeneration times the bonus). Lua (ui/data/stock/hook/lua/ui/game/avatars.lua and data/fixes-stock/reforged-hook/fixes/lua/sim/Unit.lua; fix-small87): an idle experimental engineer shows its picture and can be clicked; no log error when an anti-missile shot's target is gone. Lua (ui/data/{hook,stock/hook}/lua/ui/dialogs/saveload.lua, gamemain.lua, reforged/viewkeys.lua; fix-campload): a campaign mission's save shows in the Load window and Quick Load finds it, in both modes; a save refused during a cutscene leaves a log line. Lua (data/fixes-stock/hook/lua/simInit.lua; fix-transport-unknown-units): units and props the game does not have are left out when a map places them, with one log line, instead of ending the start. Lua, Reforged (reforged/{hud,notify,rsurv,survival}.lua, lua/timeline.lua, the economy and gamemain hooks; fix-photo): photo mode and cinematics hide Reforged's own panels too; the replay bar has a Hide events / Show events button; the bar's commander, experimental and anti-missile marks use the game's own icon files. Lua, Reforged (reforged/hud.lua; fix-mapline): the score board's map line gets its place at its creation, so the game log carries no "Evaluating LazyVar failed" warning at the start of a Reforged game. Lua (lua/sc64_direct.lua, ui/tests/ident_host.lua; fix-differs): the version check names the host when only the host's game differs, players with the same other game share a sentence, the archive's name has more room. Lua, Reforged (reforged/{hotkeys,importnames,locru}.lua, ui/tests/import_hotkeys.lua; fix-hotkeys-game): imported hotbuild keys work in every Reforged layout; files imported before heal once, with a note to the player. A normal Reforged game and a Vanilla game (4 stock AIs, 6,001 ticks) are identical to ui-86's. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, shared PC, 2026-12-23): normal 4-AI game, Seton's Clutch seed 52, 6,001 ticks, Reforged and Vanilla: identical to a fresh recording of ui-86, record = replay on one thread and on all cores, run again after the last Lua change; thread-race guard SCMP_009 seed 777, 4 LOUD, 36,000 ticks: identical on one thread and all cores; made-marker map (946 markers), 24,000 ticks: identical on one thread and all cores; AI smoke 38 of 38, 0 script errors; replay save points (release program, 36,000-beat replay, 4 jumps back): 36,000 beats in common, 0 differ, all 4 restores exact; LOUD games in which a LOUD army was defeated log "Error running" lines from the original LOUD scripts after the defeat (loudutilities.lua line 5311 and others; ui-86 does the same when a LOUD army is killed at tick 3,000), games without a defeat 0; Reforged game with a human player: 0 LazyVar warnings after fix-mapline (1 before, ui-86 0); frame time, release programs, 1,500 frames at 2560x1440, three runs each: ui-86 9.28, 9.12, 9.58 ms, ui-87 9.49, 9.46, 9.66 ms; online: two launchers 0.23.8 and a server 0.9.1 test build, 20,000 ticks: 401 and 401 lockstep lines equal, 0 mismatches, 0 desync dialogs, fingerprints equal over 20,095 beats, 25 ok 0 failed; full app test with launcher 0.23.8: first run 571 ok 1 failed ("Leave my lobby and join"), second run 572 ok 0 failed; launcher 0.23.7: 572 ok 0 failed (both before the last Lua change). Not proven: a real match online, the sound by ear, a visible 2560x1440 window for fix-window, the Linux program. |
| ui-88 (2026-12-24) | 2fa464d1... (a new release engine: ui/user/user_units.cpp, render/{models.*,energy_shields.cpp}; build-ui/dxcompiler.dll as ui-62's) | ui-87 + the next 6 stack lines (336 patches in all, applied in order from frozen copies). Engine, orders in the interface, Reforged only (ui/user/user_units.cpp; plandrag): a planned building dragged onto another planned one, or onto a building, is shown red and not sent; Vanilla unchanged. Engine, render (render/models.*; treelean): a changed prop that is a group of trees keeps its mark as a tree, so the press field for undergrowth no longer draws it lying flat; the simulation is unchanged. Engine, render (render/energy_shields.cpp; survfix88): a shield bubble of more than 32 radius (the Survival dome) takes no part in the merging of overlapping shields, so shields inside it are drawn. Lua (data/fixes-stock/hook/lua/SimCallbacks.lua; reclaimline): area reclaim takes everything the box touches (trees by their own places, rocks and wrecks by their size), areas given with Shift wait their turn, an empty box changes nothing. Lua, Reforged (reforged/targetmenu/*; targetmenu): a Target Priority Menu for the selected units, option in the Interface tab, on at first; based on Advanced Target Priorities by Strogo and its tweaked version by Strogo and Nomander (WTFPL; CREDITS.md and LICENSE in the folder). Lua, LOUD (ui/data/loud/{brain,platoon}.lua, sim/factorybuildermanager.lua; louddefeat): after a LOUD army's defeat its scripts stop cleanly, and pings of its allies keep working. Lua, Reforged Survival (reforged/rsurv_mode.lua; survfix88): the list of buildings the mode forbids works (the ids were in capitals and never matched). A normal Reforged game and a Vanilla game (4 stock AIs, 6,001 ticks) are identical to ui-87's. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-24): normal 4-AI game, Seton's Clutch seed 52, 6,001 ticks, Reforged and Vanilla: identical to ui-87, record = replay on one thread and on all cores; thread-race guard SCMP_009 seed 777, 4 LOUD, 36,000 ticks: identical on one thread and all cores; LOUD on eight maps without markers and two Adaptive games, 12,000 ticks: 0 "Error running" lines (ui-87 had them after each defeat); AI smoke 38 of 38, 0 script errors; area reclaim game of 1,683 ticks: record = replay; Target Priority Menu 24 ok, 0 failed; full app test with launcher 0.23.9: 572 ok, 0 failed. Not proven: a real match online, two quick drags in a paused game, the Linux program. |
| ui-89 (2026-12-24) | 7d18d298... (a new release engine: src/core/{profile,workers}.*, src/sim/sim.cpp (clocks only), ui/app/{main,game_session,run_window}.cpp, ui/user/user_state.h; build-ui/dxcompiler.dll as ui-62's) | ui-88 + the next 5 stack lines (341 patches in all, applied in order from frozen copies). Lua, Reforged (data/fixes-stock/reforged-hook/fixes/lua/sim/Unit.lua; hivefix): a Cybran engineering station that helps another one's upgrade no longer has that upgrade removed. Lua, LOUD (data/fixes-stock/hook/lua/sim/Unit.lua, ui/data/loud/unithooks.lua, two lists; loudferry): units of a LOUD brain carry TransportClass, Attached and teleporting as LOUD's own do, so its transports are used; the T3 shield, stealth and transport jobs name units this game has. Lua, Reforged interface (reforged/cursorrings.lua; cmdring): no nuke ring for a commander's attack order. Engine, interface (ui/app/main.cpp; modfreeze): when the interface's start fails, back to the main menu with the reason and the mods named. Engine, log (perflog): a line a minute with what held the game's speed; it reads clocks only, the simulation is unchanged. A normal Reforged game and a Vanilla game (4 stock AIs, 6,001 ticks) are identical to ui-88's. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-24): normal 4-AI game, Seton's Clutch seed 52, 6,001 ticks, Reforged and Vanilla: identical to ui-88, record = replay on one thread and on all cores; thread-race guard SCMP_009 seed 777, 4 LOUD, 36,000 ticks: identical on one thread and all cores; LOUD on eight maps without markers and two Adaptive games, 12,000 ticks: 0 "Error running" lines; AI smoke 38 of 38, 0 script errors; LOUD airlifts in 14,000 ticks per AI: ui-88 0, now 12 to 44 army units and 14 to 27 engineers on two maps; two LOUD against two hard Reforged AIs, 12 games: mean win at tick 23,025 (ui-88 23,798, inside the spread); full app test with launcher 0.23.9: 572 ok, 0 failed on the second run (the first stopped at the game folder page, cause not found). Not proven: a real match online, the Linux program. |
| ui-90 (2026-12-24) | 094a361b... (a new release engine: src/core/workers.*, src/sim (17 files), ui/app/{main,game_session}.*, ui/user/beat_copy.* (new), ui/user/{user_state,user_units,session_bindings}.*, ui/maui/worldview.cpp; build-ui/dxcompiler.dll as ui-62's) | ui-89 + the next 5 stack lines (346 patches in all, applied in order from frozen copies). Engine only, speed only, no Lua file changed. beat: in local games and replays the beats' thread runs the beats that are due one after another and the interface reads a copy; network games keep the old way. pool: cheaper wake-ups in the worker pool, path searches ahead that are seldom thrown away, faster cluster building. snap: the copies made for the picture (obstacles for building sites, structures, wrecks, effects) are renewed only where something changed or on the pool. recon: threat maps, unit grid, id table, target lists and the landing test do less work for the same answers. leavefix: beats already recorded run before a game is left. A normal Reforged game and a Vanilla game (4 stock AIs, 6,001 ticks) are identical to ui-89's. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-24): normal 4-AI game, Seton's Clutch seed 52, 6,001 ticks, Reforged and Vanilla: identical to a fresh ui-89 recording, record = replay on one thread and on all cores; a player's game with 10 LOUD AIs, 12,001 ticks, on one thread and on all cores: identical to ui-89; thread-race guard SCMP_009 seed 777, 4 LOUD, 36,000 ticks: identical on one thread and all cores; LOUD on eight maps without markers and two Adaptive games, 12,000 ticks: 0 "Error running" lines; AI smoke 38 of 38, 0 script errors; online game of two programs on this PC with 16 threads against 3 and against 1: fingerprints equal, 0 desync; campaign mission with save and load, Survival (identical to ui-89 over 6,088 ticks); restart, leave, replay, save and load in one program: the replay ends on the game's last beat; full app test with launcher 0.23.9: 572 ok, 0 failed. Not proven: a match between two real PCs, the Linux program. |
| ui-91 (2026-12-25) | 6c69095b... (a new release engine: src/script (5 files), third_party/lua (15), src/sim (6), render/{sight,sim_frames,world_picture}.* and live_sim.h, ui/app/game_session.cpp; build-ui/dxcompiler.dll as ui-62's) | ui-90 + the next 2 stack lines (348 patches in all, applied in order from frozen copies). scripts3: the engine answers the scripts' most-used calls itself (waits for builds, upgrades and storage; three sorts of LOUD; EnemyUnitsInRect; TerrainBlocked; BeenDestroyed), keeps a table's C++ object at hand, lets the collector's sweep ask for memory ahead, and skips unit callbacks whose original script does nothing. Each shortcut checks that the script it stands for is the original; a mod's version runs otherwise. Lua files changed: five of LOUD's (see ui/data/loud/NOTICE.md), three of our hooks, and a new hook data/fixes-stock/hook/lua/system/utils.lua: table.deepcopy copies a weak table as an empty table, so the number of objects made at a drone hand-over no longer goes with the collector. fog92: the fog of war's picture and the minimap's are mixed from the last two beats' grids by the moment shown (MOHO64UI_FOG_GLIDE=0 turns it off). Fingerprints are identical to ui-90's; after a game's first engineering-drone hand-over ui-91 numbers its Lua objects differently from ui-90 (the deep copy fix). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-25): normal 4-AI game, 6,001 ticks, Reforged and Vanilla: identical to ui-90's recording, record = replay on one thread and on all cores; a player's game with 10 LOUD AIs, 38,001 ticks: identical to ui-90, one thread = all cores; every new shortcut switched off against on, 30,001 ticks: identical; thread-race guard SCMP_009 seed 777, 4 LOUD, 36,000 ticks: identical on one thread and all cores; LOUD on eight maps and two Adaptive games, 12,000 ticks: 0 "Error running" lines; AI smoke 38 of 38; online game of two programs on this PC with 16 threads against 3 and against 1: 0 desync; campaign, Survival, save and load, replays; app test 572 ok, 0 failed. |
| ui-92 (2026-12-26) | 153714e0... (a new release engine: src/core/workers.*, src/sim (6 files), src/app/main.cpp, render (17), ui (9); build-ui/dxcompiler.dll as ui-62's) | ui-91 + the next 5 stack lines (353 patches in all, applied in order from frozen copies). bottleneck (the picture and the beats' hand-over; the same game bit for bit): ships' places on the waves, the lights and the build beams' lights are worked out on the worker threads, effects are found by a kept name, a beat's copy to the interface copies less and on several threads, and the interface's store of units is refreshed on several threads; online, a beat no longer waits for a picture (MOHO64UI_NET_BEAT_RUN=0 turns that off). Every parallel part has a switch that turns it off; the lights, the waves and the unit store also have a check that works them out again on one thread and compares (the names stand beside the code they turn off; docs/ui-switches.md has the online ones only). prefsleave: settings changed during a game are kept when the game is left with Exit Game. trackzoom: the mouse wheel no longer ends following a unit. trail120: the burnt mark of the Seraphim T3 bomber's bomb has its proper size. tml2 (simulation, Reforged games only, data/fixes-stock/reforged-hook/firing/lua/sim/defaultweapons.lua): a launch order to a launcher that has launched before is no longer lost. Vanilla fingerprints are identical to ui-91's; Reforged games differ from ui-91 at tick 1 in UEF armies and later where launchers fire; with ui-91's launcher script they are identical. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-26): normal 4-AI game, 6,001 ticks: Vanilla identical to ui-91's, record = replay on one thread and on all cores in both modes; a player's game with 10 LOUD AIs, 38,001 ticks: identical to ui-91 with ui-91's launcher script, one thread = all cores as released; thread-race guard SCMP_009 seed 777, 4 LOUD, 36,000 ticks: identical on one thread and all cores; lights and build beams against one thread to tick 36,000: 0 different; LOUD on eight maps and two Adaptive games, 12,000 ticks: 0 "Error running" lines; AI smoke 38 of 38; online game of two programs on this PC with 16 threads against 3 and against 1: 0 desync; campaign, Survival, save and load, replays, Vulkan; app test 572 ok, 0 failed. |
| ui-93 (2026-12-26) | 1fc05c3a... (a new release engine: src/render/gfx_vulkan_dxc.cpp/.h, src/render/gfx_d3d12.cpp, src/ui/user/basics.cpp; build-ui/dxcompiler.dll as ui-62's) | ui-92 + the next 2 stack lines (355 patches in all, applied in order from frozen copies). A hotfix, drawing and interface only. sm65: on a Direct3D 12 system without shader model 6.5 (Windows 10 before version 2004, old graphics drivers) no shader is compiled for 6.5 any more; ui-92 did that for every lit shader because the ray tracing text stands in their source, and such a system refused them all: no terrain, units or water, then the graphics device was lost. MOHO64_SHADER_MODEL_60=1 makes any PC behave like such a system (for tests). Not yet confirmed on a real PC of that kind. openurl99: a web link opened from the game starts the browser in Windows' own folder, no longer in the game's build folder, where the browser could keep the next update from being put in place. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-26): normal 4-AI game, 6,001 ticks, Reforged and Vanilla: identical to ui-92, record = replay on one thread and on all cores; a player's game with 10 LOUD AIs, 38,001 ticks: identical to ui-92; thread-race guard SCMP_009 seed 777, 4 LOUD, 36,000 ticks: identical on one thread and all cores; the 10-AI game drawn from minute 15 to 20 with MOHO64_SHADER_MODEL_60=1, without it and with Vulkan: 0 refused pipelines, 0 script errors, the same speed with and without the switch; LOUD on eight maps and two Adaptive games, 12,000 ticks: 0 script errors; AI smoke 38 of 38; campaign, saved and loaded, Survival, replays: pass; online game of two programs, 16 threads against 3 and against 1: no desync; full app test with launcher 0.23.10: 572 ok, 0 failed. Not proven: a real PC with Windows 10 before version 2004, a match between two real PCs, the Linux program. |
| ui-94 (2026-12-26) | 04eab377... (a new release engine: src/sim/commands.cpp, src/sim/sim_view.*, render/{frame.h,icons.*,prop_pick.cpp,sim_frames.cpp,world.cpp}, ui/app/{main,game_session}.*, ui/maui/worldview.cpp, ui/user/{session_bindings,sound_bindings,user_state,user_units}.*; build-ui/dxcompiler.dll as ui-62's) | ui-93 + one patch of 55 files (delta94.patch), 26 of them new tests. Interface: deadscreen (a game whose interface stopped with a script error before its screen could be played on goes back to the menu with the error, before READY is sent). Render: the original look's glow begins at 0 and a map's own glow is at most 0.125; no deposit mark under a building; one frame size for a radar mark never seen; the fog setting Unexplored reaches the picture; the mouse finds wrecks under water. Sound: the listener keeps the usual lean while the player turns the camera. Simulation, Reforged only: a factory whose upgrade is done no longer counts down the orders it handed over; build drones go with an engineer loaded into a transport (and show no life bar); nuclear blasts stand still; shield marks on the shell; split torpedoes; a double click on an upgrading extractor queues its storages. Lua, AI: LOUD's nuke behaviour (LeadTarget), AIBrain made a class of its own so that a mod's class made from it keeps our AI hooks. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-26): normal 4-AI game, 6,001 ticks: Vanilla identical to ui-93, Reforged differs from tick 4720 through the drone fix alone (identical with ui-93's EffectUtilities.lua), record = replay on one thread and on all cores in both; a player's game with 10 LOUD AIs, 38,001 ticks: one thread and all cores identical, script errors 0 (ui-93: 4); thread-race guard SCMP_009 seed 777, 4 LOUD, 36,000 ticks: identical on one thread and all cores; the 10-AI game drawn from minute 15 to 20 with MOHO64_SHADER_MODEL_60=1, without it and with Vulkan: 0 refused pipelines, 0 script errors; LOUD on eight maps and two Adaptive games, 12,000 ticks: 0 script errors; a generated map, 24,000 ticks: replays identical, one LOUD script error as an AI was beaten (platoon.lua 873, fixed for the next build); AI smoke 38 of 38; campaign, saved and loaded, Survival, replays: pass; online game of two programs, 16 threads against 3 and against 1: no desync; three programs, one with a broken screen: it leaves with the error, the others stay identical; full app test with launcher 0.23.10: 572 ok, 0 failed. Not proven: a match between two real PCs, the Linux program. |
| ui-95 (2026-12-26) | f491b072... (a new release engine: src/sim/{replay,sim}.*, ui/app/{game_session,machine_info,run_window}.cpp, ui/maui/worldview.cpp, render/{world,water,sight,ribbons}.*, ui/user/{keymap,prefs,user_state,user_units}.*; build-ui/dxcompiler.dll as ui-62's) | ui-94 + one patch of 52 files (delta95.patch), 20 of them tests. Interface: the formation preview; a search box in the Options; Show Frame Rate and the frame limits 30 and 45; the campaign unit limit; the lobby settings ReforgedScores, ReforgedEmptyStarts, ReforgedMapReclaim and ReforgedMapWrecks; the settings file is kept when another program holds it or two games run. Drawing: the original look's glow limited (102), water at steep coasts (111: water.cpp [coastwall], sight.cpp [seasight]), contrails in the original look (136: ribbons [contrailold]). Simulation: with the standard settings as ui-94; Reforged only: the map settings (hook package mapsettings) and the map symbols (rule 69). LOUD: a guard in platoon.lua for a beaten AI. Replay files: the build's name as the last entry of the scenario table (ReforgedBuild); it is taken out again when a file is read. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-26): normal 4-AI game, 6,001 ticks, Reforged and Vanilla: identical to ui-94, record = replay on one thread and on all cores; a player's game with 10 LOUD AIs, 12,001 ticks on all cores and on one thread and 38,001 ticks on all cores: identical to ui-94; thread-race guard SCMP_009 seed 777, 4 LOUD, 36,000 ticks: identical on one thread and all cores; the 10-AI game drawn from minute 15 to 20 with MOHO64_SHADER_MODEL_60=1, without it and with Vulkan: 0 refused pipelines, 0 script errors; LOUD on eight maps and two Adaptive games, 12,000 ticks: 0 script errors; a generated map, 24,000 ticks: replays identical, 0 script errors; AI smoke 38 of 38; campaign, saved and loaded, Survival, replays: pass; online game of two programs, 16 threads against 3 and against 1: no desync; full app test with launcher 0.23.11 and server 0.9.2: 573 ok, 0 failed. Not proven: a match between two real PCs, the Linux program. |
| ui-96 (2026-12-26) | b2fc8f09... (a new release engine: src/core/vfs.*, src/script/script_state.*, src/sim/sim.*, ui/app/{game_session,main,menu_flight}.cpp, render/{effects,lights,particles,ribbons,world}.*; build-ui/dxcompiler.dll as ui-62's) | ui-95 + one patch of 37 files (delta96.patch), 9 of them tests. Drawing, Reforged look: shots, muzzle flashes and hits by the hour of the day (93: [shotday]). Interface: a fabricator switched off for want of energy says Low power, and the fabricators bar keeps clear of the menu buttons (113: fabpanel.lua, unitview.lua, economy defaultunits.lua); unit pictures and strategic icons of mods are found when several unit mods are on (Vfs::Share); the notice for rules a mod breaks names the mod, the line and the script's error (138). LOUD's AI: gateways (131: economybuildconditions.lua, platoon.lua, loudutilities.lua, loud_ai_engineer_factory_builders.lua: a full energy store is enough, wider places to build, an ally's gateway no longer counts as its own, a rest after a refusal) and three guards against script errors. Simulation, Reforged only: the Seraphim launcher's torpedo splits when its target is gone (SANHeavyCavitationTorpedo02). Games with LOUD's AI or that torpedo go differently from ui-95's; others the same. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-26): Normal 4-AI game, 6,001 ticks, Reforged and Vanilla: identical to ui-95; record = replay on one thread and on all cores; A player's game with 10 LOUD AIs, 12,001 ticks: all cores and one thread identical; differs from ui-95 from tick 3,016 on, as meant (LOUD's gateway rules); The same game, 38,001 ticks (63 minutes) on all cores: plays to the end, 0 script errors; Two LOUD AIs with the new gateway rules against two without, three maps, 24 games: 11 games ended, the side with the new rules won 10; 13 reached the time limit; Thread-race guard: Seton's Clutch, 4 LOUD AIs, 36,000 ticks recorded on all cores: replays on one thread and on all cores identical over 36,001 ticks; The 10-AI game drawn from minute 15 to 20, as on an older system, as usual, and with Vulkan: all three play to the end: 0 script errors, no graphics set-up refused by the driver, the graphics card never lost; LOUD on eight maps and two Adaptive games, 12,000 ticks: all ten run to the time limit or to a winner, 0 script errors; LOUD on a generated map, 24,000 ticks: replays on one thread and on all cores identical, 0 script errors; Campaign mission in Reforged and in Vanilla, played, saved and loaded; a Survival game; watching replays: all pass; Online game of two programs on this PC, 16 threads against 3 and against 1: both sides identical, no desync; AI smoke (38 games): 38 of 38, 0 script errors; Full app test with launcher 0.23.12 and server 0.9.2: 573 ok, 0 failed. Not proven: a match between two real PCs, the Linux program. |
| ui-97 (2026-12-26) | fa1b4dc9... (a new release engine: src/sim/{ai_threat,ai_platoon}.*, render/{dds,decals,ribbons,gfx_d3d12,gfx_vulkan}.cpp, render/gfx.h; build-ui/dxcompiler.dll as ui-62's) | ui-96 + one patch of 54 files (delta97.patch), 2 of them tests. LOUD's AI (140): it sees the unit labels of LOUD's own game (cats.lua: 50 labels, a view of its own, other AIs and the game's rules see what they saw) and LOUD's strength numbers (threat.lua; [loudthreat]: threat maps and platoon sums read them for its armies only); two factories at once at one base; planes for repair take the nearest pad with room and do not wait for ever at a full one. Drawing, original look: a flash's glow is alpha x alpha and an adding beam's glow its own alpha, as in the original's effects (139: [flashglow], [beamglow]); DDS pictures of 16 bits, brightness with and without alpha, are read. The report lists the cards Vulkan offers ([cardsseen]). Games with LOUD's AI go differently from ui-96's; others the same. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-26): Normal 4-AI game, 6,001 ticks, Reforged and Vanilla: identical to ui-96; record = replay on one thread and on all cores; LOUD's AI in ui-97 against LOUD's own game on the original engine, four LOUD AIs, 24,000 ticks (16 games of the original, 8 each of ui-96 and ui-97): standing still for over 2 minutes, original / ui-96 / ui-97: ships 16 / 42 / 22 %, land units 15 / 11 / 9 %, aircraft 3 / 6 / 4 %; engineer jobs that end at once, per army: 1 / 403 / 75; Two of ui-97's LOUD AIs against two of ui-96's, three maps, 6 games of 60 minutes: no game was decided; units killed 3 % more, mass collected 1 % more: about even; A player's game with 10 LOUD AIs: 12,001 ticks on all cores and on one thread identical; 38,001 ticks (63 minutes) play to the end, 0 script errors; Thread-race guard: Seton's Clutch, 4 LOUD AIs, 36,000 ticks recorded on all cores: replays on one thread and on all cores identical over 36,001 ticks; LOUD's AI with BrewLAN, Total Mayhem and BlackOps EXUnits on, 20,000 ticks: plays to the time limit, 0 script errors; Online game with LOUD's AI, two launchers and two games on this PC, one thread against all cores: 25 checks ok, both sides identical over 20,082 beats, no desync; The 10-AI game drawn from minute 15 to 20, as on an older system, as usual, and with Vulkan: all three play to the end: 0 script errors, no graphics set-up refused by the driver, the graphics card never lost; Beams and flashes in the original look: pictures on Direct3D 12 and on Vulkan look the same; LOUD on eight maps and two Adaptive games, 12,000 ticks: all ten run to the time limit or to a winner, 0 script errors; LOUD on a generated map, 24,000 ticks: replays on one thread and on all cores identical, 0 script errors; Campaign mission in Reforged and in Vanilla, played, saved and loaded; a Survival game; watching replays: all pass; Online game of two programs on this PC, 16 threads against 3 and against 1: both sides identical, no desync; AI smoke (38 games): 38 of 38, 0 script errors; Full app test with launcher 0.23.12 and server 0.9.2: 573 ok, 0 failed. Not proven: a match between two real PCs, the Linux program. |
| ui-98 (2026-12-27) | 6bf8df5e... (a new release engine: src/script/script_state.*, src/sim/{build,transport,sim_view}.*, render/{water,beat_digest}.cpp, ui/app/main.cpp, ui/user/{user_state,user_units,range_rings,beat_copy}.*; build-ui/dxcompiler.dll as ui-62's) | ui-97 + one patch of 24 files (delta98.patch) and one picture of our own. Start: a mod whose code breaks an interface script is left out of the interface for that game, with a notice that names it (142: [brokenmod], brokenmods.lua); the simulation never leaves a mod out. Building: a wreck of the same kind is rebuilt on and the other things on the ground are cleared, in Vanilla at the original's ticks (141 a: [clear141], [rebuild141]); missions keep Reforged's torpedo rules (b: [campaign141]); circles (c: [rings141], rules/70-range-rings.lua); the Atlantis surfaces first (d: [surface141]); Aeon bolts, own picture (e: [bolt141], ui/data/remastered). Survival: boss round, pauses, air raids, mixed experimentals, no resource upgrade on support commanders, the no-missiles line (47, 48, 105: [surv47]). Sea: small lights add 0.05 by day and 0.18 at night, not 0.35 (93: [seaflash]). Vanilla, campaign and Survival games go differently from ui-97's. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-26 and 27): Normal Reforged game, 4 AIs, 6,001 ticks: identical to ui-97; record = replay on one thread and on all cores; Vanilla game, 4 AIs, 6,001 ticks: differs from ui-97 from tick 11 on purpose (builders now clear trees, rocks and wrecks first); record = replay on one thread and on all cores; A player's game with 10 LOUD AIs: identical to ui-97 over 12,001 ticks on all cores and on one thread, and over 38,001 ticks (63 minutes); 0 script errors; Thread-race guard: Seton's Clutch, 4 LOUD AIs, 36,000 ticks recorded on all cores: replays on one thread and on all cores identical over 36,001 ticks; The 10-AI game drawn from minute 15 to 20, as on an older system, as usual, and with Vulkan: all three play to the end: 0 script errors, no graphics set-up refused by the driver, the graphics card never lost; Broken mods: one that breaks a part of the interface, one that stops the start: the first is left out and the game starts; the second is named in the message; The five campaign faults, Survival's three changes, the light on the sea: each tried before and after the change; the fault shows before and is gone after; LOUD on eight maps and two Adaptive games, 12,000 ticks: all ten run to the time limit or to a winner, 0 script errors; LOUD on a generated map, 24,000 ticks: replays on one thread and on all cores identical over 24,001 ticks, 0 script errors; Campaign mission in Reforged and in Vanilla, played, saved and loaded; a Survival game; watching replays: all pass; Online game of two programs on this PC, 16 threads against 3 and against 1: both sides identical, no desync; AI smoke (38 games): 38 of 38, 0 script errors; Full app test with launcher 0.23.12 and server 0.9.2: 573 ok, 0 failed. Not proven: a match between two real PCs, the Linux program. |
| ui-99 (2026-12-27) | 95bb2307... (a new release engine: src/sim/{build,session,sim_view}.*, render/{blasts,decals,effects,lights,terrain,world,beat_digest}.*, ui/maui/worldview.cpp, ui/user/{keymap,user_state,user_units}.*; build-ui/dxcompiler.dll as ui-62's) | ui-98 + one patch (delta99.patch). Drawing, Reforged look: explosion flashes light the ground and units, shells flash where they strike, dust ring and hole edge (144: [blastflash], [dentedge]). Reforged battles: engineers repair units on the move ([movrepair]); the reclaim box takes one kind with Alt ([onekind]). Interface: healing rate, build stages with arrows, green frame on automatic overcharge, Extractor Snap, Interface Scale first, automatic overcharge out of the damage a second, the list of keys for the launcher ([regenshown], [chainorder], [ocframe], [farsnap], [scalefirst], [keypage]), a profile for players who never opened the main menu ([noprofile]). GetFocusArmy in the game's scenario scripts no longer changes the simulation, in Vanilla too ([focusarmy], now in the plain hooks). Inside, not offered yet: a campaign mission with partners ([coop], only with the game option ReforgedCoop). Reforged games go differently from ui-98's once an engineer repairs a moving unit. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-27): Vanilla game, 4 AIs, 6,001 ticks: identical to ui-98; record = replay on one thread and on all cores; Normal Reforged game, 4 AIs, 6,001 ticks: differs from ui-98 from tick 5,135 on purpose (repairs on the move); with that one rule switched off in a test copy: identical; record = replay on one thread and on all cores; A player's game with 10 LOUD AIs: identical to ui-98 over 12,001 ticks on all cores and on one thread; over 38,001 ticks (63 minutes) the copy without the repair rule is identical to ui-98; 0 script errors; Thread-race guard: Seton's Clutch, 4 LOUD AIs, 36,000 ticks recorded on all cores: replays on one thread and on all cores identical over 36,001 ticks; The 10-AI game drawn from minute 15 to 20, as on an older system, as usual, and with Vulkan: all three play to the end: 0 script errors, no graphics set-up refused by the driver, the graphics card never lost; A battle of 2 x 160 land units with and without the new explosions, three runs each in turns: 11.40, 11.54 and 11.07 ms a frame with them, 11.51, 11.55 and 11.03 without: no cost to measure; Repair on the move, the reclaim box with Alt, Extractor Snap, the comforts, the list of keys: each tried in the game, Reforged and Vanilla; all pass; LOUD on eight maps and two Adaptive games, 12,000 ticks: all ten run to the time limit or to a winner, 0 script errors; LOUD on a generated map, 24,000 ticks: replays on one thread and on all cores identical over 24,001 ticks, 0 script errors; Campaign mission in Reforged and in Vanilla, played, saved and loaded; a Survival game; watching replays: all pass; Online game of two programs on this PC, 16 threads against 3 and against 1: both sides identical, no desync; AI smoke (38 games): 38 of 38, 0 script errors; Full app test with launcher 0.23.13 and server 0.9.3: 574 ok, 0 failed. |
| ui-100 (2026-12-27) | 05fd5082... (a new release engine: render/{beat_digest,effects,frame,particles,post,sim_frames,terrain,world}.*, ui/app/game_session.cpp) | Drawing: a wide glowing area gives at most 35 % on top in the original look's glow (146: [wideglow]); the ground's corners by the water's edge take smoothed heights, in the picture and in the sun's shadow maps (148: [shoresmooth]); particles and bands in step with what carries them (149, 159, 147: [instep]); the glow under hovering units on every ground ([hoverglow]). Survival: scores written whole (151); waves off the cliffs, a stuck or air-only last enemy no longer holds the round (153). A loaded campaign save's speed can be changed again (152). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-27): Reforged and Vanilla games, 4 AIs, 6,001 ticks each: identical to ui-99; record = replay on one thread and on all cores; A player's game with 10 LOUD AIs: identical to ui-99 over 12,001 ticks on all cores and on one thread, and over 38,001 ticks (63 minutes); Thread-race guard: Seton's Clutch, 4 LOUD AIs, 36,000 ticks recorded on all cores: replays on one thread and on all cores identical over 36,001 ticks; The 10-AI game drawn from minute 15 to 20, as on an older system, as usual, and with Vulkan: all three play to the end: 0 script errors, no graphics set-up refused by the driver, the graphics card never lost; The ground of a paused 10-AI game seen from far out, drawn the old and the new way in turns (2560x1440): 11.4 and 11.7 ms a frame; closer in no difference; 500 shields on a 5 km map, original look with its glow: white on ui-99, the shields' own blue on ui-100; Shots of all four commanders and the engines of aircraft, a picture every hundredth of a second: trails begin at the muzzle; glow and smoke stay with what makes them; Reforged Survival, Crater, Ranked, round 26 (431 walkers): 87 landed on steep ground and 101 without a way in before, none now; a score of 5,000,000,000 is written whole; recorded games replay the same; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all pass; the speed keys work after loading; Online game of two programs on this PC, 16 threads against 3 and against 1: both sides identical, no desync; AI smoke (38 games): 38 of 38, 0 script errors; Full app test with launcher 0.23.14 and server 0.9.4: 574 ok, 0 failed. |
| ui-101 (2026-12-27) | 614b6e90... (a new release engine: render/{prop_pick,textures,world,world_picture}.*) | Drawing: a block-compressed picture is never begun at a size that is not a multiple of four (172: [cutsize]); the ground an unseen building levels, its light and the shore wait until the army sees the place (176, 190: [groundhid]); every mark not in sight has the one frame, place and pointing box (190); a wreck under the pointer comes before trees and rocks (173: [wreckfirst]). Interface: an enemy's upgrades, progress and income are not told in Reforged (169: [enemystate]); mods' own unit pictures (162: [modpictures]); the running upgrade of a support factory (168); the players' list of the waiting screen (167); an announcement without a place (145: [announceplace]). A new unit's number starts without the veterancy of the unit that had it before (180: [vetfresh]). Online: returning players are told of each other and of the marks they need (174: [twoback], ui/net/beat_exchange_net.*, src/sim/lockstep.*, ui/app/game_session.cpp). Orders: the spreading key's transports (184: reforged/distribute.lua, distribute_sim.lua, versioned by the callback's Fresh), the ferry (185). A save made with other rules asks the launcher for its version (183: [oldsave], ui/user/special_files.cpp, reforged/oldsave.lua, data/same_rules.txt). Factory list row for mobile factories (182); ability lines after the Reforged balance (186: rules/71-ability-texts.lua). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-27): Reforged and Vanilla games, 4 AIs, 6,001 ticks each: identical to ui-100; record = replay on one thread and on all cores; A player's game with 10 LOUD AIs: identical to ui-100 over 38,001 ticks (63 minutes); Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replays on one thread and on all cores identical; The 10-AI game drawn as on an older system, as usual, and with Vulkan: all three play to the end: 0 script errors, no graphics set-up refused by the driver, the graphics card never lost; Shots with Texture Detail at Medium on a card made to refuse the uneven pictures: ui-100: 5 pictures refused, solid bars; ui-101: none refused, the right colours; An enemy base under the fog: ui-100: 3 pale patches, and a factory on radar levels the shore; ui-101: neither, until a scout sees the place; also after a lost graphics device and a restarted battle; The mark of a unit seen before, on radar only: ui-100: its own frame and size; ui-101: the same as an unknown unit's; A wreck between trees, clicked three times: ui-100: the trees 3 of 3; ui-101: the wreck 3 of 3; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all pass; no script errors while playing (69 before); Reforged Survival, played and replayed: all pass, both replays the same; Online game of two programs on this PC, 16 threads against 3 and against 1: both sides identical, no desync; Three programs online, two leave and come back together (0 to 7 seconds apart, also with line delay): all programs equal over 1,272 beats, no desync, the game stands still for 2 seconds at most; AI smoke (38 games): 38 of 38, 0 script errors; 36 tanks and 3 transports, one load order: before: nobody aboard; ui-101: 12 in each; Ferry with 10 tanks: before: none taken; ui-101: all flown over; Campaign saves of ui-98, ui-99 and ui-100 continued: ui-99 and ui-100: the same course on ui-101; ui-98: continued with ui-98, which the launcher fetches by itself; Full app test with launcher 0.23.15 and server 0.9.4: 574 ok, 0 failed. |
| ui-102 (2026-12-27) | 0a204f28... (a new release engine: render/{decals,icons,sim_frames,world,world_picture}.*) | Map: symbols of their own for Percival, Brick, Salvation and 17 experimentals (181, 188: rules/69-map-symbols.lua, ui/data/mapicons, drawn by ui/tools/make_mapicons.py; a mod's own symbols win; no gold bar over these). Drawing: the selection frame of ships and flying units, flat at the unit's own height as in the original (194: Decals::AddAloft, DrawAloft, World::AddBrackets); a hit's flash goes with the shield it was made on (179); the Mole sits higher in the Cybran transport's clamps (191: DockLift, picture only). Interface: scrolling at the right and bottom edge from the last two pixels on (155: worldview.cpp). A saved game that catches up copies only the last beat of each step in full for the picture and the interface (152: ui/user/beat_copy.cpp, user_state.h, user_units.cpp, ui/app/game_session.*). AI: LOUD: an engineer no longer asks for ever for a shipyard place that the game refuses at the map's edge (178: [yardedge], ui/data/loud/ai/aibuildstructures.lua, sea factories only). data/same_rules.txt may name a build 'without loud': the same rules, except for games with that AI (ui/user/special_files.cpp). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-27): Reforged and Vanilla games, 4 AIs, 6,001 ticks each: identical to ui-101; A player's game with 10 LOUD AIs: 38,001 ticks, identical to ui-101, 0 script errors; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: 36,000 ticks; the replays on one thread and on all cores are identical to it; The 10-AI game drawn as on an older system, as usual, and with Vulkan: 0 script errors, nothing refused or lost; The same battle drawn by ui-101 and ui-102 at minute 15, running, then paused with nothing and with units selected: milliseconds a frame, ui-101 / ui-102: running 11.0 / 10.8; paused, whole map 9.3 / 9.8, near 6.9 / 7.0; with 103 units selected 10.1 / 10.4 and 7.8 / 7.8; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: 0 failed; the loaded games and the replays equal the played ones; Reforged Survival, played and replayed: 0 failed; both replays equal over 6,695 lines of the record; Online game of two programs on this PC, 16 threads against 3 and against 1: equal over 6,632 and 7,127 beats, no desync; AI smoke (38 games): 38 of 38, 0 script errors; A campaign save of 8,000 beats loaded: 12.3 seconds before, 8.0 now; the loaded game equals the saved one over 8,093 beats; Selected ships and flying planes, both looks, Direct3D 12 and Vulkan: ui-101: only the health bar; ui-102: the frame too; Map icons with Total Mayhem and other mods that bring their own: the mods' icons win; the battle itself is the same over 2,902 beats; AI: LOUD on High Noon, seed 82: before: no shipyard; ui-102: shipyard at minute 11, first ship at minute 13. |
| ui-103 (2026-12-28) | 17dc7678... (a new release engine: src/core/{vfs,interface_only}.*, src/script/script_state.cpp, ui/user/identity.cpp, render/gfx_vulkan.cpp) | AI: the original's AIs beside a LOUD AI stood still, because both kept the map's path markers under one name in two shapes; LOUD's is ScenarioInfo.LoudPathGraphs now (197: [pathgraphs], ui/data/loud/{loudutilities,platoon,ai/aiattackutilities}.lua). Online version check: files that only the interface reads (/lua/ui, keymap, options, skins, web and four single files) are left out of it (1: [uifiles], core/interface_only.h); a battle that reads one says so in the log; with LOUD's own scripts everything counts as before. Vulkan: a card of its own, then a processor's graphics, then other kinds, last a software driver (50: [cardorder]). data/same_rules.txt: ui-99 to ui-102 'without loud'. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-28): Reforged and Vanilla games, 4 AIs, 6,001 ticks each: identical to ui-102, tick by tick; A player's game with 10 LOUD AIs: identical to ui-102 over 38,001 ticks; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replayed on one thread and on all cores: identical over 36,001 ticks; The 10-AI game drawn as on an older system, as usual, and with Vulkan: script errors 0, refused pipelines 0, lost devices 0 in all three; The same battle drawn by ui-102 and ui-103 at minute 15, running, then paused with nothing and with units selected: running 10.9 and 10.9 ms a frame (two runs each); paused near a base 6.9 and 6.9 ms; paused with the whole map in view 9.1 to 9.8 (five runs) and 9.7 to 9.8 ms (two runs): the same ui-102 program varies that much from run to run; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all checks good in both (14 played, 10 after loading, each); Reforged also replayed twice, equal over all 3,247 steps; Reforged Survival, played and replayed: played to the end of the test; two replays equal over all 7,100 steps; Online game of two programs on this PC, 16 threads against 3 and against 1: equal over 6,633 and 7,133 steps; dropped players came back in three more games, two of them at once in two games: equal again; AI smoke (38 games): 38 of 38, script errors 0; AI: LOUD beside one of the game's own AIs (Adaptive, Rush), Seton's Clutch, 15 minutes, two games: ui-102: 1 unit each (the commander); ui-103: 349 and 389 units, 274 and 251; Online version check, two copies that differ: in files of the interface only: ui-102 refuses, ui-103 lets them play; in a file of the battle: refused in both, and the folder is named. |
| ui-104 (2026-12-28) | d191c4b8... (a new release engine: src/sim/{formation,ai_platoon}.cpp, ai_threat.h) | AI: LOUD only, 200 to 211: LOUD's seven group shapes for its armies (ui/data/loud/formations.lua, asked by sim/formation.cpp for a group of LOUD units alone); signals its own game gives it (signals.lua, unithooks.lua); all its bonuses (buff.lua); its labels in lists written as text (cats.lua), its threat numbers (threat.lua); planes heal in its refit; a recharging shield counts as on; the gateway's jobs; base places after a fight; guards for armies that were defeated meanwhile. data/same_rules.txt: ui-99 to ui-103 'without loud'. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-28): Reforged and Vanilla games without a LOUD AI, 4 AIs, 6,001 ticks each: identical to ui-103, tick by tick; A battle of 10 LOUD AIs, played on all cores and on one thread: identical over 38,001 ticks, script errors 0; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replayed on one thread and on all cores: identical over 36,001 ticks; The 10-AI game drawn as on an older system, as usual, and with Vulkan: script errors 0, refused pipelines 0, lost devices 0 in all three; Speed, ui-103 and ui-104: 10 LOUD AIs, the first 30 minutes calculated as fast as possible: 96 and 112 s (three runs each); ui-104's battle holds 12.8 % more units on average. Drawn at minute 15: running 11.1 and 11.6 ms a frame, paused with the whole map in view 9.7 and 9.8 ms (one run each); Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all checks good in both (14 played, 10 after loading, each); Reforged also replayed twice, equal to each other over all 3,642 steps; Reforged Survival, played and replayed: played to the end of the test; two replays equal over all 7,745 steps; Online game of two programs on this PC, with Reforged AIs and with two LOUD AIs: equal over 6,634, 7,129 and 12,132 steps; script errors 0; AI smoke (38 games): 38 of 38, script errors 0; LOUD's formations: places in all seven shapes against LOUD's own functions: 700 of 700 comparisons identical; 8 battles of 40 minutes, 4 LOUD AIs, against the same battles in LOUD's own game (fights per 100 unit minutes): land 0.76 against 0.85, air 1.20 against 1.08, sea 0.60 against 0.57; Transports waiting over 5 minutes for repair, average per army: before the repair 1.5; ui-104: 0. |
| ui-105 (2026-12-28) | 5d0e9951... (a new release engine: src/sim/{build,commands,transport,combat}.cpp, ui/app/{window,window_sdl}.cpp) | 213: a unit without abilities has no list instead of an empty one (rules/71-ability-texts.lua). 214: area reclaim's click limit (areareclaim.lua); no step back from a fitted suite (reforged/enhance.lua); plans leave out what the army may not build (futurebuild.lua, factories/lua/simInit.lua, UserSync.lua); tiers in the spawn window by category (createunitfilters.lua); the target menu closes with its selection; a paused silo stops its helpers, in Vanilla a Stop drops the missile (SiloHeld, SiloStop); the repair order finds a structure's wreck under a unit's (SimCallbacks.lua); only sensors spread in a row (placerings.lua); HARMS on layer Sub (rules/66-sinking.lua). 216: the target search asks for the ground between only when the enemy would be taken (combat.cpp FindBestEnemy; same games). 220: names for the keys of mouse buttons 4 and 5, the wheel's button clicked without a drag is key MiddleMouse (keymap/keyNames.lua, properKeyNames.lua, window*.cpp). data/same_rules.txt: only ui-105. Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-28): Reforged and Vanilla games, 4 AIs, 6,001 ticks each, against ui-104: identical to ui-104, tick by tick; The faster target search alone, with ui-104's rules: three maps, 7,001 to 9,001 ticks: identical to ui-104, tick by tick; A battle of 10 LOUD AIs, played on all cores and on one thread: identical over 38,001 ticks, script errors 0; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replayed on one thread and on all cores: identical over 36,001 ticks; The 10-AI game drawn as on an older system, as usual, and with Vulkan: script errors 0, refused pipelines 0, lost devices 0 in all three; 904 Total Mayhem units on Seton's Clutch at ten-fold speed, ui-104 and ui-105 (two runs each): one step of the battle 2.7 and 2.4 ms; the longest 53 to 56 and 27 to 28 ms; Frames, ui-104 and ui-105: running 11.8 and 11.6 ms, paused with the whole map in view 9.7 and 9.4 ms, near 8.5 and 8.5 ms (one run each); Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all checks good in both (14 played, 10 after loading, each); two replays equal over all 3,697 and 3,533 steps; Reforged Survival, played and replayed: played to the end of the test; two replays equal over all 7,620 steps; Online game of two programs on this PC, with Reforged AIs and with two LOUD AIs: equal over 6,633, 7,132 and 12,127 steps; script errors 0; AI smoke (38 games): 38 of 38, script errors 0; Every key action, in Reforged and in Vanilla: 28 key tests side by side with ui-104: the same result in every one; Each fix with its own test, before and after: all good after the repair. |
| ui-106 (2026-12-29) | e36c360b... (a new release engine: src/sim/{lockstep,replay,reforged_ai,build}, ui/net/{beat_exchange_net,lobby_core}, ui/app/{game_session,main}, render/{gfx_d3d12,world}) | 229: a player who left is let back in only when every player in the game has marked the same ask of theirs, and they ask only when linked to everybody (Lockstep::LetBackIn, RejoinReach; docs/ui-net-game.md); until then the others play on, after 60 s the returning game says whom it could not reach and closes (RejoinGiveUp, gamemain.lua SC64RejoinNote, playerlines.lua). A return asked by a program that has ended is void for the new one. A replay of an online game with a watcher keeps every player's id in its header (WithIdsMark, taken out again on reading), so that one can come back into such a game. The log says when each link came up. 223: the Reforged AI's levels Advanced and Extreme (Extreme is in the code, not offered in a lobby): the economy by its own forecast (eco/grow.lua, with ReforgedFast.EcoUnits, Reclaimers and ReclaimAhead in reforged_ai.cpp), the campaign, one front sent out when the fight simulator foretells a win, with waves after it (campaign.lua), a full store into more factories, tier-3 steps and units (r19Outlet), no building in a land factory's way out (R17Clear, AdjInExit), a budget of its own for anti-air and the fighters as one wing (r19AntiAir, r19Fighters). Off, as in ui-105, under the test global ReforgedR18Off. The other levels are unchanged. In team games each army takes on its share of the living enemies, never less than what is seen of its target, and allied units near the front count in the forecast; no campaign at an enemy land units cannot reach, at a defeated army's buildings, or in the Survival modes; without the engine functions the levels play as in ui-105. Known limits: no landing across water, and where no land way leads to an enemy the income still goes mostly into land units, with few aircraft and ships; a front waits for heavy units far behind it, so attacks on large maps can be slow; an army can march on to a defeated enemy's start for some minutes; many engineers can repair the commander for minutes while the economy waits (as in ui-105). Ideas from M28AI by maudlin27. 228: the lobby option Survival: a squad's formation faces its target (survival_squads.lua Formed); Reforged Survival never calls it. 232: a drawing list the card refuses is not run, the device is made anew, and Safe Graphics goes one level further after a loss soon after the last; a closing message says what to do (gfx_d3d12.cpp, game_session.cpp). 150: mass and hydrocarbon icons are 16 pixels wide at every zoom in the original look (world.cpp). 233: a language row in Options, Interface (options.lua, locru.lua). 119 (Reforged): a launch click on an empty silo is an order that waits for the missile (unitkeys SimCallbacks.lua). 127 (Reforged): the unit panel says Low power while a radar, sonar, omni, stealth or cloak is dark for want of energy (intel Unit.lua, unitview.lua). data/same_rules.txt: only ui-106 (new rules: saves and replays of ui-105 and older go on in their own version). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-29): Reforged and Vanilla games, 4 AIs, 6,001 ticks each, played again from their replays: identical on one thread and on all cores; with the classic AIs also identical to ui-105; A battle of 10 LOUD AIs, played on all cores and on one thread: identical over 38,001 ticks; script errors 0; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replayed on one thread and on all cores: identical over 36,001 ticks; The new Reforged AI (Advanced): 22 games of up to 60 minutes, one against one: against ui-105's 13 won, 2 lost, 3 undecided; against AI: LOUD 4 of 4 won. 54 more games in this build (teams, free-for-all, Survival, mods, options): its scripts raised no error. Saved and loaded at three points, and on one thread: identical over 21,002 ticks. Four of them to the end of the battle (31,902 ticks): both replays identical; A battle saved in ui-105, opened in ui-106: the game asks first, and nothing loads before the answer; its own saves load without a question; A player comes back into an online battle, three programs on this PC: one alone, two at once, away twice, a return cut off half-way, and with somebody watching: all came back, every game equal over all shared steps. Without a connection to one player the battle went on, and the returning game closed by itself; The replay of a battle with somebody watching: played on one thread and on all cores: equal over all 1,621 ticks; The 10-AI game drawn as on an older system, as usual, and with Vulkan: script errors 0, refused pipelines 0, lost devices 0 in all three; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all checks good in both (14 played, 10 after loading, each); all replays equal to their games; Reforged Survival, played and replayed: played to the end of the test; two replays equal to the game; Online game of two programs on this PC, with Reforged AIs (twice) and with two LOUD AIs: equal over 6,632, 7,133 and 12,128 steps; script errors 0; Short AI games: every AI level on several kinds of map: 38 of 38 games, script errors 0; LOUD's AI on small, large and Survival maps: eleven games: every defeat and every end at the same tick as in ui-105; Every key action, in Reforged and in Vanilla: 29 key tests side by side with ui-105: the same result in every one; Each fix with its own test: launching from an empty silo, Low power, Survival's heading, the language choice, transports' fuel, rocks: 136 checks, 0 failed. The graphics card that drops out: 8 checks in a test build of the same source, 0 failed. |
| ui-107 (2026-12-29) | a951d553... (a new release engine: src/sim/{commands,entities,navigation,sim_view,transport}, ui/user/{beat_copy,user_units}, ui/maui/worldview, render/{beat_digest,decals,icons,mesh_renderer,models,plants,ray_scene,sim_frames,tarmacs,terrain,world,world_picture}) | 256: distribute orders on G and Shift-G in every key preset (WASD: Shift-Z), where the player or a mod has nothing there; the key window's texts in Russian and shorter (hotkeys.lua, keydescriptions.lua, keybindings.lua, palette.lua); a right click on a queued upgrade takes it and the later steps that need it out of the queue, the tooltips say so (enhance.lua, construction.lua, unitviewDetail.lua); (Reforged) planes on a formation patrol or a formation attack-move go to refuel and repair by the plain patrol's rule and come back into the formation (commands.cpp, transport.cpp); (Reforged) the marks of shots at Larger and Largest are one original pixel larger and have a dark edge (icons.cpp). 256, the campaign's mission 2 (PR-03 again, since ui-85): a start that is asked about over and over gets its table of distances made again, so the 210 questions of a scout platoon in one beat take 0.1 to 0.3 s and not 1 to 2.4 s (busy PC); the answers are the same, compared 2,791 times (navigation.cpp). 257: without an army in focus a stealth field veils only its owner's and the owner's allies' units (world.cpp, sim_frames.cpp, world_picture.cpp). 258: parts on hidden bones are left out of the ray-traced scene, so a commander casts no shadow of upgrades it lacks (models.cpp, ray_scene.cpp). 252: moves in formation: a left click while the right button is held takes the next shape of the list, shown at once and kept for later orders (the interface always sent the first one); Alt with the right button held, and Ctrl with a right click, keep the group at one speed; Ctrl and Alt with a right click give the attack-move in formation (worldview.cpp, commandmode.lua). 250: the simulation's unit names reach the interface, so every commander shows its player's name, under the unit and in the unit panel, in a replay too; a name the player gives goes to the simulation, the others see it, and it stays when a saved game is loaded. Show Player Names, Allies Only covers the enemies' commanders, a commander given to another army, the panel's owner line and the score list (armynames.lua, unitview.lua, score.lua, options.lua). An enemy's unit under the mouse has its life bar and name. 248: the picture of burnt ground reaches 40 units past the map's edge and fades there, and the far level of shell holes and tracks ends at the edge: no dark band outside the map (tarmacs.cpp, terrain.cpp, plants.cpp). 242: AI: LOUD keeps its attack plan beside one of the game's own classic AIs, whose bases have no name (loudutilities.lua GetAlliedBases). 246: in missions, where the original's Campaign Branch mod puts the original's numbers on the plain support commander, its presets take them too; without that mod no value changes (rules/30-presets.lua, Blueprints.lua). 239: an upgrade's earlier step is no longer offered once a later one is fitted (enhance.lua); a small box with Shift held keeps area reclaim on (areareclaim.lua); strokes painted on the map follow the ground (paint.lua). 240: the spawn window's search ignores capitals, the Russian ones too, and has a filter for the usual test units (createunitfilters.lua). 239 (Reforged): an attack click on ground that no selected standing gun reaches is not given, so the old order stays, and a line says so (areaattack.lua); the Seraphim commander's aura has no gap between two refreshes (xsl0001_script.lua); the Mantis has the tier 1 tanks' map symbol (rules/69-map-symbols.lua). 243 (Reforged): a radar, sonar or omni finished in an energy shortage enters the energy watch after its own script, so that script no longer stops with an error; it goes dark after 5 ticks (intel Unit.lua). 249 (Reforged): the nuke an interceptor is after has a sphere of just under half the interceptor's step, 3 to 4.23, so the anti-nuke hits on its first pass; also with several nukes at once (collide Projectile.lua, weapon.lua). The Reforged AI's scripts are those of ui-106. data/same_rules.txt: only ui-107 (new rules: saves and replays of ui-106 and older go on in their own version). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-29): Reforged and Vanilla games, 4 AIs, 6,001 ticks each, played again from their replays; the Vanilla games also against ui-106: identical on one thread and on all cores; both modes also identical to ui-106; A battle of 10 LOUD AIs, played on all cores and on one thread: identical over 38,000 ticks (63 minutes, 5,395 units at the end); script errors 0; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replayed on one thread and on all cores: identical over 36,001 ticks; A battle saved in ui-106, opened in ui-107: the game asks first, and nothing loads before the answer; its own saves load without a question; Replays and saved games of ui-106 played through in ui-107, as a check of the rules: both replays with the game's own AIs identical over 6,001 ticks, the Vanilla save too. The Reforged campaign save and the replay with four LOUD AIs differ from the point where planes refuel by themselves, a new rule of this version. Players are not affected: an old replay or save goes on in the version that made it; A player comes back into an online battle, three programs on this PC: one alone, two at once, away twice, a return cut off half-way, and with somebody watching: all came back, every game equal over all shared steps. Without a connection to one player the battle went on, and the returning game closed by itself; The replay of a battle with somebody watching: played on one thread and on all cores: equal to the battle over all 1,621 ticks; The 10-AI game drawn as on an older system, as usual, and with Vulkan: script errors 0, refused pipelines 0, lost devices 0 in all three; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all checks good in both (14 played, 10 after loading, each); all replays equal to their games; Reforged Survival, played and replayed: played to the end of the test; two replays equal to the game; Online game of two programs on this PC, with Reforged AIs (twice) and with two LOUD AIs: equal over 6,632, 7,133 and 12,133 steps; script errors 0; Short AI games: every AI level on several kinds of map: 38 of 38 games, script errors 0; LOUD's AI on small, large and Survival maps, side by side with ui-106: eleven games; one script error, in the original game's own script on one map, the same as in ui-106; Every key action, in Reforged and in Vanilla, side by side with ui-106: 29 key tests: the same result in 26; in two of the others more checks pass than before; the last one still expected nothing on G, which now shares orders out; Each fix with its own test: 44 tests with 1,601 checks in a test build of the same source, and 15 of them with 405 checks in the released program: 0 failed. |
| ui-108 (2026-12-30) | c96812a0... (a new release engine: src/ai/unit_index, src/app/main, src/core/{profile,vfs,workers}, src/script/{script_state,threads}, src/sim/{ai_brain,ai_threat,build,combat,commands,effects,fingerprint,intel,session,sim_snapshot,units,write_trap}, ui/app/{game_session,main,run_window,window,window_sdl}, ui/draw/photo_file, ui/maui/{scaled_world_source,worldview}, ui/user/{identity,keymap,special_files,user_state,user_units}, render/{icons,ribbons,sight,terrain,world}) | 263: M28AI by maudlin27 is built in: mods/M28AI-Reforged, CC BY-NC-SA 4.0 (its LICENSE, CREDITS.md and CHANGES.md are in the folder; CHANGES.md lists what we changed in its files). The game adds the folder as a mod only when an army plays one of its keys (m28...), decided once from the host's setup, so every PC, the replay and a saved game say the same; its options come from the mod's own list. Without the folder, or on a map that is no skirmish map, the Reforged AI Advanced plays the seat, in Vanilla the Adaptive AI (session.cpp, src/app/main.cpp, ui/app/main.cpp, aibrain.lua, aitypes.lua, lobbyOptions.lua, tooltips.lua, UserSync.lua, identity.cpp, special_files.cpp). Only in a game with it: UnitId and EntityId on units, the list of forbidden units, the category of the Aeon tactical missile defence's range, the categories of the factory modules, and the Cybran naval factories can be paused before their first build (sim/Unit.lua, simInit.lua, rules/72-m28.lua, mobile-factories, urb0103, urb0203, urb0303). A folder of that name in the player's own mods neither replaces nor adds a file of the built-in one (vfs.cpp). The chat window shows the AIs' lines in Reforged games and in every game with M28 (chat.lua); its five helper units are not in the spawn window (createunit.lua); with the option Survival its key on the wave army's slot does not start it (survival simInit.lua). 264 (Reforged): the UEF commander's Nano-Repair is in the upgrade menu again: slot, name, icon and bones come from the original's entry (rules/10-balance.lua). 255 (Reforged): the launch mode ends when Shift is let go, so the next plain click no longer replaces the queue of launch orders (launch.lua). 217 (Reforged): aircraft shot down keep their sight until they hit the ground or the water (falling defaultunits.lua, rules/62-falling.lua). 272 (Reforged): option Reload Bars, When pointed at (as before) or Always: one's own artillery of tier 2 and 3 and experimental, mobile missile launchers, and the ships and submarines with slow cruise missiles (icons.cpp, world.cpp, keymap.cpp, user_state.h, game_session.cpp, options.lua, lookopts.lua, locru.lua). 269: a pointer is kept by its image's serial and its scaled pictures are made once, so at an Interface Scale other than 100 % no other order's pointer shows (window.cpp, window_sdl.cpp, run_window.cpp). 260: the far ground mesh by the shore follows the share of the ground above water, and takes the higher of that and the mean height, so far water no longer covers steep banks or small steep islands (terrain.cpp). 261: photo mode has a file type, PNG or JPEG of quality 95, and its PNGs are packed: 44.2 MB became 27.6 MB, as JPEG 9.0 MB, for one view of 5120x2880 (photo_file.cpp, photomode.lua). 262: at Interface Scale 150 % and 175 % on a window 1440 lines high the picture was a pixel narrower than the window and Windows stretched it; it is as large as the window now (scaled_world_source.h, worldview.cpp). 267: split screen: the reclaim labels let go of a view's layer that is gone, and the views reach the window's last column and row (reclaimlabels.lua, worldview.cpp). 270 (Reforged): Reforged Survival: a last enemy without harm for 40 s is sent closer, after 60 s it goes into the next wave; one that hurts a unit, a building or a shield stays (rsurv_mode.lua, rsurv shield.lua and sim/Unit.lua). The game option Survival: all wave armies have one colour that no player has (survival_sim.lua). 271: the build beams of the Novax satellite end at the satellite, in missions too (rules/54-novax.lua, Blueprints.lua); in missions the Aeon tier 2 gunship keeps its four strong shots, with the same damage per second (Blueprints.lua). 266: a builder that is gone while its arm opens no longer ends a script with an error, in both modes (hook defaultunits.lua). 281: the text of a script error no longer lies in the memory that a jump back in a replay restores; before, the program crashed in the menu or when it was closed (threads.cpp). The same for other lists of the program that a tick may fill: the interface files a battle read, the profiler's and the worker pool's lists, and four of debug switches (script_state, profile, workers, commands, effects, write_trap, game_session.cpp). 277: Unit::recon and ReconBlip::rflags had room for 16 armies, now 32: in a game with more (16 players and the map's civilians) a unit seen by the 18th army could not shoot, and the 17th and 18th army knew no enemy. Games of up to 16 armies are as before (src/ai/unit_index, src/sim/ai_brain, ai_threat, combat, fingerprint, intel, units). 154: with Map Edge = Machinery the frame's inner wall stands in the very plane of the map's edge, so the fog of war took it now for the map, now for the outside, by the last digit: it flickered with the temporal upscaler and jumped with the camera's turn under anti-aliasing (4x: wrong in 82 of 90 views, now 0). The upscaler's shift is taken out, the ray goes through the sample whose depth is read, and what lies in that plane counts as the frame (render/sight, world.cpp). 276: the light of the air before the capture beam's widest band lay over its empty sides too, a flat pale box under water; it is weighed by the band's alpha now, and such a band covers by its file's alpha (render/ribbons.cpp). 279: the building shown under the pointer no longer turns red over an enemy building that the player does not see at that moment, in both modes; Reforged, players' builders only: an engineer who finds an enemy building on his site reclaims it and then builds, in Vanilla he gives the order up as in the original (src/sim/build, sim_snapshot, ui/user/user_state, user_units). The Reforged AI's scripts are those of ui-107. data/same_rules.txt: only ui-108 (new rules in Reforged games: saves and replays of ui-107 and older go on in their own version). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-29): Reforged and Vanilla games, 4 AIs, 6,001 ticks each, played again from their replays; the Vanilla games also against ui-107: identical on one thread and on all cores; the Vanilla games also identical to ui-107. Reforged games differ from ui-107 on purpose: a plane that is shot down now keeps its sight until it hits the ground; A battle of 10 LOUD AIs, played on all cores and on one thread: identical over 36,454 ticks (60:45 minutes, 3,394 units at the end, one team had won); script errors 0; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replayed on one thread and on all cores: identical over all 30,771 ticks, to the end of the battle; the same battle with four Reforged AIs over 36,001 ticks; A battle saved in ui-107, opened in ui-108: the game asks first, and nothing loads before the answer; its own saves load without a question; Replays and saved games of ui-107 played through in ui-108, as a check of the rules: two replays of 6,001 ticks, a replay with four LOUD AIs of 36,001 ticks and saved campaign games in Reforged and in Vanilla: all identical with the rules they were made with. Players are not affected: an old replay or save goes on in the version that made it; A player comes back into an online battle, three programs on this PC: one alone, two at once, away twice, a return cut off half-way, and with somebody watching: all came back, every game equal over all shared steps. Without a connection to one player the battle went on, and the returning game closed by itself. Away twice was played five times: once the battle did not start, just as it goes when another program holds the game's network port (repeated on purpose). Launcher 0.23.20 picks its port more safely, and the three repeats were good; The replay of a battle with somebody watching: played on one thread and on all cores: equal to the battle over all 1,621 ticks; The 10-AI game drawn as on an older system, as usual, and with Vulkan: script errors 0, refused pipelines 0, lost devices 0 in all three; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all checks good in both (14 played, 10 after loading, each); all replays equal to their games; Reforged Survival, played and replayed: played to the end of the test; two replays equal to the game; Online game of two programs on this PC, with Reforged AIs (twice) and with two LOUD AIs: equal over 6,633, 7,130 and 12,132 steps; script errors 0; AI: M28 in Skirmish, in Reforged and in Vanilla games, on several kinds of map: all 18 forms start and play; seven M28 armies for 30 minutes, five times in each mode (one thread, all cores, other orders of work, other views): equal over all 18,001 steps; saves and replays equal too. The few script errors left come from M28AI's own code, unchanged from the original. Played with test builds of the same source; AI: M28 in an online game, with a player who comes back, a watcher and the replay: two launchers and a server on this PC, with the final launcher and scripts: a player left and came back (equal over 13,924 steps), another one watched (equal over 6,089 steps), and the replay from the server's list equal to its game. Not yet played between two PCs; Short AI games: every AI level on several kinds of map: 38 of 38 games, script errors 0; LOUD's AI on small, large and Survival maps, side by side with ui-107: eleven games, script errors 0; Every key action, in Reforged and in Vanilla, side by side with ui-107: 29 key tests: the same result as ui-107 in all of them; Each fix with its own test: 102 test results with 2,826 checks in a test build of the same source, and 18 tests with 147 checks in the released program: 0 failed. |
| ui-109 (2026-12-30) | a951be0b... (a new release engine: ui/app/game_session, ui/net/{connector_udp,discovery,socket}, ui/user/{keymap,lobby,user_state,user_units}) | scripts: loudutilities.lua, setup.lua, sc64_direct.lua, ai.lua, campaign.lua, command.lua, commander.lua, early.lua, hud.lua, isle.lua, locru.lua, lookopts.lua, netstats.lua, playerlines.lua, survival.lua, survival_pockets.lua, survival_sim.lua, survival_squads.lua, survival_surprises.lua, survival_units.lua, threat.lua, types.lua, board.lua, cap.lua, defence.lua, expand.lua, factories.lua, grow.lua, live.lua, opening.lua, power.lua, reclaim.lua, safety.lua, stall.lua, upgrades.lua, options.lua, connectivity.lua, lobbyOptions.lua, main.lua. The Reforged AI, Advanced and Extreme (reforged/ai.lua, commander.lua, early.lua, threat.lua, types.lua, campaign.lua, command.lua, eco/*): an engineer that has built an extractor goes on to the next free spot near it; an engineer builds from where its arm reaches; damaged buildings are mended; on small maps extractors are upgraded earlier and the opening's engineers are shared out anew; under a low unit limit room is kept for what counts; scouts look before an attack. New isle.lua: on a map without a way by land it plays with an air force and one strategic missile, not when these are forbidden or in Survival. Reforged Survival on a chosen map (game option Survival): new options Survival Surprises (off at first: landings of artillery, hidden beetles, missile sites, a flown-in commander) and Survival Enemy News (how much the players are told); new survival_surprises.lua, survival_squads.lua, survival_pockets.lua; a harder long game (survival.lua, survival_sim.lua, survival_units.lua, lobbyOptions.lua). With both options left alone a game runs as in ui-108. 235: AI: LOUD builds the units and buildings of mods that name it in their files; one mod's broken list no longer takes away those of the next (loud/loudutilities.lua, setup.lua). 284: the game's network port belongs to the game alone, and its network thread never sleeps for good; a way back into a battle that cannot begin is told to the player (ui/net, lobby.cpp, sc64_direct.lua, playerlines.lua, main.lua). 114, 274: option Select Building Sites, off at first: a click selects one's own building that is not finished (game_session.cpp, keymap.cpp, user_state.h, user_units.cpp, options.lua, lookopts.lua, locru.lua). 292: the score board's switch beside Mass and Energy says Income, Balance or Stored in whole words (hud.lua). Sheet No. 111 (Reforged): F11 in a game with other players shows the network statistics with each PC's speed, who holds the game up and, TODO 294, the share of packets that had to go out again on each link (netstats.lua, connectivity.lua). data/same_rules.txt: only ui-109 (new rules in Reforged games: saves and replays of ui-108 and older go on in their own version). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-30): Reforged and Vanilla games, 4 AIs, 6,001 ticks each, played again from their replays; the Vanilla games also against ui-108: identical on one thread and on all cores, and identical to ui-108, in Reforged and in Vanilla (6,001 ticks each) and with LOUD (12,001 ticks); A battle of 10 LOUD AIs, played on all cores and on one thread: identical over 44,770 ticks (74:37 minutes) on one thread and on all cores, and the same battle as in ui-108; script errors 0; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replayed on one thread and on all cores: identical over all 30,771 ticks, to the end of the battle; the same battle with four Reforged AIs over 36,001 ticks; A battle saved in ui-108, opened in ui-109: a save made with ui-108 asks first, and nothing loads before the answer; its own saves load without a question; Replays and saved games of ui-108 played through in ui-109, as a check of the rules: two replays of 6,001 ticks, a replay with four LOUD AIs of 30,771 ticks and saved campaign games in Reforged and in Vanilla: all identical with the rules they were made with. Players are not affected: an old replay or save goes on in the version that made it; A player comes back into an online battle, three programs on this PC: one alone, two at once (twice), away twice, a return cut off half-way (twice), and with somebody watching: all came back, every game equal over all shared steps. Without a connection to one player the battle went on, and the returning game closed by itself; The replay of a battle with somebody watching: played on one thread and on all cores: equal to the battle over all 1,621 ticks; The 10-AI game drawn as on an older system, as usual, and with Vulkan: script errors 0, refused pipelines 0, lost devices 0 in all three; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all checks good in both (14 played, 10 after loading, each); all replays equal to their games; Reforged Survival, played and replayed: played to the end of the test; two replays equal to the game; Online game of two programs on this PC, with Reforged AIs (twice) and with two LOUD AIs: equal over 6,631, 7,129 and 12,130 steps; script errors 0; AI: M28 in Skirmish, in Reforged and in Vanilla games, on several kinds of map: seven M28 armies for 30 minutes, five times in each mode (one thread, all cores, other orders of work, other views): equal over all 18,001 steps. The two script errors a game come from M28AI's own code, unchanged from the original; Short AI games: every AI level on several kinds of map: 38 of 38 games, script errors 0; LOUD's AI on small, large and Survival maps, side by side with ui-108: eleven games, script errors 0; Every key action, in Reforged and in Vanilla, side by side with ui-108: 29 key tests: line for line the same result as ui-108 in all of them; Each fix with its own test: 87 tests with 2,646 checks in a test build of the same source, 20 tests with 500 checks in the released program and 18 more with 147 checks: 0 failed. |
| ui-110 (2026-12-31) | 2a0167b5... (a new release engine: src/core/crash, src/sim/{commands,m28_nav,session,sim}, ui/app/{game_session,main}, ui/net/gpgnet, ui/user/{events,freeze_dump,user_units}) | scripts: SimCallbacks.lua, ScenarioUtilities.lua, AdjacencyBuffs.lua, xeb2402_script.lua, markers.lua, campaign_load.lua, sc64_direct.lua, board.lua, expand.lua, factories.lua, grow.lua, hands.lua, hunt.lua, opening.lua, post.lua, posts.lua, reclaim.lua, ai.lua, command.lua, cover.lua, campaign_result.lua, cargo.lua, coop_setup.lua, coop_sim.lua, coop_ui.lua, hud.lua, locru.lua, rsurv.lua, rsurv_mode.lua, rsurv_sim.lua, rsurv_waves.lua, scoretable.lua, skipnis.lua, survival_pockets.lua, survival_sim.lua, survival_squads.lua, survival_units.lua, UserSync.lua, options.lua, campaignmanager.lua, createunit.lua, construction.lua, orders.lua, score.lua, lobbyOptions.lua. 310: the freeze report never holds the game: a frozen copy of the process is read, and a hold left behind is taken back (crash.cpp, freeze_dump.cpp, main.cpp); 308: a slow beat's line in the log names the script it ran in (events.cpp, sim.cpp). 308: M28AI's navigation mesh is made in C++, written after the two MIT files by Willem 'Jip' Wijnia which M28AI carries, with their notice; checked equal to M28AI's own Lua on all 54 skirmish maps (m28_nav.cpp, mods/M28AI-Reforged/lua/AI/LOUD/M28NavGenerator.lua, M28NavUtils.lua). 265, 304: campaign missions for two to four players who command one army; who leads and who has left is shown; Esc skips a cinematic, with others only the leading player (session.cpp, sim.cpp, game_session.cpp, coop_*.lua, skipnis.lua, campaign_load.lua, UserSync.lua, SimCallbacks.lua, ScenarioUtilities.lua). 304: a finished mission's line for the boards by time (campaign_result.lua, campaignmanager.lua). 304, Reforged games: Reforged Survival's second wave table (rsurv*.lua, survival_*.lua); the first satellite of a Novax Center is free (xeb2402_script.lua); guns and missile silos under construction take a first target (commands.cpp, orders.lua); tier 3 generators speed up tier 3 artillery (AdjacencyBuffs.lua). 298: one score table in place of two, option Score Table (scoretable.lua, hud.lua, score.lua, options.lua). 295, 300: cheats in an unrated online lobby, by the host's option; the cheat window can be moved (gpgnet.cpp, sc64_direct.lua, createunit.lua). 296: choosing units in a transport's cargo row starts the unload order (cargo.lua, construction.lua). 305: a planned building dragged to a new place stands there at once (user_units.cpp, game_session.cpp). 286: LOUD's map markers are made for maps that have none, transport markers too (loud/markers.lua). The Reforged AI, Advanced and Extreme (reforged/ai.lua, command.lua, cover.lua, eco/*): engineers first in the opening minutes (hands.lua, r29Hands), an engineer goes on to its next job without coming home (board.lua, r33Walk), the commander builds a factory from mass that lies unused (opening.lua, r34Fac), an engineer builds with a fuller store (r29_store); parts tried and switched off are in the files too (hunt.lua, post.lua, posts.lua, cover.lua). data/same_rules.txt: only ui-110 (new rules in Reforged games: saves and replays of ui-109 and older go on in their own version). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-31): Reforged and Vanilla games, 4 AIs, 6,001 ticks each, played again from their replays; the Vanilla games also against ui-109: identical on one thread and on all cores, and identical to ui-109, in Reforged and in Vanilla (6,001 ticks each); A battle of 10 LOUD AIs, played on all cores and on one thread: identical over all 39,246 recorded steps on one thread and on all cores; script errors 0; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replayed on one thread and on all cores: identical over all 36,001 ticks; the same battle with four Reforged AIs over all 34,570 ticks, to the end of the battle; A battle saved in ui-109, opened in ui-110: a save made with ui-109 asks first, and nothing loads before the answer; its own saves load without a question; Replays and saved games of ui-109 played through in ui-110, as a check of the rules: two replays of 6,001 ticks and saved campaign games in Reforged and in Vanilla: all identical with the rules they were made with; LOUD's differ only by the new route markers: with ui-109's list of markers identical over 12,001 ticks. Players are not sent this way: ui-109's saves and replays go on in ui-109; A player comes back into an online battle, three programs on this PC: one alone, two at once (twice), away twice, a return cut off half-way (twice), and with somebody watching: all came back, every game equal over all shared steps. Without a connection to one player the battle went on, and the returning game closed by itself; The replay of a battle with somebody watching: played on one thread and on all cores: equal to the battle over all 1,621 ticks; The 10-AI game drawn as on an older system, as usual, and with Vulkan: script errors 0, refused pipelines 0, lost devices 0 in all three; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all checks good in both (14 checks played, 10 after loading, each); the replay equal to its game; Reforged Survival, played and replayed: played to the end of the test; two replays equal to the game; Online game of two programs on this PC, with Reforged AIs (twice) and with two LOUD AIs: equal over 6,629, 7,129 and 12,127 steps; script errors 0; AI: M28 in Skirmish, in Reforged and in Vanilla games, on one map: seven M28 armies for 30 minutes, five times in each mode (one thread, all cores, other orders of work, other views): equal over all 18,001 steps. The two script errors a game come from M28AI's own code, unchanged from the original; Short AI games: every AI level on several kinds of map: 38 games, script errors 0; 37 passed. In one the new Reforged AI (Advanced) stood just under the test's mark after five minutes (9 mass a second for 10); of six longer games on that map against ui-109's AI five were even and one stood behind when the time was up; LOUD's AI on small, large and Survival maps: eleven games, script errors 0; one of them recorded and replayed on one thread and on all cores: identical over 24,001 ticks; Every key action, in Reforged and in Vanilla, side by side with ui-109: 29 key tests: line for line the same result as ui-109 in all of them; Each fix with its own test: 87 tests with 2,647 checks in a test build of the same source and 21 tests with 593 checks in the released program: 0 failed; Campaign with friends: two to four programs on this PC, also from the real server's mission lobby: nine mission games with two to four players (the leading player leaves, a player comes back, save and go on, five of them started from the real server's lobby) and one ordinary game beside them: every PC the same game over all shared steps; 0 failed. Four of the missions again with 100 ms between the players: the same. |
| ui-111 (2026-12-31) | b11fdc08... (a new release engine: render/{bounce,view,world}, src/sim/{commands,entity_grid,intel,sim}, ui/app/game_session, ui/user/user_units) | scripts: options.lua, tabs.lua, orders.lua, tabs.lua, board.lua, defence.lua, escort.lua, expand.lua, exper.lua, fleet.lua, foes.lua, grow.lua, kill.lua, live.lua, opening.lua, payback.lua, posts.lua, power.lua, reclaim.lua, safety.lua, sky.lua, spend.lua, tmdnet.lua, upgrades.lua, yard.lua, zones.lua, ai.lua, command.lua, isle.lua, locru.lua, mobilefactories.lua, queuedrag.lua, scoretable.lua, ways.lua. 315, Reforged games, skirmish and online: aircraft just outside the map's edge are seen, can be ordered on and shot at (entity_grid.cpp, intel.cpp, sim.cpp). 317: in a replay a player's view is taken over also while it is held and after its end; the score table's corners (game_session.cpp, sim.cpp, scoretable.lua); 318: Restart Replay finds the replay again (tabs.lua). 327: with ray tracing the bounce light's probes no longer light what lies past the edge of a map that ends there, the frame of machinery, and whether a probe is inside something is blended over the frames (view.h, bounce.cpp, world.cpp). 312, Reforged games: Dive with a mixed group takes every boat below first, then up (orders.lua). 328: the score table's third choice, One, always full (options.lua, scoretable.lua). 321, Reforged games: a factory's upgrade can be dragged in the build queue, and units across it (queuedrag.lua, mobilefactories.lua, user_units.cpp). The Reforged AI, Advanced and Extreme (reforged/ai.lua, command.lua, isle.lua, ways.lua, eco/*): mass storages and extractor upgrades by what they pay back (payback.lua, upgrades.lua), the way to the enemy known from the start (ways.lua), those who gather are not called off and the first of them go to the best rocks (reclaim.lua, board.lua), posts at the outer extractors of small maps (posts.lua), the commander to the first hydrocarbon plant (opening.lua), tier-3 fighters against tier-3 aircraft (sky.lua), the first experimental begun by income (exper.lua). data/same_rules.txt: only ui-111 (new rules in Reforged games: saves and replays of ui-110 and older go on in their own version). Tests (measured here, Ryzen 7 7700X, 31 GB, RTX 3080, Windows 11, 2026-12-31): Reforged and Vanilla games, 4 AIs, 6,001 ticks each, played again from their replays; the Vanilla games also against ui-110: identical on one thread and on all cores, and identical to ui-110, in Reforged and in Vanilla (6,001 ticks each); A battle of 10 LOUD AIs, played on all cores and on one thread: identical over all 44,770 recorded steps on one thread and on all cores; Thread-race guard: Seton's Clutch, 4 LOUD AIs, recorded on all cores: replayed on one thread and on all cores: identical over all 36,001 ticks; the same battle with four Reforged AIs over all 36,001 ticks; A battle saved in ui-110, opened in ui-111: a save made with ui-110 asks first, and nothing loads before the answer; its own saves load without a question; Replays and saved games of ui-110 played through in ui-111, as a check of the rules: two replays of 6,001 ticks and saved campaign games in Reforged and in Vanilla: identical. A replay of four LOUD AIs differs from tick 22,891 on, only by the new rule for aircraft at the map's edge: without that rule it is identical over 36,001 ticks. Players are not served by this: the launcher plays an older replay in the version that made it; A player comes back into an online battle, three programs on this PC: one alone, two at once (twice), away twice, a return cut off half-way (twice), and with somebody watching: all came back, every game equal over all shared steps. Without a connection to one player the battle went on, and the returning game closed by itself; The replay of a battle with somebody watching: played on one thread and on all cores: equal to the battle over all 1,621 ticks; The 10-AI game drawn as on an older system, as usual, and with Vulkan: script errors 0, refused pipelines 0, lost devices 0 in all three; Campaign mission in Reforged and in Vanilla, played, saved, loaded and replayed: all checks good in both (14 checks played, 10 after loading, each); the replay equal to its game; Reforged Survival, played and replayed: played to the end of the test; two replays equal to the game; Online game of two programs on this PC, with Reforged AIs (twice) and with two LOUD AIs: equal over 6,634, 7,133 and 12,130 steps; script errors 0; AI: M28 in Skirmish, in Reforged and in Vanilla games, on one map: seven M28 armies for 30 minutes, five times in each mode (one thread, all cores, other orders of work, other views): equal over all 18,001 steps. The two script errors a game come from M28AI's own code, unchanged from the original; Short AI games: every AI level on several kinds of map: 38 games, script errors 0, 38 passed; LOUD's AI on small, large and Survival maps: eleven games; one of them recorded and replayed on one thread and on all cores: identical over 24,001 ticks. One script error in all, in the original game's own script (a factory destroyed in the moment it begins a unit); it changes nothing in the game; Every key action, in Reforged and in Vanilla, side by side with ui-110: 29 key tests: line for line the same result as ui-110 in all of them; Each fix with its own test: 104 tests with 2,908 checks in a test build of the same source and 29 tests with 615 checks in the released program: 0 failed; Campaign with friends: two to four programs on this PC, also from the real server's mission lobby: six mission games with two to four players (the leading player leaves, a player comes back, save and go on, two of them started from the real server's lobby) and one ordinary game beside them: every PC the same game over all shared steps; 0 failed. |
| ui-36 (2026-12-01) | a3008249... | the QoL list's in-game parts, ours (game fix 27): score board, economy panel with one-click extractor upgrades, stall warning, Notify, map painting, hotkey labels, commander upgrades on one bar, range rings of any unit under the mouse, strategic icon size, chat mute and cooldown and commands; decapitation, the overflow switch, the reconnect window; UI mods and muted players from the launcher; the server's notice in a running game; the Reforged AI as ui-35's (v3) |
| ui-35 (2026-12-01) | 5c40dfb2... | live replays, a replay played as its file grows (game fix 25); the score panel's clock says the real game speed beside the one asked for (game fix 26); the Reforged AI as ui-34's (v3: the new core waits for its tuning) |
| ui-34 (2026-12-01) | f757d8cc... (the program as ui-30's) | the commander's build menu there at the start without a click; engineering drones for every faction as a lobby option, ours; the game speed adjustable from the launcher's lobby (game fix 24) |
| ui-33 (2026-12-01) | f757d8cc... (the program as ui-30's) | area reclaim on the original's scripts mended (the box stayed on the screen and nothing was reclaimed: the hunt used FAF's `EntityId` field, and the box's bitmaps were left to a dragger OnDestroy the original's class never runs); the build range ring of commanders and engineers, ours (game fix 23); the Reforged AI as in the test build ui-32 and after |
| ui-32 (2026-12-01, the test build) | f757d8cc... (the program as ui-30's) | the Reforged AI's economy on M28's marks: the spend shared out as M28 shares it (factories on its clock to 21, tier-2 factories before extractor upgrades, no guns before seven minutes, power to its curve), the near fields before the far extractors, the land army held home until it outweighs the enemy by the clock, the hunt in minutes four to seven only, the commander home after seven |
| ui-31 (2026-12-01) | f757d8cc... (the program as ui-30's) | the Reforged AI version 3: the economy rebuilt (reclaim crews on whole fields and the big wrecks, every mass point of its half, guards on the outer extractors, power and upgrades paced by the store), the Advanced level's commander forward with an escort and its bombers behind its scouts; the lobby's list of AIs is the Reforged AI alone (requested: the Reforged AI only in the list) |
| ui-30 (2026-12-01) | f757d8cc... | plus our own attack-move button, reclaim labels, ten more army colours and Share on defeat, all our own scripts on the original's; the units drawn in their lobby colour on the original's scripts (game fix 22) |
| ui-29 (2026-12-01) | 1b195918... | Reforged on the original game's own scripts only: no FAF code and no M28 in the build; the Reforged AI back in four levels beside the game's own AIs (game fix 21) |
| ui-28 (2026-12-01) | 6a475c87... (the program as ui-27's) | the Reforged AI left out of the lobbies' lists for now: M28 and the game's own AIs only |
| ui-27 (2026-11-30) | 6a475c87... (as ui-26: the program is the same; the AI is in data/ and ui/data/) | plus the Reforged AI in levels (Novice to Advanced offered; Extreme in the code, left out of the lists, by request); ui-26's fix 20 in it (ui-26 was staged, never published). Live 2026-12-01 |
| ui-26 (2026-11-30) | 6a475c87... | plus a player who quits an online game no longer stops it for the others, and an online game's speed asked for stops at +10 (game fix 20) |
| ui-25 (2026-11-30) | 447d04f9... | plus the Reforged AI (ours), the engine's switch to the original game's own scripts where the game's files are those, and our first layer for them (game fixes 18 and 19) |
| ui-24 (2026-11-30) | 394b0d25... | plus an AI taking over a player who leaves, and online games saved and resumed from a launcher lobby (game fixes 16 and 17) |
| ui-23 (2026-11-30) | 3bdcfb8d... | plus a joiner's connection that comes before the host's game hosts taken up (game fix 15; network code only) |
| ui-22 (2026-11-30) | cf02b0bb... | ui-21's program; online battles straight from the launcher's lobby, no lobby screen in the game (game fix 14) |
| ui-21 (2026-11-30) | cf02b0bb... | plus the rest of opt 11 (the wear laid on by the workers, the side passes begun early, the dust's notes, 8 renderer threads) and opt 12 (the interface's store on the sim's workers): 50,000 units 28.1 / 27.7 FPS at real time on a quiet PC (measured as the build before it with 8 threads set); 21â€“24 FPS at 0.92â€“1.00 with the launcher's window or an Ollama model beside it |

Build it with the venv that has Zig: `engines/fa-remaster/7fd310d/venv/Scripts/python.exe ui/build_ui.py --jobs 16 --no-debug`, run from `src/`. The system Python has no `ziglang`. A run with it fails every file and clears `build-ui/obj/flags.json`, which forces a full rebuild next time.

## Changes

### Instrumentation, measuring only

- **`src/app/main.cpp` RunTimes:** `MOHO64_LAYERS=1` now works for `--session` runs. Upstream turned it on only in `RunSim`, so session runs never logged their layer times.
- **`src/sim/sim.cpp`, parallel entity pass:** layer zones named `ep: ...` around each serial block: pre-pass shells, the snapshot, the prefill, the merges, the commits, A2, D's shared writes, and the economy sum. They read the clock only.

### Opt 1: phase D's shared-writes loop visits only pods and factory builders

- **Where:** `src/sim/sim.cpp`, parallel entity pass, phase D.
- **Before:** after phase D, a serial loop read every unit of the pass, 50,000 at 50k, just to find pods and factory builders. Both flags are fixed at creation.
- **After:** each D turn notes its unit's flag in a byte array while the unit is in cache. The loop scans the bytes and visits only flagged turns, in the same order with the same checks. The turn key it leaves behind is reproduced exactly.
- **Gates, 2026-11-27:**
  - G1 is identical to upstream at cores, 1 thread, and shuffled. The path ran 45,403 times.
  - S1 at 10,000 units is identical to upstream.
- **Timing, measured, 50,000 units, parallel order, all cores, mean ms per tick:**

| Pair | Upstream | Fork | Difference |
|---|---|---|---|
| 1 | 31.10 | 30.61 | âˆ’0.49 |
| 2 | 31.13 | 30.65 | âˆ’0.48 |
| 3 | 31.07 | 30.64 | âˆ’0.43 |
| Mean | 31.10 | 30.64 | **âˆ’0.46 (âˆ’1.5%)** |

  p95 went from 39.29 to 38.74. The fork was faster in 3 of 3 pairs.

### Opt 2: memory prefetch in the weapons stage's serial loop (W2)

- **Where:** `src/sim/combat.cpp`, `WeaponsTickParallel`, the W2 loop.
- **Before:** W2 walks every unit and each of its weapon threads on one thread.
  - Measured zones at 50k: 7.6 shots per tick costing 0.03 ms. W2 takes about 3.2 ms, nearly all of it visiting idle weapons, `FireTick` returning at "no target".
  - That is memory misses on the unit, its `weaponThreads` array, and its weapons. Roughly a dozen scattered lines per unit, about 38 MB per tick.
- **After:** prefetch hints in three stages: the unit 12 ahead, its array 8 ahead, its weapons' lines 4 ahead.
  - A prefetch reads nothing the simulation sees and can't fault, so the game is the same.
  - `MOHO64_FORK_W2PREFETCH=0` turns it off.
- **Measured, same exe, 50k, zones on:** the W2 zone went from 3.15 and 3.21 ms per tick (off) to 2.23 and 2.20 (on), âˆ’0.95 ms. Tick mean went from 33.39 and 33.55 to 32.63 and 32.44.

### Opt 3: memory prefetch in SumUnitEconomy

- **Where:** `src/sim/sim.cpp`, `Sim::SumUnitEconomy`.
- **Change:** the same kind of hints, 8 adders ahead (the unit's `army` and `econAdd` lines). The order and result of the sums are unchanged. `MOHO64_FORK_ECONPREFETCH=0` turns it off.
- **Measured, same exe, 50k, zones on:** 0.618 ms per tick off, 0.473 on, âˆ’0.15 ms.

### Opts 1 to 3 together, fork-opt3

- **Gates, 2026-11-27:**
  - G1 is identical to upstream at cores, 1 thread, and shuffled.
  - S1 at 10,000 units is identical.
- **Timing, measured, 50k, parallel order, all cores:**
  - First set of 3 pairs: upstream 34.42 against fork 32.61 mean, but pair 1 favoured upstream. The PC had background load (VS Code, Discord, NVIDIA Broadcast), with a p99 spike of 92 ms in one fork run. Not used.
  - Second set of 5 pairs, mean ms per tick:

| Pair | Upstream | Fork | Difference |
|---|---|---|---|
| 1 | 34.44 | 32.14 | âˆ’2.31 |
| 2 | 33.97 | 31.01 | âˆ’2.96 |
| 3 | 33.44 | 31.09 | âˆ’2.34 |
| 4 | 33.23 | 30.90 | âˆ’2.34 |
| 5 | 33.04 | 30.99 | âˆ’2.06 |
| Median | 33.44 | 31.01 | **âˆ’2.34 (âˆ’7%)** |

  The fork was faster in 5 of 5 pairs.
- **Honest range: 1.5 to 2.3 ms faster at 50k (5 to 7%).** The parts measured one at a time add up to about 1.56 ms. The pairs show more, probably because the hints hide memory latency better while background programs compete for memory. Upstream ran at 31.1 ms on a quiet PC earlier and 33.4 here.

### Opt 4: memory prefetch in ReconTick's main loop

- **Where:** `src/sim/intel.cpp`, `ReconTick`.
- **Change:** prefetch hints in two stages: the unit's lines 16 ahead, its blip and intel 8 ahead. `MOHO64_FORK_RECONPREFETCH=0` turns them off. Recon zones added: blip refresh, gone units, ahead list, ahead answers, main loop, new blips.
- **Measured, same exe, 50k, zones on:**
  - Main loop: 1,245 and 1,197 ms off, 1,132 and 1,150 on, about âˆ’0.08 ms per tick.
  - The same hints in the ahead-list loop made it slower (0.37 â†’ 0.44 ms), because that loop reads only three lines a unit. They were taken out there.
  - The main loop's remaining cost is the threat map's hash lookup and entry write per visible blip, not the unit reads.
- **Gates:** G1 identical at cores, 1 thread, and shuffled. S1 at 10k identical.
- Too small to resolve in timing pairs. Measured by zones only.

### Opt 5: W2 passes over idle units without reading them

- **Where:**
  - `src/sim/combat.cpp`: `W2Idle`, `NoteW2Dirty`, `WeaponsTickParallel`
  - `src/sim/units.h`: `Unit::w2Index`, `w2Tick`
  - `src/sim/sim.h`: `Sim::w2Idle`, `w2Dirty`
- **Idea:** at 50k about 44,000 of 50,000 units have nothing to do in W2. Their weapons have no target and a zero clock, so FireTick returns at once. Visiting them was the whole cost of W2.
  - Each unit's W1 turn, already on the pool with the unit in cache, notes whether its W2 turn would be a no-op: `W2Idle`, which follows FireTick line by line.
  - Every write that can change that marks the unit dirty: SetTarget, Weapon:SetEnabled with the fire thread's wake, SetFireState and ToggleFireState, SetDesiredTarget, DeleteWeapons.
  - W2 passes over units that are idle and not dirty, and prefetches only the units it will visit.
- **Why it is exact:**
  - The idle predicate is FireTick's own early-return path.
  - The idle test happens at the end of the unit's own W1 turn. Other turns change a unit only by messages, run in the commit, and the commit's writes are marked.
  - FireTick and AcquireTick write only in the unit's own W2 turn, which is then not passed over.
  - The loop's own write, `weaponThreadPos`, always ends at âˆ’1.
- **Switches:** `MOHO64_FORK_W2SKIP=0` turns it off. It is also off with `MOHO64_DEBUG_WEAPON`.
- **Check mode:** `MOHO64_FORK_W2SKIP_CHECK=1` works `W2Idle` out again at every passed-over unit's turn and aborts if a write no mark covers made it false.
- **Proof, 2026-11-27, check mode on:**
  - G1, 4,000 beats: 551,760 passes checked at cores, 1 thread, and shuffled. All identical to upstream.
  - G1, 8,000 beats: 2,509,227 passes checked. Identical to upstream's 8,000-beat game.
  - S1 at 10k: 7,212,183 passes checked. Identical.
  - S1 at 50k: 41,200,933 passes checked, about 43,800 a beat. No abort.
  - G1 in normal mode is also identical.
- **Measured, same exe, 50k, zones on:** the W2 zone went from 2,096 and 2,078 ms (skip off) to 122 and 120 ms (skip on), so from 2.2 to 0.13 ms per tick. The weapons stage went from 3.45 to 1.49 ms per tick.

### Opts 1 to 5 together, fork-opt5

5 alternating pairs, 50k, parallel order, all cores, mean ms per tick:

| Pair | Upstream | Fork | Difference |
|---|---|---|---|
| 1 | 33.59 | 29.21 | âˆ’4.39 |
| 2 | 33.48 | 29.10 | âˆ’4.38 |
| 3 | 33.75 | 29.15 | âˆ’4.60 |
| 4 | 33.56 | 28.92 | âˆ’4.63 |
| 5 | 33.78 | 29.01 | âˆ’4.77 |
| Median | 33.59 | 29.10 | **âˆ’4.60 (âˆ’13.7%)** |

The fork was faster in 5 of 5 pairs. Median p95 went from 42.24 to 37.29 ms (âˆ’11.7%).

### Game fix 1: Save no longer hangs (2026-11-28)

In a long game, Save was pressed and the save given a name, and the "Saving game..." box never closed.

- **Cause:** upstream's `InternalSaveGame` is a logged stub, since saved games are not built (`docs/ui-roadmap.md`). FAF's save dialog (`saveload.lua`) and Quick Save (`gamemain.lua`) close their box only when the callback runs. The stub never called it.
- **Change:** `ui/user/special_files.cpp`, `l_InternalSaveGame`:
  - It keeps the game so far as the replay `replays/<profile>/<save name>.SCFAReplay`. A number is added when the name is taken, so no replay is overwritten.
  - Then it calls `callback(false, text)`. The dialog shows "Save failed! Saving isn't built into this engine yet. The game so far is kept as the replay "<name>"" and stays usable.
  - A name with a path separator or `..` falls back to "Saved game".
  - `CopyCurrentReplay`'s body moved into `KeepCurrentReplay`, shared by both.
- **Sim untouched:** the interface's state only. The fingerprint gates do not apply.
- **Test, a launcher-built 5-army session with a scratch user folder:** 8 of 8 checks pass.
  - The callback runs and reports false.
  - The replay is kept.
  - A second save gets "savetest 2".
  - FAF's Quick Save keeps "quicktest".
  - `../../escape` becomes "Saved game".
- **A player's own game:** `LastGame.SCFAReplay` was copied to `bang.SCFAReplay`, with SHA-256 identical. It plays back: 33,491 beats (55:49), 10 armies, launched as the Replays menu does. The background moments scan re-simulated 18,561 ticks at 7.2Ã— game speed before the window closed.

### Game fix 2: area reclaim, and draggers that never ended (2026-11-28)

Requested: area reclaim, by selecting an engineer, pressing reclaim and dragging over an area. FAF 3841 wrote an area reclaim and then switched it off. It is commented out in `commandmode.lua` `OnReclaimIssued` and in `options.lua`, and its sim callback `ExtendReclaimOrder` returns at once. So it is off in FAF too.

- **How it works now:**
  - Reclaim mode (the button or its key), then a left press on the ground or on a wreck and a drag. A ring on the ground shows the circle.
  - On release, the props inside with mass (wrecks, rocks) are queued along a nearest-first route. If the circle holds no mass, its trees are queued instead.
  - Shift adds to the queue and keeps reclaim mode.
  - A click without a drag is still the one reclaim order.
  - Limits: radius 60, 200 props, queue 450 (FAF's limit).
- **Files:**
  - `ui/data/lua/areareclaim.lua` (new): the drag, a `UserDecal` ring (the retail AoE ring texture), and `SimCallback RemasterAreaReclaim`.
  - `ui/data/hook/lua/ui/controls/worldview.lua` (new hook): `WorldView.HandleEvent` hands a left press to it first, then runs as before.
  - `data/fixes/hook/lua/SimCallbacks.lua` (new sim fix): takes the callback in front of `DoCallback`, finds the props with `GetReclaimablesInRect`, then issues `IssueClearCommands` (unless Shift) and `IssueReclaim`. Every other callback goes to FAF's code unchanged. Can-reclaim is checked through `CommandCapsHash`, as FAF's `Unit.lua` does; plain `CommandCaps` is false in the sim.
- **Engine bug fixed, `ui/maui/input.cpp`:**
  - `PostDragger` read its key with `lua_tonumber`. FAF's own draggers pass `'LBUTTON'`, which became 0, and no release matches 0.
  - So a script dragger never got its release and took every mouse move after it. This also broke FAF's area attack drag (`radial.lua`).
  - Now `DraggerKeyArg` maps `LBUTTON`, `MBUTTON` and `RBUTTON` to the event codes 1, 2 and 3.
- **The simulation:** the orders are made in the sim from the sim's state, so every player and every replay of our build makes the same ones. Games that never use the drag are unchanged; the fingerprint gates do not reach this code.
- **Test:** `ui/tests/area_reclaim.lua`, a launcher-built 5-army session on SCMP_009. 15 of 15 checks pass:
  - A radius-15 circle queued 54 trees (no mass props there).
  - A Shift circle added 3 rocks (54 to 57).
  - The ring was 30 across, and the radius sent was 15.0.
  - Reclaim mode ends without Shift.
  - A click is one order, and a drag outside reclaim mode sends nothing.

### Game fix 2b: area reclaim becomes a box and a hunt (2026-11-28, the same day)

The design asked for, which replaces the circle above:
- A square drag, as when selecting units in an area, not a circle.
- Engineers go to the nearest item, then the next nearest, whatever its type, until every item in the area is gone, over areas as big as half the map.
- Never anything that is a unit, such as friendly extractors.
- Something specific is reclaimed by targeting it directly.

- **Interface,** `ui/data/lua/areareclaim.lua`, rewritten:
  - In reclaim mode, a left drag draws a box on the screen: four 1-pixel edges and a light fill of MAUI bitmaps over the world view, which the mouse passes through.
  - On release, the box's four corners go to the ground (`UnProject`) and are sent as a four-sided area: `SimCallback RemasterReclaimArea { Corners, Clear }`.
  - A box under 6 pixels is a click. The circle and its decal are gone.
- **The hunt,** `data/fixes/hook/lua/SimCallbacks.lua`, rewritten:
  - Each engineer of the area holds one reclaim order at a time, on the prop in the area nearest to where it stands that no other engineer of the area holds. When every prop left is held, it takes the nearest held one and helps.
  - The search is a square round the engineer that doubles until the nearest free prop lies within it, so its cost follows how crowded the spot is, not the area's size.
  - Every half second (5 ticks) the hunt checks the queue, finding its order by `targetId`:
    - Its order is gone and the queue is empty: it takes the next prop.
    - The prop still stands with value left: the order failed, the prop is passed over, and after 8 failures in a row that engineer stops.
    - Its order is gone and other orders are there, or orders were queued behind it: the player took over, and the hunt ends.
    - Stop: the new hook `ui/data/hook/lua/ui/game/commandmode.lua` sends `RemasterReclaimAreaStop` after the Stop.
    - The engineer died or changed army, or the area is empty: the hunt ends.
  - Only `IsProp` with mass or energy left, so never a unit. A wreck made in the area during the hunt is hunted too.
  - Engineers are kept in a list in the order given, and every pass goes by it. A table keyed by the units goes round in address order, which differs between PCs and replays.
  - `DebugOn` logs each step.
- **Tests,** session with `CheatsEnabled = 'true'`:
  - `ui/tests/area_reclaim.lua`: 20 of 20 checks pass.
    - The box is drawn, and four corners are sent.
    - One order at a time; 23 targets in 20 s, all inside the box. The median step from one target to the next was 1.8.
    - A spawned friendly extractor (ueb1103) and generator (ueb1101) inside the box were never targeted and still stand.
    - Stop ends the hunt, a Move order ends it, a click is still one order, and a drag outside reclaim mode sends nothing.
  - `ui/tests/area_reclaim_big.lua`: 6 engineers on a box about 240 Ã— 140 game units (zoom 400). Four of four checks pass:
    - 6 orders on 6 different props.
    - 83 targets in 30 s.
    - A search looked at a median 57 entities and at most 162, over 196 picks.

### Game fix 2c: after a box, back to selecting; the press gives no order of its own (2026-11-28, build ui-4)

- **The report:** after a box, the mouse stayed in reclaim mode, and a left click then gave one reclaim order. It should go back to selection mode.
- **Found in a game log** (`supcom-fork_20261128-100830.log`, ui-3):
  - The engine gives an order-mode left order at the press, before anyone knows a box follows. On bare ground it gives none. Then only the box's release could end the mode, and with Shift it didn't. FAF's beat ends the mode after Shift is let go only once an order was given. That is the case at 2116.5 s: a press with no order, and a reclaim at the next click, 2121.1 s.
  - Where the press was over something, it reclaimed that: at 588.9 s the player's own extractor (ueb1103 at 653.5, 463.5), and at 583.8 s an M28 ally's commander. The ally said "Why are you reclaiming my Engineer Commander?". With Shift, that order would have stayed queued before the hunt.
- **Fix:**
  - `ui/maui/worldview.cpp`:
    - The press's order code is now `WorldView::LeftOrderPress`.
    - New: `WorldView::LeftClickOrder` and the Lua method `moho.UIWorldView:LeftClickOrder(x, y, shift, ctrl)`. It gives the order a left press there gives in the command mode "order", and keeps it for a double click. Outside that mode it returns false. Not in the original.
  - `ui/data/hook/lua/ui/controls/worldview.lua`: when the box starts, the hook returns true, so the engine gives no order for that press. FAF's own handler still runs.
  - `ui/data/lua/areareclaim.lua`:
    - At the release, a box sends the area and always ends the reclaim mode, Shift or not.
    - A release under 6 pixels is a click: `LeftClickOrder` at the press point. That is the same order as before, ending the mode unless Shift is held.
    - With an older exe, which has no `LeftClickOrder`, the box doesn't start and the press stays the engine's.
- **Tests,** both pass on ui-4:
  - `ui/tests/area_reclaim.lua`: 25 of 25 checks. New:
    - A Shift box begun on bare ground ends the mode.
    - A Shift box begun on the friendly extractor gives no order on it, ends the mode, and the extractor still stands.
    - A plain click ends the mode.
    - The log shows no press order for any box; the only reclaim order logged is the click's.
  - `ui/tests/area_reclaim_big.lua`: 4 of 4. 6 engineers on 6 different props, 89 targets in 30 s.

### Game fix 3: the score screen's moments found as the game is played (2026-11-28, build ui-5)

- **Found in a game log** (`supcom-fork_20261128-133307.log`, ui-4, a 71-minute game of 8 armies): when the game ended, the score screen's moments (commanders killed, experimentals, nukes, the fighting strip) were found by playing the game's replay a second time, headless, on one thread: 884 s. The window fell to about 25 frames a second meanwhile.
- **Fix:** the same reads, made on the game's own sim after each beat.
  - `src/sim/moments.h`, `moments.cpp`: the scan's observer becomes `moho::MomentsWatch`, which appends to a `Moments` under its lock. `ScanReplayMoments` uses it too, with the same reads in the same order as before.
  - `ui/app/game_session.cpp`:
    - `StartLiveMoments`: a game played, not a replay, gets a watch in `FinishLoad`, after the beats run in the load (29, before anything fights).
    - `NotePictureBeat` feeds it each beat's hits and impacts before the picture takes them.
    - At the game's end, `EndLiveMoments` marks the moments complete. The score screen gets them at once, with no "Finding the game's moments" bar.
    - A played game keeps its hits and impacts without a picture too, so tests without a window get the same moments.
  - Replays still use the scan: their timeline needs moments ahead of what is shown.
  - The log line at the game's end gives the watch's cost: beats watched, seconds, ms a beat.
- **Tests** (ui-5; a 1v1 against FAF's Normal AI on SCMP_009 with cheats, seed 7; M28 as the opponent never lost its commander at its start, so the test's victory never came):
  - `ui/tests/postgame.lua`, in a window and without one: 32 checks pass and 0 fail each way, up to the score screen's markers. 3 of them are new: complete at the game's end, `scanning` false, the game's length. The watch: 3,727 beats in the window, 3,812 without, 0.001 ms a beat. No replay scan ran. The test then stops at line 308, `hotstats.combo_graph`: FAF 3841 makes `combo_graph` a local of `page_graph`. Pre-existing, and nothing to do with moments.
  - The scan's own check, on a `moho64` built from the same source (scratch copy): `--scan-moments` of that game's replay, with and without `--scan-off`, gives identical `.scan` fingerprints. It finds the same 4 moments the live watch found, ending at the same beat, 3756.

### Game fix 4: no 11.7 s first frame on a direct launch (2026-11-28, build ui-5)

- **Found in a game log** (same game): the launcher starts the game with `--session`, so the launch comes in the first frame, 0.9 s into the run. That frame waited for two start-up reader threads: one reads every `.dds` under `/textures/ui` for its size, the other decodes the lobby's faction paintings. Measured in the long-frame line: 11,679 ms of host time, all before the PreGameData line, where the join is. The freeze watch dumped at 10 s, at every launch.
- **Fix:** `ui/app/main.cpp` `JoinedThread::StopAndJoin`: at a launch, the threads are told to stop before their next file, then joined (`maui/texture_info.cpp` `PrefetchTextureSizes` and `draw/textures.cpp` `DecodeTexturesAhead` take a stop flag). What they didn't take ahead is read when first used, as before they existed. Started from the menus, they are long done and nothing changes.
- **Measured here** (ui-5, Ryzen 7 7700X, warm file cache, the postgame test's 1v1 on SCMP_009): the wait at the launch is 31 ms, against 259 ms for the same launch on the build before. The reported 11.7 s was a cold start; it can't be repeated here without emptying the file cache.

### Game fix 5: every game's replay kept, not only the last (2026-11-28, build ui-6)

- **Found:** the game writes each game's replay to `replays/<profile>/LastGame.SCFAReplay`, as the original does, so every game before the last was lost unless saved by hand. On 2026-11-28 a test game started from the launcher wrote over a player's own game of 18:46.
- **Fix:** `ui/app/game_session.cpp` `KeepLastGame`, called by `StartReplayFile` before it opens `LastGame` for the new game:
  - The old file moves to `Game_<when it was last written>.SCFAReplay` beside it, with its bookmarks file.
  - The game's Replay dialog and the launcher's Replays page both list it.
  - A file under 12 KB is left to be written over: a game left in its first seconds, such as a restart.
  - Nothing is ever deleted.
- **Test** (ui-6, a scratch profile): a 36,732-byte `LastGame` was kept as `Game_20261128-181217.SCFAReplay`, the time of its last write. The next game's 3,678-byte replay was not kept.

### Game fix 6: `--replay <file>`, for the launcher's Watch (2026-11-28, build ui-7)

- **Why:** the launcher's Replays page could list replays but not play them. The game opened one only from its own Replay dialog.
- **Change:** `ui/app/main.cpp`: `--replay <file>` opens the replay at start, through `GameSession::LaunchReplay`, as the Replay dialog and the score screen's "watch this moment" do. The front end and its backdrop wait, as for `--session`. A replay that can't be opened brings the main menu up with the reason in its notice line.
- **Tested** (ui-7, a scratch profile):
  - A 36,732-byte replay opened ("the replay is 4263 beats long (7:06)", then playing, 0:15 reached in 900 frames without a window).
  - A missing file: "cannot read ...", and the main menu came up.

### Game fix 7: no stutter after a victory, or while paused, at a raised game speed (2026-11-28, build ui-8)

- **Found in a game log** (`supcom-fork_20261128-213719.log`, ui-7): the player won at 67:16 of game time, 3,706 units on the map, at a raised speed. From the victory until they quit, every frame took 158â€“225 ms. Its host part was 103â€“125 ms: "(host: the game's beats)", made of ten "(beat: the sync given to the interface's scripts)" of 2.5â€“4.8 ms each, plus each beat's picture update.
- **Cause:** a paused beat (the game paused, or over: EndGame) moves no game time and runs inline in the frame's loop, not on the beats' thread. The beats due (`due_`, the game speed times the frame's time, capped at 1 s) all ran, up to ten a frame.
- **Fix:** `ui/app/game_session.cpp`:
  - `RunDueBeats`: a local game runs one paused beat a frame at most, then lets go of the rest of `due_`.
  - `AdvanceClock`: while the beats are paused ones, time goes in at 1Ã—, so they come at ten a second, the beat's own rate.
  - Network games keep the lockstep's pace, replays their stream's, and catching up is unchanged.
  - Paused beats are still recorded, so a replay plays what was played.
- **Test** (ui-8, a scratch profile, windowed): a 1v1 at +10 speed (10Ã—: 111 ticks a second), paused 5.13 s of real time, then resumed. The replay holds 643 beats against tick 590 at the end, so about 53 paused beats, ten a second. Before, the same pause at that speed ran about 100 a second, up to ten a frame.

### Game fix 8: `--open lan` and `--join <address:port>`, for the launcher's Multiplayer page (2026-11-29, build ui-9)

- **Why:** upstream's LAN game (frozen since 2026-11-09, but still in the code and in FAF's menu as "Multiplayer LAN") is our step 5's start. The launcher needs to open it without the test-only `--lua` option, which also turns on test file writes.
- **Change:**
  - `ui/app/main.cpp`: two options. `--open lan`, and `--join <address:port>` (the port 1 to 65535, the address not empty). A bad value stops the start with a message, as other options do.
  - `ui/user/notices.cpp/.h`: `SetMenuStart`, and `moho64ui_MenuStart()` handing it to the menu's script once.
  - `ui/data/hook/lua/ui/menus/main.lua`: once the main menu is made, it asks. `lan` calls FAF's own `ButtonLAN()` (the LAN/IP Connect screen). `join` first sets the screen's own `last_dc_ipaddress` / `last_dc_port` in the profile, so the screen opens with them filled in and Connect is one click away.
  - The lobby, the game and its network code are upstream's, unchanged.
- **Checked** (ui-9, a scratch profile, windowed):
  - `--join 192.168.1.20:16010` opened the LAN/IP Connect screen with both filled in ("SupCom 64: the launcher's start: join 192.168.1.20:16010, the LAN screen opened"), and the profile kept them.
  - `--open lobby`, `--join 192.168.1.20`, `:16010`, `â€¦:99999` and `host:16x` each stop with exit 2 and their message.
- **Upstream's network tests on this fork** (ui-8, the same network code). These are `ui/tests/net_game_host.lua` / `net_game_join.lua`, run over loopback without a window, as upstream ran them, each program on a scratch profile. All 13 passed with 0 failed checks:
  - 2 players
  - with an AI
  - a player ejected mid-game, with the host's replay played back identically
  - a player lost while loading
  - two true desyncs, caught from their beat and named (`u1` at 250, `rng` at 230)
  - maxSP
  - 3,000 beats, with and without an AI
  - a third player, an observer, a third ejected by vote, and the split eject
  
  The fingerprints were equal on every beat both programs ran, leaving out the `lua=` heap counters, as the lockstep's checksum does.
- **Two copies** (`tools/twocopies.py`, the headless build of these sources):
  - Copy A watched army 1 on one thread. Copy B watched another army on all 16, with its memory layout shifted.
  - Identical on all 4,001 beats of the gate's 4-AI game (SCMP_009, seed 1).
  - Identical on all 641 beats of the 50,000-unit stress battle (SCMP_028, 25,000 a side).
  - So the fork's speedups don't make each player's copy differ by what it watches, its threads or its memory.

### Game fix 9: the lobby's version check (2026-11-29, build ui-10)

- **Why:** two copies that would play a different game started anyway. Only the desync dialog said so, once the game ran (G5 item 3: build, game code, maps and mods matched by hash before a game starts).
- **This copy's identity** (`ui/user/identity.cpp/.h`, new). It is made on a thread of its own, from a copy of the file system's mounts, so the menus' own isn't touched. A live window starts it at start-up; otherwise the lobby's first ask does.
  - **program:** the running exe's bytes.
  - **code:** every `.lua`, `.bp`, `.scm` and `.sca` the game sees, leaving out `/maps/`, `/mods/`, `/loc/` and `/moho64ui/`.
  - **ours:** `data/fixes` and `data/ai` (found as the sim finds them), `/moho64ui/`, and our two built-in mods.
  - A zip entry counts by the CRC-32 from its archive's directory, with nothing unpacked. A folder file counts by its bytes, hashed with `Vfs::HashBytes` (a fast 64-bit hash, not cryptographic: it tells copies apart, it doesn't stop someone faking one).
  - A cache beside the preferences (`identity_cache.txt`) keeps each folder file's hash by path, size and write time. It is only written for a live window or a given `--prefs`.
  - Measured here: 10,948 files. The first start read 125.5 MB in 1.0â€“1.1 s (8 s once, with a cold disk and two programs at once). A second start took 0.45 s, reading nothing.
- **Engine pieces:**
  - `core/zip`: `Entry::crc32`.
  - `core/vfs`: `MountList`, a quiet `Mount`, `Identify` (with `HashCache`), `HashBytes`.
  - `core/hostfs`: `ProgramFile`.
  - Nothing in the simulation changed: the gate's 4-AI game fingerprint is SAME as fork-opt5's (4,003 lines).
- **Bindings:** `moho64ui_GameIdentity()`, `moho64ui_ContentId(vdir)` (a map's or a mod's folder: `.lua`, `.bp`, `.scm`, `.sca`, `.scmap`), and `moho64ui_IdentityForTests(part, value)` (test runs only).
- **The lobby** (`ui/data/hook/lua/ui/lobby/lobby.lua`, our hook; FAF's `lobby.lua` unchanged):
  - Two message types join FAF's own table of message types. **SC64Identity** goes both ways: the host answers with its own. **SC64Content** carries the joiner's map and mods to the host, each time they change.
  - Each side says in the chat when the other's copy differs, naming the part: "Joiner's SupCom 64 differs from yours: the game code."
  - The host's Launch Game refuses while a player's or observer's copy differs, or hasn't been sent yet (an older copy never sends one). Each reason goes in the chat: the program, the game code, our scripts, the map ("doesn't have this map" or "'s copy of this map differs"), or each mod.
  - A single-player lobby has no one to check.
  - The lobby's locals are read through its own functions' upvalues. A FAF update that renames them leaves the check out with a warning; it never breaks the lobby.
- **Tests** (`ui/tests/net_check_host.lua` / `net_check_join.lua`, run by `tools/net_tests.ps1 -Pair check`; FAF's real lobby over UDP, two programs, scratch profiles):
  - **Same copies:** host 8 checks and joiner 4, all pass; nothing stops the launch.
  - **`NET_CHECK_MISMATCH = 'code'`:** refused, "Joiner's SupCom 64 differs from yours: the game code." The Launch Game button launched nothing, and the joiner was told. 12 and 5 checks pass.
  - **`'map'`:** refused, "Joiner's copy of this map differs from yours." 12 and 4 checks pass.
  - **The network game tests still pass on ui-10:** plain, eject with replay, three with an observer.
  - **Upstream's lobby tests:** `lobby` (210 checks) and `ai_lobby` pass. `lobby_slots` (4 failed) and `lobby_small` (19 failed) fail the same without our block (`--own`, the block cut out), so those failures were there before.

### Game fix 10: real saved games, the replay route (2026-11-29, build ui-11)

- **Why:** Save kept a replay and said saving wasn't built (game fix 1). Load said the same. Long games had no way back.
- **A save is the game's replay so far:** `special_files.cpp` `InternalSaveGame` writes it as `savegames/<profile>/<name>.SCFASaveGame`, so FAF's Load dialog lists it. Then it calls `callback(true)`.
  - A network game isn't saved, since its other players couldn't continue it. The callback says so, and every player keeps the replay anyway.
- **Load continues it live:** `LoadSavedGame` tells the original's saves ("RGMH": they can't be loaded, and say so) from ours, then calls the host's `continueSaved`.
  - From the front end, it starts at once.
  - From a game's menu (FAF's Load Game and Quick Load), the save is checked first. Then the running game is left (`RequestSessionLoad`, request 4) and the save continues in a fresh front end, as the score screen's "watch this moment" does.
- **`GameSession::ContinueSaved`** (`ui/app/game_session.cpp`):
  - The session comes from the save's header: map, mods, scenario options, armies, seed. The fixes follow the save's mark, and the sim order its options. The focus is the one human army: a save with two or more humans is a network game's, and is refused.
  - Each beat's orders are the save's own, until they run out (`CommandStream::NextBeatBytes`: the bytes before each Advance). They are recorded and applied through the live path, exactly as the live game applied them, without the replay client's filtering. The player's orders meanwhile are dropped.
  - `CatchingUp()` includes it: beats run as fast as they go, in a window by time slices as a jump back does, and the paused-beat pacing of game fix 7 steps aside.
  - No beats run behind the loading screen: they would miss the save's orders.
  - Then the game is the player's. Its new replay holds the whole game, so it can be saved again.
- **The game's screen** shows "Loading the saved game: catching up with it. Your orders count once it has." until it has (`moho64ui_SavedGameCatchingUp()`, our gamemain hook).
- **Sim untouched:** the orders go through the same `ApplyCommands` as any live game's.
- **Test** (`ui/tests/save_continue.lua`, `tools/save_test.ps1`; a 1v1 against M28 on SCMP_009 from a launcher session, scratch profile, no window):
  - **play:** the commander walked (an order at tick 70) and the game was saved at tick 150 (4,428 bytes), then played to 300.
  - **load:** the save was continued from the front end. It caught up ("its 150 beats, tick 150") and played to 300.
  - The two runs' fingerprints are **equal on all 302 beats**: before the save point, at it, and after.
  - **ingame:** a new game, at tick 50 `LoadSavedGame` from the game's own state. The game was left, and the save continued. Its fingerprints are also equal to the first run's on all 302 beats.
  - **`--load <file>`** (the launcher's Continue): continued, caught up at tick 151, live. A file that isn't a save is refused with the reason, and the main menu comes up.
- **A 56-minute test game** (a copy) continued as a save: 33,491 beats (31,101 ticks) caught up in 615.6 s, then live.
  - Measured here: no window, 16 threads, about 50 ticks a second.
  - A long game takes minutes to load. The load's speed is a step 3 task.

### Opt 6: the unit views refilled in place (2026-11-29, build ui-12)

- **Found** with `MOHO64UI_SYNC_PROFILE=1` (new, measuring only: the sync's delivery in parts, and `RefreshUserUnits`' parts, logged every 100 beats).
  - At 50,000 units, headless, the interface's sync took 34.3 ms of each beat. Nearly all of it was `RefreshUserUnits`: the views 19.5 ms, the store 9.3, gone units 1.6, the copies 1.2.
  - OnSync, the unpacking and OnBeat together took under 0.2 ms.
- **Change:**
  - `src/sim/sim_view.cpp` `UnitViews` fills the views already in its vector again in place, every field set, so a kept vector's strings and lists keep their buffers.
  - `ui/user/user_units.cpp` keeps its vector from beat to beat.
  - The renderer's picture copy, which keeps its vector too, gains the same way.
- **Measured** (50,000 units, the refilled stress battle, headless): views 19.5 â†’ 10.1 ms. The sync went 34.3 â†’ 22.7 ms a beat.
- **Checked:**
  - The gate's 4-AI fingerprint is SAME as fork-opt5's (4,003 lines), since `UnitViews` only reads the sim.
  - `tools/save_test.ps1`: all three phases equal on 302 beats.
  - `tools/net_tests.ps1`: plain, 36 and 23 checks pass, the fingerprints equal.

### Opt 7: the renderer's unit listing at 50,000 units (2026-11-29, build ui-13)

The renderer only: the simulation, and so both gates, are untouched. Every change gives the same picture: the same calls with the same values, in the same order, or the same answer found faster.

- **Found** with `MOHO64UI_RENDER_PARTS=1` and `MOHO64UI_RENDER_UNITPARTS=1` (both new, measuring only, below). At 50,000 units `World::AddFrame`'s unit loop took 60â€“98 ms a frame (with its own timers' cost). The largest parts:
  - deep tracks 13â€“21 ms, the wear's lookup 10â€“12, the mesh-name tests 10, movement dust 6â€“8;
  - once a beat, the wear's watch about 22 ms.
- **Changes** (`render/`):
  - **Mesh names asked once** (`world.h` `MeshKind`): whether the mesh a script set on a unit is a shield's or a cloak's, kept by its place in `Frame::blueprints`. Each unit's mesh name was copied and lowered three times a frame. That part fell to its timers' floor.
  - **Deep tracks' and snow tracks' lists by unit** (`deep_tracks.cpp`, `tracks.cpp`): let go of at twice the most units seen of late, never under the old limits (40,000 and 20,000). With fixed limits, a battle of more units emptied them every frame: `walkers_` was refilled with 50,000 entries a frame, and over 20,000 walkers `feet_` lost every step, so walkers left no footprints.
  - **The side passes** (`world.cpp` `AddFrame`, world.h `kSideUnits`): with 2,000 units or more, three per-unit jobs run on two other threads while the frame's thread lists the units. They are the press into the deep tracks, the movement dust, and the wear's lookup.
    - Each pass gets its units one at a time, in the frame's order, as the listing gave them.
    - What each reads once per kind of unit (blueprints, feet, own prints and their pictures on the card, dust kinds) is read first, on the frame's thread (`DeepTracks::Warm`, `MovementDust::Warm`).
    - The wear found is laid on each unit's model after the listing (`MeshRenderer::WearAt`). The order of the wear rows in the card's buffer changes; each model's own offset is kept, so the picture is the same.
    - `MOHO64UI_NO_SIDE_PASSES=1` puts it all back on the frame's thread (for comparing, and a way out).
  - **The wear's watch** (`unit_wear.cpp` `Watch`, once a beat): it no longer goes through every unit for each hit, shot, beam and blast.
    - A hit's unit is found by its id.
    - `unitAt` looks among the units listed in the point's square of an 8-unit grid.
    - Each unit's blasts are those in the squares its reach covers, taken in their order. Sums and the nearest come out the same.
- **Checked:**
  - `MOHO64UI_CHECK_SIDE_PASSES=1` (new): 2,800 frames at 50,000 units. The listing's own notes of whom it would have given each pass were equal to the passes' lists every frame, and nothing for a kind was read on the side.
  - `MOHO64UI_CHECK_WEAR_GRID=1` (new): 12.5 million lookups at 50,000 units, each also made the old way, 0 different.
  - `tools/save_test.ps1` equal on 302 beats. `tools/net_tests.ps1 -Replay` passes, its fingerprints equal.
  - The gates weren't rerun: the simulation's code didn't change. The stress harness gained `Sync.StressBenchSpawned` (the interface's copy only). S1 at 10,000 units against fork-opt5-check's run: all 783 beats equal but for the `lua=` heap counter (57,545 against 57,550, the harness's larger script). So S1's reference must be remade with this harness.
- **Measured** (this PC: Ryzen 7 7700X, RTX 3080, 540 Hz screen; `bench/run-fps.ps1`, full screen at 2560x1440, the refilled battle at real time, timed once every unit is spawned): with render fix 1, below.

### Render fix 1: the latency limiter on a 540 Hz screen, and in full screen (2026-11-29, build ui-13)

- **Found** (`MOHO64_LATENCY_STATS=1`, new: the limiter's own summary at the end of a game). Low Latency, on by default, made the frame wait for the one before (one frame ahead, never trying the way without):
  - 12 ms a frame at 50,000 units and 6.8 at 5,000.
  - The frame rate was a third lower than with Low Latency off: 19.1 / 11.5 FPS against 26.1 / 18.2 at 50,000, in a 1600x900 window.
- **Why:** it never knew the screen's refresh.
  - A window's frame statistics give this screen's refresh as 1.85 ms (540 Hz), and `RefreshGrid` took nothing under 2 ms for a refresh.
  - Full screen gave no frame statistics at all (none in 9,350 frames).
- **Changes** (`render/gfx_latency.h`, `render/gfx_d3d12.cpp`):
  - Refreshes down to 0.8 ms accepted.
  - Without statistics, the period is the screen's own rate (`EnumDisplaySettings`, asked every 600 frames).
  - Where the refresh isn't known at all, the way without is tried too.
  - The frame-rate keeper (`Keep`) counts frames up to 0.5 s apart (0.1 before). A window ends at 120 frames or 2 s, and a try is due after its frames or as many 120ths of a second, so it works at 15 frames a second.
  - Screens slower than 500 Hz and frame rates over 60 are as before.
- **Measured:** 50,000 units in the window 27.5 / 19.0 FPS with Low Latency on (it now keeps two frames ahead and waits 0.5 ms a frame). That is as fast as Low Latency off.

**Opt 7 and render fix 1 together**, fork ui-13 against ui-11 (ui-12 was not timed in the window). Full screen 2560x1440, close / far view, FPS:

| Units | ui-11 | ui-13 |
|---|---|---|
| 5,000 | 55.3 / 53.5 | 143.7 / 146.0 |
| 10,000 | 31.6 / 31.6 | 91.7 / 90.8 |
| 25,000 | 12.9 / 10.0 | 37.9 / 38.1 |
| 50,000 | 8.4 / 7.0 | 21.8 / 21.0 |
| 100,000 | not run | 9.6 / 8.9 (see below) |

- ui-11's runs, and the first ui-13 runs, timed the close view partly while the forces were still spawning. The table's ui-13 numbers are all after the spawn.
- The game's speed: said here at first to be 1.000Ã— to 50,000, by the harness's BENCH samples. In the window those time the beats by the game's own clock. By the wall clock (ui-14's `fps_camera.lua`) it was real time to 25,000, about 0.55 at 50,000 and 0.3 at 100,000 (opt 8).
- **Found, not fixed (the next task):**
  - The renderer's memory grows with the units it draws as models at once, and doesn't come back.
  - Spawned in the default start view (zoom 160 over a corner of the spawn grid): peak 10.9 GB at 50,000 units (8.8 with the side passes off, so it was there before) and 18.6 GB at 100,000.
  - With the camera over the battle's middle while they spawn: 3.9 GB at 50,000 and 5.2 GB at 100,000.

### Render fix 2: the frames' upload pages let go of (2026-11-29, build ui-14)

- **Found** with `MOHO64UI_RENDER_MEMORY=1` (new, below): while units spawned in view, the program's memory grew by 650â€“780 MB a second.
  - The growth was in "bones: matrices made" (+320â€“400 MB a second), "ray tracing scene" (+130â€“260) and "icons, bars" (+160â€“180).
  - Each writes a per-frame buffer (`WriteBuffer`) that grew a little each frame. The frame's upload allocator (`AllocateIn`) then made a new page of just that size, since the last big one was too small. It never let go of a page.
- **Change** (`render/gfx_d3d12.cpp`; the same in `gfx_vulkan.cpp`):
  - A page larger than the usual one is made with half again as much room.
  - A page that none of its slot's last 60 frames wrote into is let go of, at the slot's start, when the card is done with it.
- **Measured** (50,000 units spawned in the default view): peak 10.9â€“13.1 â†’ 3.8 GB; 49 pages (439 MB) let go of in the run; the frame rate the same. At 100,000 units: 18.6 â†’ 5.7 GB.

### Opt 8: the beat's copies for the picture and the interface (2026-11-29, build ui-14)

- **Found:** the beat-speed problem.
  - In the window the game ran at about 0.55 of real time at 50,000 units. The harness's BENCH samples time the beats by the game's own clock there, so they said 1.000. `bench/fps_camera.lua` now gives the speed by the wall clock.
  - `MOHO64UI_BEAT_LOG`: a beat on its thread took 104â€“120 ms, the sim 45â€“62 of it, the picture's copy of it 56â€“58.
  - `MOHO64UI_BEAT_PARTS=1` (new): of that copy, poses 29.3 ms, unit views 14.6, the units' frame lines 9.0.
  - The interface's sync took another 24.7 ms on the main thread before the next beat could begin.
- **Changes:**
  - **Poses** (`src/sim/sim_view.cpp`, `UnitPoses`): a skeleton's rest pose at a scale is worked out once a beat instead of for every unit. The scratch lists are kept, and the poses are written into the entries kept from the beat before.
  - **The picture's views and poses**, and the interface's views (`ui/user/user_units.cpp`): made on the simulation's workers, idle right after its beat (`UnitViews` and `UnitPoses` take a pool), each unit's into its own place.
  - **The units' frame lines** (`render/sim_frames.cpp`):
    - Each view's pose and hidden bones are found by walking the three lists together, since they come from the same walk over the units. The two maps of 50,000 entries are used only where that does not hold.
    - A unit's blueprint and mesh names are looked up only when its place had others last beat.
    - The beat let go of keeps its lists' room for the next.
- **Checked:**
  - `MOHO64_CHECK_POSES=1`: 82 million units' poses, also found the old way, bit for bit the same (serial and on the workers).
  - `MOHO64UI_CHECK_BEAT_WALK=1`: 79.5 million units' places the same as by the maps.
  - Gate G1 with the headless build (`f06f7cdf...`): SAME on 4,003 lines.
  - `tools/save_test.ps1` equal on 302 beats. `tools/net_tests.ps1 -Replay` passes, host and joiner equal on 1,118 beats.
- **Measured** at 50,000 units, in the window:
  - The picture's copy went from 57.8 to 20.2 ms a beat.
  - The interface's views went from 12.1 to 3.4 ms, and its sync from 24.7 to 16.0.
  - The game's speed went from 0.55 to 0.75â€“0.82. Full screen 2560x1440 (wall-clock speed), close / far:
    - 25,000: 40.2 / 40.5 FPS at speed 1.00 / 1.00.
    - 50,000: 19.3 / 17.9 FPS at 0.75 / 0.82.
    - 100,000: 9.1 / 9.3 FPS at 0.41 / 0.34.
- **Left** at 50,000: the sim's tick in the window (46â€“62 ms; 36 headless), the interface's store (9.7 ms a beat), and the wait for the frame after a beat ends. The interface's sync must end before the next beat, because its handlers read the live simulation.

### Opt 9: the beat's sounds, and the interface's store (2026-11-29, build ui-15)

- **Found** with `MOHO64UI_BEAT_CYCLE=1` (new, below). At 50,000 units a beat's way round took 193â€“214 ms late in the battle:
  - 127â€“137 ms on its thread: the sim 58â€“65, the picture's copy 25, and **deciding the beat's sounds 35â€“39**;
  - 42â€“53 waiting for the host's step;
  - 21â€“26 finished on the main thread (the interface's sync).
- **Changes:**
  - `ui/app/game_session.cpp` `DecideBeatSounds` made whole `UnitViews` of every unit each beat (strings, lists) and used only their ids and places. It now lists just those, from the same units in the same order: the same actions. Sounds 37 â†’ 4 ms a beat.
  - `ui/user/user_units.cpp` `RefreshUserUnits`: each view's place in the store is found by walking the store (a `std::map` in id order) along the views. `emplace_hint` still finds or makes the right place for a view out of that order.
  - The beat's view is swapped into the store, not copied (`UnitViews` sets every field of every place again next beat, so the store holds the same views). The store's part stayed at about 9 ms: its time is the walk over 50,000 scattered units, not the lookups or the copies.
- **Checked:**
  - `tools/save_test.ps1` equal on 302 beats.
  - `tools/net_tests.ps1 -Replay` passes.
  - `tools/ui_tests.ps1` (new: upstream's in-game interface tests on a scratch profile): `game.lua` 219, `pick_select.lua` 11, `dock.lua` 33, `orders_work.lua` 29, `guard_orders.lua` 16 checks, 0 failed.
  - The sim's code is unchanged since ui-14's gate.
- **Measured:**
  - A beat's way round at 50,000: 114â€“120 ms (74â€“76 on its thread, 24â€“28 waiting, 16 finished).
  - Full screen 2560x1440, close / far, the game's speed by the wall clock:
    - **50,000: 15.3 / 15.6 FPS at 1.00 / 1.00.**
    - 100,000: 6.1 / 6.2 FPS at 0.57 / 0.54.
  - The frame rate at 50,000 is lower than ui-14's (19.3 / 17.9 at 0.75 / 0.82): the game now runs a third more beats a second, each with its picture's update and its sync on the main thread.
- `MOHO64UI_BEAT_CYCLE=1` (measuring only): a beat's way round, the mean of 100 in the log. Its thread (its start, the sim, the picture, the fingerprint, the sounds), waiting for the host's step, finished here, and the gap to the next beat's start.

### Game fix 11: spectating (2026-11-30, build ui-16)

- **Requested:** a way to leave the armies and watch AIs fight, seeing everything, and to pick a player in the game to see only what that player sees.
- **What was there:** the engine already ran a game whose player is an observer (FAF's lobby's Go Observer; network observers, `tools/net_tests.ps1`). FAF's score list already switches views: a click on an army's name gives that army's view, and its Observer line gives the whole map. Two things blocked it: the launcher's skirmish page always gave the player a slot, and it launched with `AllowObservers = false`, so a watching player couldn't switch views.
- **Changes in the fork:**
  - `ui/app/game_session.cpp`: in a local game with no focus army, the player's command source is set to 0. It is his observer's seat, since a local game's sources are its human armies' owners and then its observers. Before, the value could be left over from the previous network game.
  - `ui/app/game_session.cpp` `PrepareContinue`: a save with no human army and exactly one command source (the observer's) continues with the player watching, no focus army. Before, it was refused with "it has no player's army".
  - `ui/data/hook/lua/ui/game/gamemain.lua` `SC64SpectatorNote`: a player who watches a game (not a replay) from its start gets an announcement 3 s in: "You are spectating: you see the whole map. Click a player's name in the score list to see only what they see. Click Observer to see everything again."
- **The rules for switching views are unchanged:** a player whose army plays can't take another army's view (`ui/tests/focus_refused.lua`, new).
- **The launcher's side** (not in the fork): a Spectate switch and a "Watch the AIs" preset on the Skirmish page. A session with no slot of the player's names him in `Observers`, and every skirmish now has `AllowObservers = true`, as FAF's lobby has in single-player games.
- **Checked:** see the step 5 log, 2026-11-30.

### Game fix 12: the launcher's link for online games, GPGNet (2026-11-30, build ui-17)

- **Why:** online play through our own server (step 6). The launcher finds the lobby there and carries the game's traffic through the server's relay. The game must take its orders from the launcher, as the original took GPGNet's and FAF's client still gives them.
- **Before:** `GpgNetActive()` was always false and `GpgNetSend` did nothing.
- **Changes:**
  - `ui/net/gpgnet.{h,cpp}` (new): one TCP stream to the launcher, FAF's GPGNet framing (a command and its arguments, integers and strings).
  - `ui/app/main.cpp`: `--gpgnet <host:port>` makes the link once the log is open; the scripts see `/gpgnet <host:port>` among their arguments.
  - `ui/user/basics.cpp`: `GpgNetActive()` says whether the link is up; `GpgNetSend(command, ...)` sends; `moho64ui_GpgNetPoll()` hands over the next message from the launcher.
  - `ui/data/hook/lua/ui/menus/main.lua` `SC64GpgNetRun`: the launcher's CreateLobby, HostGame, JoinGame, ConnectToPeer and DisconnectFromPeer call FAF's own `lobby.lua`. `Exit` (ours) closes the game when the server's lobby is gone before the game started.
  - `ui/net/lobby_core.{h,cpp}` `SetExternalPeers`: in an online lobby the host's NewPeer isn't acted on. The launcher names each peer at a local port of its relay link. `ui/user/lobby.cpp` turns it on when the link is up.
- **Nothing changes without `--gpgnet`:** LAN games, skirmishes and replays run as before. The simulation isn't touched.
- **Checked:** `tools/online_test.ps1` (the step 6 log): two games through our server and its relay on this PC, equal over 441 and 450 beats.

### Game fix 13: a slow first version check no longer blocks an online game (2026-11-30, build ui-18)

- **Found by** `tools/app_test.ps1` (the step 6 log, 2026-11-30): in one run each fresh copy took over 60 s to make its identity (30.7 s of reading by its own count, against 1.4â€“1.8 s in the run after). The joiner gave up sending it after 60 s, so the host never had it and refused Launch Game for good: "Bob hasn't sent a SupCom 64 version check". A friend's first online game after a fresh install is just that case: no `identity_cache.txt` yet, and every file read for the first time.
- **Change** (`ui/data/hook/lua/ui/lobby/lobby.lua`, our hook): `SendMine`, and the wait in `OnIdentity` before comparing, wait for this copy's identity for as long as the lobby lasts, not 60 s. When it went out 10 s or more late, the log says so, timed by the PC's clock (`moho64ui_WallSeconds`; the engine's `GetSystemTimeSeconds` is not the PC's clock).
- **Test** (`ui/tests/net_check_join.lua` / `net_check_host.lua`, new variant `NET_CHECK_SLOW = <seconds>`): the joiner's identity is held back that long through a stand-in for `moho64ui_GameIdentity`. With 75 s, before the change: host 2 failed ("the joiner's identity comes", "nothing of ours stops the launch"), joiner 2 failed, as in the app test. After: host 8 ok and joiner 4 ok; "our version check went out after 74 s". The plain, `'code'` and `'map'` variants still pass (8+4, 12+5, 12+4).
- The program is unchanged (exe `986d4ae5`, ui-17's), and so is the simulation. The identity's "ours" part changes (our scripts did), so ui-18 and ui-17 copies refuse to play each other, as the check is meant to.

### Game fix 14: online battles straight from the launcher's lobby (2026-11-30, build ui-22)

- **Why:** requested: the multiplayer lobby in the launcher, not in the game, working as the Skirmish page does. The lobby (map, options, AIs, each player's start, faction, team and colour, Ready, chat) is now the launcher's, kept on our server (step 6 task E). The game has to start the battle without a lobby screen of its own.
- **Changes** (Lua only; the program is ui-21's):
  - `ui/data/lua/sc64_direct.lua` (new, `/moho64ui/lua/sc64_direct.lua`): a lobby object with no screen, after FAF's automatch lobby (`autolobby.lua`) but for our setups, with AIs, options and observers. The host's game gets its launcher's setup (`SC64Setup`: Skirmish's `--session` text, checked by the launcher for a plain table, read here with `loadstring` and nothing else in reach) and hosts. Each joiner joins and connects to the others (the launcher's `ConnectToPeer`), is sent the setup, and answers once connected to all of them with its identity and its copy of the map and mods, as `lobby.lua`'s hook checks them (game fix 9). The host compares: equal, it sends `Launch` with the setup and everyone launches with it, each with its own copy of the mods (`Mods.GetGameMods`, as FAF's lobby). Not equal, or someone not connected in 240 s: `SC64Problem` to the launcher, which calls the start off for everyone. A screen says who the game is connecting to.
  - `ui/data/hook/lua/ui/menus/main.lua` `SC64GpgNetRun`: CreateLobby with init mode 1 (FAF's automatch kind) makes that lobby; `SC64Setup` (ours) goes to it. Init mode 0 is FAF's `lobby.lua`, as before.
- **The simulation isn't touched:** the games launch through the same `LaunchGame` as FAF's lobby.
- **Checked** (`tools/online_test.ps1 -Direct`, new: our server and two games on this PC through the relay, the launcher's online side driving them as the launcher would):
  - Alice hosts with a classic AI in start 2, Bob joins and is Ready, Alice launches: both games start straight into the battle, 3 armies and the map's 2 civilians, **equal over 445 beats**, the replay in the vault.
  - `-Mismatch`: Bob's version check says another program. The host's game says "Bob's game differs from the host's: the program and the game code and our scripts", the start is called off, both games close, and both launchers are back in the lobby with that sentence.
  - `tools/app_test.ps1` (two real launcher windows): the step 6 log.

### Game fix 15: a joiner's connection before the host's game hosts (2026-11-30, build ui-23)

- **Found by** `tools/app_test.ps1`'s second run of game fix 14: the joiner's game stayed at "Connecting to game host..." and the host's at "Waiting for Bob to connect" until the test's guard closed both. From the launcher's lobby every game starts at the same moment, so a joiner's connection can reach the host's game before its HostGame. Over UDP that connection waits for the lobby to accept it (`LobbyCore::OnIncoming`: at a lobby not hosting, "an unknown one is left waiting"), and nothing accepted it once the lobby hosted. Before, the host's game always hosted long before anyone joined.
- **Change** (`ui/net/lobby_core.{h,cpp}`): a lobby not hosting and not joining keeps such connections (`unclaimed_`); `Host()` accepts them; one closed or failed meanwhile is dropped from the list. Network code only: the simulation isn't touched.
- **Test:** `tools/online_test.ps1 -Direct -HostDelay 8` (new; `SC64_TEST_HOST_DELAY` makes the host's game host 8 s late, so Bob's connection always comes first): 11 + 11 ok, equal over 446 beats. Also passed with the change: the old flow (`online_test.ps1`: equal over 453 beats), `net_tests.ps1 -Pair game -Replay` (36 + 23 + 3 ok, equal over 814 beats, the replay over 862) and `-Pair check` (8 + 4 ok).

### Game fix 16: an AI takes over a player who leaves (2026-11-30, build ui-24)

- **Why:** requested: an AI takes the place of a player who leaves or is disconnected (step 6 task F).
- **Before:** a player who left or was disconnected had their army defeated by the game's rule (`AbandonedByPlayer`: DisconnectShare). FAF's lobby option AIReplacement offers only Off; the Adaptive AI keeps its takeover code for AI armies only.
- **Change** (`data/fixes/hook/lua/aibrain.lua`, new; the engine's script fixes, so live games and their replays alike): with the lobby option `SC64AITakeover = 'on'` (the launcher's "When a Player Leaves: An AI takes over", on by default in online lobbies), a human army abandoned takes the Adaptive AI's class and runs that AI's own takeover (its managers set up from the army as it stands, its skirmish systems started). Everything runs in the simulation, on every player's game at the beat the lockstep ends the player's source.
- **The launcher's AIs belong to nobody** (OwnerID ""): with the host's command source they were defeated when the host left.
- **Checked:** `tools/online_test.ps1 -Direct -LeaveAt 150`: Bob quits at tick 150; at tick 155 "the Adaptive AI takes over army 3", a minute later "8 units, brain AI"; Alice's game plays on to tick 1,921. Its replay played back: **equal over all 1,921 beats**, the takeover at the same tick.

### Game fix 17: online games saved, and resumed from a launcher lobby (2026-11-30, build ui-24)

- **Why:** requested: online games saved and resumed later, as in other strategy games: the host saves, and the game resumes in a lobby in the launcher where its players take their seats back or an AI plays them.
- **Saving** (`ui/user/special_files.cpp` InternalSaveGame; the menu hook `ui/data/hook/lua/ui/game/tabs.lua`): an online game of the launcher (the GPGNet link up) is saved as any game, the replay so far; the menu has Save Game in it; the launcher is told (`SC64Saved [file, name]`) and writes the seats beside the save (`<save>.sc64.json`). LAN games of the game's own lobby still aren't saved.
- **Resuming** (`ui/app/game_session.cpp` `LaunchNetworkResume`, new; `LaunchNetwork` takes it when the configuration has `SC64Resume`): the session and its orders from the save, as `ContinueSaved`, but a network game: one client per source of the save, each with the uid of whoever sits in its seat now (`SC64Resume.Seats`), the empty ones left out from the first live beat (so the AI takes their armies: game fix 16), those that ended in the save left out with no source to end again. Every player's game runs the save's beats on its own, as fast as they go, then the lockstep starts: all games alike, so the same game. `RunDueBeats` takes the save's orders first in a network game (`net_ && resume_`).
  - Found on the way: a continued save's catch-up ran 50 beats a frame only because `fastForwardTo - tick` wrapped once its first beat had run; a resumed online game is at tick 0 there and ran none. It now asks for 50 (10 in a window) itself. Single-player continues run as before.
  - Resumed alone: `CLobby:LaunchGame` takes the network launch for a resume even with no peer (`LobbyCore::HasConnector`), so the empty seats go to the AI.
- **The starting screen** (`ui/data/lua/sc64_direct.lua`): each game is told its own copy of the save (`SC64ResumeFile [file, sha256]`), launches with it, and the host compares every copy's SHA-256 with its own before the battle.
- **The simulation isn't touched:** the orders are the save's, through the same `ApplyCommands`.
- **Checked** (`tools/online_test.ps1`, our server and two games on this PC):
  - `-SaveAt 150`: Alice saves at tick 150 (5,436 bytes), the seats beside it.
  - `-Resume <it>`: both take their seats back; both games catch up (150 beats) and play on: **equal over 538 beats**, and the resumed game **equal to the original over its first 152 beats**.
  - `-Resume <it> -ResumeAlone`: Bob away; his client left out from beat 1, "the Adaptive AI takes over army 3" at tick 151, the AI builds; the game plays to tick 900.

### Opt 10: the units' wear and dirt watched on worker threads (2026-11-30, build ui-19)

- **Found** (`MOHO64UI_RENDER_PARTS`, new sub-parts in `render/unit_wear.cpp`; ui-18, 50,000 units, full screen, the far view's 515 frames averaged): the watch of battle scars, snow and dirt took **15.9 ms a frame**, the most after the unit listing (17.5).
  - Its dirt pass runs on **every frame**, not once a beat: 6.1 ms each.
  - Its gathering of the beat's units: 9 ms a beat.
  - Both looked up each of 50,000 units in a hash map. Each record is about 1 KB, with its 900-byte look in the middle, so 50,000 of them don't fit the processor's 32 MB cache, and each unit's fields were a separate memory miss.
- **Changes** (`render/unit_wear.h/.cpp`, the renderer only; the same results):
  - **Records found by walking the last pass's list** along this frame's, from where the last was found, 8 places on; the rest by id as before. A record is taken only for its own id, and the list is let go of whenever any record is forgotten. A beat's frames have the same list, and a new beat's is the last with some gone and some added: **99.6% of records were found from the list**.
  - **The walk tells, without reading the records, whether any record came up twice** (two of a frame's units under one id). It tracks which of the last list's places are taken, each record's own place (`foundAt`), and the few found by id. Where it can't tell, the pass runs one unit at a time, as before.
  - **The dirt's step and the beat's gathering run on a pool of the renderer's own**: 4 threads, a quarter of the processor's. Each unit touches only its own record, the ground and the weather, in the calling thread's floating-point state. A new unit's set-up reads shared caches (its blueprint's moves, its model), so it is left for after, in the list's order. With 8 threads the close view's game speed fell to 0.96.
  - **The record's fields the passes use come first**, and the marks and the look last.
- **Checked** (`MOHO64UI_CHECK_WEAR_FIND=1`, new; 50,000 units, 2,200 passes):
  - 171,886,951 records found, each also looked up by id: **0 different**.
  - 88,866,931 dirt steps and 82,121,111 gathered units on the workers were redone on the calling thread from copies of the records, every field compared bit for bit: **0 different**.
  - 3,926 passes said they gave no record twice, each checked by sorting: 0 wrongly. 3,906 passes ran on the workers and 20 one by one.
- **Measured** (`bench/run-fps.ps1`, 50,000 units, full screen 2560x1440, this PC):
  - The watch: 16.4 â†’ **4.7 ms a frame** (dirt 6.1 â†’ 1.3, gathering 6.3 â†’ 1.1, the units' health and snow 2.8 â†’ 2.3).
  - **18.1 / 18.2 FPS at game speed 0.99 / 1.00**. ui-15 recorded 15.3 / 15.6 at 1.00. Today's ui-18 measured 14.3 / 14.7 with the overlay on, which costs a little.
- Nothing in the simulation changed.

### Opt 11: the renderer's unit work on worker threads (2026-11-30, builds ui-20 and ui-21)

The renderer only (`render/`): the simulation, and so both gates, are untouched. Every change gives the same picture: the same calls with the same values in the same order, or the same answer found faster. Each has a check mode, run at 50,000 units and on an ordinary watched game.

- **Found** (ui-19, 50,000 units, full screen 2560x1440, `bench/run-fps.ps1 -Overlay` with the new `MOHO64UI_RENDER_SIDEPARTS=1`; the far view's frames averaged, this PC):
  - The unit listing took **18.7 ms a frame** of the frame's thread: 16.1 listing, then 2.6 waiting for opt 7's side passes.
  - The side passes took 10.8 ms (deep tracks) and 12.7 ms (dust 4.8, the wear's looks 7.9) on their two threads. So the listing on workers alone gains nothing: the side passes had to come down with it.
  - The rest of the frame's thread: the beat's events and effects 5.7, the wear's watch 4.1, the frame blended (`FrameAt`) 1.6, the dust's `Prepare` 1.7, the host's frame 8.7 (the beat's sync, 16 ms a beat).
- **Changes:**
  1. **The unit listing on the renderer's workers** (`world.cpp`: `World::UnitList`, `ListUnit`, `UnitList::ListApart`, `Take`, `ListUnitsOnWorkers`).
     - `ListUnit` is the body of `AddFrame`'s loop over the units, moved whole (by a script: `continue` became `return`). It is still how a unit is listed on the frame's thread.
     - With 4,096 units or more, the units are listed in chunks of 1,024 on `WearPool()`, each chunk into lists of its own. The frame's thread then takes the chunks in the frame's order, so each list of the frame is as `ListUnit`'s calls in that order would have left it.
     - What only adds to a list of the frame (the unit's models, its symbol, bars and pause mark, where its name goes, what can be pointed at) a worker makes with the same code from the same values: `MeshRenderer::AddTo` and `StrategicIcons::AddTo / AddBarTo / AddMarkTo` call the bodies of `Add`, `AddBar`, `AddMark` (`MakeAdded`, `MakeListed`, `MakeBar`, `MakeMark`), and `TakeListed` / `Take` append.
     - What keeps something from frame to frame, or hangs on the calls before it (the ground cleared under a structure, a snow track, the hidden outline's mark, lamps, a ship's spray, ripples, what floats, a warp-in let go of), a worker only notes with its values, where the call would do something (its own first tests, asked apart: `Ripples::MayAddHull`, `Water::MayAddAfloat`, `Surf::MayAddShip`). The frame's thread makes the calls, in order.
     - Everything else stays the frame's thread's: a unit that is dying, selected or pointed at, a building the fog of war remembers, what may ride the waves or lays a wake, a factory's machinery, a cloaked unit, a commander warping in, a shield's shell, and any unit whose kind is asked something for the first time. `ListUnit` lists it at its place in the order. In the stress battle that is 5 to 7 units of 50,000 a frame; in the watched game about 1 in 8.
  2. **The wear's looks on the listing's workers**, each for its chunk's units (`UnitWear::Look`: a unit's own record alone), where no id comes twice (each id larger than the one before); and **laid on the models on the workers** (`UnitList::LayWear`, `MeshRenderer::WearRoom / WearPlace`: each look's places counted first in the old loop's order, so the frame's lists are the same). The 50,000 `WearAt` calls took 3.9 ms.
  3. **The deep tracks' pass by kind** (`deep_tracks.cpp`: `DeepTracks::Kind`, `KindOf`, `AddUnit` by kind). `AddUnit` asked five lists by the blueprint's path and the pictures' names for every unit every frame. They are asked once a kind now (`LookKind`: the same lookups in the same order; the rest of `AddUnit` is `AddUnitOf`, unchanged).
  4. **The frame's units blended on the workers** (`sim_frames.cpp`, `BlendUnitsOnWorkers`: `BlendUnits`' loop in chunks, each unit written at its own place of the list kept; each chunk's walk through the next beat's units begun where a search puts it, and checked against where the chunk before ended), and both beats' bones copied on the workers.
  5. **The effects' lookups** (`effects.cpp`, `particles.cpp`): a unit of the frame is found by searching the units' ids alone (`Effects::UnitAt`, 200 KB instead of 8 MB of units; the last one found is kept, since an effect asks two or three times); an emitter is found once for `Running`, `Move` and `Hide` (`Particles::PlaceOf`, `RunningAt`, `MoveAt`, `HideAt`).
  6. **The deep tracks' and the dust's passes begun before the wear's watch**, when every kind of the frame's units has been read for them before (`AddFrame`: `findSideUnits(true)` makes and reads nothing then, and the watch changes nothing it reads). The passes are the same; they get the watch's 4 ms for a start, and the listing no longer waits for them. Their units are found on the workers (`findSideUnitsOnWorkers`).
  7. **The dust's units not seen let go of by notes** (`movement_dust.cpp`, `goneSince_`): `Prepare` went through every unit kept, every frame (1.7 ms). A unit given the frame before and not now is noted; only the oldest notes are looked at.
  8. **The renderer's pool: 8 threads** (half of the processor's, 2 to 8; it was a quarter, 2 to 4). The beat's way round now has room for it (opt 12): with 4, 6 and 8 threads alike it had 7 to 13 ms to spare and the sim took 44 to 46 ms. `MOHO64UI_RENDER_THREADS=<n>` sets another count.
- **Checked.** Each check makes the old way's result too and compares it, bit for bit:
  - `MOHO64UI_CHECK_UNIT_LIST=1`: after the workers, every unit is listed by `ListUnit` as before; for each unit a worker listed, what `ListUnit` added and called is compared with the chunk's, and `ListUnit` notes when it did for such a unit anything only it does. Then the frame's lists are cut back, the chunks are taken as an unchecked frame takes them (`Take`), and the frame's lists are compared with `ListUnit`'s, whole (`TakeAgain`). Also: each look worked out on a worker, again on the frame's thread; the wear laid on by the workers, against the old loop; the side passes' units, against `findSideUnits`.
  - `MOHO64UI_CHECK_DEEP_KINDS=1`, `MOHO64UI_CHECK_BLEND=1`, `MOHO64UI_CHECK_EFFECT_UNITS=1`, `MOHO64UI_CHECK_DUST_SWEEP=1`: each kind, blended unit, bone, looked-up unit and frame's let-go units found the old way too.
  - Counts: below, with opt 12's.
- **What didn't pay, or wasn't done:**
  - The effects' unit search through the ids gave only 0.5 ms of the 4.5: a battle of 50,000 units has about 15,000 emitters on units, and each costs a few places of memory (the effect, its unit, its bones, its emitter). The emitter found once gave about as much again. Placing the effects on the workers is the next step there.
  - The deep tracks by kind gave 10.0 â†’ 8.1 ms on their thread, less than hoped: the rest is the lists by unit (four lookups a unit).
  - 8 pool threads before change 6: no faster (the deep tracks' pass was what the frame waited for).
  - Not done: the chunks' models copied into the frame's list on the workers (1.6 ms a frame on the frame's thread; the list's new places would be filled twice), the wear's per-beat watch loop (1.8 ms a frame), the effects on the workers (3.8), the ray-tracing scene (1.7).
- `bench/run-check-game.ps1` and `bench/check_cover.lua` (new): the check modes on an ordinary game of two AIs watched for four minutes, the view switched between the armies (the fog of war), units selected, the camera moved; `MOHO64UI_WORKERS_FROM=1` makes the workers' paths run from one unit. The stress battle has four kinds of unit, no fog, no buildings and no selection.

### Opt 12: the interface's sync after a beat, on the simulation's workers (2026-11-30, build ui-21)

`ui/user/user_units.cpp` only: the interface's copy of the units. It reads the simulation and changes nothing in it.

- **Found** (`MOHO64UI_SYNC_PROFILE=1`, `MOHO64UI_BEAT_CYCLE=1`, 50,000 units): the sync took 13.6 ms of each beat on the interface's thread: the views 3.2 (on the workers since opt 8), the store 8.3, the gone units 1.0, the copies 1.1. The beat's way round was 100 to 102 ms: no room.
- **Changes** (`RefreshUserUnits`, `RefreshUnitCopies`; from 4,096 units, with a pool):
  - **The store's walk on the simulation's workers** (idle between beats). Each view's unit is found by walking the ids of the last refresh's units (`UnitStore::order`, `orderIds`), on the workers, nothing changed yet; views not in the ids' order: the walk as before. Then each unit found that is still the same kind is given its view on the workers (the walk's own comparisons and swap). On the interface's thread, in the views' order: the units no view named are marked gone, new units and ids gone to another unit are handled by the walk's own lines (`byWalk`: they make script tables), and the two lists (a new creator; attached since this beat) are filled.
  - **The gone units let go of by their ids**, not by going through the whole store.
  - **The units' recon bits copied on the workers**, and which units' state is to be copied found there; the copies themselves (they ask the scripts' state) after, in the same order.
- **Checked** (`MOHO64UI_CHECK_REFRESH=1`): the store before and the beat's views are kept; after the refresh every unit's view (every field), its place, its flags and the two lists are compared with what the walk's rules give; no gone unit is left; each unit's recon bits and whether it is copied are found again as the loop finds them.
- **Measured** (50,000 units): the sync 13.6 â†’ **5.1 ms a beat** (store 8.3 â†’ 1.2, gone 1.0 â†’ 0.0, copies 1.1 â†’ 0.6). The host's frame 8.7 â†’ 3.6 ms a frame.

**Opts 11 and 12 together** (this PC: Ryzen 7 7700X, RTX 3080; `bench/run-fps.ps1`, 50,000 units, full screen 2560x1440, the game's speed by the wall clock):

- **The PC quiet** (before 15:00; close / far view):

| Build | Renderer threads | FPS, close / far | Game speed |
|---|---|---|---|
| ui-19 (`4983f714`) | 4 | 18.1 / 18.2 | 0.99 / 1.00 |
| ui-20 (`46de1a19`): changes 1 to 5 of opt 11 | 4 | 23.8 / 23.4 | 1.00 / 1.00 |
| `cfe94d3b`: opts 11 and 12 whole, 6 threads | 6 | 26.1 / 26.5, and 26.6 / 26.3 with the overlay on | 1.00 / 0.99, 1.00 / 1.00 |
| the same, one run between those two | 6 | 21.5 / 20.6 | 1.00 / 1.00 |
| the same, `MOHO64UI_RENDER_THREADS=4` | 4 | 24.5 / 24.4 | 1.00 / 1.00 |
| the same, `MOHO64UI_RENDER_THREADS=8`: **ui-21's code and count** | 8 | **28.1 / 27.7** | 1.00 / 1.00 |

- **ui-21 itself (`cf02b0bb`) was measured only with other programs running** (after 15:00). It is `cfe94d3b` with the pool's 8 threads built in and the check's last part (`TakeAgain`), so the 28.1 / 27.7 above is its code, not its program.
  - From 14:59 to 15:27 an Ollama model held 6.3 GB of the card's 10 GB (8.0 GB in use with no game running; 1.7 GB after it was let go).
  - From 15:17 the launcher's window was open. With no game running, its two WebView2 processes took one to two of the processor's 16 threads and 14% of the card's 3D time (the whole PC: 12â€“20% of the processor, 14â€“38% of the card). Its page has endless animations (`launcher/ui/styles.css`), drawn at the screen's 540 Hz.

| What ran (all `cf02b0bb`) | Beside it | FPS, close / far | Game speed |
|---|---|---|---|
| ui-21 as built (8 threads), three runs | the model; the launcher too for the last two | 21.7 / 21.3, 23.7 / 19.6, 21.1 / 20.6 | 1.00 / 0.98, 1.00 / 0.95, 0.99 / 1.00 |
| ui-21 as built | the launcher | 22.7 / 21.9 | 0.92 / 0.98 |
| `MOHO64UI_RENDER_THREADS=4` | the launcher | 20.5 / 18.1 | 0.90 / 0.88 |
| every change of opts 11 and 12 switched off, 4 threads (ui-19's way) | the launcher | 13.3 / 11.0 | 0.85 / 0.80 |

- So, on this PC: the changes give about half as many frames again in either state (18 â†’ 28 quiet, 12 â†’ 22 beside the launcher). 8 threads beat 4 in both, and for the game's speed too: a shorter frame lets the beat's step come sooner (the beat waited 12â€“13 ms for the host's step with 8 threads, 25â€“26 with 4).
  - **Not proven:** that the launcher's window is what took the frames in the last three rows. It was the only thing seen using the processor and the card, and ui-19's way fell with it from 18 to 11â€“13 FPS; no run was made with it closed again (it's the, and wasn't touched). The one slow run of the quiet table (21.5 / 20.6) has no cause found.
  - G3's 30 FPS at 50,000 units is **not met**: 28 at best.
- **A frame's parts** (`cfe94d3b`, 6 threads, the PC quiet, `-Overlay` with `MOHO64UI_RENDER_SIDEPARTS=1`, 917 frames averaged; before â†’ after, ms a frame on the frame's thread):
  - The unit listing with its waits: 18.7 â†’ **9.1** (on the workers 5.3, the chunks taken 1.8, the wear laid on 1.0, the side passes' units found 0.5, waited for 0.35).
  - The side passes on their own threads: deep tracks 10.8 â†’ 9.3, dust and wear's looks 12.7 â†’ 6.0 (the looks are the listing's now).
  - The beat's events and effects: 5.7 â†’ 5.6. The wear's watch: 4.1 â†’ 4.4. The frame blended: 1.6 â†’ 1.2. The dust's `Prepare`: 1.7 â†’ 0.02. Bones 2.1, the ray-tracing scene 2.0.
  - The host's frame: 8.7 â†’ 3.7. The picture prepared 20.6 and drawn 6.5; the card 14.1 ms a frame.
  - 8 threads weren't broken into parts.
- **The beat's way round** (`MOHO64UI_BEAT_CYCLE=1`, the PC quiet, 4, 6 and 8 threads alike): 70.6â€“73.2 ms on its thread (the sim 44.0â€“45.9, the picture's copy 23.3â€“24.2, the sounds 3.2), 10â€“13.6 waiting for the host's step, 5.7â€“6.1 finished (the sync), **7â€“13.5 ms to spare** in each 100. ui-19 had none (100â€“102 ms at the start of this work, 109â€“116 when opt 10 was measured). Beside the launcher the sim took 49â€“52 ms and nothing was spare.
- **The checks' counts** (ui-21 `cf02b0bb`, every check mode on in one run, 0 different in all):
  - The stress battle at 50,000 units (window 1600x900, 2,100 frames):
    - `MOHO64UI_CHECK_UNIT_LIST`: 88,649,924 units listed on the workers (88,649,924 models, 46,176,337 symbols, 77,738 bars and pause marks, 88,649,924 picks, 3,142 calls, 88,649,924 outline marks, 88,649,924 wear places); 15,213 units left to the frame's thread. 2,100 frames' lists taken again as an unchecked frame takes them. 88,661,938 wear looks. The wear laid on in 2,099 frames. The side passes' units in 2,099 frames.
    - `MOHO64UI_CHECK_DEEP_KINDS`: 88,000,000 kinds (4 kept). `MOHO64UI_CHECK_EFFECT_UNITS`: 56,000,000 lookups. `MOHO64UI_CHECK_BLEND`: 2,000 frames, 83,620,160 units, and 223,646,848 bones in 1,800 frames. `MOHO64UI_CHECK_DUST_SWEEP`: 2,000 frames, 474 units let go.
    - `MOHO64UI_CHECK_REFRESH`: 1,700 refreshes, 79,566,035 units' views, places and flags; no gone unit left; 79,566,035 units' recon bits.
  - An ordinary watched game (`bench/run-check-game.ps1`: two M28 AIs, 256 s, 30 rounds of the view switched and units selected, about 100 units, workers from 1 unit; 29,000 frames):
    - 883,414 units listed on the workers (534,474 models, 164,436 symbols, 154,366 bars and pause marks, 531,657 picks, 270,079 calls, 454,452 outline marks); 128,533 left to the frame's thread. 29,000 frames' lists taken again. 643,476 wear looks.
    - 1,011,850 blended units; 5,000,000 effect lookups; 29,000 frames of the dust's units (203 let go); 2,400 refreshes of 91,944 units (one with a new creator).
  - The stress battle has four kinds of unit, no fog, no buildings and no selection; the watched game has those with about 100 units. **No check ran on a real game of thousands of mixed units.**
- **Tests** (ui-21 `cf02b0bb`): `tools/ui_tests.ps1` 308 checks, 0 failed (219, 11, 33, 29, 16), and again with 4 sim threads, the workers from 1 unit and the refresh check on (0 different in 3,300 refreshes). `tools/net_tests.ps1 -Replay`: host 36 ok, joiner 23 ok, equal over 1,077 beats; the replay equal over 1,124. `tools/save_test.ps1`: 6, 6 and 7 ok, both continued games equal over 302 beats. `bench/run-gate.ps1`: SAME over 4,003 lines as ui-14's run (the headless program isn't rebuilt: nothing it's made of changed).


### Switches added with opts 11 and 12 (environment variables, all off by default)

- **Checks** (each makes the old way's result too and counts differences in the log): `MOHO64UI_CHECK_UNIT_LIST`, `MOHO64UI_CHECK_DEEP_KINDS`, `MOHO64UI_CHECK_BLEND`, `MOHO64UI_CHECK_EFFECT_UNITS`, `MOHO64UI_CHECK_DUST_SWEEP`, `MOHO64UI_CHECK_REFRESH`.
  - `MOHO64UI_WORKERS_FROM=<units>`: the workers' paths (the side passes, the listing, the blend, the store) from that many units, so the checks run on a small game.
- **Ways out and comparisons** (each puts one change back as it was): `MOHO64UI_NO_LIST_WORKERS`, `MOHO64UI_NO_WEAR_WORKERS`, `MOHO64UI_NO_FIND_WORKERS`, `MOHO64UI_NO_EARLY_SIDE_PASSES`, `MOHO64UI_NO_DEEP_KINDS`, `MOHO64UI_NO_BLEND_WORKERS`, `MOHO64UI_NO_EFFECT_IDS`, `MOHO64UI_NO_DUST_LISTS`, `MOHO64UI_NO_REFRESH_WORKERS`.
- **Measuring only:**
  - `MOHO64UI_RENDER_SIDEPARTS=1`, with `MOHO64UI_RENDER_PARTS`: the side passes' own time on their threads ("(side thread) ...", so a sum of the parts counts them twice), and the listing, `FrameAt`, the effects' update and the dust's `Prepare` in their parts.
  - `MOHO64UI_LIST_STATS=1`: every 120 frames, how many units the workers listed and how many were left to the frame's thread.
  - `MOHO64UI_RENDER_THREADS=<n>`: the renderer's pool with that many threads (2 to 16).

### Instrumentation added with opt 7 (measuring only, off by default)

- `MOHO64UI_RENDER_PARTS=1`: the renderer's named processor parts, per frame, in the log once a second (`ui/app/game_session.cpp`, top 30). New parts in `World::AddFrame` and `WorldPicture` split the old "units listed".
- `MOHO64UI_RENDER_UNITPARTS=1`, with the above: the unit loop in 25 parts. Its timers cost about 1.3 ms a part at 50,000 units.
- `MOHO64UI_NO_SIDE_PASSES`, `MOHO64UI_CHECK_SIDE_PASSES`, `MOHO64UI_CHECK_WEAR_GRID`, `MOHO64_LATENCY_STATS`: above.
- With ui-14:
  - `MOHO64UI_RENDER_MEMORY=1`: what the program's committed memory grew by in each of the renderer's parts, once a second (`render/cpu_times.h` `memoryParts`; `Window::ProcessCommitted`).
  - `MOHO64UI_BEAT_PARTS=1`: `SimFrames::Beat` in parts, a mean over 100 beats.
  - `MOHO64_CHECK_POSES` and `MOHO64UI_CHECK_BEAT_WALK`: above.

## Candidate list, from the layer zones at 50,000 units in parallel order

| Serial item | ms per tick | Notes |
|---|---|---|
| Weapons W2 | ~0.13 after opt 5 | Done |
| Recon main loop | ~1.2 | The threat map's hash lookup and entry write per visible blip. Could cache each blip's entry. |
| Lua threads stage | ~2.4 | One Lua state, hard to parallelize |
| Recon, serial part | ~2.1 | Blips and intel changes in (army, serial) order. S1 has fog off. Why so much? |
| Commands stage | ~1.6 | Tasks call Lua at every turn |
| Navigators, serial part | ~1.6 | Snapshot, commit, path budget |
| AdvanceCoords, serial part | ~1.1 | Placing moved entities |
| Entity pass: deferred script calls | 0.61 | Lua in key order |
| Entity pass: SumUnitEconomy | 0.51 | Float sums in creation order. Skipping zero adders would need a signed-zero proof. |
| Entity pass: pre-pass shells | 0.32 | Mostly Lua |

### Game fix 18: the original game's own scripts, without FAF's (2026-11-30, build ui-25)

Requested: the game run on the original game's own scripts from each player's install, with our own layer on top. FAF's game scripts carry no licence; the original scripts are part of the game each player owns.

- `src/sim/sim.cpp`: `CreatePrefetchSet` in the simulation's state (the original `simInit.lua` 232 makes one; FAF's no longer does); `FixesHookFolder(vfs)` takes `data/fixes-stock` when the game's files hold no `/lua/version.lua` (FAF's own file), else `data/fixes` as before; the fireball aliases (they name an emitter file of FAF's) only with FAF's files.
- `ui/app/main.cpp`: our interface hooks from `/moho64ui/stock/hook` for the original's files, `/moho64ui/hook` for FAF's. `ui/user/identity.cpp`: the same fixes folder in a game's identity.
- New, ours: `data/fixes-stock/hook/lua` (`system/trashbag.lua`: a trash bag's order; `aibrain.lua`: the Reforged AI's seat, an AI for a player who leaves, a log line at each army's end; `simInit.lua`: the launcher's unit restrictions as category arithmetic, tier 1 too) and `ui/data/stock/hook/lua` (21 of our 24 interface hooks, so far changed where a first run stopped: the key mapper, the game screen's start-up wrap, the menu's sizes, the lobby's AI list; the camera spots left out).
- With FAF's files nothing changes: `ui_tests.ps1` game.lua 219 ok, dock.lua 33 ok; `online_test.ps1 -Direct` equal over 446 beats.
- With the original's files (a scratch init file mounting only the Steam install's archives, a scratch profile, no window): the menu and a game come up with no script error; a skirmish plays in the multi-core order. Not done yet: the options dialog, the online start and the rest of the interface checked on these scripts; the launcher's side.

### Game fix 19: the Reforged AI (2026-11-30, build ui-25)

Requested: an AI of our own, the Reforged AI. `ui/data/reforged/ai.lua`, ours from nothing (about 780 lines): it asks only the engine, so it plays on either kind of scripts; arrays and sorted lists only, no clock, so every player's game and every replay takes the same steps.

- Every two seconds: a census; one job for each idle engineer and the commander (power, the nearest free mass point, factories, defences, helping); a unit for each idle factory (engineers, then tanks, artillery and anti-air, or fighters and bombers, the best tier it can build); upgrades of extractors and factories; waves that leave home when big enough and go from the nearest enemy building to the next; everyone at home called to enemies near the base.
- Its seats: the lobby key `reforged`. FAF's scripts: `data/fixes/hook/lua/aibrains/index.lua` and `ui/data/reforged/brain_faf.lua`; the game's lobby lists it first ("AI: Reforged"). The original's scripts: `data/fixes-stock/hook/lua/aibrain.lua`.
- Games (SCMP_009, seed 4242, no window, against the Rush AI): on the original's scripts it won at 19:11 (211 land units at 18:59, 20 waves sent); on FAF's scripts no error of its own, 160 land units at 18:02, the game still on at 19:00.
- Version 1 has no navy, transports, scouting, reclaim, shields, missiles or experimentals yet.

### Game fix 20: a player who quits an online game stopped it for everyone (2026-11-30, build ui-26)

Reported after an online game on ui-25: when one player left, the game froze for the other; and at a raised speed (+19) the game seemed not to run as fast as asked.

- **What happened.** Every way out of a live game goes through FAF's `SafeQuit` (or the menu's End Game), which calls `SessionEndGame()`. That is an order in the command stream (EndGame: one more beat, then the simulation stands), and in a network game every player's simulation takes every order. So one player quitting ended the simulation for all: the friend's replays in the vault show it (game 1: 3,008 beats in the stream, the game's tick stopped at 2,879, the tick the user left; game 2: 29,613 beats, the tick stopped at 3,892: 103 s of empty beats). Our earlier leave test closed the program without `SafeQuit` and missed it.
- **Reproduced:** `online_test.ps1 -Direct -LeaveAt 300`, the leaver now quitting through `SafeQuit`: the staying game stood at tick 306 for 200 s (167,747 beats in its stream) until the test killed it.
- **The fix:** `SessionEndGame` in a network game makes this player leave the lockstep first (`NetBeatExchange::LeaveGame`: every link closed once its queue is out, every other client ejected here), then gives the order, which now ends only this player's own game (the score screen still gets its last beat). The others lose the link, eject the client at once and play on. Files: `ui/net/beat_exchange_net.{h,cpp}`, `ui/user/user_state.h` (`NetGameLink::Leave`), `ui/app/game_session.{h,cpp}` (`NetLeave`), `ui/user/user_units.cpp` (`RequestSessionEnd`).
- **Speed.** A game log: +19 asked, 60 s of game time in 15 s of the clock: four times normal speed (in the second game about two times); 9,668 of 20,030 frames "showed the world standing still (the next beat not there yet)". Between two PCs through the relay each beat waits for the other's, five beats ahead, which is what holds it. Asked speeds beyond that only matter once a player is alone: then the game raced as fast as the PC went. A network game's speed asked for now stops at **+10** (`ui/user/session_bindings.cpp` `SetGameSpeedTo`, `ui/user/keymap.cpp`); a game on one PC keeps FAF's +50. Going faster between two PCs would need the orders' delay to grow with the speed: not done.
- **Checked:** the same test now: the leaver "leaves the game: 1 link(s) closed", the other ejects it at beat 305, "the Adaptive AI takes over army 3", plays on to tick 1,000 and beyond, longest frame 16 ms; with `-Speed 24 -LeaveAt 900`: "adjusting game speed to +10", ejected at 908, on to 1,601. `ui_tests.ps1` game.lua 219 ok, endgame_menu.lua 17 ok (one PC: End Game as before); `online_test.ps1 -Direct` equal over 443 beats.
- Tests: `tools/online_test.ps1 -Speed N`; `ui/tests/online_direct.lua` leaves through `SafeQuit` and notes its longest frame.

### The Reforged AI in five levels (2026-11-30, build ui-27)

Requested: the Reforged AI in levels: Novice, Apprentice, Intermediate, Advanced and Extreme.

- `ui/data/reforged/ai.lua` (version 2): one AI, five levels by the lobby key: `reforged_novice`, `reforged_apprentice`, `reforged` (Intermediate, as before), `reforged_advanced`, `reforged_extreme`. A level sets how often it thinks (every 6 s down to 0.8 s), its engineers and factories per income, how far it techs (Novice tech 1 only, Apprentice tech 2) and expands, its first attack's time and wave sizes, and from Advanced on: scouting, shields, up to four experimentals at once, bomber raids on the least defended economy, the commander stepping out of a losing fight, and all waves going for the enemy commander once what is in the field is twice the enemy's known army.
- Fair play: every level knows only what its army has seen (the engine's `GetUnitsAroundPoint` gives a brain the enemy units it has intel of). **Extreme** plays as Advanced with a quarter more income (`GiveResource` each step), as the original game's own AIx do; said so in the file and the launcher's patch note.
- Fixes found by the ladder, for every level: a unit can't path to a building's middle (it fills its footprint), so every reachability test of a building failed and targets fell back to the enemy's start (`Reach`: beside it); the home defence re-ordered every unit at home every step to whichever enemy came first, so they turned instead of fighting (now the nearest, given again only when it changes or every ten seconds); a wave at its target was re-ordered every step (now left alone ten seconds); land factories before the air; a factory goes up a tier only with three standing.
- Keys: `data/fixes/hook/lua/aibrains/index.lua` (FAF's scripts), `data/fixes-stock/hook/lua/aibrain.lua` (the original's: any key beginning with "reforged"); the game lobby's lists (`ui/data/hook` and `ui/data/stock/hook`, `aitypes.lua`); the launcher (`launcher/ui/data.js`, `since: 27`). `data/fixes/hook/lua/aibrain.lua`: a log line at each army's defeat or victory (the ladder reads it).
- The ladder (headless AI-against-AI games, Seton's Clutch, starts 1 and 2, FAF's scripts, up to 50 game minutes; scratchpad `ladder.ps1`), final code: Apprentice beat Novice 4 of 4 (both sides, two seeds); Intermediate beat Apprentice 4 of 4; Advanced beat Intermediate 3 of 4 (with the earlier home-defence fix, 2 of 2 on seed 777; 1 of 2 on seed 4242); Extreme beat Advanced 3 of 4. Against FAF's Adaptive AI (seed 777): Extreme won from start 1; Intermediate won from start 1; **Advanced lost from both starts**. On the original game's scripts: Extreme beat Novice. No AI script error in any game.

- By request, Extreme is left out of the lobbies' lists (`ui/data/hook` and `ui/data/stock/hook`, `aitypes.lua`) and the launcher's; its level stays in `ai.lua` and its key in `index.lua`, offered nowhere. ui-27 restaged so, then promoted and published.

### The Reforged AI left out for now (2026-12-01, build ui-28)

After M28 beat Reforged Advanced 3 of 3 and Extreme 2 of 2 on the ladder, the Reforged AI was taken out for the time being in favour of M28 and the classic AIs. The game lobbies' lists (`ui/data/hook/lua/ui/lobby/aitypes.lua`, `ui/data/stock/hook/lua/ui/lobby/aitypes.lua`) no longer offer it; the launcher's list neither (launcher 0.8.0, which also gives a saved Skirmish slot that names an AI it no longer offers the default AI). Its code stays (`ui/data/reforged/`), and its keys still start it (`data/fixes/hook/lua/aibrains/index.lua`, `data/fixes-stock/hook/lua/aibrain.lua`), so it can come back with a list entry. On FAF's scripts the AI that takes over a player who leaves is FAF's Adaptive AI, as before.

### Game fix 21: Reforged on the original game's own scripts only (2026-12-01, build ui-29)

Requested: M28 and everything related to it removed from the launcher, as any FAF scripts were, with only the Reforged AI and the classic AIs offered. From ui-29 a build holds nothing of FAF's and nothing of M28's, and the game runs on the scripts of the player's own install, with our layer on top (game fix 18's stock layer, `data/fixes-stock` and `ui/data/stock/hook`).

- `play/init_play.lua`: mounts the game's own `gamedata\*.scd` (the wildcard: `src/script/mount.cpp`), movies, sounds, maps and fonts, then the player's Documents maps and mods; `hook = { '/schook' }`. No FAF folder.
- `src/ui/app/main.cpp`: upstream's mount of the M28 variant and `--m28` taken out, and `ui/data/stock/hook/lua/mods.lua`'s swap of M28 for the variant (our mod fixes stay); `ui/tests/m28_variant.lua` moved to the archive. The program's own folder is found by `ui/data/hook` or `ui/data/stock/hook`, so a build without the FAF layer (`ui/data/hook`) still finds `/moho64ui`.
- `tools/release.ps1`: a build copies `data/fixes-stock`, `ui/data` without `hook`, and the mods but `m28*`. `data/fixes`, `data/ai` and `ui/data/hook` (the layer for FAF's scripts) stay in the source, out of every build. M28 moved to `archive/m28-variant` (its licence with it).
- `data/fixes-stock/hook/lua/SimCallbacks.lua`: area reclaim on the original's scripts (our FAF-layer version, with what the original lacks: the units the sender may command, `OkayToMessWithArmy`, and `GetArmy()` for FAF's `Army` field).
- `ui/data/stock/hook/lua/ui/lobby/aitypes.lua`: the Reforged AI back in the list, Novice to Advanced (Extreme in the code, offered nowhere), before the game's own AIs.
- Tests here (the test build's profile, 2026-12-01): the ui tests on the original scripts, game.lua 213 ok / 5 failed, each a FAF-only feature or test helper (FAF's `CheatSpawnUnit`, attack-move, reclaim labels); an online battle through our relay from the launcher's lobby start, both games equal over 444 beats; a player who quits mid-game: the other's game runs on, the Reforged AI takes the army (army 3), to beat 1000.
- 50,000 units on the original scripts, measured here (this PC, 1600x900 window, ui-29's program, the 50k scenario at normal speed): 23.2 / 21.6 FPS close / far, real time, peak 4.31 GB; on FAF's scripts the same run was 29.1 / 27.4 FPS, 3.80 GB.
- Lost with FAF's code: attack-move, reclaim labels, FAF's balance changes and fixes, FAF's 19 colours (the original has 10; launcher 0.9.0 and server 0.3.1 hand out 10), the Share option. Replays and saves made on FAF's scripts (ui-28 and before) do not play on ui-29: their game code differs.


### Game fix 22: our own attack-move, reclaim labels, colours and share (2026-12-01, build ui-30)

Requested: our own scripts in place of the removed FAF scripts, so that their functions come back. Written anew for Reforged on the original game's own scripts and its hook points (its ability order mode and `UserVerifyScript`, its sim callbacks, its Sync, its lobby options, its `TransferUnitsOwnership`), without FAF's code: nothing of FAF's is in them. (FAF's colour file showed its first lines once in a search, by mistake; our ten colours were picked on their own, and none of them is one of its values.)

- **Attack-move button.** `ui/data/reforged/attackmove.lua` (the order mode, the game's own RULEUCC_Script kind, with this file as its `UserVerifyScript`: the click becomes our sim callback, no script order is sent), `ui/data/stock/hook/lua/ui/game/orders.lua` (the button: the game's Move button with our mark, `ui/data/reforged/textures/attack_move_mark.png`, drawn by a script of ours; in a free slot of the panel's second half, for a selection that can move and attack, out when the game's own buttons, ability and drone buttons need the room), `data/fixes-stock/hook/lua/SimCallbacks.lua` (`ReforgedAttackMove`: an aggressive move for the sender's mobile units, cleared first without Shift), the key action `reforged_attack_move` (no key at first) and its tooltip. Alt and a right click was already the engine's (ui/maui/worldview.cpp).
- **Reclaim labels.** `data/fixes-stock/hook/lua/sim/Prop.lua` (Prop as a class made from the game's, so Wreckage, Tree and TreeGroup have it: the game's Class gives a derived class its base's definition, not fields put in the base later; each beat's `Sync.ReforgedReclaim` tells of the props whose mass changed: made, damaged, gone), `data/fixes-stock/hook/lua/sim/Unit.lua` (a prop partly reclaimed tells of what is left when its reclaimer stops), `ui/data/stock/hook/lua/UserSync.lua` and `ui/data/reforged/reclaimlabels.lua` (a grid of the map kept by the beats; while Ctrl and Shift are held, or always after the key action `reforged_reclaim_labels`, the props in view summed by what lies close on the screen, at most 150 labels of 10 mass or more, worked out again ten times a second and following the camera every frame; "Wrecks appear only once seen" kept).
- **Colours 11 to 20.** `ui/data/reforged/colors.lua` (ours) added to both of the game's lists by `ui/data/stock/hook/lua/GameColors.lua`. Engine: `ui/user/session_bindings.cpp` `ArmyColorsForWorld` hands the world's picture each army's colour as the interface's scripts have the list, also with Colour Vision off. Before, the picture read `/lua/gamecolors.lua` as text and kept hex colours only (render/sim_frames.cpp); the original's list names four of its ten, so on its scripts (ui-29) every colour after the first was shifted and 7 to 10 came out grey: the launcher's first player, colour 3, blue, was drawn grey.
- **Share on defeat.** `data/fixes-stock/hook/lua/aibrain.lua` part 3: with the lobby option `ReforgedShare = 'allies'` (the launcher's default; `ui/data/stock/hook/lua/ui/lobby/lobbyOptions.lua` for the game's own lobby) a defeated army's units but its commanders go to a teammate still in the game (a human before an AI, then the most units, then the lower army number) by the game's own `TransferUnitsOwnership`, before the game's rule destroys what is left.
- Tests here (2026-12-01, `build-ui` f757d8cc, the original's scripts, scratch profiles): `tools/reforged_tests.ps1` (`ui/tests/reforged_features.lua`, a scratch copy of the fixes with two test callbacks no build has) 37 ok, 0 failed; `ui_tests.ps1` game.lua 217 ok, 0 failed (its FAF-only checks now check ours, or what the original has); an online battle from the launcher's lobby (`online_test.ps1 -Direct -RunTo 1000`), both games equal over 1141 beats. A picture: `ui/tests/reforged_picture.lua`.
- Not rebuilt: FAF's balance changes and its many other fixes and features (their design is theirs; the original's balance is what Reforged plays).

### Game fix 23: area reclaim on the original's scripts, and a build range ring (2026-12-01, build ui-33)

Reported: the reclaim select and area square did not work (a large highlighted square stayed on the screen and nothing was selected), and the commander's build range was no longer shown.

- **Area reclaim.** Two faults of the move to the original's scripts (ui-29), both in our files:
  - The hunt (`data/fixes-stock/hook/lua/SimCallbacks.lua`) keyed its claims by the prop's `EntityId` field, which FAF's scripts keep and the original's don't: the first claim, `job.claims[nil] = unit`, stopped the callback ("table index is nil", a game log of 14:50). Now `IdOf` asks `GetEntityId()` where the field is missing, and the hunt finds its order in the queue by the id as text on both sides (the original's id is a number).
  - The box (`ui/data/lua/areareclaim.lua`) destroyed its bitmaps in the dragger's `OnDestroy`. The engine's dragger `Destroy` frees the object and runs no script (ui/maui/ui_manager.cpp `l_Dragger_Destroy`); FAF's Dragger class ran `OnDestroy` itself, the original's has none, so the box stayed on the screen for good. Now `Cleanup` runs before `Destroy`, at the release and at a cancel; `OnDestroy` calls the class's own only where there is one.
  - Test `ui/tests/area_reclaim.lua` on the original's scripts (`tools/reforged_tests.ps1 -Test area_reclaim.lua`): 23 ok, 0 failed, a new check that the box is gone from the screen; 18 targets in 20 s, the median step 3.0; its first box now 40 x 40 (within 10 of the start the original's map has a single prop's middle). The friendly-building part is skipped there (the game's own scripts have no `CheatSpawnUnit`).
- **Build range ring**, ours: `ui/data/stock/hook/lua/ui/game/rangeoverlayparams.lua`. The engine draws a unit's "Miscellaneous" overlay at its blueprint's `AI.StagingPlatformScanRadius` for the units in the overlay's categories (ui/user/range_rings.cpp); on the original's scripts that was OVERLAYMISC alone, so no builder had one. The hook adds the walking builders (commanders, sub-commanders, engineers, not flying drones) to the overlay's categories and gives their interface blueprints the radius MaxBuildDistance + their footprint + 1 (the engine's build check, sim/build.cpp `InBuildRange`, for the smallest building): 12 for the UEF commander. The interface's blueprints only: the simulation's are another copy, and it reads that radius of no unit that walks. Test `ui/tests/build_range.lua`: 5 ok, 0 failed (48 blueprints given a radius; the selected commander's ring 12.00 at its feet; gone when unselected).
- Launcher 0.11.1 (`launcher/ui/app.js`): a change on a page no longer scrolls it back to the top; the page and its own lists (the map grid) keep their place, another page starts at its top.

### Game fix 24: the build menu at the start, drones for every faction, the game speed (2026-12-01, build ui-34)

Requested: the commander's build menu shown at the game's start without clicking off and on the commander again; the game speed option back in the lobby; the UEF commander's helper drones as a lobby option for every faction.

- **The build menu at the start.** The original's OnFirstUpdate selects the commander once, 3 s after the first frame; each commander's warp-in keeps it unselectable, busy and its orders blocked for its first 2.1 s of game time, and nothing makes the panels again afterwards (the engine re-sends a selection only on `RequestRefreshUI`). On our engine the two need not keep the original's pace, so the one selection was refused (a test run: never selected) or came before the panels could show what the commander builds (a player's game). `ui/data/stock/hook/lua/ui/game/gamemain.lua` `ReforgedStartSelect`: from 3.2 s, once game tick 25 is past and the interface is shown, and while the player has picked nothing else, the selection is made anew, as a click off and back on would. Test `ui/tests/start_build_menu.lua`: 3 ok, 0 failed (selected anew at tick 50; 9 buildable; the construction tab enabled and open).
- **Engineering drones for every faction**, ours. Lobby option `ReforgedDrones` (`uef`, the original, or `all`; in the launcher and in the game's own lobby, `ui/data/stock/hook/lua/ui/lobby/lobbyOptions.lua`). With `all`, a selection holding a commander of a faction other than the UEF gets a Drone button in the orders panel (`ui/data/stock/hook/lua/ui/game/orders.lua`: the game's Assist picture with the word Drone, before the attack-move button when room is short; tooltip `reforged_drone`). The sim callback `ReforgedDrone` (`data/fixes-stock/hook/lua/SimCallbacks.lua`) pays the UEF commander's own drone upgrade's cost from its blueprint (LeftPod: 120 mass, 2,400 energy, build time 400 at the commander's build rate) by the game's own economy event, as a teleport is paid; the commander goes on working; then the UEF commander's drone (UEA0001) comes out of it, guards (assists) it, and dies with it; two at most. Another faction's drone builds nothing of the UEF's (a build restriction on UEF units): it assists, repairs, reclaims and captures. The UEF commander keeps the game's own upgrades.
- **Game speed.** The engine always read the original's `GameSpeed` option (sim/session.cpp: `fast` +4, `adjustable` lets the speed keys work); the launcher never offered it and sent `normal`, so + and - did nothing in its games (the original's own single-player games are always adjustable). Launcher 0.11.2: the option Game Speed, Adjustable first, then Normal and Fast (+4); online lobbies take it too (the server takes any option).
- Test `ui/tests/drones_speed.lua` (an Aeon player, `ReforgedDrones=all`, `GameSpeed=adjustable`; `tools/reforged_tests.ps1` now takes `-Faction` and `-Options`): 10 ok, 0 failed (the speed 0 to +1 and back by the keys' commands; the button; a drone after 46 s, building 0 kinds, guarding its commander; a second; never a third).
### Game fix 25: live replays, `--replay-live` (2026-12-01, for build ui-35)

Requested: replay search and live replays. Launcher 0.12.0 and server 0.4.0 carry an online game's replay to anyone who watches, a few minutes behind (server `src/live.rs`): each player's launcher sends its game's replay file as it grows, and a watcher's launcher appends what the server hands out to a file in the replays folder. The engine plays that file as it grows:

- `--replay-live` with `--replay <file>` (`ui/app/main.cpp`, `GameSession::SetLiveReplay`). The replay opens as any replay, then runs ahead to 20 beats short of the newest it has (the replay player's own catch-up, `seekTo_`).
- `GameSession::LiveReplayMore` (`ui/app/game_session.cpp`), at the start of every frame's beats: a live replay whose stream has reached the end of what it has looks at its file (twice a second at most, by its size), reads what was added, and adds the **whole** messages to the stream (`WholeMessagesEnd`). A message only partly there waits for its rest: the command stream must never read past what is whole, or it ends the replay with an error. Nothing else changes; the stream reads on from where it stopped.
- The game's own scripts already send each army's result to the launcher (the original's UserSync: `GpgNetSend('GameResult', army, result)`), so ratings needed no change in the game.

### Game fix 26: the real game speed on the score panel's clock (2026-12-01, build ui-35)

Requested: a count of the real game speed beside the speed asked for (at a set speed of +20 the real one is likely lower), as the clock showed before the FAF scripts were removed. Ours, written on the original's score panel (FAF's files not read): `ui/data/stock/hook/lua/ui/game/score.lua`, a hook of the original's `/lua/ui/game/score.lua`.

- **What it shows.** The original's `_OnBeat` and `NoteGameSpeedChanged` write the clock line as before ("12:34 (+20)"); then ours writes it again with the real speed: "12:34 (+20, real +13)".
- **How it's measured.** Game time against the PC's clock (`CurrentTime`) over the last three seconds, on the game's own scale: the engine runs 10^(speed/10) times as fast, so +10 is ten times.
- **Other cases.** With the speed not adjustable, the clock gives the real speed only when the game falls behind ("(real -3)"). Paused, nothing is added. The No Rush countdown is left alone.
- **Tests.**
  - `ui/tests/real_speed.lua` (`tools/reforged_tests.ps1 -Test real_speed.lua -Options GameSpeed=adjustable`): 5 ok, 0 failed. It showed "00:01:06 (+10, real +10)" headless, where the frames' fixed time is the clock, and "(+0, real +0)" back at normal speed.
  - Reforged's other tests on the build: reforged_features 37 ok, drones_speed 10 ok, area_reclaim 23 ok, build_range 5 ok, start_build_menu 3 ok.
  - `tools/live_replay_test.ps1`: 5 ok.

### Game fix 27: the QoL list's in-game parts (2026-12-01, build ui-36)

Requested: the in-game information, the lobby and game rules, and the launcher and online parts of the list not yet built (goals/qol-ideas.md, parts B, C and D). All ours, on the original game's scripts; nothing of FAF's read.

- **Score board** (`ui/data/reforged/hud.lua`): under the original's score panel, a row per army the player may see in full (own and allies'; every army for an observer and in a replay): mass and energy income a second, units, army value (mass built less lost), mass killed. Enemies keep only their score, in the original's panel. From the original's own Sync.Score (`/lua/aibrain.lua` SyncScores; its income stat is per tick, shown times ten).
- **Economy panel** (`hud.lua`): under the economy bar, the focus army's extractors by tier and how many are upgrading, from the simulation every 2 s (`data/fixes-stock/hook/lua/simInit.lua`, Sync.ReforgedEconomy: read only); Upgrade T1 / Upgrade T2 select the idle ones (UISelectionByCategory), order each kind its UpgradesTo, and put the selection back.
- **Stall warning** (`hud.lua`): a sound (the original's UI_Menu_Error_01) and a note when mass or energy is out while more is wanted than comes in; at most every 15 s each. The original's flashing bar stays as it was.
- **Notify** (`data/fixes-stock/hook/lua/sim/Unit.lua`, `hud.lua`): a commander's enhancement start, finish or stop goes in Sync.ReforgedNotify; allies and observers see a note.
- **Map painting** (`ui/data/reforged/paint.lua`, `SimCallbacks.lua` ReforgedPaint, engine `moho64ui_SetPaint` in `ui/maui/worldview.cpp`): Ctrl, Alt and a right drag draws; the stroke goes through the game's orders, so allies see it at the same beat and the replay keeps it; Ctrl, Alt and a right click wipes your own. Drawn by the engine as the scene's lines; a stroke fades after a minute.
- **Hotkey labels** (hook of `orders.lua`): each order button's key from the player's bindings (the original tooltip's keyID).
- **Commander upgrades on one bar** (hook of `construction.lua`): every slot's upgrades on whichever slot tab is chosen.
- **Range rings of any unit under the mouse** (engine, `ui/user/range_rings.cpp`): pass 4 also for a unit that is not the focus army's, and for an observer; console variable `range_RenderHighlightedAll`, on at first.
- **Strategic icon size**: the engine's `ui_StrategicIconScale` in the Interface tab (100 to 200%).
- **Chat** (`ui/data/reforged/chat.lua`, hooks of `taunt.lua` and `gamemain.lua`): /mute, /unmute, /muted, /notify, /report, /ban (the last two through the launcher to the server); 5 lines in 10 s and a taunt in 15 s; a muted player's lines, or lines faster than that, are not shown. The launcher's muted players come with the launch.
- **Decapitation** (`data/fixes-stock/hook/lua/victory.lua`): Victory 'decapitation': a team plays on until every commander on it is dead.
- **Overflow switch** (`simInit.lua`): ReforgedOverflow 'on' shares every army's overflow with allies from the start; 'off' never (the brain's SetResourceSharing held off). A game without the option is as before: replays of older builds unchanged.
- **Reconnect window** (engine: `ui/net/connector_udp.cpp` SetTimeoutMs, `src/sim/session.cpp`, `ui/app/game_session.cpp`): ReforgedReconnect seconds before a quiet link times out (the original's 10 s otherwise).
- **UI mods and muted players from the launcher** (`ui/data/stock/hook/lua/mods.lua`): `/reforgeduimods uid,uid` and `/reforgedmuted name,name` after the engine's `--`.
- **The server's notice in a running game**: GPGNet ReforgedNotice from the launcher, shown by `hud.lua`.
- **Tests.** `ui/tests/reforged_qol.lua` (`tools/reforged_tests.ps1 -Test reforged_qol.lua`): 33 ok; with `-Options 'Victory=decapitation;ReforgedOverflow=off'`: 35 ok. reforged_features 37 ok, real_speed 5 ok.

### Game fix 28: hotbuild keys, keys on the build icons, the mass markers' size (2026-12-02, build ui-37)

Requested: the mass marker and build-icon key items (goals/qol-ideas.md: mass marker size, and keys on the build icons). Ours; FAF's hotbuild not read.

- **Hotbuild** (`ui/data/reforged/hotbuild.lua`; key actions in our hooks of `keymap/keyactions.lua`, `keydescriptions.lua`, `keymapper.lua`): sixteen families (land, air and naval factory, extractor, power and hydrocarbon, storage, fabricator, point defense, anti-air, torpedo, shield, intel, artillery, missiles and missile defense, experimental, and the factories' engineer), each a key action with Alt and a letter at first where that key is free. A press starts placing the family's lowest tier the selection can build (a factory's: queues it, 5 with Shift); again within 2 s, the next. The original's Build Mode (B) is left as it is.
- **Keys on the build icons** (hook of `construction.lua`, `CommonLogic`'s `SetControlToType`): each icon shows its family's key ("A+E") in its top right corner; the Options' Hotkey Labels turns these and the order buttons' off.
- **Mass Marker Size** (engine: `render/world.cpp` deposit icons times `World::depositIconScale`, console variable `ui_DepositIconScale` 1 to 3; Options, Interface tab).
- **Test** (`ui/tests/reforged_qol.lua`, section 9): Alt-E and Alt-F in the key map; Alt-E with the commander places ueb1103; an engineer's power key gives ueb1101, then ueb1102; the extractor's icon shows A+E; Mass Marker Size 200%. 40 ok (42 with decapitation and overflow off).

### Game fix 29: rejoining a battle under way (2026-12-02, build ui-37)

Requested: a way to rejoin games, the approach left to the developers. Picked: a true hot-join (only the player coming back catches up; the others play on, waiting a moment at the hand-over), over everyone's games going back through a save. Step 6 part 3.

- **Lockstep** (`src/sim/lockstep.h/.cpp`): a client that left asks to come back; each other client puts a mark in its own next batch (`Lockstep::RejoinMark`, stream type 40, ours). The first mark merged at beat b lets it back in at b + `RejoinLead()` (3 x input delay + 30): every client's transport is told (`BeatExchange::Readmit`), the mark goes into the merged stream with b added, and at the way back its command sources are given back at its place in the order (stream type 41 `ReforgedRestoreSource`, before its batch). A client that never comes stays out.
- **Simulation** (`src/sim/command_stream.cpp` `RestoreCommandSource`, `Army::headerSources`): the source goes back to the armies its header gave it, and the brain's `OnReforgedRejoin` is called; a replay's client may name the source again. Our `aibrain.lua` hook puts that method on a brain the AI took over: the AI's thread ends, the army is the player's again.
- **Transport** (`ui/net/beat_exchange_net.h/.cpp`): REJOIN (61) over a new connection; BEAT BASE (62) and the sender's acknowledgements and game speed to a client let back in; each client's `joinFrom`, before which none of its beats is waited for. The returning game asks every three seconds until it is based.
- **The returning game** (`ui/app/game_session.cpp` `LaunchRejoin`, `RejoinBeatOrders`, `ActivateRejoin`; menu hook's GPGNet `ReforgedRejoin`): built from the battle's replay header (one client per command source, each army's player by its OwnerID); it plays the replay as it grows (whole beats only) as fast as it goes, finds the others' mark for it, plays up to the beat before the way back, then the lockstep starts there with every client's command source as the last beat left it. In a game under way, GPGNet `ReforgedRejoinPeer` (our `hud.lua`) connects to the player coming back (`NetRejoinPeer`; the old link is voted out first if it has not timed out).
- **Server 0.5.0** (`server/src/lobby.rs` `rejoinable`, `rejoin`; `GET /api/v1/rejoin`, `POST /api/v1/lobbies/{id}/rejoin`; the live replay with `rejoin=1`: all of it, no delay, for a player who was in that battle). `live.rs`: a leaver's game plays on alone a moment after they leave, so their file's last beats are not the battle's: another player's file takes the stream over at once when the leaver's has ended, sent from the start, the stream theirs from the first byte where the two differ (`x-live-sender` names whose it is).
- **Launcher 0.13.0** (`online/src/session.rs` `DirectRole::Rejoin`; `extra.rs` `follow_live_as`, `LiveSender::hurry`): the returning launcher follows the battle's replay (none of it while the stream is still its own old file), starts the game with `ReforgedRejoin`; the others' launchers, told by the server, send their games `ReforgedRejoinPeer` and send their replay every second for three minutes. The Multiplayer page shows "Your battle is still going" with Rejoin (`online_rejoinable`, `online_rejoin`); `sc64-online rejoin2` for the tests.
- **Tests.** `tools/online_test.ps1 -Direct -LeaveAt 150 -Rejoin` (the games at the PC's clock, `MOHO64UI_REAL_TIME`): Bob leaves at tick 150, comes back, his game catches up 282 beats and is back at beat 283; the AI lets go of his army on both games at tick 282; his attack-move at tick 900 is carried out. Host 11 ok, Bob's first game 11 ok, the rejoined game 11 ok; **the rejoined game equals Alice's over all 1,122 beats it ran**, no checksum differs, and Alice's game waited under 2 s at the hand-over. **Alice's replay plays back equal over all 1,272 beats.** Found on the way: the replay stream's last beats were the leaver's own (fixed in the server), the returning game's second set-up call dropped every beat after it (fixed), and a hook that added a field to the game's Class broke the AI brain's file (the game's Class takes no new field: now the taken-over brain itself gets it). Regression: online_test -Direct equal over 438 beats; -LeaveAt 150 as ui-35 (the leaver's own game differs from beat 158, as on ui-35).

### Game fix 30: the Reforged AI's slow parts in C++; the tuning's settings; the AI's Stop (2026-12-02, in the source, in no build yet)

Requested: the AI's slow parts in C++, the rest in Lua. The AI's decisions stay in its Lua; only the loops measured as slow are done in C++, with the same arithmetic in the same order, so that a game plays out the same.

- **Measured first** (this PC, build-ui before the change, `MOHO64_PROFILE=1 MOHO64_PROFILE_LUATOTAL=<file>`, Reforged Advanced against Reforged Advanced, Seton's Clutch, seed 777, 40 minutes, the original scripts): ticks 484.6 s in all, mean 20.2 ms, p95 108, p99 185, max 458 (a tick has 100 ms at normal speed); Lua 81.5% of the tick time, the AI's threads 378 s. By function (of 376 s sampled): ai.lua's TryReclaim with PropMass 231 s (every prop near an idle engineer, up to three overlapping squares of up to 320, weighed in Lua), threat.lua's Sum and Along 55 s.
- **`src/sim/reforged_ai.cpp`** (ours; registered in `sim.cpp` with the engine's script fixes, beside `Remastered`): the global `ReforgedFast` with `Props(x0, z0, x1, z1, minMass[, homeX, homeZ, enemies])` (the props GetReclaimablesInRect gives, in its order, not being destroyed, of PropMass at least minMass, as a flat list prop, mass, x, z and its length; with the enemies' starts, less those nearer an enemy than 0.8 of their distance from home), `ThreatSum(T, layers, x, z, r)` and `ThreatAlong(T, layers, x0, z0, x1, z1, r)` (threat.lua's float arithmetic step by step). `ui/data/reforged/ai.lua` (TryReclaim and its cluster) and `threat.lua` (Sum, Along) use them when the table is there (`st.fast`, `T.fast`) and keep their Lua otherwise; the AI's start line says which.
- **Results, the same game:** ticks 283.7 s in all (-41%), mean 11.8 ms, p95 48.7, p99 75.9, max 284; Lua 69.5%, the AI's threads 180 s. **The game is the same:** all 785 AI log lines of the 40-minute game equal those of the all-Lua run; against the Rush AI (seed 777) the 143 lines equal with the C++ and with it switched off (a test's `ReforgedFast = nil`), both won at tick 9020. The enemy-side filter, added after: equal again; the whole within noise (286.3 s).
- **The tuning's settings** (run `core-20261201`, `tools/ai_tune.py`; held out on seeds 1 to 3 from both starts: 29.05 to the defaults' 25.89, 4 of 6 better, no win against M28) put into Advanced and Extreme (`Tuned` in ai.lua): landPerMass 7.13, mexEdge 0.94, upgradeSeconds 38, fieldMassPerEngineer 78, steep 3.06, risk 0.307, travel 417. Its airCap 0 is left out: on the original scripts Advanced without an air factory did not beat the Rush AI in 40 minutes; with one it won at 14:44 (the old values 15:45), Extreme at 19:58.
- **`Stop(brain)`** in ai.lua: ends the AI's step loop and the core's command loop (`st.stopped`, `st.cmdThread`) when a player who left takes their army back (aibrain.lua's LetGo calls it). `tools/online_test.ps1 -Direct -LeaveAt 150 -Rejoin`: 11 ok on every game, the rejoined game equal to the host's over 1,122 beats.
- Snapshot: `archive/ai-snapshots/ai_v4_tuned_cpp_2026-12-02/`.

### Game fix 31: orders for a factory's queued units (2026-12-03, build ui-38)

Requested: a factory's queued item can be selected and given orders of its own, different from the factory's; a queued item given none follows the factory's orders. Our own scripts, on the original game's (stock) hooks; no engine change.

- **The interface** (`ui/data/reforged/queueorders.lua`; the hook `ui/data/stock/hook/lua/ui/game/construction.lua` wraps the panel's `OnClickHandler`): with one factory selected, Alt and a left click on an item of its build queue chooses that item (all of its count). The game goes into an order mode of the abilities' kind (RULEUCC_Script, as the attack-move button), so a click is not the factory's order: a left click on the ground sends that item's units there (Ctrl: an attack-move), Shift adds more points and keeps the mode until it is let go. A click without Alt does what the game's does (left adds, right takes away).
- **The simulation** (`data/fixes-stock/hook/lua/SimCallbacks.lua`, `ReforgedQueueOrders`): the factory's units are numbered as it begins them (its focus unit watched every tick from the first such order); the item's units (its count, after the units ahead of it in the queue, the one under way the first) are given the item's orders in place of the factory's once finished and rolled out. A unit of another blueprint at that number (the queue changed meanwhile) keeps the factory's orders. Deterministic: only the order's data and the simulation's state decide.
- **Tests:** `tools/reforged_tests.ps1 -Test reforged_queueorders.lua -Frames 12000` (new, `ui/tests/reforged_queueorders.lua`): a factory with a move rally at A, two tanks then two light bots queued, the bots' item given B: the tanks 0 and 3 from A, the bots 1 and 2 from B; 10 ok, 0 failed. `reforged_features` 37 ok, `reforged_qol` 40 ok.
- Staged as **ui-38** (exe `7f0468dd`, which is game fix 30's engine) with the Reforged AI of ui-35 (v3), as ui-37 was.

### Game fix 32: one more of a queued item, as an entry of its own (2026-12-03, build ui-39)

Requested: Alt and a right click on a queued item adds one more of it to the queue as an entry of its own (for example engineer, tank, engineer), not a higher count, so that each engineer built can be given different orders; Alt and a left click gives an item its orders.

- **The engine** (`ui/user/user_units.cpp`, `GetQueueOrders(unit)`, reads only): a factory's build queue as its orders one by one ({order = command id, id = blueprint, count}). The panel's own list (`SetCurrentFactoryForQueueDisplay`) merges orders of the same unit that follow one another, as the original does. The simulation keeps each order apart already (each `IssueBuildFactory` is its own command).
- **The interface** (`ui/data/reforged/queueorders.lua` `Append` and `Entries`; the construction hook): Alt and a right click on a queue entry issues one more of it at the queue's end and marks its new order (by command id) to be shown apart. While a single selected factory has such a mark, the panel shows its queue by orders (merged as before except at the marks); each entry keeps the engine's place for the game's own clicks and its own offset for Alt and a left click (game fix 31). Marks go when their orders are done or gone. The original's display is untouched otherwise.
- **Tests:**
  - `ui/tests/reforged_queueorders_split.lua` (an engineer and a tank queued; Alt and a right click on the engineer twice gives engineer, tank, engineer, engineer, four entries; Alt and a left click on the third and fourth sends them to B and C): 12 ok, 0 failed (the first engineer and the tank at the rally, the others 1 from B and 0 from C);
  - `reforged_queueorders_click` 11 ok, `reforged_features` 37 ok, `reforged_qol` 40 ok.
- Staged as ui-39 (exe `bab6a206`) with ui-35's AI (v3), and **promoted to the playable build** by request (straight to the playable build after this fix); `play-previous` holds ui-35.

### Game fix 33: the UEF factories' pause while they upgrade (2026-12-04, in the source, in no build yet)

- **What was wrong:** the original game's UEF T2 and T3 air factories and T1 to T3 naval factories (`ueb0202`, `ueb0302`, `ueb0103`, `ueb0203`, `ueb0303`) stop their arm sliders in StopArmsMoving without asking whether the sliders exist. StartArmsMoving makes them, and OnStartBuild runs it for every order except an upgrade, so a factory paused while it upgrades, or before it has built anything, stopped its pause handler half way with "attempt to call method `SetGoal' (a nil value)". It was logged in 12 ladder games, raised by our AI pausing upgrading factories when power runs short. The T1 air factory's own script already checks (`if not self.ArmSlider then return end`).
- **The fix** (`data/fixes-stock/hook/units/<id>/<id>_script.lua`, the original game's scripts only): each of the five classes is remade from the original with a StopArmsMoving that runs the parent's, then sets the goal only of the sliders that exist. A slider found destroyed is forgotten, so StartArmsMoving makes a new one, and is logged once a game (not seen so far). Nothing of the simulation changes except the animation's sliders.
- **Checked:** Advanced against Rush on SCMP_007, seed 777, to 18:00 (`taskT-007-777`). Before the fix there were 3 errors (`r14map-def-SCMP_007-777`); with it there are none, and every WATCH and SPY line matches the earlier game's (978 of 978). The FAF script set (data/fixes) is not changed: its own `ueb0302` shows the same error in ladder games, but FAF's files are not read.

### The release engine (2026-12-05, build ui-41)

- Approved: a separate release build, the earlier one removed. `ui/build_ui.py --no-debug --define REFORGED_RELEASE --out build-release` builds the program players get. With `REFORGED_RELEASE`, it leaves out the option and mounting for another script set's own unit remasters (`--remasters-faf`), the test mod's folder in the game's identity (`/mods/m28-variant/`), and the other script set's name in the log.
- Two comments inside the embedded render scripts and one shader comment were reworded, in every build.
- The test program in `build-ui` keeps all of it, for the ladder's tests.
- `tools/release.ps1 -Stage -EngineFrom build-release` takes the release program: its exe and dll, no debug symbols.
- **Checked:**
  - The release exe names neither M28 nor FAF; the only matches are inside a compiled C++ name and a hex table.
  - The same game on the original scripts, from the test engine with unscrubbed scripts and from the release engine with the scrubbed build, matched in 1,416 of 1,416 SPY, WATCH and fight lines (`tools/ai_ladder/rel_check.ps1`).
  - The classic AIs played the same games on both engines.

### The scripts' sandbox (2026-12-05, build ui-41)

- **Why:** Lua 5.0's `luaopen_io` also opens `os`. Every map and mod could run programs, delete, rename or open any file, or read the environment on a player's computer, and the launcher passes a lobby's map and mods to every joiner.
- **What `src/script/script_state.cpp` now removes from every script state:**
  - from `os`: execute, remove, rename, exit, getenv, tmpname, setlocale;
  - from `io`: open, popen, lines, input, output, tmpfile.
- **Kept:** os.clock, date, time and difftime; io.write and io.read on the standard streams; io.stdout; our io.dir. In play, the game's own scripts use only io.dir, io.stdout and os.date; its io.open and os.getenv are only in its developer test files.
- **The override:** a test build may keep the full library for this repository's test scripts with MOHO64_LUA_FULL_IO=1. The release build never does.
- **Checked:**
  - Probed inside a game on both engines: every removed function is nil, and the kept ones are there.
  - Identity: seed 777 to 20:00 with dev_off.lua, 6 of 6 fight lines.
  - The release engine and the scrubbed build against the dev3 test engine: 1,416 of 1,416 lines.

### Game fix 34: a shell's launcher that is no unit stays allocated while the shell lives (2026-12-09, in build ui-49, the release engine `6534cc84`; also in the source and the dev build `build-ui` `EB537575`)

The crash of a player's game of 2026-12-08 08:34 (ui-43, Seton's Clutch, 7 Intermediate Reforged AIs, tick 6464): an access violation on the beat worker in `render::SimFrames::Beat` (the [byunit] block, `nameOf(launcher->blueprint->id)`). Cause and evidence: `archive/ai-plans/round-17-crash.md`.

- **What was wrong:** the original game's death script (`defaultexplosions.lua`, `_CreateScalableUnitExplosion`) throws a dying unit's debris with `obj:CreateProjectile` on a script entity, then calls `obj:Destroy()` straight away. The debris shells name that entity as their launcher (a plain pointer, `Projectile::launcher`). Since 2026-11-11 (`Sim::FreeDeadLevel` 3) the purge at the end of the beat deletes the entity, and the shells pointed at a freed block. Three places read through that pointer:
  - the picture's copy of the beat, in the same beat (`sim_view.cpp` ProjectileViews, `sim_frames.cpp` [byunit]);
  - the shell's own collision test, every later step (`projectile.cpp` CheckCollision, `p->launcher->kind`);
  - `GetLauncher` and the impact event, when they are reached.
  Mostly the block still held the dead entity's bytes. Once it held another object's, the picture followed a garbage blueprint pointer and faulted. FAF's script throws the debris from the unit itself, so the trap proofs of 2026-11-11, played on FAF's scripts, never met it; it came in with the original game's scripts (step 7, ui-29).
- **The fix** (`src/sim/entity.h` `shellsNamingIt`, `heldForShells`; `src/sim/projectile.cpp` Sim::CreateProjectile; `src/sim/sim.cpp` Sim::ProcessDestroyQueue): a launcher that is no unit counts the shells not yet deleted that name it. A purged entity with such shells is held (not deleted), and the deletion of its last shell deletes it. Units are untouched: they are never deleted during the game. Nothing a reader sees changes: the game is the one with nothing deleted (`MOHO64_KEEP_DEAD=1`).
  - Not taken: emptying the pointers at the purge, as the original's weak pointer does. It changed games: the short-step sphere test (`asUnit == p->launcher`) then passes over every candidate that is no unit, and the fingerprints left the unfixed build's at tick 7014 (parallel) and 5942 (original order).
- **Checked** (`tools/ai_ladder/crash_soak.ps1`, new: 8 armies, the stock scripts, scratch profiles, one gamelock slot a game; `MOHO64_DEAD_TRAP=1` takes away a deleted object's pages, so any later read of one faults on the spot):
  - **Before the fix, with the trap, it faulted every time:**
    - 8 Reforged Intermediate on SCMP_009, SCMP_001 and SCMP_008, both orders: ticks 2919, 3394, 2284 and 2919, all in ProjectileViews;
    - 8 classic AIs (`adaptive`, no Reforged AI): tick 1557, the same place;
    - headless (`--no-world`): tick 2920, in CheckCollision.
  - **After the fix, the same games run clean to 30:00:** SCMP_009 seed 11, headless, 18000 ticks, trap on.
  - **Identity:** SCMP_009 seed 31, 8 Reforged Intermediate, to 12000 ticks, a fingerprint of every beat, in both orders. Compared:
    - the fixed build against itself;
    - the fixed build against the unfixed one;
    - the fixed build against the game with nothing deleted.

    Every pair matched: 12002 of 12002 fingerprint lines and 1565 of 1565 (parallel) or 1450 of 1450 (original) AI, army and fight lines.
  - **Soak** (fixed exe `C95BCB3A`, 8 Reforged Intermediate, each to 18000 ticks with the picture): 37 games, 0 crashes, 1,110 game minutes.
    - Parallel order: 31 games. SCMP_009 had 15 (5 with the trap), SCMP_001 had 8 (4) and SCMP_008 had 8 (4).
    - Original order: 6 games, 2 a map (1 with the trap).
    - Held script entities at once: 9 to 74 a game.
  - **Without the trap**, the unfixed exe (`3F9C27E3`) crashed in 3 of 6 games on SCMP_009 (seeds 51 to 56, minutes 7, 7 and 20), at the reported crash's offset and address (`+0x2acad3`, reading `0xffffffff3e800008`). The fixed exe played the same 6 seeds to 30:00.

### Round 17 port 1: CanPathTo without the search where its answer is known (2026-12-09, in build ui-50, the release engine `d6319768`; also in the dev build `build-ui` `EB537575`)

Round 17's measurements (`archive/ai-plans/round-17-perf.md`): `Unit:CanPathTo` was the largest part of the AI's time. It was 95% of the Advanced army's step and every beat over 250 ms of 8 x Advanced on Seton's Clutch. Each call ran `Navigation::FindPath` (a whole-map A* on a 9 MB buffer filled anew), then asked whether the path ended in the goal's cell (`sim/commands.cpp` CanPath).

- **What it does now** (`src/sim/navigation.cpp` `Navigation::CanReach`, `PathGrid::Component`; `src/sim/commands.cpp` CanPath; every edit marked `[r17-perf]`): the same answer, without the search where the answer is known.
  - **A goal cell off the map, or one the unit cannot stand on:** false at once. FindPath moved such a goal to the nearest cell that can be stood on, so its path never ended in the goal's cell.
  - **A goal in another component than the start's cell and its four neighbours:** false at once.
    - The components are the 4-connected groups of the grid's cells that have terrain caps.
    - They are made at the first call, and made again after `ApplyTerrainChanges` turns a cell's caps to or from 0 (a building flattening the ground).
    - Structures do not count: they only take cells away, and every step of a search goes through cells that have caps.
  - **Otherwise:** FindPath's own line-of-sight test, then its A* node for node (the same open-list order and the same expansion cap). The A* runs on buffers kept between calls, stamped per search, and answers true when it reaches the goal.
- **Switches:**
  - `MOHO64_R17_CANPATH=old` keeps the old way.
  - `=ab` runs both and gives the old answer. Every difference is counted and logged (the first 50 in full). Every 2,000 calls it logs both times, how the new way answered, and how often the components were made and dropped.
- **Checked** (headless, BelowNormal in one gamelock slot, this PC; the ab runs with build-perf `1A1368B9` and `0911EBCD`):
  - **Differences:** none, in every game.

    | Game | Calls | Old | New |
    |---|---|---|---|
    | 8 x Advanced, Seton's Clutch, seed 777, to 40:00 | 274,000 | 788.6 s | 116.3 s |
    | 8 x Intermediate, the same, to 40:00 | 104,000 | 382.5 s | 1.4 s |
    | SCMP_020 (water, separate land), six of mixed levels, to 17:27 | 1,102,000 | 3,285.5 s | 2.2 s |
    | SCMP_011 (40 km water), eight of mixed levels, to 16:14 (stopped there: the old way took 8 ms a call) | 518,000 | 3,748.7 s | 2.5 s |
    | X1MP_004 (a reef, two starts on islands of their own), four, to 20:00 | 214,000 | 341.4 s | 1.3 s |
    | SCMP_010 (islands), five of every level, to 20:00 | 24,000 | 31.9 s | 6.2 s |

  - **Components after terrain changes:** made again 105 times in the Intermediate game, 66 on SCMP_010 and 13 on X1MP_004.
  - **Fingerprints, parallel order:** 8 x Advanced, 40:00, every beat's fingerprint. The unported build (`build-crash`, `C95BCB3A`, fix 34) against the ported one: 24,001 of 24,001 beats equal, and all 4,838 AI lines.
  - **Fingerprints, original order:** 8 x Advanced to 15:00 in the original order: 9,001 of 9,001 beats equal, and 1,640 of 1,640 AI lines.

### Round 17 port 2: the battle predictor without allocations (2026-12-09, in build ui-50, the release engine `d6319768`; also in the dev build `build-ui` `EB537575`)

- **What changed** (`src/sim/reforged_ai.cpp` `RunBattleFast`, `FireFast`, `InfoOf`): command.lua's Predict calls `ReforgedFast.Battle` about 660,000 times in a 40-minute 8 x Advanced game.
  - Nothing is allocated or rescanned at each step.
  - A side keeps its live units and its fire order as lists, changed as units die. The fire order is by health, then index, which is what the old stable sort gave.
  - A side whose reach is short of the gap does not fire. A guard covers an odd range.
  - A side's summary is worked out again only when its health has changed.
  - The floats are the same operations in the same order.
- **Switches:**
  - `MOHO64_R17_BATTLE=old` keeps the old way.
  - `=ab` runs both on copies and compares every unit's health bit for bit. It logs the counts every 20,000 calls.
- **Checked:**
  - **Differences:** none, in every game. Old against new time:
    - 8 x Advanced to 40:00: 660,000 calls; 617.3 s against 12.2 s, 50 times less.
    - SCMP_020: 80,000 calls; 26.7 s against 0.3 s.
    - X1MP_004: 60,000 calls.
    - SCMP_010: 80,000 calls.
  - **Fingerprints:** the same games as port 1, both orders: every beat equal.

### Round 17 port 3: the sound bookkeeping by halving (2026-12-09, in build ui-50, the release engine `d6319768`; also in the dev build `build-ui` `EB537575`; the host only)

- **What was slow:** in a run without a window no mixer runs, so no voice ever ends. Every cue then swept every handle and asked `Mixer::Alive` of each of its voices, which scanned all voices under a lock. The time grew with the square of the cues played.
- **What changed** (`ui/sound/mixer.cpp` `FindVoice`, `AnyAlive`; `ui/sound/sound_system.cpp` PlayCue):
  - The mixer's voices are kept in id order, so `Start`, `Place`, `PlaceOf`, `Alive` and `Ready` find a voice by halving.
  - `AnyAlive` takes one lock for a whole handle.
  - Nothing of the simulation is touched.
- **Checked:**
  - **The 2,000-unit scene of 2026-12-08** (a scratch copy of `ui/tests/reddit_pictures.lua`, headless, 45 s of game, about 18,500 cues):
    - 957 s real became 33 s;
    - long frames went from 285 to 2;
    - the longest frame went from 11,287 ms to 149 ms.
  - **The sound tests:** `sound`, `sound_device`, `sound_banks` and `sound_loops` give the same verdicts on the unported and the ported build (29, 12, 17 and 10 ok). On both builds `sound_loops` fails "the four structures' hums run": a fault already there, not this change's.
  - **Not checked yet:** the sweep in a game in a window (`MOHO64UI_LONG_FRAMES`), which needs a desktop session.

### Game fix 35: No Rush keeps the armies home (2026-12-09, in build ui-50, the release engine `d6319768`; also in the source; the release patch `work/report-timevans/norush.patch`)

A player's report of 2026-12-08: an online 4v4 on Seton's Clutch with No Rush 20 against classic cheating AIs (ui-43), "peace time isn't working".

- **What was wrong:** only the view knew the rule: the circle (`range_rings.cpp`), the countdown and the end message (the stock `score.lua`). No order, weapon or patrol asked the army's timer.
  - So orders went anywhere during the No Rush time, and the classic AIs attacked.
  - The reported lobby, played headless on ui-48's release engine (`09DC0047`) without the mod: the AIs killed two idle human commanders at about 6:40 and 9:40 of the 20 minutes.
- **What the original does:** read in the Steam build's `SupremeCommander.exe` (2011-08-29); the notes are in `src/sim/ai_brain.h`.
  - Four places read the army's timer (+0x1cc) and its circle: the start plus the map's offsets, and the radius `norushradius`, 100 by default.
  - Outside means sqrt(dz² + dx²) > radius.
  - **ProcessUnitCommand:** a unit refuses an order whose target (an entity's place, else the point) lies outside. This covers every path: players, scripts, platoons, the auto-attack.
  - **UNIT_IssueFactoryCommand:** a factory's rally order outside is not given.
  - **EvaluatePatrolReclaimAttack:** a patrol passes over candidates outside.
  - **Unit::GetBlipsInRange:** weapons leave out enemies standing outside.
  - Nothing stops or moves a unit standing outside.
- **The fix** (every edit marked `[norush]`):
  - `src/sim/ai_brain.h` / `.cpp`: `NoRushCircleOf`, `OutsideNoRush` and `NoRushRefuses`, the timer counted as `GetNoRushTicks` counts it.
  - `src/sim/commands.cpp`: `RefusesTargetOutside`, `IssueFactoryFromStream` and `PatrolReclaimTarget`.
  - `src/sim/build.cpp`: `IssueFactoryCommand` and `l_IssueMoveOffFactory`.
  - `src/sim/combat.cpp`: `BlipsInRange`.
  - `src/sim/transport.cpp`: the scripts' transport, unload, ferry and teleport orders.
  - With the option Off, or after the timer, it is one read and changes nothing. No script changes.
- **Checked** (this PC; builds `65C6B37C`, the dev source before the fix, and `E46E8597`, with it; ui-48's release scripts):
  - **A test game:** Seton's Clutch with NoRushOption 5, the player's orders by the mouse on the world view, the AI's by the scripts' `IssueMove` and co., in both modes (Reforged and Vanilla). Every expected verdict held with the fix:
    - **Refused:** the player's move, attack-ground and attack orders outside; the scripts' moves outside for an AI unit, an AI commander and a player's tank; the scripts' attack and attack-move outside.
    - **Still taken:** the same orders inside, and the move inside of a unit standing outside.
    - **Factories:** the engineers built after a rally order outside, the player's or the scripts', stayed by their factories.
    - **Weapons:** our tank inside had no target in 10 of 10 samples, the enemy structure 12 away being outside. It had one in 10 of 10 after 5:00.
    - **Patrol:** the engineer left the wreck outside until 5:00 and reclaimed it after.
    - **After 5:00:** everything taken as normal.
    - One check of the fixed game reads "failed": "the wreck inside gone". The 50-mass wreck was reclaimed, but an 8-mass rock lies in the same 2-unit square. The check is too coarse.
    - On ui-48's engine all 12 "refused", "no target" and "wreck still there" checks of the timer failed, in both modes. That makes 15 failed checks in all in Reforged and 13 in Vanilla, with the coarse wreck check and, in Reforged, the outside structure destroyed before 5:00.
  - **The AIs:**
    - 7 classic AIs plus an idle human, NoRushOption 5: on the unfixed build they had up to 8–27 mobile units and 5–12 structures outside during the timer.
    - With the fix: 0 structures, and mobile units only in one army (up to 4, idle interceptors and a bomber after their roll-off, at most 5.4 beyond the rim, no order).
    - The reported lobby with No Rush 20: all four human commanders alive at 9:54.
  - **Option Off, the same game:** every beat's fingerprint equal, unfixed against fixed, SCMP_009 seed 31, 7 classic AIs and an idle human.
    - Parallel order, Reforged, 12,000 ticks: 12,002 of 12,002 lines.
    - Parallel order, Vanilla, 12,000 ticks: 12,002 of 12,002.
    - Original order, Reforged, 6,000 ticks: 6,002 of 6,002.
    - The army log lines too: 1,110, 1,110 and 551 of the same.
  - **Option on, the same game twice** (fixed build, NoRushOption 5, 6,000 ticks): 6,002 of 6,002 fingerprint lines each in parallel Reforged, parallel Vanilla and original Reforged. Against the unfixed build the game parts at beat 570.
- **For a release tree:** `norush.patch` (unified diff, `patch -p1` from a source root) applies to `work/r17/src-fix34` as it is.
  - Five of the six files are identical there.
  - `commands.cpp` differs only by round-17 port 1 (`[r17-perf]`).
- **Not built:** the interface's waypoint-drag test (`0x8b0ee0`, the note in `ui/user/user_units.cpp`). The original's interface does not send a dragged waypoint outside the circle; its simulation, like ours, accepts the message. It is an interface-only follow-up.

### Game fix 36: the minimap's ground no longer drawn inside the window's open frame (2026-12-09, in build ui-50, the release engine `d6319768`; also in the source; the patch `work/minimap/minimap.patch`)

A player's report, "opening the mini map causes the game to crash", came with no log. It is reproduced here: an access
violation in the NVIDIA driver (`nvwgf2umx.dll+0x43ed0c`, reading `0x28`), the same unexplained crash as in the
2026-12-06 interface-scale runs.

- **When:** every game played in a window, the first time the minimap's ground is drawn after the game's opening:
  the first opening, or the game's start with the minimap on. While it is open the ground is drawn again when the
  minimap or the window is resized, when the interface scale changes, every quarter hour of the day-night clock, and
  when the weather or the playable area changes. The crash leaves the minimap setting unsaved, so the next game
  starts with it off again.
- **What was wrong:** the custom names and control groups ask for the life bars' anchors every frame. That is every
  game, because the original's `gamemain.lua` names the commander after its player. The request
  (`WorldPicture::LifeBarAnchors` / `PrepareWorld`) begins the window's frame, and the interface draws the minimap
  before `DrawToWindow` ends that frame. Inside it `SetPhotoWindow` refused, and `DrawMinimap`'s fallback resized the
  window's swap chain and began a second frame. Headless runs draw no frames until the last, so no test met it.
  Inherited from upstream `7fd310d`; every build up to ui-49 has it.
- **The fix** (`render/world_picture.cpp`, `WorldPicture::DrawMinimap`, 11 lines marked `[minimap]`): a frame begun by
  `LifeBarAnchors` is ended unseen before the ground is drawn, as `TakePhoto`, `FocusAt` and `SwapMap` already do.
  The ground is then drawn between frames, and the next `DrawToWindow` prepares its own frame. Cost, only in the few
  frames that draw the ground anew: the world prepared twice, one empty frame to the card, one frame of temporal
  history slightly off.
- **Test switch** (`ui/app/window.cpp`, `[minimap]`): `MOHO64UI_HIDDEN_WINDOW=1` makes the live window with its swap
  chain and frames but never shows it; compiled out under `REFORGED_RELEASE`. Caution: `Window::HoldPointer` still
  moves the real cursor; a hidden test that holds the pointer across frames could move the.
- **Checked** on an RTX 3080 in the hidden live window with snap-rel48's scripts (builds: unfixed `985A8815`, fixed
  `96ACB18C`): the new `ui/tests/minimap_open.lua` crashed before the fix (ticks 80 and 69) and passes 12 ok, 0 failed
  after it, also with the minimap on at the start, at scales 1.5 and 2.5, at 1280x720 and 3840x2160, in Vanilla, with
  the dead-object trap, headless and in a replay. `game.lua` crashed at its minimap step before and finishes after
  (211 ok, 6 failed: the 5 known and SetFocusArmy, which the test's cheats allow). Nothing the simulation reads
  changed.
- **Not covered:** a visible or full-screen window, graphics cards other than this one, online sessions, the second
  screen's minimap.

### Hotkey presets and custom keys (2026-12-09, in build ui-50; scripts only, no engine change)

After a player's note that Alt keys are less handy than single keys. Ours; FAF's hotbuild and key bindings not read.
Replaces game fix 28's hotbuild keys; its keys live on as the preset Reforged (Alt).

- **A key carries up to three things, tried in order** (`ui/data/reforged/hotbuild.lua`, rewritten; `hotkeys.lua`,
  new): a building family (builders place it; a building that upgrades into the family is upgraded), a unit family
  (a factory queues it), then the key's own order. Every family key has a Shift twin (keeps placing; 5 at a factory).
  The same family pressed again within 2 s gives the next one in it. A held key repeats only its order. Nothing fires
  while chat or the rename box has the keyboard.
- **Presets** (Options, Interface tab, Hotkey Preset; or the three buttons at the top of Key Bindings, F1; kept in
  the profile): **Original** (the game's own keys, no families); **Reforged (Alt)**, the default (game fix 28's keys,
  plus the Shift twins, unit families at factories, Alt-Q engineer, Alt-U upgrade the selection); **Reforged (single
  key)**. A grid preset is not built: the original construction panel is one scrolling row whose places change with
  the selection, so a grid needs a build menu of its own.
- **Single key** (builders build / factories queue / otherwise the key's order): E extractor / engineer / Reclaim;
  R power / – / Repair; C storage / – / Capture; V fabricator / – / reset camera; F land factory / air transport /
  Ferry; G air factory; H naval factory / – / nearest factory; D point defense / tank, gunship, warship / Dive;
  T anti-air / flak, fighter, AA boat / Track; N torpedo defense / torpedo bomber, sub / Nuke; X shield / support;
  J radar, sonar, omni / scout; B artillery / artillery, bomber / Build Mode; K missiles and missile defense;
  I experimental / – / Assist; U upgrade the selection / – / Transport. Untouched: Q, W, A, S, M, P, O, L, Z, Y, the
  digits and control groups.
- **Collisions:** the family wins only while the selection can build something in it; otherwise the key gives its
  old order. For builders in single key every displaced order stays on Alt and the letter (engineers reclaim with
  Alt-E, repair with Alt-R, capture with Alt-C); the preset's tip says so. Key Bindings lists every key of an order,
  and the order buttons show the key that gives the order for the current selection.
- **Custom keys** (`ui/data/stock/hook/lua/ui/dialogs/keybindings.lua`, new hook; hooks of `keymap/keymapper.lua`,
  `keyactions.lua`, `keydescriptions.lua`, `options/options.lua`, `ui/game/construction.lua`): Key Bindings lists the
  families first, then every game action; Assign Key takes a press and says what it will change before OK; Unbind;
  Reset to Preset. Each preset keeps its own changes. A player's existing key map counts as Reforged (Alt)'s.
- **Vanilla mode:** the game's own key map, no families, the two Options rows not offered, Key Bindings read only.
  Observers and replays: no family active.
- **Test** (`ui/tests/reforged_hotkeys.lua`, new): 112 ok, 0 failed on the release engine `d6319768`; 17 ok, 0 failed
  in Vanilla mode; `reforged_qol.lua` 41 ok, 0 failed.
- **Open:** a repeated press at a factory moves to the next unit of the family (several of one unit: Shift for 5, or
  wait 2 s); the order buttons' labels refresh at the next selection change; in cheat games the lobby's debug keys
  (Alt-T/A/Q/W/D/V/B/N) still win.

### Game fix 37: shot trails start at the muzzle and keep their own width; a tracer's heat stays near its shell (2026-12-09, in build ui-51, the release engine `4fff6661`; the patch `work/trails/trails.patch`)

A player's pictures of the live game (ui-48/49) showed two faults. Over a row of Strikers firing, "a bright whitish
streak a few tank-lengths long hanging in the air at an odd angle", and "this happens with t1 seraphim arty too". In a
T2 fight, "long straight bright pale-yellow lines, some doubled, running from the tanks to the targets and beyond,
like beams". Both are reproduced in the hidden live window from the pictures' camera heights: Strikers at 30, Pillars
under shields against Rhinos at 60, Seraphim T1 artillery at 35. Every trail is measured each frame against its file
(`ui/tests/trails_fight.lua`).

- **What was wrong (1, every faction): the fold.** A trail began at the event's place. That is the shell's place at
  the end of the beat that made it: the muzzle plus one whole step, 3.8 units for a Striker's shell. Since
  `[shellstart]`, a shell in its first beat is drawn from its muzzle on, so it came out of the muzzle behind its own
  trail's first place. Every trail of every unit therefore began with a fold: a step out, then back. Turns of 178-180
  degrees were measured in all of them. On a tracer the swollen white head lay along that fold: a white bar, and a thin
  gold line at an angle to it. That is the chevron in the Striker picture.
- **What was wrong (2): the tracer swell multiplied the file's width.** The tracer look widens a trail toward its
  shell, up to 4.3 times. It multiplied the file's own `Size` as well as the pixel floor. `gauss_cannon_polytrail_02`
  (`Size` 0.25, the core of the UEF gauss shell) was drawn up to 1.075 each side: a white bar 2.15 units wide (three
  Striker widths), 30-78 pixels at the pictures' heights. `default_polytrail_01` (`Size` 0.05) was drawn up to 0.215.
- **What was wrong (3): the heat ran over the trail's whole life.** The tracer look's white, orange and red ran along
  each trail's whole life. On a trail that lasts long, that drew a bright yellow line 10-25 units behind every shell.
  `default_polytrail_01` lasts 0.7 s. The sweep found it on the UEF commander's shell, the Cybran electron bolters
  (Wagner, Loyalist), the Trebuchet's and the Cybran T2 artillery's shells, and both Seraphim T1 artillery shells. The
  original draws the file's faint white there: `ramp_white_03`, whose alpha is at most 0.17.
- **What was wrong (4): a hairline at the modern look's full glow.** `gauss_cannon_polytrail_01` is 0.032 wide and
  lasts 0.45 s (`ramp_white_19`, alpha up to 0.37). Since `[tracerhair]` it is drawn at least half a pixel wide, but
  2.5 times as bright as its file. Each barrel made a bright white line 9-12 units long: the doubled lines from the
  Pillars.
- **The fix:**
  - `render/effects.cpp`, `CreateTrail`: a trail starts where its thing is drawn. For a new shell that is its muzzle,
    as the original's first segment is.
  - `render/ribbons.cpp`, `Lay`: the tracer's swell widens only the pixel floor (`max(Size, 0.6 px x swell)`). A
    trail drawn wider than a pixel is as wide as its file says.
  - The shader and `Lay`: the heat runs by how long ago, over the first 0.12 s (`kTracerHeat`, about two shell
    lengths). Behind that, a longer trail cools into its file's own colour, without the modern look's glow. A trail of
    0.12 s or less (the gauss core 0.039 s, the Cybran laser 0.05 s) is drawn exactly as before.
  - The hairline adds its file's light without the glow.
  - All marked `[trails]`.
- **Test hooks** (`[trails]`, compiled out under `REFORGED_RELEASE`):
  - `moho64ui_TrailsForTests()`: each trail the last frame drew, as Lua rows. These give its file, its shell and
    unit, and its drawn length, longest step, sharpest turn, widest (world units and pixels), the part drawn in the
    heat, and its places. From `render/ribbons.cpp`; `render/effects.cpp` tags each trail with its shell.
  - `moho64ui_CaptureForTests(path)`: the window's next frame as a PNG. Uses `ui/user/keymap.cpp` and
    `ui/app/main.cpp`; only where a test may write files.
- **Tests:**
  - `ui/tests/trails_fight.lua`: one unit's fight, pictured and measured.
  - `ui/tests/trails_sweep.lua`: every listed unit fires at a target in its own lane. Each trail file, shell and unit
    gets its most drawn length beside its life at its speed, its widest beside its `Size`, its sharpest turn, and the
    part drawn in the heat.
  - `ui/tests/ident_watch.lua`: the identity runs' camera.
- **Checked** in the hidden live window (1600x900, this PC's RTX 3080, under the other builders' load):
  - Builds: ui-50's code with the measures (`exe-diag`) against the fix.
  - Strikers: odd trails 341 of 804 rows before, 6 of 783 after. The 6 were steps laid one slow frame apart, which the
    check now allows for. Sharpest turn 179 degrees before, 2 after. Gauss core widest 1.075 (54 px) before, 0.250
    (12.6 px) after.
  - Pillars: odd trails 352 of 992 before, 15 of 1,028 after (the same slow-frame steps). Turn 180 before, 1 after;
    core 1.075 before, 0.250 after.
  - Seraphim T1 artillery: odd trails 691 of 1,592 before, 0 of 1,853 after. Turn 180 before, 18 after (the shell
    that splits). Width 0.215 before, 0.063 after.
  - Pictures: `work/trails/pictures/striker-before-after.png`, `pillar-before-after.png`,
    `serarty-before-after.png`.
  - The sweep (`ui/tests/trails_sweep.lua`, `work/trails/sweep.sh`) on Open Palms, one run a faction:
    - The units: 17 UEF, 14 Cybran, 14 Aeon and 13 Seraphim land units and defences, two of each.
    - The targets: Bricks that hold their fire and take no damage (`work/trails/ident/sweep_hold.lua`, test only).
    - Odd trails: UEF 7,029 of 16,513 rows before, 0 of 16,455 after. Cybran 6,294 of 19,965 before, 0 of 19,960
      after. Aeon 2,312 of 5,162 before, 0 of 5,336 after. Seraphim 5,277 of 22,379 before, 0 of 22,372 after.
    - Every one of the 81 rows (a unit, a trail file and a shell) turned 176-180 degrees before (the fold) and 0-6 after.
    - In the heat: `default_polytrail_01`'s 4.3-23.4 units before, 2.2-8.2 after. That covers the ACU, Wagner,
      Loyalist, Trebuchet, Cybran T2 artillery and both Seraphim T1 artillery shells.
    - Widest: the gauss core 1.075 before and 0.250 after (Striker, Pillar, Triad). `default_polytrail_01` 0.215
      before and 0.118-0.181 after: its 0.05, plus the pixel floor's swell, under 3 pixels.
    - Every other trail is as wide as its file before and after, and as long within 10%.
    - The table: `work/trails/runs/sweep-table.txt`. Pictures at the 150th step: `work/trails/pictures/sweep-before-after.png`.
    - No trail from 14 units, before and after alike. None of them has a trail in its files: beams (Rhino,
      Cybran and Seraphim T2 point defences), shells that carry only particle emitters (Lobo, Medusa, Fervor, Flare,
      Aeon point defences, Miasma, Serenity), and missiles (the UEF and Cybran MMLs, the Spearhead).
  - Nothing the simulation reads changed: every beat's fingerprint equal to ui-50's ordinary engine (build-dev50 `9669ee26` with ui-50's scripts, snap-rel50) in the fixed build (`558BF861`, with the two script hooks): 2,414 of 2,414 beats (241 s on Seton's Clutch, seed 7, in the hidden live window, the camera moving among three heights). The game was set up by the simulation itself (`work/trails/ident/ident_fight.lua`): rows of Strikers, Pillars and Seraphim T1 artillery against Mantises, Rhinos and Medusas at ticks 40, 600 and 1200. Compared by `work/trails/fpsame.py`; the fixed run had one beat more at its end, because the test ends on the interface clock. Again with the final build (`0A938586`, both fixes): 2,406 of 2,406 beats equal.
  - The release build (`REFORGED_RELEASE`, `work/trails/src/build-trails-release`, `279D25D7`) compiles, and holds neither `moho64ui_TrailsForTests` nor `moho64ui_CaptureForTests`.
- **Not covered:**
  - Navy, aircraft and T3 artillery structures are not in the sweep (minimum ranges over 150, water).
  - The T2 picture's lines are not proven to be one thing; the player's replay was not available. Three trails drew long
    bright lines from tanks to their targets in ui-50's code. Two are mended here: the Pillar's hairlines at 2.5 times
    their file's light, and the 0.7 s heat on `default_polytrail_01`. The third is the Riptide's riot gun, unchanged. Its
    files draw it so: `riot_gun_polytrail_tank_01-03`, 0.4 s at 40 a second, pale-yellow dashes in
    `riotgun_munition_05`, three shots a second. Together they make a near-steady line from each gun to its target. Like
    every effect that adds its light, they get the modern look's glow (2.5 times). If the player's lines were these,
    the next step is a look decision about that glow, not a fault in the trails.
  - Beams are not trails. The Rhino's particle cannon is drawn as its file says: `glow_streak_red`, a short streak
    sliding along the beam.
  - Trails' `LODCutoff` is not used. The engine notes give it no drawing role for trails, so a far camera still draws
    the hairlines faintly.
  - Graphics cards other than this one.

### Game fix 38: the birds and the grass at a tank's scale, and Options rows Birds and Grass (2026-12-09, in build ui-51, the release engine `4fff6661`; the patch `work/trails/birds-grass.patch`)

A player's report on the live game (ui-50): the birds and the grass drawn too big. Measured here in the hidden live window
beside a Striker (0.7 wide, 0.5 tall, 0.9 long by its blueprint) and a UEF commander (1 wide, 2 tall), from the camera's
heights 7 (from the side), 14, 32 and 70 (`ui/tests/birds_grass.lua`).

- **What was wrong (the birds):**
  - Their wingspans were 0.32 (starlings), 0.46 (crows), 0.38 (pigeons) and 0.56 (gulls) map units: half to four fifths
    of a Striker's width, "two to three times a real bird's, to read from the game's camera".
  - They were never less than 2.5 pixels across, and they were drawn until the camera stood 240 from the ground (fading
    from 85), out to the strategic zoom's edge. There a Striker is under 4 pixels wide, so each bird was drawn two thirds
    of a tank's width.
- **What was wrong (the grass):** the blades were up to 0.22 tall and the plants up to 0.24, about half a Striker's
  height and well over its tracks. At the near camera they hid the tracks and the commander's feet.
- **The fix (the sizes):**
  - `render/wildlife.h` / `wildlife.cpp`:
    - Wingspans 0.08, 0.16, 0.12 and 0.22 (`Wildlife::kSpans`, passed to the shaders as `BIRD_SPANS`): a starling about
      a tenth of a Striker's width, a gull a third.
    - At least 1.5 pixels across (was 2.5).
    - The flock keeps closer together in proportion (`kApart`, `kSees` scaled by about 0.35).
    - Fewer from a camera distance of 25 and none from 55 (were 85 and 240). Fireflies are unchanged.
  - `render/grass.h`: blades up to 0.12 tall and 0.018 wide (were 0.22 and 0.025); plants up to 0.15 (were 0.24). The
    3D plant models (`modelTallest`, 0.6) are left as they are: they are bushes, not grass.
- **The fix (the options):**
  - `ui/data/stock/hook/lua/options/options.lua`: two rows, Birds and Grass (Off/On), in the Remastered tab's Ground &
    Weather section after Ground Detail.
    - One self-contained block before the Ray Tracing default, plus their two keys in that section's line.
    - Kept in the profile as `remaster_birds` and `remaster_grass`, like every Options row.
    - Set live: the row sends the console command, and the world follows at once.
    - Default On. In no preset.
  - `ui/data/stock/hook/lua/ui/game/gamemain.lua`: at each game's start the two are set.
    - In a Vanilla game (`/moho64ui/reforged/mode.lua`) both are Off, whatever the profile says. The rows turn them on
      again for that game.
    - In the others they are as the profile has them, On where it has no value.
    - Why at the start and not in the rows' default: the front end writes every row's value into the profile when it
      starts, before any game is known. A default that asked for the mode could never be seen.
    - The program keeps its looks from one game to the next, so a Vanilla game's Off is put back for the next game.
  - The program (`ui/user/keymap.cpp`, `user_state.h`, `ui/app/game_session.cpp`):
    - The console commands `remaster_birds` and `remaster_grass` (0/1) set `looks.birds` and `looks.grass`.
    - With either off, the Ground Detail bundle's `wildlife` or `groundCover` is left out (`WorldLooks`). The bundle is
      laid again when either changes.
    - Ground Detail Off still turns both off, whatever the rows say.
  - Birds covers everything `World::wildlife` draws: the birds, the gulls over the shores and the fireflies at dusk.
- **Test hooks:**
  - `moho64ui_DeviceState().world` also gives: `wildlife`, `groundCover`, the grass's heights, the last frame's blades,
    plants and birds drawn, the birds' wingspans, pixel floor, fade and share drawn at the camera's height
    (`birdsShare`), and the flocks' homes.
  - `render/wildlife.h` `Pause` and `render/world.cpp` clear the last frame's counts when nothing is drawn, so a
    switched-off world reports none.
  - `moho64ui_Looks()` gives `birds` and `grass`.
- **Tests:**
  - `ui/tests/birds_grass.lua`:
    - A Striker and a commander are put down 8 east of the home of the nearest land flock that is aloft and at least 60
      from the commander. A nearer flock flees from the commander's warp-in for half a minute.
    - They are pictured and measured at four heights, three rounds.
    - The profile's and the mode's values are checked.
    - The switches are turned off and on from the console, the world following each at once, and Ground Detail is
      checked over both.
    - `BGFlock` (pictures with the flock's home in the middle) and `BGFlockAt` (that home, for ui-50's build).
  - `ui/tests/options_tabs.lua`: 63 rows on the Remastered tab (was 61), Grass and Birds after Ground Detail, default On.
- **Checked** in the hidden live window (1600x900, this PC's RTX 3080). Builds: ui-50's code with the measures
  (`exe-diag`), and the fix (`exe-bg3`, `0A938586`) with ui-50's scripts and the two hooks. Open Palms at noon, clear sky.
  - Sizes at the four heights (7, 14, 32, 70):
    - The pixel floor: 0.008, 0.016, 0.037 and 0.080 map units (ui-50's 2.5 pixels: 0.013, 0.027, 0.062, 0.133).
    - The birds: all drawn at 7, 14 and 32 (25-64 birds of 3-6 flocks round the camera), none at 70. ui-50 drew them
      at every height.
    - Grass blades drawn: 34,347, 37,632 and 201,243, and none at 70. No low plants grow in this meadow.
  - Every check passed:
    - Both On: 19 ok.
    - Both Off in the profile: 4 ok (nothing drawn).
    - A Vanilla game: 4 ok (both Off).
    - A Vanilla game with both On in the profile: 19 ok. They start Off, the rows turn them on, and the switches and
      Ground Detail work as in a Reforged game.
  - Pictures (`work/trails/pictures`):
    - `birds-grass-before-after.png`: ui-50 and the fix at the four heights, the units at the same place (793, 337).
    - `grass-close-before-after.png`: the grass round the tank and the commander at 7 and 14.
    - `birds-grass-off.png`: Birds Off, then both Off.
    - The birds are a few pixels across over dark woods at the new scale: hard to find in a still, so the counts are
      the proof they are drawn (pictures centred on a flock's home, `BGFlock`, showed none of them plainly, ui-50's
      bigger birds included).
  - `options_tabs.lua` (the front end): 64 ok, 1 failed. The failure ("Video's rows got 11, want 14") is ui-50's own: its
    test fails the same on ui-50's build (62 ok, 1 failed).
  - The release build (`REFORGED_RELEASE`, `work/trails/src/build-trails-release`, `279D25D7`) compiles. It holds neither
    `moho64ui_TrailsForTests` nor `moho64ui_CaptureForTests`. The device state's new fields are in it, as the device state
    is in ui-50's release.
  - Nothing the simulation reads changed. Every beat's fingerprint is equal to ui-50's ordinary engine (build-dev50
    `9669ee26` with ui-50's scripts, snap-rel50) in the fixed build (`0A938586`, both fixes, with the two script hooks):
    2,406 of 2,406 beats. The run: 240 s on Seton's Clutch, seed 7, in the hidden live window, the camera moving among
    three heights. The game was set up by the simulation itself (`work/trails/ident/ident_fight.lua`). Compared by
    `work/trails/fpsame.py`. The base run had eight beats more at its end, because the test ends on the interface clock.
- **Not covered:**
  - A visible or full-screen window, graphics cards other than this one, the second screen.
  - In a Vanilla game the Options dialog shows the profile's value (On) while both are Off. The game's dialog runs a
    row's `set` only when its value differs from the profile's (`/lua/options/optionsLogic.lua`, `SetCurrent`). So
    pressing OK with the row at On leaves them Off; Off, Apply, On, Apply turns them on. The console commands work at
    once. Not tested in the dialog itself.
  - The low plants' new height (0.15) was not seen in a picture: the meadow measured has none.

### Game fix 39: each commander upgrade tab lists its own slot's upgrades again (2026-12-09, in build ui-51, the release engine `4fff6661`; scripts only, no engine change; the patch `work/panels/panels.patch`)

A long-time player's report on ui-50: "the ACU upgrade menu is broken: all upgrades are now located in one place". He
said it worked in the previous update.

- **What was wrong:** in the construction panel's enhancement tab, every slot tab (Back, the left arm, the right arm)
  listed every slot's upgrades. On ui-50, headless, with a new profile, each tab of the UEF commander listed 12 of 12.
- **When it started:** not with a recent build. Each snapshot was run with its own engine and a new profile: snap-rel41,
  43, 44, 45, 47, 48 and 50 behave the same, all upgrades on every tab. The cause is game fix 27 (ui-36, 2026-12-01),
  the QoL feature "Commander Upgrades on One Bar" (our hook of `construction.lua`), which has been on by default ever
  since. From ui-44 it is off in a Vanilla game only; a player who last played Vanilla, or the original game, saw the
  tabs per slot.
- **The fix:** the option is now off unless the player turns it on, so each slot tab lists only its own slot's
  upgrades, as in the original game.
  - The option has a new key, `reforged_upgrades_all_slots`, with default Off.
  - A new default on the old key would change nobody's panel. The original's `optionsLogic.GetCurrent` stores every
    option's default in the profile at its first reading, so the old key's On (`reforged_upgrades_one_bar = 1`) is
    already in every player's profile.
  - The old key is no longer read. A player who wants every slot on one bar turns the option on again: Options,
    Interface tab, Commander Upgrades on One Bar.
  - Files:
    - `ui/data/stock/hook/lua/ui/game/construction.lua`: `On()` reads the new key, true only for 1 or true; the comment
      explains why.
    - `ui/data/stock/hook/lua/options/options.lua`: the toggle has the new key, `default = 0`, and a tooltip saying what
      Off does; the header comment now names the exception.
  - Nothing else changes: when the option is on, one bar works as before.
- **Test** `ui/tests/upgrade_slots.lua` (new, 225 checks).
  - It spawns the four factions' commanders and support commanders: uel0001, ual0001, url0001, xsl0001, uel0301,
    ual0301, url0301 and xsl0301.
  - For each of them, with the mouse as a player does, it opens the enhancement tab and checks there is one tab per
    slot.
  - On each slot tab it checks that the panel lists exactly that slot's upgrades, and that the icons drawn are all
    that slot's.
  - It then orders that slot's first upgrade by a click and checks the order's enhancement and slot, the Script order
    in the unit's queue, and that the work has begun (GetWorkProgress > 0). If the icon is out of view, the test
    first clicks the panel's own arrows; that happens only with every slot on one bar at 200%, where the right arm's
    upgrades come last. The previous slot's upgrade is stopped before each tab is read: the stop refreshes the panel
    and sets its scroll back to the start. Done after the scrolling, as in a first version of the test, this made
    the click land on another icon.
  - It checks that the option is off on a new profile.
  - With `/allslots` and the option on in the profile, it expects every slot on every tab in a Reforged game, and only
    the tab's own slot in a Vanilla one.
- **`ui/tests/reforged_qol.lua`** (in the source tree, `work/panels/panels-qol-test.patch`): the one-bar check now
  reads the new key and makes three checks: off at first; off, the left arm's bar shows its own upgrades only; on,
  every slot's. That makes 43 checks instead of 41.
- **Checked**, headless, with a scratch profile, the fixed scripts on the fixed engine `B3E0312C` (fix 40)
  (`work/panels/runs/batch1`, `batch3b`, `batch5`):
  - ui-50 as it is (snap-rel50's scripts, its engine): 176 ok, 49 failed. Each of the 24 tabs listed every slot's
    upgrades and showed other slots' icons, and the option is not off on a new profile.
  - Fixed, per slot, scale 100%: 225 ok, 0 failed for each faction (1 to 4).
  - Fixed, per slot, scale 200%: 225 ok, 0 failed for each faction.
  - Fixed, Vanilla: 225 ok, 0 failed at 100% (Aeon) and at 200% (Cybran, Seraphim).
  - Option on, Vanilla: 225 ok, 0 failed (still per slot).
  - A profile holding the old key's 1: 225 ok, 0 failed (per slot).
  - Option on, Reforged: 201 ok, 0 failed at 100% (UEF, Cybran) and at 200% (UEF, Aeon, Seraphim). That is 24
    fewer checks: with every slot on one bar, the "every icon shown is of this slot" check is skipped.
  - ui-50 as it is at 200%, where one bar is on: 200 ok, 1 failed (the new key is absent there). Ordering each
    slot's upgrade after scrolling works on the live build too.
  - Run again after the test's last change (the stop moved before each tab): UEF at 100%, Cybran at 200%, Seraphim
    in Vanilla at 200%, the four option-on runs, and both ui-50 runs, with the results above.
  - In `tools/reforged_tests.ps1`'s own game (the player, an allied Reforged AI, an enemy Rush AI, its bare profile),
    through `work/panels/run.ps1 -ThreeArmies` (`work/panels/runs/batch3b`):
    - upgrade_slots: 225 ok, 0 failed.
    - reforged_hotkeys: 112 ok, 0 failed; in Vanilla 17 ok, 0 failed.
    - reforged_qol (the new version): 43 ok, 0 failed.
    - reforged_features: 36 ok, 1 failed, the known miss of the released layout ("from higher up, the props round
      them share fewer labels").
    - On ui-50 as it is (unfixed engine, snap-rel50's scripts): reforged_hotkeys 112 ok, 0 failed; the old
      reforged_qol 41 ok, 0 failed; the new reforged_qol 40 ok, 3 failed (the option's new key missing, not off at
      first, the left arm's bar with 12 upgrades for its own 3), so the new checks catch the fault.
- **Pictures** from the hidden live window (`work/panels/runs/batch2`: before, ui-50 as it is, 176 ok, 49 failed;
  after, UEF at 100%, Cybran at 200% and Aeon in Vanilla, 225 ok, 0 failed each):
  `work/panels/shots/before/upgrades-uel0001-<slot>-1.png` shows every slot's twelve upgrades on the Back tab.
  `work/panels/shots/after/upgrades-<unit>-<slot>-<scale>.png` (9 pictures) show each tab with its own slot only.
- **Not covered:** a visible or full-screen window (the pictures come from the hidden live window,
  `MOHO64UI_HIDDEN_WINDOW=1`), online sessions, and graphics cards other than this RTX 3080. A player who turned the
  old option on deliberately sees per-slot tabs once and has to turn it on again.

### Game fix 40: the idle engineers button no longer a black square for the commander (2026-12-09, in build ui-51, the release engine `4fff6661`; engine only, `ui/user/user_units.cpp`; the patch `work/panels/panels-engine.patch`, against `work/r17/src-ui50`)

A long-time player's report on ui-50: the "free engis" indicator is a black square with the count "1".

- **What was wrong:** the commander counted as an idle engineer.
  - At a game's start, with only the commander standing, the avatars column showed an idle engineers button with
    count "1" and no picture. `GetIdleEngineers()` returned uel0001, and the button's icon was the clear colour
    `00000000` over its black inside: only the count's digit was drawn there.
  - With one tech 1 engineer the count was 2.
  - Same on every snapshot run (ui-41 to ui-50), and on every faction.
- **The cause:** our engine's `GetIdleEngineers` took every `ENGINEER` with an empty queue, commanders included.
  - The original's `avatars.lua` picks the button's picture from the idle units' TECH1, TECH2, FIELDENGINEER, TECH3
    and SUBCOMMANDER groups (`Factions[f].IdleEngTextures`). A commander is in none of them, so the picture stays at
    `SetSolidColor('00000000')`, and the count is every unit in the list.
  - The original program's own sets, read from the FA exe:
    - An idle engineer is ENGINEER and not COMMAND, not SCOUT, not UNTARGETABLE (the flag at +0x3dd, made at
      0x8c55cc, 0x8c5613, 0x8c5643).
    - An idle factory is FACTORY and STRUCTURE (+0x3de; 0x8c541f, 0x8c54f2).
    - Idle means: not being built or dead, not attached (+0x1a2: docked, loaded, stored), and an empty command list.
      The beat's update is at 0x8c68a1..0x8c6936. `GetIdleEngineers` reads the army's set at 0x8b8300 (army+0x1f8),
      `GetIdleFactories` the one at 0x8b8370 (army+0x204).
  - Inherited from upstream `7fd310d`; every build up to ui-50 has it.
- **The same fault nearby** (the same two functions, mended by the same change):
  - The idle factories button counted mobile factories: the carriers (UAS0303, URS0303, XSS0303) and the
    experimentals with a factory (UEL0401 Fatboy, UAA0310 Czar, UAS0401 Tempest, UES0401 Atlantis). An idle
    experimental alone gave the idle factories button as a black square too: it has no tech level of 1 to 3.
  - The Cybran build drone (URA0001, UNTARGETABLE) counted as an idle engineer.
  - Docked or loaded engineers and factories counted.
  - The Cycle Engineers key (`cycle_engineers`: the original `avatars.lua`'s `GetEngineerGeneric`, which steps
    through `GetIdleEngineers`) also selected the commander. The Select Nearest Idle Engineer key
    (`select_idle_engineer`, `UI_SelectByCategory +nearest +idle ENGINEER`) is a selection by category, not these
    lists, and is unchanged.
- **The fix** (`ui/user/user_units.cpp`, `l_GetIdleEngineers` and `l_GetIdleFactories`, marked `[idle-lists]` with the
  exe addresses): both lists now use the original's sets. Engineers are ENGINEER without COMMAND, SCOUT or
  UNTARGETABLE. Factories are FACTORY that are also STRUCTURE. Idle is not being built, not attached, and an empty
  queue. No script changes. The simulation is untouched: these are interface functions.
  - The release needs an engine rebuild. The fixed dev build of `work/r17/src-ui50` is
    `work/panels/src/build-dev50/moho64ui.exe` (SHA-256 `B3E0312C1E2E5078...`), also copied as
    `work/panels/exe-fix/moho64ui-ladder.exe`.
- **Test** `ui/tests/idle_engineers.lua` (new):
  1. The commander alone and idle: not an idle engineer, and no idle engineers button.
  2. With the lobby's drones for every faction (ReforgedDrones=all, Aeon, Cybran, Seraphim): a drone bought for the
     commander guards it and is not counted. Told to stop, it goes straight back to assisting its commander (the
     original's own pod order, AssistCommander), so it is never idle while its commander lives.
  3. Two each of T1, T2, the UEF's T2 field engineer, T3, and the support commander, one tier after the other. Each
     time the button's picture is that tier's engineer of the player's faction: the right file, in the game's files,
     loaded, and drawn. Drawn means two things, measured at 25 points over the button: the picture changes at least
     a quarter of them, compared with the interface drawn without it, and at least a fifth of them are bright. The
     black square measures 0.08 and 0.08: only its count's digit, which is the icon's child in the original
     `avatars.lua`, so it is hidden with it. Every fixed picture measures 0.56 to 0.88 changed and 0.40 to 0.72
     bright. The count is the idle engineers alone, and the list beside it counts each tier.
  4. An idle Fatboy is not an idle factory and gives no button. A tech 1 land factory gives the idle factories button
     with its faction's picture, drawn, count "1".
- **Checked**, headless, with a scratch profile, the fixed engine `B3E0312C` with the fix 39 scripts
  (`work/panels/runs/batch4`):
  - UEF at scale 100% and 200%: 47 ok, 0 failed each.
  - Aeon, Cybran and Seraphim at scale 100% and 200%: 40 ok, 0 failed each.
  - With ReforgedDrones=all, Aeon and Cybran at 100% and Seraphim at 200%: 45 ok, 0 failed each. The drone came
    after 41 s of game time; stopped, its orders were AssistCommander.
  - Vanilla (Cybran): 40 ok, 0 failed.
  - The unfixed engine (`9669EE26`, the dev build of ui-50's tree), same scripts: UEF 37 ok, 10 failed; Aeon with
    drones 33 ok, 12 failed. The commander alone gave the button with count 1 and the picture `colour 00000000`.
    Each count was one too many, and the Fatboy was an idle factory.
  - In `tools/reforged_tests.ps1`'s own game (three armies, through `work/panels/run.ps1 -ThreeArmies`,
    `work/panels/runs/batch3b`): idle_engineers 47 ok, 0 failed; reforged_hotkeys 112 ok and 17 ok in Vanilla,
    reforged_qol 43 ok, reforged_features 36 ok and the 1 known miss, all on the fixed engine.
  - In the hidden live window (`MOHO64UI_HIDDEN_WINDOW=1`, never shown; `work/panels/runs/batch2`): before, on ui-50
    as it is, 37 ok, 10 failed, the same faults. After: UEF at 100% and 200% 47 ok each; Cybran with drones 45 ok;
    Aeon at 200% and Seraphim at 100% 40 ok each; 0 failed in all.
  - Pictures: `work/panels/shots/before/avatars-uef-commander-alone-1.png` shows the reported black square with "1"
    under the commander's portrait. `work/panels/shots/after/avatars-<faction>-<step>-<scale>.png` (20 pictures:
    commander-alone, engineers, engineers-list, factories) show no button for the commander alone, then the
    engineer pictures and the factory picture. At 200% the pictures are in the interface's own 960 x 540 units.
- **Not covered:**
  - A visible or full-screen window (pictures from the hidden live window), online sessions, other graphics cards.
  - A UEF commander's own pod (UEA0001 from the UEF's pod upgrade): only the lobby's drones were tested. They use
    the same unit and the same AssistCommander order.
  - `GetArmyAvatars`: ours takes COMMAND units. The original reads a blueprint field (+0x1F4 > 0). Not compared; no
    fault seen.

### Game fix 41: a wreck, a rock or a tree reclaimed by pointing at what is drawn (2026-12-09, in build ui-51, the release engine `4fff6661`; the patch `work/reclaim/hover.patch`)

A player's report on ui-50 (a player): "it's still quite difficult to target wreckage in order to start reclaiming
it. I mean having the reclaim icon automatically appear in place of the mouse cursor when I hover over a reclaimable
object, so that I can collect it right away".

- **When:** with an engineer or a commander selected, the pointer over a wreck (any size, from any height or angle),
  over a single tree's trunk, or over a rock's top or sides. Big tree groups worked, since their box on the ground is
  large.
- **What was wrong:** the cursor (`GetRightMouseButtonOrder`) and the right click both took the point of the ground
  under the pointer and asked the simulation for a prop whose box lay within 4 pixels of it there
  (`CanReclaimAtPlace`, `MapUnitsOf(4)`). A wreck's box in the simulation is the default wreck blueprint's 0.3 x 0.5,
  times its unit's draw scale (0.07 for a Mech Marine, 0.02 to 0.04 units across). So only the few pixels round the
  middle of the wreck's place on the ground counted. Anything that stands up from the ground (a hull, a trunk) puts
  the ground under the pointer behind it. Every build up to ui-50 has it.
- **The fix** (marked `[reclaimhover]`):
  - A new pick of the drawn props (`render/prop_pick.cpp`, `World::PropAt`; through `WorldPicture`, `WorldSource`,
    the interface-scale wrapper and the game session's picture).
  - The line of sight through the pointer is tested against each prop's model box as the picture places it: a
    wreck's box in its unit's pose, grown by 4 pixels, nearest the eye first. A box the line passes through wins over
    one it only comes near.
  - Only the simulation's props are tested: the map's own (not the render-only decor) and those made in the game. A
    wreck held back as unseen is not in the picture, so it is not found. A prop smaller than the model renderer draws
    (1.5 pixels) is not found either.
  - The prop found is given back by its own place. The interface then asks the simulation which prop stands there
    (`kDrawnPropWithin` 0.25), so the simulation's choice stays the game's.
  - The cursor, the right click and the Reclaim order's left click (`IssueLeftOrder`) try the drawn prop first, then
    the ground test as before.
  - `SelectionCanReclaim` is asked first. With no builder selected nothing is asked, so nothing changes: a tank still
    moves, and nothing selected still gives no order.
  - A living unit under the pointer still wins, as before (the unit test comes first).
- **Test** (`ui/tests/reclaim_hover.lua`, new; needs the hidden live window, `TestSpawn` and the test-only
  `work/reclaim/test_callbacks.lua`):
  - Three tanks' wrecks of three sizes (UEF T1 and T2 tanks, a Seraphim T3 tank) on clear ground near the commander,
    an engineer selected.
  - Six views: close and low, close from above, middle low and steep, far and far turned. In each, 8 points of each
    wreck's shape are looked at (its middle, sides, ends and top, two low corners), as the cursor's script asks
    (`GetRightMouseButtonOrder`) and as the cursor shows. Every point must give Reclaim and the reclaim cursor.
  - A right click on the wreck's side gives the engineer a Reclaim order aimed at that wreck. Clear ground beside it
    still gives a move.
  - Our tank standing on a wreck still gives its own order (guard). A tank selected over a wreck still moves.
    Nothing selected still gives no order.
  - The same six views over three single trees (tree groups near the start broken by `TestBreakTrees`, 3 points up
    each trunk) and the three biggest rocks near the start (8 points each).
  - Run at interface scale 100% (1920x1080) and 200% (the view 960x540 in layout units).
- **Checked** in the hidden live window on this PC (Ryzen 7 7700X, RTX 3080), Seton's Clutch (SCMP_009), a scratch
  profile, ui-50's scripts:
  - Unfixed, the engine `9669EE26` (build-dev50): 18 ok, 28 failed. Per view: wrecks 0, 1, 0, 1, 4 and 3 of 24
    points; single trees 0, 4, 2, 3, 3 and 3 of 9; rocks 15 or 16 of 16 (rocks mostly worked). A right click on the
    wreck's side gave the engineer a Move.
  - Fixed, the engine `8E959F53` (work/reclaim/src = src-ui50 with both patches, the dev configuration): 46 ok,
    0 failed at interface scale 100% (1920x1080) and 200% (the view 960x540). Every view gave 24 of 24, 9 of 9 and
    16 of 16. The right click gave Reclaim aimed at that wreck.
  - The same build: `reforged_qol.lua` 41 ok, 0 failed; `reforged_hotkeys.lua` 112 ok, 0 failed; `box_select.lua`
    5 ok, 0 failed (hidden window, 1600x900).
  - The simulation: identical. `tools/ai_ladder/crash_soak.ps1 -Fp` on Seton's Clutch, seed 31, 8 Reforged AIs,
    12,000 ticks with the world's picture, in both beat orders. The engine `9669EE26` with src-ui50's scripts
    against `8E959F53` with the fixed ones: 12,002 of 12,002 fingerprint lines equal in each order (the last
    totals `54c5777ae8a42c71` parallel, `d62bdebfff8f11a8` original). The AI and army log lines are equal too (1,538
    and 1,559). Only the unhashed `lua=` field (the sim's Lua heap in KB, kept out of the total by
    `src/sim/fingerprint.h`) differs, by 1 KB at 241 and 224 beats. Its object serial is equal at every beat. The same run proves both fixes (one build has both).
- **Not covered:** the minimap and the second view of a split screen still use the ground test. A posed wreck's box
  is its model's rest-pose bounds. A visible or full-screen window, other graphics cards, online sessions.

### Game fix 42: the reclaim labels no longer slow the game (2026-12-09, in build ui-51, the release engine `4fff6661`; the patch `work/reclaim/overlay.patch`)

A player's report on ui-50 (a player): "Pressing and holding the Ctrl+Shift key combination (which displays the amount
of reclaimable matter) causes a significant drop in performance".

- **When:** holding Ctrl and Shift (or the labels always on) on a map with many props in view: a forest whose tree
  groups have broken into single trees, or a battlefield of a few hundred wrecks. Also a hitch of 0.2 to 0.5 s each
  time the keys go down. Game fix 22's labels (ui-30) and every build since have it.
- **What was wrong** (measured with an instrumented copy of the module, `work/reclaim/snap-diag`):
  - Which props share a label was worked out ten times a second. It was also worked out at every beat that told of
    any prop change anywhere, so once frames were slow it ran every frame.
  - Each working-out made a group for every prop in view when close up (5,006 groups over the broken forest, 9,275
    over the wrecks). It then asked the view where each group was on the screen.
  - Each `view:Project` cost 37 us. The engine gathered the picture's views again for every call (`GatherViews`
    walks every control of the interface). So one working-out took 250 to 500 ms, of which projection was 244 to
    491 ms.
  - Every frame, all 150 labels were also projected and moved again, and their boxes' layout functions run again:
    8 to 13 ms a frame.
  - Found after the first three parts below: with the camera moving, the labels still cost 2 to 3.5 ms a frame. The
    interface's painter replays every command of the frame for each region it paints again. Labels moving with the
    camera make some 300 small regions, against the interface's thousands of commands. The engine's own fault, met
    by anything that moves in many places of the screen at once.
- **The fix**, in four parts:
  - The module (`ui/data/reforged/reclaimlabels.lua`, rewritten):
    - Every beat keeps a grid of the map up to date from what the simulation tells: cells of 16 with their props'
      count, mass and middle. Coarser squares (32 to 4096 across) are summed when first asked and kept until a prop
      under them changes.
    - Which props share a label is worked out only when the labels are shown, when the camera stops after moving,
      five times a second while it moves, and when a prop in the part looked at changes (at most twice a second).
      Standing still, nothing is worked out.
    - Each working-out looks at no more than 600 sums, and only at those inside the ground the view shows. Close up
      these are the props themselves, or squares of 2, 4 or 8 within the cells. Farther off they are the finest grid
      whose squares are at least 44 pixels on the screen.
    - The sums are then taken biggest first. Each joins a label within 44 pixels on the screen or gets its own, up
      to 150 labels. Groups under 10 mass are dropped. So the biggest always shows, and small amounts merge or drop
      when zoomed out.
    - With an engine without the view's own labels (below), MAUI labels are used: made ahead, 10 every 0.05 s
      before the keys go down, used again, and moved only when the camera moved, on whole pixels.
  - The engine, `view:Project` (`ui/maui/worldview.cpp`, `ProjectPoint`, marked `[reclaimoverlay]`): it uses this
    frame's picture when that is already made for the camera as it is now and at the view's size, without gathering
    the views again (`PictureOfThisFrame`). The answer is the same. Only a view put up or taken down in the same
    frame after the picture was made is seen one frame later. 37.2 us a call before, 0.9 us after.
  - The engine, the view's own labels (`ui/maui/worldview.cpp`, `DrawWorldLabels`, new Lua methods
    `view:SetWorldLabels` and, for tests, `view:WorldLabelsDrawn`, marked `[reclaimoverlay]`): the module hands
    the labels over once per working-out (place and text). The view draws them every frame where their places are,
    in the look the MAUI labels had: the body font at 12, a box of `b4101410` 8 wider and 2 taller than the text,
    the text `ffb4e65a` with a black shadow. So nothing of the labels runs in Lua while the camera moves. They are
    drawn after the custom names and the economy overlay, under the view's child controls, and not in the photo
    mode.
  - The engine, the interface's painter (`ui/draw/recorder.cpp`, `IncrementalPainter::Paint`, marked
    `[reclaimoverlay]`): the interface is painted only where its drawing changed, in regions of 32-pixel tiles.
    Each region replayed every command of the frame. Labels moving with the camera make some 300 small regions
    against the interface's thousands of commands. Now each command's number is listed for each row of tiles it
    reaches, and a region replays only its rows' commands, in their order. The pixels are the same: a command left
    out would not reach the region (the dirty check below: 5,537 frames compared with a full redraw, 0 unlike).
- **Checked**, measured here: this PC (Ryzen 7 7700X, RTX 3080), the hidden live window at 1920x1080, the frame
  rate uncapped, a scratch profile, ui-50's scripts. Other builders' games ran on the PC at the same time, so the
  frame times drift between runs; each line's off and on are measured in turns.
  - The scenes (`ui/tests/reclaim_overlay_perf.lua`), on Seton's Clutch (SCMP_009, 1024x1024):
    - mapstart: 5,489 props told at the start;
    - trees: all 4,662 tree groups broken into single trees, 100,080 props;
    - wrecks: plus 600 UEF tank wrecks in a field of 20 by 30 near the commander, 100,599 props, 3,128 of them
      within 70 of the field's middle (33,659 mass).
  - Each at three zooms (55, 180, 600), the camera still and then panning (40 units a second, there and back).
  - 5 rounds of: 1.5 s off, the keys down, 1.5 s on, the keys up.
  - Frame times are the wall clock between frames (`moho64ui_WallSeconds` at each frame), not BENCH samples.
  - "On/off" is the frame rate with the labels over without them (median of the rounds; worst round in brackets).
  - Before: the engine `9669EE26` (build-dev50) with ui-50's module. After: the engine `8E959F53` with the new
    module.

    | scene, zoom, camera | before: on/off | after: on/off | before: frame off -> on (ms) | after: frame off -> on (ms) | keys down, the first 0.5 s's longest frame, before -> after (ms) | labels |
    |---|---|---|---|---|---|---|
    | mapstart close still | 1.002 (0.992) | 0.962 (0.956) | 20.0 -> 20.0 | 8.5 -> 8.5 | 32 -> 10 | 2 |
    | mapstart close moving | 1.012 (0.936) | 0.996 (0.974) | 18.6 -> 18.6 | 8.1 -> 8.1 | 28 -> 10 | 0 |
    | mapstart middle still | 0.968 (0.914) | 0.999 (0.930) | 18.6 -> 18.6 | 7.6 -> 7.6 | 37 -> 9 | 39 |
    | mapstart middle moving | 0.923 (0.899) | 1.020 (1.008) | 25.8 -> 28.2 | 7.6 -> 7.5 | 52 -> 9 | 38 |
    | mapstart far still | 1.015 (0.966) | 1.009 (0.984) | 27.5 -> 27.1 | 10.4 -> 10.3 | 64 -> 12 | 150 |
    | mapstart far moving | 0.833 (0.622) | 0.989 (0.963) | 23.5 -> 30.0 | 10.2 -> 10.1 | 59 -> 13 | 150 |
    | trees close still | 1.001 (0.921) | 0.987 (0.975) | 25.4 -> 26.0 | 7.3 -> 7.4 | 110 -> 9 | 5 |
    | trees close moving | 1.027 (0.978) | 1.004 (0.973) | 27.6 -> 26.9 | 7.3 -> 7.3 | 87 -> 9 | 2 |
    | trees middle still | **0.085** (0.080) | 1.000 (0.999) | 19.5 -> 230.7 | 8.2 -> 8.2 | 277 -> 10 | 81 |
    | trees middle moving | **0.131** (0.119) | 1.004 (0.973) | 26.4 -> 199.1 | 8.3 -> 8.4 | 339 -> 9 | 81 |
    | trees far still | 1.031 (0.865) | 0.984 (0.949) | 27.7 -> 29.9 | 10.6 -> 10.7 | 80 -> 13 | 150 |
    | trees far moving | 0.899 (0.582) | 0.989 (0.988) | 30.6 -> 34.2 | 10.4 -> 10.5 | 78 -> 14 | 150 |
    | wrecks close still | **0.135** (0.126) | 0.999 (0.995) | 19.7 -> 148.9 | 8.2 -> 8.2 | 179 -> 10 | 150 |
    | wrecks close moving | **0.078** (0.065) | 0.948 (0.937) | 12.3 -> 148.8 | 8.5 -> 9.0 | 189 -> 11 | 150 |
    | wrecks middle still | **0.045** (0.038) | 0.998 (0.984) | 17.9 -> 393.3 | 8.7 -> 8.7 | 391 -> 11 | 150 |
    | wrecks middle moving | **0.055** (0.041) | 0.945 (0.923) | 20.3 -> 382.6 | 8.7 -> 9.2 | 30 -> 11 | 150 |
    | wrecks far still | 1.039 (0.892) | 1.001 (0.999) | 18.9 -> 18.6 | 10.3 -> 10.3 | 61 -> 12 | 150 |
    | wrecks far moving | 0.763 (0.656) | 0.996 (0.984) | 19.1 -> 25.3 | 10.5 -> 10.5 | 62 -> 13 | 150 |

  - After: no scene costs more than 5.5% of the frame rate (worst: wrecks middle moving, 0.945). With the keys
    down, the first half second's longest frame is no longer than the off phases' (9 to 14 ms against 8 to 18). The
    labels' own showing takes 0.5 to 2.9 ms. A working-out takes 0.6 to 1.7 ms, from at most 600 sums.
  - In parts (the same scenes, engines between): with the new module alone on the old engine, the moving scenes
    ran at 0.41 to 0.65 of the frame rate without labels (its projections at 37 us). With `PictureOfThisFrame` and
    the view's own labels but not the painter's index (the engine `4C834E24`), moving over the wrecks ran at 0.70 to
    0.75. The painter's index brought it to 0.95.
  - `ui/tests/reclaim_overlay_bench.lua` on the final engine: `view:Project` 37.2 us before, 0.8 us after. 150 MAUI
    labels moved every frame: 15.4 ms a frame against 7.1 with none before the painter's index, 6.8 against 7.2
    after. 150 labels drawn by the view with the camera panning: 7.4 ms a frame against 6.8 without them.
  - The labels still show the right amounts (`ui/tests/reclaim_labels.lua`, new: 38 ok, 0 failed at 100% and at
    200%, and with `MOHO64UI_DIRTY_CHECK=1`: 5,537 frames compared with a full redraw, 0 unlike):
    - a big wreck alone gets its own label, written as its mass (756), where it is;
    - a field of 20 wrecks close up is labelled with exactly its mass (3,564);
    - at zooms 90, 260 and 600 the field's mass and the big wreck's are in the labels, each label where its props
      are (to a pixel) and written as its mass;
    - the labels follow the camera, none moved by the script;
    - standing still for 2 s, nothing is worked out again;
    - a new wreck in view gets its label within a second;
    - with 100,211 props, zooms 180 and 600: at most 150 labels, the biggest first, the field's and the wreck's mass
      in them;
    - let go, the labels go and the view draws none.
  - The same build: `reforged_qol.lua` 41/0, `reforged_hotkeys.lua` 112/0, `box_select.lua` 5/0,
    `reforged_features.lua` 37/0 (with and without the Reforged AI's `out.lua`), after one check was restated:
    - The check "from higher up, the props round them share fewer labels" counted labels within 40 of the wrecks,
      close up and at zoom 260. Close up, the view shows only part of that circle (275.7 mass in it against 493.7
      from higher up). So more labels came into view from higher up, though each holds more: 11 close, 13 at 260.
      ui-50 failed the same check without the AI too (36/1).
    - It now compares labels for the mass: 13 for 493.7 against 11 for 275.7 (`ui/tests/reforged_features.lua`,
      in the overlay patch).
  - The simulation: identical. `tools/ai_ladder/crash_soak.ps1 -Fp` on Seton's Clutch, seed 31, 8 Reforged AIs,
    12,000 ticks with the world's picture, in both beat orders. The engine `9669EE26` with src-ui50's scripts
    against `8E959F53` with the fixed ones: 12,002 of 12,002 fingerprint lines equal in each order (the last
    totals `54c5777ae8a42c71` parallel, `d62bdebfff8f11a8` original). The AI and army log lines are equal too (1,538
    and 1,559). Only the unhashed `lua=` field (the sim's Lua heap in KB, kept out of the total by
    `src/sim/fingerprint.h`) differs, by 1 KB at 241 and 224 beats. Its object serial is equal at every beat.
- **Not covered:**
  - A visible or full-screen window, 4K, other graphics cards. The perf scenes ran at interface scale 100% only (the
    labels test at 200% too).
  - The panning speed was one (40 units a second). Zooming while the keys are held was not measured.
  - The labels are drawn in the main world view only, as before. Not in the second view of a split screen, nor in
    the photo mode.
  - The labels test does not fail on the unfixed build in a useful way: it needs the module's new `Laid` (the
    unfixed build's numbers are in the table instead).
  - Each patch alone was applied to a fresh src-ui50 but not built alone; the build measured has both.

### The main menu's Skirmish opens its lobby again (2026-12-09, in build ui-51, the release engine `4fff6661`; scripts only, two stock hooks)

Found from the flow-field test copy: the game's own main menu, Skirmish, opened no lobby on the original game's
scripts (the same with the live ui-50; unseen because battles start from the launcher's lobby, which never loads the
game's lobby module). Two causes, both in our interface hooks for the original's scripts (`ui/data/stock/hook`):

- **The lobby module did not load:** `lua/ui/lobby/lobby.lua` (our hook) wrapped `GetAIPlayerData`, which the original
  game's lobby has not, so the import stopped with "access to nonexistent global variable GetAIPlayerData" and
  Skirmish did nothing. The wrapped block is the old FA-Remaster "Remastered AI" settings dialog, which nothing
  offers now. It now runs only `if rawget(getfenv(1), 'GetAIPlayerData')` (`[menu-skirmish]`). The hook has been the
  same since at least ui-41's snapshot.
- **The host's setup was cut short:** the original lobby's `UpdateGame` ends with `lobbyComm:UpdateSteamLobby{...}`
  (`lua/ui/lobby/lobby.lua` 1061 of the original's scripts), which our engine's lobby has not; each call failed and cut
  short its caller. A new hook `lua/ui/lobby/lobbycomm.lua` gives `LobbyComm` an empty `UpdateSteamLobby` (with
  `rawset`: a class takes no new field once defined, `class.lua` 273). There is no Steam lobby list; the launcher
  lists games.
- **Tests** (new, `ui/tests/lobby_import.lua`: the lobby module loads and has its entry points; `ui/tests/lobby_open.lua`:
  `CreateLobby` and `HostGame` as the original's `ButtonSkirmish` does them, `lua/ui/menus/main.lua` 909-922): first
  proven in the flow-field copy (4 ok and 2 ok); the counts on ui-51 are in the ui-51 row above.
- Nothing the simulation reads changed: these are interface scripts.

### Game fix 43: the Fatboy's model a player's choice, the original's by default (2026-12-09, in build ui-51, the release engine `4fff6661`; the patch `work/fatboy/fatboy.patch`)

Requested: the Fatboy's community model made each player's own choice, the original's model by default, since many players prefer the original. Since ui-46 every
player saw the community-made Fatboy by mochegonni (data/art, mounted at `/` in front of the game's files), and the
simulation posed its skeleton too. Now each player chooses it for his own picture, and the game itself is the
original's again.

- **When:** every game, replay and saved game with a Fatboy (uel0401), from ui-46 to ui-50.
- **What was wrong:** the community model was not a look but a replacement: its files shadowed the game's own
  `/units/uel0401/*`, so the simulation read its skeleton (the muzzles, the build bone, the build animation's bones)
  and every player had to see it. A toggle on that layout would have split the simulation between players.
- **The fix** (marked `[fatboychoice]`):
  - **Where the files are** (`src/script/mount.cpp`): data/art is mounted at `/reforged-art`, where it shadows none of
    the game's files. The simulation reads the original Fatboy from the player's own install again, through the
    game's own mounts, as before ui-46; no file moved on disk. The identity check (`ui/user/identity.cpp`) leaves
    `/reforged-art/` out, as it does `/moho64ui/`.
  - **Which units** (`data/art/display_models.bp`, new): a table the renderer reads. Each entry names a unit, the option
    that turns it on and its folder; only the Fatboy is in it now. Nothing of it is read while no option is on.
  - **How it is drawn** (`render/models.cpp`, `models.h`): a unit whose option is on is built from the folder's files of
    the same names (its meshes and textures; no remaster, lamps or LabVisuals of it). Its model keeps the game's
    skeleton beside the drawn one (`Model::simBones`). The drawn skeleton must list the game's bones first, with the
    same names, order and parents; otherwise the unit is drawn as its own and a warning is logged. The Fatboy's lists
    82 of 82.
  - **How it moves** (`render/display_models.cpp`, `.h`, new): each frame, after `SimFrames::FrameAt` and before
    anything reads the frame, each display unit's bone poses (the game skeleton's, as the simulation gives them) are
    carried over to the drawn skeleton. Each bone gets the game bone's turn from its rest, and its own move against
    its parent. Bone numbers stay the same, so effects, hidden bones, pick boxes and selection marks follow the drawn
    model. A wreck's pose is carried over the same way (`render/world.cpp`, `TakeWreckPose`).
  - **When** (`render/world_picture.cpp`, `ui/app/game_session.cpp`): the choice is given to each world as it is made:
    a map's opening, the loading thread's world, the warm frames' beat, a world remade after a lost graphics device
    (which keeps the lost world's choice), and the menu flight's world taken over by a game (only where it draws the
    same). A Vanilla game draws every unit as the game's own.
  - **The row** (`ui/data/stock/hook/lua/options/options.lua`, a self-contained block): Options, Video, **Fatboy
    Model**: Original (the default) or Community (by mochegonni). It is kept in the profile and applies from the next
    game or map. Not offered in a Vanilla game. It sends the console's `reforged_display_model fatboy 0|1`
    (`ui/user/keymap.cpp`, `LookSettings::displayModels`; `moho64ui_Looks().displayModels` for tests).
- **The shells under Community:** they start at the simulation's muzzles, which are the original's. The drawn barrel
  tips are elsewhere: the main guns by 0.62 to 1.07 world units (about one barrel length: the community barrel is
  0.93 long, the original's 0.78), the anti-air by 0.28 to 0.49, the torpedoes by 0.39. The riot guns are off by 5.9
  to 6.7 units, most of the hull's length (SizeZ 8): the community model has them at the front, the original at the
  hull's sides. Muzzle flashes and smoke are drawn at the drawn tips (they are attached to bones). Not mended here. A
  drawing-only mend is possible: the frame's shell would keep its launcher's id and muzzle bone, and the picture would
  move each new shell by the drawn tip's offset from the simulation's, fading out over about 0.3 s.
- **Test switch:** none new. The hidden live window of game fix 36 (`MOHO64UI_HIDDEN_WINDOW=1`) is used. The proofs'
  test-only battle (`work/fatboy/tools/battle_sim.lua`, game option `FatboyBattle`) is not part of the build.
- **Checked** (measured here on an RTX 3080, SCMP_009; the engine `F2F7BEFA` built from `work/fatboy/src`, the
  scripts `work/fatboy/snap` = snap-rel50 with this options.lua; for comparison ui-50's `build-dev50` engine
  `9669EE26`):
  - **The same Fatboy game under each setting.** A test-only battle (seed 7, 1,800 ticks): one Fatboy firing all its
    weapons (204 main-gun, 30 riot, 158 anti-air and 16 torpedo shells), one in the sea, one half built, one killed
    into a wreck. Original and Community in the hidden window: 1,811 of 1,811 beat fingerprints equal, their lua part
    too. Headless, Original, Community and the ui-50 engine without data/art (the files as before ui-46): 1,807 of
    1,807 equal. The 36 muzzle places the simulation logged are the same in all three.
  - **ui-50 as shipped**, with data/art mounted at `/`, parts from tick 50 (50 of 1,807 equal), when the Fatboy's
    factory starts. Its muzzles are up to 6.5 units elsewhere: ui-46 to ui-50 simulated the community skeleton.
  - **The replay.** The Original game's replay, watched with Original and with Community: 180 of 180 state lines
    equal to the live game's.
  - **A game without a Fatboy.** 8 adaptive AIs, seed 31, 6,000 ticks, headless: this engine with Community, against
    ui-50's `9669EE26` with snap-rel50: 6,007 of 6,007 equal.
  - **The new `ui/tests/fatboy_choice.lua`:** 29 ok, 0 failed with Community and with Original (hidden window, with
    the box part); 12 ok, 0 failed in Vanilla (no row; the profile set to Community).
  - **The log.** With Community it says `render: display models: uel0401 drawn from /reforged-art/units/uel0401
    (option fatboy; 82 bones, the game's 82)`. With Original, and in Vanilla, no such line: nothing of the community
    model is read.
  - **Pictures** (hidden window, the replay held at each scene's tick, 3 zooms): standing (shield bubble, selection
    marks, shadow), turrets turned and firing, half built in the build-up effect, the wreck, and the strategic icons
    at the far zoom. Each is right under each setting.
  - **Existing tests:** reforged_qol 41 ok, 0 failed; reforged_hotkeys 112 ok, 0 failed (Vanilla 17 ok, 0 failed);
    box_select 5 ok, 0 failed with each setting.
- **Not covered:**
  - Saved games were not run. A save holds the simulation, which no longer reads the community files.
  - Replays and saves from ui-46 to ui-50 with a Fatboy in them play out differently on ui-51, because their
    simulation used the community skeleton. Those without a Fatboy are the same.
  - The release engine (`REFORGED_RELEASE`) was not built. The change has no `#if` of its own.
  - Online sessions, a visible window, other graphics cards.
  - The unit view's picture is the game's 2D icon, the same under both settings.
  - The community folder's `uel0401_aactivate.sca` is no longer used: the drawn model follows the game's own
    animation through the simulation's skeleton.
  - The shells' starts under Community (above).

### The Reforged AI back, as round 17 step 2a left it (2026-12-09, in build ui-51; scripts only)

The Reforged AI was out of the builds from ui-48 to ui-50 (`ui/data/reforged/out.lua`: every Reforged seat played the
game's own AI of about its strength, and no AI took over a player who dropped). ui-51 brings it back as round 17 step
2a left it, the snapshot that step's last matrix judged (`snap-r17a5`):

- **Removed:** `ui/data/reforged/out.lua`. The lobby lists the four Reforged levels first again, then the game's own
  AIs (`ui/data/stock/hook/lua/ui/lobby/aitypes.lua`, unchanged), and the online lobby option "When a player leaves"
  hands a dropped player's army to the AI again.
- **The AI's scripts, as that snapshot has them:** `ui/data/reforged/ai.lua`, `command.lua`, `commander.lua` and
  `eco/` (`board`, `defence`, `expand`, `factories`, `live`, `plan`, `power`, `reclaim`, `safety`, `siege`, `stall`,
  `upgrades`, and the new `hold.lua` and `plan_data10r.lua`). Among round 17's changes in them:
  - round 17's smoothness shifts (`r17Timing`, `r17Large`, `r17Quiet`, `r17NavalReach`);
  - every level picks a unit for its role (`r17Picks`: the cheapest full engineer of a tier, the toughest tank for
    its mass, never a unit whose weapon is its own death, a bomber before a gunship, the cheapest experimental);
  - Advanced and Extreme: a raid group picks its target again only every few steps, at most 3 groups a step
    (`r17Raid`), and what was built and never switched on is on (generators away from the attacked side, a chain of
    free mass points, the first tier-2 land factory by its own rules, strong points, the navy and its anti-air,
    missile defences, launcher volleys, experimentals, radar, tier-3 by the clock, points over water).
- **Three hooks of the game's own scripts** (`data/fixes-stock`, the simulation's layer; they run in every game):
  - `hook/lua/sim/Unit.lua`: no build effects start on a unit already destroyed. An engineer paused on a structure
    that decays meanwhile and then unpaused raised "Invalid target set in IssueGuard" (`effectutilities.lua` 445, the
    Cybran build bots) or "Game object has been destroyed" (165, the UEF beams).
  - `hook/lua/effectutilities.lua`: the Aeon and Seraphim factory build effects' threads end with the factory's own
    effects bag ("Game object has been destroyed" in `SetSpeed`, lines 590 and 665).
  - `hook/lua/ai/aiattackutilities.lua`: the classic AI's engineer asks for transports for a platoon that no longer
    exists ("Attempt to set attribute 'MovementLayer' on nil", line 952); it now gets none, and its build loop's own
    check ends the thread.
  - Where the original would raise no error, each plays as before. In the round's matrix of 75 games the game's own
    scripts raised 29 errors before them and 0 after.
- **The engine side** is ui-50's: `src/sim` is the same in the source and in the ui-51 tree (only `script/mount.cpp`
  differs, from game fix 43), so the AI's C++ part (`src/sim/reforged_ai.cpp`) is the one the snapshot was tested with.

### The flow-field testing option: Pathfinding in Skirmish (2026-12-09, in build ui-52, the release engine `c848a78a`; a frozen copy of the source, `work/flowfield/rel51/src`)

A player's choice in Skirmish only, under Performance → **Pathfinding**: **Classic** (the default; the original game's
path searches, one unit at a time) or **Flow Fields (experimental)**: a group move of 8 or more units shares one flow
field over the map's sectors, so a big army starts moving at once and gets through crowds better.

- **The engine** (`src/sim/flowfield.cpp`, `flowfield.h` new; `landnav`, `motion`, `commands`, `build`, `sim`,
  `replay`, `fingerprint`, `ui/app/game_session.cpp`): the game option `ReforgedPathing` (`classic` / `flowfield`)
  picks the pathing when a game starts. The engine stamps the flow-field version (2) into the game's record itself, so
  a replay or a saved game made with another flow-field version is refused with a plain sentence rather than played
  differently. A classic game runs ui-51's code: every beat's fingerprint equal to ui-51's.
- **Where it plays classic anyway**, each with one line in the game's log:
  - with Simulation set to Classic (one core, the original beat order): "flow fields need the parallel (multi-core)
    simulation; this game plays classic pathfinding";
  - in a game whose recorded setup has more than one human army (online and LAN games): "flow fields are offered in
    single-player games only ...". Decided from the recorded setup only, so the same on every PC and in a replay.
- **The release engine** has none of the flow-field test switches: under `REFORGED_RELEASE` the `MOHO64_FLOW_*` and
  `MOHO64_PATHING` switches, the flow statistics, the beat file and the fingerprint's navigator part are compiled
  out. A game played with every switch set is the same game as one without.
- **The lobby:** the launcher 0.17.1 offers the option on its Skirmish page only (not in Vanilla mode, not in an
  online lobby, and an online battle's setup never carries it). The game's own main-menu Skirmish lobby offers it
  in a single-player lobby only (`HostGame(..., inSinglePlayer)`), and a new single-player lobby starts at Classic.
- **Checked:** classic equal to ui-51's build beat for beat (march 12,048 ticks, formcross 12,043, a player's
  replay 24,324, a ui-51 AI replay 9,833; and 4 classic AIs on SCMP_009 to 6,000 ticks on the live ui-51 and the
  staged ui-52, 6,002 of 6,002 lines); flow fields the same game at 16 threads and at 1 and with shuffled turns;
  two humans asking for flow fields play the classic game exactly; a battle started from the launcher with Flow
  Fields plays flow fields (its first flow path at tick 4,171 in an 8-army game on Seton's Clutch), with Classic
  plays classic, with one core plays classic with its line; the Reforged AI against itself, 4 games on flow fields and
  the same 4 on classic to 20:00 (1v1, 2v2 and a four-army free for all on SCMP_007 and SCMP_009): no crash, stall or
  AI error.

### The main menu's Skirmish lobby: its Game Options mended (2026-12-09, in build ui-52; scripts only, the stock hooks `ui/lobby/lobbyOptions.lua` and `ui/help/tooltips.lua`)

On ui-51 the game's own main-menu Skirmish lobby could not change its Reforged and Remastered options. The stock
dialog saves a changed option's choice under its `pref` (`Prefs.SetToCurrentProfile(option.pref, index)`), and eight
options had none: Time of Day, Length of Day, Weather, Map Edge, Simulation Order, Share on Defeat, Engineering
Drones and Watch after Defeat. Its OK stopped with "table index is nil" (prefs.lua line 98) before the option was
set. Length of Day's values were plain text, where the dialog needs tables, so the dialog itself stopped in
mapselect.lua (line 583) when it was made.

- Each of the eight has a pref (`Lobby_Remaster_Day_Start` and so on) and a tooltip; Length of Day's values are
  tables (5 to 120 minutes and Time Stands Still), its default 20 minutes, the engine's own default.
- As for the original game's options, the lobby remembers a choice as the next lobby's default. Pathfinding is the
  exception: every new Skirmish starts at Classic.
- **Checked** by a front-end test that makes the real dialog and changes every option through it
  (`work/flowfield/rel51/tests/lobby_prefs.lua`): on the live ui-51 43 ok and 10 failed (the eight options' OK, the
  dialog made 0 of 19 times, Length of Day never set); on ui-52 84 ok and 0 failed (the dialog made 20 of 20 times,
  all 20 options changed and kept). A classic game is the same as before the fix (6,002 of 6,002 lines).

### Game fix 44: a mod's own sounds (2026-12-10, in build ui-53, the release engine `40980a7f`; the patch `work/total-mayhem/engine.patch`)

The original game's sound engine looks for a sound bank in `/sounds` (and the language's voices) only. A mod that
brings its own banks, as Total Mayhem does (`sounds/TM_*.xsb` and `.xwb`, `TMMM_*`), was never heard where it uses
them: the cues stayed silent and the game logged "no such sound bank" once for each bank.

- **The fix** (`ui/sound/sound_system.cpp`, `SoundSystem::Find`): a bank not found in `/sounds` or the voices is
  looked for in each mod's own folder, `/mods/<mod>/sounds/<file>`, name case ignored. It is looked for once, at the
  bank's first cue (the engine keeps what it found, or that nothing was). Where two mods hold a bank of the same name,
  the first in sorted order is used. The game's own banks are found first, as before, so no mod can replace one.
- **The interface's sound only:** nothing of the simulation reads it, so a game plays the same with or without it.
- **Checked:**
  - the same game as ui-52 beat for beat: an 8-AI sandbox game with the world drawn on SCMP_009 (12,000 beats) and
    4 AIs on SCMP_009 (6,000 beats); every beat's state equal, the Lua heap figures aside as always;
  - the release checks as for ui-52;
  - the Total Mayhem edition's load test, in Reforged and in Vanilla mode: 205 of its units made, 762 weapons, 0
    script errors, **0 "no such sound bank" warnings** (22 on ui-52's engine), 526 cues played (458 before).

### Game fix 45: Aeon buildings rise out of their pool while they are built (2026-12-10, in build ui-54, the release engine `3db56b8b`; drawing only; the patch `work/rep1210/engine/aeon-build.patch`, part of `work/rep1210/engine/engine.patch`)

A player's picture showed Aeon buildings with no build animation. The original game's own script already sinks an Aeon
building by its height and raises it out of its pool (a slider on the root bone, `CreateAeonBuildBaseThread` and
`CreateAeonFactoryBuildingEffects`), and that pose reaches the renderer through the bones. Our mesh shader sank the
building a second time, and so did the build site's box, so it stayed hidden in the pool until 70 to 85% built. The pool
itself stood still, where the original's slides its texture.

- **The fix** (`render/mesh_renderer.cpp`, `render/build_effects.cpp`): the second sinking is gone from the shader and
  the site box; the original's three-quarter scale at the start is kept. The pool's textures slide (x -0.02, y +0.042 a
  second; the original slides them by ticks, and a tick taken as a tenth of a second is an inference). The other
  factions and the modern look are unchanged.
- **Drawing only:** nothing of the simulation reads it.
- **Checked:** pictures of each faction's tech 1 land factory, a tank, and for the Aeon an extractor and a power generator,
  at 3, 15, 30, 50, 70, 85 and 97% built, in a window never shown, before and after (82 each): before, nothing of the Aeon
  factory showed until about 70%; after, it rises through a moving pool from 3%. The other factions' pictures unchanged. On
  the integrated ui-54 (its development exe, the same tree): the Aeon factory and extractor at 3, 50 and 85% as after.

### Game fix 46: SACUs assist a factory or a building (2026-12-10, in build ui-54, the release engine `3db56b8b`; the simulation; the patch `work/rep1210/engine/sacu-assist.patch`, part of `work/rep1210/engine/engine.patch`)

A player reported that support commanders selected together don't assist. In fact no SACU assisted a factory or a
finished building on ui-53, alone or in a group. The four SACUs (UEL0301, UAL0301, URL0301, XSL0301) are rebuilders in
their blueprints. On a right click on a structure the interface gives a rebuilder, as the original game does, a Guard of
the structure's place with no unit, and the simulation's assist search (`SelectAssistOrCaptureCandidateUnit`) skipped
every candidate for a rebuilder. Engineer and commander targets and sites under construction took other paths and
worked. Not the flow-field code: guard and repair walks are per unit.

- **The fix** (`src/sim/build.cpp`, new `StandsOn`): for a rebuilder, the assist search takes the structure standing on
  the guarded place and treats it as any guard target: it assists that structure's building or repair, or its current
  work. Rebuilding a lost structure is still not carried out (as on ui-53). `ui/user/user_units.cpp`: a comment only.
- **Games that change:** a SACU holding a Guard of a structure now assists or repairs it. The Reforged AI never uses SACUs
  as builders; a classic AI that has SACUs guard structures plays differently from ui-53 from that moment.
- **Checked** (`work/rep1210/engine/tests/sacu_assist.lua`: a real right click, one SACU alone and a mixed group of 8 of
  all four factions, probes every 2 s): factory alone 0/1 -> 1/1, group 0/8 -> 8/8, in all 8 mixes (classic or flow-field
  pathfinding, multi-core or classic simulation, Reforged or Vanilla); assisting a building engineer or a site
  unchanged. 12 SACUs on a factory: the factory made 10 units in 40 s against 3. A commander target: the same as before,
  832 probe lines. On the integrated ui-54 (the release exe): a group of 4 UEF SACUs 4/4 and one alone 1/1, a mixed group
  of 8 8/8 and one alone 1/1, each in two mixes (multi-core, Reforged, classic pathing; one core, Vanilla, flow fields).

### Game fix 47: a slide manipulator knows when it is destroyed (2026-12-10, in build ui-54, the release engine `3db56b8b`; the simulation; the patch `work/rep1210/engine/slider-beendestroyed.patch`, part of `work/rep1210/engine/engine.patch`)

`CSlideManipulator:BeenDestroyed()` was the chain's stub and always answered false. It now answers true after
`Destroy()` and once its unit is gone (`src/sim/combat.cpp`). The only stock callers are the Seraphim factory's build
effect (`effectutilities.lua` lines 664 and 670), which no longer calls `SetSpeed` or `Destroy` on a slider that has
died. Checked by a probe: before Destroy false, after true; 82 ticks after its unit was killed, true.

### Game fix 48: strategic icons grow with the screen, up to 300%, drawn sharp (2026-12-10, in build ui-54, the release engine `3db56b8b`; the patch `work/rep1210/icons/engine.patch` + the Options row in `work/rep1210/icons/scripts.patch`)

A player reported strategic icons too small, worse on big screens. The size was the larger of the Options value and a
whole-number screen factor (`max(1, option, floor(h/1080 + 0.25))`), so on a 4K screen 100% to 200% all drew the same,
a 1440-line screen drew icons at 1080p's pixel count, and the row stopped at 200%. At 125% and 175% some icon pixels were
doubled and others not, so icons flickered while the view panned.

- **The fix** (`render/icons.cpp`, `render/icons.h`, `render/world.cpp`, `ui/app/game_session.cpp`): the size is
  screen x option, the option 100% to 400%, the screen part smooth (`max(1, h/1080, floor(h/1080 + 0.25))`: 1440 lines
  1.33, 4K 2, never smaller than ui-53 at 100%). Health bars use `max(screen, min(option, 2))`. A sharp scaling filter:
  whole sizes sample as before; fractional sizes keep each icon pixel flat and blend only the seams, the army colour
  first. Icons and bars snap to whole pixels. The click area grows with the icon.
- **Options:** Interface, Strategic Icon Size gains 250% and 300%, with a new tip (`options.lua`).
- **Drawing only:** a classic 4-AI game is the same as ui-53's beat for beat.
- **Checked** (`ui/tests/icon_sizes.lua`, a window never shown, the reference icon measured in the pictures): 1080p 100%
  13x16 (as before), 300% 39x48; 1440 lines 100% 13x16 -> 17x21, 150% 19x24 -> 26x32; 4K 100% 26x32 (as before), 150%
  26x32 -> 39x48, 200% 26x32 -> 52x64, 300% 78x96. On the integrated ui-54 (its development exe): 5 of 5 at 1080p, 1440p
  and 4K (100% draws 1, 1.33 and 2 icon pixels a pixel).

### Game fix 49: the Stop key stops (2026-12-10, in build ui-54; scripts only, `ui/data/stock/hook/lua/keymap/keyactions.lua`; part of `work/rep1210/icons/scripts.patch`)

The game's own Stop key runs the console command `IssueCommand Stop`, which our engine does not have ("console command
not built"), so S in the Original preset and Alt+S in Reforged (Alt) stopped nothing on ui-53. `stop` and `shift_stop`
now run `UI_Lua IssueCommand("Stop")`, in every preset and in Vanilla's map too.

### A fourth hotkey preset: Hotbuild (2026-12-10, in build ui-54; scripts only; `work/rep1210/icons/scripts.patch`)

A player asked for the classic hotbuild keyboard. Built from the published layout only: the layout's own keyboard
picture (the Internet Archive's copy of 2015-10-23) and published player documentation, never another project's code.
Named after the layout, without the other client's name, because the release scrub refuses that name.

- **Keys** (`ui/data/reforged/hotkeys.lua` preset `hotbuild`, the families in `ui/data/reforged/hotbuild.lua`): with
  engineers W factories, E intel, R shields, T missile defence, Y experimentals, S extractors, D fabricators, F power,
  G saved templates (new), H engineering station, X point defence, C anti-air, V torpedo defence, B artillery, N missile
  launchers, M upgrade. At a factory the rows are the tech levels: W to U tech 1, S to L tech 2, X to M tech 3; all 156
  mobile units of the twelve tech 3 factories and the gateway are on a key. Esc Stop, Tab Pause, Q Patrol, A Reclaim,
  Z Repeat build. A letter builds when the selection can build its family, else gives the letter's own order; Alt and
  the letter always gives the order; the same key again within 2 s is the next member; Shift keeps placing.
- Every family is in Key Bindings under two new headings and can be moved. Esc stops units only when nothing else wants
  Esc (`uimain.lua` keeps track of the dialog's handler).
- **Checked:** `ui/tests/reforged_hotkeys_layout.lua` 112 passed, 0 failed; the four presets' `ui/tests/reforged_hotkeys.lua`
  112 passed, 0 failed. On the integrated ui-54 the same, the second in the key map of a game without cheats: in a game
  with cheats on, the game's debug keys take Alt-T, N, D, B, V, A, Q and W over the Reforged (Alt) preset (game fix 50).

### Game fix 50: Cheats in Skirmish (2026-12-10, in build ui-54, the release engine `3db56b8b`; the patches `work/rep1210/lobby/patches/engine.patch` and `scripts.patch`)

A player asked for the game's cheat menu in Skirmish, to place experimentals for a video. On ui-53 the launcher had no
such option; with `CheatsEnabled` set by hand the debug keys were never mapped in a game the launcher starts (the
original maps them in its own lobby), the create-unit dialog spawned nothing (the console command `CreateUnit` was not
built), and nine of the game's sim cheats answered "Unknown sim command".

- **The game:** `ui/data/reforged/hotkeys.lua` `GameStart()`, called from `gamemain.lua`'s first update, lays the
  game's debug key map over the preset when the game has cheats on and is not a replay (and takes it away otherwise).
  The console command `CreateUnit <blueprint> [<army> [<x> <y>]]` (`ui/user/user_units.cpp`, `ui/user/keymap.cpp`,
  `ui/maui/worldview.cpp`, `ui/user/user_state.h`) places a unit where the mouse is. The sim cheats NoDamage,
  ai_InstaBuild, ai_FreeBuild, SallyShears, KillAll, DestroyAll, DamageUnit, ZeroExtraStorage and SimLua are built
  (`src/sim/sim.cpp`, `sim.h`, `damage.cpp`, `build.cpp`, `economy.cpp`, `intel.cpp`) under their original names, as
  commands in the game's stream (so replays keep them), carried out only in a game with cheats on; otherwise the
  game says "<player> is trying to cheat!".
- **The launcher** (0.18.1): a Game option Cheats in Skirmish, Off by default, for game builds from ui-54, in Reforged
  and Vanilla; its help names Alt+F2 and the keys. The Ready line says "cheats on". The game's own LAN lobby keeps its
  own Cheating option; its tooltip has the same help (`tooltips.lua`).
- **The keys:** in a game with cheats on, the debug keys take Alt-T, N, D, B, V, A, Q and W over the Reforged (Alt)
  preset's hotbuild keys, as the original game's own lobby maps them; every other game keeps the preset's.
- **Not built:** AI_RunOpponentAI (Alt+A), unit copy and paste, Purge, the renderer's debug keys. No console window:
  the commands are typed in the command palette (Ctrl+Shift+P).
- **Checked:** cheats on 22 of 22 (the debug keys, Alt+F2 at the mouse, a Galactic Colossus placed by a double click,
  another army's unit, Ctrl+Alt+B storage, Alt+T teleport, Alt+N damage and NoDamage, ai_FreeBuild, ai_InstaBuild,
  Ctrl+Alt+Z, Alt+Delete, DestroyAll, the single-key preset too); cheats off 13 of 13 (no debug keys, every cheat refused
  with "trying to cheat!").

### Game fix 51: an online game never has cheats (2026-12-10, in build ui-54, the release engine `3db56b8b`; `work/rep1210/lobby/patches/engine.patch`; and server 0.7.2, `work/rep1210/lobby/patches/server.patch`)

A setup call made by hand with `CheatsEnabled` "true" passed the server 0.7.1 and would have turned the cheats on for
every player of an online game (on ui-53 only BlingBling worked; ui-54 builds the rest).

- **The game** (`ui/app/game_session.cpp` `RefuseOnlineCheats`, `ui/net/gpgnet.cpp` `GpgNetLaunched`): in any game
  started with the launcher's link (`--gpgnet`: every online host, join, queue, rejoin and resume; never a Skirmish
  `--session` or the LAN lobby) the session's cheats byte is cleared and its `CheatsEnabled` is played as "false", with
  one log line. A setup without cheats is untouched byte for byte. `hotkeys.lua` drops the debug keys in any game
  without cheats.
- **The server** 0.7.2 (`server/src/setup.rs`): an online lobby's setup with `CheatsEnabled` other than "false" is
  refused ("Cheats are for Skirmish games only."). The launcher never sends it from an online lobby.
- **Checked** through a local server without the guard and `CheatsEnabled` true forced: host 19 of 19, join 19 of 19 (8
  cheat checks each refused), rejoin 13 of 13; host = join 254 beats, host = rejoin 1,222; Skirmish cheats on still
  22 of 22. The server's unit test refuses the setup.

### When a player leaves: A teammate takes over (2026-12-10, in build ui-54; the patches `work/rep1210/lobby/patches/engine.patch` and `scripts.patch`)

A third value of the lobby option `SC64AITakeover` (Reforged only): `teammate`. The AI stays the default.

- **The sim** (`data/fixes-stock/hook/lua/aibrain.lua`): when a player leaves, the allied human army with the lowest
  number that is not defeated or leaving and still holds its own player's command source gets the leaver's army as well
  (`SetCommandSource`); the army stays a human one. With no such teammate an AI takes over, as with "An AI takes over"
  (with the AI out, or in Vanilla, the game's own rule). A player who rejoins gets the army back (the teammate's source
  is taken off). A teammate who is defeated hands the armies they hold on, to the next teammate or the AI, before Share
  on defeat. New read-only `ReforgedArmySources` (`src/sim/sim.cpp`).
- **The interface:** `moho64ui_CommandedArmies()` (`ui/user/session_bindings.cpp`); notices and a "Your armies:" bar
  for two or more armies (`ui/data/reforged/hud.lua`), a click on an army's line in the score panel switches to it
  (`score.lua`), the view returns home when the army is handed back; `UserSync.lua` routes the notice.
- **The launcher** 0.18.1: the value "A teammate takes over" for game builds from ui-54, Reforged only; the help says how
  to switch armies.
- **Checked** on the real server and relay, two games on this PC: teams 28 of 28 (host), 11 of 11 (join), 11 of 11
  (rejoin): Bob left at tick 155, Alice took army 3 and ordered both armies, Bob rejoined at 405 and the view returned;
  host = join over 154 beats, host = rejoined over 1,122. No teammate (a free for all): the Reforged AI takes over, equal
  fingerprints. The default "An AI takes over" as ui-53. A holder defeated: 10 of 10 (the army goes on to the next
  teammate or the AI).

### Game fix 52: the LAN screen opens, and says why when it can't (2026-12-10, in build ui-54; scripts only; `work/rep1210/lan/scripts.patch`)

A player reported that LAN games didn't work: pressing LAN left only the main menu's animated background. The cause was
one
map the game can't read in either maps folder. The original's map listing stops at the first error it meets, and the
game list is built while the main menu hides, so the LAN screen never came. The same happened from the launcher's LAN
Host and from the game's own LAN button.

- **The fix** (scripts only, no engine change):
  - `stock/hook/lua/ui/maputil.lua` (new): `LoadScenario` and `IsScenarioPlayable` leave a map that can't be read out of
    the list, with one warning in the log naming it.
  - `stock/hook/lua/ui/lobby/gameselect.lua` (new): a stand-in for `InternalStartSteamDiscoveryService`, missing in our
    engine (it errored every time on ui-53); a profile without a name no longer stops the screen; the screen is built
    under `xpcall`: on a failure the half-built panel is removed, the menu comes back, and a box gives the reason.
  - `stock/hook/lua/ui/menus/main.lua`: the LAN button loads the LAN screen before the menu hides; the launcher's LAN
    start waits for the profile manager on a first run (ui-53 stopped at the main menu with "nonexistent global
    variable ButtonLAN"); the menu's Matchmaking button, which did nothing, shows a box that says where to play online.
  - `lua/lanscreen.lua` (new): the box "The LAN screen could not open: ...", shared by the others.
  - `stock/hook/lua/ui/lobby/lobbycomm.lua`: a port already in use gives a box ("Press Abort Connect, then host again
    with Auto Port ticked"); ui-53 sat on "Connecting..." without a word.
- **The launcher** 0.18.1: the LAN tab has a help card, "If a LAN game doesn't work" (a map that can't be read, the
  firewall, a VPN or a second network adapter, a port in use, Report a Problem).
- **Interface only:** nothing of the simulation reads it.
- **Checked** (two scratch copies of the game on this PC, headless, each with its own profile and Documents), the failure paths
  on ui-54: the LAN screen made to fail while it is built (5 checks), failing late (5), the map list failing (5), the port in use
  (3: the box), a profile with no name (4: hosting), a new player with no profile (4: the Profile Manager first, then
  the LAN screen), the game's own LAN button with three unreadable maps in the maps folder (3: the screen opens),
  Matchmaking (5: its box, the menu still there): 0 failed, the same counts as on the builder's copy; each was broken or
  silent on ui-53.

### Game fix 53: the LAN lobby's version check runs (2026-12-10, in build ui-54; scripts only; `work/rep1210/lan/scripts.patch`, `stock/hook/lua/ui/lobby/lobby.lua`)

Our lobby version check compares each player's copy of the game (the program, the game's code, our own scripts, and the
map and mods) with the host's, and the host's Launch refuses while one differs. It was written for another lobby and
never ran on the original game's lobby, which every LAN game has had since ui-29: it looked for a table of message types
the original doesn't have and left itself out with a warning, and at Launch it called a method the original's plain
tables don't have, an error after which the launch went on. So two different versions could start a LAN game together
and only fall out of step once it ran.

- **The fix** (`stock/hook/lua/ui/lobby/lobby.lua`): the check's two messages are taken by a wrapper of the lobby's
  `DataReceived`; the check sits in the lobby's own `TryLaunch`, so the Launch button, its click after a cancelled
  count-down and the observers question all pass through it; a player who comes during the count-down cancels it, so
  the check sees him before any launch; a joiner refuses a launch from a host that sent no version (an older copy
  hosting) or another one: it leaves the lobby and says why in a box, whose OK goes back to the main menu; a joiner
  whose host differs is told as soon as it knows.
- **Interface only:** a game that launches plays as before.
- **Checked** (two scratch copies on this PC over 127.0.0.1, headless, at the PC's clock): equal versions launch and
  play to tick 600 (12 and 11 checks), the two games' fingerprints identical over 632 lines; a joiner whose scripts
  differ by one line is refused, the host's chat and the joiner's box say why (9 and 7); a ui-53 host is refused by a
  ui-54 joiner (5 and 9); 0 failed each.
