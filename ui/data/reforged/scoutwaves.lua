-- Reforged AI: the land scouts in waves (ours, round 20: scouts go ahead, not all at once but
-- in waves with a small group to protect them; the level flag r20Scout). archive/ai-plans/round-20-fortress.md, section 9.
-- With the flag ai.lua's Pickets hands every land scout to Step here. st.eyes: what was seen and when (written here only).
--
-- Why: ai.lua's posts sent every scout out at once, each alone, to places round home and 200 out; none went to their base, and
-- most campaigns began with "base looked at 0 of 5" (campaign.lua's count: one of ours within 40 of each of five places in 3
-- minutes), so that their army was guessed from their extractors.
--   a wave    2 scouts (4 when many wait), and up to 3 fast tier-1 fighters (tier 2 when there are none) 15 behind them, who set out together; one of three ways (straight, 0.3 of the distance to either
--             side), the one longest unused; the escort waits 110 short of their start, the scouts go round it and look on
--             for a while; the next wave leaves when this one is dead or its sight is a minute old. Each scout finds its way
--             round what is known to shoot (Plan; game xeSa: 13 waves on straight ways all died before their base).
--   by air    when a campaign asks and their base was not looked at, one air scout over the five places, the next 25 s later: a wave
--             on foot takes 100 s to a base 450 away and seldom comes through their army.
--   the rest  one or two with the body, one at the line in front of a point, four round home, up to four at far extractors;
--             who is left waits by the body, in a campaign at the rally point: the next wave.
-- Measured (2026-12-29, 27 pairs of own games on three sets of seeds): 68% of the waves had an escort (the others left with a
-- body under 1,500 or nobody near), it was with them 71% of the time; 17 of 31 campaigns began with 3 places seen, the base's 9 of
-- 32; the exchange was 1.09 of the base's (95%: 0.94 to 1.26), so a gain is not shown.
-- Scouts alone see more for the mass they cost. A count of all of their army seen in 3 minutes (r20Army) changed nothing (18
-- pairs with it and without: 1.01) and was taken out.
-- The siege set's own scouts (u.R15Duel, eco/siege.lua) and the 2:00 scout (R15MScout) are not touched. bpMix: only its pickets
-- are ours, the others go with the army, as ai.lua had it. Every list in id order: the same on every PC.

local Dist = VDist2

K = {
    from = 4800, two = 7200, twoDist = 300,     -- ticks: ours from 8:00, two waves at a time from 12:00 on large maps. (Before, ai.lua's own
                                                -- posts: with ours from the start the army at 6:00 was 0.90 of the base's in 18 pairs,
                                                -- xeTA and xeTB, and as low without a wave before 8:00, xeUA; no campaign begins before 8:00)
    scouts = 2, scoutsMany = 4, many = 6,       -- in a wave; with so many waiting at the rally point (6 and every air scout at once before a
                                                -- campaign looked no better: xeVA8, 24 scouts dead in 3.5 minutes, no place seen)
    escort = 2, escortLate = 3, lateFrom = 6000, escortBody = 1500, escortShare = 0.06, escortFrom = 120,
    gap = 300, old = 600, most = 2400,          -- between two waves; how long a wave looks on; the longest a wave is out
    side = 0.3, ring = 50, placeR = 40, stop = 110,
    behind = 15, lead = 32, catchUp = 20,       -- the scouts wait for an escort this far behind them, until it is this near;
    startWait = 300, wayWait = 200, alone = 150,   -- so long at the start and on the way; not come, they go on alone so long, then wait again
    fear = 25, fearNear = 0.4, replan = 60, airEvery = 250,   -- a cell of 32 costs one step more for every so much of theirs in it, and this share of the next cells'
    fightR = 40, odds = 0.7,                    -- the escort takes what is weaker than this share of itself
    failed = 1800, closed = 1200,               -- two waves lost on a way within this: the way is closed for this long
    soon = 0.6, soonMass = 1800, askEvery = 600, askGap = 150,
    wait = 900, waited = 1200, need = 3, boundNeed = 4, boundFresh = 300, boundR = 30, fails = 3,
    home = 4, homeR = 75, farFrom = 150,
}

local function Ground(x, z) return { x, GetTerrainHeight(x, z), z } end
local function Id(u) return tonumber(u:GetEntityId()) or 0 end
local function Ok(u) return u and not u.Dead and not u:BeenDestroyed() end
local function Pos(u) local x, _, z = u:GetPositionXYZ() return x, z end
local function Clock(t) return string.format('%d:%02d', math.floor(t / 600), math.mod(math.floor(t / 10), 60)) end
local Facts = {}
local function Fact(id)
    local f = Facts[id]
    if not f then
        local bp = __blueprints[id] or {}
        f = { mass = math.max(1, (bp.Economy or {}).BuildCostMass or 1), speed = (bp.Physics or {}).MaxSpeed or 0 }
        Facts[id] = f
    end
    return f
end
local function Mass(u) return Fact(u:GetUnitId()).mass end
local function Live(list)
    local out = {}
    for _, u in list do if Ok(u) then table.insert(out, u) end end
    return out
end
local function Middle(list)
    local x, z, n = 0, 0, table.getn(list)
    if n == 0 then return nil end
    for _, u in list do local a, b = Pos(u) x, z = x + a, z + b end
    return x / n, z / n
end
local function Inside(st, x, z) return math.max(8, math.min(st.mapW - 8, x)), math.max(8, math.min(st.mapH - 8, z)) end

local function Enemy(st)
    local ex, ez, best
    for _, e in st.enemies do
        local d = Dist(e.x, e.z, st.x, st.z)
        if (not best) or d < best then ex, ez, best = e.x, e.z, d end
    end
    return ex, ez, best
end

-- an order to a place, only when it is a new one (6 off the last) or the unit stands idle away from it
local function Go(u, x, z, attack, near)
    local g = u.R20Go
    if g and Dist(g[1], g[2], x, z) < 6 and g[3] == attack then
        if not u:IsIdleState() then return end
        local ux, uz = Pos(u)
        if Dist(ux, uz, x, z) <= (near or 10) then return end
    end
    u.R20Go = { x, z, attack }
    IssueClearCommands({ u })
    if attack then IssueAggressiveMove({ u }, Ground(x, z)) else IssueMove({ u }, Ground(x, z)) end
end

-- the five places of their base (campaign.lua's Know), i = 0 the middle
local function Place(st, ex, ez, i, r)
    if i == 0 then return ex, ez end
    local a = (i - 1) * math.pi / 2
    -- (campaign.lua counts from i * pi / 2, i = 1 to 4: the same four)
    return Inside(st, ex + math.cos(a) * r, ez + math.sin(a) * r)
end

-- ---- the way round what shoots ---------------------------------------------------------------------------------------------
-- cells of threat.lua's map that are under water (looked at once)
local function Wet(st, S, T)
    if S.wet then return S.wet end
    local wet = {}
    for i = 0, T.nx - 1 do
        for k = 0, T.nz - 1 do
            local dry = 0
            for _, o in { { 0.5, 0.5 }, { 0.25, 0.25 }, { 0.75, 0.25 }, { 0.25, 0.75 }, { 0.75, 0.75 } } do
                local x, z = math.min(st.mapW - 2, (i + o[1]) * T.cell), math.min(st.mapH - 2, (k + o[2]) * T.cell)
                if GetSurfaceHeight(x, z) <= GetTerrainHeight(x, z) + 0.05 then dry = dry + 1 end
            end
            wet[i * T.nz + k + 1] = dry < 3
        end
    end
    S.wet = wet
    return wet
end

local Steps = { { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 }, { 1, 1, 1.42 }, { 1, -1, 1.42 }, { -1, 1, 1.42 }, { -1, -1, 1.42 } }
-- the cheapest way from (x, z) to the first reached of the goals { { x, z, key }, ... }: a list of places, and the goal; nil
-- when there is none by land. (at most the map's cells, 1,024 on 1024 x 1024, and one plan a step for a wave)
local function Plan(st, S, T, x, z, goals)
    local nx, nz = T.nx, T.nz
    local wet = Wet(st, S, T)
    local function Cell(a, b) return math.max(0, math.min(nx - 1, math.floor(a / T.cell))), math.max(0, math.min(nz - 1, math.floor(b / T.cell))) end
    local fear = {}
    for _, i in T.hot do
        local v = (T.land[i] or 0) + 2 * (T.guns[i] or 0)
        if v > 0 then
            fear[i] = (fear[i] or 0) + v
            local a, b = math.floor((i - 1) / nz), math.mod(i - 1, nz)
            for _, s in Steps do
                local p, q = a + s[1], b + s[2]
                if p >= 0 and q >= 0 and p < nx and q < nz then
                    local j = p * nz + q + 1
                    fear[j] = (fear[j] or 0) + K.fearNear * v
                end
            end
        end
    end
    local want = {}
    for _, g in goals do
        local a, b = Cell(g[1], g[2])
        local i = a * nz + b + 1
        if not want[i] then want[i] = g end
    end
    -- (a heap; equal costs in the order they were put in)
    local cost, from, done, hk, hs, hv, n, seq = {}, {}, {}, {}, {}, {}, 0, 0
    local function Less(a, b) return hk[a] < hk[b] or (hk[a] == hk[b] and hs[a] < hs[b]) end
    local function Swap(a, b) hk[a], hk[b] = hk[b], hk[a] hs[a], hs[b] = hs[b], hs[a] hv[a], hv[b] = hv[b], hv[a] end
    local function Put(k, v)
        n, seq = n + 1, seq + 1
        hk[n], hs[n], hv[n] = k, seq, v
        local i = n
        while i > 1 do
            local p = math.floor(i / 2)
            if not Less(i, p) then break end
            Swap(i, p)
            i = p
        end
    end
    local function Take()
        local v = hv[1]
        Swap(1, n)
        n = n - 1
        local i = 1
        while true do
            local c = 2 * i
            if c > n then break end
            if c < n and Less(c + 1, c) then c = c + 1 end
            if not Less(c, i) then break end
            Swap(i, c)
            i = c
        end
        return v
    end
    local a, b = Cell(x, z)
    local start = a * nz + b + 1
    cost[start] = 0
    Put(0, start)
    while n > 0 do
        local i = Take()
        if not done[i] then
            done[i] = true
            if want[i] then
                local g = want[i]
                local back = {}
                local j = from[i]
                while j and j ~= start do table.insert(back, j) j = from[j] end
                local way = {}
                -- (every other cell: the units find their own way between)
                for m = table.getn(back), 1, -1 do
                    if math.mod(m, 2) == 1 then
                        j = back[m]
                        table.insert(way, { (math.floor((j - 1) / nz) + 0.5) * T.cell, (math.mod(j - 1, nz) + 0.5) * T.cell })
                    end
                end
                table.insert(way, { g[1], g[2] })
                return way, g
            end
            local p, q = math.floor((i - 1) / nz), math.mod(i - 1, nz)
            for _, s in Steps do
                local u, v = p + s[1], q + s[2]
                if u >= 0 and v >= 0 and u < nx and v < nz then
                    local j = u * nz + v + 1
                    if not done[j] and (not wet[j] or want[j]) then
                        local c = cost[i] + s[3] * (1 + (fear[j] or 0) / K.fear)
                        if (not cost[j]) or c < cost[j] then
                            cost[j], from[j] = c, i
                            Put(c, j)
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- ---- a wave ------------------------------------------------------------------------------------------------------------
-- the middle of way k (1 straight, 2 left, 3 right): dry land, else nearer to the straight one
local function Way(st, k, ex, ez, d)
    local dx, dz = (ex - st.x) / d, (ez - st.z) / d
    local s = k == 2 and -1 or k == 3 and 1 or 0
    for _, f in { 1, 0.66, 0.33, 0 } do
        local o = s * f * K.side * d
        local x, z = Inside(st, st.x + dx * d * 0.5 - dz * o, st.z + dz * d * 0.5 + dx * o)
        if GetSurfaceHeight(x, z) <= GetTerrainHeight(x, z) + 0.05 then return x, z end
    end
    return st.x + dx * d * 0.5, st.z + dz * d * 0.5
end

local function Escort(st, S, C, tick, sx, sz)
    if st.L.r20Escort == false then return {} end
    local P = C.push
    local pool, body = {}, 0
    -- (in a campaign those who are not at the front: the next wave and the home share)
    if P and P.on then for _, u in (C.waiting or {}) do table.insert(pool, u) end end
    for _, u in (C.body or {}) do
        table.insert(pool, u)
        if Ok(u) then body = body + Mass(u) end
    end
    if body < K.escortBody then return {} end
    local list = {}
    local cat = categories.LAND * categories.MOBILE * (categories.TECH1 + categories.TECH2) * categories.DIRECTFIRE - categories.SCOUT - categories.ENGINEER
    for _, u in pool do
        if Ok(u) and not u.R20Away and not u.R19Front and not u.ReforgedGuard and not u.ReforgedHurt and EntityCategoryContains(cat, u) and u:GetHealth() > 0.6 * u:GetMaxHealth() then
            local x, z = Pos(u)
            local d = Dist(x, z, sx, sz)
            if d < K.escortFrom then table.insert(list, { u = u, t = EntityCategoryContains(categories.TECH1, u) and 1 or 2, s = Fact(u:GetUnitId()).speed, d = d, id = Id(u) }) end
        end
    end
    -- (tier 2 only when no tier 1 is left: half the waves of xeVA and xeVB had no escort)
    table.sort(list, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        if a.s ~= b.s then return a.s > b.s end
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local out, mass = {}, 0
    local n = tick >= K.lateFrom and K.escortLate or K.escort
    for _, o in list do
        if table.getn(out) >= n then break end
        local m = Mass(o.u)
        if mass + m <= K.escortShare * body then
            mass = mass + m
            table.insert(out, o.u)
        end
    end
    return out
end

local function Send(st, S, C, scouts, tick, ex, ez, d, what)
    local sx, sz = Middle(scouts)
    local w = { scouts = scouts, from = tick, state = 'out', looked = {}, looks = 0, ids = {}, saw = 0, lost = 0, lostE = 0, kills = {}, goals = {}, skip = {}, far = d, all = 0, with = 0 }
    S.n = S.n + 1
    w.n = S.n
    if what == 'bound' then
        -- (the new line: its middle and what lies behind it, and either side)
        local b = S.bound
        w.bound = b
        for i = 1, 5 do table.insert(w.goals, { b.p[i][1], b.p[i][2], i }) end
    else
        -- (the way longest unused that is not closed)
        local best
        for k = 1, 3 do
            local y = S.ways[k]
            if (not best) or (y.shut <= tick and S.ways[best].shut > tick) or ((y.shut <= tick) == (S.ways[best].shut <= tick) and y.last < S.ways[best].last) then best = k end
        end
        S.ways[best].last = tick
        w.way = best
        local mx, mz = Way(st, best, ex, ez, d)
        w.mid = {}
        for i = 1, table.getn(scouts) do
            w.mid[scouts[i]] = { mx, mz, 'mid' }
        end
        for i = 0, 4 do
            local x, z = Place(st, ex, ez, i, K.ring)
            table.insert(w.goals, { x, z, i })
        end
    end
    for _, u in scouts do
        u.R20Wave, u.R20Go, u.R20Goal, u.R20Plan, u.R20Mid = w.n, nil, nil, nil, nil
    end
    w.escort = Escort(st, S, C, tick, sx, sz)
    for _, u in w.escort do u.R20Away, u.R20Go = 'eyes', nil end
    w.count, w.countE = table.getn(scouts), table.getn(w.escort)
    -- (they set out together)
    if w.escort[1] then
        w.held, w.heldTo = tick, tick + K.startWait
        IssueClearCommands(scouts)
    end
    S.lastSent = tick
    table.insert(S.waves, w)
end

-- the wave is over: its escort back to the army, its scouts to those who wait
local function Over(st, S, w, tick, why)
    for _, u in w.scouts do if Ok(u) then u.R20Wave, u.R20Go = nil, nil end end
    for _, u in w.escort do
        if Ok(u) then
            u.R20Away, u.R20Go = nil, nil
            IssueClearCommands({ u })
            IssueMove({ u }, Ground(st.rx or st.x, st.rz or st.z))
        end
    end
    local kills = 0
    for _, k in w.kills do kills = kills + k end
    if w.way then
        local y = S.ways[w.way]
        if w.looks == 0 and why == 'dead' then
            if y.fail and tick - y.fail <= K.failed then y.shut, y.fail = tick + K.closed, nil else y.fail = tick end
        else y.fail = nil end
    elseif w.bound and w.looks < K.boundNeed then w.bound.fails = w.bound.fails + 1 end
    local A = S.all
    A.waves, A.looks, A.saw, A.lost, A.lostE, A.kills = A.waves + 1, A.looks + w.looks, A.saw + w.saw, A.lost + w.lost, A.lostE + w.lostE, A.kills + kills
    LOG(string.format('Reforged r20 eyes army %d: %s wave %d (%d+%d, %s) %s after %d s, %.0f from their start: %d of 5 places, saw %.0f, lost %.0f of scouts and %.0f of escort, killed %d; in all: %d waves, %d places, saw %.0f, lost %.0f and %.0f, killed %d; %d scouts lost at their posts; the escort with them %.0f%% of the time, at the end %s',
        st.index, Clock(tick), w.n, w.count, w.countE, w.way and ('way ' .. w.way) or 'bound', why, (tick - w.from) / 10, w.close or w.far, w.looks, w.saw, w.lost, w.lostE, kills, A.waves, A.looks, A.saw, A.lost, A.lostE, A.kills, A.lostP,
        100 * w.with / math.max(1, w.all), w.near and 'yes' or 'no'))
end

-- what the escort does: takes what is weaker, goes back from what is stronger, else follows
local function Protect(st, w, near, mx, mz, tick)
    local cx, cz = Middle(w.escort)
    local own = 0
    for i, u in w.escort do own = own + Mass(u) * u:GetHealth() / math.max(1, u:GetMaxHealth()) end
    local sum, foe, fd = 0, nil, nil
    for _, m in near do
        local d = Dist(m.x, m.z, cx, cz)
        if d <= K.fightR then
            if m.stats and m.stats.dps > 0 then sum = sum + Fact(m.uid).mass * (m.hp or 1) end
            if (not fd) or d < fd then foe, fd = m, d end
        end
    end
    if sum > K.odds * own then
        -- (30 back the way it came, for 5 s at least; the scouts go on alone)
        w.back = tick + 50
        w.alone, w.held = tick + 100, nil
        local hx, hz = st.rx or st.x, st.rz or st.z
        local d = math.max(1, Dist(cx, cz, hx, hz))
        for _, u in w.escort do Go(u, cx + (hx - cx) / d * math.min(d, 30), cz + (hz - cz) / d * math.min(d, 30), nil) end
        return
    end
    if w.back and tick < w.back then return end
    local fx, fz = mx, mz
    if w.wait then fx, fz = w.wait[1], w.wait[2] end
    if foe and Dist(foe.x, foe.z, fx, fz) <= K.fightR + 10 then
        for _, u in w.escort do Go(u, foe.x, foe.z, true, 4) end
        return
    end
    -- (15 behind the scouts; at the stop once they have gone in)
    local d = Dist(cx, cz, fx, fz)
    if d > K.behind then
        local f = (d - (w.wait and 0 or K.behind)) / d
        for i, u in w.escort do Go(u, cx + (fx - cx) * f + math.mod(i, 2) * 3, cz + (fz - cz) * f + math.floor(i / 2) * 3, nil) end
    end
end

-- one wave, once a second; true while it lasts
local function Run(st, S, C, w, near, ex, ez, tick)
    local live = Live(w.scouts)
    for _, u in w.scouts do if not Ok(u) and not w[u] then w[u] = true w.lost = w.lost + (u.R20Mass or 0) end end
    for _, u in w.escort do
        if not Ok(u) then if not w[u] then w[u] = true w.lostE = w.lostE + (u.R20Mass or 0) end end
    end
    w.scouts, w.escort = live, Live(w.escort)
    for i, u in w.escort do
        u.R20Mass = Mass(u)
        local s = u.GetStat and u:GetStat('KILLS', 0)
        w.kills[u:GetEntityId()] = (s and s.Value) or 0
    end
    if not live[1] then return false, 'dead' end
    local mx, mz = Middle(live)
    w.danger = false
    -- what it has seen: each unit of theirs once
    for _, u in live do
        u.R20Mass = Mass(u)
        local x, z = Pos(u)
        for _, m in near do
            if not w.danger and m.stats and m.stats.dps > 0 and Dist(m.x, m.z, x, z) <= 70 then w.danger = true end
            if not w.ids[m.id] and Dist(m.x, m.z, x, z) <= 45 then
                w.ids[m.id] = true
                w.saw = w.saw + Fact(m.uid).mass
            end
        end
        if w.bound then
            for i = 1, 5 do
                if not w.looked[i] and Dist(x, z, w.bound.p[i][1], w.bound.p[i][2]) <= K.boundR then w.looked[i] = true w.looks = w.looks + 1 end
            end
        else
            for i = 0, 4 do
                local px, pz = Place(st, ex, ez, i, 45)
                if not w.looked[i] and Dist(x, z, px, pz) <= K.placeR then w.looked[i] = true w.looks = w.looks + 1 end
            end
        end
    end
    if tick - w.from >= K.most then return false, 'long out' end
    if w.state == 'look' and tick - w.lookTick >= K.old then return false, 'back' end
    -- the scouts: not further ahead of the escort than it can follow, until they go in
    local held = false
    if not w.wait and not w.bound and Dist(mx, mz, ex, ez) < K.stop then w.wait = { mx, mz } end
    w.near = false
    if w.escort[1] then
        local cx, cz = Middle(w.escort)
        local gap = Dist(cx, cz, w.wait and w.wait[1] or mx, w.wait and w.wait[2] or mz)
        w.near = gap <= K.lead + 8
        if not w.wait and tick >= (w.alone or 0) then
            if gap > K.lead and not w.held then w.held, w.heldTo = tick, tick + K.wayWait elseif gap < K.catchUp then w.held = nil end
            -- (an escort that does not come is left for a while)
            if w.held and tick > w.heldTo then w.alone, w.held = tick + K.alone, nil end
            held = w.held and not w.danger
        end
    end
    if w.countE > 0 then
        w.all = w.all + 1
        if w.near then w.with = w.with + 1 end
    end
    local q = math.min(Dist(mx, mz, ex, ez), w.close or 100000)
    w.close = q
    local plans = 0
    for i, u in live do
        local x, z = Pos(u)
        local g = u.R20Goal
        local d = g and Dist(x, z, g[1], g[2])
        if g and ((not u.R20Best) or d < u.R20Best - 3 or held) then u.R20Best, u.R20BestTick = d, tick end
        -- (there, or no nearer for a while: the next)
        if g and (d < 14 or (g[3] ~= 'mid' and w.looked[g[3]] and d < 30) or tick - u.R20BestTick > (d < K.placeR and 50 or 200)) then
            if g[3] == 'mid' then u.R20Mid = true else w.skip[g[3]] = true end
            u.R20Goal, u.R20Plan, g = nil, nil, nil
        end
        if held then
            if u.R20Plan then u.R20Plan = nil IssueClearCommands({ u }) end
        elseif C.T and (not u.R20Plan or (tick - u.R20Plan >= K.replan and w.danger) or (u:IsIdleState() and tick - u.R20Plan >= 20)) and plans < 2 then
            -- (two plans a second for a wave; again after 6 s while something of theirs is near)
            local goals = {}
            if w.mid and not u.R20Mid then goals = { w.mid[u] } else
                for _, c in w.goals do
                    local other = w.skip[c[3]]
                    for k, o in live do if k ~= i and o.R20Goal == c and math.mod(k - i, 5) ~= 0 then other = true end end
                    if not other then table.insert(goals, c) end
                end
                if not goals[1] then
                    -- (all seen: round again, to look on)
                    if w.state ~= 'look' then w.state, w.lookTick = 'look', tick end
                    w.skip = {}
                    goals = w.goals
                end
            end
            plans = plans + 1
            local way, to = Plan(st, S, C.T, x, z, goals)
            u.R20Plan = tick
            if way then
                if to ~= g then u.R20Goal, u.R20Best, u.R20BestTick = to, nil, tick end
                IssueClearCommands({ u })
                for _, p in way do IssueMove({ u }, Ground(p[1], p[2])) end
            else
                for _, c in goals do if c[3] == 'mid' then u.R20Mid = true else w.skip[c[3]] = true end end
            end
        end
    end
    if w.escort[1] then Protect(st, w, near, mx, mz, tick) end
    return true
end

-- ---- the others --------------------------------------------------------------------------------------------------------
local function FarPosts(st)
    local far = {}
    for _, m in st.mexes do
        if Ok(m) then
            local x, z = Pos(m)
            local d = Dist(x, z, st.x, st.z)
            if d > K.farFrom then table.insert(far, { x = x, z = z, d = d, id = Id(m) }) end
        end
    end
    table.sort(far, function(a, b)
        if a.d ~= b.d then return a.d > b.d end
        return a.id < b.id
    end)
    local out = {}
    for _, f in far do
        local ok = true
        for _, p in out do if Dist(p.x, p.z, f.x, f.z) < 40 then ok = false break end end
        if ok then table.insert(out, f) end
        if table.getn(out) >= 4 then break end
    end
    return out
end

-- once a second: who is free goes to his post
local function Posts(st, S, C, free, total, ex, ez, tick)
    local hx, hz = st.rx or st.x, st.rz or st.z
    if C.hx then hx, hz = C.hx, C.hz end
    local ax = math.atan2(ez - hz, ex - hx)
    local list = {}
    -- with the body: at its middle, 15 ahead of it on a campaign's march
    local P = C.push
    if not S.midTick or tick - S.midTick >= 30 then
        S.midTick = tick
        local body = Live(C.body or {})
        S.mx, S.mz = Middle(body)
        S.bodyMass = 0
        for _, u in body do S.bodyMass = S.bodyMass + Mass(u) end
    end
    if S.mx then
        local bx, bz = S.mx, S.mz
        if P and P.on and P.obj and not (C.contactTick and tick - C.contactTick < 50) then
            local d = math.max(1, Dist(bx, bz, P.obj.x, P.obj.z))
            bx, bz = bx + (P.obj.x - bx) / d * math.min(d, 15), bz + (P.obj.z - bz) / d * math.min(d, 15)
        end
        table.insert(list, { bx, bz, 14 })
    end
    -- in front of the line of a point (fortress.lua): the artillery's eyes
    local f = st.front
    if f and f.lx and f.state ~= 'drop' then
        table.insert(list, { f.lx + (f.dx or 0) * 15, f.lz + (f.dz or 0) * 15, 10 })
    end
    for _, a in { 0.6, -0.6, 1.9, -1.9 } do table.insert(list, { hx + math.cos(ax + a) * K.homeR, hz + math.sin(ax + a) * K.homeR, 15 }) end
    if total >= 12 then
        if S.mx then table.insert(list, { list[1][1] + 6, list[1][2] + 6, 14 }) end
        if not S.farTick or tick - S.farTick >= 300 then S.farTick, S.far = tick, FarPosts(st) end
        for _, p in S.far do table.insert(list, { p.x, p.z, 15 }) end
    end
    local n = table.getn(list)
    -- (who waits stands by the body while it is no campaign: the escort is taken from it)
    local wx, wz = st.rx or st.x, st.rz or st.z
    if S.mx and not (P and P.on) then wx, wz = S.mx, S.mz end
    for i, u in free do
        local p = list[i]
        if not p then
            local a = (i - n) * 2.4
            p = { wx + math.cos(a) * 9, wz + math.sin(a) * 9, 14 }
        end
        -- (a post that moves, the body's: again only when it is a way off)
        local x, z = Inside(st, p[1], p[2])
        local g = u.R20Go
        if not (g and Dist(g[1], g[2], x, z) < p[3]) then u.R20Go = nil end
        if g and u.R20Go then x, z = g[1], g[2] end
        Go(u, x, z, nil, 15)
    end
end

-- ---- before a campaign ------------------------------------------------------------------------------------------------
-- one air scout over the five places of their base, then home (ai.lua orders only those that stand idle); the next 25 s later
local function Fly(st, S, tick)
    if S.flown and tick - S.flown < K.airEvery then return end
    local ex, ez = Enemy(st)
    local list = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.airScout, false) or {}) do
        if Ok(u) and u:GetFractionComplete() == 1 then table.insert(list, u) end
    end
    if not list[1] then return end
    table.sort(list, function(a, b) return Id(a) < Id(b) end)
    -- (the one that flew longest ago)
    local u
    for _, o in list do if not u or (o.R20Flown or 0) < (u.R20Flown or 0) then u = o end end
    S.flown, u.R20Flown, S.flights = tick, tick, (S.flights or 0) + 1
    IssueClearCommands({ u })
    for k = 0, 4 do
        local x, z = Place(st, ex, ez, math.mod(k + 2 * S.flights, 5), 45)
        IssueMove({ u }, Ground(x, z))
    end
    IssueMove({ u }, Ground(st.x, st.z))
    LOG(string.format('Reforged r20 eyes army %d: %s an air scout over their base, of %d', st.index, Clock(tick), table.getn(list)))
end

-- a campaign is near (the body at 0.6 of what the bar asks) and their base was not looked at: the look begins now. A wave takes
-- 100 s and more to a base 450 away, the campaign waits 90 at most (panel xeSB: 3 of 11 campaigns with 3 places seen)
local function Soon(st, S, C, tick)
    local P = C.push
    if not (P and P.know and not P.on) or P.know.fresh >= K.need or (P.rest and tick < P.rest - 600) then return false end
    local m = 0.9 * (S.bodyMass or 0)
    if m < K.soonMass or m < K.soon * (P.bar or 1.4) * P.know.army then return false end
    if st.L.r20Fly ~= false then Fly(st, S, tick) end
    return true
end

-- ---- what ai.lua and the others call --------------------------------------------------------------------------------------
local function New(st)
    local S = { waves = {}, n = 0, ways = {}, all = { waves = 0, looks = 0, saw = 0, lost = 0, lostE = 0, kills = 0, lostP = 0 } }
    for k = 1, 3 do S.ways[k] = { last = k - 4, shut = 0 } end
    st.eyes = S
    return S
end

-- true when the scouts are ours this time, nil when ai.lua's posts hold
function Step(st)
    local S = st.eyes or New(st)
    local tick = GetGameTick()
    if tick < K.from and not S.bound then return nil end
    if S.tick and tick - S.tick < 10 then return true end
    S.tick = tick
    local ex, ez, d = Enemy(st)
    if not ex then return nil end
    local C = st.cmd or {}
    local scouts = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.landScout, false) or {}) do
        if Ok(u) and u:GetFractionComplete() == 1 and not u.R15MScout and not u.R15Duel then table.insert(scouts, { u = u, id = Id(u) }) end
    end
    table.sort(scouts, function(a, b) return a.id < b.id end)
    for _, u in (S.posted or {}) do if not Ok(u) then S.all.lostP = S.all.lostP + 1 end end
    -- (bp12: 8 are ours, 12 from 11:00; the others go with the army)
    local mine = st.L.bpMix and (tick >= 6600 and 12 or 8) or 1000
    local free, total = {}, 0
    for i, r in scouts do
        local u = r.u
        if i <= mine then
            u.ReforgedArmyScout = nil
            total = total + 1
            if not u.R20Wave then table.insert(free, u) end
        elseif not u.R20Wave then u.ReforgedArmyScout = true end
    end
    -- the waves that are out; what of theirs is in sight now
    local keep = {}
    if S.waves[1] then
        local near = {}
        local T = C.T
        if T then
            for _, id in T.order do
                local m = T.mem[id]
                if m.uid and not m.air and T.tick - m.tick <= 10 and tick - m.tick <= 40 then table.insert(near, m) end
            end
        end
        for _, w in S.waves do
            local on, why = Run(st, S, C, w, near, ex, ez, tick)
            if on then table.insert(keep, w) else
                for _, u in w.scouts do table.insert(free, u) end
                Over(st, S, w, tick, why)
            end
        end
        S.waves = keep
    end
    -- the next one
    local b = S.bound
    if b and tick - b.asked > 100 then S.bound, b = nil, nil end
    if st.landPath and tick >= K.from then
        local out, forBound = 0, false
        for _, w in keep do
            if w.bound then forBound = true elseif w.state == 'out' then out = out + 1 end
        end
        local want = (tick >= K.two and d > K.twoDist) and 2 or 1
        -- (asked for before a campaign: one more, and at once)
        local asked = (S.asked and tick - S.askedLast <= 100) or Soon(st, S, C, tick)
        if S.askSent and tick - S.askSent < K.askEvery then asked = false end
        if asked then want = want + 1 end
        -- (all three ways closed: nobody is sent to die on them)
        local shut = true
        for k = 1, 3 do if S.ways[k].shut <= tick then shut = false end end
        S.shut = shut
        local what
        if b and not forBound and (tick - (b.sent or -1000) >= 100) then what = 'bound'
        elseif not shut and out < want and table.getn(keep) < 3 and (not S.lastSent or tick - S.lastSent >= (asked and K.askGap or K.gap)) then what = 'base' end
        local n = table.getn(free)
        if what and n >= 1 and (n >= K.scouts or asked or b) then
            -- (those who wait come last in the list: they go first)
            local go = {}
            local m = n - 7 >= K.many and K.scoutsMany or K.scouts
            for i = 1, math.min(m, n) do table.insert(go, table.remove(free)) end
            if b then b.sent = tick end
            if asked then S.askSent = tick end
            Send(st, S, C, go, tick, ex, ez, d, what)
        end
    end
    S.posted = free
    Posts(st, S, C, free, total, ex, ez, tick)
    return true
end

-- has the scouts' look been had: what = 'campaign' | 'bound' (then x, z: the new line). true, or true and 'unseen' when it was
-- waited for in vain (then the caller counts all of their army that nobody has seen); false: they are on their way
function Ready(st, what, tick, x, z)
    local S = st.eyes or New(st)
    if not st.landPath then return true, 'unseen' end
    if what == 'bound' then
        local b = S.bound
        if not b or Dist(b.x, b.z, x, z) > 20 then
            local ex, ez = Enemy(st)
            if not ex then return true, 'unseen' end
            local d = math.max(1, Dist(x, z, ex, ez))
            local dx, dz = (ex - x) / d, (ez - z) / d
            b = { x = x, z = z, since = tick, fails = 0, seen = {}, p = {} }
            for i, o in { { 0, 0 }, { 40, 0 }, { 0, -40 }, { 0, 40 }, { 80, 0 } } do
                local px, pz = Inside(st, x + dx * o[1] - dz * o[2], z + dz * o[1] + dx * o[2])
                b.p[i] = { px, pz }
            end
            S.bound = b
        end
        b.asked = tick
        local n = 0
        for i = 1, 5 do
            if (st.brain:GetNumUnitsAroundPoint(categories.ALLUNITS - categories.STRUCTURE, Ground(b.p[i][1], b.p[i][2]), K.boundR, 'Ally') or 0) > 0 then b.seen[i] = tick end
            if b.seen[i] and tick - b.seen[i] <= K.boundFresh then n = n + 1 end
        end
        if n >= K.boundNeed then return true end
        if b.fails >= K.fails or tick - b.since >= K.wait then return true, 'unseen' end
        return false
    end
    local P = st.cmd and st.cmd.push
    local fresh = P and P.know and P.know.fresh or 0
    if fresh >= K.need then S.asked = nil return true end
    -- (a new wait for each attempt: with one of 5 minutes for all, campaigns began long after it with nothing seen; but one waited
    -- out to the end holds for 2 minutes, or a body that is now over the bar and now under it never went)
    if S.vain and tick - S.vain <= K.waited then return true, 'unseen' end
    if not S.asked or tick - S.askedLast > 100 then S.asked = tick end
    S.askedLast = tick
    if st.L.r20Fly ~= false then Fly(st, S, tick) end
    local out = false
    for _, w in S.waves do if w.state == 'out' then out = true end end
    if tick - S.asked >= K.wait or (S.shut and not out) then
        S.vain, S.asked = tick, nil
        LOG(string.format('Reforged r20 eyes army %d: %s a campaign no longer waits for the look (%s)', st.index, Clock(tick), S.shut and 'all ways closed' or 'time'))
        return true, 'unseen'
    end
    return false
end
