-- Reforged AI economy (round 32, 2026-12-30; ours): small hunting groups at the enemy's outer engineers and extractors (r32Hunt).
-- Off by default.
--
-- Why. Against M28AI, measured in our logs (series I1, 12 games on SCMP_015, 007, 009 to 12:00): level to 4:30, then its engineers go
-- 24 > 65 and its extractors 16 > 36 from 5:00 to 8:00, ours 17 > 34 and 14 > 16. We lose 16 engineers and 7 extractors a game
-- to 10:00; nothing of ours goes for theirs before the army's first raid at 8:20 (it wants a body of 24 units).
--
-- The rule. From `from` to `to` up to `groups` groups of `men` light units each walk from one outer place of the enemy's side to
-- the next, never within `base` of a start of theirs. An engineer or extractor within `see` that nothing stronger than they
-- are guards is attacked; from more than they can beat they walk off, to the place furthest from it. They know only what the
-- threat map holds (seen, or seen lately). After `to` they are the army's.
--
-- The same on every machine: arrays in a fixed order (zones as made, units by id), nothing of the interface is read.

local K = {
    from = 1800, to = 5700,     -- 3:00 to 9:30
    every = 10,
    groups = 3, men = 2,
    share = 0.6, keep = 0,
    base = 55,                  -- this far from their starts at least
    see = 40, fear = 30,        -- prey within `see` of the group; what stands within `fear` of it counts as danger
    odds = 0.9,                 -- their mass (by health) against ours before it is too much
    scout = 0.3, fresh = 80,
    there = 14, again = 900,    -- a place looked at: not again for this long
    make = true, makeFrom = 1200, turn = 3,
}
local function N(st, k)
    local v = st.L and st.L['r32_' .. k]
    if v == nil then return K[k] end
    return v
end

local function D(x, z, x2, z2) return math.sqrt((x - x2) * (x - x2) + (z - z2) * (z - z2)) end
local function Ok(u) return u and not u.Dead and not u:BeenDestroyed() end
local function Num(u) return tonumber(u:GetEntityId()) or 0 end
local function Cost(u)
    local bp = u:GetBlueprint()
    return (bp and bp.Economy and bp.Economy.BuildCostMass) or 0
end
local function Worth(u) return Cost(u) * u:GetHealth() / math.max(1, u:GetMaxHealth()) end
local function Go(x, z) return { x, GetTerrainHeight(x, z), z } end

local light
local function Light()
    light = light or (categories.LAND * categories.MOBILE * categories.TECH1 * categories.DIRECTFIRE - categories.SCOUT - categories.ENGINEER - categories.COMMAND)
    return light
end

local function State(st)
    local H = st.r32h
    if not H then
        H = { tick = -1000, list = {}, looked = {}, sent = 0, lost = 0, prey = 0, ran = 0, seen = 0, made = 0, due = {}, kinds = {} }
        st.r32h = H
    end
    return H
end

local function On(st, tick)
    if not st.L.r32Hunt or not st.eco or not st.eco.zones or tick < N(st, 'from') or tick > N(st, 'to') then return false end
    if st.isle and st.isle.on then return false end
    if st.landPath == false then return false end
    return (import('/moho64ui/reforged/eco/grow.lua').Threat(st) or 0) < 0.8
end

local function Free(g)
    for _, u in ipairs(g.units) do if Ok(u) then u.R20Away = nil end end
    g.units = {}
end

-- the nearest start of theirs to a place, and ours
local function Foe(st, x, z)
    local bd
    for _, e in ipairs(st.enemies or {}) do
        if e.x then
            local d = D(x, z, e.x, e.z)
            if not bd or d < bd then bd = d end
        end
    end
    return bd or 9999
end

-- the next place for a group: their extractors seen there, or points nobody has looked at, nearer their start than ours; away
-- from `bad` when the group runs
local function Goal(st, H, g, tick, bad)
    local best, bs
    for i, z in ipairs(st.eco.zones) do
        if z.pathable ~= false and not z.home and (z.ourMex or 0) < 1 and tick - (H.looked[i] or -9999) >= N(st, 'again') then
            local fd, hd = Foe(st, z.x, z.z), D(z.x, z.z, st.x, st.z)
            if fd >= N(st, 'base') and fd < hd * 1.4 then
                local taken = false
                for _, q in ipairs(H.list) do if q ~= g and q.goal == i then taken = true break end end
                if not taken then
                    local n = z.points and table.getn(z.points) or 1
                    local s = (n + 2 * (z.enemyMex or 0)) / (1 + D(g.x, g.z, z.x, z.z) / 120)
                    for _, f in ipairs(H.foes) do
                        if D(f.m.x, f.m.z, z.x, z.z) < N(st, 'fear') + 10 then s = s / (1 + f.w / math.max(1, g.mass)) end
                    end
                    if bad then
                        local bx, bz = bad.x - g.x, bad.z - g.z
                        if (z.x - g.x) * bx + (z.z - g.z) * bz > 0 then s = s * 0.2 end
                    end
                    if not bs or s > bs then best, bs = i, s end
                end
            end
        end
    end
    return best
end

local function Walk(st, g, tick)
    local z = st.eco.zones[g.goal]
    if not z then return end
    if g.state == 'walk' and g.at == g.goal and tick - (g.said or -99) < 100 then return end
    g.state, g.at, g.said = 'walk', g.goal, tick
    IssueClearCommands(g.units)
    IssueAggressiveMove(g.units, Go(z.x, z.z))
end

local function Look(st, H, C, tick)
    local T = C.T
    local foes, prey = {}, {}
    for _, id in ipairs(T.order) do
        local m = T.mem[id]
        if m and not m.lost and not m.naval then
            local old = m.mobile and tick - m.tick > N(st, 'fresh')
            if not old then
                local w = 0
                if m.command then w = 4000
                elseif m.land then w = ((m.stats and m.stats.mass) or m.land) * (m.hp or 1) * (m.scout and N(st, 'scout') or 1)
                elseif m.guns then w = 1.5 * m.guns end
                if w > 0 then table.insert(foes, { m = m, w = w }) end
                if m.eco and (m.mobile or m.eco < 400) then table.insert(prey, { m = m, id = id }) end
            end
        end
    end
    H.foes = foes
    local keep = {}
    for _, g in ipairs(H.list) do
        local alive, mass, sx, sz = {}, 0, 0, 0
        for _, u in ipairs(g.units) do
            if Ok(u) then
                table.insert(alive, u)
                local x, _, z = u:GetPositionXYZ()
                mass, sx, sz = mass + Worth(u), sx + x, sz + z
            else H.lost = H.lost + 1 end
        end
        g.units, g.mass = alive, mass
        local n = table.getn(alive)
        if n > 0 then
            g.x, g.z = sx / n, sz / n
            table.insert(keep, g)
        end
    end
    H.list = keep
    for _, g in ipairs(H.list) do
        -- the danger by the group: all within `fear` of it (a gun further, its range is longer)
        local w, dx, dz = 0, 0, 0
        for _, f in ipairs(foes) do
            if D(f.m.x, f.m.z, g.x, g.z) <= N(st, 'fear') + (f.m.command and 14 or (f.m.guns and not f.m.land and 8 or 0)) then
                w, dx, dz = w + f.w, dx + f.m.x * f.w, dz + f.m.z * f.w
            end
        end
        if w > g.mass * N(st, 'odds') then
            local bad = { x = dx / w, z = dz / w }
            if g.state ~= 'run' or tick - (g.said or -99) >= 50 then
                if g.state ~= 'run' then H.ran = H.ran + 1 end
                if g.goal then H.looked[g.goal] = tick - N(st, 'again') + 300 end
                g.goal = Goal(st, H, g, tick, bad)
                g.state, g.said, g.at = 'run', tick, nil
                local bd = math.max(1, D(g.x, g.z, bad.x, bad.z))
                IssueClearCommands(g.units)
                IssueMove(g.units, Go(g.x + (g.x - bad.x) / bd * 30, g.z + (g.z - bad.z) / bd * 30))
                local z = g.goal and st.eco.zones[g.goal]
                if z then IssueMove(g.units, Go(z.x, z.z)) else IssueMove(g.units, Go(st.rx or st.x, st.rz or st.z)) end
            end
        else
            local bm, bd
            for _, p in ipairs(prey) do
                local d = D(p.m.x, p.m.z, g.x, g.z) - (p.m.mobile and 12 or 0)
                if d <= N(st, 'see') and Foe(st, p.m.x, p.m.z) >= N(st, 'base') * 0.7 and (not bd or d < bd) then
                    local by = 0
                    for _, f in ipairs(foes) do if D(f.m.x, f.m.z, p.m.x, p.m.z) <= (f.m.command and 40 or 24) then by = by + f.w end end
                    if by <= g.mass * N(st, 'odds') then bm, bd = p, d end
                end
            end
            if bm then
                if g.state ~= 'prey' or g.at ~= bm.id or tick - (g.said or -99) >= 50 then
                    if g.at ~= bm.id then H.prey = H.prey + 1 end
                    g.state, g.at, g.said = 'prey', bm.id, tick
                    IssueClearCommands(g.units)
                    if bm.m.tick == T.tick and Ok(bm.m.unit) then IssueAttack(g.units, bm.m.unit) end
                    IssueAggressiveMove(g.units, Go(bm.m.x, bm.m.z))
                end
            else
                local z = g.goal and st.eco.zones[g.goal]
                if z and D(g.x, g.z, z.x, z.z) <= N(st, 'there') then
                    H.looked[g.goal], H.seen, g.goal = tick, H.seen + 1, nil
                elseif z and tick - (g.since or tick) > 900 then
                    H.looked[g.goal], g.goal = tick, nil   -- (not reached in a minute and a half: another one)
                end
                if not g.goal then
                    g.goal = Goal(st, H, g, tick)
                    g.since = tick
                end
                if g.goal then Walk(st, g, tick)
                elseif g.state ~= 'wait' then
                    g.state = 'wait'
                    H.looked = {}
                end
            end
        end
    end
end

local function Fill(st, H, tick)
    if table.getn(H.list) >= N(st, 'groups') then return end
    local free, all, away = {}, 0, 0
    for _, u in ipairs(st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        if Ok(u) and u:GetFractionComplete() == 1 then
            all = all + Cost(u)
            if u.R20Away then away = away + Cost(u)
            elseif not u.R15Duel and not u.R19Front and not u.ReforgedGuard and not u.ReforgedHurt and EntityCategoryContains(Light(), u) then
                table.insert(free, { u = u, id = Num(u), m = Cost(u) })
            end
        end
    end
    table.sort(free, function(a, b) return a.id < b.id end)
    local n = N(st, 'men')
    if table.getn(free) < n + N(st, 'keep') then return end
    local g, m = { units = {} }, 0
    for i = 1, n do m = m + free[i].m end
    if away + m > N(st, 'share') * all and away > 0 then return end
    local sx, sz = 0, 0
    for i = 1, n do
        local u = free[i].u
        u.R20Away = 'hunt'
        table.insert(g.units, u)
        local x, _, z = u:GetPositionXYZ()
        sx, sz = sx + x, sz + z
    end
    g.x, g.z, g.mass = sx / n, sz / n, m
    table.insert(H.list, g)
    H.sent = H.sent + 1
end

-- once a thought of the army (command.lua ThinkV2), before the army is counted
function Step(st, C, tick)
    local H = State(st)
    if tick - H.tick < N(st, 'every') then return end
    H.tick = tick
    if not On(st, tick) then
        if H.list[1] then
            for _, g in ipairs(H.list) do Free(g) end
            H.list = {}
        end
        return
    end
    Fill(st, H, tick)
    Look(st, H, C, tick)
end

-- a unit for the hunt at this factory's turn (ai.lua, before the engineers): the light fighting unit with the most speed for its
-- mass that it can build, or nil
function Make(st, f, orders)
    if not st.L.r32Hunt or not N(st, 'make') then return nil end
    local tick = GetGameTick()
    if tick < N(st, 'makeFrom') or tick > N(st, 'to') - 900 or math.mod(orders or 0, N(st, 'turn')) ~= N(st, 'turn') - 1 then return nil end
    if tick >= N(st, 'from') and not On(st, tick) then return nil end
    if st.landPath == false or (st.isle and st.isle.on) then return nil end
    local H = State(st)
    local due = {}
    for _, t in ipairs(H.due) do if tick - t < 400 then table.insert(due, t) end end
    H.due = due
    if table.getn(due) + st.brain:GetCurrentUnits(Light()) >= N(st, 'groups') * N(st, 'men') + N(st, 'keep') then return nil end
    local own = f:GetUnitId()
    local id = H.kinds[own]
    if id == nil then
        id = false
        local bv
        for _, u in ipairs(EntityCategoryGetUnitList(Light())) do
            local bp = GetUnitBlueprintByName and GetUnitBlueprintByName(u) or __blueprints[u]
            local m = bp and bp.Economy and bp.Economy.BuildCostMass
            local s = bp and bp.Physics and bp.Physics.MaxSpeed
            if m and m > 0 and s and f:CanBuild(u) then
                local v = s / m
                if not bv or v > bv or (v == bv and u < id) then id, bv = u, v end
            end
        end
        H.kinds[own] = id
    end
    if not id then return nil end
    IssueBuildFactory({ f }, id, 1)
    table.insert(H.due, tick)
    H.made = H.made + 1
    return id
end

function Status(st)
    local H = st.r32h
    if not H then return '' end
    local at = ''
    for _, g in ipairs(H.list) do at = at .. string.format(' %s %.0f', g.state or '-', D(g.x, g.z, st.x, st.z)) end
    return string.format('; hunt %d groups (sent %d, men lost %d, prey %d, ran %d, places seen %d, made %d; at%s)', table.getn(H.list), H.sent, H.lost, H.prey, H.ran, H.seen, H.made, at)
end
