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
    default = 3,  -- (Morning: 2026-10-18, every remastered look on by default; "Map's Own Light" is the original)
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
        -- (2026-11-10: "On by default", the renderer's request 71 A: the land sculpted for the map past its edges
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

-- The simulation's order (2026-10-31, multicore option 2): new games in our own order, made to run on many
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
        -- ([U3] 2026-12-11: the other choices, after the first two so that a value kept in the profile by its place
        -- stays the same)
        { text = "Given until Death", help = "What they lent to teammates dies with them, what teammates lent them goes back, the rest is destroyed", key = 'untildeath' },
        { text = "Partial", help = "Their structures and engineers go to a teammate still in the game, the rest is destroyed", key = 'partial' },
        { text = "Traitors", help = "Their units (all but the commander and walls) go to the army that killed them", key = 'traitors' },
        { text = "Defectors", help = "Their units (all but the commander and walls) go to an enemy still in the game", key = 'defectors' },
        { text = "Civilians", help = "Their units (all but the commander and walls) go to the map's civilians", key = 'civilians' },
    },
})

-- [U3] (bugs1, 2026-12-11) The defeated army's unit cap, and giving units to teammates (Reforged, ours; the simulation:
-- data/fixes-stock/hook/lua/aibrain.lua part 3 and SimCallbacks.lua's give guard). The launcher offers the same options.
table.insert(globalOpts, {
    default = 1,
    label = "Unit Cap on Defeat",
    help = "What becomes of a defeated army's unit cap",
    key = 'ReforgedCapShare',
    pref = 'Lobby_Reforged_Cap_Share',
    values = {
        { text = "Shared among Teammates", help = "Shared out among the defeated army's teammates still in the game", key = 'allies' },
        { text = "Shared among Everyone", help = "Shared out among every army still in the game", key = 'all' },
        { text = "Nobody's", help = "As in the original game: no army's cap grows", key = 'none' },
    },
})
table.insert(globalOpts, {
    default = 1,
    label = "Giving Units",
    help = "Whether players may give their units to teammates during the game",
    key = 'ReforgedGive',
    pref = 'Lobby_Reforged_Give',
    values = {
        { text = "Any Unit", help = "Any unit may be given", key = 'all' },
        { text = "Any but Builders", help = "Engineers, factories and commanders stay with their player", key = 'nobuilders' },
        { text = "None", help = "No unit may be given", key = 'none' },
    },
})

-- [hidescores] (TODO 85, 2026-12-26) Whether the score panel shows the enemies' scores while the game goes on. The
-- simulation holds them back (data/fixes-stock/hook/lua/aibrain.lua part 6); the launcher offers the same option.
table.insert(globalOpts, {
    default = 1,
    label = "Scores of Enemies",
    help = "Whether the score panel shows the enemies' scores during the game",
    key = 'ReforgedScores',
    pref = 'Lobby_Reforged_Scores',
    values = {
        { text = "Shown", help = "As in the original game: everyone sees every army's score", key = 'all' },
        { text = "Hidden", help = "Players see only their own team's scores until the game is over; watchers and replays show all", key = 'team' },
    },
})

-- [mapsettings] (TODO 72, 2026-12-26) What every map holds: the simulation is data/fixes-stock/reforged-hook/mapsettings; the
-- launcher offers the same options. The first value of each is the map as it is.
table.insert(globalOpts, {
    default = 1,
    label = "Mass Points of Empty Starts",
    help = "Whether the mass points and hydrocarbons at starts nobody plays are there",
    key = 'ReforgedEmptyStarts',
    pref = 'Lobby_Reforged_Empty_Starts',
    values = {
        { text = "Stay", help = "The map as it is", key = 'map' },
        { text = "Removed", help = "No mass points or hydrocarbons at starts nobody plays", key = 'none' },
    },
})
table.insert(globalOpts, {
    default = 1,
    label = "Reclaim in Rocks and Trees",
    help = "How much mass and energy rocks, trees and other props give",
    key = 'ReforgedMapReclaim',
    pref = 'Lobby_Reforged_Map_Reclaim',
    values = {
        { text = "100%", help = "The map as it is", key = '100' },
        { text = "0%", help = "Rocks and trees give nothing", key = '0' },
        { text = "50%", help = "Half", key = '50' },
        { text = "150%", help = "Half as much again", key = '150' },
        { text = "200%", help = "Twice as much", key = '200' },
        { text = "300%", help = "Three times as much", key = '300' },
    },
})
table.insert(globalOpts, {
    default = 1,
    label = "Wrecks on the Map",
    help = "How much the wrecks that lie on the map from the start give",
    key = 'ReforgedMapWrecks',
    pref = 'Lobby_Reforged_Map_Wrecks',
    values = {
        { text = "100%", help = "The map as it is", key = '100' },
        { text = "None", help = "No wrecks at the start", key = '0' },
        { text = "50%", help = "Half", key = '50' },
        { text = "150%", help = "Half as much again", key = '150' },
        { text = "200%", help = "Twice as much", key = '200' },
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

-- Watch after Defeat (ours; the pick of 2026-11-09): when the player's army is defeated and the game goes on (an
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

-- Disconnection Delay (ours, 2026-12-11, U8; Reforged games only): how long a player who stops answering is waited for
-- before the others may eject them (the connectivity window's Eject button: 5, 25 or 85 seconds after the window opens)
-- and before the game ejects them by itself (85, 85 or 170 seconds). The game's own window unlocks after 15 seconds and
-- never ejects by itself; that is a Vanilla game's. The interface does it (ui/data/stock/hook/lua/ui/dialogs/disconnect.lua).
-- The launcher offers the same option.
table.insert(globalOpts, {
    default = 3,
    label = "Disconnection Delay",
    help = "How long a player who stops answering is waited for (Reforged games)",
    key = 'DisconnectionDelay',
    pref = 'Lobby_Reforged_Disconnection_Delay',
    values = {
        { text = "Tournament", help = "Players may eject a quiet player after 5 seconds; the game ejects them after 85", key = 'tournament' },
        { text = "Quick", help = "Players may eject a quiet player after 25 seconds; the game ejects them after 85", key = 'quick' },
        { text = "Regular", help = "Players may eject a quiet player after 85 seconds; the game ejects them after 170", key = 'regular' },
    },
})

-- Survival (Reforged, ours, 2026-12-19; the rules: /moho64ui/reforged/survival_sim.lua): the players defend together against
-- waves of enemy units that come from the map's edges. The lobby's enemy slots (AI slots that are not on a human's team)
-- are the wave army, so add at least one. Off: the game is as it was. Reforged games only (a Vanilla game ignores them).
-- English, and Russian when the game's language is Russian. The launcher offers the same options (same keys and values).
do
    local function Tr(en, ru)
        local l = ''
        pcall(function() l = string.lower(tostring(rawget(_G, '__language') or '')) end)
        if l == 'ru' or string.sub(l, 1, 3) == 'ru-' or string.sub(l, 1, 3) == 'ru_' then return ru end
        return en
    end
    local function V(key, en, ru, helpEn, helpRu)
        return { text = Tr(en, ru), help = Tr(helpEn or en, helpRu or ru), key = key }
    end
    table.insert(globalOpts, {
        default = 1,
        label = Tr("Survival", "Выживание"),
        help = Tr("Play together against waves of enemy units from the map's edges. The enemy AI slots become the wave army: add at least one AI slot on another team. The wave army never has more than 500 units alive (Reforged games)",
            "Играйте вместе против волн врага с краёв карты. Вражеские слоты ИИ становятся армией волн: добавьте хотя бы один слот ИИ в другой команде. Армия волн не бывает больше 500 юнитов одновременно (игры Reforged)"),
        key = 'ReforgedSurvival',
        pref = 'Lobby_Reforged_Survival',
        values = {
            V('off', "Off", "Выкл.", "A normal game", "Обычная игра"),
            V('on', "On", "Вкл.", "Survive the waves; the last wave destroyed wins, every commander dead loses", "Переживите волны: победа — когда уничтожена последняя волна, поражение — когда погибли все командиры"),
        },
    })
    table.insert(globalOpts, {
        default = 2,
        label = Tr("Survival Difficulty", "Сложность выживания"),
        help = Tr("How big the waves are and how soon the stronger units come", "Размер волн и как скоро приходят сильные юниты"),
        key = 'ReforgedSurvivalDifficulty',
        pref = 'Lobby_Reforged_Survival_Difficulty',
        values = {
            V('easy', "Easy", "Лёгкая", "Smaller waves, stronger units later, one nest", "Волны меньше, сильные юниты позже, одно гнездо"),
            V('normal', "Normal", "Обычная", "Medium waves, two nests", "Средние волны, два гнезда"),
            V('hard', "Hard", "Тяжёлая", "Bigger waves, stronger units sooner, three nests", "Волны больше, сильные юниты раньше, три гнезда"),
            V('brutal', "Brutal", "Жестокая", "Huge waves, the strongest units soon, four nests", "Огромные волны, сильные юниты очень скоро, четыре гнезда"),
        },
    })
    table.insert(globalOpts, {
        default = 4,
        label = Tr("Survival First Wave", "Первая волна"),
        help = Tr("How long before the first wave arrives", "Через какое время придёт первая волна"),
        key = 'ReforgedSurvivalFirstWave',
        pref = 'Lobby_Reforged_Survival_FirstWave',
        values = {
            V('30', "30 Seconds", "30 секунд"), V('60', "1 Minute", "1 минута"), V('120', "2 Minutes", "2 минуты"),
            V('180', "3 Minutes", "3 минуты"), V('300', "5 Minutes", "5 минут"), V('600', "10 Minutes", "10 минут"),
        },
    })
    table.insert(globalOpts, {
        default = 4,
        label = Tr("Survival Time Between Waves", "Время между волнами"),
        help = Tr("How long from one wave to the next", "Сколько времени от одной волны до следующей"),
        key = 'ReforgedSurvivalInterval',
        pref = 'Lobby_Reforged_Survival_Interval',
        values = {
            V('30', "30 Seconds", "30 секунд"), V('45', "45 Seconds", "45 секунд"), V('60', "1 Minute", "1 минута"),
            V('90', "1.5 Minutes", "1,5 минуты"), V('120', "2 Minutes", "2 минуты"), V('180', "3 Minutes", "3 минуты"),
        },
    })
    table.insert(globalOpts, {
        default = 4,
        label = Tr("Survival Waves", "Число волн"),
        help = Tr("How many waves there are. The last one is a boss wave; destroying it wins", "Сколько всего волн. Последняя — волна с боссом; победа — когда она уничтожена"),
        key = 'ReforgedSurvivalWaves',
        pref = 'Lobby_Reforged_Survival_Waves',
        values = {
            V('5', "5 Waves", "5 волн"), V('10', "10 Waves", "10 волн"), V('15', "15 Waves", "15 волн"), V('20', "20 Waves", "20 волн"),
            V('30', "30 Waves", "30 волн"), V('50', "50 Waves", "50 волн"),
            V('endless', "Endless", "Бесконечно", "The waves never end; a boss wave every 10 waves; the score is the waves survived", "Волны не кончаются; волна с боссом каждые 10 волн; счёт — число пережитых волн"),
        },
    })
    table.insert(globalOpts, {
        default = 1,
        label = Tr("Survival Spawn Side", "Откуда идут волны"),
        help = Tr("Where on the map's edge the waves come from", "С какой части края карты идут волны"),
        key = 'ReforgedSurvivalSide',
        pref = 'Lobby_Reforged_Survival_Side',
        values = {
            V('all', "All Edges", "Со всех краёв", "Every wave comes from several places round the edge", "Каждая волна идёт из нескольких мест по краю карты"),
            V('far', "Far Side", "С дальней стороны", "Only from the side of the map farthest from the players", "Только с края карты, самого дальнего от игроков"),
            V('random', "Random", "Случайно", "Each wave comes from one place picked by chance", "Каждая волна идёт из одного случайного места"),
        },
    })
    table.insert(globalOpts, {
        default = 1,
        label = Tr("Survival Nests", "Гнёзда"),
        help = Tr("Enemy forts near the edge that add units to every wave. Destroying one makes later waves weaker", "Вражеские форты у края карты, добавляющие юнитов в каждую волну. Уничтожение гнезда ослабляет следующие волны"),
        key = 'ReforgedSurvivalNests',
        pref = 'Lobby_Reforged_Survival_Nests',
        values = {
            V('on', "On", "Вкл."),
            V('off', "Off", "Выкл.", "No nests: the waves are the same all game", "Без гнёзд: волны не меняются всю игру"),
        },
    })
    table.insert(globalOpts, {
        default = 1,
        label = Tr("Survival Adaptive Difficulty", "Адаптивная сложность"),
        help = Tr("The waves follow how the players are doing: a little smaller when they struggle, a little bigger when they have it easy. The enemy never gives up. The wave panel shows the change",
            "Волны подстраиваются под игроков: чуть слабее, если им тяжело, чуть сильнее, если легко. Враг никогда не сдаётся. Изменение показано в панели волн"),
        key = 'ReforgedSurvivalAdaptive',
        pref = 'Lobby_Reforged_Survival_Adaptive',
        values = {
            V('on', "On", "Вкл.", "The size of each wave follows how the players are doing", "Размер каждой волны зависит от успехов игроков"),
            V('off', "Off", "Выкл.", "The waves follow the difficulty and the wave number only", "Волны зависят только от сложности и номера волны"),
        },
    })
    -- (2026-12-30, players' wishes; both start at the game as it was)
    table.insert(globalOpts, {
        default = 1,
        label = Tr("Survival Surprises", "Сюрпризы врага"),
        help = Tr("The enemy does more than send waves: artillery landings, hidden Fire Beetles, tactical missiles, a commander flown in. Nothing announces them. Its waves go first for energy storages, mass fabricators and engineers. From wave 15 on their wrecks are worth less and less, down to half; from minute 40 the enemy builds guns near the map's edge, and from minute 60 the breaks get shorter",
            "Враг не только шлёт волны: высадки артиллерии, скрытые «Огненные жуки», тактические ракеты, десант командира. О них ничто не предупреждает. Волны идут прежде всего на хранилища энергии, фабрикаторы массы и инженеров. С 15-й волны их обломки дают всё меньше массы, до половины; с 40-й минуты враг строит орудия у края карты, с 60-й перерывы короче"),
        key = 'ReforgedSurvivalSurprises',
        pref = 'Lobby_Reforged_Survival_Surprises',
        values = {
            V('off', "Off", "Выкл.", "Only the waves and the enemy sites, as before", "Только волны и вражеские объекты, как раньше"),
            V('some', "Some", "Иногда", "One every 4 to 6 minutes, on Normal from about minute 6", "Раз в 4–6 минут, на средней сложности примерно с 6-й минуты"),
            V('many', "Many", "Часто", "One every 2 to 4 minutes, on Normal from about minute 5", "Раз в 2–4 минуты, на средней сложности примерно с 5-й минуты"),
        },
    })
    table.insert(globalOpts, {
        default = 1,
        label = Tr("Survival Enemy News", "Сведения о враге"),
        help = Tr("How much you are told of the enemy without scouting", "Сколько вам сообщают о враге без разведки"),
        key = 'ReforgedSurvivalNews',
        pref = 'Lobby_Reforged_Survival_News',
        values = {
            V('full', "Full", "Полные", "The size of each wave, what the enemy builds, where and how far away, and the missile countdown", "Размер каждой волны, что, где и как далеко строит враг, отсчёт до запуска ракеты"),
            V('short', "Short", "Краткие", "That a wave comes and from where, how many enemies are alive, and that the enemy builds something: scout to learn more", "Что идёт волна и откуда, сколько врагов живо, и что враг что-то строит: остальное покажет разведка"),
            V('none', "None", "Нет", "Only the wave clock, the nests left and a missile launch: everything else is up to your scouts and radars", "Только часы волн, число гнёзд и запуск ракеты: всё остальное — дело разведки и радаров"),
        },
    })
    -- Reforged Survival (ours, 2026-12-20; builder rsurv1; the rules: /moho64ui/reforged/rsurv_mode.lua): a single-player mode, you alone under a
    -- peacetime dome, the waves one after another, the dome growing over more mass points after each. Needs a map with an enemy AI slot
    -- ("Reforged Survival: Crater"). The launcher offers the same options (same keys and values).
    table.insert(globalOpts, {
        default = 1,
        label = Tr("Reforged Survival", "Reforged Survival"),
        help = Tr("Alone in the middle of the map under a peacetime dome with four extractors. Four minutes later the dome goes down and the first wave appears at the edge of the dark; the others follow by the clock, whether the last one is dead or not, closer and closer until there is no pause at all. Destroy a wave early and the dome comes back until the next one, a little bigger, over more mass points. Units left outside when it closes are destroyed. In a long game the enemy builds artillery and missile launchers. No radar of any kind; outside the dome it is dark and you see only what your units see. You lose when your commander dies",
            "Вы один в центре карты под мирным куполом с четырьмя экстракторами. Через четыре минуты купол опускается, и на краю тьмы появляется первая волна; остальные идут по часам, даже если прошлая ещё жива, всё чаще и наконец совсем без пауз. Уничтожьте волну раньше срока, и купол вернётся до следующей, чуть больше, накрыв новые точки массы. Юниты, оставшиеся снаружи, когда он закроется, уничтожаются. В долгой игре враг строит артиллерию и ракетные установки. Никакого радара; вне купола темно, видно только то, что видят ваши юниты. Вы проигрываете, когда погибает командир"),
        key = 'ReforgedRSurvival',
        pref = 'Lobby_Reforged_RSurvival',
        values = {
            V('off', "Off", "Выкл.", "A normal game. A map made for Reforged Survival (Reforged Survival: Crater) plays the mode whatever this says", "Обычная игра. Карта, сделанная для Reforged Survival (Reforged Survival: Crater), играется в этом режиме при любом значении"),
            V('on', "On", "Вкл.", "Reforged Survival: needs a map made for it and an enemy AI slot", "Reforged Survival: нужна подходящая карта и вражеский слот ИИ"),
        },
    })
    table.insert(globalOpts, {
        default = 1,
        label = Tr("Reforged Survival Mode", "Режим Reforged Survival"),
        help = Tr("Ranked: the waves follow a fixed curve and strategic missiles are banned. Practice: the waves follow how you are doing",
            "Рейтинговый: волны идут по неизменной кривой, стратегические ракеты запрещены. Тренировка: волны подстраиваются под вас"),
        key = 'ReforgedRSurvivalMode',
        pref = 'Lobby_Reforged_RSurvival_Mode',
        values = {
            V('ranked', "Ranked", "Рейтинговый", "A fixed curve, strategic missiles banned: scores can be compared", "Неизменная кривая, стратегические ракеты запрещены: результаты можно сравнивать"),
            V('easy', "Practice, Easy", "Тренировка, лёгкая", "Smaller waves that follow how you are doing", "Волны меньше, подстраиваются под вас"),
            V('hard', "Practice, Hard", "Тренировка, тяжёлая", "Bigger waves that follow how you are doing", "Волны больше, подстраиваются под вас"),
        },
    })
    do
        local seedValues = { V('off', "Off", "Выкл.", "Every game plays other waves", "Каждая игра — другие волны") }
        -- [fix-surv2] (2026-12-21) The server's seed for this week, which the launcher's Ranked plays on, comes with the game from the
        -- launcher (/reforgedweekseed <week>:<seed>, the same way as /reforgedmuted): the entry then gives exactly that seed, so a game made
        -- here and a game from the launcher have the same waves. Without it (a game started outside the launcher, signed out, or the server
        -- not reached) there is only this PC's clock, which does not know the server's seed: the entry says so, and counts the week the way
        -- the server does (from Monday 00:00 UTC; it counted from Thursday before).
        local given
        pcall(function()
            local arg = rawget(_G, 'GetCommandLineArg') and GetCommandLineArg('/reforgedweekseed', 1)
            if type(arg) == 'table' and type(arg[1]) == 'string' then
                local _, _, w, sd, tb = string.find(arg[1], '^(%d+):(%d+):?(%d*)$')   -- (a third number: the wave table the week is played on)
                if w and sd and string.len(w) <= 6 and string.len(sd) >= 1 and string.len(sd) <= 9 then given = { week = w, seed = sd, table = tb } end
            end
        end)
        if given then
            table.insert(seedValues, V(given.seed, "This Week's Seed", "Семя недели", "The same waves as Ranked this week (the seed of the game server, the launcher gave it)", "Те же волны, что в рейтинговой игре этой недели (семя игрового сервера, его передал лаунчер)"))
        else
            local now = nil
            pcall(function() now = GetSystemTimeSeconds() end)
            if not (type(now) == 'number' and now > 1000000) then pcall(function() now = os.time() end) end
            if type(now) == 'number' and now > 1000000 then
                local week = math.floor((now - 345600) / 604800)
                table.insert(seedValues, V(tostring(week), "This Week's Seed (this PC's clock)", "Семя недели (по часам этого ПК)", "The same waves as everyone playing this week with this setting; not the Ranked seed (only the launcher knows it)", "Те же волны, что у всех, кто играет на этой неделе с этим значением; это не семя рейтинговой игры (его знает только лаунчер)"))
            end
        end
        table.insert(globalOpts, {
            default = 1,
            label = Tr("Reforged Survival Seed", "Семя Reforged Survival"),
            help = Tr("The waves of a game with this week's seed are the same in every game that week. With the launcher it is the game server's seed, the one Ranked plays on", "Волны игры с семенем недели одинаковы во всех играх этой недели. Из лаунчера это семя игрового сервера, на котором идёт рейтинговая игра"),
            key = 'ReforgedRSurvivalSeed',
            pref = 'Lobby_Reforged_RSurvival_Seed',
            values = seedValues,
        })
        -- (2026-12-30) the wave table (rsurv_mode.lua TableOf). The launcher gives the Ranked week's own.
        table.insert(globalOpts, {
            default = given and given.table == '1' and 2 or 1,
            label = Tr("Reforged Survival Waves", "Волны Reforged Survival"),
            help = Tr("Which table of waves is played. Results of the two are never compared", "По какой таблице идут волны. Результаты двух таблиц не сравниваются"),
            key = 'ReforgedRSurvivalTable',
            pref = 'Lobby_Reforged_RSurvival_Table',
            values = {
                V('2', "New", "Новые", "The waves come by the clock with shorter and shorter pauses; from round 8 they are drawn anew in every game: mixed factions, land and air, other experimentals; later enemy artillery and missiles", "Волны идут по часам, паузы всё короче; с раунда 8 они в каждой игре другие: разные фракции, земля и воздух, другие экспериментальные юниты; позже вражеская артиллерия и ракеты"),
                V('1', "As before", "Как раньше", "The waves as they were until the end of 2026: the next one comes after the last one is dead or its time is up", "Волны, какими они были до конца 2026 года: следующая приходит, когда прошлая уничтожена или её время вышло"),
            },
        })
    end
end

-- The LOUD AI's settings (2026-12-20; the AI: /moho64ui/loud/, the lobby's "AI: LOUD"): how much faster than a player it
-- builds and gathers (1.0 plays on equal terms) and how its bonus changes as the game goes on. They apply to every LOUD AI
-- in the game and are read only by it. English, and Russian when the game's language is Russian. Credit: LOUD AI by Sprouto
-- and the LOUD team.
do
    local function Tr(en, ru)
        local l = ''
        pcall(function() l = string.lower(tostring(rawget(_G, '__language') or '')) end)
        if l == 'ru' or string.sub(l, 1, 3) == 'ru-' or string.sub(l, 1, 3) == 'ru_' then return ru end
        return en
    end
    local function V(key, en, ru, helpEn, helpRu)
        return { text = Tr(en, ru), help = Tr(helpEn or en, helpRu or ru), key = key }
    end
    local credit = Tr(" LOUD AI by Sprouto and the LOUD team.", " LOUD AI by Sprouto and the LOUD team.")
    table.insert(globalOpts, {
        default = 3,
        label = Tr("LOUD AI Strength", "Сила ИИ LOUD"),
        help = Tr("How much faster the LOUD AI builds and gathers than a player. 1.0 is equal terms; above that the AI cheats." .. credit,
            "Во сколько раз ИИ LOUD быстрее игрока строит и добывает. 1.0 — на равных; выше — ИИ читерит." .. credit),
        key = 'LOUDMult',
        pref = 'Lobby_Loud_Mult',
        values = {
            V('0.8', "0.8", "0.8", "A little slower than a player", "Чуть медленнее игрока"),
            V('0.9', "0.9", "0.9", "A little slower than a player", "Чуть медленнее игрока"),
            V('1.0', "1.0 (equal)", "1.0 (на равных)", "The same speed as a player", "Та же скорость, что у игрока"),
            V('1.1', "1.1", "1.1", "A little faster than a player", "Чуть быстрее игрока"),
            V('1.2', "1.2", "1.2", "Faster than a player", "Быстрее игрока"),
            V('1.4', "1.4", "1.4", "Much faster than a player", "Заметно быстрее игрока"),
            V('1.6', "1.6", "1.6", "Much faster than a player", "Заметно быстрее игрока"),
            V('2.0', "2.0", "2.0", "Twice as fast as a player", "Вдвое быстрее игрока"),
        },
    })
    table.insert(globalOpts, {
        default = 1,
        label = Tr("LOUD AI Adaptive", "Подстройка ИИ LOUD"),
        help = Tr("How the LOUD AI's bonus changes as the game goes on." .. credit,
            "Как бонус ИИ LOUD меняется по ходу игры." .. credit),
        key = 'LOUDAdaptive',
        pref = 'Lobby_Loud_Adaptive',
        values = {
            V('off', "Fixed", "Постоянный", "The bonus stays what the strength says", "Бонус не меняется"),
            V('feedback', "By Ratio", "По силам", "The bonus follows how the AI's army compares to its enemies'", "Бонус зависит от соотношения сил"),
            V('time', "By Time", "По времени", "The bonus grows slowly with the game's time", "Бонус медленно растёт со временем игры"),
            V('both', "Both", "Оба", "By ratio and by time", "По силам и по времени"),
        },
    })
end

-- [m28] (2026-12-29) The settings of M28 (M28AI by maudlin27, CC BY-NC-SA 4.0, built in as mods/M28AI-Reforged): its own keys, values
-- and defaults. They apply to every M28 in the game and are read only by it; src/sim/session.cpp gives each its type (some are
-- texts, some numbers) and takes them out of a game without an M28. Its bonus (2.0 for the cheating ones) is fixed and not
-- offered, nor are the three that change it during a game (M28OvwR, M28OvwT, M28OvwC): they reach every cheating AI in the game, not
-- M28 alone, a rise does nothing below a limit of 2.0, and no game has shown that they do what they say here. Their names and help texts are the tooltips' (ui/help/tooltips.lua, by the pref).
if DiskGetFileInfo('/mods/M28AI-Reforged/mod_info.lua') then
    local tips = import('/lua/ui/help/tooltips.lua').Tooltips
    local l = ''
    pcall(function() l = string.lower(tostring(rawget(_G, '__language') or '')) end)
    local ru = (l == 'ru' or string.sub(l, 1, 3) == 'ru-' or string.sub(l, 1, 3) == 'ru_')
    local function Add(name, default, values)
        local pref = 'Lobby_M28_' .. name
        local rows, at = {}, 1
        for i, v in ipairs(values) do
            local key, text = v, v
            if type(v) == 'table' then key, text = v[1], ru and v[3] or v[2] end
            if key == default then at = i end
            table.insert(rows, { text = text, help = text, key = key })
        end
        table.insert(globalOpts, { default = at, label = tips[pref].title, help = tips[pref].description, key = 'M28' .. name, pref = pref, values = rows })
    end
    local units = { { 1, 'On', 'Вкл.' }, { 2, 'Off', 'Выкл.' }, { 3, '1 Unit at Most', 'Не больше 1 юнита' }, { 4, '2 Units at Most', 'Не больше 2 юнитов' }, { 5, '3 Units at Most', 'Не больше 3 юнитов' } }
    local yes = { { 1, 'On', 'Вкл.' }, { 2, 'Off', 'Выкл.' } }
    Add('TimeBetweenOrders', '1.0', { '1.0', '1.1', '1.2', '1.3', '1.4', '1.5', '2.0', '2.5', '3.0', '3.5', '4.0', '5.0', '6.0', '7.0', '8.0', '9.0', '10.0' })
    Add('Aggression', '1.0', { '0.1', '0.2', '0.3', '0.4', '0.5', '0.6', '0.7', '0.8', '0.9', '1.0', '1.1', '1.2', '1.3', '1.4', '1.5', '1.6', '1.7', '1.8', '1.9', '2.0', '2.5', '3.0', '4.0', '5.0' })
    Add('CPUPerformance', 2, yes)
    Add('PrioritiseBPs', 1, yes)
    Add('DodgeMicro', 1, units)
    Add('HoverMicro', 1, units)
    Add('Teammate', 1, yes)
end
