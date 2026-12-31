-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-063 to 065) Reforged's score board finished: the mass and energy columns'
-- switch (income, balance, storage) and the mouse over a figure, the simulation's figures (Sync.ReforgedBoard), the
-- clicks on a line (giving mass and units to an ally, asking in the team chat), the player's own line first, the map
-- line, "Unit cap reached" once; the enemy's figures sent only to a watcher. /moho64ui/reforged/hud.lua, our fixes'
-- simInit.lua, the UserSync.lua hook.
-- Run by work/ui3/checks/run_test_ui3.ps1 -Test score_board_ui3.lua -ThreeArmies -Callbacks: Seton's Clutch, 1 the
-- player and 2 an allied Reforged AI on one team, 3 an enemy Rush AI; cheats on; the test callback TestSpawn.
-- With -Options 'ReforgedMode=vanilla' it checks that a Vanilla game has none of it.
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
local function own(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end

import('/lua/user/prefs.lua').SetOption('reforged_score_table', 'two')  -- (this test reads the two tables' lines; the one: scoretable298.lua)
ForkThread(function()
    WaitSeconds(5)
    local hud = import('/moho64ui/reforged/hud.lua')
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    if options.ReforgedMode == 'vanilla' then
        WaitSeconds(4)
        check("Vanilla: no in-game information", hud.State.created, false)
        check("Vanilla: no board figures", hud.State.figures, nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the in-game information is up", hud.State.created, true)
    WaitSeconds(3)
    local figures = hud.State.figures or {}
    check("figures for the player and the ally", figures[1] ~= nil and figures[2] ~= nil, true)
    check("none for the enemy (not sent to a player while the game goes on)", figures[3], nil)
    check("the player's storage known", (figures[1] and figures[1].mm or 0) > 0, true)
    local board = hud.State.board or {}
    local names = {}
    for _, row in board do table.insert(names, row.name) end
    check("the lines: the player's own first, then the ally (no enemy)", table.concat(names, ','), 'Commander,Ally')

    -- 1. the switch: income, balance, storage, back to income (kept in the profile)
    local Prefs = import('/lua/user/prefs.lua')
    Prefs.SetToCurrentProfile('reforged_board_eco', nil)
    check("the columns start on income", hud.EcoMode(), 'income')
    check("a click: balance", hud.NextEcoMode(), 'balance')
    check("kept in the profile", Prefs.GetFromCurrentProfile('reforged_board_eco'), 'balance')
    check("a click: storage", hud.NextEcoMode(), 'storage')
    WaitSeconds(0.2)
    local f1 = hud.State.figures[1]
    local mass = hud.State.board[1] and hud.State.board[1].values[1]
    check("storage: the player's line shows what is stored", mass == string.format('%d', math.floor(f1.ms + 0.5)) or mass == string.format('%.1fk', f1.ms / 1000), true)
    check("a click: back to income", hud.NextEcoMode(), 'income')
    local first = hud.State.board[1] and hud.State.board[1].values[1] or ''
    check("income is signed", string.sub(first, 1, 1) == '+', true)

    -- 2. the mouse over a figure: every line shows what is stored
    -- (the board: the hud module's local controls.board, an upvalue of its functions)
    local boardGroup = nil
    do
        for _, fn in hud do
            if type(fn) == 'function' and not boardGroup then
                pcall(function()
                    local i = 1
                    while true do
                        local n, v = debug.getupvalue(fn, i)
                        if not n then break end
                        if n == 'controls' and type(v) == 'table' and v.board then boardGroup = v.board end
                        i = i + 1
                    end
                end)
            end
        end
    end
    check("the board found", boardGroup ~= nil and boardGroup.rows ~= nil and boardGroup.rows[1] ~= nil, true)
    if boardGroup and boardGroup.rows and boardGroup.rows[1] then
        local r = boardGroup.rows[1]
        local x = r.Left() + 16 + hud.NameColumn() + 20   -- (in the mass column)
        r.back.HandleEvent(r.back, { Type = 'MouseEnter', MouseX = x, MouseY = r.Top() + 5, Modifiers = {} })
        r.back.HandleEvent(r.back, { Type = 'MouseMotion', MouseX = x, MouseY = r.Top() + 5, Modifiers = {} })
        check("over a mass figure: storage shown", hud.State.hoverStorage, true)
        check("the switch says Stored meanwhile", boardGroup.mode.label:GetText(), 'Stored')
        local shown = hud.State.board[1] and hud.State.board[1].values[1]
        check("the player's line: what is stored", string.sub(shown or '+', 1, 1) ~= '+', true)
        r.back.HandleEvent(r.back, { Type = 'MouseMotion', MouseX = r.Left() + 16 + hud.NameColumn() + 44 + 50 + 20, MouseY = r.Top() + 5, Modifiers = {} })
        check("over the units: income again", hud.State.hoverStorage, false)
        r.back.HandleEvent(r.back, { Type = 'MouseMotion', MouseX = x, MouseY = r.Top() + 5, Modifiers = {} })
        r.back.HandleEvent(r.back, { Type = 'MouseExit', MouseX = x, MouseY = r.Top() + 5, Modifiers = {} })
        check("the mouse gone: income again", hud.State.hoverStorage, false)
        check("the switch says Income again", boardGroup.mode.label:GetText(), 'Income')
        -- a Ctrl+click on the player's own mass: "Give me mass" to the team
        local done = r.back.HandleEvent(r.back, { Type = 'ButtonPress', MouseX = x, MouseY = r.Top() + 5, Modifiers = { Ctrl = true, Left = true } })
        check("Ctrl+click on the own mass is taken", done, true)
        check("it asks the team for mass", hud.State.said, 'Give me mass')
        -- a plain click does nothing
        check("a plain click is not taken", r.back.HandleEvent(r.back, { Type = 'ButtonPress', MouseX = x, MouseY = r.Top() + 5, Modifiers = { Left = true } }), false)
    end
    check("Shift on the own energy: who needs it", hud.LineClick(1, 2, true, false) and hud.State.said, 'Who needs energy?')
    check("Ctrl on the ally's mass: asks them", hud.LineClick(2, 1, false, true) and hud.State.said, 'Ally, give me mass')
    check("Ctrl on the ally's units: asks for an engineer", hud.LineClick(2, 3, false, true) and hud.State.said, 'Ally, give me an engineer')
    check("not to an enemy: giving mass", hud.GiveResources(3, 'mass'), 0)

    -- 3. Shift+click on the ally's mass: what fills their storage, at most a quarter of the player's
    local waited = 0
    while waited < 90 do
        local f2 = hud.State.figures[2]
        if f2 and f2.mm - f2.ms > 60 then break end
        WaitSeconds(1)
        waited = waited + 1
    end
    local f2 = hud.State.figures[2]
    check("the ally has room for mass", f2 and f2.mm - f2.ms > 60, true)
    local e = GetEconomyTotals()
    local mine = e.stored.MASS
    local room = f2.mm - f2.ms
    local before = f2.ms
    local sent = hud.GiveResources(2, 'mass')
    check("sent: the room or a quarter of the player's, whichever is less", sent, math.floor(math.min(room, mine * 0.25)))
    check("the ally's storage shown higher at once", math.abs(hud.State.figures[2].ms - (before + sent)) < 1, true)
    WaitSeconds(1.5)
    local after = GetEconomyTotals().stored.MASS
    check("the player's mass went down by about that", after < mine - sent * 0.6, true)
    LOG(string.format("TEST note: mass before %.0f, sent %d, after %.0f; the ally's room was %.0f", mine, sent, after, room))

    -- 4. Shift+click on the ally's units: the selected units given, the commander kept
    local cdr = GetArmyAvatars()[1]
    SelectUnits({ cdr })
    check("the commander alone is not given", hud.GiveUnits(2), 0)
    local home = cdr:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0201', army = 1, x = home[1] + 8, z = home[3] + 8, count = 3 } })
    WaitSeconds(1)
    local tanks = own('LAND MOBILE DIRECTFIRE TECH1')
    check("three tanks of the player's", table.getn(tanks), 3)
    local mixed = { cdr }
    for _, u in tanks do table.insert(mixed, u) end
    SelectUnits(mixed)
    check("the three given (with the commander selected)", hud.GiveUnits(2), 3)
    local kept = GetSelectedUnits() or {}
    check("the commander stays selected", table.getn(kept) == 1 and kept[1] == cdr, true)
    WaitSeconds(1)
    check("the player has no tanks now", table.getn(own('LAND MOBILE DIRECTFIRE TECH1')), 0)
    check("the commander is still the player's", table.getn(own('COMMAND')), 1)

    -- 5. the map line and its tip
    local line = hud.State.mapLine or ''
    check("the map line: the Share Units option", string.find(line, "Units to a teammate", 1, true) ~= nil, true)
    check("the map line: the size", string.find(line, "10x10 km", 1, true) ~= nil or string.find(line, "km", 1, true) ~= nil, true)
    check("the map line: the map's name", string.find(line, "Seton", 1, true) ~= nil, true)
    LOG("TEST note: map line '" .. line .. "'")

    -- 6. "Unit cap reached" once (the score's own figures made to say so)
    local scores = import('/lua/ui/game/score.lua').currentScores
    local g = scores and scores[1] and scores[1].general
    if g and g.currentcap and g.currentunits then
        local was = g.currentunits.count
        g.currentunits.count = g.currentcap.count
        if boardGroup then boardGroup:Refresh() end
        check("Unit cap reached, said", hud.State.capSaid, true)
        local notices = table.getn(hud.State.notices)
        if boardGroup then boardGroup:Refresh() end
        check("and only once", table.getn(hud.State.notices), notices)
        g.currentunits.count = was
    else
        check("the score's unit figures", false, true)
    end

    -- 7. a watcher is sent every army's figures (the player made one: the focus on nobody, as cheats allow)
    ConExecute('SetFocusArmy -1')
    WaitSeconds(3)
    check("a watcher: the enemy's figures sent", (hud.State.figures or {})[3] ~= nil, true)

    LOG("TEST done: " .. failed .. " failed")
end)
