-- ui wishes1 (2026-12-19, PR-133) area assist, the interface's half (/moho64ui/reforged/areaassist.lua and our hook of the world
-- view): in the Assist order mode with engineers selected a drag on open ground draws a green ring and at the release the
-- engineers get the game's assist and repair orders for the work in the ring (the simulation's ReforgedAreaAssist). Reforged: the
-- ring starts, is shown, the area goes to the simulation, the mode ends (no Shift), the engineers' queues hold guard and repair
-- orders; a ring under 4 is the click alone; a press with no engineer selected, in a Vanilla game, or on a unit starts no ring.
-- Run as tools/fact_tests.ps1's game with ui/tests/wishes1_assist_ui_sim.lua as the sim test file (test callbacks W1Work, W1Engineers).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
local function near(bp, x, z, r)
    local out = {}
    for _, u in ours('ALLUNITS') do
        local p = u:GetPosition()
        if u:GetBlueprint().BlueprintId == bp and (p[1] - x) * (p[1] - x) + (p[3] - z) * (p[3] - z) <= r * r then table.insert(out, u) end
    end
    return out
end
local function queue(u)
    local n, g, r = 0, 0, 0
    for _, c in (u:GetCommandQueue() or {}) do
        n = n + 1
        if c.type == 'Guard' then g = g + 1 elseif c.type == 'Repair' then r = r + 1 end
    end
    return n, g, r
end
ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local A = import('/moho64ui/reforged/areaassist.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local wx, wz = home[1] + 10, home[3] + 40
    SimCallback({ Func = 'W1Work', Args = { x = wx, z = wz } })
    SimCallback({ Func = 'W1Engineers', Args = { x = home[1] - 30, z = home[3] + 10, n = 3 } })
    WaitSeconds(12)   -- (the engineer has walked to its site and the structure is going up)
    local engs = near('uel0105', home[1] - 30, home[3] + 10, 15)
    check("three engineers", table.getn(engs), 3)
    local cx, cz = wx + 8, wz + 10
    GetCamera('WorldCamera'):SnapTo({ cx, home[2], cz }, { 0, 1.2, 0 }, 90)
    WaitSeconds(1)
    local c = view:Project({ cx, home[2], cz })
    local e = view:Project({ cx + 20, home[2], cz })
    local x0, y0 = view.Left() + c.x, view.Top() + c.y
    local x1, y1 = view.Left() + e.x, view.Top() + e.y
    local function drag(xa, ya, xb, yb)
        moho64ui_MouseMove(xa, ya)
        WaitSeconds(0.3)
        moho64ui_MouseButton("Left", true, xa, ya)
        for k = 1, 6 do
            moho64ui_MouseMove(xa + (xb - xa) * k / 6, ya + (yb - ya) * k / 6)
            WaitSeconds(0.05)
        end
        WaitSeconds(0.2)
    end
    -- 1. a ring of 20 with the engineers selected
    SelectUnits(engs)
    WaitSeconds(0.3)
    CM.StartCommandMode('order', { name = 'RULEUCC_Guard' })
    WaitSeconds(0.3)
    drag(x0, y0, x1, y1)
    local AA = import('/moho64ui/reforged/areaattack.lua')
    if vanilla then
        check("Vanilla: no ring", AA.State.dragging, false)
        moho64ui_MouseButton("Left", false, x1, y1)
        WaitSeconds(1)
        check("Vanilla: nothing sent", A.State.sent, nil)
        local n = queue(engs[1])
        check("Vanilla: the engineers' queue has no area assist (the engine's click only)", n <= 1, true)
    else
        check("the press starts the ring", AA.State.dragging, true)
        check("the ring is shown", AA.State.shown, true)
        check("its radius is about 20", math.abs(AA.State.radius - 20) < 2.5, true)
        moho64ui_MouseButton("Left", false, x1, y1)
        WaitSeconds(1.5)
        check("the ring is gone", AA.State.shown, false)
        check("the area went to the simulation", A.State.sent ~= nil, true)
        check("the Assist mode ended (no Shift)", not (CM.GetCommandMode() or {})[1], true)
        SimCallback({ Func = 'W1Collect', Args = { x = cx, z = cz, r = 20 } })
        WaitSeconds(0.5)
        for i, u in engs do
            local n, g, r = queue(u)
            LOG("TEST note: engineer " .. i .. " queue " .. n .. " (guard " .. g .. ", repair " .. r .. ")")
            check("engineer " .. i .. " has guard and repair orders for the work in the ring", n >= 3 and g >= 2 and r >= 1, true)
        end
        -- 2. a small ring: the click alone, nothing sent
        SelectUnits(engs)
        SimCallback({ Func = 'ReforgedClearOrders', Args = {} }, true)
        WaitSeconds(0.5)
        A.State.sent = nil
        CM.StartCommandMode('order', { name = 'RULEUCC_Guard' })
        WaitSeconds(0.3)
        drag(x0, y0, x0 + 3, y0)
        moho64ui_MouseButton("Left", false, x0 + 3, y0)
        WaitSeconds(1)
        check("a ring under 4: nothing sent", A.State.sent, nil)
        -- 3. no engineer selected: no ring
        local tanks = near('uel0105', -1, -1, 0)
        SelectUnits({ cdr })
        SelectUnits(nil)
        WaitSeconds(0.3)
        CM.StartCommandMode('order', { name = 'RULEUCC_Guard' })
        WaitSeconds(0.3)
        moho64ui_MouseMove(x0, y0)
        moho64ui_MouseButton("Left", true, x0, y0)
        WaitSeconds(0.1)
        check("nothing selected: no ring", AA.State.dragging, false)
        moho64ui_MouseButton("Left", false, x0, y0)
        CM.EndCommandMode(true)
        -- 4. Shift keeps the mode and adds behind
        SelectUnits(engs)
        WaitSeconds(0.3)
        CM.StartCommandMode('order', { name = 'RULEUCC_Move' })
        CM.EndCommandMode(true)
        CM.StartCommandMode('order', { name = 'RULEUCC_Guard' })
        WaitSeconds(0.3)
        A.State.sent = nil
        moho64ui_MouseMove(x0, y0)
        WaitSeconds(0.3)
        moho64ui_MouseButton("Left", true, x0, y0, "Shift")
        for k = 1, 6 do moho64ui_MouseMove(x0 + (x1 - x0) * k / 6, y0 + (y1 - y0) * k / 6) WaitSeconds(0.05) end
        moho64ui_MouseButton("Left", false, x1, y1, "Shift")
        WaitSeconds(1.5)
        check("Shift: the area went to the simulation with Clear off", A.State.sent ~= nil and A.State.sent.Clear == false, true)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
