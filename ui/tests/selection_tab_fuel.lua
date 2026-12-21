-- (TEST ONLY, fix-ui, sheet No. 114) T1 and T2 air units selected together: the selection tab's buttons and counts, also with one tier low on fuel.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
ForkThread(function()
    WaitSeconds(6)
    local construction = import('/lua/ui/game/construction.lua')
    local cdr = GetArmyAvatars()[1]
    local p = cdr:GetPosition()
    local army = GetFocusArmy()
    local function spawn(bp, n, dz) SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = army, x = p[1] + 12, z = p[3] + dz, count = n, dx = 2 } }, false) end
    spawn('uea0102', 4, 12)   -- T1 interceptor
    spawn('uea0203', 2, 20)   -- T2 gunship
    spawn('uea0103', 3, 28)   -- T1 bomber
    spawn('uea0204', 2, 36)   -- T2 torpedo bomber
    WaitSeconds(4)
    local function describe(items)
        local out = {}
        for _, e in items do
            if e.type == 'spacer' then table.insert(out, '|') else table.insert(out, string.upper(e.id) .. 'x' .. table.getn(e.units) .. (e.lowFuel and '!' or '')) end
        end
        return table.concat(out, ' ')
    end
    local function selectAir(cat)
        UISelectionByCategory(cat or 'AIR', false, false, false, false)
        local l = GetSelectedUnits() or {}
        local mine = {}
        for _, u in l do if u ~= cdr then table.insert(mine, u) end end
        SelectUnits(mine)
        return mine
    end
    local function shot(name)
        if pictures and moho64ui_CaptureForTests then WaitSeconds(1) moho64ui_CaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.5) end
    end
    local list = selectAir()
    check("11 aircraft selected", table.getn(list), 11)
    WaitSeconds(1)
    local function sorted(t)  -- (the game's own order of the buttons is the hash's; compare as a set)
        local w = {}
        for word in string.gfind(t, '%S+') do table.insert(w, word) end
        table.sort(w)
        return table.concat(w, ' ')
    end
    check("all fuelled: every kind has its button", sorted(describe(construction.FormatData(list, 'selection'))), 'UEA0102x4 UEA0103x3 UEA0203x2 UEA0204x2')
    shot('full')
    -- the T1 interceptors low on fuel, the rest fuelled
    selectAir('AIR TECH1 INTERCEPTOR') -- (category words as the engine's)
    UISelectionByCategory('uea0102', false, false, false, false)
    local ints = {}
    for _, u in GetSelectedUnits() or {} do if u:GetBlueprint().BlueprintId == 'uea0102' then table.insert(ints, u) end end
    check("4 interceptors picked", table.getn(ints), 4)
    SelectUnits(ints)
    SimCallback({ Func = 'TestFuel', Args = { ratio = 0.1 } }, true)
    WaitSeconds(1.5)
    list = selectAir()
    local text = describe(construction.FormatData(list, 'selection'))
    LOG("TEST note: interceptors low on fuel: " .. text)
    local n = 0
    for _, u in list do n = n + 1 end
    check("interceptors low on fuel, the rest fuelled: all four kinds have a button, the interceptors flagged",
        (string.find(text, 'UEA0102x4!', 1, true) and string.find(text, 'UEA0103x3', 1, true) and string.find(text, 'UEA0203x2', 1, true) and string.find(text, 'UEA0204x2', 1, true)) and 'all' or text, 'all')
    shot('lowfuel')
    -- the report's case: ONE kind low on fuel (T1 interceptors) and ONE kind fuelled (T2 gunships): the game's own tab shows the first only
    UISelectionByCategory('uea0203', false, false, false, false)
    local guns = {}
    for _, u in GetSelectedUnits() or {} do if u:GetBlueprint().BlueprintId == 'uea0203' then table.insert(guns, u) end end
    check("2 gunships picked", table.getn(guns), 2)
    local two = {}
    for _, u in ints do table.insert(two, u) end
    for _, u in guns do table.insert(two, u) end
    SelectUnits(two)
    WaitSeconds(1)
    text = describe(construction.FormatData(two, 'selection'))
    LOG("TEST note: 4 low-fuel T1 interceptors + 2 T2 gunships: the tab " .. text)
    check("one kind low on fuel and one kind fuelled: both have a button", (string.find(text, 'UEA0102x4!', 1, true) and string.find(text, 'UEA0203x2', 1, true)) and 'both' or text, 'both')
    shot('onelow')
    LOG("TEST done: " .. failed .. " failed")
end)
