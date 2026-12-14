-- [wreck2] (2026-12-12, PR-42) TEST ONLY, the simulation's side of ui/tests/wreck2_pr42.lua (joined to a scratch copy of
-- the fixes' SimCallbacks.lua by the test runner; no build has it). PR-42: "extractors cannot be built on mass points
-- because reclaimable items (wrecks) are in the way". Since the wreck rule (rules/67-wreck-blocks.lua) every unit wreck
-- carries OBSTRUCTSBUILDING in a Reforged game. Wanted: an order to build on a site where only wrecks are in the way is
-- taken; the builder reclaims those wrecks first, then builds (never on top of a wreck); a rock still refuses the site.
-- Callbacks.Wreck2Test {part, army}: part 'place' (the placement answers: brain:CanBuildStructureAt here, the cursor's
-- moho64ui_BuildSiteAt in the interface through Sync.Wreck2Sites), 'order' (an engineer ordered onto a wreck-covered
-- mass point, hydrocarbon point and open site, and onto a rock), 'queue' (three wreck-covered mass points queued),
-- 'all' (the three), 'camp' (a campaign operation: place + order for the player's army).
do
    local W2failed = 0
    local function Check(ok, what)
        if ok then LOG('TEST ok   ' .. what) else W2failed = W2failed + 1 LOG('TEST FAIL ' .. what) end
    end
    local function Note(what) LOG('TEST note: ' .. what) end
    local function Reforged() return rawget(_G, '__reforged_rules') == true end
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
    local function HasCat(bp, name)
        for _, c in (bp and bp.Categories) or {} do if c == name then return true end end
        return false
    end
    local function Pt(x, z) return { x, GetTerrainHeight(x, z), z } end
    local W2army = 1
    local made = {}
    local function Keep(u) if u then table.insert(made, u) end return u end
    local function Clear()
        for _, u in made do if Alive(u) then u:Destroy() end end
        made = {}
        WaitTicks(5)
    end
    local function Rich()
        local b = ArmyBrains[W2army]
        if b.GiveResource then b:GiveResource('MASS', 50000) b:GiveResource('ENERGY', 500000) end
    end
    -- the live wreck props (a prop with AssociatedBP) whose centre lies within the rect grown by `pad`
    local function WrecksIn(x0, z0, x1, z1, pad)
        local list = {}
        for _, e in GetReclaimablesInRect(x0 - pad - 4, z0 - pad - 4, x1 + pad + 4, z1 + pad + 4) or {} do
            if IsProp(e) and not e:BeenDestroyed() and type(e.AssociatedBP) == 'string' then
                local p = e:GetPosition()
                if p[1] >= x0 - pad and p[1] <= x1 + pad and p[3] >= z0 - pad and p[3] <= z1 + pad then table.insert(list, e) end
            end
        end
        return list
    end
    local function FootRect(id, x, z)
        local fp = __blueprints[id].Footprint or {}
        local sx, sz = fp.SizeX or 1, fp.SizeZ or 1
        return x - sx / 2, z - sz / 2, x + sx / 2, z + sz / 2
    end
    local function WrecksUnder(id, x, z)
        local x0, z0, x1, z1 = FootRect(id, x, z)
        return WrecksIn(x0, z0, x1, z1, 0.5)
    end
    -- the markers of a type ('Mass', 'Hydrocarbon'), nearest the army's start first, each free for its structure now and
    -- 8 or more from every unit
    local function Markers(kind, id, count, used)
        local brain = ArmyBrains[W2army]
        local sx, sz = brain:GetArmyStartPos()
        local acu = brain:GetListOfUnits(categories.COMMAND, false)[1]
        if acu then local p = acu:GetPosition() sx, sz = p[1], p[3] end
        local list = {}
        for name, m in import('/lua/sim/ScenarioUtilities.lua').GetMarkers() or {} do
            if m.type == kind and m.position then
                local x, z = m.position[1], m.position[3]
                local key = string.format('%.1f,%.1f', x, z)
                if not used[key] and W2Playable(x, z) then table.insert(list, { x = x, z = z, d = VDist2(x, z, sx, sz), key = key }) end
            end
        end
        table.sort(list, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.key < b.key end)
        local out = {}
        local why = { near = 0, wreck = 0, place = 0 }
        for _, m in list do
            if table.getn(out) >= count then break end
            local near = false
            local nr = rawget(_G, 'W2near') or 8  -- (a campaign base stands close round its points: 3 there)
            -- (a campaign: the operation's own extractor on the point is taken away first, no wreck: X1CA_001 holds every point)
            if rawget(_G, 'W2near') and table.getn(out) < count then
                local gone = false
                for _, u in GetUnitsInRect(Rect(m.x - 1, m.z - 1, m.x + 1, m.z + 1)) or {} do
                    if not u.Dead and EntityCategoryContains(categories.STRUCTURE * (categories.MASSEXTRACTION + categories.HYDROCARBON), u) then
                        u:Destroy()
                        gone = true
                    end
                end
                if gone then WaitTicks(3) end
            end
            for _, u in GetUnitsInRect(Rect(m.x - nr, m.z - nr, m.x + nr, m.z + nr)) or {} do
                if not u.Dead then near = true end
            end
            if not near and table.getn(WrecksIn(m.x - 2, m.z - 2, m.x + 2, m.z + 2, 1)) == 0 and brain:CanBuildStructureAt(id, Pt(m.x, m.z)) then
                used[m.key] = true
                table.insert(out, m)
            elseif near then why.near = why.near + 1
            elseif brain:CanBuildStructureAt(id, Pt(m.x, m.z)) then why.wreck = why.wreck + 1
            else why.place = why.place + 1 end
        end
        if table.getn(out) < count then
            Note(string.format('%s points: %d in the playable area from (%.1f, %.1f); %d taken, %d with a unit within %d, %d with a wreck, %d refused',
                kind, table.getn(list), sx, sz, table.getn(out), why.near, rawget(_G, 'W2near') or 8, why.wreck, why.place))
        end
        return out
    end
    local used = {}
    -- inside the playable area (an operation's first mission plays on part of the map; an order outside it is dropped)
    function W2Playable(x, z)
        local r = ScenarioInfo.MapData and ScenarioInfo.MapData.PlayableRect
        if type(r) ~= 'table' or type(r[1]) ~= 'number' then return true end
        return x > r[1] + 4 and z > r[2] + 4 and x < r[3] - 4 and z < r[4] - 4
    end
    -- a wreck made where a unit of bp dies at (x, z); returns the wreck prop
    local function MakeWreck(bp, x, z)
        local u = CreateUnitHPR(bp, W2army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        if not u then return nil end
        WaitTicks(2)
        u:Kill(nil, 'Normal', 0)
        for i = 1, 60 do
            WaitTicks(1)
            local w = WrecksIn(x - 1.5, z - 1.5, x + 1.5, z + 1.5, 0)[1]
            if w and u:BeenDestroyed() then return w end
        end
        return WrecksIn(x - 1.5, z - 1.5, x + 1.5, z + 1.5, 0)[1]
    end
    local function FindPropBp(test)
        local ids = {}
        for id, bp in __blueprints do
            if type(id) == 'string' and string.find(id, '^/env/') and type(bp) == 'table' and test(id, bp) then table.insert(ids, id) end
        end
        table.sort(ids)
        return ids[1] and __blueprints[ids[1]].BlueprintId or ids[1]
    end
    local function RockBp()
        return FindPropBp(function(id, bp)
            -- (Vanilla's data gives no prop OBSTRUCTSBUILDING: there any reclaimable rock that does not hold the grid)
            return string.find(id, '/rocks/') and (HasCat(bp, 'OBSTRUCTSBUILDING') or not Reforged()) and HasCat(bp, 'RECLAIMABLE')
                and bp.ScriptClass ~= 'Tree' and not HasCat(bp, 'INVULNERABLE') and not (((bp.Footprint or {}).OccupancyCaps or 0) > 0)
        end)
    end
    local function TreeGroupBp()
        return FindPropBp(function(id, bp)
            return string.find(id, '/trees/') and bp.ScriptClass == 'TreeGroup' and (HasCat(bp, 'OBSTRUCTSBUILDING') or not Reforged())
                and HasCat(bp, 'RECLAIMABLE')
        end)
    end
    local function FixedBp()  -- (an obstructing prop no builder can reclaim)
        return FindPropBp(function(id, bp)
            return HasCat(bp, 'OBSTRUCTSBUILDING') and not HasCat(bp, 'RECLAIMABLE') and bp.ScriptClass ~= 'Wreckage'
        end)
    end
    local function TreeBp()
        return FindPropBp(function(id, bp)
            return string.find(id, '/trees/') and bp.ScriptClass == 'Tree' and not HasCat(bp, 'OBSTRUCTSBUILDING')
        end)
    end

    -- the scene of part 'place': mass point A a wreck, B a rock, C a tree, hydrocarbon H a wreck, an open site a wreck
    local scene = nil
    local fixedProps = {}
    local function Scene()
        if scene then return scene end
        local r = ScenarioInfo.MapData and ScenarioInfo.MapData.PlayableRect
        local function Join(t, sep)
            if type(t) ~= 'table' then return tostring(t) end
            local o = {}
            for k, v in t do table.insert(o, tostring(k) .. '=' .. tostring(v)) end
            return table.concat(o, sep)
        end
        Note('playable rect ' .. Join(r, ', ') .. ', map size ' .. Join(ScenarioInfo.size, ' x '))
        local ms = Markers('Mass', 'ueb1103', 3, used)
        local hs = Markers('Hydrocarbon', 'ueb1102', 1, used)
        Check(table.getn(ms) == 3, 'three free mass points near the army (' .. table.getn(ms) .. ')')
        scene = { sites = {} }
        local function Add(tag, id, x, z, cursor, wreck, prop)
            local p = Pt(x, z)
            local free = ArmyBrains[W2army]:CanBuildStructureAt(id, p)
            table.insert(scene.sites, { tag = tag, id = id, x = x, z = z, pos = p, cursor = cursor, sim = free, wreck = wreck, prop = prop })
            Note(string.format('%s: %s at (%.1f, %.1f): brain:CanBuildStructureAt %s, wrecks under it %d', tag, id, x, z,
                tostring(free), table.getn(WrecksUnder(id, x, z))))
            return free
        end
        if ms[1] then
            local w = MakeWreck('uel0202', ms[1].x, ms[1].z)
            Check(w ~= nil, 'a wreck lies on mass point A')
            if w then
                Note('the wreck ' .. tostring(w:GetBlueprint().BlueprintId) .. ' OBSTRUCTSBUILDING ' .. tostring(HasCat(w:GetBlueprint(), 'OBSTRUCTSBUILDING')))
                Check(HasCat(w:GetBlueprint(), 'OBSTRUCTSBUILDING') == Reforged(), 'the wreck has OBSTRUCTSBUILDING in a Reforged game only')
            end
            local ok = Add('wreck on a mass point', 'ueb1103', ms[1].x, ms[1].z, true, true)
            Check(ok == true, 'an extractor may be ordered onto a mass point where only a wreck is in the way (brain:CanBuildStructureAt)')
        end
        if ms[2] then
            local rock = RockBp()
            Note('rock blueprint ' .. tostring(rock))
            local pr = rock and CreateProp(Pt(ms[2].x, ms[2].z), rock)
            WaitTicks(2)
            local ok = Add('rock on a mass point', 'ueb1103', ms[2].x, ms[2].z, true, false, pr)
            Check(pr ~= nil, 'a small reclaimable rock lies on mass point B')
            Check(ok == true, 'an extractor may be ordered onto a mass point where only a small reclaimable rock is in the way')
        end
        if ms[3] then
            local tree = TreeBp()
            Note('tree blueprint ' .. tostring(tree))
            if tree then CreateProp(Pt(ms[3].x + 0.3, ms[3].z + 0.3), tree) WaitTicks(2) end
            local ok = Add('tree on a mass point', 'ueb1103', ms[3].x, ms[3].z, true, false)
            Check(ok == true, 'a tree on a mass point does not refuse the extractor (unchanged)')
        end
        if hs[1] then
            local w = MakeWreck('uel0202', hs[1].x, hs[1].z)
            Check(w ~= nil, 'a wreck lies on the hydrocarbon point')
            local ok = Add('wreck on a hydrocarbon point', 'ueb1102', hs[1].x, hs[1].z, true, true)
            Check(ok == true, 'a hydrocarbon plant may be ordered onto its point where only a wreck is in the way')
        else
            Note('no free hydrocarbon point near the army: that case skipped')
        end
        -- open sites 20-40 toward the map's middle, 12 or more apart
        local opens = {}
        local function OpenSite()
            local sx, sz = ArmyBrains[W2army]:GetArmyStartPos()
            local acu = ArmyBrains[W2army]:GetListOfUnits(categories.COMMAND, false)[1]
            if acu then local p = acu:GetPosition() sx, sz = p[1], p[3] end
            local cx, cz = ScenarioInfo.size[1] / 2, ScenarioInfo.size[2] / 2
            local d = VDist2(sx, sz, cx, cz)
            local best = nil
            for _, a in { 25, 30, 35, 20, 40 } do
                for _, off in { 0, 8, -8, 16, -16 } do
                    if not best then
                        local x = sx + (cx - sx) * a / d - (cz - sz) * off / d
                        local z = sz + (cz - sz) * a / d + (cx - sx) * off / d
                        x, z = math.floor(x) + 0.5, math.floor(z) + 0.5
                        local far = true
                        for _, o in opens do if VDist2(o[1], o[2], x, z) < 12 then far = false end end
                        if far and W2Playable(x, z) and ArmyBrains[W2army]:CanBuildStructureAt('ueb1101', Pt(x, z)) and table.getn(GetUnitsInRect(Rect(x - 6, z - 6, x + 6, z + 6)) or {}) == 0 then
                            best = { x, z }
                        end
                    end
                end
            end
            if best then table.insert(opens, best) end
            return best
        end
        do
            local best = OpenSite()
            if best then
                local w = MakeWreck('uel0303', best[1], best[2])
                Check(w ~= nil, 'a wreck lies on the open site')
                local ok = Add('wreck on an open site', 'ueb1101', best[1], best[2], true, true)
                Check(ok == true, 'a power generator may be ordered onto an open site where only a wreck is in the way')
            else
                Note('no open site found for the power generator case')
            end
        end
        -- [PR-42, 12-13] a tree group (a forest) on an open site: a power generator ordered on it
        do
            local best = OpenSite()
            local tg = TreeGroupBp()
            Note('tree group blueprint ' .. tostring(tg))
            if best and tg then
                local pr = CreateProp(Pt(best[1], best[2]), tg)
                WaitTicks(2)
                Check(pr ~= nil, 'a tree group stands on an open site')
                local ok = Add('tree group on an open site', 'ueb1101', best[1], best[2], true, false, pr)
                Check(ok == true, 'a power generator may be ordered into a tree group (the builder clears it)')
            else
                Note('no open site or tree group blueprint for the forest case')
            end
        end
        -- [PR-42, 12-13] an obstructing prop no builder can reclaim: still refused in a Reforged game
        do
            local best = OpenSite()
            local fx = FixedBp()
            Note('unreclaimable obstructing blueprint ' .. tostring(fx))
            if best and fx then
                local pr = CreateProp(Pt(best[1], best[2]), fx)
                WaitTicks(2)
                local ok = Add('unreclaimable prop on an open site', 'ueb1101', best[1], best[2], not Reforged(), false, nil)
                Check(ok == not Reforged(), 'an unreclaimable obstructing prop: refused in a Reforged game, taken in Vanilla (unchanged)')
                if pr then table.insert(fixedProps, pr) end
            else
                Note('no open site or unreclaimable obstructing blueprint: that case skipped')
            end
        end
        return scene
    end

    -- the interface's answer (Callbacks.Wreck2Ack) is waited for, 20 s at most
    local acked = false
    local function Place()
        local s = Scene()
        acked = false
        local list = {}
        for i, t in s.sites do list[i] = { tag = t.tag, id = t.id, pos = t.pos, cursor = t.cursor } end
        Sync.Wreck2Sites = list
        for i = 1, 200 do
            if acked then break end
            WaitTicks(1)
        end
        Check(acked, 'the interface answered for the cursor')
    end

    -- one builder ordered onto each listed site in turn (or all queued at once); returns per site: started, the wrecks
    -- under its footprint at the start, ticks taken
    local function Run(tag, sites, queued, seconds, builder)
        Rich()
        local first = sites[1]
        local bx, bz = first.x + 14, first.z + 6
        local e = Keep(CreateUnitHPR(builder or 'uel0105', W2army, bx, GetTerrainHeight(bx, bz), bz, 0, 0, 0))
        WaitTicks(5)
        Note(string.format('%s: the builder %s may build %s: %s', tag, builder or 'uel0105', first.id, tostring(e:CanBuild(first.id))))
        local res = {}
        local t0 = GetGameTick()
        local function Order(s) IssueBuildMobile({ e }, s.pos, s.id, {}) end
        if queued then for _, s in sites do Order(s) end else Order(sites[1]) end
        WaitTicks(1)
        Note(string.format('%s: the engineer has %d orders', tag, table.getn(e:GetCommandQueue() or {})))
        local n, seen = 0, {}
        for i = 1, seconds * 10 do
            WaitTicks(1)
            if not Alive(e) then break end
            local f = e:GetFocusUnit()
            if f and not seen[f] and IsUnit(f) and EntityCategoryContains(categories.STRUCTURE, f) then
                seen[f] = true
                Keep(f)
                local fp = f:GetPosition()
                local s = nil
                for _, c in sites do if not c.done and VDist2(fp[1], fp[3], c.x, c.z) < 1.1 and f:GetUnitId() == c.id then s = c end end
                if s then
                    s.done = true
                    n = n + 1
                    local under = WrecksUnder(s.id, s.x, s.z)
                    res[s.tag] = { started = true, under = table.getn(under), ticks = GetGameTick() - t0,
                        propGone = s.prop ~= nil and s.prop:BeenDestroyed() }
                    Note(string.format('%s: %s started on "%s" after %d ticks, wrecks under its footprint then %d, its prop gone %s', tag, s.id, s.tag,
                        GetGameTick() - t0, table.getn(under), tostring(s.prop and s.prop:BeenDestroyed())))
                    if not queued and sites[n + 1] then Order(sites[n + 1]) end
                end
            end
            if n == table.getn(sites) then break end
        end
        for _, s in sites do
            if not s.done then
                local p = Alive(e) and e:GetPosition() or { 0, 0, 0 }
                Note(string.format('%s: "%s" not started after %d s; engineer at (%.1f, %.1f), orders %d, reclaiming %s, building %s, wrecks under the site %d',
                    tag, s.tag, seconds, p[1], p[3], table.getn(Alive(e) and e:GetCommandQueue() or {}), tostring(Alive(e) and e:IsUnitState('Reclaiming')),
                    tostring(Alive(e) and e:IsUnitState('Building')), table.getn(WrecksUnder(s.id, s.x, s.z))))
                res[s.tag] = { started = false }
            end
        end
        return res
    end

    local function Order()
        local s = Scene()
        for _, t in s.sites do
            t.done = nil
            local r = Run('order', { t }, false, 90)[t.tag]
            if t.wreck then
                Check(r.started, 'order: the structure is built on "' .. t.tag .. '"')
                if Reforged() then
                    Check(r.started and r.under == 0, 'order: Reforged: the wreck on "' .. t.tag .. '" is reclaimed before the structure starts')
                end
            elseif t.prop then
                Check(r.started, 'order: the structure is built on "' .. t.tag .. '"')
                if Reforged() then
                    Check(r.started and r.propGone, 'order: Reforged: the prop on "' .. t.tag .. '" is cleared before the structure starts')
                else
                    Note('order: Vanilla: the prop on "' .. t.tag .. '" gone when the structure started: ' .. tostring(r.propGone))
                end
            else
                Note('order: "' .. t.tag .. '" (a script order the cursor ' .. (t.cursor and 'takes' or 'refuses') .. '): started ' .. tostring(r.started))
            end
            Clear()
        end
    end

    local function Queue()
        local ms = Markers('Mass', 'ueb1103', 3, used)
        Check(table.getn(ms) == 3, 'queue: three more free mass points (' .. table.getn(ms) .. ')')
        local sites = {}
        for i, m in ms do
            local w = MakeWreck('uel0201', m.x, m.z)
            local p = Pt(m.x, m.z)
            local free = ArmyBrains[W2army]:CanBuildStructureAt('ueb1103', p)
            Check(w ~= nil and free, 'queue: mass point ' .. i .. ' has a wreck and an extractor may be ordered there')
            table.insert(sites, { tag = 'queued wreck ' .. i, id = 'ueb1103', x = m.x, z = m.z, pos = p })
        end
        if table.getn(sites) == 0 then return end
        -- (a support commander this time: engineers, commanders and support commanders share the build task)
        local res = Run('queue', sites, true, 180, 'uel0301')
        local all, clean = true, true
        for _, s in sites do
            if not res[s.tag].started then all = false end
            if res[s.tag].started and res[s.tag].under > 0 then clean = false end
        end
        Check(all, 'queue: all three queued extractors are built')
        if Reforged() then Check(clean, 'queue: Reforged: each wreck reclaimed before its extractor starts') end
        Clear()
    end

    local Parts = {
        place = { Place },
        order = { Order },
        queue = { Queue },
        all = { Place, Order, Queue },
        camp = { Place, Order },
    }
    Callbacks.Wreck2Ack = function(data) acked = true end
    Callbacks.Wreck2Test = function(data)
        W2army = (data and data.army and data.army > 0) and data.army or 1
        if data and data.part == 'camp' and RemoveBuildRestriction then
            -- (an operation's first mission keeps most structures from the player: the three tested let through)
            RemoveBuildRestriction(W2army, categories.ueb1103 + categories.ueb1102 + categories.ueb1101)
            rawset(_G, 'W2near', 3)
        end
        local list = Parts[(data and data.part) or 'all']
        ForkThread(function()
            Note('PR-42 wreck tests, part ' .. tostring(data and data.part) .. ', army ' .. W2army .. ' (' .. tostring(ArmyBrains[W2army].Name) .. '), '
                .. (Reforged() and 'Reforged' or 'Vanilla') .. ' game, tick ' .. GetGameTick())
            if not list then Check(false, 'no part ' .. tostring(data and data.part)) end
            for i, fn in list or {} do
                local done = false
                local th = ForkThread(function() fn() done = true end)
                local waited = 0
                while not done and waited < 12000 do WaitTicks(1) waited = waited + 1 end
                if not done then
                    Check(false, 'step ' .. i .. ' did not finish (an error, see the log)')
                    KillThread(th)
                    Clear()
                end
            end
            Sync.Wreck2Done = W2failed
            LOG('TEST sim done: ' .. W2failed .. ' failed')
        end)
    end
end
