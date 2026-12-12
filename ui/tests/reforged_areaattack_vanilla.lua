-- Reforged's area attack in a Vanilla game (ours, 2026-12-11; /moho64ui/reforged/areaattack.lua): none of it. In the
-- Attack order mode a press and drag on the ground draws no ring and the release gives the game's one attack on the
-- ground; the simulation takes no area even when it is sent straight to it. Run by the test runner
-- (work/tgt/tools/run_test_tgt.ps1 -Callbacks -TestCallbacks -ThreeArmies -Options 'ReforgedMode=vanilla'); the test
-- callbacks TestSpawn, TestIssue and TestQueueCheck in a scratch copy of the fixes. The last line is "TEST done: <n> failed".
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
    WaitSeconds(5)
    check("the game is a Vanilla one", import('/moho64ui/reforged/mode.lua').Vanilla(), true)
    local A = import('/moho64ui/reforged/areaattack.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local d = { -0.694, 0.720 }
    local function at(along) return home[1] + along * d[1], home[3] + along * d[2] end
    local tx, tz = at(-12)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = tx, z = tz, count = 3, dx = 3 } })
    WaitSeconds(2)
    UISelectionByCategory('LAND MOBILE TECH1 DIRECTFIRE', false, false, false, false)
    local tanks = GetSelectedUnits() or {}
    check("three tanks", table.getn(tanks), 3)
    local cx, cz = at(40)
    GetCamera('WorldCamera'):SnapTo({ cx, home[2], cz }, { math.atan2(d[1], d[2]), 1.4, 0 }, 120)
    WaitSeconds(1)
    CM.StartCommandMode('order', { name = 'RULEUCC_Attack' })
    WaitSeconds(0.3)
    local c = view:Project({ cx, home[2], cz })
    local e = view:Project({ cx + 20, home[2], cz })
    local x0, y0 = view.Left() + c.x, view.Top() + c.y
    local x1, y1 = view.Left() + e.x, view.Top() + e.y
    A.State.sent = nil
    moho64ui_MouseMove(x0, y0)
    WaitSeconds(0.3)
    moho64ui_MouseButton("Left", true, x0, y0)
    for k = 1, 6 do
        moho64ui_MouseMove(x0 + (x1 - x0) * k / 6, y0 + (y1 - y0) * k / 6)
        WaitSeconds(0.05)
    end
    WaitSeconds(0.2)
    check("no ring", A.State.dragging or A.State.shown, false)
    moho64ui_MouseButton("Left", false, x1, y1)
    WaitSeconds(1)
    check("no area sent", tostring(A.State.sent), 'nil')
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 10, min = 0, max = 1, what = "Vanilla: at most the game's one attack on the ground" } }, true)
    -- sent straight to the simulation after an attack on the ground: taken by nobody
    SimCallback({ Func = 'TestIssue', Args = { kind = 'attackground', points = { { cx, cz } }, clear = true } }, true)
    SimCallback({ Func = 'ReforgedAreaAttack', Args = { Radius = 20 } }, true)
    WaitSeconds(1)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 10, min = 1, max = 1, what = "Vanilla: the simulation takes no area" } }, true)
    WaitSeconds(0.5)
    CM.EndCommandMode(true)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
