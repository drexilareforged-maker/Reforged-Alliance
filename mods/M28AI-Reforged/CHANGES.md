# What was changed in M28AI for Reforged

M28AI version 332 by maudlin27 (commit 0ab0b298), CC BY-NC-SA 4.0. Changed 2026-12-29 so that it runs in Reforged; how it thinks, its numbers and its strategy are not touched.
This list and the folder are both made by `tools/m28_import.py`, where every change stands word for word. In the files our changes are marked `Reforged:`.

## Changed

- **C1** Every fixed path /mods/M28AI/ is /mods/M28AI-Reforged/. A path only. (45 files)
- **C2** M28 starts for its own AI keys (they begin with m28); in the original game it took over the keys easy and medium. m28aie and m28aiecheat are its easy form. (`hook/lua/aibrain.lua`)
- **C3** The game's own OnSiloBuildEnd runs again: the test asked for another function's name. (`hook/lua/seraphimunits.lua`, `hook/lua/sim/Unit.lua`)
- **C5** OnWeaponFired: the class below is called only if it has that function. (`hook/lua/sim/Weapon.lua`)
- **C7** In the original game (Vanilla) the UEF commander's nano repair is spelled DamageStablization; M28 asks for it by that name there. (`lua/AI/M28ACU.lua`)
- **C8** What happens to a projectile that is shot down stays the game's. M28 only tells the launcher of it first. Its own version replaced the game's, with FAF's kill count; its OnTrackTargetGround is gone, this game has no such event. (`hook/lua/sim/projectile.lua`)
- **C9** Units forbidden in the lobby: M28 looks them up in ScenarioInfo.M28Restricted. Its Steam form always said "allowed". (`lua/AI/M28UnitInfo.lua`)
- **C14** The global function repr stays the game's, and the game's option Share is not written. (`lua/AI/LOUD/M28OtherLOUDCompatibility.lua`, `lua/AI/Steam/SteamCompatibility.lua`)
- **C16** A voice line for one team is handed to the interface together with the team's army; there it is decided who hears it. M28 asked in the simulation who is watching, which differs from PC to PC. (`lua/AI/M28Chat.lua`)
- **C17** A teleport file only other versions of the game have is asked for before it is loaded. M28's own values for its absence are used. (`lua/AI/M28Building.lua`)
- **C19** Messages that are wrong here are gone: "active for AI: Normal", "no AI have been selected", and the request to report problems with this changed copy to maudlin27. (`hook/lua/aibrain.lua`, `lua/AI/M28Overseer.lua`)
- **C20** Lines of the game in chat go out as their <LOC id>, and the interface puts in the words of the reader's language; a unit's name inside a sentence is the one in its blueprint. M28 translated them in the simulation, so its state depended on each PC's language. (`lua/AI/M28Chat.lua`, `lua/AI/M28Engineer.lua`, `lua/AI/M28Events.lua`)
- **P1** Taken out: parts of FAF and of other authors (functions for texts and tables, rounding, memory figures, sorted loops, unit numbers, chat and voice). The callers use reforged/compat.lua, our own work. A chat line names its army by number: two armies may have one name. (6 files)
- **P2** Taken out: the calculation of where a bomb will land, a copy of FAF's. It ran only for an event this game does not have; M28's own way for all other cases stays. (`lua/AI/M28Micro.lua`)
- **P3** Taken out: RevealCiviliansToAI, begun from another author's code and no longer used by M28 itself. (`lua/AI/M28Overseer.lua`)
- **P4** Taken out: commented passages of FAF's and the original game's scripts. (`hook/lua/sim/Unit.lua`, `lua/AI/M28Chat.lua`, `lua/AI/M28Overseer.lua`)
- **P5** Taken out: the English of the original game behind its <LOC id> tags, the comments that quote its voice lines, and the commented list of its voice lines at the end of M28Chat.lua. Ids and sound names stay. (`lua/AI/LobbyOptions/lobbyoptions.lua`, `lua/AI/M28Chat.lua`, `lua/AI/M28Events.lua`)
- **P6** What referred to files left out: the row of M28Brain in a table of memory figures, LOUD's option list, and the thanks for the empty model in the five unit files. (7 files)
- **P7** mod_info.lua: our own uid, description and note on the licence, no picture, and not to be chosen by hand. (`mod_info.lua`)
- **P8** FAF's colour library is gone. The two places that used it, both only for drawing while testing, use reforged/colour.lua, our own work; FAF's own file is no longer looked for. (`lua/AI/LOUD/M28NavUtils.lua`, `lua/AI/M28Utilities.lua`)
- **E1** The navigation mesh is made by the engine where it can (src/sim/m28_nav.cpp, after Willem 'Jip' Wijnia's generator, MIT): the same tables, number for number, in a small part of the time. So are three functions of their NavUtils that look up the label at a place. The Lua stays and does it where the engine does not. (`lua/AI/LOUD/M28NavGenerator.lua`, `lua/AI/LOUD/M28NavUtils.lua`)

## Left out

- `.gitattributes`: the makers' own version keeping
- `.idea/`: settings of an editor
- `installation.txt`: how to install M28AI into other versions of the game; nothing is installed here
- `M28AI.jpg`: picture of the mod: its maker is not named
- `textures/`: pictures of the button for armies shared by a human and M28, which is not offered
- `hook/lua/ui/`: the same button, its tooltip, and a test switch for the game speed
- `hook/lua/SimCallbacks.lua`: the same button's order
- `hook/lua/SimObjectives.lua`: campaign objectives; M28 plays skirmish games only here, and part of it is the original game's code
- `hook/lua/sim/ScenarioUtilities.lua`: start of an M28 army in LOUD, with LOUD's code; campaign platoons
- `hook/lua/aibrains/`: hooks a file this game does not have
- `hook/lua/loudutilities.lua`: hooks a file this game does not have (and is empty)
- `hook/lua/AIChatSorian.lua`: empty
- `hook/lua/sim/NavUtils.lua`: hooks a file this game does not have (and is empty)
- `hook/lua/sim/CalcBallisticAcceleration.lua`: hooks a file this game does not have
- `hook/lua/sim/Units/`: hooks files this game does not have
- `hook/lua/sim/weapons/`: hooks a file this game does not have
- `lua/AI/M28Brain.lua`: the brain class for FAF, never loaded here
- `lua/AI/CustomAIs_v2/`: the list of AIs for FAF's lobby; Reforged has its own
- `lua/AI/CustomAITooltips/`: texts for LOUD's lobby
- `lua/AI/LobbyTooltips/`: texts for FAF's lobby
- `lua/CustomOptions/`: the options for LOUD's lobby
- `lua/AI/LOUD/M28NavDebug.lua`: drawing for the maker's tests, used by nothing
- `lua/AI/LOUD/M28SimSyncUtils.lua`: taken from FAF; reforged/compat.lua does its work
- `lua/AI/LOUD/M28SharedColor.lua`: a colour library taken from FAF; reforged/colour.lua does its work
- `lua/AI/Steam/simsyncutils.lua`: taken from FAF, used by nothing
- `lua/AI/Steam/NavDataStructures.lua`: taken from FAF, used by nothing
- `lua/AI/Steam/sorianutilities.lua`: after another author's code; reforged/compat.lua does its work

## Replaced

- `units/*/*_lod0.scm`: five empty models of another author; ours are one empty bone, made for this

## Added

- `reforged/`: our own small helpers and the list of M28's options with their types, for the engine
- `CREDITS.md`, `CHANGES.md`
