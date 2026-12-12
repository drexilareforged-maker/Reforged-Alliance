-- Reforged leftovers of the sim's commanders, weapons and intel areas (task Q3-sim leftovers, 2026-12-11; F-sim-133,
-- 135, 202, 206, 209 in the clean-room notes sim.md):
--   1. commander build guards (F-sim-202): a commander that starts building stops its walk; a support commander told
--      it starts a unit it cannot build (the engine's broken rebuild) stops, its orders cleared and the unit removed;
--      the units assisting a commander take the costs of its next enhancement;
--   2. docked drones (F-sim-206): a drone docked on its commander cannot be targeted and keeps no "attached" state (an
--      engineer guarding it goes on guarding it); undocked it can be targeted again; a drone leaves no wreck;
--   3. the Cybran commander (F-sim-209): the torpedo launcher's sonar range, the laser off while carried by a
--      transport and on again after, the build bots by engineering suite;
--   4. the Quantum Optics Facility (F-sim-133, F-sim-577): the price of a new place drawn over time, the place waiting
--      until it is paid, the area seeing under water, the intel switch taking the area and its upkeep off and back;
--   5. launch orders on a unit (F-sim-135, the engine's own): three launches queued on a walking Megalith all hit it;
--      a launch at the ground stays on the ground.
-- With the game option ReforgedTestDeadTarget = 1 it does only this: a launch on a unit killed at once (the case the
-- notes leave open: what the launcher does with the order is noted, and whether it launches again after).
-- Run as tools/reforged_tests.ps1's game (cheats on) with builder cmd's own test callbacks (work/cmd/tools/
-- test_callbacks_cmd.lua, run_test_cmd.ps1 -MoreCallbacks), once as it is and once with ReforgedMode = 'vanilla'.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function note(s) LOG("TEST note: " .. s) end

local captured, spawned = {}, {}
local onSync = OnSync
OnSync = function()
    if Sync and Sync.ReforgedTestFacts then
        for k, v in Sync.ReforgedTestFacts do captured[k] = v end
    end
    if Sync and Sync.ReforgedTestSpawned then
        for k, v in Sync.ReforgedTestSpawned do spawned[k] = v end
    end
    return onSync()
end

ForkThread(function()
    local asked = 0
    local function wait(tag)
        local waited = 0
        while captured[tag] == nil and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return captured[tag] or {}
    end
    -- a callback that answers in Sync.ReforgedTestFacts[tag]
    local function query(func, args)
        asked = asked + 1
        local tag = 'q' .. asked
        args.tag = tag
        SimCallback({ Func = func, Args = args })
        return wait(tag)
    end
    local function facts(id, opts)
        opts = opts or {}
        return query('TestUnitFacts', { id = id, fields = opts.fields or {}, units = opts.units or {}, extra = opts.extra,
            sonar = opts.sonar, ammo = opts.ammo })
    end
    local function make(army, bp, x, z, more)
        more = more or {}
        asked = asked + 1
        local tag = 's' .. asked
        SimCallback({ Func = 'TestSpawnAt', Args = { army = army, bp = bp, x = x, z = z, tag = tag, hold = more.hold ~= false,
            immobile = more.immobile, surface = more.surface } })
        local waited = 0
        while spawned[tag] == nil and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return spawned[tag] or nil
    end
    local function cb(func, args) SimCallback({ Func = func, Args = args }) end
    local function dist(a, b)
        if not (a and b and a.x and b.x) then return 1e9 end
        local dx, dz = a.x - b.x, a.z - b.z
        return math.sqrt(dx * dx + dz * dz)
    end
    -- polls `get` every half second until `done(value)` or `limit` seconds: the last value and the time taken
    local function poll(limit, get, done)
        local t, v = 0, get()
        while not done(v) and t < limit do
            WaitSeconds(0.5)
            t = t + 0.5
            v = get()
        end
        return v, t
    end
    local function count(list, bp, army)
        local n = 0
        for _, e in list or {} do
            if e.bp == bp and (not army or e.army == army) then n = n + 1 end
        end
        return n
    end

    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    note("a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local acu = GetArmyAvatars()[1]
    local cdr = acu and acu:GetEntityId()
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    cb('TestHoldFire', { id = cdr })
    cb('TestRich', { army = 1 })
    WaitSeconds(0.5)
    local p = facts(cdr)
    p = { x = p.x, z = p.z }

    -- dry land for the launch test and the transport's drop point: the Megalith's walk across one of eight directions
    -- 60 away from the start, the drop point 30 to the other side
    local dirs, pts = {}, {}
    for k = 0, 7 do
        local a = k * math.pi / 4
        local d = { x = math.cos(a), z = math.sin(a) }
        local s = { x = -d.z, z = d.x }
        table.insert(dirs, { d = d, s = s })
        for _, q in { { 60, 0 }, { 60, 20 }, { 60, 40 }, { 60, 70 }, { 60, -30 } } do
            table.insert(pts, { p.x + d.x * q[1] + s.x * q[2], p.z + d.z * q[1] + s.z * q[2] })
        end
    end
    local depth = query('TestGround', { pts = pts })
    local dir = nil
    for k = 1, 8 do
        local dry = true
        for j = 1, 5 do
            if (depth[(k - 1) * 5 + j] or 1) > 0 then dry = false end
        end
        if dry and not dir then dir = dirs[k] end
    end
    if not dir then
        note("no dry way for the Megalith: the first direction taken")
        dir = dirs[1]
    end

    local opts = (SessionGetScenarioInfo() or {}).Options or {}
    if opts.ReforgedTestDeadTarget == '1' or opts.ReforgedTestDeadTarget == 1 then
        -- a launch on a unit killed at once
        local L = { x = p.x - 8, z = p.z - 8 }
        local launcher = make(1, 'ueb2108', L.x, L.z, { hold = false })
        local T = { x = p.x + dir.d.x * 60, z = p.z + dir.d.z * 60 }
        local tank = make(3, 'uel0201', T.x, T.z)
        WaitSeconds(0.5)
        cb('TestGiveAmmo', { id = launcher, n = 2 })
        WaitSeconds(0.5)
        cb('TestLaunch', { id = launcher, target = tank })
        cb('TestKillUnit', { id = tank })
        WaitSeconds(8)
        local fl = facts(launcher, { extra = true, ammo = true })
        note(string.format("launch on a unit killed at once: the launcher's queue %s, missiles %s (2 before)",
            tostring(fl.queue), tostring(fl.ammo)))
        cb('TestLaunch', { id = launcher, x = T.x, z = T.z })
        local fl2 = poll(15, function() return facts(launcher, { extra = true, ammo = true }) end,
            function(f) return (f.ammo or 0) < (fl.ammo or 0) end)
        note(string.format("then a launch at the ground: queue %s, missiles %s", tostring(fl2.queue), tostring(fl2.ammo)))
        check("the game runs on, the launcher alive", fl2.exists and not fl2.dead, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 1. commander build guards
    -- (a) starting to build stops the walk (the engine's call, made here on a walking commander)
    local e0 = make(1, 'uel0105', p.x - 6, p.z - 6)
    cb('TestMove', { id = cdr, x = p.x + 30, z = p.z })
    WaitSeconds(1.5)
    local f1 = facts(cdr)
    cb('TestStartBuildCall', { id = cdr, target = e0, order = 'Build', stop = true })
    WaitSeconds(3)
    local f2 = facts(cdr)
    local moved = dist(f1, f2)
    note(string.format("after the start of a build the commander went %.2f", moved))
    if vanilla then
        check("Vanilla: the commander walks on (the game's own)", moved > 2, true)
    else
        check("a commander that starts building stops its walk", moved < 1.5, true)
    end
    cb('TestStop', { id = cdr })

    -- (b) a support commander told it starts a unit it cannot build (a Cybran engineer's power plant)
    local sp = { x = p.x - 30, z = p.z + 20 }
    local sacu = make(1, 'uel0301', sp.x, sp.z)
    local ceng = make(1, 'url0105', sp.x - 10, sp.z + 10)
    if sacu and ceng then
        cb('TestMove', { id = sacu, x = sp.x, z = sp.z + 60 })
        cb('TestRelayStartBuild', { from = ceng, to = sacu })
        cb('TestBuild', { id = ceng, bp = 'urb1101', x = sp.x - 16, z = sp.z + 16 })
        local fr = poll(15, function() return facts(ceng, { fields = { 'TestRelayed', 'TestRelayFraction', 'TestRelayTarget' } }) end,
            function(f) return f.TestRelayed end)
        check("the engineer starts its power plant (the support commander is told so too)", fr.TestRelayed, true)
        note("the power plant at " .. tostring(fr.TestRelayFraction))
        WaitSeconds(1)
        local ft = fr.TestRelayTarget and facts(fr.TestRelayTarget) or {}
        local fs = facts(sacu)
        if vanilla then
            check("Vanilla: the unit stays", ft.exists, true)
            check("Vanilla: the support commander walks on", (fs.queue or 0) >= 1, true)
        else
            check("the unit it cannot build is removed", ft.exists, false)
            check("the support commander's orders are cleared", fs.queue, 0)
        end
        cb('TestStop', { id = ceng })
    else
        check("a support commander and a Cybran engineer made", false, true)
    end

    -- (c) the units assisting the commander take the costs of its next enhancement
    local fq = facts(cdr)
    local helpers = {}
    for _, d in { { -5, 5 }, { 5, 5 }, { 0, -6 } } do
        local id = make(1, 'uel0105', fq.x + d[1], fq.z + d[2])
        if id then
            table.insert(helpers, id)
            cb('TestGuard', { id = id, target = cdr })
        end
    end
    WaitSeconds(1)
    cb('TestEnhanceOrder', { id = cdr, enh = 'LeftPod', clear = true })
    cb('TestEnhanceOrder', { id = cdr, enh = 'AdvancedEngineering' })
    local fe1 = poll(10, function() return facts(cdr, { extra = true }) end, function(f) return f.enhancing and f.workE end)
    check("the first enhancement is under way", fe1.enhancing and true or false, true)
    local firstE, firstT = fe1.workE or 0, fe1.workT or 1
    local fe2 = poll(60, function() return facts(cdr, { extra = true }) end,
        function(f) return f.enhancing and f.workE and f.workE ~= firstE end)
    check("the second enhancement is under way", fe2.enhancing and fe2.workE ~= firstE, true)
    WaitSeconds(2)
    fe2 = facts(cdr, { extra = true })
    local helping, right = 0, 0
    for _, id in helpers do
        local fh = facts(id, { extra = true })
        if fh.focus == cdr and fh.br and fe2.workE and fe2.workT then
            helping = helping + 1
            local want = fe2.workE * fh.br / fe2.workT
            local stale = firstE * fh.br / firstT
            note(string.format("assister %s: energy %.1f a second (the new enhancement's %.1f, the last one's %.1f)",
                tostring(id), fh.cE or -1, want, stale))
            if math.abs((fh.cE or 0) - want) <= 0.1 * want then right = right + 1 end
        end
    end
    check("units assist the commander's second enhancement", helping > 0, true)
    if vanilla then
        note(right .. " of " .. helping .. " assisters at the new enhancement's costs (Vanilla)")
    else
        check("every assister takes the new enhancement's costs", right, helping)
    end
    cb('TestStop', { id = cdr })
    for _, id in helpers do cb('TestStop', { id = id }) end
    WaitSeconds(1)

    -- 2. docked drones
    local drone = facts(cdr, { units = { 'LeftPod' } }).LeftPod
    check("a drone", drone and true or false, true)
    if drone then
        local fd = poll(25, function() return facts(drone, { extra = true }) end, function(f) return f.parent == cdr end)
        check("the drone docks on its commander", fd.parent == cdr, true)
        note("docked: layer " .. tostring(fd.layer) .. ", untargetable " .. tostring(fd.dnt) .. ", attached " .. tostring(fd.attached))
        if vanilla then
            check("Vanilla: docked it is attached", fd.attached, true)
            check("Vanilla: docked it can be targeted", fd.dnt, false)
        else
            check("docked it cannot be targeted", fd.dnt, true)
            check("docked it keeps no attached state", fd.attached, false)
        end
        local fa = facts(cdr)
        cb('TestMove', { id = cdr, x = fa.x + 12, z = fa.z })
        WaitSeconds(5)
        fa = facts(cdr)
        fd = facts(drone, { extra = true })
        note(string.format("the commander walked: the drone %.2f from it", dist(fa, fd)))
        check("docked, it rides on its commander", fd.parent == cdr and dist(fa, fd) < 4, true)
        -- an enemy's anti-air close by
        cb('TestWatchDamage', { id = drone })
        local aa = make(3, 'url0104', fa.x + 12, fa.z + 4, { hold = false })
        WaitSeconds(4)
        if aa then cb('TestKillUnit', { id = aa }) end
        fd = facts(drone, { extra = true })
        local shots = table.getn(fd.hits or {})
        if vanilla then
            note("Vanilla: the docked drone took " .. shots .. " hits from the anti-air")
        else
            check("docked, the anti-air close by does not hit it", shots, 0)
        end
        if fd.exists and not fd.dead then
            -- an engineer guarding the docked drone
            local e2 = make(1, 'uel0105', fa.x - 6, fa.z - 6)
            if e2 then
                cb('TestGuard', { id = e2, target = drone })
                WaitSeconds(3)
                local fg = facts(e2)
                if vanilla then
                    note("Vanilla: the engineer's guard of the docked drone " .. (fg.guarded == drone and "holds" or "ended"))
                else
                    check("an engineer guarding the docked drone keeps its guard", fg.guarded, drone)
                end
            end
            -- undocked
            cb('TestMove', { id = drone, x = fa.x + 10, z = fa.z + 10 })
            WaitSeconds(1)
            fd = facts(drone, { extra = true })
            check("told to go: off its commander", fd.parent ~= cdr, true)
            check("undocked it can be targeted", fd.dnt, false)
            -- back on: killed while docked, no wreck
            fd = poll(15, function() return facts(drone, { extra = true }) end, function(f) return f.parent == cdr end)
            note("back on its commander: " .. tostring(fd.parent == cdr) .. ", layer " .. tostring(fd.layer))
            if not vanilla then cb('TestScriptBit', { id = drone, bit = 'RULEUTC_WeaponToggle', on = false }) end
            local at = { x = fd.x, z = fd.z }
            cb('TestKillUnit', { id = drone })
            WaitSeconds(6)
            local nb = query('TestNearby', { x = at.x, z = at.z, r = 15 })
            local wrecks = count(nb.wrecks, 'uea0001')
            if vanilla then
                note("Vanilla: " .. wrecks .. " drone wrecks")
            else
                check("a drone leaves no wreck", wrecks, 0)
            end
        else
            note("the drone was shot down: its other checks left out")
        end
    end

    -- 3. the Cybran commander
    local c = { x = p.x + 40, z = p.z - 40 }
    local cyb = make(1, 'url0001', c.x, c.z)
    if cyb then
        WaitSeconds(1)
        local fc = facts(cyb, { extra = true, sonar = true })
        check(vanilla and "Vanilla: sonar 60 (the game's)" or "no torpedo launcher: sonar 24", fc.sonar, vanilla and 60 or 24)
        cb('TestEnhance', { id = cyb, enh = 'NaniteTorpedoTube' })
        WaitSeconds(0.5)
        check("the torpedo launcher: sonar 60", facts(cyb, { extra = true, sonar = true }).sonar, 60)
        cb('TestEnhance', { id = cyb, enh = 'NaniteTorpedoTubeRemove' })
        WaitSeconds(0.5)
        check(vanilla and "Vanilla: taken off, sonar stays 60" or "taken off: sonar 24 again",
            facts(cyb, { extra = true, sonar = true }).sonar, vanilla and 60 or 24)

        -- the laser in a transport
        cb('TestWatchWeapon', { id = cyb, label = 'MLG' })
        cb('TestEnhance', { id = cyb, enh = 'MicrowaveLaserGenerator', slot = true })
        WaitSeconds(0.5)
        fc = facts(cyb, { extra = true })
        check("the laser is on through its enhancement", fc.wOn and fc.wOn.MLG, true)
        local tr = make(1, 'uea0104', c.x + 8, c.z + 8)
        if tr then
            WaitSeconds(0.5)
            cb('TestLoad', { id = cyb, transport = tr })
            fc = poll(40, function() return facts(cyb, { extra = true, fields = { 'ReforgedLaserCarried' } }) end,
                function(f) return f.attached end)
            check("carried by the transport", fc.attached, true)
            WaitSeconds(1)
            fc = facts(cyb, { extra = true, fields = { 'ReforgedLaserCarried' } })
            check("carried: the laser is off", fc.wOn and fc.wOn.MLG, false)
            local drop = { x = p.x + dir.d.x * 60 - dir.s.x * 30, z = p.z + dir.d.z * 60 - dir.s.z * 30 }
            cb('TestUnload', { id = tr, x = drop.x, z = drop.z })
            fc = poll(45, function() return facts(cyb, { extra = true, fields = { 'ReforgedLaserCarried' } }) end,
                function(f) return f.attached == false end)
            check("set down", fc.attached, false)
            WaitSeconds(1.5)
            fc = facts(cyb, { extra = true, fields = { 'ReforgedLaserCarried' } })
            if vanilla then
                note("Vanilla: set down, the laser is " .. ((fc.wOn and fc.wOn.MLG) and "on" or "off (the game's own fault)"))
            else
                check("set down: the laser is on again", fc.wOn and fc.wOn.MLG, true)
            end
        else
            check("a transport made", false, true)
        end

        -- the build bots
        local function Bots(at)
            local most = 0
            for i = 1, 12 do
                WaitSeconds(0.5)
                local nb = query('TestNearby', { x = at.x, z = at.z, r = 20 })
                local n = count(nb.units, 'ura0001', 1)
                if n > most then most = n end
            end
            return most
        end
        fc = facts(cyb)
        cb('TestBuild', { id = cyb, bp = 'urb1101', x = fc.x + 8, z = fc.z })
        local b1 = Bots(fc)
        check(vanilla and "Vanilla: 5 build bots" or "no engineering suite: 2 build bots", b1, vanilla and 5 or 2)
        cb('TestStop', { id = cyb })
        WaitSeconds(3)
        cb('TestEnhance', { id = cyb, enh = 'AdvancedEngineering', slot = true })
        WaitSeconds(0.5)
        cb('TestBuild', { id = cyb, bp = 'urb1101', x = fc.x - 8, z = fc.z })
        local b2 = Bots(fc)
        check(vanilla and "Vanilla: still 5 build bots" or "the first engineering suite: 3 build bots", b2, vanilla and 5 or 3)
        cb('TestStop', { id = cyb })
    else
        check("a Cybran commander made", false, true)
    end

    -- 4. the Quantum Optics Facility
    local w = query('TestFindWater', { x = p.x, z = p.z, depth = 8 })
    if not w.x then
        check("deep water found for the submarine", false, true)
    else
        note(string.format("deep water at %.0f, %.0f (%.0f away, %.1f deep)", w.x, w.z, dist(w, p), w.depth or -1))
        local sub = make(3, 'urs0203', w.x, w.z, { surface = true })
        if sub then cb('TestDive', { id = sub }) end
        local fac = make(1, 'xab3301', p.x - 30, p.z - 30)
        WaitSeconds(5)
        local function optics() return query('TestOpticsFacts', { id = fac, sub = sub, army = 1 }) end
        local fo = optics()
        local seen0 = fo.seen
        note("the submarine: layer " .. tostring(fo.subLayer) .. ", seen before any area " .. tostring(seen0))
        cb('TestEnergy', { army = 1, amount = 4000 })
        WaitSeconds(0.3)
        local L2 = { x = p.x + 40, z = p.z + 40 }
        cb('TestTargetLocation', { id = fac, x = L2.x, z = L2.z })
        WaitSeconds(0.5)
        cb('TestTargetLocation', { id = fac, x = w.x, z = w.z })
        WaitSeconds(2.5)
        fo = optics()
        note(string.format("4,000 stored: charges %s, progress %.2f, area %s, stored %.0f", tostring(fo.charges),
            fo.work or -1, tostring(fo.area), fo.stored or -1))
        if vanilla then
            check("Vanilla: too little energy, the order is ignored", fo.area, false)
            cb('TestRich', { army = 1 })
            WaitSeconds(0.5)
            cb('TestTargetLocation', { id = fac, x = w.x, z = w.z })
            WaitSeconds(1.5)
            fo = optics()
            check("Vanilla: enough energy, the area at once", fo.area and dist({ x = fo.ax, z = fo.az }, w) < 2, true)
            note("Vanilla: the area's water vision " .. tostring(fo.water) .. ", the submarine seen " .. tostring(fo.seen))
            cb('TestScriptBit', { id = fac, bit = 'RULEUTC_IntelToggle', on = true })
            WaitSeconds(1.5)
            fo = optics()
            note("Vanilla: switched off: vision " .. tostring(fo.vision) .. ", water vision " .. tostring(fo.water)
                .. ", upkeep " .. tostring(fo.cE) .. ", the submarine seen " .. tostring(fo.seen))
            cb('TestScriptBit', { id = fac, bit = 'RULEUTC_IntelToggle', on = false })
            WaitSeconds(1)
        else
            check("one charge for two places", fo.charges, 1)
            check("the price is being drawn", (fo.work or 0) > 0 and (fo.work or 0) < 1, true)
            check("not paid yet: no area", fo.area, false)
            cb('TestRich', { army = 1 })
            local t
            fo, t = poll(18, optics, function(f) return f.area and f.vision end)
            note(string.format("paid: the area on %.1f s after the energy came", t))
            check("paid, the area is at the second place", fo.area and dist({ x = fo.ax, z = fo.az }, w) < 2, true)
            WaitSeconds(1)
            fo = optics()
            check("still one charge", fo.charges, 1)
            check("the area sees under water", fo.water, true)
            check("the submarine under the area is seen", fo.seen, true)
            note(string.format("the area's upkeep %.0f energy a second", fo.cE or -1))
            check("the area's upkeep runs", (fo.cE or 0) > 0, true)
            -- the intel switch
            cb('TestScriptBit', { id = fac, bit = 'RULEUTC_IntelToggle', on = true })
            WaitSeconds(1.5)
            fo = optics()
            check("switched off: the area sees nothing", fo.vision == false and fo.water == false, true)
            check("switched off: no upkeep", (fo.cE or 0) < 1, true)
            if not seen0 then check("switched off: the submarine is not seen", fo.seen, false) end
            cb('TestScriptBit', { id = fac, bit = 'RULEUTC_IntelToggle', on = false })
            fo, t = poll(15, optics, function(f) return f.vision end)
            note(string.format("switched on: the area back after %.1f s", t))
            check("switched on: the area is back at its place, under water too",
                fo.vision and fo.water and dist({ x = fo.ax, z = fo.az }, w) < 2, true)
            check("switched on: no new charge", fo.charges, 1)
        end
        cb('TestKillUnit', { id = fac })
        WaitSeconds(1.5)
        fo = optics()
        check("the facility is gone", fo.exists, false)
        if not seen0 then check("the facility gone: the submarine is not seen", fo.seen, false) end
    end

    -- 5. launch orders on a unit (the engine's): each launch queued on a unit is aimed at where the unit is at that
    -- launch, and one on a standing unit hits it; a launch at the ground flies at the ground point. (Whether the shell
    -- homes on the unit, so that it catches one that walks on while it flies, is noted, not checked: in this engine the
    -- shell gets the point, and the 3841 behaviour needs it to get the unit, or F-sim-359's flight.)
    local L = { x = p.x - 8, z = p.z - 8 }
    local M0 = { x = p.x + dir.d.x * 60, z = p.z + dir.d.z * 60 }
    -- (the launcher stands in army 3, the computer opponent, and the Megalith in army 1, the human seat: a computer
    -- opponent's army keeps its own path searches queued, so a unit added to it can wait many seconds before its first
    -- step, while a unit of the human seat walks at once; and the launcher's army is the Megalith's enemy, so its hits
    -- count)
    local launcher = make(3, 'ueb2108', L.x, L.z, { hold = false })
    local meg = make(1, 'url0402', M0.x, M0.z)
    -- its hit box, read from its blueprint (the engine's box is SizeX by SizeY by SizeZ around the unit): a launch is
    -- aimed well when the aim is within the box's own size of the unit, which turns as it walks, so the box's diagonal
    -- on the ground is the limit (two aims that are each inside it differ in their travel by no more than that)
    local mbp = __blueprints['url0402'] or {}
    local boxD = math.sqrt((mbp.SizeX or 0) * (mbp.SizeX or 0) + (mbp.SizeZ or 0) * (mbp.SizeZ or 0))
    note(string.format("the Megalith's hit box: %s by %s by %s, ground diagonal %.2f", tostring(mbp.SizeX), tostring(mbp.SizeY), tostring(mbp.SizeZ), boxD))
    check("the Megalith's blueprint gives its hit box", boxD > 0, true)
    if launcher and meg then
        WaitSeconds(1)
        -- its walk: 40 away, 45 or more from the launcher (its least range is 25)
        local M1 = nil
        for k = 0, 7 do
            local a = k * math.pi / 4
            local q = { x = M0.x + 40 * math.cos(a), z = M0.z + 40 * math.sin(a) }
            if not M1 and dist(q, L) >= 45 then M1 = q end
        end
        local mid = { x = (M0.x + M1.x) / 2, z = (M0.z + M1.z) / 2 }
        make(1, 'uel0101', mid.x + (M1.z - M0.z) * 0.3, mid.z - (M1.x - M0.x) * 0.3, { immobile = true })
        cb('TestWatchDamage', { id = meg })
        cb('TestWatchLaunch', { id = launcher, label = 'CruiseMissile', follow = meg })
        cb('TestGiveAmmo', { id = launcher, n = 5 })
        WaitSeconds(0.5)
        cb('TestMove', { id = meg, x = M1.x, z = M1.z })
        WaitSeconds(1)
        for i = 1, 3 do cb('TestLaunch', { id = launcher, target = meg }) end
        local function ours(f)
            local list = {}
            for _, h in f.hits or {} do
                if h.by == launcher then table.insert(list, h) end
            end
            return list
        end
        -- (looked at every 2 s: up to `limit` s of game time, or `limit` looks)
        local function watch(limit, done)
            local start, fm, fl, n = nil, nil, nil, 0
            while true do
                n = n + 1
                fm = facts(meg, { extra = true })
                fl = facts(launcher, { extra = true, ammo = true })
                start = start or fm.tick or 0
                note(string.format("beat %s: the Megalith at %.1f, %.1f, %d hits; the launcher: %s missiles, queue %s, %d launched",
                    tostring(fm.tick), fm.x or -1, fm.z or -1, table.getn(ours(fm)), tostring(fl.ammo), tostring(fl.queue),
                    table.getn(fl.launches or {})))
                if done(fm, fl) or (fm.tick or 0) - start > limit * 10 or n > limit or not fm.exists then break end
                WaitSeconds(2)
            end
            return fm, fl
        end
        local function launched(f) return table.getn(f.launches or {}) end
        local fm, fl = watch(90, function(f, l) return launched(l) >= 3 end)
        fm, fl = watch(16, function() return false end)   -- (the last one's flight)
        local list = fl.launches or {}
        check("three launches on the walking Megalith", launched(fl), 3)
        local onIt, aimed = 0, 0
        for i = 1, math.min(3, table.getn(list)) do
            local r = list[i]
            note(string.format("launch %d at beat %d: homes on %s, aimed at %.1f, %.1f, the Megalith then at %.1f, %.1f", i,
                r.tick, tostring(r.at), r.x or -1, r.z or -1, r.fx or -1, r.fz or -1))
            if r.at == meg then onIt = onIt + 1 end
            if r.fx and dist(r, { x = r.fx, z = r.fz }) <= boxD then aimed = aimed + 1 end
        end
        note(onIt .. " of 3 shells home on the Megalith")
        check("each launch lands inside the Megalith's hit box where it is at that launch", aimed, 3)
        if table.getn(list) >= 3 and list[1].fx and list[3].fx then
            local walked = dist({ x = list[1].fx, z = list[1].fz }, { x = list[3].fx, z = list[3].fz })
            local aims = dist(list[1], list[3])
            note(string.format("between the first and third launch it walked %.1f, the aim moved %.1f; %d of 3 hit it",
                walked, aims, table.getn(ours(fm))))
            check("it walked between the launches (the test's own premise)", walked > 3, true)
            check("the aim moved with it", math.abs(aims - walked) <= boxD, true)
        end
        -- one more on it standing: that one hits
        cb('TestStop', { id = meg })
        WaitSeconds(2)
        local hitsBefore = table.getn(ours(facts(meg, { extra = true })))
        -- (each shell flies with the launcher's own scatter, so one launch can pass beside it: up to three are fired)
        local standing = 0
        repeat
            standing = standing + 1
            cb('TestGiveAmmo', { id = launcher, n = 1 })
            cb('TestLaunch', { id = launcher, target = meg })
            fm, fl = watch(60, function(f, l) return table.getn(ours(f)) > hitsBefore end)
        until table.getn(ours(fm)) > hitsBefore or standing >= 3
        note(standing .. " launch(es) on the standing Megalith")
        check("a launch on the standing Megalith hits it", table.getn(ours(fm)) > hitsBefore, true)
        -- a launch at the ground where it is, then it walks back
        fm = facts(meg, { extra = true })
        local G = { x = fm.x, z = fm.z }
        local n0 = launched(fl)
        hitsBefore = table.getn(ours(fm))
        cb('TestLaunch', { id = launcher, x = G.x, z = G.z })
        cb('TestMove', { id = meg, x = M0.x, z = M0.z })
        fm, fl = watch(60, function(f, l) return launched(l) > n0 end)
        local r = (fl.launches or {})[n0 + 1] or {}
        note(string.format("the ground launch: flies at %s, aimed at %.1f, %.1f (the point %.1f, %.1f)", tostring(r.at),
            r.x or -1, r.z or -1, G.x, G.z))
        check("the launch at the ground flies at the ground point", r.at == false and dist(r, G) < 1, true)
        fm = watch(20, function() return false end)
        note(string.format("the Megalith walked %.1f from the ground point", dist(G, fm)))
        check("the Megalith that walked off is not hit by the ground launch", table.getn(ours(fm)), hitsBefore)
    else
        check("a launcher and a Megalith made", false, true)
    end

    LOG("TEST done: " .. failed .. " failed")
end)
