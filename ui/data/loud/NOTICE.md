# Notice: the LOUD AI in this folder

This folder (`ui/data/loud`, mounted by the game as `/moho64ui/loud/`) holds the **LOUD AI**: the skirmish AI of the
LOUD project, used and changed for Reforged with the written permission of the LOUD developer (2026-12-20).
**Credit: LOUD AI by Sprouto and the LOUD team.** The full list of LOUD's contributors is in [CREDITS](CREDITS).

**Licence.** This folder is **not** under the MIT licence that covers the rest of this repository. It stays LOUD's work,
used under that permission; ask the LOUD project before using it anywhere else. Nothing in it is sold, and no price,
supporter perk or paid tier is tied to it.

**Our own files** in this folder are under the MIT licence (see the repository's LICENSE): `adaptive.lua`, `audit.lua`,
`basetemplates.lua`, `brain.lua`, `buff.lua`, `core.lua`, `enhancedlobby.lua`, `extrasai.lua`, `formations.lua` (its rows of places are
LOUD's), `game.lua`,
`registry.lua`, `setup.lua`, `unithooks.lua`, `utilities.lua`, `ai/aiarchetype-managerloader.lua`,
`ai/platoontemplates/structureplatoontemplates.lua`, `ai/sorianutilities.lua`, `editor/miscbuildconditions.lua` and
`sim/builder.lua`.

**What was changed from LOUD's files.** Import paths point into this folder; LOUD's builder tables and constructors,
and its cheat buffs, have names of their own (`Loud...`) so that they cannot collide with the game's; LOUD's
"*AI DEBUG" messages go through one switch (the game option `LOUDDebug`); the two "adaptive bonus" functions are our own
(`adaptive.lua`); the few helpers LOUD took from Sorian's AI are written anew (`ai/sorianutilities.lua`); LOUD's
unit hooks are in `unithooks.lua`; a pick of a rally point past the end of a short list is kept inside the list (one
line in `loudutilities.lua`); the adaptive bonus skips the buff effects this game has not got (a few lines in
`ai/aiutilities.lua`); a platoon returning to a base with no rally point goes to the base centre and stays there (a few
lines in `platoon.lua`), and one that comes to help a group wiped out meanwhile looks round the place it was called to (one word there).
What LOUD's own game scripts do for its AI besides is done here for the armies of this AI only: `signals.lua` (adapted from
LOUD's: where the enemies' commanders start, the threat of killed units, teleports, planes that land away from a base),
`unithooks.lua` (emptied transports, fuel, mass fabricators that rest, failed upgrades), `buff.lua` (its bonuses), `cats.lua` (its labels,
in lists written as text too), `threat.lua` (its threat numbers) and `formations.lua` (the six shapes its groups take). The thresholds for
stored energy also accept a full store, because this game's stores are smaller; planes in the AI's refit heal at LOUD's rate, because this
game's planes do not heal and the refit waits for full health; jobs are left out that name a unit this game has not got, that would put a
land building on water, or that this game's gateway cannot build; and a start too close to the map's edge for every base layout gets a second try with a
smaller margin. In five files (`ai/aiattackutilities.lua`,
`ai/aibuildstructures.lua`, `loudutilities.lua`, `platoon.lua`, `sim/buildermanager.lua`) the hottest sorts, one terrain check, the
search for enemy units in a rectangle and three waits first ask the engine's own C++ (`Remastered.*`, src/sim/script_natives.cpp), which gives the
same answers; LOUD's lines stay beside it and run when the engine has no answer. `markers.lua` and `canplay.lua` are ours (MIT): they make path markers for maps that lack them
(through the engine's generator) and decide whether this AI or the Reforged AI plays an army. The folder is made by scripts
from LOUD's own source plus our files.

**The original game.** No file of the original game is in this folder. LOUD's scripts began from the original game's
skirmish AI scripts and were rewritten; we measured the lines that equal the original's and shipped only files with a low
share of them. The game's own scripts are read from your own install, as the rest of Reforged does.
