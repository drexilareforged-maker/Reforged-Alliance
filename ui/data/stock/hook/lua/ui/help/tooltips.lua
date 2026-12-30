-- FA Remastered: "Report a Problem" in the game's menu (ui/data/hook/lua/ui/game/tabs.lua;, by request)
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
-- FA Remastered: the Options dialog's Tab Defaults button (ui/data/hook/lua/ui/dialogs/options.lua;, by request)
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
-- ([U3] 2026-12-11)
Tooltips['Lobby_Reforged_Cap_Share'] = { title = 'Unit Cap on Defeat', description = 'What becomes of a defeated army\'s unit cap.' }
Tooltips['Lobby_Reforged_Give'] = { title = 'Giving Units', description = 'Whether players may give their units to teammates during the game.' }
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
-- Reforged (builder fact, 2026-12-11; clean-room F-sim-385): the Fire Beetle's Detonate button (its blueprint's
-- order override of the production toggle, data/fixes-stock/rules/51-unit-abilities.lua; a Reforged game only)
Tooltips['reforged_detonate'] = {
    title = 'Detonate',
    description = 'Sets the selected Fire Beetles off at once.',
}
-- Reforged (builder fact, 2026-12-11; clean-room F-sim-388): the Salem's stay-in-water switch (its blueprint's order
-- override of the weapon toggle, data/fixes-stock/rules/55-unit-modes.lua; a Reforged game only)
Tooltips['reforged_stay_in_water'] = {
    title = 'Stay in Water',
    description = 'On: the Salem keeps to the water and goes around land. Off: it walks onto land.',
}

-- Reforged (ours, 2026-12-11): the automatic overcharge button of the orders panel (ui/data/stock/hook/lua/ui/game/orders.lua)
Tooltips['reforged_auto_overcharge'] = {
    title = 'Automatic Overcharge',
    description = 'While on, the commander fires its overcharge by itself at an enemy in range whenever it has the energy stored, at most once every five seconds. It does not fire while building, repairing, reclaiming, capturing, upgrading or with the manual overcharge armed. Click again to turn it off.',
}
-- Reforged (ours, 2026-12-11; ui.md F-ui-088): the game menu's added rows (ui/data/stock/hook/lua/ui/game/tabs.lua)
Tooltips['reforged_menu_keybindings'] = {
    title = 'Key Bindings',
    description = 'Opens the window where every key of the game is set. The same window opens with F1.',
}
Tooltips['reforged_menu_notify'] = {
    title = 'Notify Management',
    description = 'Opens the window that sets the notices of your allies\' upgrades and builds, their texts and labels.',
}
Tooltips['reforged_menu_scenario'] = {
    title = 'Scenario',
    description = 'Opens a window with the map, the objective, the players and the game options of this game.',
}

-- (2026-12-20) the LOUD AI's lobby entry (lua/ui/lobby/aitypes.lua; the game options of its strength and adaptive settings
-- are in lobbyOptions.lua). English, and Russian when the game's language is Russian. The credit is the LOUD project's ask.
do
    local l = ''
    pcall(function() l = string.lower(tostring(rawget(_G, '__language') or '')) end)
    local ru = (l == 'ru' or string.sub(l, 1, 3) == 'ru-' or string.sub(l, 1, 3) == 'ru_')
    if ru then
        Tooltips['aitype_loud'] = {
            title = 'ИИ: LOUD',
            description = 'ИИ проекта LOUD для Reforged: строит несколько баз, ведёт сильную экономику и атакует волнами. Силу и приспособление ИИ задают настройки игры «Сила ИИ LOUD» и «Подстройка ИИ LOUD». Работает только в играх Reforged, на любой карте: если на карте нет маркеров путей, игра создаёт их при запуске (файл карты не меняется). Если старт ближе 20 единиц к краю карты, этот слот займёт ИИ Reforged. Опция «Без раша» игры работает и для него. LOUD AI by Sprouto and the LOUD team.',
        }
    else
        Tooltips['aitype_loud'] = {
            title = 'AI: LOUD',
            description = 'The LOUD project\'s AI, for Reforged: it builds several bases, keeps a strong economy and attacks in waves. Its strength and how it adapts are the game options "LOUD AI Strength" and "LOUD AI Adaptive". Reforged games only, on any map: where a map has no AI path markers the game makes them when it starts (the map file is not changed). A start less than 20 units from the map\'s edge gets the Reforged AI instead. The game\'s No Rush option works for it as well. LOUD AI by Sprouto and the LOUD team.',
        }
    end
    Tooltips['Lobby_Loud_Mult'] = { title = ru and 'Сила ИИ LOUD' or 'LOUD AI Strength', description = ru and 'Во сколько раз ИИ LOUD быстрее строит и добывает. Выше 1 — это уже читерство ИИ. LOUD AI by Sprouto and the LOUD team.' or 'How much faster the LOUD AI builds and gathers. Above 1 the AI cheats. LOUD AI by Sprouto and the LOUD team.' }
    Tooltips['Lobby_Loud_Adaptive'] = { title = ru and 'Подстройка ИИ LOUD' or 'LOUD AI Adaptive', description = ru and 'Как ИИ LOUD меняет свои бонусы по ходу игры: по соотношению сил, по времени или и так и так.' or 'How the LOUD AI changes its bonus as the game goes on: by how the armies compare, by time, or both.' }
end
-- [onekind] (2026-12-27) the reclaim button says that a box can be dragged, and what Alt does in it (/moho64ui/lua/areareclaim.lua)
if Tooltips['reclaim'] then
    Tooltips['reclaim'].description = 'Takes the mass and energy of a wreck, a tree or a rock. Drag a box to take everything in it. Hold Alt and begin the box on a wreck, a tree, a rock or one of your own buildings to take only that kind.'
end
-- [m28] (2026-12-29) M28's entries in the lobby (lua/ui/lobby/aitypes.lua) and its options (lobbyOptions.lua), with the credit its
-- licence asks for. English, and Russian when the game's language is Russian; the names stay as they are.
do
    local l = ''
    pcall(function() l = string.lower(tostring(rawget(_G, '__language') or '')) end)
    local ru = (l == 'ru' or string.sub(l, 1, 3) == 'ru-' or string.sub(l, 1, 3) == 'ru_')
    local credit = ru and ' M28AI, автор maudlin27, CC BY-NC-SA 4.0, изменён для Reforged.' or ' M28AI by maudlin27, CC BY-NC-SA 4.0, changed for Reforged.'
    local forms = {
        { '', '', 'Adapts to the map and the enemy and controls its units closely.', 'Подстраивается под карту и врага и точно управляет своими юнитами.' },
        { 'e', ' Easy', 'The same economy, with most of the close control of units switched off.', 'Та же экономика, но точное управление юнитами почти выключено.' },
        { 'air', ' Air', 'Prefers aircraft to land units.', 'Предпочитает авиацию наземным войскам.' },
        { 'land', ' Land', 'Prefers land units to aircraft.', 'Предпочитает наземные войска авиации.' },
        { 'rush', ' Rush', 'Prefers many land units of low tech.', 'Предпочитает много наземных юнитов низкого уровня.' },
        { 'tech', ' Tech', 'Tries to win by higher technology.', 'Старается победить за счёт технологий.' },
        { 'turtle', ' Turtle', 'Prefers point defences and a strong base.', 'Предпочитает оборонительные башни и крепкую базу.' },
        { 'navy', ' Navy', 'Prefers ships to land units and aircraft.', 'Предпочитает корабли наземным войскам и авиации.' },
        { 'random', ' Random', 'Takes one of the forms by chance when the game starts.', 'Случайно выбирает один из стилей при запуске игры.' },
    }
    for _, f in forms do
        Tooltips['aitype_m28ai' .. f[1]] = { title = 'AI: M28' .. f[2], description = (ru and f[4] or f[3]) .. credit }
        Tooltips['aitype_m28ai' .. f[1] .. 'cheat'] = { title = 'AIx: M28' .. f[2],
            description = (ru and f[4] or f[3]) .. (ru and ' Читерит: доход и скорость постройки вдвое больше.' or ' Cheats: twice the income and build speed.') .. credit }
    end
    local options = {
        Lobby_M28_TimeBetweenOrders = { 'M28 Time Between Orders', 'The shortest time in seconds between two orders to most units. Higher is weaker.', 'M28: интервал приказов', 'Наименьшее время в секундах между двумя приказами большинству юнитов. Чем больше, тем слабее ИИ.' },
        Lobby_M28_Aggression = { 'M28 Enemy Strength Estimate', 'How strong M28 believes enemy units to be. Below 1.0 it attacks sooner.', 'M28: оценка силы врага', 'Насколько сильными M28 считает вражеские юниты. Ниже 1.0 он атакует раньше.' },
        Lobby_M28_CPUPerformance = { 'M28 Simpler Calculations', 'Faster to run, plays weaker.', 'M28: упрощённые расчёты', 'Меньше нагружает процессор, но играет слабее.' },
        Lobby_M28_PrioritiseBPs = { 'M28 Prefers Strongest Units', 'On: it builds the units it rates strongest. Off: more variety.', 'M28: лучшие юниты', 'Вкл.: строит юниты, которые считает сильнейшими. Выкл.: больше разнообразия.' },
        Lobby_M28_DodgeMicro = { 'M28 Dodging', 'With how many units at once it steps aside from slow shots and bombs. The Easy form never does.', 'M28: уклонение', 'Сколько юнитов одновременно уклоняются от медленных снарядов и бомб. Easy никогда этого не делает.' },
        Lobby_M28_HoverMicro = { 'M28 Aircraft Control', 'How many aircraft at once it slows down to use them better. The Easy form never does.', 'M28: управление авиацией', 'Сколько самолётов одновременно он замедляет, чтобы лучше их использовать. Easy никогда этого не делает.' },
        Lobby_M28_Teammate = { 'M28 Helps Teammates', 'Whether it helps allied players, for example by giving them units and extractors.', 'M28: помощь союзникам', 'Помогает ли он союзникам, например отдаёт им юниты и экстракторы.' },
    }
    for pref, o in options do
        Tooltips[pref] = { title = ru and o[3] or o[1], description = (ru and o[4] or o[2]) .. credit }
    end
end
