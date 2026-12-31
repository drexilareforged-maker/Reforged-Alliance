-- Reforged AI economy (round 41, 2026-12-31; ours): missile defences by the clusters of our buildings (r41Tmd). Off by default.
--
-- Why. SCMP_009 against M28AI, losses to 20:00 read in our logs: a third of the mass lost fell to tactical missiles: ships 125 to 160
-- off the shore at the base's factories, missile launchers on wheels and in the ground at the extractors. The rule for a defence at each
-- cluster (round 11, ai.lua R11Tmd) is the last in eco/defence.lua's list, and those before it have the few hands: begun 0, refused 0
-- in every game; 0 to 4 of 3 to 9 clusters covered by the base's own set.
--
-- The rule. From the first missile thrower of theirs known on (ai.lua R12Tmd says when): the cluster with the most mass not covered
-- gets one, twice as soon where buildings were lost lately; a big one a second and a third. A budget of its own, two at once.
--
-- The same on every machine: units in the brain's own order, sorted by plain numbers.

local K = {
    round = 24, least = 4, value = 1200,    -- a cluster: buildings within this of its first, so many, worth so much mass
    per = 6000, most = 3,                   -- one more for so much mass; at most
    cover = 0.6, coverMin = 16, coverMax = 28,  -- of the defence's own reach
    share = 0.04, floor = 600,              -- of all the mass made; and that much at least
    once = 2, every = 100, rest = 900, age = 2400,
    lost = 3000, near = 40, danger = 80, prio = 12,
    say = 600,
}
local function N(st, k)
    local v = st.L and st.L['r41_' .. k]
    if v == nil then return K[k] end
    return v
end

local function State(st)
    local S = st.r41
    if not S then
        S = { jobs = {}, bad = {}, at = -999, places = {}, known = {}, keys = {}, lost = {}, n = 0, begun = 0, built = 0, failed = 0, clusters = 0, covered = 0, said = 0, have = 0, budget = 0 }
        st.r41 = S
    end
    return S
end

local Reach = {}
local function Cover(st, id)
    local r = Reach[id]
    if not r then
        r = 0
        for _, w in __blueprints[id].Weapon or {} do r = math.max(r, w.MaxRadius or 0) end
        Reach[id] = r
    end
    return math.max(N(st, 'coverMin'), math.min(N(st, 'coverMax'), r * N(st, 'cover')))
end

local function Look(st, A, S)
    if st.tick - S.at < N(st, 'every') then return end
    S.at = st.tick
    local rows, now = {}, {}
    for _, u in (st.brain:GetListOfUnits(categories.STRUCTURE - categories.WALL - st.cats.tmd, false) or {}) do
        if not A.Gone(u) and u:GetFractionComplete() == 1 then
            local x, z = A.PosOf(u)
            local r = { x = x, z = z, m = A.Fact(u:GetUnitId()).mass or 0, id = tonumber(tostring(u:GetEntityId())) or 0 }
            table.insert(rows, r)
            local key = math.floor(x) .. ':' .. math.floor(z)
            now[key] = true
            if not S.known[key] then
                S.known[key] = r
                table.insert(S.keys, key)
            end
        end
    end
    local keep = {}
    for _, key in ipairs(S.keys) do
        if now[key] then
            table.insert(keep, key)
        else
            local r = S.known[key]
            S.known[key] = nil
            table.insert(S.lost, { x = r.x, z = r.z, tick = st.tick })
        end
    end
    S.keys = keep
    while S.lost[1] and st.tick - S.lost[1].tick > N(st, 'lost') do table.remove(S.lost, 1) end
    table.sort(rows, function(a, b) return a.id < b.id end)
    -- the defences: standing or going up, and those on their way
    local tmd, have = {}, 0
    for _, u in (st.brain:GetListOfUnits(st.cats.tmd, false) or {}) do
        if not A.Gone(u) then
            local x, z = A.PosOf(u)
            table.insert(tmd, { x = x, z = z, c = Cover(st, u:GetUnitId()) })
            have = have + (A.Fact(u:GetUnitId()).mass or 0)
        end
    end
    S.have = have
    local out, taken = {}, {}
    local r, n = N(st, 'round'), table.getn(rows)
    S.clusters, S.covered = 0, 0
    for i = 1, n do
        if not taken[i] then
            local a = rows[i]
            local c, sx, sz, m = 0, 0, 0, 0
            for j = i, n do
                local b = rows[j]
                if not taken[j] and math.abs(b.x - a.x) <= r and math.abs(b.z - a.z) <= r and VDist2(a.x, a.z, b.x, b.z) <= r then
                    taken[j] = true
                    c, sx, sz, m = c + 1, sx + b.x, sz + b.z, m + b.m
                end
            end
            if c >= N(st, 'least') and m >= N(st, 'value') then
                local x, z = sx / c, sz / c
                local got = 0
                for _, t in ipairs(tmd) do if VDist2(t.x, t.z, x, z) <= t.c then got = got + 1 end end
                S.clusters = S.clusters + 1
                if got > 0 then S.covered = S.covered + 1 end
                if got < math.min(N(st, 'most'), 1 + math.floor(m / N(st, 'per'))) then
                    local hot = 1
                    for _, l in ipairs(S.lost) do if VDist2(l.x, l.z, x, z) <= N(st, 'near') then hot = 2 break end end
                    table.insert(out, { x = x, z = z, v = m * hot / (1 + 2 * got), nr = i, got = got })
                end
            end
        end
    end
    table.sort(out, function(p, q)
        if p.v ~= q.v then return p.v > q.v end
        return p.nr < q.nr
    end)
    S.places = out
end

local function Leave(st, S, x, z)
    table.insert(S.bad, { x = x, z = z, untilTick = st.tick + N(st, 'rest') })
    if table.getn(S.bad) > 12 then table.remove(S.bad, 1) end
end

local function Say(st, S)
    if st.tick - S.said < N(st, 'say') then return end
    S.said = st.tick
    LOG(string.format('Reforged r41 army %d: %d:%02d: clusters %d, with a missile defence %d; orders %d, built %d, not built %d, under way %d; defences %.0f mass of %.0f',
        st.index, math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), S.clusters, S.covered, S.begun, S.built, S.failed, table.getn(S.jobs), S.have, S.budget))
end

-- eco/defence.lua, the home zone's jobs
function Jobs(st, A, zone, out, DoneOf)
    if not (st.r11 and st.r11.missile) then return end
    local S = State(st)
    Look(st, A, S)
    Say(st, S)
    local kept = {}
    for _, j in ipairs(S.jobs) do
        local e = j.eng
        if not A.Gone(e) and e.EcoJob and e.EcoJob.key == j.key and st.tick - j.tick < N(st, 'age') or st.tick - j.tick < 10 then
            table.insert(kept, j)
        else
            local frac = 0
            for _, u in (st.brain:GetUnitsAroundPoint(st.cats.tmd, A.Ground(j.x, j.z), 3, 'Ally') or {}) do
                if not A.Gone(u) then frac = math.max(frac, u:GetFractionComplete()) end
            end
            if frac >= 1 then S.built = S.built + 1 else
                S.failed = S.failed + 1
                local why = 'engineer dead'
                if not A.Gone(e) then
                    if e.EcoRunUntil and e.EcoRunUntil > st.tick then why = 'ran (safety)'
                    elseif e.EcoJob and e.EcoJob.key ~= j.key then why = 'board gave it ' .. tostring(e.EcoJob.key)
                    elseif e.EcoJob then why = 'too long'
                    else why = 'freed, its order ' .. tostring(e.ReforgedJob and e.ReforgedJob.kind) end
                end
                if S.failed <= 20 then LOG(string.format('Reforged r41 army %d: %d:%02d: not built at %.0f,%.0f after %d s, %.0f%% done: %s', st.index,
                    math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), j.x, j.z, math.floor((st.tick - j.tick) / 10), 100 * frac, why)) end
                -- (begun and left: the same place again at once, not after the rest)
                if frac <= 0 then Leave(st, S, j.px, j.pz) end
            end
        end
    end
    S.jobs = kept
    local function Rec(j)
        return {
            key = j.key, priority = N(st, 'prio'), zone = zone, bp = 5, minTech = 2, x = j.px, z = j.pz, maxEngineers = 1,
            Start = function(st2, A2, eng)
                if not j.new then return false end
                local id = A2.Best(st2, eng, 'tmd')
                if not id then return false end
                local px, pz = A2.FindPlace(st2, id, j.px, j.pz, 0, 3)
                if px and A2.Build(st2, eng, 'r13def', id, px, pz, 500) then
                    table.insert(S.jobs, { key = j.key, x = px, z = pz, px = j.px, pz = j.pz, tick = st2.tick, eng = eng })
                    S.begun = S.begun + 1
                    if S.begun <= 30 then LOG(string.format('Reforged r41 army %d: %d:%02d: %s at %.0f,%.0f, %.0f from home, for buildings worth %.0f', st2.index,
                        math.floor(st2.tick / 600), math.floor(math.mod(st2.tick, 600) / 10), id, px, pz, VDist2(px, pz, st2.x, st2.z), j.v)) end
                    return true
                end
                Leave(st2, S, j.px, j.pz)
                return false
            end,
            Done = function(st2, A2, eng)
                return DoneOf(st2, A2, eng) and not (not A2.Gone(eng) and (eng:IsUnitState('Building') or eng:IsUnitState('Repairing')))
            end,
        }
    end
    local on = table.getn(kept)
    for _, j in ipairs(kept) do table.insert(out, Rec(j)) end
    S.budget = math.max(N(st, 'floor'), N(st, 'share') * (A.AirSee(st).made or 0))
    if on >= N(st, 'once') or S.have + 300 * on >= S.budget then return end
    for _, p in ipairs(S.places) do
        local ok = A.Danger(st, p.x, p.z, 40) <= N(st, 'danger')
        for _, b in ipairs(S.bad) do if b.untilTick > st.tick and VDist2(b.x, b.z, p.x, p.z) < 10 then ok = false end end
        for _, j in ipairs(kept) do if VDist2(j.x, j.z, p.x, p.z) < N(st, 'coverMax') then ok = false end end
        if ok then
            S.n = S.n + 1
            table.insert(out, Rec({ key = 'def:tmd:' .. math.floor(p.x) .. ':' .. math.floor(p.z), px = p.x, pz = p.z, v = p.v, new = true }))
            return
        end
    end
end
