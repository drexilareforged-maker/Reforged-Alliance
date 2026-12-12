-- [cmd2] (2026-12-12, PR-27) test only: a copy of work/cmd2/tools/build_radius_sim.lua (the sim side of ui/tests/build_radius_pr27.lua; parts build, queue, wall, other, edge, all)

-- [cmd2] (2026-12-12, PR-27) TEST ONLY, the sim side of ui/tests/build_radius_pr27.lua (added to a scratch copy of the
-- fixes by work/cmd2/tools/run_test_cmd2.ps1 -SimTests; no build has it; cheats only). PR-27 "engineers and commanders
-- should stop as soon as the build site is within their build radius": a builder of army 1 is sent to build 30 away and
-- the place where it starts building (and where it stands 3 s later) is measured against its Economy.MaxBuildDistance:
--   d     the distance between the builder's and the site's centres;
--   gap   d - the builder's footprint size - the structure's skirt size: the engine's own range measure (InBuildRange);
--   edge  the distance from the builder's centre to the nearest point of the site's footprint rect (the PR's measure).
-- Parts (game option BRPart): build (4 builders x a small and a large structure), queue (3 structures in a row),
-- wall (a wall between builder and site), edge (a site in the water, a site on a cliff), other (assist, repair, reclaim: walks of other tasks), all.
do
    local failed = 0
    local function Check(ok, what)
        if ok then LOG('TEST ok   ' .. what) else failed = failed + 1 LOG('TEST FAIL ' .. what) end
    end
    local function Note(what) LOG('TEST note: ' .. what) end
    local function Reforged() return rawget(_G, '__reforged_rules') == true end
    local function Tick() return GetGameTick() end
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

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
    local function Spawn(bp, army, x, z) return CreateUnitHPR(bp, army, x, GetTerrainHeight(x, z), z, 0, 0, 0) end

    local made = {}
    local function Keep(u) table.insert(made, u) return u end
    local function Clear()
        for _, u in made do if Alive(u) then u:Destroy() end end
        made = {}
        WaitTicks(10)
    end

    local function Sizes(id)
        local bp = __blueprints[id]
        local fp = bp.Footprint or {}
        local ph = bp.Physics or {}
        local fx, fz = fp.SizeX or 1, fp.SizeZ or 1
        local kx, kz = ph.SkirtSizeX or 0, ph.SkirtSizeZ or 0
        if kx == 0 then kx = fx end
        if kz == 0 then kz = fz end
        return math.max(fx, fz), kx, kz, (bp.Economy and bp.Economy.MaxBuildDistance) or 5, fx, fz
    end
    -- the three measures of a builder b at (px, pz) toward a structure sid at (sx, sz)
    local function Measure(b, sid, sx, sz)
        if not Alive(b) then Note('(the builder is gone)') return 0, 0, 0, 0 end
        local p = b:GetPosition()
        local own, _, _, mbd = Sizes(b:GetUnitId())
        local _, kx, kz, _, fx, fz = Sizes(sid)
        local dx, dz = p[1] - sx, p[3] - sz
        local d = math.sqrt(dx * dx + dz * dz)
        local ex = math.max(math.abs(dx) - fx / 2, 0)
        local ez = math.max(math.abs(dz) - fz / 2, 0)
        return d, d - own - math.max(kx, kz), math.sqrt(ex * ex + ez * ez), mbd
    end
    local function Fmt(d, gap, edge, mbd)
        return string.format('d %.2f, gap %.2f, edge %.2f (MaxBuildDistance %s)', d, gap, edge, tostring(mbd))
    end

    local function Rich()
        local b = ArmyBrains[1]
        if b.GiveResource then b:GiveResource('MASS', 50000) b:GiveResource('ENERGY', 500000) end
    end

    -- one builder sent to build; returns the start measures of every structure in the list
    -- list: { {sid, along, across}, ... } (the builder stands at Site(40, across0))
    local function Run(tag, bid, across0, list, fast)
        Rich()
        local bx, bz = Site(40, across0)
        local b = Keep(Spawn(bid, 1, bx, bz))
        WaitTicks(10)
        if fast then b:SetBuildRate(2000) end
        local t0 = Tick()
        for _, s in list do
            local sx, sz = Site(s[2], s[3])
            local free = ArmyBrains[1].CanBuildStructureAt and ArmyBrains[1]:CanBuildStructureAt(s[1], Pt(sx, sz))
            if not free then Note(tag .. ': ' .. s[1] .. ' cannot be built at the site (CanBuildStructureAt ' .. tostring(free) .. ')') end
            IssueBuildMobile({ b }, Pt(sx, sz), s[1], {})
        end
        WaitTicks(1)
        Note(tag .. ': ' .. bid .. ' has ' .. table.getn(b:GetCommandQueue() or {}) .. ' orders')
        local seen, n, starts = {}, 0, {}
        local lastStart
        for i = 1, 1200 do
            WaitTicks(1)
            if not Alive(b) then break end
            local f = b:GetFocusUnit()
            if f and not seen[f] and n < table.getn(list) then
                seen[f] = true
                Keep(f)
                n = n + 1
                local s = list[n]
                local sx, sz = Site(s[2], s[3])
                local d, gap, edge, mbd = Measure(b, s[1], sx, sz)
                starts[n] = { d = d, gap = gap, edge = edge, mbd = mbd, tick = Tick() - t0, sx = sx, sz = sz, sid = s[1], f = f }
                lastStart = Tick()
                Note(string.format('%s: %s start %d of %d (%s) after %d ticks: %s', tag, bid, n, table.getn(list), s[1],
                    Tick() - t0, Fmt(d, gap, edge, mbd)))
            end
            if lastStart and n == table.getn(list) and (fast and Tick() - lastStart >= 30 or Tick() - lastStart >= 30) then break end
        end
        if n < table.getn(list) and Alive(b) then
            local p = b:GetPosition()
            local s = list[n + 1]
            local sx, sz = Site(s[2], s[3])
            Note(string.format('%s: %s gave up? at (%.1f, %.1f), site (%.1f, %.1f), %s, orders %d, moving %s, reclaiming %s',
                tag, bid, p[1], p[3], sx, sz, Fmt(Measure(b, s[1], sx, sz)), table.getn(b:GetCommandQueue() or {}),
                tostring(b:IsUnitState('Moving')), tostring(b:IsUnitState('Reclaiming'))))
        end
        -- where it stands now (the drift after the start)
        if n > 0 and Alive(b) then
            local s = starts[n]
            local d, gap, edge, mbd = Measure(b, s.sid, s.sx, s.sz)
            s.dEnd, s.gapEnd, s.edgeEnd = d, gap, edge
            Note(string.format('%s: %s 3 s after start %d: %s, moving %s', tag, bid, n, Fmt(d, gap, edge, mbd), tostring(b:IsUnitState('Moving'))))
        end
        Check(n == table.getn(list), tag .. ': ' .. bid .. ' started all ' .. table.getn(list) .. ' structures (' .. n .. ')')
        if fast and n == table.getn(list) then
            local done = 0
            for i = 1, 300 do
                done = 0
                for _, s in starts do if s.f and not s.f:BeenDestroyed() and s.f:GetFractionComplete() >= 1 then done = done + 1 end end
                if done == n then break end
                WaitTicks(1)
            end
            Check(done == n, tag .. ': ' .. bid .. ' finished all ' .. n .. ' structures (' .. done .. ')')
        end
        for i, s in starts do
            if Reforged() then
                -- in range (the engine's own measure), and not walked closer than 1 inside its radius (a site whose edge is beyond the radius:
                -- no walk at all, as state 0 decides, or the original's walk ended there first)
                Check(s.gap <= s.mbd + 0.001 and s.edge >= s.mbd - 1,
                    string.format('%s: %s start %d: in range, not closer than its build radius needs (footprint edge %.2f, gap %.2f, MaxBuildDistance %s)', tag, bid, i, s.edge, s.gap, tostring(s.mbd)))
            else
                Check(s.gap <= s.mbd + 0.001, string.format('%s: %s start %d in range (gap %.2f, MaxBuildDistance %s)', tag, bid, i, s.gap, tostring(s.mbd)))
            end
        end
        Clear()
        return starts
    end

    local Builders = { 'uel0105', 'uel0309', 'uel0001', 'uel0301' }
    local function Build()
        Note('ground: ' .. string.format('%.2f at 40, %.2f at 55, %.2f at 70', GetTerrainHeight(Site(40, 0)), GetTerrainHeight(Site(55, 0)), GetTerrainHeight(Site(70, 0))))
        for _, bid in Builders do
            Run('small', bid, 0, { { 'ueb1101', 70, 0 } })
            Run('large', bid, 0, { { 'ueb0101', 70, 0 } })
        end
    end
    local function Queue()
        for _, bid in { 'uel0105', 'uel0001' } do
            Run('queue', bid, 0, { { 'ueb1101', 60, 0 }, { 'ueb1101', 72, 0 }, { 'ueb1101', 84, 0 } }, true)
        end
    end
    -- a wall of 21 wall sections across the way at along 52 (as a cliff edge: the builder cannot walk straight on)
    local function Wall()
        for _, bid in { 'uel0105', 'uel0001' } do
            for c = -10, 10 do Keep(Spawn('ueb5101', 1, Site(52, c))) end
            Run('wall', bid, 0, { { 'ueb1101', 60, 0 } })
        end
    end

    -- a structure in the water and one on the far side of a cliff: the first place found (in a fixed order) within 250
    -- of army 1's start with water 3+ deep (a T1 sonar) and land 30 away; and a buildable cell 6+ above a spot 30 away with a
    -- step of 1.5+ in 2 between (a cliff edge; a small power generator on top, the builder 30 below it)
    local function Edge()
        local x0, z0 = ArmyBrains[1]:GetArmyStartPos()
        local function Depth(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) end
        local dirs = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 }, { 0.7071, 0.7071 }, { -0.7071, 0.7071 }, { 0.7071, -0.7071 }, { -0.7071, -0.7071 } }
        local water, cliff
        for r = 20, 250, 6 do
            for _, a in dirs do
                local wx, wz = x0 + a[1] * r, z0 + a[2] * r
                if wx > 10 and wz > 10 and wx < ScenarioInfo.size[1] - 10 and wz < ScenarioInfo.size[2] - 10 then
                    if not water and Depth(wx, wz) > 3 then
                        for _, b in dirs do
                            local lx, lz = wx + b[1] * 30, wz + b[2] * 30
                            if not water and Depth(lx, lz) == 0 then water = { wx, wz, lx, lz } end
                        end
                    end
                    if not cliff and Depth(wx, wz) == 0 and ArmyBrains[1]:CanBuildStructureAt('ueb1101', { wx, GetTerrainHeight(wx, wz), wz }) then
                        for _, b in dirs do
                            -- the steepest 2-unit step on the line to a builder's spot 30 away, 6+ lower
                            local lx, lz = wx + b[1] * 30, wz + b[2] * 30
                            local step = 0
                            for i = 0, 28, 2 do
                                local h1 = GetTerrainHeight(wx + b[1] * i, wz + b[2] * i)
                                local h2 = GetTerrainHeight(wx + b[1] * (i + 2), wz + b[2] * (i + 2))
                                step = math.max(step, h1 - h2)
                            end
                            local h = GetTerrainHeight(wx, wz) - GetTerrainHeight(lx, lz)
                            if not cliff and h > 6 and step > 1.5 and Depth(lx, lz) == 0 then cliff = { wx, wz, lx, lz, h, step } end
                        end
                    end
                end
            end
        end
        local function One(tag, place, bid, sid)
            local b = Keep(Spawn(bid, 1, place[3], place[4]))
            WaitTicks(10)
            local t0 = Tick()
            local s = { place[1], GetSurfaceHeight(place[1], place[2]), place[2] }
            local ok = ArmyBrains[1]:CanBuildStructureAt(sid, s)
            IssueBuildMobile({ b }, s, sid, {})
            local f
            for i = 1, 1200 do
                WaitTicks(1)
                f = b:GetFocusUnit()
                if f or not Alive(b) or table.getn(b:GetCommandQueue() or {}) == 0 then break end
            end
            if f then
                Keep(f)
                local d, gap, edge, mbd = Measure(b, sid, place[1], place[2])
                local p = b:GetPosition()
                Note(string.format('%s: %s starts %s after %d ticks: %s, its layer %s, ground %.1f (site ground %.1f, surface %.1f)', tag, bid,
                    sid, Tick() - t0, Fmt(d, gap, edge, mbd), tostring(b:GetCurrentLayer()), GetTerrainHeight(p[1], p[3]),
                    GetTerrainHeight(place[1], place[2]), s[2]))
                Check(gap <= mbd + 0.001, tag .. ': ' .. bid .. ' starts in range')
                if Reforged() then Check(edge >= mbd - 1, string.format('%s: %s not closer than its build radius needs (footprint edge %.2f)', tag, bid, edge)) end
            else
                Note(string.format('%s: %s did not start %s (CanBuildStructureAt %s, orders %d)', tag, bid, sid, tostring(ok),
                    table.getn(b:GetCommandQueue() or {})))
                Check(not ok, tag .. ': ' .. bid .. ' starts ' .. sid .. ' where it may be built')
            end
            Clear()
        end
        if water then
            Note(string.format('water: site (%.1f, %.1f) depth %.1f, land (%.1f, %.1f)', water[1], water[2], Depth(water[1], water[2]), water[3], water[4]))
            One('water', water, 'uel0105', 'ueb3102')
            One('water', water, 'ual0105', 'uab3102')
        else
            Note('water: none within 250 of the start')
        end
        if cliff then
            Note(string.format('cliff: site (%.1f, %.1f) %.1f above the builder at (%.1f, %.1f), steepest step %.1f in 2', cliff[1], cliff[2], cliff[5], cliff[3], cliff[4], cliff[6]))
            One('cliff', cliff, 'uel0105', 'ueb1101')
            One('cliff', cliff, 'uel0001', 'ueb1101')
        else
            Note('cliff: none within 250 of the start')
        end
    end

    -- other tasks' walks (not build orders): assist a builder, repair a structure, reclaim a wreck, all 30 away
    local function Other()
        Rich()
        -- assist: a T1 engineer guards an ACU building at 30 away from it
        local cx, cz = Site(70, 0)
        local cdr = Keep(Spawn('uel0001', 1, Site(62, 0)))
        WaitTicks(5)
        IssueBuildMobile({ cdr }, Pt(Site(70, 0)), 'ueb0101', {})
        WaitTicks(20)
        local e = Keep(Spawn('uel0105', 1, Site(40, 0)))
        WaitTicks(5)
        local t0 = Tick()
        IssueGuard({ e }, cdr)
        local _, kx = Sizes('ueb0101')
        for i = 1, 900 do
            WaitTicks(1)
            if e:IsUnitState('Repairing') or e:IsUnitState('Building') or e:IsUnitState('Guarding') and e:GetFocusUnit() then
                local d, gap, edge, mbd = Measure(e, 'ueb0101', cx, cz)
                Note(string.format('assist: uel0105 helps after %d ticks: %s', Tick() - t0, Fmt(d, gap, edge, mbd)))
                if Reforged() then Check(gap <= mbd + 0.001 and edge >= mbd - 1, string.format('assist: helps in range, not closer than its build radius needs (footprint edge %.2f, gap %.2f)', edge, gap)) end
                break
            end
        end
        WaitTicks(30)
        Note(string.format('assist: 3 s later: %s', Fmt(Measure(e, 'ueb0101', cx, cz))))
        if cdr:GetFocusUnit() then Keep(cdr:GetFocusUnit()) end
        Clear()
        -- repair: a damaged factory
        local f = Keep(Spawn('ueb0101', 1, Site(70, 0)))
        f:SetHealth(f, f:GetMaxHealth() * 0.3)
        e = Keep(Spawn('uel0105', 1, Site(40, 0)))
        WaitTicks(5)
        t0 = Tick()
        IssueRepair({ e }, f)
        for i = 1, 900 do
            WaitTicks(1)
            if e:IsUnitState('Repairing') then
                local d, gap, edge, mbd = Measure(e, 'ueb0101', cx, cz)
                Note(string.format('repair: uel0105 repairs after %d ticks: %s', Tick() - t0, Fmt(d, gap, edge, mbd)))
                if Reforged() then Check(gap <= mbd + 0.001 and edge >= mbd - 1, string.format('repair: repairs in range, not closer than its build radius needs (footprint edge %.2f, gap %.2f)', edge, gap)) end
                break
            end
        end
        WaitTicks(30)
        Note(string.format('repair: 3 s later: %s', Fmt(Measure(e, 'ueb0101', cx, cz))))
        Clear()
        -- reclaim: the wreck of a tank
        local tank = Spawn('uel0201', 1, Site(70, 0))
        WaitTicks(2)
        tank:Kill()
        WaitTicks(20)
        local wrecks = GetReclaimablesInRect(Rect(cx - 3, cz - 3, cx + 3, cz + 3)) or {}
        local w
        for _, r in wrecks do if r.IsWreckage or (r.GetBlueprint and not r.GetUnitId) then w = r end end
        e = Keep(Spawn('uel0105', 1, Site(40, 0)))
        WaitTicks(5)
        if w then
            t0 = Tick()
            IssueReclaim({ e }, w)
            for i = 1, 900 do
                WaitTicks(1)
                if e:IsUnitState('Reclaiming') then
                    Note(string.format('reclaim: uel0105 reclaims after %d ticks: %s', Tick() - t0, Fmt(Measure(e, 'uel0201', cx, cz))))
                    break
                end
            end
        else
            Note('reclaim: no wreck found')
        end
        Clear()
    end

    local Parts = {
        build = { Build }, queue = { Queue }, wall = { Wall }, edge = { Edge }, other = { Other },
        all = { Build, Queue, Wall, Other, Edge },
    }

    local DoCallbackBeforeBuildRadiusTests = DoCallback
    function DoCallback(name, data, units)
        if name == 'TestBuildRadius' and CheatsEnabled() then
            local list = Parts[data.part or '']
            ForkThread(function()
                Note('build radius tests, part ' .. tostring(data.part) .. ', ' .. (Reforged() and 'Reforged' or 'Vanilla') ..
                    ' game, tick ' .. Tick())
                if not list then
                    Check(false, 'no part ' .. tostring(data.part))
                else
                    for i, fn in list do
                        local done = false
                        local th = ForkThread(function() fn() done = true end)
                        local waited = 0
                        while not done and waited < 9000 do WaitTicks(1) waited = waited + 1 end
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
        return DoCallbackBeforeBuildRadiusTests(name, data, units)
    end
end
