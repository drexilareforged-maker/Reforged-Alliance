-- [Q3-ui2] (2026-12-11) Reforged's control groups and selection keys (ui.md F-ui-022 to F-ui-028; our hook of
-- /lua/ui/game/selection.lua and /moho64ui/reforged/selectkeys.lua), keys pressed as a player presses them:
--   1. the key actions and the Options' four Control groups rows;
--   2. control groups: 3 factories and 5 tanks in group 1, its recall the 5 tanks only; a double tap moves the camera
--      as the option says (move and zoom, move only, zoom out only, nothing; a slow second recall none); undo;
--      steal, for the add key too; add and merge; what a grouped factory builds joins its group (option on);
--   3. commander keys: Comma selects the commander and moves the camera; inside a transport, the transport;
--   4. idle builders: the idle tech 1 engineer nearest the mouse (Alt-Period) though a tech 2 one is nearer; idle
--      engineers added one by one; idle factories one after the other;
--   5. roles: fighters, not bombers; extractors and the one upgrading; no drones (the selection stays); the same
--      upgrades; the next land factory, three times;
--   6. splits: 10 tanks in a line split on the long axis (5 at one end, then the other 5, then all 10); groups of 4;
--   7. a radar in group 6 upgraded to tech 2 (a full storage: TestResources): the new radar in group 6.
-- In a Vanilla game (-Options ReforgedMode=vanilla): none of the keys or Options rows, the game's own groups and
-- commander key.
-- Run by run_test58.ps1 -ThreeArmies -Callbacks (TestSpawn, TestResources). Every check logs "TEST ok ..." or
-- "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function waitFor(seconds, f)
    local t = 0
    while t < seconds do
        if f() then return true end
        WaitSeconds(0.25)
        t = t + 0.25
    end
    return f()
end

ForkThread(function()
    WaitSeconds(5)
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local SK = import('/moho64ui/reforged/selectkeys.lua')
    local SEL = import('/lua/ui/game/selection.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local before = HK.Preset()
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cam = GetCamera('WorldCamera')
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local function run(name)
        if actions[name] then ConExecute(actions[name].action) else LOG("TEST note: no action " .. name) end
        WaitSeconds(0.3)
    end
    local function sel() return GetSelectedUnits() or {} end
    local function ids(list)
        local out = {}
        for _, u in list or {} do table.insert(out, u:GetBlueprint().BlueprintId) end
        table.sort(out)
        return table.concat(out, ',')
    end

    -- 1. actions and Options
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    for _, name in { 'reforged_group_add_1', 'reforged_group_merge_2', 'reforged_group_undo', 'reforged_select_idle_t1_engineer',
                     'reforged_select_fighters', 'reforged_split_long', 'reforged_split_next', 'reforged_cycle_idle_factories',
                     'reforged_select_extractors_upgrading', 'reforged_select_commander_tap' } do
        if vanilla then
            check("Vanilla: no key action " .. name, actions[name] == nil, true)
        else
            check("the key action " .. name, actions[name] and string.find(actions[name].action, 'selectkeys.lua', 1, true) ~= nil, true)
        end
    end
    check("Comma's Go to commander through ours", actions['goto_commander'] and string.find(actions['goto_commander'].action, 'selectkeys.lua', 1, true) ~= nil, true)
    local rows = {}
    for _, item in import('/lua/options/options.lua').options.gameplay.items do
        if item.key then rows[item.key] = item end
    end
    if vanilla then
        -- (a Vanilla game offers none of the four rows)
        check("Vanilla: no Control groups rows", tostring(rows.reforged_group_steal) .. tostring(rows.reforged_group_factory_add) .. tostring(rows.reforged_group_tap) .. tostring(rows.reforged_group_tap_ms), "nilnilnilnil")
    else
        check("Options: Steal from other control groups, off", rows.reforged_group_steal and rows.reforged_group_steal.default, 0)
        check("Options: Add to factory control group, off", rows.reforged_group_factory_add and rows.reforged_group_factory_add.default, 0)
        check("Options: Double tap control group behavior, move and zoom", rows.reforged_group_tap and rows.reforged_group_tap.default, 'zoom')
        check("Options: Double tap control group decay, 1000 (100 to 2000 by 10)", rows.reforged_group_tap_ms and (rows.reforged_group_tap_ms.default .. " " .. rows.reforged_group_tap_ms.custom.min .. "-" .. rows.reforged_group_tap_ms.custom.max .. "/" .. rows.reforged_group_tap_ms.custom.inc), "1000 100-2000/10")
    end

    local acu = GetArmyAvatars()[1]
    local home = acu and acu:GetPosition() or { 100, 0, 100 }
    local function spawn(bp, dx, dz, count, step)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] + dx, z = home[3] + dz, count = count or 1, dx = step } }, false)
    end
    spawn('ueb0101', -30, -12, 3, 14)    -- 3 land factories
    spawn('uel0201', 10, 20, 5)          -- 5 tanks
    spawn('uel0105', -12, 30, 3, 6)      -- 3 tech 1 engineers
    spawn('uel0208', 24, 30)             -- a tech 2 engineer
    spawn('uea0102', 30, -10, 3)         -- 3 interceptors
    spawn('uea0103', 30, -20, 2)         -- 2 bombers
    spawn('ueb1103', -20, 44, 2, 8)      -- 2 extractors (wherever they stand)
    spawn('uel0201', -40, 60, 10, 3)     -- 10 tanks in a line
    spawn('uea0104', 6, -14)             -- a transport (the tech 2 one: the balance takes the commander off the tech 1 transports)
    spawn('ueb3101', 40, 10)             -- a tech 1 radar
    WaitSeconds(3)
    local function all(bp)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local out = {}
        for _, u in sel() do
            if string.lower(u:GetBlueprint().BlueprintId) == bp then table.insert(out, u) end
        end
        SelectUnits(nil)
        return out
    end
    local facs, tanks, t1, t2, fighters, bombers, mexes, transport = all('ueb0101'), {}, all('uel0105'), all('uel0208')[1], all('uea0102'), all('uea0103'), all('ueb1103'), all('uea0104')[1]
    local line = {}
    for _, u in all('uel0201') do
        if u:GetPosition()[3] > home[3] + 50 then table.insert(line, u) else table.insert(tanks, u) end
    end
    check("spawned", table.getn(facs) .. " " .. table.getn(tanks) .. " " .. table.getn(t1) .. " " .. tostring(t2 ~= nil) .. " " .. table.getn(fighters) .. " " .. table.getn(bombers) .. " " .. table.getn(line) .. " " .. tostring(transport ~= nil),
        "3 5 3 true 3 2 10 true")
    local radar = all('ueb3101')[1]
    check("a radar", radar ~= nil, true)
    cam:SnapTo(home, nil, 150)
    WaitSeconds(0.5)

    if vanilla then
        -- a Vanilla game: the game's own groups (factories left out, no camera rule of ours) and commander key
        local group = {}
        for _, u in facs do table.insert(group, u) end
        for _, u in tanks do table.insert(group, u) end
        SelectUnits(group)
        ConExecute('UI_MakeSelectionSet 1')
        WaitSeconds(0.3)
        SelectUnits({ t1[1] })
        ConExecute('UI_ApplySelectionSet 1')
        WaitSeconds(0.1)
        ConExecute('UI_ApplySelectionSet 1')
        WaitSeconds(1)
        check("Vanilla: recall 1, the 5 tanks", ids(sel()), 'uel0201,uel0201,uel0201,uel0201,uel0201')
        check("Vanilla: no camera rule of ours", SEL.ReforgedGroupState.tap, nil)
        HK.SetPreset('original')
        SelectUnits(nil)
        cam:SnapTo({ home[1] - 60, home[2], home[3] - 60 }, nil, 150)
        WaitSeconds(1.2)
        moho64ui_Key(',', '', '', 188)
        WaitSeconds(1.5)
        local f = cam:GetFocusPosition()
        check("Vanilla: Comma selects the commander", table.getn(sel()) == 1 and sel()[1] == acu, true)
        check("Vanilla: and the camera on it", math.abs(f[1] - home[1]) < 20 and math.abs(f[3] - home[3]) < 20, true)
        SelectUnits(nil)
        HK.SetPreset(before)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- (the radar in group 6, upgrading to tech 2 on a full storage from now on: its upgrade joins group 6, checked at
    -- the end)
    if radar then
        SelectUnits({ radar })
        ConExecute('UI_MakeSelectionSet 6')
        WaitSeconds(0.2)
        SimCallback({ Func = 'TestResources', Args = { army = 1, seconds = 240 } }, false)
        IssueBlueprintCommand("UNITCOMMAND_Upgrade", 'ueb3201', 1, false)
        SelectUnits(nil)
    end

    -- 2. control groups
    local group = {}
    for _, u in facs do table.insert(group, u) end
    for _, u in tanks do table.insert(group, u) end
    SelectUnits(group)
    ConExecute('UI_MakeSelectionSet 1')
    WaitSeconds(0.3)
    SelectUnits({ t1[1] })
    WaitSeconds(0.3)
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(0.3)
    check("recall 1: the 5 tanks, not the factories", ids(sel()), 'uel0201,uel0201,uel0201,uel0201,uel0201')
    run('reforged_group_undo')
    check("undo: the engineer from before", table.getn(sel()) == 1 and sel()[1] == t1[1], true)
    -- the double tap: move and zoom
    cam:SnapTo({ home[1] - 60, home[2], home[3] - 60 }, nil, 150)
    WaitSeconds(0.5)
    local function camAt() local f = cam:GetFocusPosition() return f end
    local function nearTanks()
        local f = camAt()
        local p = tanks[1]:GetPosition()
        return math.abs(f[1] - p[1]) < 20 and math.abs(f[3] - p[3]) < 20
    end
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(0.2)
    check("one recall: the camera stays", nearTanks(), false)
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(2)
    check("a double tap: move and zoom", tostring(SEL.ReforgedGroupState.tap) .. " " .. tostring(nearTanks()), "zoom true")
    -- move only: the zoom stays
    Prefs.SetOption('reforged_group_tap', 'move')
    cam:SnapTo({ home[1] - 60, home[2], home[3] - 60 }, nil, 150)
    WaitSeconds(1.2)
    local z0 = cam:GetZoom()
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(0.1)
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(2)
    check("move only: moved, the zoom kept", tostring(nearTanks()) .. " " .. tostring(math.abs(cam:GetZoom() - z0) < 2), "true true")
    -- zoom out only: close up, the camera goes out to fit them; far out, it stays out
    Prefs.SetOption('reforged_group_tap', 'zoomout')
    cam:SnapTo({ home[1] - 60, home[2], home[3] - 60 }, nil, 25)
    WaitSeconds(1.2)
    local zClose = cam:GetZoom()
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(0.1)
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(2)
    LOG("TEST note: zoom out only: the zoom " .. tostring(zClose) .. " then " .. tostring(cam:GetZoom()))
    check("zoom out only, close up: moved and zoomed out", tostring(nearTanks()) .. " " .. tostring(cam:GetZoom() > zClose + 5), "true true")
    cam:SnapTo({ home[1] - 60, home[2], home[3] - 60 }, nil, 150)
    WaitSeconds(1.2)
    local zFar = cam:GetZoom()
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(0.1)
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(2)
    check("zoom out only, far out: moved, the zoom kept", tostring(nearTanks()) .. " " .. tostring(math.abs(cam:GetZoom() - zFar) < 2), "true true")
    -- nothing
    Prefs.SetOption('reforged_group_tap', 'none')
    cam:SnapTo({ home[1] - 60, home[2], home[3] - 60 }, nil, 150)
    WaitSeconds(1.2)
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(0.1)
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(1.5)
    check("do nothing: the camera stays", nearTanks(), false)
    -- a slow second recall is no double tap
    Prefs.SetOption('reforged_group_tap', 'zoom')
    Prefs.SetOption('reforged_group_tap_ms', 300)
    cam:SnapTo({ home[1] - 60, home[2], home[3] - 60 }, nil, 150)
    WaitSeconds(1.2)
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(0.6)
    ConExecute('UI_ApplySelectionSet 1')
    WaitSeconds(1.5)
    check("decay 300 ms: 0.6 s later no double tap", nearTanks(), false)
    Prefs.SetOption('reforged_group_tap_ms', 1000)
    -- a group of factories alone: its factories
    SelectUnits({ facs[1] })
    ConExecute('UI_MakeSelectionSet 4')
    WaitSeconds(0.2)
    SelectUnits(nil)
    ConExecute('UI_ApplySelectionSet 4')
    WaitSeconds(0.3)
    check("a group of a factory alone: the factory", table.getn(sel()) == 1 and sel()[1] == facs[1], true)
    -- steal
    Prefs.SetOption('reforged_group_steal', 1)
    SelectUnits({ tanks[1] })
    ConExecute('UI_MakeSelectionSet 2')
    WaitSeconds(0.2)
    local inOne = false
    for _, u in SEL.selectionSets['1'] or {} do if u == tanks[1] then inOne = true end end
    check("steal on: the tank left group 1", inOne, false)
    check("group 1 keeps the rest", table.getn(SEL.selectionSets['1'] or {}), 7)
    Prefs.SetOption('reforged_group_steal', 0)
    -- add and merge
    SelectUnits({ t1[2] })
    WaitSeconds(0.2)
    run('reforged_group_add_3')
    check("add to group 3: in the group, the selection as it was", table.getn(SEL.selectionSets['3'] or {}) .. " " .. table.getn(sel()), "1 1")
    SelectUnits({ tanks[2] })
    WaitSeconds(0.2)
    run('reforged_group_merge_3')
    check("merge into group 3: the whole group selected", ids(sel()), 'uel0105,uel0201')
    -- the steal option holds for the add key too
    Prefs.SetOption('reforged_group_steal', 1)
    SelectUnits({ tanks[3] })
    WaitSeconds(0.2)
    run('reforged_group_add_5')
    local stillInOne = false
    for _, u in SEL.selectionSets['1'] or {} do if u == tanks[3] then stillInOne = true end end
    check("steal on, add to group 5: the tank left group 1", tostring(stillInOne) .. " " .. table.getn(SEL.selectionSets['5'] or {}), "false 1")
    Prefs.SetOption('reforged_group_steal', 0)
    -- what a grouped factory builds joins its group
    Prefs.SetOption('reforged_group_factory_add', 1)
    SelectUnits({ facs[1] })
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", 'uel0105', 1)
    SelectUnits(nil)
    local joined = waitFor(60, function() return table.getn(SEL.selectionSets['4'] or {}) >= 2 end)
    check("the factory's engineer joined group 4", joined and ids(SEL.selectionSets['4']), 'ueb0101,uel0105')
    Prefs.SetOption('reforged_group_factory_add', 0)

    -- 3. commander keys
    HK.SetPreset('original')
    WaitSeconds(0.3)
    SelectUnits(nil)
    cam:SnapTo({ home[1] - 60, home[2], home[3] - 60 }, nil, 150)
    WaitSeconds(1.2)
    moho64ui_Key(',', '', '', 188)
    WaitSeconds(1.5)
    local f = cam:GetFocusPosition()
    check("Comma: the commander selected", table.getn(sel()) == 1 and sel()[1] == acu, true)
    check("and the camera on it", math.abs(f[1] - home[1]) < 20 and math.abs(f[3] - home[3]) < 20, true)
    run('reforged_select_commander_tap')
    run('reforged_select_commander_tap')
    check("the select key twice: the camera", SK.Last.camera, true)
    if transport and acu then
        -- the commander into the transport (a right click on it)
        SelectUnits({ acu })
        WaitSeconds(0.3)
        local q = view:Project(transport:GetPosition())
        moho64ui_MouseMove(q.x, q.y)
        WaitSeconds(0.3)
        LOG("TEST note: the right button over the transport: " .. tostring(view:GetRightMouseButtonOrder()))
        moho64ui_MouseButton("Right", true, q.x, q.y)
        moho64ui_MouseButton("Right", false, q.x, q.y)
        local loaded = waitFor(40, function()
            SelectUnits({ acu })
            local s = sel()
            return s[1] == transport
        end)
        check("the commander loaded", loaded, true)
        if loaded then
            SelectUnits(nil)
            moho64ui_Key(',', '', '', 188)
            WaitSeconds(0.5)
            check("Comma: the transport carrying it", table.getn(sel()) == 1 and sel()[1] == transport, true)
        end
    end

    -- 4. idle builders
    HK.SetPreset('alternative')
    WaitSeconds(0.3)
    SelectUnits(nil)
    local p2 = view:Project(t2:GetPosition())
    moho64ui_MouseMove(p2.x, p2.y)
    WaitSeconds(0.3)
    moho64ui_Key('.', 'Alt', '', 190)
    WaitSeconds(0.4)
    check("Alt-Period over the tech 2 engineer: a tech 1 engineer", ids(sel()), 'uel0105')
    SelectUnits(nil)
    run('reforged_add_idle_engineer')
    run('reforged_add_idle_engineer')
    run('reforged_add_idle_engineer')
    check("added one by one: 3", table.getn(sel()), 3)
    SelectUnits({ tanks[3] })
    run('reforged_add_idle_engineer')
    check("a tank selected: afresh, 1 engineer", ids(sel()), SK.Last.unit and SK.Last.unit:GetBlueprint().BlueprintId or 'none')
    local seen = {}
    for i = 1, 3 do
        run('reforged_cycle_idle_factories')
        local s = sel()
        if table.getn(s) == 1 and s[1]:IsInCategory('FACTORY') then seen[s[1]:GetEntityId()] = true end
    end
    local n = 0
    for _ in seen do n = n + 1 end
    LOG("TEST note: idle factories cycled through: " .. n)
    check("idle factories: one after the other", n >= 2, true)

    -- 5. roles and extractors
    run('reforged_select_fighters')
    check("fighters: the 3 interceptors only", ids(sel()), 'uea0102,uea0102,uea0102')
    run('reforged_select_extractors')
    local nMex = table.getn(sel())
    check("all extractors", nMex >= 2 and ids(sel()) == string.sub(string.rep('ueb1103,', nMex), 1, -2), true)
    if mexes[1] then
        SelectUnits({ mexes[1] })
        IssueBlueprintCommand("UNITCOMMAND_Upgrade", 'ueb1202', 1, false)
        WaitSeconds(2)
        run('reforged_select_extractors_upgrading')
        check("the extractor upgrading", table.getn(sel()) == 1 and sel()[1] == mexes[1], true)
    end
    SelectUnits({ tanks[4] })
    run('reforged_select_drones')
    check("no drones: the selection stays", table.getn(sel()) == 1 and sel()[1] == tanks[4], true)
    run('reforged_select_same_upgrades')
    check("same upgrades from a tank: every tank (none upgraded)", table.getn(sel()) .. " " .. ids({ sel()[1] }), table.getn(tanks) + table.getn(line) .. " uel0201")
    SelectUnits({ facs[1] })
    local nextSeen = {}
    for i = 1, 3 do
        run('reforged_next_land_factory')
        local s = sel()
        if table.getn(s) == 1 and s[1]:IsInCategory('FACTORY') then nextSeen[s[1]:GetEntityId()] = true end
    end
    local nNext = 0
    for _ in nextSeen do nNext = nNext + 1 end
    check("next land factory three times: the three", nNext, 3)

    -- 6. splits
    SelectUnits(line)
    WaitSeconds(0.3)
    run('reforged_split_long')
    local a = sel()
    local function xs(list)
        local lo, hi = 1e9, -1e9
        for _, u in list do
            local x = u:GetPosition()[1]
            lo, hi = math.min(lo, x), math.max(hi, x)
        end
        return lo, hi
    end
    local alo, ahi = xs(a)
    run('reforged_split_next')
    local b = sel()
    local blo, bhi = xs(b)
    check("long axis: 5 at one end, then the other 5", table.getn(a) .. " " .. table.getn(b) .. " " .. tostring(ahi < blo or bhi < alo), "5 5 true")
    run('reforged_split_next')
    check("next again: all 10", table.getn(sel()), 10)
    run('reforged_split_4')
    local g1 = table.getn(sel())
    run('reforged_split_4')
    local g2 = table.getn(sel())
    run('reforged_split_4')
    local g3 = table.getn(sel())
    run('reforged_split_4')
    check("groups of 4: 4, 4, 2, then all 10", g1 .. " " .. g2 .. " " .. g3 .. " " .. table.getn(sel()), "4 4 2 10")

    -- 7. a grouped building's upgrade joins its group (the option off)
    if radar then
        local function alive6()
            local out = {}
            for _, u in SEL.selectionSets['6'] or {} do
                if not u:IsDead() then table.insert(out, u) end
            end
            return out
        end
        local done = waitFor(180, function() return ids(alive6()) == 'ueb3201' end)
        LOG("TEST note: group 6 after the radar's upgrade: " .. ids(alive6()) .. (done and "" or " (not finished)"))
        check("the radar's upgrade joined group 6 in its place", ids(alive6()), 'ueb3201')
        SelectUnits(nil)
        ConExecute('UI_ApplySelectionSet 6')
        WaitSeconds(0.3)
        check("recall 6: the tech 2 radar", ids(sel()), 'ueb3201')
    end

    SelectUnits(nil)
    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
