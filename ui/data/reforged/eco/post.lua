-- Reforged AI economy (round 27, 2026-12-30; ours): factories on rich empty ground far from home (r27Post), and extractors and
-- hands before extractor upgrades while such ground lies free (r27Spread). Both off by default.
--
-- Why. SCMP_009 against M28AI, four seeds, measured in our logs: 25 of our extractors stood at 8:00 to its 44, 41 engineers to 62.
-- Every engineer of ours was made at home and walked 60 to 150 s to each point; from 6:00 to 7:00 45% of the mass went into
-- extractor upgrades (900 mass for 4 a second) and 4% into new extractors (36 for 2 a second), with 30 points free on our side.
--
-- r27Post: two engineers go to the place with the most free points round it (kReach), far from home (far) and nearer us than any
-- enemy, and build a land factory there; it makes the engineers for the points round it first, then units like any other. Three
-- such places at most, one begun every `gap` ticks. A part-built one is gone on with; a place lost or in danger is left for a while.
-- Jobs come by eco/factories.lua's Jobs (the home zone's), the engineers by its WantEngineer.
--
-- The same on every machine: no table is walked in an order of its own, nothing of the interface is read.

local K = {
    at = 1800, from = 8,        -- the first one from this tick and this many engineers
    gap = 400, most = 3,        -- ticks between two, how many in all
    crew = 2,                   -- engineers sent to each
    least = 5, reach = 90,      -- free points round the place at least, and how far round
    far = 110, apart = 110,     -- from home, from each other and from any factory of ours
    way = 60,                   -- this much more way costs one point's worth
    late = 2400,                -- not standing after this long: given up
    rest = 1800,                -- a place given up or lost: not again for this long
    near = 120, per = 3,        -- the factory's engineers: one to so many free points this near
    made = 10,                  -- and this many at most
    until_ = 9000,              -- no new one after 15:00
    -- r27Spread
    open = 8, openFrom = 1500, openTo = 6000, openStore = 0.5,   -- an extractor goes up only with fewer free points, or the store so full
    hands0 = 6, handsPer = 0.6, handsMost = 55,                  -- engineers wanted: with the points standing and free
}
local function N(st, k)
    local v = st.L and st.L['r27_' .. k]
    if v == nil then return K[k] end
    return v
end

local function D(x, z, x2, z2) return math.sqrt((x - x2) * (x - x2) + (z - z2) * (z - z2)) end

local function State(st)
    st.eco = st.eco or {}
    local P = st.eco.post
    if not P then
        P = { list = {}, rest = {}, nextTick = 0, lookTick = -1000, begun = 0, stood = 0, lost = 0, made = 0, held = 0 }
        st.eco.post = P
    end
    return P
end

local function Small(st) return (st.r15m and st.r15m.small) and true or false end

-- free points of a zone an engineer of ours may take: nearer us than any enemy start, no enemy seen there, nobody ran from it lately
local function Safe(st, z)
    if z.pathable == false or z.ownership == 'theirs' or z.enemyCombat or (z.danger or 0) > 80 then return false end
    if z.lastRunTick and st.tick - z.lastRunTick < 300 then return false end
    local d = D(z.x, z.z, st.x, st.z)
    for _, e in ipairs(st.enemies or {}) do
        if e.x and D(z.x, z.z, e.x, e.z) < d then return false end
    end
    return true
end

local function Look(st, P)
    if st.tick - P.lookTick < 20 then return end
    P.lookTick = st.tick
    P.zones, P.open = {}, 0
    for _, z in ipairs(st.eco.zones or {}) do
        local n = table.getn(z.empty or {})
        if n > 0 and Safe(st, z) then
            table.insert(P.zones, { z = z, x = z.x, y = z.z, n = n })
            P.open = P.open + n
        end
    end
end

local function OpenRound(P, x, z, reach)
    local n = 0
    for _, o in ipairs(P.zones or {}) do
        if D(o.x, o.y, x, z) <= reach then n = n + o.n end
    end
    return n
end

-- free points on our side of the map now
function Open(st)
    if not (st.eco and st.eco.zonesReady) then return 0 end
    local P = State(st)
    Look(st, P)
    return P.open
end

-- the land factory standing or begun at the place
local function At(st, A, p)
    if p.f and not A.Gone(p.f) then return p.f end
    p.f = nil
    for _, u in (st.brain:GetUnitsAroundPoint(categories.FACTORY * categories.STRUCTURE * categories.LAND, A.Ground(p.x, p.z), 6, 'Ally') or {}) do
        if not A.Gone(u) and u:GetAIBrain() == st.brain then
            p.f = u
            return u
        end
    end
    return nil
end

local function Pick(st, A, P)
    local best, score
    for _, o in ipairs(P.zones or {}) do
        local z = o.z
        local d = D(o.x, o.y, st.x, st.z)
        if not z.home and d >= N(st, 'far') and not (P.rest[z.id] and P.rest[z.id] > st.tick) then
            local free = true
            for _, p in ipairs(P.list) do
                if D(p.x, p.z, o.x, o.y) < N(st, 'apart') then free = false end
            end
            if free then
                for _, f in (st.factories or {}) do
                    if not A.Gone(f) then
                        local x, y = A.PosOf(f)
                        if D(x, y, o.x, o.y) < N(st, 'apart') then free = false end
                    end
                end
            end
            local n = free and OpenRound(P, o.x, o.y, N(st, 'reach')) or 0
            if n >= N(st, 'least') then
                local s = n - d / N(st, 'way')
                if not score or s > score then best, score = z, s end
            end
        end
    end
    return best
end

local function Drop(st, P, i, why)
    local p = P.list[i]
    P.rest[p.zone] = st.tick + N(st, 'rest')
    P.lost = P.lost + 1
    LOG(string.format('Reforged eco post army %d: %d:%02d given up at %.0f,%.0f: %s', st.index or 0, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), p.x, p.z, why))
    table.remove(P.list, i)
end

local function Type1(st, A, eng)
    for _, id in (A.Choices(st, eng, 'landFactory') or {}) do
        if A.Fact(id).tech <= 1 then return id end
    end
    return nil
end

local function Start(st, A, eng, p)
    if A.Gone(eng) then return false end
    local f = At(st, A, p)
    if f then
        if f:GetFractionComplete() >= 1 then return false end
        IssueClearCommands({ eng })
        IssueRepair({ eng }, f)
        eng.EcoPost = st.tick
        return true
    end
    local b = p.builder
    if b and b ~= eng and not A.Gone(b) and b.EcoJob and b.EcoJob.key == p.key then
        IssueClearCommands({ eng })
        IssueGuard({ eng }, b)
        eng.EcoPost = st.tick
        return true
    end
    local id = Type1(st, A, eng)
    if not id then return false end
    if not p.id then
        local x, z = A.FindPlace(st, id, p.x, p.z, 0, 10)
        if not x then return false end
        p.x, p.z, p.id = x, z, id
    end
    if not A.Build(st, eng, 'factory', id, p.x, p.z, N(st, 'late')) then return false end
    p.builder = eng
    eng.EcoPost = st.tick
    return true
end

local function Done(st, A, eng, p)
    if A.Gone(eng) then return true end
    if p.off then return true end
    local f = At(st, A, p)
    if f and f:GetFractionComplete() >= 1 then return true end
    return st.tick - (eng.EcoPost or 0) >= 50 and eng:IsIdleState()
end

-- (from eco/factories.lua's Jobs, the home zone's)
function Jobs(st, A, home, out)
    if not (st.eco and st.eco.zonesReady) or Small(st) or st.landPath == false then return end
    local P = State(st)
    Look(st, P)
    for i = table.getn(P.list), 1, -1 do
        local p = P.list[i]
        local f = At(st, A, p)
        local whole = f and f:GetFractionComplete() >= 1
        if whole and not p.stood then
            p.stood = st.tick
            P.stood = P.stood + 1
            LOG(string.format('Reforged eco post army %d: %d:%02d a factory stands at %.0f,%.0f, %.0f from home, %d free points round it', st.index or 0,
                math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), p.x, p.z, D(p.x, p.z, st.x, st.z), OpenRound(P, p.x, p.z, N(st, 'near'))))
        elseif p.stood and not f then
            Drop(st, P, i, 'lost')
        elseif not p.stood and st.tick - p.since > N(st, 'late') then
            p.off = true
            Drop(st, P, i, 'too long')
        elseif not p.stood then
            local z
            for _, q in ipairs(st.eco.zones or {}) do
                if q.id == p.zone then z = q break end
            end
            if not z or not Safe(st, z) then
                p.off = true
                Drop(st, P, i, 'danger')
            end
        end
    end
    local eng = st.eco.live and st.eco.live.engAll or 0
    if st.tick >= math.max(N(st, 'at'), P.nextTick) and st.tick <= N(st, 'until_') and eng >= N(st, 'from') and P.begun < 12 and table.getn(P.list) < N(st, 'most') then
        P.nextTick = st.tick + 50
        local waiting
        for _, p in ipairs(P.list) do
            if not p.stood and st.tick - p.since < N(st, 'gap') then waiting = true end
        end
        local z = not waiting and Pick(st, A, P)
        if z then
            P.begun = P.begun + 1
            P.nextTick = st.tick + N(st, 'gap')
            local p = { zone = z.id, x = z.x, z = z.z, since = st.tick, key = 'post:' .. z.id .. ':' .. P.begun, made = 0 }
            p.Start = function(st2, A2, e) return Start(st2, A2, e, p) end
            p.Done = function(st2, A2, e) return Done(st2, A2, e, p) end
            table.insert(P.list, p)
        end
    end
    for _, p in ipairs(P.list) do
        if not p.stood then
            table.insert(out, { key = p.key, priority = 11, zone = home, bp = 5 * N(st, 'crew'), minTech = 1, x = p.x, z = p.z, maxEngineers = N(st, 'crew'), Start = p.Start, Done = p.Done })
        end
    end
end

-- (from eco/factories.lua's WantEngineer) does this factory make an engineer for the free points round it?
function Wants(st, A, factory)
    local P = st.eco and st.eco.post
    if not P then return false end
    for _, p in ipairs(P.list) do
        if p.f == factory and p.stood then
            if p.made >= N(st, 'made') then return false end
            Look(st, P)
            local open = OpenRound(P, p.x, p.z, N(st, 'near'))
            if open < 1 then return false end
            local n = 0
            for _, e in (st.engineers or {}) do
                if not A.Gone(e) and e ~= st.acu then
                    local x, z = A.PosOf(e)
                    if D(x, z, p.x, p.z) <= N(st, 'near') then n = n + 1 end
                end
            end
            return n * N(st, 'per') < open, p
        end
    end
    return false
end

function Made(st, p)
    p.made = p.made + 1
    State(st).made = State(st).made + 1
end

-- (from eco/board.lua's R12Count) the extractor share's room for the engineers made out there
function Room(st)
    local P = st.eco and st.eco.post
    if not P then return 0 end
    local n = 0
    for _, p in ipairs(P.list) do
        if p.stood then n = n + math.min(p.made, 6) end
    end
    return n
end

-- r27Spread (from eco/grow.lua): no extractor goes up while many points lie free on our side
function HoldUp(st)
    if Small(st) or st.tick < N(st, 'openFrom') or st.tick > N(st, 'openTo') or (st.massRatio or 0) >= N(st, 'openStore') then return false end
    if Open(st) < N(st, 'open') then return false end
    local P = State(st)
    P.held = P.held + 1
    return true
end

-- r27Spread: the engineers wanted for the points
function Hands(st)
    if Small(st) or st.tick < N(st, 'openFrom') or st.tick > N(st, 'openTo') then return 0 end
    local own = 0
    for _, z in ipairs(st.eco and st.eco.zones or {}) do own = own + (z.ourMex or 0) end
    return math.min(N(st, 'handsMost'), N(st, 'hands0') + N(st, 'handsPer') * (own + Open(st)))
end

function Status(st)
    local P = st.eco and st.eco.post
    if not P then return '' end
    return string.format('; posts begun %d, stood %d, given up or lost %d, engineers made there %d; free points on our side %d; upgrades held for them %d', P.begun, P.stood, P.lost, P.made, P.open or 0, P.held)
end
