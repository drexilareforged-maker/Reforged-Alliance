-- (ours, 2026-12-26; TODO 107) a double click on an extractor that is being upgraded: the engineers help the upgrade, then build the four
-- storages; one click or two slow ones only help. A Vanilla game: never.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what .. ": " .. tostring(got))
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function mine(bp)
    UISelectionByCategory('ALLUNITS', false, false, false, false)
    local r = {}
    for _, u in GetSelectedUnits() or {} do if u:GetBlueprint().BlueprintId == bp then table.insert(r, u) end end
    SelectUnits(nil)
    return r
end
local function queue(u, kind)
    local n = 0
    for _, c in u:GetCommandQueue() or {} do if c.type == kind then n = n + 1 end end
    return n
end
ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local R = import('/moho64ui/reforged/ring.lua')
    local home, army = GetArmyAvatars()[1]:GetPosition(), GetFocusArmy()
    local function spawn(bp, dx, dz, n) SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = bp, x = home[1] + dx, z = home[3] + dz, count = n or 1, dx = 3 } }, false) end
    for i = 0, 3 do spawn('ueb1301', -50, -40 + 12 * i) spawn('ueb1303', -64, -40 + 12 * i) end
    for i = 0, 3 do spawn('ueb1106', -40, -40 + 4 * i) end
    spawn('uel0309', 12, -8, 4)
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    for i, tier in { { 'ueb1202', 'ueb1302' }, { 'ueb1103', 'ueb1202' } } do
        spawn(tier[1], 26, 12 + 24 * (i - 1))
        WaitSeconds(2)
        local mex, engineers = mine(tier[1])[1], mine('uel0309')
        check(tier[1] .. " and four engineers", mex ~= nil and table.getn(engineers) == 4, true)
        local old = table.getn(mine(tier[2]))
        SelectUnits({ mex })
        WaitSeconds(0.2)
        IssueBlueprintCommand("UNITCOMMAND_Upgrade", tier[2], 1)
        WaitSeconds(2)
        SelectUnits(engineers)
        GetCamera("WorldCamera"):SnapTo(mex:GetPosition(), nil, 60)
        WaitSeconds(1)
        local s = view:Project(mex:GetPosition())
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.5)
        local function click() moho64ui_MouseButton("Right", true, s.x, s.y) moho64ui_MouseButton("Right", false, s.x, s.y) end
        R.Sent = 0
        click() WaitSeconds(1.5)
        check("one click asks for nothing", R.Sent, 0)
        click() WaitSeconds(1)
        check("two slow clicks ask for nothing", R.Sent, 0)
        check("the engineers help", queue(engineers[1], 'Guard'), 1)
        WaitSeconds(1)
        click() WaitSeconds(0.2) click() WaitSeconds(1.5)
        check("a double click asks once", R.Sent, vanilla and 0 or 1)
        check("four storages behind the help", queue(engineers[1], 'BuildMobile'), vanilla and 0 or 4)
        SetGameSpeed(10)
        local before = table.getn(mine('ueb1106'))
        for k = 1, 400 do
            WaitSeconds(0.25)
            if table.getn(mine(tier[2])) > old and (vanilla or table.getn(mine('ueb1106')) >= before + 4) then break end
        end
        WaitSeconds(3)
        SetGameSpeed(0)
        check("the upgrade is finished", table.getn(mine(tier[2])) > old, true)
        local p, near = { home[1] + 26, 0, home[3] + 12 + 24 * (i - 1) }, 0
        for _, u in mine('ueb1106') do local q = u:GetPosition() if VDist2(p[1], p[3], q[1], q[3]) < 3 then near = near + 1 end end
        check("storages round it", near, vanilla and 0 or 4)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
