-- Reforged's in-game QoL of 2026-12-01 on the original game's scripts (the QoL list's parts B and C): the score board,
-- the economy panel and its one-click upgrades, Notify's sync, map painting (the mouse, the simulation's round trip,
-- allies only), the chat's commands, mute and cooldown, the hotkey labels, the commander's upgrades on one bar, the
-- Reforged options, and (with -Options 'Victory=decapitation;ReforgedOverflow=off') decapitation and the overflow
-- switch. Run by tools/reforged_tests.ps1 -Test reforged_qol.lua: Seton's Clutch, 1 the player and 2 an allied
-- Reforged AI on one team, 3 an enemy Rush AI; cheats on; the test callbacks TestSpawn and TestKillCommander.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end

ForkThread(function()
    WaitSeconds(5)
    local hud = import('/moho64ui/reforged/hud.lua')
    local paint = import('/moho64ui/reforged/paint.lua')
    local chat = import('/moho64ui/reforged/chat.lua')
    local orders = import('/lua/ui/game/orders.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local cdr = GetArmyAvatars()[1]
    check("the in-game information is up", hud.State.created, true)
    if not cdr or not view then
        check("a commander and a world view", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 90)
    WaitSeconds(3)

    -- 1. the options: ours in the Interface tab, with their tips
    local opts = import('/lua/options/options.lua').options
    local keys = {}
    for _, item in opts.ui.items do keys[item.key] = true end
    local want = { 'reforged_score_board', 'reforged_economy_panel', 'reforged_stall_warning', 'reforged_notify',
        'reforged_map_paint', 'reforged_hotkey_labels', 'reforged_upgrades_all_slots', 'reforged_rings_all', 'reforged_icon_scale' }
    local missing = {}
    for _, k in want do if not keys[k] then table.insert(missing, k) end end
    check("the Interface tab has our nine options", table.concat(missing, ' '), '')
    local tips = import('/lua/ui/help/tooltips.lua').Tooltips
    check("their tips are the game's tooltips", tips['options_reforged_map_paint'] ~= nil, true)

    -- 2. the score board: the player and the ally, not the enemy
    local names = {}
    for _, row in hud.State.board do table.insert(names, row.name) end
    -- (in the score panel's steady order since 2026-12-08: by team, then army number)
    check("the board's rows in army order", table.concat(names, ','), 'Commander,Ally')
    table.sort(names)
    check("the score board's rows: own and allied armies only", table.concat(names, ','), 'Ally,Commander')
    local mine
    for _, row in hud.State.board do if row.name == 'Commander' then mine = row end end
    check("the player's row has five values", mine and table.getn(mine.values), 5)
    LOG("TEST note: the board's row: " .. (mine and table.concat(mine.values, ' ') or '-'))

    -- 3. the economy panel: extractors counted by the simulation; the one-click upgrade
    check("the economy counts came", hud.State.economy ~= nil, true)
    local mx, mz = home[1] + 12, home[3] + 12
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb1103', army = 1, x = mx, z = mz, count = 3 } }, false)
    WaitSeconds(3)
    local e = hud.State.economy or {}
    check("three tech 1 extractors counted", (e[1] or 0) >= 3, true)
    local before = table.getn(GetSelectedUnits() or {})
    -- (since 2026-12-11 a press starts one, Shift five, each only while the economy carries it: the economy stood in
    -- for here; ui/tests/extractor_upgrade.lua checks the counts, the order and the economy)
    local RealEconomy = _G.GetEconomyTotals
    _G.GetEconomyTotals = function()
        return { income = { MASS = 100, ENERGY = 1000 }, lastUseRequested = { MASS = 0, ENERGY = 0 }, stored = { MASS = 0, ENERGY = 0 } }
    end
    local told = hud.UpgradeExtractors(1, 5)
    _G.GetEconomyTotals = RealEconomy
    check("Upgrade T1 with Shift tells the idle tech 1 extractors (up to five)", told >= 3, true)
    check("the selection is put back", table.getn(GetSelectedUnits() or {}), before)
    WaitSeconds(3)
    e = hud.State.economy or {}
    check("the extractors are upgrading", (e.up or 0) >= 3, true)
    LOG(string.format("TEST note: extractors T1 %s T2 %s T3 %s up %s", tostring(e[1]), tostring(e[2]), tostring(e[3]), tostring(e.up)))

    -- 4. Notify: the commander's upgrade goes through the sync (the player's own is not shown to themselves)
    local heard = {}
    local NotifyBefore = hud.Notify
    hud.Notify = function(list)
        for _, n in list or {} do table.insert(heard, n) end
        return NotifyBefore(list)
    end
    SelectUnits({ cdr })
    IssueCommand("UNITCOMMAND_Script", { TaskName = 'EnhanceTask', Enhancement = 'AdvancedEngineering' }, false)
    SelectUnits(nil)
    WaitSeconds(2)
    local started
    for _, n in heard do if n.what == 'start' and n.work == 'AdvancedEngineering' and n.army == 1 then started = n end end
    check("the commander's upgrade start came through the sync", started ~= nil, true)
    local noticesBefore = table.getn(hud.State.notices)
    hud.Notify({ { army = 2, unit = 'uel0001', work = 'AdvancedEngineering', what = 'done' } })
    local last = hud.State.notices[table.getn(hud.State.notices)] or ''
    check("an ally's upgrade is a notice", table.getn(hud.State.notices) == noticesBefore + 1 and string.find(last, "Ally's commander") ~= nil, true)
    LOG("TEST note: " .. last)
    hud.Notify({ { army = 3, unit = 'url0001', work = 'StealthGenerator', what = 'start' } })
    check("an enemy's is not", table.getn(hud.State.notices), noticesBefore + 1)
    hud.Notify = NotifyBefore

    -- 5. map painting: a stroke drawn with the mouse goes through the simulation and shows; allies' only
    local strokesBefore = table.getn(paint.State.strokes)
    local function screen(at)
        local p = view:Project(at)
        return view.Left() + p.x, view.Top() + p.y
    end
    local x0, y0 = screen({ home[1] - 10, home[2], home[3] })
    local x1, y1 = screen({ home[1] + 10, home[2], home[3] + 6 })
    -- (a window made with -NoSize is hidden at a size the world view cannot project into: the points come back far
    -- outside it. That is the runner's, not the feature's: the mouse part is then noted and left out, and the rest of
    -- this section, which needs no mouse, still runs)
    local W, H = view.Width(), view.Height()
    local function Inside(x, y) return x >= view.Left() - 1 and x <= view.Left() + W + 1 and y >= view.Top() - 1 and y <= view.Top() + H + 1 end
    local projects = Inside(x0, y0) and Inside(x1, y1)
    if not projects then
        LOG("TEST note: map painting by mouse skipped: the world view's projection is invalid here (" .. tostring(x0) .. ", " .. tostring(y0) .. "; a hidden window of a size the view cannot use): not a failure of the feature")
        strokesBefore = strokesBefore - 1   -- (the later counts expect the mouse's stroke)
    else
        moho64ui_MouseMove(x0, y0)
        WaitSeconds(0.1)
        moho64ui_MouseButton('Right', true, x0, y0, 'Ctrl Alt')
        for i = 1, 8 do
            moho64ui_MouseMove(x0 + (x1 - x0) * i / 8, y0 + (y1 - y0) * i / 8)
            WaitSeconds(0.05)
        end
        moho64ui_MouseButton('Right', false, x1, y1, 'Ctrl Alt')
        WaitSeconds(1.5)
        local sent = paint.State.sent
        check("the stroke was sent", sent ~= nil and sent.Points ~= nil, true)
        LOG("TEST note: the stroke's points: " .. tostring(sent and sent.Points and table.getn(sent.Points) / 3))
        check("it came back through the simulation and shows", table.getn(paint.State.strokes), strokesBefore + 1)
        check("the right press gave no move order", table.getn(cdr:GetCommandQueue() or {}) <= 1, true)
    end
    paint.Received({ { army = 3, points = { 0, 0, 0, 10, 0, 10 }, color = 1 } })
    check("an enemy's stroke is not shown", table.getn(paint.State.strokes), strokesBefore + 1)
    paint.Received({ { army = 2, points = { 0, 0, 0, 10, 0, 10 }, color = 1 } })
    check("an ally's is", table.getn(paint.State.strokes), strokesBefore + 2)
    -- a click without a stroke wipes the painter's own
    if projects then
        moho64ui_MouseButton('Right', true, x0, y0, 'Ctrl Alt')
        moho64ui_MouseButton('Right', false, x0, y0, 'Ctrl Alt')
        WaitSeconds(1.5)
        check("Ctrl, Alt and a right click wipes the player's own strokes", table.getn(paint.State.strokes), strokesBefore + 1)
    end

    -- 6. the chat: commands, mute, the cooldown
    check("/mute is ours", chat.Typed('/mute Enemy'), true)
    check("the enemy is muted", chat.Muted()['enemy'] ~= nil, true)
    check("their chat is hidden", chat.Hidden('Enemy', { Chat = true, text = 'hello', to = 'all' }), true)
    check("/unmute", chat.Typed('/unmute enemy'), true)
    check("their chat shows again", chat.Hidden('Enemy', { Chat = true, text = 'hello', to = 'all' }), false)
    local okLines = 0
    for i = 1, 5 do if not chat.Typed('line ' .. i) then okLines = okLines + 1 end end
    check("five lines go", okLines, 5)
    check("the sixth in ten seconds waits", chat.Typed('line 6'), true)
    check("a taunt goes", chat.Typed('/3'), false)
    check("a second taunt within fifteen seconds waits", chat.Typed('/4'), true)
    local flood = 0
    for i = 1, 9 do if chat.Hidden('Ally', { Chat = true, text = 'x' .. i }) then flood = flood + 1 end end
    check("a player posting nine lines at once has the last three hidden", flood, 3)
    check("/report outside an online game says so", chat.Typed('/report Enemy rude'), true)
    check("/help", chat.Typed('/help'), true)
    LOG("TEST note: chat answers: " .. table.concat(chat.State.answers, ' | '))

    -- 7. the hotkey labels, and the commander's upgrades on one bar
    SelectUnits({ cdr })
    WaitSeconds(1)
    local labels = orders.ReforgedKeyLabels()
    local list = {}
    for k, v in labels do table.insert(list, k .. '=' .. v) end
    table.sort(list)
    LOG("TEST note: hotkey labels " .. table.concat(list, ' '))
    check("the move button shows its key", labels['RULEUCC_Move'] ~= nil, true)
    local C = import('/lua/ui/game/construction.lua')
    if C.controls and C.controls.enhancementTab then
        C.controls.enhancementTab:SetCheck(true)
        WaitSeconds(0.5)
        -- (2026-12-09, fix 39: off at first, each slot tab its own slot's upgrades as in the original game; on, every
        -- slot's. ui/tests/upgrade_slots.lua clicks through every faction's commanders and support commanders)
        local Prefs = import('/lua/user/prefs.lua')
        check("Commander Upgrades on One Bar is off at first", Prefs.GetOption('reforged_upgrades_all_slots'), 0)
        local own, shown = C.ReforgedOneBar('LCH')
        local backOwn = C.ReforgedOneBar('Back')
        local rightOwn = C.ReforgedOneBar('RCH')
        LOG(string.format("TEST note: upgrades: left arm %d, back %d, right arm %d; on the left arm's bar %d", own, backOwn, rightOwn, shown))
        check("off: the left arm's bar shows its own upgrades only", shown, own)
        local o = Prefs.GetFromCurrentProfile('options') or {}
        o.reforged_upgrades_all_slots = 1
        Prefs.SetToCurrentProfile('options', o)
        own, shown = C.ReforgedOneBar('LCH')
        check("on: the left arm's bar shows every slot's upgrades", shown, own + backOwn + rightOwn)
        o.reforged_upgrades_all_slots = 0
        Prefs.SetToCurrentProfile('options', o)
    else
        check("the build panel's enhancement tab", false, true)
    end
    SelectUnits(nil)

    -- 9. hotbuild (2026-12-02): the keys in the key map, a family's key starts placing its lowest tier, again the next;
    -- the build icons show their keys; the mass markers' size
    local map = import('/lua/keymap/keymapper.lua').GetCurrentKeyMap() or {}
    check("Alt-E is the extractor's hotbuild key", map['Alt-E'], 'reforged_hotbuild_extractor')
    check("Alt-F the land factory's", map['Alt-F'], 'reforged_hotbuild_land')
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local CMm = import('/lua/ui/game/commandmode.lua')
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    HB.Press('reforged_hotbuild_extractor')
    local mode = CMm.GetCommandMode()
    check("Alt-E with the commander: placing a tech 1 extractor", mode and mode[1] == 'build' and mode[2] and mode[2].name, 'ueb1103')
    CMm.EndCommandMode(true)
    -- (an engineer for the power key: the original's commander builds no hydrocarbon plant, its engineers do)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0105', army = 1, x = home[1] - 8, z = home[3] - 8, count = 1 } }, false)
    WaitSeconds(2)
    local engineers = {}
    UISelectionByCategory('ENGINEER TECH1 MOBILE', false, false, false, false)
    for _, u in GetSelectedUnits() or {} do if not EntityCategoryContains(categories.COMMAND, u) then table.insert(engineers, u) end end
    check("a tech 1 engineer to build with", engineers[1] ~= nil, true)
    SelectUnits({ engineers[1] })
    WaitSeconds(0.5)
    HB.Press('reforged_hotbuild_power')
    local first = HB.State.built
    HB.Press('reforged_hotbuild_power')
    local second = HB.State.built
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    LOG("TEST note: power, pressed twice: " .. tostring(first) .. ", then " .. tostring(second))
    check("the power key, pressed again, goes on to the next of its family", first ~= nil and second ~= nil and first ~= second, true)
    CMm.EndCommandMode(true)
    local C2 = import('/lua/ui/game/construction.lua')
    if C2.controls and C2.controls.constructionTab then C2.controls.constructionTab:SetCheck(true) end
    WaitSeconds(0.5)
    local keys = C2.ReforgedBuildKeys()
    local listed = {}
    for id, k in keys do table.insert(listed, id .. '=' .. k) end
    table.sort(listed)
    LOG("TEST note: build icon keys " .. table.concat(listed, ' '))
    check("the extractor's build icon shows A+E", keys['ueb1103'], 'A+E')
    SelectUnits(nil)
    ConExecute("ui_DepositIconScale 2")
    check("Mass Marker Size 200%", moho64ui_Looks().depositScale, 2)
    ConExecute("ui_DepositIconScale 1")

    -- 8. decapitation and the overflow switch (only in that game's options)
    if options.Victory == 'decapitation' then
        SimCallback({ Func = 'TestKillCommander', Args = { army = 2 } }, false)
        WaitSeconds(12)
        local armies = GetArmiesTable().armiesTable
        check("decapitation: the ally without its commander plays on (the player still has one)", armies[2].outOfGame and true or false, false)
        SimCallback({ Func = 'TestKillCommander', Args = { army = 3 } }, false)
        WaitSeconds(12)
        armies = GetArmiesTable().armiesTable
        check("decapitation: the enemy, a team of one, is out with its commander", armies[3].outOfGame and true or false, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
