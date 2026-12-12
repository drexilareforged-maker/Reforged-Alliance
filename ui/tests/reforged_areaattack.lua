-- Reforged's area attack (ours, 2026-12-11; clean room: /moho64ui/reforged/areaattack.lua and
-- areaattack_sim.lua). In the Attack order mode a drag on open ground draws a red ring; at the release the click's
-- attack on the ground and, for a ring of 4 world units or more, attacks on the ground spread over the disc: every
-- unit at every point. The notes' test: nine bombers, a ring of radius 20: each bomber's queue holds 10 attack-ground
-- orders (1 + 9). Then a small ring (the click alone), a press on a unit (the engine's attack on it, no ring), and the
-- sunflower's points themselves. Run by the test runner (work/tgt/tools/run_test_tgt.ps1 -Callbacks
-- -TestCallbacks -ThreeArmies); the test callbacks TestSpawn, TestQueueCheck, TestIssue in a scratch copy of the fixes.
-- The last line is "TEST done: <n> failed".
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
local function near(bp, x, z, r)
    local out = {}
    for _, u in ours('ALLUNITS') do
        local p = u:GetPosition()
        if u:GetBlueprint().BlueprintId == bp and (p[1] - x) * (p[1] - x) + (p[3] - z) * (p[3] - z) <= r * r then
            table.insert(out, u)
        end
    end
    return out
end

ForkThread(function()
    WaitSeconds(5)
    local A = import('/moho64ui/reforged/areaattack.lua')
    local AS = import('/moho64ui/reforged/areaattack_sim.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local d = { -0.694, 0.720 }
    local p = { 0.720, 0.694 }
    local function at(along, across) return home[1] + along * d[1] + across * p[1], home[3] + along * d[2] + across * p[2] end

    -- the sunflower itself: n points, all inside the disc, b of them on the rim
    local pts = AS.Sunflower(9, 0, 0, 20)
    local rim, inside = 0, true
    for _, q in pts do
        local r = math.sqrt(q[1] * q[1] + q[2] * q[2])
        if r > 20.001 then inside = false end
        if r > 19.999 then rim = rim + 1 end
    end
    check("nine points", table.getn(pts), 9)
    check("all inside the disc", inside, true)
    check("six on the rim (round(2 sqrt 9))", rim, 6)

    local bx, bz = at(-15, 20)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uea0103', x = bx, z = bz, count = 9, dx = 3 * p[1], dz = 3 * p[2] } })
    WaitSeconds(3)
    local bombers = near('uea0103', bx, bz, 30)
    check("nine bombers", table.getn(bombers), 9)
    local cx, cz = at(60, 0)
    GetCamera('WorldCamera'):SnapTo({ cx, home[2], cz }, { math.atan2(d[1], d[2]), 1.4, 0 }, 120)
    WaitSeconds(1)

    -- 1. a ring of radius 20
    SelectUnits(bombers)
    WaitSeconds(0.3)
    CM.StartCommandMode('order', { name = 'RULEUCC_Attack' })
    WaitSeconds(0.3)
    local c = view:Project({ cx, home[2], cz })
    local e = view:Project({ cx + 20, home[2], cz })
    local x0, y0 = view.Left() + c.x, view.Top() + c.y
    local x1, y1 = view.Left() + e.x, view.Top() + e.y
    moho64ui_MouseMove(x0, y0)
    WaitSeconds(0.3)
    moho64ui_MouseButton("Left", true, x0, y0)
    for k = 1, 6 do
        moho64ui_MouseMove(x0 + (x1 - x0) * k / 6, y0 + (y1 - y0) * k / 6)
        WaitSeconds(0.05)
    end
    WaitSeconds(0.2)
    check("the press starts the ring", A.State.dragging, true)
    check("the ring is shown", A.State.shown, true)
    check("its radius is about 20", math.abs(A.State.radius - 20) < 2.5, true)
    LOG("TEST note: the ring's radius " .. tostring(A.State.radius))
    moho64ui_MouseButton("Left", false, x1, y1)
    WaitSeconds(1)
    check("the ring is gone", A.State.shown, false)
    check("the area went to the simulation", A.State.sent ~= nil, true)
    check("the Attack mode ended (no Shift)", not (CM.GetCommandMode() or {})[1], true)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 10, min = 10, max = 10, cover = 10,
        what = "nine bombers, a ring of 20: each has 10 attacks on the ground (1 + 9), on 10 places" } }, true)
    WaitSeconds(1)

    -- 2. a small ring: the click alone
    SimCallback({ Func = 'TestIssue', Args = { kind = 'move', points = {}, clear = true } }, true)
    WaitSeconds(0.5)
    A.State.sent = nil
    CM.StartCommandMode('order', { name = 'RULEUCC_Attack' })
    WaitSeconds(0.3)
    local e2 = view:Project({ cx + 2, home[2], cz })
    e2 = { x = view.Left() + e2.x, y = view.Top() + e2.y }
    moho64ui_MouseMove(x0, y0)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, x0, y0)
    moho64ui_MouseMove(e2.x, e2.y)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", false, e2.x, e2.y)
    WaitSeconds(1)
    check("a ring under 4: nothing more sent", A.State.sent, nil)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 10, min = 1, max = 1,
        what = "a ring under 4: the click's one attack on the ground" } }, true)
    WaitSeconds(0.5)

    -- 3. a press on a unit: the engine's attack on it, no ring
    local ux, uz = at(45, -25)
    SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = 'urb1101', x = ux, z = uz, count = 1 } })
    local rx, rz = at(30, -40)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ueb3101', x = rx, z = rz, count = 1 } })
    WaitSeconds(2)
    SimCallback({ Func = 'TestIssue', Args = { kind = 'move', points = {}, clear = true } }, true)
    WaitSeconds(0.5)
    CM.StartCommandMode('order', { name = 'RULEUCC_Attack' })
    WaitSeconds(0.3)
    local u = view:Project({ ux, home[2], uz })
    u = { x = view.Left() + u.x, y = view.Top() + u.y }
    moho64ui_MouseMove(u.x, u.y)
    WaitSeconds(0.4)
    local info = GetRolloverInfo()
    -- (on our radar, not seen: its blip, whose rollover names no type: "unknown")
    check("the mouse is on the enemy power generator's blip", info and info.armyIndex, 2)
    moho64ui_MouseButton("Left", true, u.x, u.y)
    WaitSeconds(0.1)
    check("a press on a unit starts no ring", A.State.dragging, false)
    moho64ui_MouseButton("Left", false, u.x, u.y)
    WaitSeconds(1)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 10, min = 1, max = 1,
        what = "a press on a unit: the one attack on it" } }, true)
    WaitSeconds(0.5)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
