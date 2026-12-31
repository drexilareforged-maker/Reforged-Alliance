-- [321] (2026-12-31) Draggable build queue of the Megalith (xrl0403), whose eggs are factories in the original's categories: an egg
-- dragged to another place stays in the queue (it is no upgrade of the Megalith). Run as queue_upgrade321.lua, needs cheats
-- (TestSpawn). The last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function shown(factory)
    local t = {}
    for _, e in SetCurrentFactoryForQueueDisplay(factory) or {} do table.insert(t, e.count .. "x" .. e.id) end
    return table.concat(t, " ")
end
ForkThread(function()
    WaitSeconds(5)
    local QD = import('/moho64ui/reforged/queuedrag.lua')
    import('/lua/user/prefs.lua').SetOption('reforged_queue_drag', 1)
    local p = GetArmyAvatars()[1]:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'xrl0403', army = GetFocusArmy(), x = p[1] + 24, z = p[3] + 10, count = 1 } }, false)
    WaitSeconds(3)
    UISelectionByCategory('EXPERIMENTAL', false, false, false, false)
    local crab = (GetSelectedUnits() or {})[1]
    if not crab then check("a Megalith", false, true) LOG("TEST done: 1 failed") return end
    SelectUnits({ crab }) WaitSeconds(0.5)
    SetPaused({ crab }, true)
    local eggs = EntityCategoryGetUnitList(ParseEntityCategory('BUILTBYEXPERIMENTAL')) or {}
    LOG("TEST note: the Megalith is FACTORY " .. tostring(EntityCategoryContains(categories.FACTORY, 'xrl0403')) .. ", MOBILE " .. tostring(EntityCategoryContains(categories.MOBILE, 'xrl0403')) .. "; its egg xrl0002 FACTORY " .. tostring(EntityCategoryContains(categories.FACTORY, 'xrl0002')) .. ", MOBILE " .. tostring(EntityCategoryContains(categories.MOBILE, 'xrl0002')))
    for _, o in { { 'xrl0002', 1 }, { 'xrl0003', 1 }, { 'xrl0004', 1 }, { 'xrl0003', 2 } } do
        IssueBlueprintCommand("UNITCOMMAND_BuildFactory", o[1], o[2]) WaitSeconds(0.4)
    end
    WaitSeconds(1.5)
    local was = shown(crab)
    LOG("TEST note: the queue " .. was)
    check("the eggs are in the queue", was, "1xxrl0002 1xxrl0003 1xxrl0004 2xxrl0003")
    local ok, why = QD.Move(crab, 3, 2)
    check("an egg a place forward", tostring(ok) .. " " .. tostring(why), "true nil") WaitSeconds(1.5)
    check("none is lost", shown(crab), "1xxrl0002 1xxrl0004 3xxrl0003")
    LOG("TEST done: " .. failed .. " failed")
end)
