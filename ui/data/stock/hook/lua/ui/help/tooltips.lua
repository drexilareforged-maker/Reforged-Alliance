-- FA Remastered: "Report a Problem" in the game's menu (ui/data/hook/lua/ui/game/tabs.lua; Chris 2026-11-20)
Tooltips['esc_remaster_report'] = {
    title = 'Report a Problem',
    description = 'Asks for one line of what happened and writes a report file onto your Desktop: the log, the game so far, your settings and a description of your PC. Nothing is sent anywhere.',
}
-- Reforged (ours, 2026-12-01): the attack-move button of the orders panel (ui/data/stock/hook/lua/ui/game/orders.lua)
Tooltips['reforged_attack_move'] = {
    title = 'Attack-Move',
    description = 'Your units move to the place you click and attack every enemy they meet on the way. Hold Shift to queue it after their other orders. Alt and a right click on the ground does the same.',
    keyID = 'reforged_attack_move',
}
-- Reforged (ours, 2026-12-01): the engineering drone button of the orders panel, with the lobby option Engineering
-- Drones set to Every Faction (ui/data/stock/hook/lua/ui/game/orders.lua)
Tooltips['reforged_drone'] = {
    title = 'Engineering Drone',
    description = 'Builds a helper drone for this commander, at the cost of the UEF commander\'s drone upgrade: 120 mass and 2,400 energy over 40 seconds, while the commander goes on working. The drone assists its commander and can repair, reclaim and capture. Two at most.',
}
-- FA Remastered: the Options dialog's Tab Defaults button (ui/data/hook/lua/ui/dialogs/options.lua; Chris 2026-11-13)
Tooltips['options_tab_defaults'] = {
    title = 'Tab Defaults',
    description = 'Puts the options of the tab shown back to their defaults. Nothing is kept until OK or Apply; Cancel leaves them as they were.',
}

-- FA Remastered: the lobby's tooltips for our own AI (this file is a hook: the program reads it after the game's
-- /lua/ui/help/tooltips.lua, which stays as it is). The lobby asks for 'aitype_' .. the AI's key (lobby.lua
-- GetAITypes); without these our AIs showed "No Description". The four skills follow the engine's difficulty knobs
-- (fa-remaster/docs/ai-architecture.md 2.6: all with fair intel; the cheating twins add the lobby's AI cheat options).
do
    local skills = {
        recruit = { 'Recruit', 'Slow to react, gives few orders at a time, uses no micro and makes human-looking mistakes. For learning the game.' },
        veteran = { 'Veteran', 'Reacts in a few seconds, keeps a sound economy and fights with some micro. A relaxed game.' },
        commander = { 'Commander', 'Quick to react, keeps its economy tight and uses most of its micro. A real fight.' },
        supreme = { 'Supreme Commander', 'The fastest reactions, every micro skill and a tight opening: our AI at its best, still with fair intel.' },
    }
    local settings = ' Its personality, aggression, economy and teacher mode: "Remastered AI Settings..." in the slot\'s list.'
    for key, s in skills do
        Tooltips['aitype_remastered_' .. key] = {
            title = 'Remastered AI: ' .. s[1],
            description = s[2] .. ' Sees only what its units see.' .. settings,
        }
        Tooltips['aitype_remastered_' .. key .. '_cheat'] = {
            title = 'Remastered AIx: ' .. s[1],
            description = s[2] .. ' Cheats: the lobby\'s AI options give it more resources and faster building.' .. settings,
        }
    end
end
-- [flowfield rel51] (2026-12-09) the single-player lobby's Pathfinding option (lua/ui/lobby/lobbyOptions.lua
-- ReforgedPathingOption, offered by lua/ui/lobby/lobby.lua in the main menu's Skirmish only): the option and its values
Tooltips['Lobby_Reforged_Pathing'] = {
    title = 'Pathfinding',
    description = 'How units find their way across the map. Classic: the original game\'s path searches. Flow Fields (experimental): group moves share flow fields, so big armies start moving at once. Single-player games only.',
}
Tooltips['lob_ReforgedPathing_classic'] = {
    title = 'Classic',
    description = 'The original game\'s path searches, one unit at a time.',
}
Tooltips['lob_ReforgedPathing_flowfield'] = {
    title = 'Flow Fields (experimental)',
    description = 'Group moves share flow fields: big armies start moving at once. An experimental test of Reforged\'s new pathing, in single-player games only.',
}
-- [flowfield rel51, phase 2] (2026-12-09) the tooltips of the lobby options that now have a pref (lua/ui/lobby/lobbyOptions.lua:
-- the Game Options dialog shows the pref's tooltip; without an entry it showed the pref's own name and "No Description")
Tooltips['Lobby_Remaster_Day_Start'] = { title = 'Time of Day', description = 'The hour the game starts at.' }
Tooltips['Lobby_Remaster_Day_Length'] = { title = 'Length of Day', description = 'How long a whole day and night take in game time.' }
Tooltips['Lobby_Remaster_Weather'] = { title = 'Weather', description = 'The weather of the game. With the map\'s own light there is none.' }
Tooltips['Lobby_Remaster_Map_Edge'] = { title = 'Map Edge', description = 'What lies round the map, where no unit can go.' }
Tooltips['Lobby_Remaster_Sim_Order'] = { title = 'Simulation Order', description = 'How the game works out each moment. Both give the same game on every player\'s machine.' }
Tooltips['Lobby_Reforged_Share'] = { title = 'Share on Defeat', description = 'What becomes of a defeated player\'s units.' }
Tooltips['Lobby_Reforged_Drones'] = { title = 'Engineering Drones', description = 'Which commanders may have the UEF commander\'s helper drones.' }
Tooltips['Lobby_Remaster_Watch_After_Defeat'] = { title = 'Watch after Defeat', description = 'What your view does when your army is defeated and the game goes on.' }
-- [cheats] (2026-12-10) the game's own lobby option Cheating (lua/ui/lobby/lobbyOptions.lua, the LAN lobby): how to reach
-- the cheat tools, which the game's own text never said (the launcher's Skirmish option Cheats says the same)
Tooltips['Lobby_Gen_CheatsEnabled'] = {
    title = 'Cheating',
    description = "Turns on the game's own cheat tools, for everyone in the game. Alt+F2 opens the create-unit menu: tick units and press Create, or double-click one, and they appear where the mouse was. Alt+T teleports the selection to the mouse, Ctrl+Alt+B gives 10,000 mass and energy, Alt+Delete removes the selection, Alt+N stops all damage to units, Ctrl+Alt+Z reveals the map. More typed in the command palette (Ctrl+Shift+P): ai_InstaBuild, ai_FreeBuild, KillAll, SimLua. With the Reforged (Alt) key preset, the debug keys replace its Alt+T, N, D, B, V, A, Q and W orders in this game.",
}
Tooltips['lob_CheatsEnabled_true'] = {
    title = 'On',
    description = "Cheats on: Alt+F2 opens the create-unit menu.",
}
