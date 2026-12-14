-- The sim's checks of the engine batch (builder engine, 2026-12-12; archive/faf-parity/engine-batch.md). TEST ONLY:
-- work/engine/tools/eng_tests.ps1 appends ui/tests/reforged_q3_kit_sim.lua and this file to a scratch copy of
-- data/fixes-stock/hook/lua/SimCallbacks.lua, and (Reforged) ui/tests/reforged_engine_rules.lua to its rules folder
-- (the props of the balance's REFORGEDBLOCKSBUILD get OBSTRUCTSBUILDING, as bal's rename will). The interface's side,
-- ui/tests/reforged_engine.lua, starts them and asks the cursor's placement test where Sync.EngineTest says.
do
    local function Heading(u)
        local q = u:GetOrientation()
        -- (x, y, z, w): the heading the engine's motion takes from it (sim/entities.cpp SetOrientation)
        return math.atan2(2 * (q[4] * q[2] + q[1] * q[3]), 1 - 2 * (q[2] * q[2] + q[1] * q[1]))
    end
    local function IsFn(f) return type(f) == 'function' or type(f) == 'cfunction' end
    local function HasCat(p, name)
        for _, c in p:GetBlueprint().Categories or {} do
            if c == name then return true end
        end
        return false
    end
    local function Caps0(p)
        local fp = p:GetBlueprint().Footprint
        return not (fp and fp.OccupancyCaps and fp.OccupancyCaps > 0)
    end

    -- E1: the placement test refuses a site with an OBSTRUCTSBUILDING prop on the footprint (Reforged)
    Q3Tests['engine 1 placement'] = function(T)
        local brain = ArmyBrains[T.army]
        local o = T.origin
        -- (for the interface's moho64ui_TerrainHeightAt: the sim's heights at a few places)
        local hs = {}
        for _, d in { { 0, 0 }, { 37.3, -21.7 }, { -55.5, 40.25 } } do
            local x, z = o[1] + d[1], o[3] + d[2]
            table.insert(hs, { x, z, GetTerrainHeight(x, z), GetSurfaceHeight(x, z) })
        end
        Sync.EngineHeights = hs
        local rock = nil
        for _, p in GetReclaimablesInRect(o[1] - 90, o[3] - 90, o[1] + 90, o[3] + 90) or {} do
            if IsProp(p) and not p:BeenDestroyed() and HasCat(p, 'OBSTRUCTSBUILDING') and Caps0(p) then
                local at = p:GetPosition()
                -- (a place clear of the commander and the test's other units)
                if math.abs(at[1] - o[1]) > 12 or math.abs(at[3] - o[3]) > 12 then rock = p break end
            end
        end
        if not rock then
            T.note('no prop with OBSTRUCTSBUILDING near the start' .. (T.reforged and '' or ' (Vanilla: the test rules are not loaded)'))
            if T.reforged then T.check('a prop with OBSTRUCTSBUILDING near the start', false, true) end
            return
        end
        local at = rock:GetPosition()
        local id = rock:GetBlueprint().BlueprintId
        local ok = brain:CanBuildStructureAt('ueb1101', { at[1], at[2], at[3] })
        T.note('prop ' .. tostring(id) .. ' at ' .. string.format('%.1f, %.1f', at[1], at[3]) .. ': a power generator may stand on it: ' .. tostring(ok))
        -- [wreck2] (2026-12-13, PR-42) a prop the builder can reclaim (a tree group, a small rock) no longer refuses an
        -- order's site: the build reclaims it first, below; only an unreclaimable one does
        local canReclaim = HasCat(rock, 'RECLAIMABLE')
        T.note('the prop is RECLAIMABLE: ' .. tostring(canReclaim))
        T.check('a power generator on a prop with OBSTRUCTSBUILDING: taken when reclaimable, else refused', ok, canReclaim or not T.reforged)
        -- a step aside, off the prop's shape, the same test passes where the ground allows it
        local free = nil
        for _, d in { { 14, 0 }, { -14, 0 }, { 0, 14 }, { 0, -14 } } do
            local p = { at[1] + d[1], GetTerrainHeight(at[1] + d[1], at[3] + d[2]), at[3] + d[2] }
            if brain:CanBuildStructureAt('ueb1101', p) then free = p break end
        end
        T.note('a free spot 14 away: ' .. tostring(free ~= nil))
        Sync.EngineTest = { rock = { at[1], at[2], at[3] }, free = free, reclaimable = canReclaim or not T.reforged }
        -- an engineer ordered onto it all the same (a script's order: the cursor would refuse it) clears the site by
        -- reclaim first, as the engine always did, then builds
        local e = T.spawn('uel0105', at[1] - o[1] + 6, at[3] - o[3])
        local reclaimed = false
        local was = rock.OnReclaimed
        rock.OnReclaimed = function(self, by)
            reclaimed = true
            if was then return was(self, by) end
        end
        IssueBuildMobile({ e }, { at[1], at[2], at[3] }, 'ueb1101', {})
        local started = nil
        T.waitFor(function()
            local f = not T.gone(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == 'ueb1101' then started = f end
            return started ~= nil
        end, 40)
        T.note('an engineer ordered onto it: the prop ' .. (reclaimed and 'reclaimed' or (rock:BeenDestroyed() and 'gone' or 'still there'))
            .. ', construction started ' .. tostring(started ~= nil))
        T.check('an engineer ordered onto it reclaims the prop and builds', reclaimed and started ~= nil, true)
        WaitTicks(5)
        T.clear({ e, started })
    end

    -- E2: the army's build restrictions read from a script; a refused restricted build clears the builder's queues
    Q3Tests['engine 2 restrict'] = function(T)
        local brain = ArmyBrains[T.army]
        T.check('IsBuildRestricted exists', IsFn(rawget(_G, 'IsBuildRestricted')), true)
        if not IsFn(rawget(_G, 'IsBuildRestricted')) then return end
        T.check('nothing restricted at first', IsBuildRestricted(T.army, 'uel0201'), false)
        AddBuildRestriction(T.army, categories.uel0201 + categories.ueb2101)
        T.check('a restricted unit reads as restricted', IsBuildRestricted(T.army, 'uel0201'), true)
        T.check('any case of the id', IsBuildRestricted(T.army, 'UEL0201'), true)
        T.check('another unit reads as free', IsBuildRestricted(T.army, 'uel0105'), false)
        T.check('another army reads as free', IsBuildRestricted(T.enemy, 'uel0201'), false)
        T.check('an unknown id reads as free', IsBuildRestricted(T.army, 'nosuchunit'), false)
        brain:GiveResource('Mass', 2000)
        brain:GiveResource('Energy', 20000)
        -- a factory: a restricted tank first, then an engineer; a rally order in its second queue
        local f = T.spawn('ueb0101', -30, 40)
        WaitTicks(3)
        local p = f:GetPosition()
        IssueFactoryRallyPoint({ f }, { p[1] + 10, p[2], p[3] + 10 })
        IssueBuildFactory({ f }, 'uel0201', 1)
        IssueBuildFactory({ f }, 'uel0105', 1)
        local before = table.getn(f:GetCommandQueue() or {})
        local building = nil
        T.waitFor(function() building = f:GetFocusUnit() return building ~= nil end, 3)
        local after = table.getn(f:GetCommandQueue() or {})
        T.note('factory queue: ' .. before .. ' orders before, ' .. after .. ' after; building ' .. tostring(building and building:GetUnitId()))
        if T.reforged then
            T.check('Reforged: the factory queue is cleared when the restricted build is refused', after, 0)
            T.check('Reforged: nothing is built', building == nil, true)
        else
            T.check('Vanilla: the queue goes on past the refused build (the engineer)', after >= 1 and building ~= nil and building:GetUnitId() == 'uel0105', true)
        end
        -- an engineer: a script's IssueBuildMobile of a restricted structure makes no order at all (the engine's own
        -- test at the issue, both modes), so only the move behind it is queued and stays
        local e = T.spawn('uel0105', -20, 30)
        WaitTicks(2)
        local q = e:GetPosition()
        IssueBuildMobile({ e }, { q[1] + 6, q[2], q[3] }, 'ueb2101', {})
        IssueMove({ e }, { q[1] - 8, q[2], q[3] })
        WaitTicks(4)
        local left = table.getn(e:GetCommandQueue() or {})
        T.note('engineer queue after a script build of a restricted structure and a move: ' .. left)
        T.check('a script build order of a restricted structure is not queued; the move stays', left, 1)
        RemoveBuildRestriction(T.army, categories.uel0201 + categories.ueb2101)
        T.check('lifted again', IsBuildRestricted(T.army, 'uel0201'), false)
        WaitTicks(2)
        T.clear({ f, e, f:GetFocusUnit() })
    end

    -- E3: Unit:SetRotation(degrees): the heading, 0 facing +z (a roll-off spin as the factory scripts give it)
    Q3Tests['engine 3 rotation'] = function(T)
        local u = T.spawn('uel0105', -10, 20)
        WaitTicks(1)
        T.check('Unit:SetRotation exists', IsFn(u.SetRotation), true)
        if not IsFn(u.SetRotation) then T.clear({ u }) return end
        u:SetRotation(180)
        T.near('SetRotation(180): heading pi', math.abs(Heading(u)), math.pi, 0.001)
        u:SetRotation(90)
        T.near('SetRotation(90): heading pi/2 (facing +x)', Heading(u), math.pi / 2, 0.001)
        u:SetRotation(0)
        T.near('SetRotation(0): heading 0', Heading(u), 0, 0.001)
        WaitTicks(3)
        T.near('a standing unit keeps it', Heading(u), 0, 0.01)
        T.clear({ u })
    end

    -- (no engine change) a factory guarding a factory: the script's IssueGuard drops an immobile factory as the
    -- original does; the player's order (the command stream) sets the guarded unit. Noted only.
    Q3Tests['engine 4 guard note'] = function(T)
        local a = T.spawn('ueb0101', 30, 40)
        local b = T.spawn('ueb0101', 45, 40)
        WaitTicks(2)
        IssueGuard({ b }, a)
        WaitTicks(5)
        T.note('script IssueGuard, factory on factory: queue ' .. table.getn(b:GetCommandQueue() or {}) .. ', guarded ' .. tostring(b:GetGuardedUnit() == a))
        T.clear({ a, b })
    end

    -- (for the interface's GetIdleFactories(true)) an idle Fatboy and an idle land factory of the player's
    Q3Tests['engine 5 idle'] = function(T)
        local fb = T.spawn('uel0401', -40, -40)
        local f = T.spawn('ueb0101', -60, -20)
        WaitTicks(5)
        Sync.EngineIdle = true
        WaitSeconds(4)
        T.check('the Fatboy and the factory still stand', not T.gone(fb) and not T.gone(f), true)
        T.clear({ fb, f })
    end
end

-- Engine batch 2 (builder engine, 2026-12-12): E12 the wreck rebuild exception, E14 the energy storage floor, E13
-- captors share their progress, E15 the aim point follows a unit's own box. Same kit; same runner.
do
    local function HasCat(p, name)
        for _, c in p:GetBlueprint().Categories or {} do
            if c == name then return true end
        end
        return false
    end
    local function Feed(army, ticks)
        local brain = ArmyBrains[army]
        brain:GiveStorage('ENERGY', 50000)
        ForkThread(function()
            for i = 1, ticks do
                brain:GiveResource('ENERGY', 50000)
                brain:GiveResource('MASS', 5000)
                WaitTicks(1)
            end
        end)
    end

    -- E12: a wreck (OBSTRUCTSBUILDING by the test rules, as bal's rows will give it) refuses a structure, except the
    -- one it is the wreck of, centred on it; that rebuild keeps the wreck (no reclaim) and starts
    Q3Tests['engine 6 wreck rebuild'] = function(T)
        local brain = ArmyBrains[T.army]
        local site = nil
        for _, d in { { 24, -24 }, { -24, -24 }, { 24, 24 }, { 0, -30 }, { 30, 0 }, { -30, 0 } } do
            if brain:CanBuildStructureAt('ueb0101', T.pos(d[1], d[2])) then site = d break end
        end
        T.check('a free site for a land factory', site ~= nil, true)
        if not site then return end
        -- (on a snapped site, as every structure an engineer builds stands: the footprint on whole cells)
        local fp = __blueprints['ueb0101'].Footprint or {}
        local sx, sz = fp.SizeX or 1, fp.SizeZ or 1
        local cx = math.floor(T.origin[1] + site[1] - sx / 2 + 0.5) + sx / 2
        local cz = math.floor(T.origin[3] + site[2] - sz / 2 + 0.5) + sz / 2
        local g = CreateUnitHPR('ueb0101', T.army, cx, GetTerrainHeight(cx, cz), cz, 0, 0, 0)
        WaitTicks(2)
        local at = g:GetPosition()
        at = { at[1], at[2], at[3] }
        g:Kill(nil, 'Normal', 0)
        T.waitFor(function() return g:BeenDestroyed() end, 10)
        WaitTicks(2)
        local w = nil
        for _, e in GetReclaimablesInRect(at[1] - 1, at[3] - 1, at[1] + 1, at[3] + 1) or {} do
            if IsProp(e) and not e:BeenDestroyed() and type(e.AssociatedBP) == 'string' and string.lower(e.AssociatedBP) == 'ueb0101' then
                w = e
                break
            end
        end
        T.check('the factory left a wreck', w ~= nil, true)
        if not w then return end
        local wp = w:GetPosition()
        T.note(string.format('wreck %s at %.2f, %.2f (site %.2f, %.2f), OBSTRUCTSBUILDING %s', tostring(w:GetBlueprint().BlueprintId),
            wp[1], wp[3], at[1], at[3], tostring(HasCat(w, 'OBSTRUCTSBUILDING'))))
        if T.reforged then T.check('Reforged (test rules): the wreck has OBSTRUCTSBUILDING', HasCat(w, 'OBSTRUCTSBUILDING'), true) end
        local off = { at[1] + 1, at[2], at[3] }
        local same = brain:CanBuildStructureAt('ueb0101', at)
        local aside = brain:CanBuildStructureAt('ueb0101', off)
        local other = brain:CanBuildStructureAt('ueb1101', at)
        T.note('on its own wreck ' .. tostring(same) .. ', one aside ' .. tostring(aside) .. ', another structure ' .. tostring(other))
        if T.reforged then
            T.check('Reforged: the factory may be rebuilt on its own wreck', same, true)
            -- [wreck2] (PR-42) a site where only a wreck is in the way is taken: the build reclaims the wreck first
            T.check('Reforged: one cell aside (the wreck under the footprint) is taken (reclaimed by the build first)', aside, true)
            T.check('Reforged: another structure on the wreck is taken (reclaimed by the build first)', other, true)
        else
            T.check('Vanilla: the wreck refuses nothing (as before)', same and aside and other, true)
        end
        Sync.EngineWreck = { at = at, off = off }
        WaitSeconds(3)  -- (the interface's cursor checks)
        local e = T.spawn('uel0105', site[1] + 9, site[2])
        local reclaimed = false
        local was = w.OnReclaimed
        w.OnReclaimed = function(self, by)
            reclaimed = true
            if was then return was(self, by) end
        end
        IssueBuildMobile({ e }, at, 'ueb0101', {})
        local started = nil
        T.waitFor(function()
            local f = not T.gone(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == 'ueb0101' then started = f end
            return started ~= nil
        end, 20)
        T.note('rebuild: started ' .. tostring(started ~= nil) .. ', wreck reclaimed ' .. tostring(reclaimed) .. ', wreck gone ' .. tostring(w:BeenDestroyed()))
        if T.reforged then
            T.check('Reforged: the rebuild starts on the wreck without reclaiming it', started ~= nil and not reclaimed, true)
        end
        WaitTicks(3)
        T.clear({ e, started })
        if not w:BeenDestroyed() then w:Destroy() end
    end

    -- E14: every army has at least 100 energy storage (Reforged)
    Q3Tests['engine 7 storage floor'] = function(T)
        local brain = ArmyBrains[T.army]
        local function MaxE() return brain:GetArmyStat('Economy_MaxStorage_Energy', 0).Value end
        brain:GiveStorage('ENERGY', 0)
        WaitTicks(2)
        local units = MaxE()
        brain:GiveStorage('ENERGY', -units)
        for i = 1, 4 do
            brain:GiveResource('ENERGY', 5000)
            WaitTicks(1)
        end
        local max, stored, ratio = MaxE(), brain:GetEconomyStored('ENERGY'), brain:GetEconomyStoredRatio('ENERGY')
        T.note(string.format('units\' energy storage %s; with it all taken away: max %s, stored %.1f, ratio %.3f', tostring(units), tostring(max), stored, ratio))
        if T.reforged then
            T.check('Reforged: the maximum energy storage is 100', max, 100)
            T.near('Reforged: 100 energy stored', stored, 100, 0.5)
            T.near('Reforged: the stored ratio is full', ratio, 1, 0.01)
        else
            T.check('Vanilla: no energy storage at all', max, 0)
            T.near('Vanilla: nothing stored', stored, 0, 0.01)
        end
        brain:GiveStorage('ENERGY', 0)
        WaitTicks(2)
    end

    -- E13: two engineers capture one target a second apart: in Reforged both show the highest progress and finish
    -- together; in Vanilla each keeps its own
    Q3Tests['engine 8 capture share'] = function(T)
        Feed(T.army, 300)
        local tgt = T.spawn('ueb1101', 40, -40, T.enemy)
        WaitTicks(2)
        local bt = tgt:GetBlueprint().Economy.BuildTime or 10
        local rate = bt / 12  -- (one alone: 6 s)
        local e1 = T.spawn('uel0105', 44, -40)
        local e2 = T.spawn('uel0105', 44, -36)
        e1:SetBuildRate(rate)
        e2:SetBuildRate(rate)
        WaitTicks(2)
        IssueCapture({ e1 }, tgt)
        WaitSeconds(1)
        IssueCapture({ e2 }, tgt)
        local ok = T.waitFor(function() return not T.gone(e2) and e2:GetWorkProgress() > 0 end, 5)
        WaitTicks(3)
        local p1 = not T.gone(e1) and e1:GetWorkProgress() or -1
        local p2 = not T.gone(e2) and e2:GetWorkProgress() or -1
        T.note(string.format('second engineer at work %s; progress first %.3f, second %.3f', tostring(ok), p1, p2))
        local last1, last2 = p1, p2
        local done = T.waitFor(function()
            if tgt:BeenDestroyed() then return true end
            last1 = not T.gone(e1) and e1:GetWorkProgress() or last1
            last2 = not T.gone(e2) and e2:GetWorkProgress() or last2
            return false
        end, 15)
        T.note(string.format('captured %s; last progress seen: first %.3f, second %.3f', tostring(done), last1, last2))
        T.check('the target was captured', done, true)
        if T.reforged then
            T.near('Reforged: both show the same progress', p2, p1, 0.05)
            T.near('Reforged: the second finishes with the first', last2, last1, 0.05)
        else
            T.check('Vanilla: the second keeps its own, lower progress', p2 < p1 - 0.05, true)
        end
        T.clear({ e1, e2 })
        for _, u in ArmyBrains[T.army]:GetUnitsAroundPoint(categories.ueb1101, T.pos(40, -40), 4, 'Ally') or {} do
            if not u:BeenDestroyed() then u:Destroy() end
        end
        T.clear({ tgt })
    end

    -- E15: a unit given a box of its own is aimed at that box's centre (Reforged); the blueprint's point again after
    -- RevertCollisionShape
    Q3Tests['engine 9 aim at box'] = function(T)
        local g = T.spawn('ueb1101', 20, 50, T.enemy)
        local tank = T.spawn('uel0201', 20, 40)
        WaitTicks(3)
        local w = tank:GetWeapon(1)
        local gp0 = g:GetPosition()
        local gp = { gp0[1], gp0[2], gp0[3] }  -- (a copy: the table GetPosition gives is not kept as it was)
        local bp = g:GetBlueprint()
        local cy = (bp.SizeY or 1) * 0.5 + (bp.CollisionOffsetY or 0)
        local function Aim()
            w:SetTargetEntity(g)
            local p = w:GetCurrentTargetPos()
            return p and p[2]
        end
        local y0 = Aim()
        T.note(string.format('aim y %s, the blueprint centre %.3f', tostring(y0), gp[2] + cy))
        local boneLess = y0 and math.abs(y0 - (gp[2] + cy)) < 0.01
        T.check('the generator is aimed at its blueprint centre (no target bones)', boneLess, true)
        if not boneLess then T.clear({ g, tank }) return end
        g:SetCollisionShape('Box', bp.CollisionOffsetX or 0, cy - 2, bp.CollisionOffsetZ or 0, 0.5, 0.5, 0.5)
        local y1 = Aim()
        T.note('aim y with its box 2 lower: ' .. tostring(y1))
        if T.reforged then
            T.near('Reforged: aimed at its own box\'s centre', y1, gp[2] + cy - 2, 0.01)
        else
            T.near('Vanilla: still aimed at the blueprint centre', y1, gp[2] + cy, 0.01)
        end
        g:SetCollisionShape('Sphere', 0, cy - 2, 0, 1)
        T.near('a sphere keeps the last aim point', Aim(), T.reforged and gp[2] + cy - 2 or gp[2] + cy, 0.01)
        g:RevertCollisionShape()
        T.near('after RevertCollisionShape: the blueprint centre', Aim(), gp[2] + cy, 0.01)
        T.clear({ g, tank })
    end

    -- E16: tanks whose weapon range a script changed (ChangeMaxRadius, as an enhancement or a buff does) are ordered
    -- to attack a structure on flat land. The approach's goal square is the weapon's range wide (SetWeaponGoal): in
    -- Reforged the range the script set, in Vanilla the blueprint's. Raised: the tank stops near its new range in both
    -- modes (the weapon reports in reach by the range the script set; its shells keep the blueprint range's lifetime,
    -- so they do not reach). Lowered: in Reforged it drives into its new range and hits; in Vanilla it first brakes at the
    -- blueprint range's square, out of its reach, and only then goes on (the original).
    local function Approach(T, g, gx, gz, dz, range)
        local tank = T.spawn('uel0201', 10, 65 - dz, nil, 0)
        WaitTicks(3)
        tank:GetWeapon(1):ChangeMaxRadius(range)
        local function Dist()
            local p = tank:GetPosition()
            return VDist2(p[1], p[3], gx, gz), p[1], p[3]
        end
        local d0, lx, lz = Dist()
        IssueAttack({ tank }, g)
        local hp0 = g:GetHealth()
        local still, n, trace, hitAt, minStep = 0, 0, {}, nil, nil
        local stopped = T.waitFor(function()
            if T.gone(tank) or T.gone(g) then return true end
            local dd, x, z = Dist()
            if not hitAt and g:GetHealth() < hp0 then hitAt = dd end
            if math.abs(x - lx) + math.abs(z - lz) < 0.01 then still = still + 1 else still = 0 end
            -- (the slowest beat on the way: after it is at speed, while still 1.5 beyond its reach)
            if dd < d0 - 5 and dd > range + 1.5 then
                local step = math.abs(x - lx) + math.abs(z - lz)
                if not minStep or step < minStep then minStep = step end
            end
            lx, lz = x, z
            n = n + 1
            if math.mod(n, 10) == 0 then table.insert(trace, string.format('%.1f', dd)) end
            return still >= 30 and dd < d0 - 5
        end, 40)
        local d = not T.gone(tank) and Dist() or -1
        T.note(string.format('range %.1f: start %.2f, stood at %.2f (stopped %s), first hit at %s, slowest beat on the way %s; each second %s',
            range, d0, d, tostring(stopped), hitAt and string.format('%.2f', hitAt) or 'none',
            minStep and string.format('%.3f', minStep) or 'none', table.concat(trace, ' ')))
        T.clear({ tank })
        if not T.gone(g) then g:SetHealth(g, g:GetMaxHealth()) end
        return stopped and d or -1, hitAt, minStep
    end
    Q3Tests['engine 10 approach range'] = function(T)
        local g = T.spawn('ueb1101', 10, 65, T.enemy)
        WaitTicks(2)
        local q = g:GetPosition()
        local gx, gz = q[1], q[3]
        local r0 = g:GetBlueprint() and __blueprints['uel0201'].Weapon[1].MaxRadius
        local up, down = r0 + 14, r0 - 12
        T.note(string.format('blueprint range %.1f; raised %.1f, lowered %.1f', r0, up, down))
        local d1 = Approach(T, g, gx, gz, up + 25, up)
        T.check('raised: the tank stopped and stands', d1 > 0, true)
        T.check('raised: it stands near its new range (within 6, beyond the blueprint range)', d1 > up - 6 and d1 <= up + 0.5, true)
        local d2, hit2, step2 = Approach(T, g, gx, gz, r0 + 20, down)
        T.check('lowered: the tank stopped and stands', d2 > 0, true)
        T.check('lowered: it stands within its new range', d2 > 0 and d2 <= down + 0.5, true)
        T.check('lowered: it hits', hit2 ~= nil, true)
        if T.reforged then
            T.check('Reforged lowered: it drives straight into its new range (no slowing on the way)', step2 ~= nil and step2 > 0.2, true)
        else
            T.check('Vanilla lowered: it slows down on the way at the blueprint range square first (the original)', step2 ~= nil and step2 < 0.2, true)
        end
        T.clear({ g })
    end
end

-- (batch 5, players' reports PR-10, PR-11, PR-13) water: the deepest water near the start, where the interface looks
-- (camera, the cursor's ghost, an ordered site's ghost) while an order waits there, then what is built under water.
do
    local function Depth(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) end
    Q3Tests['engine 11 water'] = function(T)
        local o = T.origin
        local mw, mh = GetMapSize()
        local spot = nil
        for r = 16, 400, 8 do
            for a = 0, 345, 15 do
                local x = o[1] + r * math.cos(a * math.pi / 180)
                local z = o[3] + r * math.sin(a * math.pi / 180)
                if x > 24 and z > 24 and x < mw - 24 and z < mh - 24 and Depth(x, z) >= 6 and Depth(x + 9, z + 9) >= 5 and
                    Depth(x - 9, z - 9) >= 5 and Depth(x + 9, z - 9) >= 5 and Depth(x - 9, z + 9) >= 5 then
                    spot = { math.floor(x) + 0.5, math.floor(z) + 0.5 }
                    break
                end
            end
            if spot then break end
        end
        T.check('deep water near the start', spot ~= nil, true)
        if not spot then return end
        local x, z = spot[1], spot[2]
        local ter, sur = GetTerrainHeight(x, z), GetSurfaceHeight(x, z)
        T.note(string.format('water at %.1f, %.1f: bed %.2f, surface %.2f (depth %.2f), %.0f from the start', x, z, ter, sur,
            sur - ter, VDist2(x, z, o[1], o[3])))
        -- an order that waits: a land engineer far away, ordered to put a floating anti-air tower there
        local far = T.spawn('uel0105', -8, -8)
        WaitTicks(2)
        IssueStop({ far })
        IssueBuildMobile({ far }, { x, sur, z }, 'ueb2104', {})
        WaitTicks(5)
        Sync.EngineWater = { x = x, z = z, terrain = ter, surface = sur, far = far:GetEntityId() }
        WaitSeconds(12)
        T.clear({ far })
        -- what is built there, by whom: the being-built's height and layer
        for _, c in { { 'url0309', 'url0402' }, { 'uel0309', 'ueb2104' }, { 'uel0309', 'ueb0103' }, { 'url0309', 'xrl0403' },
                      { 'uel0309', 'uel0401' } } do
            local eng = CreateUnitHPR(c[1], T.army, x + 7, sur, z + 7, 0, 0, 0)
            WaitTicks(5)
            IssueBuildMobile({ eng }, { x, sur, z }, c[2], {})
            local u = nil
            T.waitFor(function()
                u = not T.gone(eng) and eng:GetFocusUnit() or nil
                return u ~= nil
            end, 30)
            if u then
                WaitSeconds(2)
                local p = u:GetPosition()
                local ep = eng:GetPosition()
                T.note(string.format('%s built by %s (layer %s, y %.2f): at %.2f, %.2f, %.2f, layer %s; bed %.2f, surface %.2f',
                    c[2], c[1], eng:GetCurrentLayer(), ep[2], p[1], p[2], p[3], u:GetCurrentLayer(), GetTerrainHeight(p[1], p[3]),
                    GetSurfaceHeight(p[1], p[3])))
                local bed, top = GetTerrainHeight(p[1], p[3]), GetSurfaceHeight(p[1], p[3])
                if c[2] == 'ueb2104' or c[2] == 'ueb0103' then
                    T.check('a floating ' .. c[2] .. ' is built on the surface', math.abs(p[2] - top) < 0.01 and u:GetCurrentLayer() == 'Water', true)
                else
                    -- PR-13: an amphibious unit begun under water stands on the seabed (the original's site rule)
                    T.check('PR-13: the amphibious ' .. c[2] .. ' is begun on the seabed', math.abs(p[2] - bed) < 0.05 and u:GetCurrentLayer() == 'Seabed', true)
                end
            else
                T.check(c[2] .. ' by ' .. c[1] .. ' is begun', false, true)
            end
            T.clear({ u, eng })
            WaitTicks(5)
        end
    end
end

-- (batch 5, PR-06) shells in flight for the interface's projectile marks: four mobile artillery on a target that takes no
-- damage, for 14 seconds
Q3Tests['engine 12 shot marks'] = function(T)
    local target = T.spawn('ueb1101', 26, 42, T.enemy)
    local arty = {}
    for i = 1, 4 do table.insert(arty, T.spawn('uel0103', 20 + i * 3, 18)) end
    WaitTicks(5)
    if target.SetCanTakeDamage then target:SetCanTakeDamage(false) end
    IssueAttack(arty, target)
    local q = target:GetPosition()
    Sync.EngineShots = { x = q[1], y = q[2], z = q[3] }
    WaitSeconds(14)
    T.clear(arty)
    T.clear({ target })
end

-- (batch 5, PR-05) the range rings of a blip: an enemy Striker on our radar alone (never seen) is hovered by the
-- interface and must give no rings; once a scout of ours sees it, it gives them. Sync.EngineBlip = {x, y, z, step}
Q3Tests['engine 13 blip rings'] = function(T)
    -- a dry spot on the map 60 to 75 from the commander, for the enemy; our radar a third of the way out
    local sx, sz = ScenarioInfo.size[1], ScenarioInfo.size[2]
    local dx, dz
    for r = 60, 75, 5 do
        for a = 0, 345, 15 do
            local ax, az = r * math.cos(a * math.pi / 180), r * math.sin(a * math.pi / 180)
            local p = T.pos(ax, az)
            if not dx and p[1] > 10 and p[1] < sx - 10 and p[3] > 10 and p[3] < sz - 10
                and GetSurfaceHeight(p[1], p[3]) <= p[2] + 0.01 then
                dx, dz = ax, az
            end
        end
    end
    if not dx then
        T.check('a dry spot for the blip case', false, true)
        return
    end
    local radar = T.spawn('ueb3101', dx * 0.3, dz * 0.3)
    local foe = T.spawn('uel0201', dx, dz, T.enemy)
    IssueStop({ foe })
    if foe.SetCanTakeDamage then foe:SetCanTakeDamage(false) end
    local function Flags()
        local b = foe:GetBlip(T.army)
        if not b then return false, false, false end
        return b:IsOnRadar(T.army), b:IsSeenNow(T.army), b:IsSeenEver(T.army)
    end
    T.waitFor(function()
        local radarOn = Flags()
        return radarOn
    end, 10)
    local onRadar, seenNow, seenEver = Flags()
    T.note(string.format('blip case: enemy at %.1f, %.1f from the commander; on radar %s, seen now %s, seen ever %s',
        dx, dz, tostring(onRadar), tostring(seenNow), tostring(seenEver)))
    T.check('the enemy is on our radar and never seen', onRadar and not seenEver, true)
    local q = foe:GetPosition()
    Sync.EngineBlip = { x = q[1], y = q[2], z = q[3], step = 'radar' }
    WaitSeconds(5)
    local scout = T.spawn('uel0101', dx + 5, dz)
    if scout.SetCanTakeDamage then scout:SetCanTakeDamage(false) end
    T.waitFor(function()
        local _, now = Flags()
        return now
    end, 6)
    local _, now2 = Flags()
    T.check('the scout sees the enemy', now2, true)
    q = foe:GetPosition()
    Sync.EngineBlip = { x = q[1], y = q[2], z = q[3], step = 'seen' }
    WaitSeconds(5)
    T.clear({ radar, foe, scout })
end

-- (seventh shift, PR-19) a strategic missile of ours in flight onto an enemy anti-nuke that a scout of ours watches: the
-- interface checks the pictures of their StrategicIconName (the nuke's radiation sign, the interceptor's), the halo on
-- them. Sync.EngineNuke = {x, y, z} halfway; the commander takes no damage meanwhile. Named to run last: the launcher's
-- next missile takes the army's energy, which the cases after it would miss.
Q3Tests['engine 99 nuke marks'] = function(T)
    local sx, sz = ScenarioInfo.size[1], ScenarioInfo.size[2]
    local dx, dz = sx / 2 - T.origin[1], sz / 2 - T.origin[3]
    local l = math.sqrt(dx * dx + dz * dz)
    dx, dz = dx / l, dz / l
    local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
    if cdr and cdr.SetCanTakeDamage then cdr:SetCanTakeDamage(false) end
    local launcher = T.spawn('ueb2305', -20 * dx + 25 * dz, -20 * dz - 25 * dx)
    local anti = T.spawn('ueb4302', 150 * dx, 150 * dz, T.enemy)
    local scout = T.spawn('uel0101', 150 * dx + 6, 150 * dz + 6)
    WaitTicks(5)
    for _, u in { launcher, anti, scout } do
        if u and u.SetCanTakeDamage then u:SetCanTakeDamage(false) end
    end
    if scout then IssueStop({ scout }) end
    anti:GiveTacticalSiloAmmo(2)
    launcher:GiveNukeSiloAmmo(1)
    IssueNuke({ launcher }, T.pos(160 * dx, 160 * dz))
    local q = T.pos(75 * dx, 75 * dz)
    Sync.EngineNuke = { x = q[1], y = q[2], z = q[3] }
    local fired = T.waitFor(function() return launcher:GetNukeSiloAmmoCount() == 0 end, 40)
    local caught = T.waitFor(function() return anti:GetTacticalSiloAmmoCount() < 2 end, 60)
    T.note('nuke marks case: launched ' .. tostring(fired) .. ', interceptor launched ' .. tostring(caught))
    WaitSeconds(12)
    T.clear({ launcher, anti, scout })
    if cdr and cdr.SetCanTakeDamage and not T.gone(cdr) then cdr:SetCanTakeDamage(true) end
end
