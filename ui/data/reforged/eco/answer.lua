-- Reforged AI economy (round 58, 2026-12-31; ours): a small group answers a raid on our outer extractors (r58Answer). Off by default.
--
-- Why. Measured in our logs from 8:00 to 30:00 (lab: mexlate.py): 5,000 to 6,000 mass of extractors lost a game and army, a fifth of
-- all that is lost, against our own rules, LOUD's AI and M28AI alike. 85 % of what ground units took fell with nothing of ours near,
-- and about half of it to one or two units. The body, 40 to 60 units, was elsewhere, and it is too much for two light bots.
--
-- The rule. An extractor of ours further than `least` from home that is hit, or has a ground unit of theirs within `see`, is a raid.
-- Of the army's own direct-fire units those who are there first go, as many as beat what is seen (`odds` times its mass, two at
-- least), never more than `share` of the army's mass, never one that stands in a fight. They go for the raider, then to the next raid
-- near them, and are the army's again when it is quiet. What is too strong for that share is the body's business, as before.
-- It knows only what the threat map holds (seen lately) and what our own extractors feel.
--
-- The same on every machine: arrays in a fixed order (units by id), nothing of the interface is read.

local K = {
    from = 3000,                -- 5:00
    every = 10, list = 60,      -- ticks between two looks, and between two lists of our extractors
    least = 60, see = 42,
    odds = 1.6, men = 2, most = 8,
    share = 0.2, army = 8,      -- never more of the army's mass away, nor any when the army has fewer units
    teams = 3,
    blind = 90,                 -- an extractor hit by what nobody sees: artillery from 28 to 30 away. So much mass is supposed there
    scout = 0.3, fresh = 80,    -- a land scout counts this part of its cost; ticks: seen this lately
    felt = 60,                  -- ticks a hit counts
    body = 55,                  -- the body is this near: its own business
    far = 1000,                 -- ticks of walking at most
    quiet = 120, stay = 1800,   -- ticks without a raid near them before they go back; and the longest way out
    next = 140,                 -- the next raid is theirs when it is no further than this
    busy = 38,                  -- a unit with an enemy this near stands in a fight
}
local function N(st, k)
    local v = st.L and st.L['r58_' .. k]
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
local function Speed(u)
    local bp = u:GetBlueprint()
    return math.max(0.5, (bp and bp.Physics and bp.Physics.MaxSpeed) or 2)
end
local function Worth(u) return Cost(u) * u:GetHealth() / math.max(1, u:GetMaxHealth()) end
local function Go(x, z) return { x, GetTerrainHeight(x, z), z } end

local men
local function Men()
    men = men or (categories.LAND * categories.MOBILE * categories.DIRECTFIRE - categories.SCOUT - categories.ENGINEER - categories.COMMAND - categories.SUBCOMMANDER - categories.EXPERIMENTAL)
    return men
end

local function State(st)
    local A = st.r58a
    if not A then
        A = { tick = -1000, listed = -1000, mex = {}, teams = {}, raids = 0, answered = 0, sent = 0, lost = 0, met = 0, tooStrong = 0, nobody = 0, back = 0, seen = {} }
        st.r58a = A
    end
    return A
end

local function On(st, tick)
    if not st.L.r58Answer or tick < N(st, 'from') then return false end
    if st.isle and st.isle.on then return false end
    return st.landPath ~= false
end

local function Free(t)
    for _, u in ipairs(t.units) do if Ok(u) and u.R20Away == 'answer' then u.R20Away, u.ReforgedJoin = nil, true end end
    t.units = {}
end

-- our outer extractors, those a ground unit can walk to
local function List(st, A, tick)
    if tick - A.listed < N(st, 'list') then return end
    A.listed = tick
    local old = {}
    for _, e in ipairs(A.mex) do old[e.id] = e end
    local out = {}
    for _, u in ipairs(st.brain:GetListOfUnits(categories.MASSEXTRACTION * categories.STRUCTURE, false) or {}) do
        if Ok(u) and u:GetFractionComplete() == 1 then
            local id = Num(u)
            local e = old[id]
            if not e then
                local x, _, z = u:GetPositionXYZ()
                e = { id = id, u = u, x = x, z = z, hp = u:GetHealth(), hit = -9999, out = D(x, z, st.x, st.z) >= N(st, 'least') }
                -- (the zone it lies in says whether one can walk there)
                local bd
                for _, q in ipairs(st.eco and st.eco.zones or {}) do
                    local d = D(q.x, q.z, x, z)
                    if not bd or d < bd then bd, e.dry = d, q.pathable ~= false end
                end
            end
            if e.out and e.dry ~= false then table.insert(out, e) end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    A.mex = out
end

-- the ground units of theirs seen lately
local function Foes(st, T, tick)
    local foes = {}
    for _, id in ipairs(T.order) do
        local m = T.mem[id]
        if m and m.mobile and not m.naval and m.land and not m.lost and tick - m.tick <= N(st, 'fresh') then
            local w = m.command and 4000 or ((m.stats and m.stats.mass) or m.land) * (m.hp or 1) * (m.scout and N(st, 'scout') or 1)
            table.insert(foes, { m = m, w = w })
        end
    end
    return foes
end

local function Near(foes, x, z, r)
    local w, best, bd = 0, nil, nil
    for _, f in ipairs(foes) do
        local d = D(f.m.x, f.m.z, x, z)
        if d <= r then
            w = w + f.w
            if not bd or d < bd then best, bd = f, d end
        end
    end
    return w, best
end

-- the raids now: extractors hit or with a raider near, those near each other together
local function Raids(st, A, foes, tick)
    local raids = {}
    for _, e in ipairs(A.mex) do
        if Ok(e.u) then
            local hp = e.u:GetHealth()
            if hp < e.hp - 1 then e.hit = tick end
            e.hp = hp
            local w, f = Near(foes, e.x, e.z, N(st, 'see'))
            local hit = tick - e.hit <= N(st, 'felt')
            if f or hit then
                local r
                for _, q in ipairs(raids) do if D(q.x, q.z, e.x, e.z) <= 45 then r = q break end end
                if not r then
                    r = { x = e.x, z = e.z, w = 0 }
                    table.insert(raids, r)
                end
                if f and w > r.w then r.w, r.f = w, f end
                if hit and not f and r.w < N(st, 'blind') then r.w, r.blind = N(st, 'blind'), true end
            end
        end
    end
    return raids
end

local function Send(t, tick)
    local r = t.raid
    local f = r.f and r.f.m
    local x, z = f and f.x or r.x, f and f.z or r.z
    if t.said and tick - t.said < 40 and D(x, z, t.tx, t.tz) < 12 then return end
    t.said, t.tx, t.tz = tick, x, z
    IssueClearCommands(t.units)
    if f and Ok(f.unit) and tick - f.tick <= 10 then IssueAttack(t.units, f.unit) end
    IssueAggressiveMove(t.units, Go(x, z))
end

local function Look(st, A, C, tick)
    local foes = Foes(st, C.T, tick)
    List(st, A, tick)
    local raids = Raids(st, A, foes, tick)
    -- (the army, and what of it is out already)
    local all, away, count, free = 0, 0, 0, {}
    local raider = {}   -- (the body's own raiders, command.lua R12Body: not taken from their raid)
    local R = C.r12 and C.r12.raid
    for _, u in ipairs(R and R.units or {}) do raider[u] = true end
    for _, u in ipairs(st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        if Ok(u) and u:GetFractionComplete() == 1 then
            local m = Cost(u)
            all, count = all + m, count + 1
            if u.R20Away == 'answer' then away = away + m
            elseif not u.R20Away and not u.R15Duel and not u.R19Front and not u.ReforgedGuard and not u.ReforgedHurt and not raider[u] and EntityCategoryContains(Men(), u) then table.insert(free, u) end
        end
    end
    local bx, bz
    if C.body and C.body[1] then
        local n, sx, sz = 0, 0, 0
        for _, u in ipairs(C.body) do
            if Ok(u) then
                local x, _, z = u:GetPositionXYZ()
                n, sx, sz = n + 1, sx + x, sz + z
            end
        end
        if n > 0 then bx, bz = sx / n, sz / n end
    end
    -- the groups out there: the raid each has now
    local keep = {}
    for _, t in ipairs(A.teams) do
        local alive, mass, sx, sz = {}, 0, 0, 0
        for _, u in ipairs(t.units) do
            if Ok(u) then
                local x, _, z = u:GetPositionXYZ()
                table.insert(alive, u)
                mass, sx, sz = mass + Worth(u), sx + x, sz + z
            else A.lost = A.lost + 1 end
        end
        t.units, t.mass, t.raid = alive, mass, nil
        local n = table.getn(alive)
        if n > 0 then
            t.x, t.z = sx / n, sz / n
            local bd
            for _, r in ipairs(raids) do
                if not r.team then
                    local d = D(r.x, r.z, t.x, t.z)
                    if (d <= N(st, 'next') or D(r.x, r.z, t.gx, t.gz) < 60) and (not bd or d < bd) then t.raid, bd = r, d end
                end
            end
            if t.raid then
                t.raid.team = t
                t.gx, t.gz, t.quiet = t.raid.x, t.raid.z, tick
            end
            -- (what is about them where they are: more than they can beat, and they are the body's again at once)
            local about = Near(foes, t.x, t.z, 40)
            if about > 0 and not t.met then
                t.met = true
                A.met = A.met + 1
            end
            local out = about > mass * 1.1 or (t.raid and t.raid.w > mass * 1.1) or tick - t.since > N(st, 'stay')
                or (not t.raid and tick - t.quiet > N(st, 'quiet') and D(t.x, t.z, t.gx, t.gz) < 25) or (not t.raid and tick - t.quiet > N(st, 'far'))
            if out then
                A.back = A.back + 1
                Free(t)
            else
                table.insert(keep, t)
                if t.raid then Send(t, tick) end
            end
        end
    end
    A.teams = keep
    if count < N(st, 'army') then return end
    -- raids nobody goes to
    for _, r in ipairs(raids) do
        if not r.team and table.getn(A.teams) < N(st, 'teams') then
            local key = math.floor(r.x / 40) * 1000 + math.floor(r.z / 40)
            local new = tick - (A.seen[key] or -9999) > 600
            if new then A.raids = A.raids + 1 end
            A.seen[key] = tick
            if not (bx and D(bx, bz, r.x, r.z) <= N(st, 'body')) then
                local need = r.w * N(st, 'odds')
                if away + need > N(st, 'share') * all then
                    if new then A.tooStrong = A.tooStrong + 1 end
                else
                    local list = {}
                    for _, u in ipairs(free) do
                        if u.R20Away == nil then
                            local x, _, z = u:GetPositionXYZ()
                            local t = D(x, z, r.x, r.z) / Speed(u) * 10
                            if t <= N(st, 'far') then table.insert(list, { u = u, t = t, x = x, z = z, id = Num(u) }) end
                        end
                    end
                    table.sort(list, function(a, b)
                        if a.t ~= b.t then return a.t < b.t end
                        return a.id < b.id
                    end)
                    local team, sum, cost = {}, 0, 0
                    for _, c in ipairs(list) do
                        if (sum >= need and table.getn(team) >= N(st, 'men')) or table.getn(team) >= N(st, 'most') then break end
                        local m = Cost(c.u)
                        if away + cost + m <= N(st, 'share') * all and Near(foes, c.x, c.z, N(st, 'busy')) <= 0 then
                            table.insert(team, c.u)
                            sum, cost = sum + Worth(c.u), cost + m
                        end
                    end
                    if sum >= need and table.getn(team) >= N(st, 'men') then
                        for _, u in ipairs(team) do u.R20Away = 'answer' end
                        local t = { units = team, since = tick, quiet = tick, gx = r.x, gz = r.z, raid = r }
                        r.team = t
                        table.insert(A.teams, t)
                        away = away + cost
                        A.answered, A.sent = A.answered + 1, A.sent + table.getn(team)
                        LOG(string.format('Reforged r58 army %d: %d:%02d: a raid at %.0f,%.0f (%.0f from home, %.0f mass%s): %d units with %.0f go, %.0f s away; army %d with %.0f, out %.0f',
                            st.brain:GetArmyIndex(), math.floor(tick / 600), math.floor(math.mod(tick, 600) / 10), r.x, r.z, D(r.x, r.z, st.x, st.z), r.w, r.blind and ', not seen' or '',
                            table.getn(team), sum, (list[1] and list[1].t or 0) / 10, count, all, away))
                        Send(t, tick)
                    elseif new then A.nobody = A.nobody + 1 end
                end
            end
        end
    end
end

-- once a thought of the army (command.lua ThinkV2), before the army is counted
function Step(st, C, tick)
    local A = State(st)
    if tick - A.tick < N(st, 'every') then return end
    A.tick = tick
    if not On(st, tick) then
        if A.teams[1] then
            for _, t in ipairs(A.teams) do Free(t) end
            A.teams = {}
        end
        return
    end
    Look(st, A, C, tick)
end

function Status(st)
    local A = st.r58a
    if not A then return '' end
    local n = 0
    for _, t in ipairs(A.teams) do n = n + table.getn(t.units) end
    return string.format('; raids on extractors %d, answered %d (%d units, met %d, lost %d, back %d), too strong %d, nobody %d; out now %d', A.raids, A.answered, A.sent, A.met, A.lost, A.back, A.tooStrong, A.nobody, n)
end
