-- Reforged AI economy (round 40, 2026-12-31; ours): what a mass pays back, and where (r40Pay, r40Store). Off by default.
--
-- Why. Against M28AI, eight games to 35:00 on SCMP_009 and 001, read in our logs: level to 10:00 (income 133 to 170), then 153 to 239 at
-- 15:00 and 174 to 405 at 20:00. Two reasons stood in the books:
--   * it began 80 to 175 mass storages a game beside its extractors from 9:00 on, we 1 to 21, and never more than 14 of ours gave a
--     bonus at one time: a storage had to wait for room beside the upgrades, which take all there is; and the places at an
--     extractor's corners were counted as touching it (the engine joins sides only), so 200 mass went into nothing;
--   * every tier-1 extractor went up before any tier-2 one, wherever it stood: 28 tier-2 ones a game were lost from 12:00 to 30:00,
--     two thirds to nine tenths of them more than 200 from home, built again, taken up again and lost again (17,000 mass in ten minutes), and
--     2 extractors stood at tier 3 at 25:00 (its 14).
--
-- The rule. Everything that makes mass is weighed the same way: what it earns in the next ten minutes for what it costs. A place where
-- extractors were lost lately earns for a shorter time: Life(). The best comes first: a step up, or a storage beside a tier-2 or
-- tier-3 extractor. Nothing is begun that does not earn its cost.
--
-- The same on every machine: lists in their own order, plain arithmetic, nothing of the interface is read.

local K = {
    span = 600,                 -- seconds a thing is counted to earn
    back = 3600,                -- losses of so many ticks count
    reach = 200,                -- and this far round, less with the distance
    hard = 0.65,                -- span / (1 + hard * lost per standing one)
    least = 1.0,                -- what it must earn for its cost
    side = 0.125,               -- a storage's part of an extractor's mass
    every = 30,                 -- the storages planned anew so often
    plans = 10,                 -- at most so many at a time
    per = 20,                   -- one for so much income, and one
    free = 50,                  -- of them, one for so much income and one ask for no room beside the steps up (first check game: 106 of 107
                                -- askings refused, 21 built by 16:00 with 87 places open)
    old = 900,                  -- a plan nobody began is dropped
    wait = 600,                 -- the steps up wait for a storage job this long at most
    draw = 8,                   -- mass a second one asks (grow.lua's Room)
    bp = 10,                    -- two tier-1 engineers
    prio = 41,                  -- after the helpers on the steps up (40)
    hold = 300,
    say = 600,
}
local function N(st, k)
    local v = st.L and st.L['r40_' .. k]
    if v == nil then return K[k] end
    return v
end

local function State(st)
    local P = st.eco.pay
    if not P then
        P = { known = {}, keys = {}, lost = {}, life = {}, lifeTick = -999, plans = {}, planTick = -999, said = 0, held = 0, noRoom = 0, begun = 0,
            built = 0, nLost = 0, upV = 0, upT = 0, storeV = 0, sides = 0, open = 0, ups = { 0, 0 } }
        st.eco.pay = P
    end
    return P
end

function On(st) return st.L.r40Pay and st.eco and true or false end
function Stores(st) return st.L.r40Store and st.eco and true or false end

-- ---------------------------------------------------------------------------------------------------------------
-- the extractors lost, and how long one lives where

local function Losses(st, list)
    local P, tick = State(st), st.tick
    for _, c in ipairs(list) do
        local k = P.known[c.key]
        if not k then
            k = { key = c.key, x = c.x, z = c.z }
            P.known[c.key] = k
            table.insert(P.keys, k)
        end
        k.tick = tick
    end
    -- (three seconds: a step up that ends takes the old one away before the new one is in the list)
    local keep = {}
    for _, k in ipairs(P.keys) do
        if tick - k.tick > 30 then
            P.known[k.key] = nil
            table.insert(P.lost, { x = k.x, z = k.z, tick = k.tick })
            P.nLost = P.nLost + 1
        else
            table.insert(keep, k)
        end
    end
    P.keys = keep
    while P.lost[1] and tick - P.lost[1].tick > N(st, 'back') do table.remove(P.lost, 1) end
end

-- seconds an extractor at this place earns within the span
function Life(st, key, x, z)
    local P = State(st)
    if st.tick - P.lifeTick >= 50 then P.life, P.lifeTick = {}, st.tick end
    local v = P.life[key]
    if v then return v end
    local span = N(st, 'span')
    if not P.lost[1] then
        v = span
    else
        local r = N(st, 'reach')
        local lost, here = 0, 1
        for _, l in ipairs(P.lost) do
            local d = VDist2(x, z, l.x, l.z)
            if d < r then lost = lost + 1 - d / r end
        end
        if lost > 0 then
            for _, k in ipairs(P.keys) do
                local d = VDist2(x, z, k.x, k.z)
                if d < r and k.key ~= key then here = here + 1 - d / r end
            end
        end
        v = span / (1 + N(st, 'hard') * lost / here)
    end
    P.life[key] = v
    return v
end

-- ---------------------------------------------------------------------------------------------------------------
-- the steps up

local Costs = {}
local function CostOf(up, uid)
    local key = up .. uid
    local c = Costs[key]
    if not c then
        local e, f = __blueprints[up].Economy, __blueprints[uid].Economy
        c = e.BuildCostMass or 0
        if e.ReforgedUpgradeDifference or e.DifferentialUpgradeCostCalculation then c = c - (f.BuildCostMass or 0) end
        c = math.max(1, c)
        Costs[key] = c
    end
    return c
end

-- what a step up of this extractor earns for its cost (the storages beside it stay: YieldOf reads what it makes now)
function StepValue(st, c)
    local job = import('/moho64ui/reforged/eco/grow.lua').YieldOf(c.up, c.uid, c.m)
    return job.ym * Life(st, c.key, c.x, c.z) / CostOf(c.up, c.uid)
end

-- the best step up: Ok(c) says whether it may go up at all; from: only of this tier. In the list's order (nearest home first), a later one
-- only if it earns a fiftieth more
function Pick(st, list, maxFrom, Ok, from)
    local best, bestV
    for _, c in ipairs(list) do
        if c.up and c.tech <= maxFrom and not c.upgrading and (not from or c.tech == from) then
            local v = StepValue(st, c)
            if v >= N(st, 'least') and (not bestV or v > bestV * 1.02) and Ok(c) then best, bestV = c, v end
        end
    end
    local P = State(st)
    if not from then P.upV, P.upT = bestV or 0, best and best.tech or 0 end
    return best, bestV or 0
end

function Began(st, c)
    local P = State(st)
    P.ups[c.tech] = (P.ups[c.tech] or 0) + 1
end

-- does a storage come before this step up? Only while one waits for an engineer or its mass
function StoreFirst(st, v)
    if not Stores(st) then return false end
    local P = State(st)
    for _, p in ipairs(P.plans) do
        if not p.begun and st.tick - p.tick < N(st, 'wait') and p.v > v then
            P.held = P.held + 1
            return true
        end
    end
    return false
end

-- ---------------------------------------------------------------------------------------------------------------
-- the storages

local Sides = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- the engine's rule (build.cpp OverlapsWith): one side against the other, the shorter one within the longer
local function Touches(size, ssize, dx, dz)
    dx, dz = math.abs(dx), math.abs(dz)
    local h, w = (size + ssize) / 2, math.abs(size - ssize) / 2 + 0.05
    return (math.abs(dx - h) < 0.6 and dz <= w) or (math.abs(dz - h) < 0.6 and dx <= w)
end

-- H: upgrades.lua's own helpers (Fits, StorageAt, StorageId, MassOut)
local function Plan(st, A, U, list, H, Safe)
    local P, tick = State(st), st.tick
    local keep = {}
    for _, p in ipairs(P.plans) do
        local there = H.StorageAt(st, A, p.x, p.z)
        if there then
            if there:GetFractionComplete() >= 1 then
                P.built = P.built + 1
            else
                p.begun = true
                table.insert(keep, p)
            end
        elseif not p.bad and not p.begun and tick - p.tick <= N(st, 'old') then
            table.insert(keep, p)
        end
    end
    P.plans = keep
    if tick - P.planTick < N(st, 'every') then return end
    P.planTick = tick
    local G = import('/moho64ui/reforged/eco/grow.lua')
    local sid = H.StorageId(st, A, U)
    if not sid or not G.State(st).b then return end
    local ssize = A.Fact(sid).size
    local cost = math.max(1, __blueprints[sid].Economy.BuildCostMass or 200)
    -- every free side, by what it earns
    local high = {}
    for _, c in ipairs(list) do if c.tech >= 2 then table.insert(high, c) end end
    local seen, all = {}, {}
    for _, p in ipairs(P.plans) do seen[p.spot] = true end
    for _, c in ipairs(high) do
        if c.zone and c.zone.id ~= nil and not c.zone.enemyCombat then
            local h = (A.Fact(c.uid).size + ssize) / 2
            local life = Life(st, c.key, c.x, c.z)
            for i, off in ipairs(Sides) do
                local x, z = c.x + off[1] * h, c.z + off[2] * h
                local spot = math.floor(x * 2 + 0.5) .. ':' .. math.floor(z * 2 + 0.5)
                if not seen[spot] then
                    seen[spot] = true
                    local out, n = 0, 0
                    for _, o in ipairs(high) do
                        if math.abs(o.x - x) < 8 and math.abs(o.z - z) < 8 and Touches(A.Fact(o.uid).size, ssize, o.x - x, o.z - z) then
                            out, n = out + H.MassOut(A, o.uid), n + 1
                        end
                    end
                    local v = N(st, 'side') * out * life / cost
                    if v >= N(st, 'least') then table.insert(all, { x = x, z = z, v = v, spot = spot, c = c, nr = table.getn(all), n = n }) end
                end
            end
        end
    end
    table.sort(all, function(a, b)
        if a.v ~= b.v then return a.v > b.v end
        return a.nr < b.nr
    end)
    P.open = table.getn(all)
    -- so many at a time as the income carries; those not begun yet are counted against the room
    local b = G.State(st).b
    local most = math.min(N(st, 'plans'), 1 + math.floor((b.prod or 0) / N(st, 'per')))
    local waiting = 0
    for _, p in ipairs(P.plans) do if not p.begun then waiting = waiting + 1 end end
    local tried = 0
    P.storeV = 0
    for _, a in ipairs(all) do
        if table.getn(P.plans) >= most or tried >= 12 then break end
        -- (a step up that earns more goes first, while there is one that may begin)
        if On(st) and P.upV > a.v and not P.upRefused then break end
        tried = tried + 1
        if Safe(a.c) and H.Fits(st, A, sid, a.x, a.z, ssize) then
            if P.storeV == 0 then P.storeV = a.v end
            if waiting >= 1 + math.floor((b.prod or 0) / N(st, 'free')) and not G.Room(st, N(st, 'draw') * (waiting + 1)) then
                P.noRoom = P.noRoom + 1
                break
            end
            waiting = waiting + 1
            table.insert(P.plans, { x = a.x, z = a.z, v = a.v, spot = a.spot, zone = a.c.zone, tick = tick, n = a.n, key = 'up:' .. tostring(a.c.zone.id) .. ':storage:' .. a.spot })
        end
    end
end

local function Record(st, zone, p, H)
    local x, z = p.x, p.z
    local bp = N(st, 'bp')
    return {
        key = p.key, priority = N(st, 'prio'), zone = zone, bp = bp, minTech = 1, x = x, z = z, maxEngineers = math.ceil(bp / 5),
        Start = function(st, A, eng)
            if A.Gone(eng) then return false end
            local there = H.StorageAt(st, A, x, z)
            if there then
                if there:GetFractionComplete() >= 1 then return false end
                IssueClearCommands({ eng })
                IssueRepair({ eng }, there)
                eng.ReforgedJob = { kind = 'storage', tick = st.tick, x = x, z = z }
                return true
            end
            local id = A.Best(st, eng, 'storage')
            if not id then return false end
            if not st.brain:CanBuildStructureAt(id, A.Ground(x, z)) then
                p.bad = true
                return false
            end
            if A.Build(st, eng, 'storage', id, x, z, N(st, 'hold')) then
                State(st).begun = State(st).begun + 1
                return true
            end
            return false
        end,
        Done = function(st, A, eng)
            if p.bad then return true end
            local there = H.StorageAt(st, A, x, z)
            return (there and there:GetFractionComplete() >= 1) and true or false
        end,
    }
end

function Jobs(st, A, zone, out, H)
    for _, p in ipairs(State(st).plans) do
        if p.zone.id == zone.id and not p.bad then table.insert(out, Record(st, zone, p, H)) end
    end
end

-- ---------------------------------------------------------------------------------------------------------------

local function Say(st, A, list)
    local P = State(st)
    if st.tick - P.said < N(st, 'say') then return end
    P.said = st.tick
    local n1, n2, n3, far = 0, 0, 0, 0
    for _, c in ipairs(list) do
        if c.tech == 1 then n1 = n1 + 1 elseif c.tech == 2 then n2 = n2 + 1 else n3 = n3 + 1 end
        if Life(st, c.key, c.x, c.z) < 0.6 * N(st, 'span') then far = far + 1 end
    end
    LOG(string.format('Reforged r40 army %d: %d:%02d: extractors %d %d %d, %d of them where many were lost; lost in the last minutes %d (all game %d); best step up from tier %d earns %.2f, best storage %.2f; '
        .. 'steps begun this game %d and %d; storages: places open %d, planned %d, orders %d, built %d; steps held for them %d s, no room %d',
        st.index, math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), n1, n2, n3, far, table.getn(P.lost), P.nLost, P.upT, P.upV, P.storeV,
        P.ups[1] or 0, P.ups[2] or 0, P.open, table.getn(P.plans), P.begun, P.built, P.held, P.noRoom))
end

-- once a second, from eco/upgrades.lua, before its decision
function Step(st, A, U, list, H, Safe)
    Losses(st, list)
    if Stores(st) then Plan(st, A, U, list, H, Safe) end
    Say(st, A, list)
end
