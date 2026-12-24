-- fix-tml (TODO 34, 2026-12-22): the sim side of the tactical missile launcher test. TEST ONLY (needs cheats): appended to the
-- scratch SimCallbacks.lua after ui/tests/fixes_kit_sim.lua and driven by ui/tests/fixes_run.lua, like the other fixes_*_sim.lua files:
--   run_test.ps1 -Test <...>\fixes_run.lua -SimTest fixes_kit_sim.lua,fixtml_sim.lua -StopAtDone [-Options ReforgedMode=vanilla]
-- Each scenario is a launcher of its own (UEF ueb2108, Aeon uab2108, Cybran urb2108, Seraphim xsb2108; the scenarios of one faction run
-- side by side in separate threads); it logs one "TML" line and checks that every launch order given was carried out and the queue ended
-- empty. The economy is kept full. Scenarios: A one or one missile, B several queued, C more orders than missiles, D on a unit and on
-- a building, E a target that dies, F a second order (queued, or replacing the first) 0 to 12 s after the first, G Hold Fire, H auto
-- build, I a moving target, an air target, out of range, inside the minimum range, J three rounds, K the unit stunned, L twelve
-- queued, M stop then a new order, N click spam; with SWEEP (a line `local SWEEP = true`): S1 and S2 the replacing and the queued second
-- order every 0.2 s from 0 to 15 s, S3 a 3 s stun every 0.5 s from 0 to 12 s. The Reforged answers are the wanted ones; a Vanilla run shows
-- the original's (it hangs on a replaced order during the repack, and under a stun).
FixTests['tml'] = function(T)
    local FACTIONS = {ueb2108 = 'UEF', uab2108 = 'Aeon', urb2108 = 'Cybran', xsb2108 = 'Seraphim'}
    local ONLY = nil --@ONLY@
    if ONLY then FACTIONS = {[ONLY] = FACTIONS[ONLY]} end
    local FILTER = nil --@FILTER@
    local size = ScenarioInfo.size or {512, 512}
    local cx, cz = size[1] / 2, size[2] / 2
    local O = T.origin
    local dx, dz = cx - O[1], cz - O[3]
    local len = math.sqrt(dx * dx + dz * dz)
    dx, dz = dx / len, dz / len
    local reforged = T.reforged
    local function secs(s) return s * 10 end
    -- a ground point d from the origin along the map's middle, side units off to the side
    local function pt(u, d, side)
        local p = u:GetPosition()
        if d >= 50 then d = d + 100 end  -- (the launchers stand 30 to 190 behind the commander: targets far in front of him)
        local x, z = p[1] + dx * d - dz * (side or 0), p[3] + dz * d + dx * (side or 0)
        return {x, GetTerrainHeight(x, z), z}
    end
    -- economy for missiles to build
    ArmyBrains[T.army]:GiveResource('MASS', 20000)
    ArmyBrains[T.army]:GiveResource('ENERGY', 200000)

    local SWEEP = nil --@SWEEP@
    local running = 0
    -- the economy is kept full so no scenario starves another's missile build
    ForkThread(function()
        while true do
            ArmyBrains[T.army]:GiveResource('MASS', 3000)
            ArmyBrains[T.army]:GiveResource('ENERGY', 30000)
            WaitTicks(10)
        end
    end)
    local slot = 0
    local function launcherAt(bp)
        slot = slot + 1
        local col = math.mod(slot - 1, 40)
        local row = math.floor((slot - 1) / 40)
        -- behind the commander, away from the map's middle
        local x = O[1] - dx * (30 + row * 7) - dz * (col - 20) * 7
        local z = O[3] - dz * (30 + row * 7) + dx * (col - 20) * 7
        local u = CreateUnitHPR(bp, T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        u.Tml = {launched = 0, times = {}}
        for i = 1, u:GetWeaponCount() do
            local w = u:GetWeapon(i)
            local own = w.CreateProjectileAtMuzzle
            w.CreateProjectileAtMuzzle = function(self, muzzle)
                u.Tml.launched = u.Tml.launched + 1
                table.insert(u.Tml.times, GetGameTick())
                return own(self, muzzle)
            end
        end
        return u
    end
    local function qlen(u) return table.getn(u:GetCommandQueue() or {}) end
    -- wait for the queue to empty and the unit to stop being busy for 3 s, at most `limit` seconds
    local function settle(u, limit)
        local quiet = 0
        for i = 1, limit * 10 do
            if T.gone(u) then return 'dead' end
            if qlen(u) == 0 and not u:IsUnitState('Busy') then
                quiet = quiet + 1
                if quiet >= 30 then return 'ok' end
            else
                quiet = 0
            end
            WaitTicks(1)
        end
        return 'STUCK'
    end
    local results = {}
    -- run(name, bp, ammo, expected launches, limit seconds, body(u, ctx))
    local function run(name, bp, ammo, expected, limit, body, par)
        if FILTER and string.find(name, FILTER) == nil then return end
        running = running + 1
        ForkThread(function()
            local u = launcherAt(bp)
            local max = u:GetBlueprint().Weapon[1].MaxProjectileStorage
            if ammo == 'full' then ammo = max end
            if ammo > 0 then u:GiveTacticalSiloAmmo(ammo) end
            WaitTicks(2)
            local ctx = {t0 = GetGameTick(), objs = {}}
            local ammo0 = u:GetTacticalSiloAmmoCount()
            local fs0 = u:GetFireState()
            if FILTER then
                ForkThread(function()
                    while not T.gone(u) and not ctx.done do
                        LOG(string.format('TML trace %s %s +%d s ammo %d progress %.2f silobuilding %s busy %s queue %d fs %d launched %d econ M %.0f E %.0f', name, bp, (GetGameTick() - ctx.t0) / 10,
                            u:GetTacticalSiloAmmoCount(), u:GetWorkProgress() or -1, tostring(u:IsUnitState('SiloBuildingAmmo')), tostring(u:IsUnitState('Busy')), qlen(u), u:GetFireState(), u.Tml.launched,
                            ArmyBrains[T.army]:GetEconomyStored('MASS'), ArmyBrains[T.army]:GetEconomyStored('ENERGY')))
                        WaitTicks(100)
                    end
                end)
            end
            body(u, ctx, par)
            local how = settle(u, limit)
            local q = T.gone(u) and -1 or qlen(u)
            local head = ''
            if q > 0 then
                local c = u:GetCommandQueue()[1]
                head = ' head=' .. tostring(c.commandType)
            end
            local launched = u.Tml.launched
            local last = u.Tml.times[launched] or 0
            LOG(string.format('TML %-22s %s %s ammo %s->%s fs %s->%s launched %d/%s queue %d%s busy %s %s after %d s (last launch +%d s)',
                name, bp, FACTIONS[bp] or '?', tostring(ammo0), tostring(T.gone(u) and 'x' or u:GetTacticalSiloAmmoCount()),
                tostring(fs0), tostring(T.gone(u) and 'x' or u:GetFireState()), launched, tostring(expected), q, head,
                tostring(not T.gone(u) and u:IsUnitState('Busy')), how, (GetGameTick() - ctx.t0) / 10, last > 0 and (last - ctx.t0) / 10 or -1))
            if expected then T.check(name .. ' ' .. bp .. ': launches', launched, expected) end
            if how ~= 'ok' then T.check(name .. ' ' .. bp .. ': settles', how, 'ok') end
            ctx.done = true
            for _, o in ctx.objs do if not T.gone(o) then o:Destroy() end end
            if not T.gone(u) then u:Destroy() end
            running = running - 1
        end)
    end
    local function foe(u, bp, d, side)
        local p = pt(u, d, side)
        return CreateUnitHPR(bp, T.enemy, p[1], p[2], p[3], 0, 0, 0)
    end

    T.note(string.format('TML test: reforged %s, map size %dx%d, origin %.0f %.0f, dir %.2f %.2f', tostring(reforged), size[1], size[2], O[1], O[3], dx, dz))
    for bp, fac in FACTIONS do
        -- a default unit's fire state
        run('A1 full, 1 ground', bp, 'full', 1, 90, function(u)
            IssueTactical({u}, pt(u, 120, 0))
        end)
        run('A2 one missile, 1 ground', bp, 1, 1, 90, function(u)
            IssueTactical({u}, pt(u, 120, 3))
        end)
        run('B1 full, 3 queued', bp, 'full', 3, 240, function(u)
            IssueTactical({u}, pt(u, 110, -6))
            IssueTactical({u}, pt(u, 120, 0))
            IssueTactical({u}, pt(u, 130, 6))
        end)
        run('B2 full, 3 same place', bp, 'full', 3, 240, function(u)
            for i = 1, 3 do IssueTactical({u}, pt(u, 120, 9)) end
        end)
        run('B3 full, 6 queued', bp, 'full', 6, 400, function(u)
            for i = 1, 6 do IssueTactical({u}, pt(u, 100 + i * 5, -9)) end
        end)
        run('C1 two missiles, 3 orders', bp, 2, 3, 600, function(u)
            for i = 1, 3 do IssueTactical({u}, pt(u, 100 + i * 5, 12)) end
        end)
        run('D1 full, on a unit', bp, 'full', 1, 90, function(u, ctx)
            local t = foe(u, 'uel0201', 120, 15)
            table.insert(ctx.objs, t)
            IssueTactical({u}, t)
        end)
        run('D2 full, 2 on a unit', bp, 'full', 2, 150, function(u, ctx)
            local t = foe(u, 'uel0201', 120, 18)
            table.insert(ctx.objs, t)
            IssueTactical({u}, t)
            IssueTactical({u}, t)
        end)
        run('D3 full, on a building', bp, 'full', 1, 90, function(u, ctx)
            local t = foe(u, 'ueb1101', 120, 21)
            table.insert(ctx.objs, t)
            IssueTactical({u}, t)
        end)
        run('E1 target dies, then ground', bp, 'full', nil, 150, function(u, ctx)
            local t = foe(u, 'uel0201', 120, -15)
            table.insert(ctx.objs, t)
            IssueTactical({u}, t)
            WaitTicks(secs(1))
            t:Destroy()
            WaitTicks(secs(2))
            IssueTactical({u}, pt(u, 120, -18))
        end)
        run('E2 target dies at once', bp, 'full', nil, 150, function(u, ctx)
            local t = foe(u, 'uel0201', 120, -21)
            table.insert(ctx.objs, t)
            IssueTactical({u}, t)
            t:Destroy()
            WaitTicks(secs(2))
            IssueTactical({u}, pt(u, 120, -24))
        end)
        for _, d in {0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12} do
            run('F1 2nd order +' .. d .. ' s', bp, 'full', 2, 200, function(u, ctx, d)
                IssueTactical({u}, pt(u, 115, -27))
                WaitTicks(secs(d))
                IssueTactical({u}, pt(u, 125, -27))
            end, d)
            run('F2 replace +' .. d .. ' s', bp, 'full', nil, 200, function(u, ctx, d)
                IssueTactical({u}, pt(u, 115, 27))
                WaitTicks(secs(d))
                IssueClearCommands({u})
                IssueTactical({u}, pt(u, 125, 27))
            end, d)
        end
        if SWEEP then
            for k = 0, 150, 2 do
                run('S1 replace +' .. (k / 10) .. ' s', bp, 'full', nil, 120, function(u, ctx, k)
                    IssueTactical({u}, pt(u, 115, 63))
                    WaitTicks(k)
                    IssueClearCommands({u})
                    IssueTactical({u}, pt(u, 125, 63))
                end, k)
                run('S2 append +' .. (k / 10) .. ' s', bp, 'full', 2, 120, function(u, ctx, k)
                    IssueTactical({u}, pt(u, 115, 66))
                    WaitTicks(k)
                    IssueTactical({u}, pt(u, 125, 66))
                end, k)
            end
        end
        if SWEEP then
            for k = 0, 120, 5 do
                run('S3 stun 3 s at +' .. (k / 10) .. ' s', bp, 'full', 2, 150, function(u, ctx, k)
                    IssueTactical({u}, pt(u, 115, 72))
                    IssueTactical({u}, pt(u, 125, 72))
                    WaitTicks(k)
                    u:SetStunned(3)
                end, k)
            end
        end
        for _, gap in {3, 7, 10, 15, 25, 40} do
            run('N1 click spam every ' .. (gap / 10) .. ' s', bp, 'full', nil, 200, function(u, ctx, gap)
                for i = 1, math.floor(300 / gap) do
                    IssueClearCommands({u})
                    IssueTactical({u}, pt(u, 100 + i, 69))
                    WaitTicks(gap)
                end
            end, gap)
        end
        run('G1 hold fire, then off', bp, 'full', 1, 120, function(u)
            u:SetFireState(1)
            IssueTactical({u}, pt(u, 120, 30))
            WaitTicks(secs(25))
            LOG('TML G1 ' .. u:GetBlueprint().BlueprintId .. ' while held: launched ' .. u.Tml.launched .. ' queue ' .. qlen(u) .. ' busy ' .. tostring(u:IsUnitState('Busy')))
            T.check('G1 ' .. u:GetBlueprint().BlueprintId .. ': nothing leaves while held (Reforged)', reforged and u.Tml.launched or 0, 0)
            u:SetFireState(0)
        end)
        run('G4 hold, order, clear, release', bp, 'full', 0, 120, function(u)
            u:SetFireState(1)
            IssueTactical({u}, pt(u, 120, 60))
            WaitTicks(secs(8))
            IssueClearCommands({u})
            WaitTicks(secs(3))
            u:SetFireState(0)
            WaitTicks(secs(10))
        end)
        run('G2 hold fire on after unpack', bp, 'full', 1, 120, function(u)
            IssueTactical({u}, pt(u, 120, 33))
            WaitTicks(secs(2))
            u:SetFireState(1)
            WaitTicks(secs(15))
            u:SetFireState(2)
        end)
        run('I1 moving target', bp, 'full', 1, 120, function(u, ctx)
            local t = foe(u, 'uel0201', 100, 30)
            table.insert(ctx.objs, t)
            local p = t:GetPosition()
            IssueMove({t}, {p[1] - dx * 60, p[2], p[3] - dz * 60})
            IssueTactical({u}, t)
        end)
        run('I2 air target', bp, 'full', nil, 120, function(u, ctx)
            local t = foe(u, 'uea0101', 100, 33)
            table.insert(ctx.objs, t)
            IssueTactical({u}, t)
        end)
        run('I3 out of range then ground', bp, 'full', 1, 120, function(u, ctx)
            IssueTactical({u}, pt(u, 300, 0))
            WaitTicks(secs(3))
            IssueTactical({u}, pt(u, 120, -33))
        end)
        run('I4 inside min range then ground', bp, 'full', 1, 120, function(u, ctx)
            IssueTactical({u}, pt(u, 6, 0))
            WaitTicks(secs(3))
            IssueTactical({u}, pt(u, 120, -36))
        end)
        run('J1 three rounds', bp, 'full', 6, 400, function(u, ctx)
            IssueTactical({u}, pt(u, 110, 45)); IssueTactical({u}, pt(u, 112, 45))
            WaitTicks(secs(40))
            IssueTactical({u}, pt(u, 114, 45)); IssueTactical({u}, pt(u, 116, 45))
            WaitTicks(secs(90))
            IssueTactical({u}, pt(u, 118, 45)); IssueTactical({u}, pt(u, 120, 45))
        end)
        run('K1 stunned 3 s mid-order', bp, 'full', 1, 120, function(u, ctx)
            IssueTactical({u}, pt(u, 120, 48))
            WaitTicks(secs(2))
            u:SetStunned(3)
        end)
        run('K2 stunned 3 s at once', bp, 'full', 1, 120, function(u, ctx)
            u:SetStunned(3)
            IssueTactical({u}, pt(u, 120, 51))
        end)
        run('L1 full, 12 queued', bp, 'full', 12, 900, function(u, ctx)
            for i = 1, 12 do IssueTactical({u}, pt(u, 90 + i * 3, 54)) end
        end)
        run('M1 stop then new order', bp, 'full', nil, 200, function(u, ctx)
            IssueTactical({u}, pt(u, 120, 57))
            WaitTicks(secs(4))
            IssueClearCommands({u})
            WaitTicks(secs(2))
            IssueTactical({u}, pt(u, 125, 57))
        end)
        run('H1 auto, 2 short, 4 orders', bp, 'full', 4, 600, function(u)
            -- fire two, let auto mode refill while orders go on
            u:SetAutoMode(true)
            for i = 1, 4 do IssueTactical({u}, pt(u, 100 + i * 5, 36)) end
        end)
        run('H2 auto, full, 1 order', bp, 'full', 1, 120, function(u)
            u:SetAutoMode(true)
            WaitTicks(secs(5))
            IssueTactical({u}, pt(u, 120, 39))
        end)
        run('H3 auto, 1 ammo, orders', bp, 1, 3, 800, function(u)
            u:SetAutoMode(true)
            for i = 1, 3 do IssueTactical({u}, pt(u, 100 + i * 5, 42)) end
        end)
    end
    -- wait for every scenario to end
    for i = 1, 6000 do
        if running <= 0 then break end
        WaitTicks(10)
    end
    T.check('every scenario ended', running, 0)
end
