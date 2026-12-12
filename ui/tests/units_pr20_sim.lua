-- [units] (2026-12-12, PR-20) test only: a copy of work/units/tools/test_sim_units.lua (the sim side of ui/tests/units_pr20.lua; parts all, scathis, audit, flak)

-- (TEST ONLY: builder units' runner work/units/tools/run_test_units.ps1 -SimTests <this file> adds this to a scratch
-- copy of the fixes; no build has it. Cheats only.) PR-20 "the Scathis does not shoot": a Scathis (url0401) of army 1
-- with plenty of energy, its targets 250 away (beyond its minimum range) seen by an omni sensor. Scenarios: targets in
-- range left to it (no order), an attack order on a unit, an attack order on the ground, an attack-move. Each counts the
-- shells it made and the hits taken, logs the weapon's state every 2 s, and ends with "TEST done: <n> failed".
do
    local failed = 0
    local function Check(ok, what)
        if ok then LOG('TEST ok   ' .. what) else failed = failed + 1 LOG('TEST FAIL ' .. what) end
    end
    local function Note(what) LOG('TEST note: ' .. what) end
    local function Reforged() return rawget(_G, '__reforged_rules') == true end
    local function Tick() return GetGameTick() end
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
    local StateNames = { 'IdleState', 'WeaponUnpackingState', 'RackSalvoChargeState', 'RackSalvoFireReadyState',
        'RackSalvoFiringState', 'RackSalvoReloadState', 'WeaponPackingState', 'DeadState' }
    local function StateOf(w)
        local mt = w and getmetatable(w)
        if not mt then return '?' end
        for _, n in StateNames do
            if w[n] and mt == w[n] then return n end
        end
        return (rawget(mt, '__state') and tostring(rawget(mt, '__state'))) or '?'
    end

    -- a place on army 1's side: 'along' toward the map's middle, 'across' beside it
    local function Site(along, across)
        local x0, z0 = ArmyBrains[1]:GetArmyStartPos()
        local sx, sz = ScenarioInfo.size[1] / 2, ScenarioInfo.size[2] / 2
        local dx, dz = sx - x0, sz - z0
        local n = math.sqrt(dx * dx + dz * dz)
        if n < 1 then dx, dz, n = 1, 0, 1 end
        dx, dz = dx / n, dz / n
        return x0 + along * dx - across * dz, z0 + along * dz + across * dx
    end
    local function Pt(x, z) return { x, GetTerrainHeight(x, z), z } end
    local function Spawn(bp, army, x, z)
        return CreateUnitHPR(bp, army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function Sturdy(u)
        u:SetMaxHealth(1000000)
        u:SetHealth(u, 1000000)
        for i = 1, u:GetWeaponCount() do u:GetWeapon(i):SetWeaponEnabled(false) end
        u.TestHits = 0
        u.OnDamage = function(self, instigator, amount, vector, dtype)
            if instigator and not instigator:BeenDestroyed() and instigator.GetUnitId and instigator:GetUnitId() == 'url0401' then
                self.TestHits = self.TestHits + 1
            end
            return getmetatable(self).OnDamage(self, instigator, amount, vector, dtype)
        end
        return u
    end

    local made = {}  -- every unit a scenario made, removed after it
    local function Keep(u) table.insert(made, u) return u end
    local function Clear()
        for _, u in made do if Alive(u) then u:Destroy() end end
        made = {}
        WaitTicks(5)
    end

    -- a Scathis of army 1, its shells counted (sc.TestShells) and its weapon watched
    local function Scathis(x, z)
        local sc = Keep(Spawn('url0401', 1, x, z))
        sc.TestShells = 0
        sc.TestErrors = 0
        local w = sc:GetWeaponByLabel('Gun01') or sc:GetWeapon(1)
        local Make = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            sc.TestShells = sc.TestShells + 1
            if sc.TestShells == 1 then Note('first shell at tick ' .. Tick() .. ', muzzle ' .. tostring(muzzle)) end
            return Make(self, muzzle)
        end
        local bp = w:GetBlueprint()
        Note('Scathis weapon: label ' .. tostring(bp.Label) .. ', min ' .. tostring(bp.MinRadius) .. ', max ' ..
            tostring(bp.MaxRadius) .. ', rate ' .. tostring(bp.RateOfFire) .. ', salvo ' .. tostring(bp.MuzzleSalvoSize) ..
            ', energy ' .. tostring(bp.EnergyRequired) .. ' at ' .. tostring(bp.EnergyDrainPerSecond) .. '/s, pitch range ' ..
            tostring(bp.TurretPitchRange) .. ', weapons ' .. sc:GetWeaponCount())
        return sc, w
    end
    local function Watch(sc, w, seconds, tag)
        for i = 1, seconds * 10 do
            WaitTicks(1)
            if not Alive(sc) then Note(tag .. ': the Scathis died') return end
            if math.mod(i, 50) == 0 then
                local t = w:GetCurrentTarget()
                local tp = w:GetCurrentTargetPos()
                local p = sc:GetPosition()
                if t then
                    local src = t
                    if IsBlip(t) then src = t:GetSource() end
                    sc.TestAim = (src and src.GetUnitId and (src:GetUnitId() .. ' of army ' .. src:GetArmy())) or tostring(src)
                    sc.TestAimArmy = src and src.GetArmy and src:GetArmy()
                end
                local d = tp and math.sqrt((tp[1] - p[1]) * (tp[1] - p[1]) + (tp[3] - p[3]) * (tp[3] - p[3]))
                Note(string.format('%s t+%ds: state %s, has target %s, target %s, dist %s, econ drain %s, energy stored %d, shells %d, unpacked %s, moving %s, cmd %d',
                    tag, i / 10, StateOf(w), tostring(w:WeaponHasTarget()), tostring(t ~= nil), d and string.format('%.0f', d) or '-',
                    tostring(w.EconDrain ~= nil), ArmyBrains[1]:GetEconomyStored('ENERGY'), sc.TestShells,
                    tostring(w.WeaponIsUnpacked or w.unit.WeaponUnpacked), tostring(sc:IsUnitState('Moving')),
                    table.getn(sc:GetCommandQueue() or {})))
            end
        end
    end

    local function Power()
        for i = 1, 8 do Keep(Spawn('urb1301', 1, Site(-60 - 20 * math.mod(i, 2), -80 + 20 * i))) end
        for i = 1, 4 do Keep(Spawn('urb1105', 1, Site(-100, -40 + 20 * i))) end
    end

    local function Targets(along)
        local list = {}
        for i = -1, 1 do table.insert(list, Keep(Sturdy(Spawn('ueb2101', 3, Site(along, i * 15))))) end
        return list
    end
    local function Hits(list)
        local n = 0
        for _, u in list do if Alive(u) then n = n + u.TestHits end end
        return n
    end

    -- the four scenarios
    local function Scenario(kind)
        Power()
        Keep(Spawn('urb3104', 1, Site(-30, 30)))  -- an omni sensor beside it: the targets on radar
        local sc, w = Scathis(Site(0, 0))
        WaitTicks(20)
        Check(w.initialaim ~= nil and w.PitchRotators ~= nil, 'PR-20 ' .. kind .. ': the Scathis weapon finished its setup (the OnCreate of its script ran to the end; state ' .. StateOf(w) .. ')')
        local list, along = {}, 250
        if kind ~= 'ground' then list = Targets(along) end
        if kind == 'attack' then
            IssueAttack({ sc }, list[2])
        elseif kind == 'ground' then
            IssueAttack({ sc }, Pt(Site(along, 0)))
        elseif kind == 'attackmove' then
            IssueAggressiveMove({ sc }, Pt(Site(60, 0)))
        end
        Watch(sc, w, 90, kind)
        local shells, hits = sc.TestShells, Hits(list)
        Note(kind .. ': ' .. shells .. ' shells, ' .. hits .. ' hits on the targets from the Scathis')
        Check(shells > 0, 'PR-20 ' .. kind .. ': the Scathis fires (' .. shells .. ' shells in 90 s)')
        if kind == 'idle' then
            Note('idle: what it chose: ' .. tostring(sc.TestAim))
        elseif kind == 'attackmove' and hits == 0 then
            Check(sc.TestAimArmy and IsEnemy(1, sc.TestAimArmy), 'PR-20 attackmove: it fired at another enemy (' .. tostring(sc.TestAim) .. ')')
        elseif kind ~= 'ground' then Check(hits > 0, 'PR-20 ' .. kind .. ': its shells hit the targets 250 away (' .. hits .. ' hits)') end
        Clear()
    end

    -- every unit blueprint's weapons against the original DefaultProjectileWeapon.OnCreate's abort checks (no
    -- RackBones / MuzzleSalvoSize / MuzzleSalvoDelay; the muzzles' salvo longer than the reload; a rack recoil with a
    -- muzzle salvo delay): one note per weapon that would abort (whatever its class: compare the two modes' lists)
    local function Audit()
        local n, bad = 0, 0
        local ids = {}
        for id, bp in __blueprints do
            if type(id) == 'string' and bp.Weapon and bp.BlueprintId == id and not string.find(id, '/') then table.insert(ids, id) end
        end
        table.sort(ids)
        for _, id in ids do
            local bp = __blueprints[id]
            for i, wb in bp.Weapon do
                n = n + 1
                local why
                if wb.WeaponCategory == 'Death' or wb.Label == 'DeathWeapon' or wb.Label == 'DeathImpact' then
                    why = nil
                elseif not wb.RackBones then why = 'no RackBones'
                elseif not wb.MuzzleSalvoSize then why = 'no MuzzleSalvoSize'
                elseif not wb.MuzzleSalvoDelay then why = 'no MuzzleSalvoDelay'
                else
                    local m, racks = 0, 0
                    for _, rv in wb.RackBones do m = m + table.getn(rv.MuzzleBones or {}) racks = racks + 1 end
                    if racks > 0 then m = m / racks end
                    local rof = wb.RateOfFire or 1
                    if rof > 0 and (m - 1) * wb.MuzzleSalvoDelay > 1 / rof then
                        why = 'muzzle salvo ' .. ((m - 1) * wb.MuzzleSalvoDelay) .. ' s > reload ' .. (1 / rof)
                    elseif wb.RackRecoilDistance ~= 0 and wb.MuzzleSalvoDelay ~= 0 then
                        why = 'RackRecoilDistance ' .. tostring(wb.RackRecoilDistance) .. ' with MuzzleSalvoDelay ' .. wb.MuzzleSalvoDelay
                    end
                end
                if why then
                    bad = bad + 1
                    Note('AUDIT ' .. id .. ' weapon ' .. i .. ' ' .. tostring(wb.Label) .. ': ' .. why)
                end
            end
        end
        Note('AUDIT ' .. n .. ' weapons, ' .. bad .. ' would abort their setup')
        if Reforged() then
            local sc = __blueprints['url0401']
            local w = sc and sc.Weapon and sc.Weapon[1]
            Check(w and not ((w.RackRecoilDistance or 0) ~= 0 and (w.MuzzleSalvoDelay or 0) ~= 0),
                'PR-20 the Scathis weapon passes the original setup check (RackRecoilDistance ' .. tostring(w and w.RackRecoilDistance) ..
                ', MuzzleSalvoDelay ' .. tostring(w and w.MuzzleSalvoDelay) .. ')')
        end
    end

    -- the UEF flak tank (rel0311, a new unit of ours, Reforged only; its AAGun is the Sky Boxer's, whose rack recoil met
    -- the table's muzzle delay 0.1): set up, it shoots at an enemy air transport flying to and fro 25 away
    local function Flak()
        if not __blueprints['rel0311'] then
            Note('flak: no rel0311 in this game (a new unit of the Reforged rules)')
            if Reforged() then Check(false, 'PR-20 flak: rel0311 exists in a Reforged game') end
            return
        end
        local u = Keep(Spawn('rel0311', 1, Site(0, 0)))
        local w = u:GetWeapon(1)
        for i = 1, u:GetWeaponCount() do
            local wi = u:GetWeapon(i)
            if wi:GetBlueprint().RangeCategory == 'UWRC_AntiAir' or wi:GetBlueprint().Label == 'AAGun' then w = wi end
        end
        local shells = 0
        local Make = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            shells = shells + 1
            return Make(self, muzzle)
        end
        WaitTicks(5)
        local st = StateOf(w)
        Check(st ~= '?', 'PR-20 flak: the flak tank weapon ' .. tostring(w:GetBlueprint().Label) .. ' finished its setup (state ' .. st .. ')')
        Keep(Spawn('urb3104', 1, Site(-30, 30)))  -- (the omni sensor: the transport seen)
        local t = Keep(Sturdy(Spawn('uea0107', 3, Site(20, -20))))
        local flying = true
        ForkThread(function()
            local side = 1
            while flying and Alive(t) do
                IssueClearCommands({ t })
                IssueMove({ t }, Pt(Site(20, 20 * side)))
                side = -side
                WaitTicks(60)
            end
        end)
        WaitTicks(300)
        flying = false
        Note('flak: ' .. shells .. ' shells in 30 s, ' .. t.TestHits .. ' hits from a Scathis (none expected)')
        Check(shells > 0, 'PR-20 flak: the flak tank fires at an enemy air transport (' .. shells .. ' shells in 30 s)')
        Clear()
    end

    local Parts = {
        audit = { Audit },
        flak = { Flak },
        scathis = { function() Scenario('idle') end, function() Scenario('attack') end,
                    function() Scenario('ground') end, function() Scenario('attackmove') end },
        all = { Audit, function() Scenario('idle') end, function() Scenario('attack') end,
                function() Scenario('ground') end, function() Scenario('attackmove') end, Flak },
        idle = { function() Scenario('idle') end },
        ground = { function() Scenario('ground') end },
    }

    local DoCallbackBeforeUnitsTests = DoCallback
    function DoCallback(name, data, units)
        if name == 'TestUnits' and CheatsEnabled() then
            local list = Parts[data.part or '']
            ForkThread(function()
                Note('units tests, part ' .. tostring(data.part) .. ', ' .. (Reforged() and 'Reforged' or 'Vanilla') ..
                    ' game, tick ' .. Tick())
                if not list then
                    Check(false, 'no part ' .. tostring(data.part))
                else
                    for i, fn in list do
                        local done = false
                        local th = ForkThread(function() fn() done = true end)
                        local waited = 0
                        while not done and waited < 1500 do WaitTicks(1) waited = waited + 1 end
                        if not done then
                            Check(false, 'scenario ' .. i .. ' of part ' .. tostring(data.part) .. ' did not finish (an error, see the log)')
                            KillThread(th)
                            Clear()
                        end
                    end
                end
                LOG('TEST done: ' .. failed .. ' failed')
            end)
            return
        end
        return DoCallbackBeforeUnitsTests(name, data, units)
    end
end
