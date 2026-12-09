-- [supcom-fork] Area reclaim over a big area with several engineers (the size asked for: a box over about half the map): six engineers
-- made by the cheat callback, the camera far out, a box over most of the screen. Each engineer gets one order, they
-- take different props (they spread), and they keep going. Run it as the game test with a session that has
-- CheatsEnabled = 'true', --frames 400000.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

ForkThread(function()
    WaitSeconds(8)
    local area = import("/moho64ui/lua/areareclaim.lua")
    local commandmode = import("/lua/ui/game/commandmode.lua")
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local p = GetArmyAvatars()[1]:GetPosition()
    SimCallback({ Func = "CheatSpawnUnit", Args = { army = GetFocusArmy(), pos = { p[1] + 8, p[2], p[3] + 8 }, bpId = "uel0105", count = 6, yaw = 0 } })
    WaitSeconds(2)
    UISelectionByCategory("ENGINEER TECH1", false, false, false, false)
    local engineers = GetSelectedUnits() or {}
    check("six engineers", table.getn(engineers), 6)

    -- far out: the box covers a big part of the map
    GetCamera("WorldCamera"):SnapTo(p, nil, 400)
    WaitSeconds(0.8)
    local g0, g1 = UnProject(view, { 320, 190 }), UnProject(view, { 1000, 560 })
    LOG(string.format("TEST note: the box covers the ground from %.0f,%.0f to %.0f,%.0f", g0[1], g0[3], g1[1], g1[3]))
    commandmode.StartCommandMode("order", { name = "RULEUCC_Reclaim" })
    WaitSeconds(0.3)
    moho64ui_MouseMove(320, 190)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, 320, 190)
    for k = 1, 6 do
        moho64ui_MouseMove(320 + 680 * k / 6, 190 + 370 * k / 6)
        WaitSeconds(0.05)
    end
    moho64ui_MouseButton("Left", false, 1000, 560)
    WaitSeconds(2)
    check("the area went to the simulation", area.State.sent ~= nil, true)

    local function targets()
        local places, n = {}, 0
        for _, u in engineers do
            for _, c in u:GetCommandQueue() or {} do
                if c.type == "Reclaim" and c.position then
                    n = n + 1
                    places[string.format("%.1f,%.1f", c.position[1], c.position[3])] = true
                end
            end
        end
        local distinct = 0
        for _ in places do distinct = distinct + 1 end
        return n, distinct
    end
    local n, distinct = targets()
    LOG("TEST note: " .. n .. " reclaim orders, " .. distinct .. " different targets")
    check("one order for each engineer", n, 6)
    check("each engineer on its own prop (they spread)", distinct, 6)
    local seen = {}
    local total = 0
    for k = 1, 30 do
        for _, u in engineers do
            for _, c in u:GetCommandQueue() or {} do
                if c.position then
                    local key = string.format("%.1f,%.1f", c.position[1], c.position[3])
                    if not seen[key] then seen[key] = true total = total + 1 end
                end
            end
        end
        WaitSeconds(1)
    end
    n = targets()
    LOG("TEST note: " .. total .. " targets seen in 30 s; " .. n .. " orders now")
    check("they keep hunting", n >= 5 and total > 12, true)
    LOG("TEST done: " .. failed .. " failed")
end)
