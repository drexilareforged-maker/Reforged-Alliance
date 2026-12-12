-- Reforged teleport (task Q3-sim area "Teleport", 2026-12-11; F-sim-215 and F-sim-216): a teleport without the teleport
-- order and one outside the map are ignored, the charge shows at the destination from 40 % of the charge time, a UEF
-- arrival hides the commander for a moment, and a commander whose teleporter is taken off during the charge stays where
-- it is, mobile, with no orders. In a Vanilla game the game's own teleport. Run as tools/reforged_tests.ps1's game
-- (cheats on, the test callbacks TestSpawn) with builder cmd's own test callbacks (work/cmd/tools/test_callbacks_cmd.lua,
-- run_test_cmd.ps1 -MoreCallbacks) and the balance package (its teleport cost by distance), once as it is and once with
-- ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local captured = {}
    local onSync = OnSync
    OnSync = function()
        if Sync and Sync.ReforgedTestFacts then
            for k, v in Sync.ReforgedTestFacts do captured[k] = v end
        end
        return onSync()
    end
    local asked = 0
    local function facts(id, fields)
        asked = asked + 1
        local tag = 'f' .. asked
        SimCallback({ Func = 'TestUnitFacts', Args = { id = id, tag = tag, fields = fields or {} } })
        local waited = 0
        while not captured[tag] and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return captured[tag] or {}
    end
    local F = { 'TeleportThread', 'ReforgedTeleportThere', 'ReforgedTeleportHidden', 'UnitBeingTeleported' }
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local cid = cdr:GetEntityId()
    local home = cdr:GetPosition()
    local size = SessionGetScenarioInfo().size or { 512, 512 }
    SimCallback({ Func = 'TestRich', Args = { army = 1 } })

    -- 1. a tank's own OnTeleportUnit called without the teleport order
    local before = {}
    for _, u in ours('ALLUNITS') do before[u:GetEntityId()] = true end
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = home[1] + 8, z = home[3] + 8, count = 1 } })
    WaitSeconds(1.5)
    local tank
    for _, u in ours('ALLUNITS') do
        if not before[u:GetEntityId()] and u:GetBlueprint().BlueprintId == 'uel0201' then tank = u end
    end
    check("a tank made", tank ~= nil, true)
    if tank then
        SimCallback({ Func = 'TestTeleportDirect', Args = { id = tank:GetEntityId(), x = home[1] + 20, z = home[3] + 20 } })
        WaitSeconds(1)
        local f = facts(tank:GetEntityId(), F)
        if vanilla then
            check("Vanilla: a teleport without the order starts (the game's own)", f.TeleportThread, 'object')
        else
            check("a teleport without the order: no teleport", f.TeleportThread, nil)
        end
    end

    -- 2. the commander's teleporter
    SimCallback({ Func = 'TestEnhance', Args = { id = cid, enh = 'Teleporter' } })
    WaitSeconds(0.5)
    local f = facts(cid, F)
    if not vanilla then check("teleporter fitted: the teleport order", f.teleportCap, true) end

    -- 3. outside the map (Reforged only: the game's own would jump there)
    if not vanilla then
        SimCallback({ Func = 'TestTeleportDirect', Args = { id = cid, x = -40, z = home[3] } })
        WaitSeconds(0.5)
        f = facts(cid, F)
        check("outside the map: no teleport", f.TeleportThread, nil)
        check("outside the map: not immobile", f.immobile, false)
    end

    -- 4. a teleport of 60 towards the map's middle
    local dx = (home[1] < size[1] / 2) and 60 or -60
    local tx, tz = home[1] + dx, home[3]

    -- 3b. the cost tag by the mouse (/moho64ui/reforged/teleportcost.lua)
    local TC = import('/moho64ui/reforged/teleportcost.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    SelectUnits({ cdr })
    WaitSeconds(0.3)
    CM.StartCommandMode('order', { name = 'RULEUCC_Teleport' })
    WaitSeconds(0.3)
    if vanilla then
        check("Vanilla: no cost tag", TC.State.shown, false)
        CM.EndCommandMode(true)
    else
        check("teleport cursor: the cost tag up", TC.State.shown, true)
        check("teleport cursor: the tag has its energy line", TC.State.energy ~= '', true)
        CM.EndCommandMode(true)
        WaitSeconds(0.1)
        check("teleport cursor off: the tag gone", TC.State.shown, false)
        local list = TC.Teleporters({ cdr, tank })
        check("of commander and tank, one can teleport", table.getn(list), 1)
        local p = math.pow(60, 2.1)
        local e, t, total, longest = TC.Preview(list, { tx, home[2], tz }, false)
        check("cost tag, 60 away: energy", total and math.abs(total - (100000 + 0.5 * p)) < 1, true)
        check("cost tag, 60 away: time", longest and math.abs(longest - (20 + 0.00001 * p)) < 0.01, true)
        check("cost tag, 60 away: the time line", t, string.format('%.1f', 20 + 0.00001 * p))
        check("cost tag, 60 away: the energy line", e, string.format('%d (-%d)', math.floor(100000 + 0.5 * p + 0.5),
            math.floor((100000 + 0.5 * p) / (20 + 0.00001 * p) + 0.5)))
        local e2, t2 = TC.Preview(list, { -5, 0, tz }, false)
        check("cost tag off the map: dashes", e2 .. ' ' .. t2, '-- --')
        local e3, t3, total3 = TC.Preview({ cdr, cdr }, { tx, home[2], tz }, false)
        check("cost tag, two units: the energy adds up", total3 and math.abs(total3 - 2 * (100000 + 0.5 * p)) < 1, true)
        -- the distance counts height as well (three dimensions, as the simulation's cost does)
        local p3 = math.pow(math.sqrt(60 * 60 + 40 * 40), 2.1)
        local _, _, total4, longest4 = TC.Preview(list, { tx, home[2] + 40, tz }, false)
        check("cost tag, 40 higher: energy by the 3D distance", total4 and math.abs(total4 - (100000 + 0.5 * p3)) < 1, true)
        check("cost tag, 40 higher: time by the 3D distance", longest4 and math.abs(longest4 - (20 + 0.00001 * p3)) < 0.01, true)
        if tank then
            local tpos = tank:GetPosition()
            SimCallback({ Func = 'TestMove', Args = { id = tank:GetEntityId(), x = tpos[1] + 30, z = tpos[3] + 30 } })
            WaitSeconds(0.5)
            local q = TC.StartOf(tank, true)
            local n = TC.StartOf(tank, false)
            local now = tank:GetPosition()
            check("with Shift: from the queued move's point", math.abs(q[1] - (tpos[1] + 30)) < 1 and math.abs(q[3] - (tpos[3] + 30)) < 1, true)
            check("without Shift: from where it stands", math.abs(n[1] - now[1]) < 1 and math.abs(n[3] - now[3]) < 1, true)
        end
    end
    SelectUnits(nil)
    SimCallback({ Func = 'TestWatchBones', Args = { id = cid } })
    WaitSeconds(0.2)
    SimCallback({ Func = 'TestTeleport', Args = { id = cid, x = tx, z = tz } })
    local t0 = GameTime()
    local function waitUntil(t)
        while GameTime() < t0 + t do WaitSeconds(0.1) end
    end
    waitUntil(2)
    f = facts(cid, F)
    check("charging: teleporting", f.teleporting, true)
    check("charging: immobile", f.immobile, true)
    check("charging: the teleport thread", f.TeleportThread, 'object')
    check("charging at 2 s: nothing at the destination yet", f.ReforgedTeleportThere, nil)
    if vanilla then
        waitUntil(10)
        f = facts(cid, F)
        check("Vanilla at 10 s: still charging", f.teleporting, true)
        check("Vanilla at 10 s: nothing at the destination", f.ReforgedTeleportThere, nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    waitUntil(6)
    f = facts(cid, F)
    check("at 6 s (under 40 % of 20 s): nothing at the destination yet", f.ReforgedTeleportThere, nil)
    waitUntil(10)
    f = facts(cid, F)
    check("at 10 s: the charge shows at the destination", f.ReforgedTeleportThere, 'object')
    check("at 10 s: still charging", f.teleporting, true)
    waitUntil(26)
    f = facts(cid, F)
    check("arrived: x at the destination", f.x and math.abs(f.x - tx) < 2, true)
    check("arrived: z at the destination", f.z and math.abs(f.z - tz) < 2, true)
    check("arrived: mobile", f.immobile, false)
    check("arrived: not teleporting", f.teleporting, false)
    check("arrived: the destination's charge gone", f.ReforgedTeleportThere, nil)
    check("arrived: hidden once (UEF)", (f.hides or 0) >= 1, true)
    check("arrived: shown again", (f.shows or 0) >= 1, true)
    check("arrived: not hidden now", f.ReforgedTeleportHidden, nil)

    -- 5. back home, the teleporter taken off during the charge
    local ax, az = f.x, f.z
    SimCallback({ Func = 'TestTeleport', Args = { id = cid, x = home[1], z = home[3] } })
    t0 = GameTime()
    waitUntil(3)
    f = facts(cid, F)
    check("second charge: teleporting", f.teleporting, true)
    SimCallback({ Func = 'TestEnhance', Args = { id = cid, enh = 'TeleporterRemove' } })
    waitUntil(26)
    f = facts(cid, F)
    check("teleporter off: no teleport order", f.teleportCap, false)
    check("teleporter off: stayed (x)", f.x and ax and math.abs(f.x - ax) < 2, true)
    check("teleporter off: stayed (z)", f.z and az and math.abs(f.z - az) < 2, true)
    check("teleporter off: mobile", f.immobile, false)
    check("teleporter off: no teleport thread", f.TeleportThread, nil)
    check("teleporter off: no orders", f.queue, 0)
    check("teleporter off: nothing at the destination", f.ReforgedTeleportThere, nil)
    LOG("TEST done: " .. failed .. " failed")
end)
