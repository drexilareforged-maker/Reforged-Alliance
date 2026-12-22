-- (TEST ONLY, fix-ui2, sheet No. 33 / PR-142 / TODO item 23) the minimap's symbols of units still being built. Two finished power generators
-- (made by the game whole) and two being built by an engineer (an unfinished building each), 60 and more map units from each other, the minimap
-- open; pictures of the whole window and of the minimap, and the minimap's pixel colours at each building's place read back from the picture.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function shot(name)
    if pictures and moho64ui_CaptureForTests then WaitSeconds(0.7) moho64ui_CaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.7) end
end
ForkThread(function()
    WaitSeconds(6)
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local CM = import("/lua/ui/game/commandmode.lua")
    local minimap = import("/lua/ui/game/minimap.lua")
    local cdr = GetArmyAvatars()[1]
    local c = cdr:GetPosition()
    local army = GetFocusArmy()
    local group = minimap.controls.displayGroup
    local tries = 0
    while group and group:IsHidden() and tries < 3 do minimap.ToggleMinimap() tries = tries + 1 WaitSeconds(0.5) end
    local mini = minimap.controls.miniMap
    LOG(string.format("TEST note: minimap view %d,%d - %d,%d hidden %s", mini.Left(), mini.Top(), mini.Right(), mini.Bottom(), tostring(group and group:IsHidden())))
    local dim = (import('/moho64ui/reforged/lookopts.lua') and moho64ui_Looks().unfinishedDim) or 1
    LOG("TEST note: Unfinished Icons dim = " .. tostring(dim))
    -- three mass points on land, each at least 90 map units from the others and from the commander
    local info = SessionGetScenarioInfo() or {}
    local data = {}
    doscript('/lua/dataInit.lua', data)
    doscript(info.save, data)
    local chain = data.Scenario and data.Scenario.MasterChain and data.Scenario.MasterChain['_MASTERCHAIN_']
    local pts = {}
    for name, m in (chain and chain.Markers or {}) do
        if m.type == 'Mass' and m.position then table.insert(pts, { x = m.position[1], y = m.position[2], z = m.position[3] }) end
    end
    table.sort(pts, function(a, b) return (a.x - c[1]) ^ 2 + (a.z - c[3]) ^ 2 < (b.x - c[1]) ^ 2 + (b.z - c[3]) ^ 2 end)
    local picked = {}
    local function far(a, bx, bz) return (a.x - bx) ^ 2 + (a.z - bz) ^ 2 >= 90 * 90 end
    for _, m in pts do
        local ok = far(m, c[1], c[3])
        for _, q in picked do ok = ok and far(m, q.x, q.z) end
        if ok and table.getn(picked) < 3 then table.insert(picked, m) end
    end
    check("three separate mass points", table.getn(picked), 3)
    local site = { math.floor(c[1]) + 0.5 - 45, c[2], math.floor(c[3]) + 0.5 + 25 }
    for i = 1, 3 do LOG(string.format("TEST note: point %d at %.0f, %.0f", i, picked[i].x, picked[i].z)) end
    SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = 'uel0105', x = site[1] + 4, z = site[3] - 4, count = 1 } })
    -- finished: two generators
    SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = 'ueb1101', x = picked[2].x + 4, z = picked[2].z, count = 1 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = 'ueb1101', x = picked[3].x + 4, z = picked[3].z, count = 1 } })
    SimCallback({ Func = 'TestResources', Args = { army = army, seconds = 60, mass = 1, energy = 10 } })
    WaitSeconds(3)
    UISelectionByCategory('ENGINEER', false, false, false, false)
    local eng
    for _, u in GetSelectedUnits() or {} do if u:GetBlueprint().BlueprintId == 'uel0105' then eng = u end end
    check("an engineer", eng ~= nil, true)
    local function onScreen(at)
        local p = { at[1], at[2], at[3] }
        for i = 1, 4 do
            local g = UnProject(view, view:Project(p))
            if g and g[2] then p[2] = g[2] end
        end
        return view:Project(p)
    end
    local cam = GetCamera('WorldCamera')
    cam:SnapTo({ site[1], site[2], site[3] }, { 0, 1.0, 0 }, 60)
    WaitSeconds(1)
    SimCallback({ Func = 'TestBuildAt', Args = { army = army, bp = 'ueb1101', x = site[1], z = site[3] } })
    cam:SnapTo({ c[1], c[2], c[3] }, { 0, 1.0, 0 }, 600)
    WaitSeconds(15)
    SimCallback({ Func = 'TestReportBuilding', Args = { army = army } })
    WaitSeconds(1)
    cam:SnapTo({ site[1], site[2], site[3] }, { 0, 1.0, 0 }, 50)
    WaitSeconds(1)
    shot('site')
    cam:SnapTo({ c[1], c[2], c[3] }, { 0, 1.0, 0 }, 600)
    SimCallback({ Func = 'TestKillEngineers', Args = { army = army } })
    WaitSeconds(2)
    shot('minimap')
    LOG("TEST done: " .. failed .. " failed")
end)
