-- Reforged AI: the army's formations (ours, round 20: another formation for another
-- situation; the level flag r20Shape). archive/ai-plans/round-20-fortress.md, sections 8 and 15.
--
-- What pit PB decided (500 fights, 310 walks, 60 units a side): marching in the engine's own 'AttackFormation' by ONE order for
-- the whole way, let go when a tank touches the enemy, traded 1.38 to 1.67 times as well as the plain march; legs of 60, a
-- standing arc and a second order for the artillery were worse, and in narrow ways the shape took 35% longer. So:
--   nobody near               the plain march, twice as fast (measured in games on 2026-12-29)
--   they are 170 ahead        on open land in shape: one order for all; the engine puts the artillery behind the tanks
--   a tank touches the enemy  let go, a plain attack-move; formed up again after 6 s without
--   a narrow way              plain, until it is open again
-- In games it brought nothing (2026-12-29, 27 pairs of own games: 1.03, 95%: 0.95 to 1.11; four against LOUD 0.83; the front as
-- deep at contact as without): off. r20Shape = 'log' gives no orders and logs the plain march by the same rule.
-- Everything goes by the units' order in the list given (entity ids): the same on every PC.

local Dist = VDist2

K = {
    shape = 'AttackFormation',   -- (an unknown name gives no order and no message, sim/commands.cpp)
    least = 8, most = 220,   -- units, for a shape at all (200 a side is the most the pits tried; 440 in shape hardly moved, game xecT1s from 32:09)
    from = 170, fromTicks = 600,   -- none before they are this near: the goal, or a fighter or gun of theirs seen in the last minute. The shape
                        -- walks at about half the plain march's speed (0.6 to 0.9 a second against 1.1 to 1.3, games xecT7, xecT1), and
                        -- the pit gave all of its gain to a shape begun 150 before them, some at 120, none at 90
    touch = 5, clear = 30,   -- a tank has an enemy within its reach + this: let go; within the other: none is begun (game xeF1: 9 of 17
                        -- shapes were begun 1 to 18 s before the next contact)
    touchShare = 0.02,  -- of our mass, the least of theirs that counts as touching (one stray light unit does not break the shape)
    calm = 60,          -- ticks without such an enemy before it forms up again
    leastWay = 60,      -- nearer the goal than this no shape is begun
    there = 25,         -- the goal reached: let go
    group = 64, abreast = 62, behind = 28, wideTwo = 100,   -- larger armies in groups of so many, two side by side where the way is this wide, the rest behind
    look = 60, lookStep = 15, wide = 40, reach = 60, side = 4, lookEvery = 30, narrowFor = 100,
    again = 100, news = 8, newsMost = 150,   -- those who joined get their order by number or by ticks waited, not oftener than `again`
    moved = 25,         -- the goal moved less than this: the shape goes on to the old one
    nearLeast = 45, nearRoot = 4, nearShare = 0.4, tail = 100,   -- who is within this of the middle (45, or 4 x the root of their number) is in the shape; the
                        -- others come after, ordered again every 10 s (panel xeFA: fronts "in shape" 80 to 480 deep, their tail
                        -- still on its way from home and from the factories)
    stuck = 450, stuckGain = 12, stuckFor = 600,   -- (30 s ended 10 of 24 shapes of panel xeGB while they still formed up)
}

local function Ground(x, z) return { x, GetTerrainHeight(x, z), z } end
local function Clock(tick) return string.format('%d:%02d', math.floor(tick / 600), math.mod(math.floor(tick / 10), 60)) end

-- what a type is to the shape, once: its reach against land, whether it is a tank, its mass
local Kinds = {}
local function Kind(u)
    local id = u:GetUnitId()
    local k = Kinds[id]
    if not k then
        local bp = __blueprints[id] or {}
        k = { reach = 0, mass = math.max(10, (bp.Economy or {}).BuildCostMass or 10), speed = (bp.Physics or {}).MaxSpeed or 0 }
        for _, w in (bp.Weapon or {}) do
            if string.find((w.FireTargetLayerCapsTable or {}).Land or '', 'Land') and (w.Damage or 0) > 0 and not w.ManualFire
                and w.RangeCategory ~= 'UWRC_AntiAir' and w.RangeCategory ~= 'UWRC_Countermeasure' and not w.EnabledByEnhancement then
                k.reach = math.max(k.reach, w.MaxRadius or 0)
            end
        end
        k.tank = k.reach > 0 and EntityCategoryContains(categories.DIRECTFIRE - categories.SCOUT, u) or false
        Kinds[id] = k
    end
    return k
end

-- does the enemy touch us: mass of theirs that fights (scouts and engineers do not count) within a tank's reach of us
local function Touches(brain, list, mass, touch)
    local x0, x1, z0, z1, far
    local tanks = {}
    for _, r in list do
        if r.k.tank then
            table.insert(tanks, r)
            if not x0 then x0, x1, z0, z1, far = r.x, r.x, r.z, r.z, r.k.reach else
                x0, x1, z0, z1, far = math.min(x0, r.x), math.max(x1, r.x), math.min(z0, r.z), math.max(z1, r.z), math.max(far, r.k.reach)
            end
        end
    end
    if not x0 then return false end
    local mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
    local pad = far + touch
    local foes = brain:GetUnitsAroundPoint(categories.MOBILE * categories.LAND - categories.SCOUT - categories.ENGINEER + categories.COMMAND + categories.STRUCTURE * categories.DEFENSE,
        Ground(mx, mz), Dist(x0, z0, x1, z1) / 2 + pad, 'Enemy') or {}
    local sum, need = 0, K.touchShare * mass
    for _, f in foes do
        if not f.Dead and not f:BeenDestroyed() then
            local fx, _, fz = f:GetPositionXYZ()
            if fx > x0 - pad and fx < x1 + pad and fz > z0 - pad and fz < z1 + pad then
                for _, r in tanks do
                    if Dist(r.x, r.z, fx, fz) < r.k.reach + touch then
                        sum = sum + Kind(f).mass
                        if sum >= need then return true end
                        break
                    end
                end
            end
        end
    end
    return false
end

-- may land units stand there: dry, and no steeper than they climb
local function Walks(st, x, z)
    if x < 4 or z < 4 or x > st.mapW - 4 or z > st.mapH - 4 then return false end
    if GetSurfaceHeight(x, z) > GetTerrainHeight(x, z) + 0.05 then return false end
    return math.abs(GetTerrainHeight(x + 1, z) - GetTerrainHeight(x - 1, z)) < 1.5 and math.abs(GetTerrainHeight(x, z + 1) - GetTerrainHeight(x, z - 1)) < 1.5
end

-- how wide the land ahead is, at the narrowest of the next 60 of the straight way (looked at every 15; at most twice `reach`)
function Open(st, cx, cz, x, z)
    local d = math.max(1, Dist(cx, cz, x, z))
    local dx, dz = (x - cx) / d, (z - cz) / d
    local least = 2 * K.reach
    for a = K.lookStep, math.min(K.look, d), K.lookStep do
        local px, pz = cx + dx * a, cz + dz * a
        if not Walks(st, px, pz) then return 0 end
        local w = 0
        for _, s in { 1, -1 } do
            for b = K.side, K.reach, K.side do
                if not Walks(st, px - dz * b * s, pz + dx * b * s) then break end
                w = w + K.side
            end
        end
        least = math.min(least, w)
    end
    return least
end

-- the groups of a large army: by type, so that each has its part of the slow ones and all walk equally fast (the engine gives a
-- group 0.85 of its slowest), and in each type by where they stand, across the way and then along it, so that few cross over.
-- (pit PS, 250 units: as one shape it had not formed up in 30 s and took 223 s for 200 of way, plain 129 s)
local function Groups(list, dx, dz, wide)
    local n = table.getn(list)
    local many = math.ceil(n / K.group)
    if many <= 1 then return { { units = list, side = 0, back = 0 } } end
    local cols = wide >= K.wideTwo and 2 or 1
    local rows = math.ceil(many / cols)
    local out = {}
    for c = 1, cols do
        for w = 1, rows do table.insert(out, { units = {}, side = (c - (cols + 1) / 2) * K.abreast, back = (w - 1) * K.behind }) end
    end
    local types, names = {}, {}
    for i, r in list do
        r.i, r.id = i, r.u:GetUnitId()
        r.s, r.a = -r.x * dz + r.z * dx, r.x * dx + r.z * dz
        if not types[r.id] then types[r.id] = {} table.insert(names, r.id) end
        table.insert(types[r.id], r)
    end
    table.sort(names)
    for _, id in names do
        local l = types[id]
        table.sort(l, function(a, b) if a.s ~= b.s then return a.s < b.s end return a.i < b.i end)
        local m = table.getn(l)
        local from = 0
        for c = 1, cols do
            local upto = math.floor(m * c / cols + 0.5)
            local part = {}
            for j = from + 1, upto do table.insert(part, l[j]) end
            table.sort(part, function(a, b) if a.a ~= b.a then return a.a > b.a end return a.i < b.i end)
            local pn = table.getn(part)
            for j, r in part do
                local w = math.min(rows, math.floor((j - 1) * rows / pn) + 1)
                table.insert(out[(c - 1) * rows + w].units, r)
            end
            from = upto
        end
    end
    return out
end

-- are they near enough for a shape: the goal, or what of theirs was seen lately that shoots, ahead of us
local function Near(st, cx, cz, x, z, d, tick)
    if d <= K.from then return true end
    local T = st.cmd and st.cmd.T
    if not T then return false end
    local dx, dz = (x - cx) / d, (z - cz) / d
    for _, id in T.order do
        local m = T.mem[id]
        if not m.air and m.stats and m.stats.dps > 0 and tick - m.tick <= K.fromTicks then
            local ax, az = m.x - cx, m.z - cz
            if ax * dx + az * dz > 0 and Dist(m.x, m.z, cx, cz) <= K.from then return true end
        end
    end
    return false
end

-- how strung out the front is when it meets them: the length along the way, and without the first and last tenth
function Deep(st, state, F, list, cx, cz, x, z, d, tick)
    local dx, dz = (x - cx) / math.max(1, d), (z - cz) / math.max(1, d)
    local a = {}
    for _, r in list do table.insert(a, (r.x - cx) * dx + (r.z - cz) * dz) end
    table.sort(a)
    local n = table.getn(a)
    local k = math.floor(n / 10)
    LOG(string.format('Reforged r20 form army %d: %s they meet (campaign %d, %s%s): %d units, %.0f deep, %.0f without the tenths, %.0f to go', st.index, Clock(tick), (state.n or {}).began or 0,
        F.on and 'on the march' or 'not', F.only and ', plain' or '', n, a[n] - a[1], a[n - k] - a[1 + k], d))
end

-- the orders of the groups
local function Give(st, F, groups, cx, cz, x, z)
    local d = math.max(1, Dist(cx, cz, x, z))
    local dx, dz = (x - cx) / d, (z - cz) / d
    for _, g in groups do
        local all = {}
        for _, r in g.units do
            r.u.R20Form, r.u.R20Late = F.key, nil
            if not F.only then r.u.R19Hold = nil end
            table.insert(all, r.u)
        end
        local back = math.min(g.back, math.max(0, d - 10))
        F.back = math.max(F.back, back + K.behind)
        local gx, gz = x - dz * g.side - dx * back, z + dx * g.side - dz * back
        local at = Ground(math.max(4, math.min(st.mapW - 4, gx)), math.max(4, math.min(st.mapH - 4, gz)))
        if F.only then all = {} end
        if all[1] then IssueClearCommands(all) end
        -- (the heading in degrees, the way the march goes: with 0 the shape walks sideways)
        if all[2] then IssueFormAggressiveMove(all, at, K.shape, math.atan2(dx, dz) * 57.29578)
        elseif all[1] then IssueAggressiveMove(all, at) end
    end
end

-- those far behind (or ahead): to the middle; once near they are in the list of the new ones
local function Tail(F, tail, cx, cz, tick)
    if not tail[1] or (F.tailTick and tick - F.tailTick < K.tail) then return end
    F.tailTick = tick
    local go = {}
    for _, r in tail do
        if r.u.R20Form ~= F.key or r.u:IsIdleState() then
            if not F.only then r.u.R19Hold = nil end
            table.insert(go, r.u)
        end
    end
    if go[1] and not F.only then
        IssueClearCommands(go)
        IssueAggressiveMove(go, Ground(cx, cz))
    end
end

-- the way made towards the goal in the last second, by those of the first order and by those who joined, and what their types can
local function Way(F, list, x, z, tick)
    local w = F.way
    for _, r in list do
        local p = r.u.R20Was
        if p and tick - p[3] <= 30 and tick > p[3] then
            local i = r.u.R20Late and 3 or 0
            w[i + 1] = w[i + 1] + (Dist(p[1], p[2], x, z) - Dist(r.x, r.z, x, z)) * 10 / (tick - p[3])
            w[i + 2], w[i + 3] = w[i + 2] + r.k.speed, w[i + 3] + 1
        end
        r.u.R20Was = { r.x, r.z, tick }
    end
end

local function Let(st, F, tick, why, d)
    F.on = nil
    local w = F.way
    LOG(string.format('Reforged r20 form army %d: %s let go (%s%s) after %d s, %.0f to go; way a second %.2f of %.2f (%d), who joined %.2f of %.2f (%d)', st.index, Clock(tick), why, F.only and ', plain' or '', (tick - F.from) / 10, d,
        w[1] / math.max(1, w[3]), w[2] / math.max(1, w[3]), w[3], w[4] / math.max(1, w[6]), w[5] / math.max(1, w[6]), w[6]))
    if F.only then return nil end
    return 'free'
end

-- the units of a march (campaign.lua Run, fortress.lua) towards x, z; state: any table that lives as long as the march. Gives
-- 'shape' (marching in formation, the orders are given here), 'free' (just let go: the caller gives a plain attack-move), nil
function Step(st, state, units, x, z, fresh, tick)
    local F = state.form
    -- (not asked for 3 s: it did something else in between, a step back or the muster)
    if not F or tick - F.seen > 30 then
        F = { seen = tick }
        state.form = F
    end
    F.seen = tick
    local list, sx, sz, mass = {}, 0, 0, 0
    for _, u in units do
        if not u.Dead and not u:BeenDestroyed() then
            local ux, _, uz = u:GetPositionXYZ()
            local k = Kind(u)
            table.insert(list, { u = u, x = ux, z = uz, k = k })
        end
    end
    local n = table.getn(list)
    if n == 0 then return nil end
    -- (the middle one across and along, not the mean: a long tail does not move it)
    local ax, az = {}, {}
    for i, q in list do ax[i], az[i] = q.x, q.z end
    table.sort(ax)
    table.sort(az)
    local h = math.floor((n + 1) / 2)
    local mx, mz = ax[h], az[h]
    local all, tail, near = list, {}, math.max(K.nearLeast, K.nearRoot * math.sqrt(n))
    list, sx, sz, mass = {}, 0, 0, 0
    for _, q in all do
        if Dist(q.x, q.z, mx, mz) <= near then
            table.insert(list, q)
            sx, sz, mass = sx + q.x, sz + q.z, mass + q.k.mass
        else table.insert(tail, q) end
    end
    n = table.getn(list)
    if n == 0 then return nil end
    local cx, cz = sx / n, sz / n
    local d = Dist(cx, cz, x, z)
    F.only = st.L and st.L.r20Shape == 'log'   -- (everything but the orders: the plain march by the same rule)
    if F.on then Way(F, list, F.x, F.z, tick) end
    if Touches(st.brain, list, mass, F.on and K.touch or K.clear) then
        if not F.met or tick - F.met > 300 then Deep(st, state, F, all, cx, cz, x, z, d, tick) end
        F.met = tick
        F.calm = tick
        if F.on then return Let(st, F, tick, 'contact', d) end
        return nil
    end
    if F.calm and tick - F.calm < K.calm then return nil end
    if n < K.least or n < K.nearShare * table.getn(all) then
        if F.on then return Let(st, F, tick, 'few', d) end
        return nil
    end
    if F.on and fresh and n > K.most then return Let(st, F, tick, 'many', d) end
    if F.on and d < K.there then return Let(st, F, tick, 'there', d) end
    if not F.on and (d < K.leastWay or n > K.most or (F.bar and tick < F.bar) or not Near(st, cx, cz, x, z, d, tick)) then return nil end
    -- (another goal next to the old one, as the buildings of one place fall: the shape goes on)
    if F.on and fresh and Dist(F.x, F.z, x, z) < K.moved then fresh = false end
    -- (the land ahead, every 3 s)
    if fresh or not F.lookTick or tick - F.lookTick >= K.lookEvery then
        F.lookTick, F.open = tick, Open(st, cx, cz, x, z)
    end
    if F.open < K.wide then
        F.bar = tick + K.narrowFor
        if F.on then return Let(st, F, tick, 'narrow', d) end
        return nil
    end
    -- (no nearer in 45 s: the shape is caught somewhere)
    if F.on and not fresh then
        if d < F.gainD - K.stuckGain then F.gainD, F.gainTick = d, tick
        elseif tick - F.gainTick >= K.stuck then
            F.bar = tick + K.stuckFor
            return Let(st, F, tick, 'stuck', d)
        end
    end
    if not F.on or fresh then
        F.key, F.back = tick, 0
        local groups = Groups(list, (x - cx) / math.max(1, d), (z - cz) / math.max(1, d), F.open)
        Give(st, F, groups, cx, cz, x, z)
        F.tailTick = nil
        Tail(F, tail, cx, cz, tick)
        LOG(string.format('Reforged r20 form army %d: %s %s, %d units (%d far off) in %d, %.0f to %.0f,%.0f from %.0f,%.0f, %.0f wide', st.index, Clock(tick),
            F.on and 'a new goal' or 'in shape', n, table.getn(tail), table.getn(groups), d, x, z, cx, cz, F.open))
        if not F.on then F.from, F.way = tick, { 0, 0, 0, 0, 0, 0 } end
        F.on, F.given, F.outTick, F.gainD, F.gainTick, F.x, F.z = true, tick, nil, d, tick, x, z
        return not F.only and 'shape' or nil
    end
    Tail(F, tail, cx, cz, tick)
    -- who is not in it: new, or standing idle on the way (all formed up anew at every wave of new units, 376 units did not get on
    -- at all: game xeF1, 37:00 to 38:33)
    if d > K.leastWay then
        local out = {}
        for _, r in list do
            if r.u.R20Form ~= F.key or (r.u:IsIdleState() and Dist(r.x, r.z, x, z) > F.back + 1.5 * K.abreast) then table.insert(out, r) end
        end
        local m = table.getn(out)
        if m == 0 then F.outTick = nil elseif not F.outTick then F.outTick = tick end
        if m > 0 and tick - F.given >= K.again and (m >= K.news or tick - F.outTick >= K.newsMost) then
            -- (a plain attack-move: with shapes of their own behind the last they came at 0.9 a second for 1.4, and the first were no faster)
            local all = {}
            for _, q in out do
                q.u.R20Form, q.u.R20Late = F.key, true
                if not F.only then q.u.R19Hold = nil end
                table.insert(all, q.u)
            end
            if not F.only then
                IssueClearCommands(all)
                IssueAggressiveMove(all, Ground(F.x, F.z))
            end
            F.given, F.outTick, F.gainD = tick, nil, math.max(F.gainD, d)
        end
    end
    return not F.only and 'shape' or nil
end
