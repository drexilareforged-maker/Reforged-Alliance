-- Reforged AI economy (round 30, 2026-12-30; ours): posts at the outer extractors (r30Posts). Off by default.
--
-- Why. Against M28AI, measured in our logs to 10:00: SCMP_015, 6 games, 40 extractors and 106 engineers lost, 38 and 92 of them with
-- nothing of ours able to reach the killer; SCMP_007, 4 games, 56 and 68 (53 and 58). The killers go in ones to fives: land
-- scouts, light bots, light artillery. Our few units stood at the rally point by the base meanwhile.
--
-- The rule. From `from` to `to` up to `posts` places of our outer extractors, `gap` apart, have `men` light units each, a part `share`
-- of the army's mass at most. They stand on the enemy's side of the points. What comes near and is no more than they can beat
-- they go for, with the next post's help if that is what it takes; from more they step back towards home. When the enemy is at
-- home, or the time is over, they are the army's again. It knows only what the threat map holds (seen, or seen lately).
--
-- The same on every machine: arrays in a fixed order (zones as made, units by id), nothing of the interface is read.

local K = {
    from = 2100, to = 7200,     -- 3:30 to 12:00
    every = 10, plan = 50,      -- ticks between two looks, and between two rounds of filling the posts
    posts = 4, men = 2,
    share = 0.5, keep = 1,      -- this part of the army's mass at most, and so many units stay with it
    least = 45, way = 280, gap = 50,
    see = 55, chase = 80,       -- a raid within this of the post is its own; nobody goes further from the post than chase
    odds = 1.0,                 -- our mass (by health) against theirs
    scout = 0.3,                -- a land scout counts this part of its cost
    fresh = 100,                -- ticks: seen this lately
    threat = 0.6, near = false,
    stand = 7,                  -- this far in front of the zone's middle
    move = 1.4,                 -- a post goes on to a place that matters this many times more
    make = false, makeFrom = 1500, turn = 3,   -- the land factories make the cheapest light unit for posts without men: from 2:30, one order in three
}
local function N(st, k)
    local v = st.L and st.L['r30_' .. k]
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
    local P = st.r30p
    if not P then
        P = { tick = -1000, plan = -1000, list = {}, sent = 0, went = 0, back = 0, lost = 0, helped = 0, places = 0 }
        st.r30p = P
    end
    return P
end

-- (round 48) on small maps with r30_small, on others without r30_onlySmall
local function Here(st)
    if st.r15m and st.r15m.small then return st.L.r30_small and true or false end
    return not st.L.r30_onlySmall
end

local function On(st, tick)
    if not st.L.r30Posts or not st.eco or not st.eco.zones or tick < N(st, 'from') or tick > N(st, 'to') then return false end
    if st.isle and st.isle.on then return false end
    if not Here(st) then return false end
    local Gr = import('/moho64ui/reforged/eco/grow.lua')
    -- (round 48, r30_near: on a small map 250 of home holds their base too, so that danger is always at its most and no post ever
    -- stood on SCMP_013, 4 games, and in half of those on SCMP_016. Here what is really near home counts, eco/live.lua's seen25)
    if N(st, 'near') and st.r15m and st.r15m.small then return (Gr.Threat25(st) or 0) < N(st, 'threat') end
    return (Gr.Threat(st) or 0) < N(st, 'threat')
end

local function Free(p)
    for _, u in ipairs(p.units) do if Ok(u) then u.R20Away = nil end end
    p.units = {}
end

-- the enemy's nearest start, for the side a post stands on
local function Foe(st, x, z)
    local bx, bz, bd
    for _, e in ipairs(st.enemies or {}) do
        if e.x then
            local d = D(x, z, e.x, e.z)
            if not bd or d < bd then bx, bz, bd = e.x, e.z, d end
        end
    end
    return bx or st.gx, bz or st.gz, bd or 9999
end

local function Stand(st, z)
    local ex, ez = Foe(st, z.x, z.z)
    local d = math.max(1, D(z.x, z.z, ex, ez))
    local k = N(st, 'stand')
    return z.x + (ex - z.x) / d * k, z.z + (ez - z.z) / d * k
end

local function Good(st, z)
    if z.home or z.pathable == false or (z.ourMex or 0) < 1 then return false end
    local d = D(z.x, z.z, st.x, st.z)
    return d >= N(st, 'least') and d <= N(st, 'way')
end

-- the places: those we have stay while an extractor of ours is there; new ones by their extractors, the further out the more
local function Places(st, P, tick)
    local keep = {}
    for _, p in ipairs(P.list) do
        if Good(st, p.zone) then p.gone = nil else p.gone = p.gone or tick end
        if p.gone and tick - p.gone > 300 then Free(p) else table.insert(keep, p) end
    end
    P.list = keep
    local function Score(z)
        local _, _, ed = Foe(st, z.x, z.z)
        return z.ourMex * math.min(1.5, D(z.x, z.z, st.x, st.z) / 100) * (ed < 90 and 0.3 or 1)
    end
    for _ = 1, N(st, 'posts') + 1 do
        local best, bs
        for _, z in ipairs(st.eco.zones) do
            if Good(st, z) then
                local near = false
                for _, p in ipairs(P.list) do if D(p.x, p.z, z.x, z.z) < N(st, 'gap') then near = true break end end
                if not near then
                    local s = Score(z)
                    if not bs or s > bs then best, bs = z, s end
                end
            end
        end
        if not best then break end
        local x, z = Stand(st, best)
        if table.getn(P.list) < N(st, 'posts') then
            table.insert(P.list, { zone = best, x = x, z = z, units = {} })
            P.places = P.places + 1
        else
            -- (the base grows outwards: the post that matters least goes on to a place that matters clearly more, its men with it)
            local low, ls
            for _, p in ipairs(P.list) do
                local s = p.gone and 0 or Score(p.zone)
                if not ls or s < ls then low, ls = p, s end
            end
            if bs <= ls * N(st, 'move') or low.state == 'go' then break end
            low.zone, low.x, low.z, low.gone, low.state = best, x, z, nil, nil
            P.moved = (P.moved or 0) + 1
            break
        end
    end
end

local function Fill(st, P)
    local free, all, away = {}, 0, 0
    for _, u in ipairs(st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        if Ok(u) and u:GetFractionComplete() == 1 then
            all = all + Cost(u)
            if u.R20Away == 'post' then away = away + Cost(u)
            elseif not u.R20Away and not u.R15Duel and not u.R19Front and not u.ReforgedGuard and not u.ReforgedHurt and EntityCategoryContains(Light(), u) then
                local x, _, z = u:GetPositionXYZ()
                table.insert(free, { u = u, x = x, z = z, id = Num(u), m = Cost(u) })
            end
        end
    end
    table.sort(free, function(a, b) return a.id < b.id end)
    local left = table.getn(free)
    for n = 1, N(st, 'men') do
        for _, p in ipairs(P.list) do
            if not p.gone and table.getn(p.units) < n and left > N(st, 'keep') then
                local bi, bd
                for i, c in ipairs(free) do
                    if not c.used and away + c.m <= N(st, 'share') * all then
                        local d = D(c.x, c.z, p.x, p.z)
                        if not bd or d < bd then bi, bd = i, d end
                    end
                end
                if not bi then return end
                local c = free[bi]
                c.used, left, away = true, left - 1, away + c.m
                c.u.R20Away = 'post'
                table.insert(p.units, c.u)
                IssueClearCommands({ c.u })
                IssueMove({ c.u }, Go(p.x, p.z))
                p.state = 'stand'
                P.sent = P.sent + 1
            end
        end
    end
end

local function Send(p, m, tick)
    if p.state == 'go' and p.at == m.id and tick - (p.said or -99) < 30 then return end
    p.state, p.at, p.said = 'go', m.id, tick
    IssueClearCommands(p.units)
    if m.tick == p.now and Ok(m.unit) then IssueAttack(p.units, m.unit) end
    IssueAggressiveMove(p.units, Go(m.x, m.z))
end

local function Home(p, x, z, state, tick)
    if p.state == state and tick - (p.said or -99) < 100 then return end
    p.state, p.at, p.said = state, nil, tick
    IssueClearCommands(p.units)
    IssueMove(p.units, Go(x, z))
end

local function Look(st, P, C, tick)
    local T = C.T
    -- what of theirs is about: ground units seen lately
    local foes = {}
    for _, id in ipairs(T.order) do
        local m = T.mem[id]
        if m and m.mobile and not m.naval and (m.land or m.eco) and not m.lost and tick - m.tick <= N(st, 'fresh') then
            table.insert(foes, { m = m, w = m.command and 4000 or ((m.land and ((m.stats and m.stats.mass) or m.land) or 0) * (m.scout and N(st, 'scout') or 1)) })
        end
    end
    for _, p in ipairs(P.list) do
        local alive, mass, sx, sz = {}, 0, 0, 0
        for _, u in ipairs(p.units) do
            if Ok(u) then
                table.insert(alive, u)
                local x, _, z = u:GetPositionXYZ()
                mass, sx, sz = mass + Worth(u), sx + x, sz + z
            else P.lost = P.lost + 1 end
        end
        local n = table.getn(alive)
        p.units, p.mass, p.now, p.used = alive, mass, T.tick, nil
        if n > 0 then p.ux, p.uz = sx / n, sz / n end
        -- the raid: the nearest to the points, and what stands within 30 of it
        local near, nd
        for _, f in ipairs(foes) do
            local d = D(f.m.x, f.m.z, p.zone.x, p.zone.z)
            if d <= N(st, 'see') and (not nd or d < nd) then near, nd = f, d end
        end
        p.raid = nil
        if near then
            local w = 0
            for _, f in ipairs(foes) do if D(f.m.x, f.m.z, near.m.x, near.m.z) <= 30 then w = w + f.w end end
            p.raid = { m = near.m, w = w }
        end
    end
    for _, p in ipairs(P.list) do
        if p.raid and p.units[1] and not p.used then
            local need = p.raid.w * N(st, 'odds')
            local team, sum = { p }, p.mass
            if sum < need then
                -- (the next posts without a raid of their own, the nearest first)
                local others = {}
                for i, q in ipairs(P.list) do
                    if q ~= p and q.units[1] and not q.raid and not q.used then
                        table.insert(others, { q = q, i = i, d = D(q.ux, q.uz, p.raid.m.x, p.raid.m.z) })
                    end
                end
                table.sort(others, function(a, b)
                    if a.d ~= b.d then return a.d < b.d end
                    return a.i < b.i
                end)
                for _, o in ipairs(others) do
                    if sum < need and o.d <= N(st, 'chase') then
                        table.insert(team, o.q)
                        sum = sum + o.q.mass
                    end
                end
            end
            if sum >= need then
                for i, q in ipairs(team) do
                    q.used = true
                    if q.state ~= 'go' then if i == 1 then P.went = P.went + 1 else P.helped = P.helped + 1 end end
                    Send(q, p.raid.m, tick)
                end
            else
                -- (too much for us: towards home, out of its reach, and again when it comes after)
                p.used = true
                local hd = math.max(1, D(p.ux, p.uz, st.x, st.z))
                local step = math.min(hd, 35)
                if p.state ~= 'back' then P.back = P.back + 1 end
                Home(p, p.ux + (st.x - p.ux) / hd * step, p.uz + (st.z - p.uz) / hd * step, 'back', tick)
            end
        end
    end
    for _, p in ipairs(P.list) do
        if p.units[1] and not p.used and (p.state ~= 'stand' or D(p.ux, p.uz, p.x, p.z) > 12) then Home(p, p.x, p.z, 'stand', tick) end
    end
end

-- once a thought of the army (command.lua ThinkV2), before the army is counted
function Step(st, C, tick)
    local P = State(st)
    if tick - P.tick < N(st, 'every') then return end
    P.tick = tick
    if not On(st, tick) then
        if P.list[1] then
            for _, p in ipairs(P.list) do Free(p) end
            P.list = {}
        end
        return
    end
    Look(st, P, C, tick)
    if tick - P.plan >= N(st, 'plan') then
        P.plan = tick
        Places(st, P, tick)
        Fill(st, P)
    end
end

-- a unit for the posts at this factory's turn (ai.lua, before the engineers): the cheapest light fighting unit it can build, or nil.
-- Measured 2026-12-30, SCMP_015: 1 tank and 1 artillery of ours at 5:00, 24 land units of M28AI's at 5:30, the mass store a third to
-- a half full from 2:30 to 5:30: without these the posts had nobody to 6:00
function Make(st, f, orders)
    if not N(st, 'make') or not st.L.r30Posts then return nil end
    local tick = GetGameTick()
    if tick < N(st, 'makeFrom') or tick > N(st, 'to') - 600 or math.mod(orders or 0, N(st, 'turn')) ~= N(st, 'turn') - 1 then return nil end
    if tick >= N(st, 'from') and not On(st, tick) then return nil end
    if st.isle and st.isle.on or not Here(st) then return nil end
    local P = State(st)
    local due = {}
    for _, t in ipairs(P.due or {}) do if tick - t < 400 then table.insert(due, t) end end
    P.due = due
    local have = table.getn(due) + st.brain:GetCurrentUnits(Light())
    if have >= N(st, 'posts') * N(st, 'men') + N(st, 'keep') then return nil end
    P.kinds = P.kinds or {}
    local own = f:GetUnitId()
    local id = P.kinds[own]
    if id == nil then
        id = false
        local bm
        for _, u in ipairs(EntityCategoryGetUnitList(Light())) do
            local bp = GetUnitBlueprintByName and GetUnitBlueprintByName(u) or __blueprints[u]
            local m = bp and bp.Economy and bp.Economy.BuildCostMass
            if m and m > 0 and f:CanBuild(u) and (not bm or m < bm or (m == bm and u < id)) then id, bm = u, m end
        end
        P.kinds[own] = id
    end
    if not id then return nil end
    IssueBuildFactory({ f }, id, 1)
    table.insert(P.due, tick)
    P.made = (P.made or 0) + 1
    return id
end

function Status(st)
    local P = st.r30p
    if not P then return '' end
    local men, at = 0, ''
    for _, p in ipairs(P.list) do
        men = men + table.getn(p.units)
        at = at .. string.format(' %.0f', D(p.x, p.z, st.x, st.z))
    end
    return string.format('; posts %d with %d (sent %d, lost %d, raids met %d, helped %d, stepped back %d, made %d, moved %d; at%s)', table.getn(P.list), men, P.sent, P.lost, P.went, P.helped, P.back, P.made or 0, P.moved or 0, at)
end
