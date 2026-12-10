-- FA Remastered: the day, its length, the weather and the map's edge as game options, added to the game's own list
-- (this file is a hook: the program reads it after the game's /lua/ui/lobby/lobbyOptions.lua, which
-- stays as it is). They are only seen: nothing in the simulation depends on them. The program
-- reads them from the game's options when it starts the game's picture (ui/app/game_session.cpp).
-- [flowfield rel51, phase 2] (2026-12-09; a fault of the live game ui-51, found in phase 1) Every option here has a pref:
-- the game's own Game Options dialog (lua/ui/dialogs/mapselect.lua) hands each changed option's pref to the lobby's OK,
-- which writes it with Prefs.SetToCurrentProfile(pref, index) before it sets the option, and stopped there with "table
-- index is nil" (lua/user/prefs.lua line 98) for an option without one: in the main menu's Skirmish lobby (and a LAN
-- lobby) none of these could be changed. The lobby reads the choice back as the next lobby's default, as it does for the
-- game's own options; each pref's tooltip is in lua/ui/help/tooltips.lua (the dialog shows it).
table.insert(globalOpts, 1, {
    default = 3,  -- (Morning: Chris, 2026-10-18, every remastered look on by default; "Map's Own Light" is the original)
    label = "Time of Day",
    help = "The hour the game starts at",
    key = 'RemasterDayStart',
    pref = 'Lobby_Remaster_Day_Start',  -- [flowfield rel51, phase 2]
    values = {
        { text = "Map's Own Light", help = "The map's fixed light, as in the original game. No day, no night, no weather", key = 'map' },
        { text = "Dawn", help = "The game starts as the sun rises", key = 'dawn' },
        { text = "Morning", help = "The game starts at nine in the morning", key = 'morning' },
        { text = "Noon", help = "The game starts at noon", key = 'noon' },
        { text = "Afternoon", help = "The game starts at three in the afternoon", key = 'afternoon' },
        { text = "Dusk", help = "The game starts as the sun sets", key = 'dusk' },
        { text = "Night", help = "The game starts at midnight", key = 'night' },
        { text = "Random", help = "The game starts at an hour drawn by chance", key = 'random' },
    },
})

table.insert(globalOpts, 2, {
    default = 4,
    label = "Length of Day",
    help = "How long a whole day and night take in game time",
    key = 'RemasterDayLength',
    pref = 'Lobby_Remaster_Day_Length',  -- [flowfield rel51, phase 2]
    -- [flowfield rel51, phase 2] (2026-12-09) The values as the tables the game's own lobby and dialog read (values[i].key,
    -- .text, .help); they were plain strings with value_text / value_help, which only another lobby's scripts read: the
    -- game's own lobby then set no Length of Day ("Attempt to set nil lobby game option: RemasterDayLength nil"; the
    -- engine's 20 minutes played) and its Game Options dialog stopped at mapselect.lua line 583 ("table index is nil").
    -- The keys are the same, so a launcher's, a replay's or a preset's choice reads as before.
    values = {
        { text = "Time Stands Still", help = "The hour never changes: with Time of Day this gives a game that is all day, all night, all dawn or all dusk", key = 'still' },
        { text = "5 Minutes", help = "A whole day and night take 5 minutes of game time", key = '5' },
        { text = "10 Minutes", help = "A whole day and night take 10 minutes of game time", key = '10' },
        { text = "20 Minutes", help = "A whole day and night take 20 minutes of game time", key = '20' },
        { text = "30 Minutes", help = "A whole day and night take 30 minutes of game time", key = '30' },
        { text = "45 Minutes", help = "A whole day and night take 45 minutes of game time", key = '45' },
        { text = "60 Minutes", help = "A whole day and night take 60 minutes of game time", key = '60' },
        { text = "90 Minutes", help = "A whole day and night take 90 minutes of game time", key = '90' },
        { text = "120 Minutes", help = "A whole day and night take 120 minutes of game time", key = '120' },
    },
})

table.insert(globalOpts, 3, {
    default = 1,
    label = "Weather",
    help = "The weather of the game. With the map's own light there is none",
    key = 'RemasterWeather',
    pref = 'Lobby_Remaster_Weather',  -- [flowfield rel51, phase 2]
    values = {
        { text = "Changing", help = "The weather changes by itself every few minutes: fair, cloudy, rain, storms, fog", key = 'changing' },
        { text = "Changing, Cold", help = "The weather changes by itself, and it snows in place of rain", key = 'cold' },
        { text = "Changing, Dry", help = "The weather changes by itself and is mostly clear", key = 'dry' },
        { text = "None", help = "Always fair", key = 'none' },
        { text = "Always Clear", help = "A clear sky for the whole game", key = 'clear' },
        { text = "Always Cloudy", help = "Clouds for the whole game", key = 'cloudy' },
        { text = "Always Overcast", help = "A grey sky for the whole game", key = 'overcast' },
        { text = "Always Rain", help = "Rain for the whole game", key = 'rain' },
        { text = "Always Storm", help = "A storm with lightning for the whole game", key = 'storm' },
        { text = "Always Fog", help = "Fog for the whole game", key = 'fog' },
        { text = "Always Snow", help = "Snow for the whole game", key = 'snow' },
    },
})

table.insert(globalOpts, 4, {
    default = 1,
    label = "Map Edge",
    help = "What lies round the map, where no unit can go",
    key = 'RemasterMapEdge',
    pref = 'Lobby_Remaster_Map_Edge',  -- [flowfield rel51, phase 2]
    values = {
        -- (Chris, 2026-11-10: "On by default", the renderer's request 71 A: the land sculpted for the map past its edges
        -- (its request 62) is what No Machinery shows on a map that brings one; a map without one is laid out again
        -- mirrored, as before. The key stays 'beyond', so what a profile, a preset or a replay kept as 'beyond' shows
        -- it too; the choice 'surround' of 2026-11-09 is gone: a profile that kept it is given this default by the
        -- lobby (its key is no longer one of the values), and the program reads it as 'beyond'.)
        { text = "No Machinery", help = "The land goes on past the map's edge: the map's own sculpted land on maps that bring it (Seton's Clutch Remastered), other maps laid out again mirrored; greyed out where units cannot go", key = 'beyond' },
        { text = "Machinery", help = "The frame of machinery round the map, as in the original game", key = 'frame' },
        -- (the earlier look of No Machinery, kept as a choice: the map laid out again mirrored on every map)
        { text = "Mirrored Map", help = "The map laid out again mirrored past its edge on every map, the earlier look of No Machinery", key = 'mirror' },
    },
})

-- The simulation's order (Chris, 2026-10-31, multicore option 2): new games in our own order, made to run on many
-- cores and as exact as the original's; the original's order for its own replays (they play in the order they were
-- recorded in, whatever this says). The program adds the order's version at the launch (ui/app/game_session.cpp).
table.insert(globalOpts, {
    default = 1,
    label = "Simulation Order",
    help = "How the game works out each moment. Both give the same game on every player's machine",
    key = 'RemasterSimOrder',
    pref = 'Lobby_Remaster_Sim_Order',  -- [flowfield rel51, phase 2]
    values = {
        { text = "Remastered", help = "FA Remastered's own order, made to use many processor cores (new games)", key = 'parallel' },
        { text = "Original", help = "The original game's order, one core at a time", key = 'original' },
    },
})

-- [flowfield] Pathfinding (Reforged, ours, 2026-12-09; archive/flowfield/PLAN.md): the original game's path searches, or
-- flow fields for group moves (the engine's sim/flowfield.cpp). Classic is the default: games and replays without the
-- option play as they always did.
-- [flowfield rel51] (the merge onto the live build ui-51, 2026-12-09; requested: "Skirmish only") The option is offered in
-- a single-player lobby only (the main menu's Skirmish): it is not in globalOpts until the lobby hook
-- (lua/ui/lobby/lobby.lua, ReforgedOfferPathing) puts it there for a lobby hosted as single-player, and that hook takes
-- it out again for any other lobby (LAN, online, a joined one), so a multiplayer lobby neither shows nor sets it. The
-- engine plays any game whose setup has more than one human player with classic pathfinding in any case
-- (src/sim/sim.cpp). The table is kept here as ReforgedPathingOption for the hook.
-- Its pref names the profile entry the options dialog writes a choice into (cleared again by each new single-player
-- lobby: lobby.lua) and its tooltip (lua/ui/help/tooltips.lua).
ReforgedPathingOption = {
    default = 1,
    label = "Pathfinding",
    help = "How units find their way across the map",
    key = 'ReforgedPathing',
    pref = 'Lobby_Reforged_Pathing',
    values = {
        { text = "Classic", help = "The original game's path searches, one unit at a time", key = 'classic' },
        { text = "Flow Fields (experimental)", help = "Group moves share flow fields: big armies start moving at once (an experimental test of Reforged's new pathing; single-player only)", key = 'flowfield' },
    },
}

-- Share on defeat (Reforged, ours, 2026-12-01): what becomes of a defeated army's units. Given to a teammate still in the
-- game, or destroyed as in the original game. The simulation does it (data/fixes-stock/hook/lua/aibrain.lua); the
-- launcher offers the same option.
table.insert(globalOpts, {
    default = 1,
    label = "Share on Defeat",
    help = "What becomes of a defeated player's units",
    key = 'ReforgedShare',
    pref = 'Lobby_Reforged_Share',  -- [flowfield rel51, phase 2]
    values = {
        { text = "Given to a Teammate", help = "A defeated player's units (all but the commander) go to a teammate still in the game", key = 'allies' },
        { text = "Destroyed", help = "As in the original game: a defeated player's units are destroyed", key = 'off' },
    },
})

-- Engineering drones (Reforged, ours, 2026-12-01; requested: the UEF commander's helper drones as
-- a lobby option for every faction): the UEF only, as in the original game, or every faction's commander
-- may have two (data/fixes-stock/hook/lua/SimCallbacks.lua ReforgedDrone; the orders panel's drone button). The launcher
-- offers the same option.
table.insert(globalOpts, {
    default = 1,
    label = "Engineering Drones",
    help = "Which commanders may have the UEF commander's helper drones",
    key = 'ReforgedDrones',
    pref = 'Lobby_Reforged_Drones',  -- [flowfield rel51, phase 2]
    values = {
        { text = "UEF Only", help = "As in the original game: only the UEF commander, by its own upgrades", key = 'uef' },
        { text = "Every Faction", help = "Every commander may have two drones: the others buy them with a button in the orders panel, at the UEF upgrade's cost", key = 'all' },
    },
})

-- Watch after Defeat (ours; Chris's pick of 2026-11-09): when the player's army is defeated and the game goes on (an
-- allied AI still fights, or the others fight each other), the view goes free over the whole map by itself, where
-- observing is allowed (FAF's lobby allows it in every single-player game). The original changes nothing by itself:
-- the player sees his dead army's fog until he clicks an army's name in the score list; that is Off. The interface
-- does it (ui/data/hook/lua/ui/game/gameresult.lua); the simulation is the same either way.
table.insert(globalOpts, {
    default = 1,
    label = "Watch after Defeat",
    help = "What your view does when your army is defeated and the game goes on",
    key = 'RemasterWatchAfterDefeat',
    pref = 'Lobby_Remaster_Watch_After_Defeat',  -- [flowfield rel51, phase 2]
    values = {
        { text = "On", help = "Your view goes free over the whole map by itself; a click on an army's name in the score list shows that army's view", key = 'on' },
        { text = "Off", help = "As in the original game: the view stays your defeated army's until you click an army's name in the score list", key = 'off' },
    },
})
