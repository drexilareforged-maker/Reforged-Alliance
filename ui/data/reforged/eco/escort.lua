-- Reforged AI economy (round 49, 2026-12-31; ours): an escort for the engineers that leave the base (r49Escort). Off by default.
--
-- Why. Against M28AI on small maps (SCMP_012, 013, 016), measured in our logs: 7 engineers and 6 to 7 extractors of ours at 5:00 against
-- 14 and more extractors, 4 to 7 free points in the cover all the time. 3 to 6 of 4 to 8 walks a minute were broken off for one to three
-- raiders, and most engineers died to a single land scout or light artillery, which one tank beats.
--
-- The rule. From `from` to `to` each engineer with work `far` or more from home gets one light unit of ours, `most` at a time and no more
-- than `share` of the army's mass. It guards him, goes for what comes near him and is no more than it can beat, and comes back. While it
-- stands by him he does not run from what it can beat (safety.lua asks Holds). When he is home or dead, it is free again. It knows only
-- what the threat map holds (seen, or seen lately).
--
-- The same on every machine: arrays in a fixed order (engineers and units by id), nothing of the interface is read.

local K = {
    from = 1100, to = 6000,     -- 1:50 to 10:00
    every = 10,
    far = 40, most = 5, share = 0.6,
    see = 34, odds = 1.0, fresh = 60, scout = 0.3,
    near = 26,                  -- he holds while it is within this
    home = 100,                 -- ticks without work outside before it is let go
    threat = 0.9,               -- none while their army is at home
    danger = 80,                -- the strength near a place or a way he still goes to while a unit is free for him (safety.lua's limit is 80)
}
local function N(st, k)
    local v = st.L and st.L['r49_' .. k]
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
    local S = st.r49
    if not S then
        S = { tick = -1000, said = 0, list = {}, sent = 0, lost = 0, lostE = 0, went = 0, held = 0, free = 0 }
        st.r49 = S
    end
    return S
end

local function On(st, tick)
    if not st.L.r49Escort or not st.eco or not st.eco.zones or tick < N(st, 'from') or tick > N(st, 'to') then return false end
    if st.isle and st.isle.on then return false end
    if not (st.r15m and st.r15m.small) and not st.L.r49_big then return false end
    return (import('/moho64ui/reforged/eco/grow.lua').Threat25(st) or 0) < N(st, 'threat')
end

local function LetGo(p)
    if Ok(p.e) then p.e.R49Guard = nil end
    if Ok(p.u) then
        p.u.R20Away = nil
        IssueClearCommands({ p.u })
    end
end

local function Guard(p, tick)
    p.state, p.at, p.said = 'guard', nil, tick
    IssueClearCommands({ p.u })
    IssueGuard({ p.u }, p.e)
end

-- the engineers with work outside, or on their way there
local function Outside(st)
    local zones = {}
    for _, z in ipairs(st.eco.zones) do if z.id then zones[z.id] = z end end
    local out, by = {}, {}
    for _, e in ipairs(st.engineers or {}) do
        if Ok(e) and e:GetFractionComplete() == 1 then
            local x, _, z = e:GetPositionXYZ()
            local job = e.EcoJob
            local zone = job and job.zone and zones[job.zone]
            local d = D(x, z, st.x, st.z)
            local g = zone and not zone.home and zone.x and D(zone.x, zone.z, st.x, st.z) or 0
            if g >= N(st, 'far') or (d >= N(st, 'far') and job) then
                local o = { e = e, id = Num(e), x = x, z = z, d = math.max(d, g), gx = g > 0 and zone.x or x, gz = g > 0 and zone.z or z }
                table.insert(out, o)
                by[o.id] = o
            end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out, by
end

-- once a thought of the army (command.lua ThinkV2), before the army is counted
function Step(st, C, tick)
    local S = State(st)
    if tick - S.tick < N(st, 'every') then return end
    S.tick = tick
    if not On(st, tick) then
        for _, p in ipairs(S.list) do LetGo(p) end
        S.list, S.free = {}, 0
        return
    end
    local T = C.T
    local out, by = Outside(st)
    -- the pairs there are
    local keep = {}
    for _, p in ipairs(S.list) do
        if not Ok(p.u) then
            S.lost = S.lost + 1
            if Ok(p.e) then p.e.R49Guard = nil end
        elseif not Ok(p.e) then
            S.lostE = S.lostE + 1
            LetGo(p)
        else
            local o = by[p.id]
            if o then
                p.seen, p.x, p.z = tick, o.x, o.z
                table.insert(keep, p)
            elseif tick - p.seen > N(st, 'home') then LetGo(p)
            else
                local x, _, z = p.e:GetPositionXYZ()
                p.x, p.z = x, z
                table.insert(keep, p)
            end
        end
    end
    S.list = keep
    -- the units that may go
    local free, all, away = {}, 0, 0
    for _, u in ipairs(st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        if Ok(u) and u:GetFractionComplete() == 1 then
            all = all + Cost(u)
            if u.R20Away then away = away + Cost(u)
            elseif not u.R15Duel and not u.R19Front and not u.ReforgedGuard and not u.ReforgedHurt and EntityCategoryContains(Light(), u) then
                local x, _, z = u:GetPositionXYZ()
                table.insert(free, { u = u, x = x, z = z, id = Num(u), m = Cost(u) })
            end
        end
    end
    table.sort(free, function(a, b) return a.id < b.id end)
    local left = table.getn(free)
    for _, o in ipairs(out) do
        if table.getn(S.list) >= N(st, 'most') then break end
        if not o.e.R49Guard then
            local bi, bd
            for i, c in ipairs(free) do
                if not c.used and away + c.m <= N(st, 'share') * all then
                    local d = math.min(D(c.x, c.z, o.x, o.z), D(c.x, c.z, o.gx, o.gz))
                    if not bd or d < bd then bi, bd = i, d end
                end
            end
            if not bi then break end
            local c = free[bi]
            c.used, left, away = true, left - 1, away + c.m
            c.u.R20Away = 'escort'
            o.e.R49Guard = c.u
            local p = { e = o.e, u = c.u, id = o.id, x = o.x, z = o.z, seen = tick }
            Guard(p, tick)
            table.insert(S.list, p)
            S.sent = S.sent + 1
        end
    end
    S.free = left
    -- what of theirs is near them
    local foes = {}
    for _, id in ipairs(T.order) do
        local m = T.mem[id]
        if m and m.mobile and not m.naval and (m.land or m.eco) and not m.lost and tick - m.tick <= N(st, 'fresh') then
            table.insert(foes, { m = m, w = m.command and 4000 or ((m.land and ((m.stats and m.stats.mass) or m.land) or 0) * (m.scout and N(st, 'scout') or 1)) })
        end
    end
    for _, p in ipairs(S.list) do
        local x, _, z = p.u:GetPositionXYZ()
        p.ux, p.uz, p.w = x, z, Worth(p.u)
    end
    for _, p in ipairs(S.list) do
        local near, nd
        for _, f in ipairs(foes) do
            local d = math.min(D(f.m.x, f.m.z, p.x, p.z), D(f.m.x, f.m.z, p.ux, p.uz) + 8)
            if d <= N(st, 'see') and (not nd or d < nd) then near, nd = f, d end
        end
        local go = false
        if near then
            local w, ours = 0, 0
            for _, f in ipairs(foes) do if D(f.m.x, f.m.z, near.m.x, near.m.z) <= 30 then w = w + f.w end end
            for _, q in ipairs(S.list) do if D(q.ux, q.uz, p.ux, p.uz) <= 30 then ours = ours + q.w end end
            go = ours >= w * N(st, 'odds')
        end
        if go then
            local m = near.m
            if p.state ~= 'go' or p.at ~= m.id or tick - p.said >= 30 then
                if p.state ~= 'go' then S.went = S.went + 1 end
                p.state, p.at, p.said = 'go', m.id, tick
                IssueClearCommands({ p.u })
                if m.tick == T.tick and Ok(m.unit) then IssueAttack({ p.u }, m.unit) end
                IssueAggressiveMove({ p.u }, Go(m.x, m.z))
                IssueGuard({ p.u }, p.e)
            end
        elseif p.state ~= 'guard' or (tick - p.said >= 100 and p.u:IsIdleState()) then
            Guard(p, tick)
        end
    end
    if tick - S.said >= 600 then
        S.said = tick
        LOG(string.format('Reforged escort army %d: %d:%02d %d engineers out, %d with an escort (sent %d, lost %d, engineers lost with one %d, went for a raider %d, work held %d, free %d)',
            st.index, math.floor(tick / 600), math.floor(math.mod(tick, 600) / 10), table.getn(out), table.getn(S.list), S.sent, S.lost, S.lostE, S.went, S.held, left))
    end
end

-- does his escort stand by him and beat what is near (safety.lua's strength: mass by health)?
function Holds(st, eng, strength)
    local u = eng.R49Guard
    if not Ok(u) then return false end
    local x, _, z = u:GetPositionXYZ()
    local ex, _, ez = eng:GetPositionXYZ()
    if D(x, z, ex, ez) > N(st, 'near') or Worth(u) < (strength or 0) * N(st, 'odds') then return false end
    local S = State(st)
    S.held = S.held + 1
    return true
end

-- how much strength near a place or on a way still lets him go there (nil: the rule is not at work)
function Limit(st)
    local S = st.r49
    if not S or not On(st, st.tick or 0) or (S.free or 0) < 1 then return nil end
    return N(st, 'danger')
end
