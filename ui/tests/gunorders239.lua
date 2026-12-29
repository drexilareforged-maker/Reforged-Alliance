-- (TODO 239) guns that stand: an attack order on ground out of reach (too far, too close) must not take the order they have (Reforged; in Vanilla
-- it does, as in the original); and what an unfinished gun takes.
ForkThread(function()
    local failed = 0
    local function check(what, got, want) if got == want then LOG("TEST ok   " .. what .. ": " .. tostring(got)) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end end
    WaitSeconds(3)
    local van = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG('TEST note: vanilla ' .. tostring(van))
    local ids, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Guns239 then ids = Sync.Guns239 end return before() end
    local function Sim(what, at) SimCallback({ Func = 'Guns239', Args = { what = what, at = at } }, false) WaitSeconds(0.6) end
    Sim('make') local n = 0 while not ids and n < 60 do WaitSeconds(0.5) n = n + 0.5 end
    if not ids then LOG('TEST FAIL no unfinished gun') return end
    local cm = import("/lua/ui/game/commandmode.lua")
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local t2, t3, half = GetUnitById(ids.t2), GetUnitById(ids.t3), GetUnitById(ids.half)
    local h, mx = t2:GetPosition(), SessionGetScenarioInfo().size[1] / 2
    local d = VDist2(h[1], h[3], mx, mx)
    local function spot(r) local x, z = h[1] + (mx - h[1]) / d * r, h[3] + (mx - h[3]) / d * r return { x, GetCamera('WorldCamera'):GetFocusPosition()[2], z } end
    local function orders(u) local q = u:GetCommandQueue() or {} local s = '' for _, c in q do s = s .. (c.type or '?') .. string.format('@%.0f,%.0f ', c.position[1], c.position[3]) end return s end
    local function mode() local m = cm.GetCommandMode() return m and m[1] and tostring(m[2] and m[2].name) or "none" end
    -- the attack button, then a left click on the ground r units from the gun
    local function attack(units, r)
        SelectUnits(units) cm.EndCommandMode(true) cm.StartCommandMode("order", { name = "RULEUCC_Attack" })
        local at = spot(r) GetCamera("WorldCamera"):SnapTo(at, { 3.1415927, 1.4, 0 }, 90) WaitSeconds(1.2)
        local s = view:Project(at) local x, y = view.Left() + s.x, view.Top() + s.y
        moho64ui_MouseMove(x, y) WaitSeconds(0.3)
        moho64ui_MouseButton("Left", true, x, y) WaitSeconds(0.1) moho64ui_MouseButton("Left", false, x, y) WaitSeconds(0.4)
        local m = mode() cm.EndCommandMode(true) WaitSeconds(2.5) Sim('say')
        return m
    end
    for _, g in { { 'tier 2 gun', t2, 90, 200, 'too far' }, { 'tier 3 gun', t3, 260, 80, 'too close' } } do
        local m = attack({ g[2] }, g[3]) local first = orders(g[2])
        LOG('TEST note: ' .. g[1] .. ' in range: ' .. first .. ' mode ' .. m)
        check(g[1] .. ' takes the order in range', first ~= '', true)
        m = attack({ g[2] }, g[4]) local after = orders(g[2])
        LOG('TEST note: ' .. g[1] .. ' ' .. g[5] .. ': ' .. after .. ' mode ' .. m)
        if van then check(g[1] .. ': Vanilla loses its order on a click ' .. g[5], after, '') else
            check(g[1] .. ' keeps its order on a click ' .. g[5], after, first)
            check('  and the attack mode stays for another try', m, 'RULEUCC_Attack')
            attack({ g[2] }, g[3] + 20) check(g[1] .. ' takes a new order in range', orders(g[2]) ~= first and orders(g[2]) ~= '', true)
        end
    end
    -- one of two guns reaches it: the order goes out
    if not van then attack({ t2, t3 }, 200) check('two guns, one in range: it takes the order', orders(t3) ~= '', true) end
    if not van then
        -- a ring dragged out of reach, and a unit that can walk there: as before
        local area = import("/moho64ui/reforged/areaattack.lua")
        attack({ t2 }, 90)
        local function drag(r, jx, m)
            SelectUnits({ t2 }) cm.EndCommandMode(true) cm.StartCommandMode("order", { name = "RULEUCC_Attack" })
            local at = spot(r) GetCamera("WorldCamera"):SnapTo(at, { 3.1415927, 1.4, 0 }, 90) WaitSeconds(1.2)
            local s = view:Project(at) local x, y = view.Left() + s.x, view.Top() + s.y
            area.State.sent = nil
            moho64ui_MouseMove(x, y) WaitSeconds(0.3) moho64ui_MouseButton("Left", true, x, y, m) WaitSeconds(0.1)
            moho64ui_MouseMove(x + jx, y) WaitSeconds(0.2) moho64ui_MouseButton("Left", false, x + jx, y, m) WaitSeconds(0.5)
        end
        drag(200, 150) check('a ring dragged out there is still sent', area.State.sent ~= nil, true) WaitSeconds(2)
        local acu = GetArmyAvatars()[1] IssueCommand('Stop')
        local m = attack({ acu }, 200) check('a unit that can walk takes the order out of range', orders(acu) ~= '', true) check('  and the mode ends', m, 'none')
        m = attack({ acu, t2 }, 200) check('a gun together with a unit that walks: the order goes out', m, 'none')
    end
    SelectUnits(nil) SelectUnits({ half }) WaitSeconds(0.5)
    LOG('TEST note: unfinished gun: selected ' .. table.getn(GetSelectedUnits() or {}))
    Sim('half', spot(300)) WaitSeconds(1)
    LOG("TEST done: " .. failed .. " failed")
end)
