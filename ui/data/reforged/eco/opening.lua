-- Reforged AI, the M28-style economy (round 7): the opening, feature 2 of archive/ai-plans/m28-clean-room-economy.md,
-- written from that plain-words description alone.
--
-- While st.eco.opening.done is not true this module owns the commander. Each time the commander has no build order
-- (it stands idle, or the order it was given is over) the module decides again from the income at that moment, never
-- from a fixed list:
--   * the first land factory, touching mass points, where the commander stands (only this factory is placed for
--     extractor adjacency);
--   * a hydrocarbon point within ~90 of the start: 4 extractors (3 when the point is 50+ away), then a hand on the
--     hydro (the engineers take it: the power module's job), then on as below, the hydro's energy counted as coming;
--   * else power and extractors by steps of income: power to 60 and to 20 per extractor owned, extractors to 2, power
--     to 80, extractors to 4 (3 with more than 4 points at home and mass in store), power towards 140 (210 on big maps,
--     where the second factory is the air one) while the store shows a need or mass piles up, the second factory, the
--     home zone's other extractors, power to the target, points just outside its reach above 120, then factories to 4
--     and extractors to 5 (and an air factory if there is none), power towards 250 while needed;
--   * the float rule: energy full, both nets positive and 250+ mass in store: a factory, up to half the mass income
--     in factories (3 to 8);
--   * the small savers: its own generator under 10% left for an engineer's begun at the same time (it helps that one,
--     then finishes its own); trees in reach with the energy nearly gone, wrecks with the mass nearly gone;
--   * no orders at all while an enemy that fights is within 10 of its own weapon range (the fighting is other code's).
-- Energy "coming" (generators part-built or ordered, by anyone) counts as income, so it never builds power that
-- duplicates the engineers' (the hydro above all). It ends at a land and an air factory standing, 250 E/s, 20 mass/s
-- and the home zone's points taken, at 8:00 at the latest, or when the commander is gone.
-- WantEngineer: the first factory's early engineers.
--
-- Lua 5.0, the game's: no '#', no '%'; deterministic (arrays only, ties by id or place); only our own units and what
-- the brain sees of the enemy.

-- ---------------------------------------------------------------------------------------------------------------
-- the numbers (the tuning may change them)

kEndTick = 4800           -- (8:00: the opening ends at the latest)
kEndEnergy = 250          -- it ends at this gross energy a second ...
kEndMass = 20             -- ... this gross mass a second, a land and an air factory standing, the home points taken
kLogUntil = 3600          -- (the commander's decisions logged in the first 6 minutes)

kPower1 = 60              -- power first to this ...
kEnergyPerMex = 20        -- ... and to this per extractor owned (on every power step)
kMex1 = 2                 -- extractors to this
kPower2 = 80              -- power to this
kMex2 = 4                 -- extractors to this ...
kMex2Banked = 3           -- ... or this with more than kManyPoints points at home and kSomeBanked mass in store
kManyPoints = 4
kSomeBanked = 100
kPower3 = 140             -- power towards this (while the store shows a need or mass piles up, then outright) ...
kPower3Big = 210          -- ... this on big maps, where the second factory is the air one
kBigDist = 450            -- (a big map: the nearest enemy start this far or more)
kFactoryCap = 4           -- at the target: factories to this ...
kMexCap = 5               -- ... and extractors to this
kOutsideE = 120           -- above this energy it also takes points just outside its reach
kAddFactoryBank = 80      -- (a factory at the target wants this in store, or the mass net positive)

kMexReach = 40            -- (its points: the home zone's, and any within this of the start ...)
kOutsideR = 75            -- (... "just outside its reach": within this of the start)
kHomeSeed = 40            -- (no zones yet: the home cluster grows from the points within this of the start ...)
kHomeChain = 25           -- (... points within this of one another chained ...)
kHomeMax = 90             -- (... none further than this from the start)
kF1Reach = 30             -- (the first factory: touching a point within this of the commander)
kF1Tests = 40             -- (places tried for it, the best first)
kHostR = 90               -- (its generators next to our factories within this of the start)

kHydroNear = 90           -- a hydro within this of the start (straight line, and the commander can walk there) ...
kHydroFar = 50            -- ... this far or more: 3 extractors before helping it, else 4
kHydroMexNear = 4
kHydroMexFar = 3

kFloatFull = 0.95         -- the float rule: energy store over this ...
kFloatBank = 250          -- ... this much mass in store, both nets positive: a factory ...
kFloatMin = 3             -- ... up to half the mass income in factories, this many at least ...
kFloatMax = 8             -- ... and this many at most

kNeedRatio = 0.8          -- (the energy store "shows a need" under this, or with the net negative)
kPileRatio = 0.5          -- (mass "piles up": the store over this ...
kPileMass = 200           -- ... and this much in it)

kEnergyEmpty = 0.05       -- the small savers: energy store under this, trees in reach ...
kMassEmpty = 0.05         -- ... mass store under this, wrecks in reach
kTreeReach = 15
kTreeMinE = 5
kWreckReach = 12
kWreckMin = 5
kReclaimQueue = 8         -- (props queued in one reclaim order, the nearest first)
kSaverGap = 300           -- (each saver once in this many ticks at most: the ladder is not starved by them)
kReclaimBelow = 0.3       -- (nothing else due: wrecks in reach under this mass store ...)
kAssistAbove = 0.4        -- (... a busy factory helped over this)
kAssistReach = 40
kDropBelow = 0.1          -- its own generator under this, an engineer's generator under way too: it helps that one
kDropReach = 40
kFinishBelow = 0.8        -- (a part-built building of the kind wanted, under this, within kFinishReach: finished
kFinishReach = 35         -- first, before a new one is begun)

kFightMargin = 10         -- no orders while an enemy that fights is within its weapon range and this
kFightScan = 80
kSafeR = 30               -- (a point to build on: no enemy that fights within this ...)
kDanger = 80              -- (... and the threat map's danger there no more than this)

kFailTicks = 30           -- (a build that ended this soon came to nothing ...)
kFailSkip = 150           -- (... and that decision waits this long)
kForeignLimit = 300       -- (an order not of ours is left this long, then cleared)

-- WantEngineer: the first factory
kFirstEngineers = 4       -- engineers first ...
kFirstNearEnemy = 3       -- ... this many with enemies seen near the start ...
kFirstStrongEnemy = 2     -- ... this many when they are strong (kStrongEnemy or more)
kStrongEnemy = 300
kEnemyNearR = 150
kBigEngineers = 12        -- big maps (enemy start kBigDist or more): up to this many in the first 8 minutes ...
kSmallMapEngineers = 6    -- ... this many on 10 km maps
kSmallMap = 600           -- (a map no wider than this is a 10 km map or smaller)
kCloseStart = 350         -- (the enemy is near: its start within this, or enemies seen near ours)
kTankFrom = 1500          -- the enemy near, from 2:30: tanks level with the engineers, one for one ...
kTankMin = 5              -- ... this many tanks at least

-- (how long each kind of commander job may last, in ticks)
kLimit = { build = 600, factory = 900, hydro = 1200, help = 600, guard = 900, assist = 200, reclaim = 150 }

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local function T(tick)
    return string.format('%d:%02d', math.floor(tick / 600), math.mod(math.floor(tick / 10), 60))
end

-- (a point as A.Spots or a zone gives it: { x = .., z = .. } or { x, z })
local function PX(s) return s.x or s[1] end
local function PZ(s) return s.z or s[2] end

local function Id(u)
    return tonumber(u:GetEntityId()) or 0
end

local function State(st)
    st.eco = st.eco or {}
    local o = st.eco.opening
    if not o then
        o = { done = false, orders = 0, count = {}, skip = {}, quick = {}, drops = 0, fights = 0, errors = 0 }
        st.eco.opening = o
    end
    return o
end

local function Say(st, A, text)
    if A and A.Log then
        A.Log(st, 'opening', text)
    else
        LOG('Reforged eco opening army ' .. tostring(st.index) .. ': ' .. text)
    end
end

-- the cheapest of a kind the builder can make (the first tier: the commander builds nothing else)
local function Cheapest(st, A, builder, kind)
    local list = A.Choices and A.Choices(st, builder, kind)
    if list and list[1] then return list[table.getn(list)] end
    if A.Best then return A.Best(st, builder, kind) end
    return nil
end

local function Skipped(o, key, tick)
    local t = o.skip[key]
    return t ~= nil and t > tick
end

-- our extractors and factories: extractors (part-built too), land and air factories (part-built too), and those standing
local function Census(st, A)
    local mexes = 0
    for _, m in ipairs(st.mexes or {}) do
        if not A.Gone(m) then mexes = mexes + 1 end
    end
    local land, air, doneLand, doneAir = 0, 0, 0, 0
    for _, f in ipairs(st.factories or {}) do
        if not A.Gone(f) then
            local whole = f:GetFractionComplete() >= 1
            if EntityCategoryContains(categories.AIR, f) then
                air = air + 1
                if whole then doneAir = doneAir + 1 end
            elseif EntityCategoryContains(categories.LAND, f) then
                land = land + 1
                if whole then doneLand = doneLand + 1 end
            end
        end
    end
    return mexes, land, air, doneLand, doneAir
end

-- one decision made: counted, and said in the first 6 minutes (a hand lent or a reclaim said once until the next
-- different decision)
local function Decision(st, A, o, count, text, x, z)
    o.orders = o.orders + 1
    o.count[count] = (o.count[count] or 0) + 1
    if (st.tick or 0) >= kLogUntil then return end
    if (count == 'help' or count == 'reclaim' or count == 'assist') and o.lastSaid == text then return end
    o.lastSaid = text
    local mexes, land, air = Census(st, A)
    local where = x and string.format(' at %.0f,%.0f', x, z) or ''
    Say(st, A, string.format('%s %s%s (E +%.0f, M +%.1f, %.0f stored; %d mex, %d+%d factories)', T(st.tick or 0), text, where,
        st.energyIn or 0, st.massIn or 0, st.brain:GetEconomyStored('MASS') or 0, mexes, land, air))
end

-- a place held for a build whose builder is still on it (ai.lua's reservations, as A.Build makes them)
local function Reserved(st, A, x, z, tol)
    for _, r in ipairs(st.reserved or {}) do
        if (r.untilTick or 0) > st.tick and r.x and math.abs(r.x - x) < tol and math.abs(r.z - z) < tol then
            if not r.eng then return true end
            if not A.Gone(r.eng) and r.eng.ReforgedJob == r.job then return true end
        end
    end
    return false
end

-- a point to build on: no enemy that fights there now, and no danger remembered
local function Safe(st, A, x, z)
    if import('/moho64ui/reforged/eco/foes.lua').Near(st, A.Ground(x, z), kSafeR) > 0 then return false end
    return (A.Danger(st, x, z, kSafeR) or 0) <= kDanger
end

-- the energy a second still coming: our generators part-built, and those ordered whose builder is on its way (a place
-- where a generator already stands is not counted twice; a builder standing idle builds nothing)
local function Coming(st, A, o)
    local sum, at = 0, {}
    for _, u in ipairs(st.brain:GetListOfUnits(o.catGen, false) or {}) do
        if not A.Gone(u) then
            local x, z = A.PosOf(u)
            table.insert(at, { x = x, z = z })
            if u:GetFractionComplete() < 1 then sum = sum + (A.Fact(u:GetUnitId()).energy or 0) end
        end
    end
    for _, r in ipairs(st.reserved or {}) do
        if (r.energy or 0) > 0 and (r.untilTick or 0) > st.tick and r.eng and not A.Gone(r.eng) and r.eng.ReforgedJob == r.job
            and not r.eng:IsIdleState() then
            local there = false
            for _, p in ipairs(at) do
                if math.abs(p.x - r.x) < 2 and math.abs(p.z - r.z) < 2 then
                    there = true
                    break
                end
            end
            if not there then sum = sum + r.energy end
        end
    end
    return sum
end

-- the home cluster without the zone map: the points within kHomeSeed of the start (else the nearest), and the points
-- chained to them within kHomeChain of one another, none further than kHomeMax from the start. Made once.
local function Cluster(st, A, o)
    if o.cluster then return o.cluster end
    local spots = A.Spots and A.Spots()
    local list = {}
    for _, s in ipairs((spots and spots.mass) or {}) do
        local x, z = PX(s), PZ(s)
        local d = A.Dist(x, z, st.x, st.z)
        if d <= kHomeMax then table.insert(list, { x = x, z = z, d = d, inside = false }) end
    end
    local out, nearest = {}, nil
    for _, p in ipairs(list) do
        if not nearest or p.d < nearest.d then nearest = p end
        if p.d <= kHomeSeed then
            p.inside = true
            table.insert(out, p)
        end
    end
    if not out[1] and nearest then
        nearest.inside = true
        table.insert(out, nearest)
    end
    local grew = true
    while grew do
        grew = false
        for _, p in ipairs(list) do
            if not p.inside then
                for _, q in ipairs(out) do
                    if A.Dist(p.x, p.z, q.x, q.z) <= kHomeChain then
                        p.inside = true
                        table.insert(out, p)
                        grew = true
                        break
                    end
                end
            end
        end
    end
    o.cluster = out
    return out
end

-- the home zone's mass points (zones.lua's home zone when it is there, else the cluster above); looked at every 5 s
local function HomePoints(st, A, o)
    if o.home and o.homeTick and st.tick - o.homeTick < 50 then return o.home end
    o.homeTick = st.tick
    local pts = {}
    local zones = st.eco and st.eco.zones
    if type(zones) == 'table' then
        local home
        for _, zn in ipairs(zones) do
            if zn.home then
                home = zn
                break
            end
        end
        if home then
            for _, p in ipairs(home.points or {}) do
                if not p.hydro then table.insert(pts, { x = PX(p), z = PZ(p) }) end
            end
        end
    end
    if not pts[1] then pts = Cluster(st, A, o) end
    o.home = pts
    return pts
end

-- the nearest enemy start (public knowledge), kept once known
local function EnemyDist(st, A, o)
    if o.enemyD then return o.enemyD end
    local best
    for _, e in ipairs(st.enemies or {}) do
        local d = A.Dist(e.x, e.z, st.x, st.z)
        if not best or d < best then best = d end
    end
    if best then o.enemyD = best end
    return best or 99999
end

-- the hydro near home: 'none' (there is none), 'done' / 'part' (ours, with the unit), 'coming' (an engineer of ours on
-- its way to build it, with the engineer), 'lost' (someone else's), 'open'
local function HydroAt(st, A, o)
    local h = o.hydro
    if not h then return 'none' end
    local pos = A.Ground(h.x, h.z)
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(o.catHydro, pos, 3, 'Ally') or {}) do
        if not A.Gone(u) and u:GetArmy() == st.index then
            if u:GetFractionComplete() >= 1 then return 'done', u end
            return 'part', u
        end
    end
    for _, e in ipairs(st.engineers or {}) do
        if not A.Gone(e) then
            local j = e.ReforgedJob
            if j and j.x and j.z and math.abs(j.x - h.x) < 2 and math.abs(j.z - h.z) < 2 and not e:IsIdleState() then return 'coming', e end
        end
    end
    if o.hydroId and not st.brain:CanBuildStructureAt(o.hydroId, pos) then return 'lost' end
    return 'open'
end

-- ---------------------------------------------------------------------------------------------------------------
-- the commander's orders

-- a build through A.Build (the place reserved); spec = { kind, id, x, z, hold, what, count, skip, limit, gen }
local function Order(st, A, o, acu, s)
    local ok = A.Build(st, acu, s.kind, s.id, s.x, s.z, s.hold)
    -- (the old budget's share may refuse 'power' on some levels: the opening's own generators go ahead)
    if not ok and s.kind == 'power' then ok = A.Build(st, acu, 'opening', s.id, s.x, s.z, s.hold) end
    if not ok then
        o.skip[s.skip] = st.tick + kFailSkip
        return false
    end
    o.job = { kind = 'build', what = s.what, tick = st.tick, x = s.x, z = s.z, skip = s.skip, limit = s.limit or kLimit.build, gen = s.gen }
    Decision(st, A, o, s.count, s.what, s.x, s.z)
    return true
end

-- a hand lent: 'help' repairs (finishes) a part-built building, 'guard' follows a builder, 'assist' guards a factory
local function HelpUnit(st, A, o, acu, u, kind, count, text)
    IssueClearCommands({ acu })
    if kind == 'help' then IssueRepair({ acu }, u) else IssueGuard({ acu }, u) end
    o.job = { kind = kind, tick = st.tick, target = u, limit = kLimit[kind] }
    Decision(st, A, o, count, text)
    return true
end

-- whether one of our engineers is building that unit now
local function Tended(st, A, u)
    for _, e in ipairs(st.engineers or {}) do
        if not A.Gone(e) and e:IsUnitState('Building') and e:GetFocusUnit() == u then return true end
    end
    return false
end

-- finish first: the nearest part-built building of ours of a category, under `below`, within `reach` (untended: only
-- one nobody is building now)
local function FinishNear(st, A, o, acu, cat, below, reach, text, untended)
    if Skipped(o, 'help', st.tick) then return false end
    local ax, az = A.PosOf(acu)
    local best, bestD, bestId
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(cat, A.Ground(ax, az), reach, 'Ally') or {}) do
        if not A.Gone(u) and u:GetArmy() == st.index and u:GetFractionComplete() < below and not (untended and Tended(st, A, u)) then
            local ux, uz = A.PosOf(u)
            local d = A.Dist(ax, az, ux, uz)
            local id = Id(u)
            if not bestD or d < bestD or (d == bestD and id < bestId) then best, bestD, bestId = u, d, id end
        end
    end
    if not best then return false end
    return HelpUnit(st, A, o, acu, best, 'help', 'help', text)
end

-- a free place for building `id` touching a host square of size cs at (cx, cz), along one of its four sides
local function AdjacentTo(st, A, id, cx, cz, cs)
    local ps = A.Fact(id).size or 2
    local h = (cs + ps) / 2
    local half = math.max(0, math.floor((cs - ps) / 2))
    for k = -half, half, math.max(1, ps) do
        for _, off in ipairs({ { h, k }, { -h, k }, { k, h }, { k, -h } }) do
            local x, z = cx + off[1], cz + off[2]
            if A.Free(st, id, x, z, ps) then return x, z end
        end
    end
    return nil
end

-- (round 23, r23Open) may the commander stay out by the hydro: it stands and he is out there, his opening not over by the clock,
-- the enemy's start not close and nobody of his about
function GrowMod() return import('/moho64ui/reforged/eco/grow.lua') end

function OutAtHydro(st, A)
    local Gr = GrowMod()
    local o, acu = st.eco.opening, st.acu
    if not o.hydro or (st.tick or 0) >= Gr.N(st, 'opEnd') or not acu or A.Gone(acu) then return false end
    local ax, az = A.PosOf(acu)
    return A.Dist(ax, az, st.x, st.z) > Gr.N(st, 'opOut') and HydroAt(st, A, o) == 'done' and Gr.Close(st) < Gr.N(st, 'opClose') and Gr.Threat(st) <= 0
end

-- a generator's place: touching one of our factories near home (an air factory first once there is one, else the
-- land factories, the oldest first), else the nearest free place by the first factory
local function PowerPlace(st, A, o, id)
    local hosts, near = {}, nil
    -- (round 23, r23Open: far out at the hydro he builds beside himself, no walk back for it; else by the first factory)
    if st.L.r23Open then
        local Gr = GrowMod()
        if OutAtHydro(st, A) then
            local ax, az = A.PosOf(st.acu)
            local x, z = A.FindPlace(st, id, ax, az, 1, 5)
            if x then return x, z, false end
        end
        if o.f1 then near = Gr.N(st, 'opHost') end
    elseif st.L.r53Acu and OutThere39(st, A, o, st.acu) then
        -- (round 53: beside himself by the hydro, not 45 units back home for a generator)
        local ax, az = A.PosOf(st.acu)
        local x, z = A.FindPlace(st, id, ax, az, 1, 5)
        if x then return x, z, false end
    end
    for _, f in ipairs(st.factories or {}) do
        if not A.Gone(f) and not EntityCategoryContains(categories.NAVAL, f) then
            local fx, fz = A.PosOf(f)
            if A.Dist(fx, fz, st.x, st.z) < kHostR and not (near and A.Dist(fx, fz, o.f1[1], o.f1[2]) > near) then
                table.insert(hosts, { x = fx, z = fz, s = A.Fact(f:GetUnitId()).size or 8,
                    air = EntityCategoryContains(categories.AIR, f) and 1 or 0, id = Id(f) })
            end
        end
    end
    table.sort(hosts, function(a, b)
        if a.air ~= b.air then return a.air > b.air end
        return a.id < b.id
    end)
    for _, t in ipairs(hosts) do
        local x, z = AdjacentTo(st, A, id, t.x, t.z, t.s)
        if x then return x, z, true end
    end
    local cx, cz = st.x, st.z
    if o.f1 then cx, cz = o.f1[1], o.f1[2] end
    local x, z = A.FindPlace(st, id, cx, cz, 1, 8)
    return x, z, false
end

-- the mass points the commander may take: the home zone's, and (radius > 0) any within radius of the start
local function MexCandidates(st, A, o, radius)
    local out, seen = {}, {}
    local function add(x, z, home)
        local key = string.format('%.0f:%.0f', x * 2, z * 2)
        if not seen[key] then
            seen[key] = true
            table.insert(out, { x = x, z = z, home = home, key = key })
        end
    end
    for _, p in ipairs(HomePoints(st, A, o)) do add(p.x, p.z, true) end
    if radius > 0 then
        local spots = A.Spots and A.Spots()
        for _, s in ipairs((spots and spots.mass) or {}) do
            local x, z = PX(s), PZ(s)
            if A.Dist(x, z, st.x, st.z) <= radius then add(x, z, false) end
        end
    end
    return out
end

-- an extractor on the nearest open, safe point: scope 'home' (the home zone's), 'reach' (and within kMexReach of the
-- start), 'outside' (and within kOutsideR: just outside its reach)
local function TryMex(st, A, o, acu, scope)
    local id = Cheapest(st, A, acu, 'mex')
    if not id then return false end
    local radius = 0
    if scope == 'reach' then radius = kMexReach elseif scope == 'outside' then radius = kOutsideR end
    local ax, az = A.PosOf(acu)
    local list = MexCandidates(st, A, o, radius)
    for i, c in ipairs(list) do
        c.d = A.Dist(ax, az, c.x, c.z)
        c.i = i
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.i < b.i
    end)
    for _, c in ipairs(list) do
        local skip = 'mex:' .. c.key
        if not Skipped(o, skip, st.tick) and not Reserved(st, A, c.x, c.z, 1.5)
            and st.brain:CanBuildStructureAt(id, A.Ground(c.x, c.z)) and Safe(st, A, c.x, c.z) then
            local what = c.home and 'extractor' or ((scope == 'outside' and c.d > kMexReach) and 'extractor just outside its reach' or 'extractor')
            return Order(st, A, o, acu, { kind = 'mex', id = id, x = c.x, z = c.z, hold = 200, what = what, count = 'mex', skip = skip })
        end
    end
    return false
end

-- a first-tier generator: a part-built one near finished first, else a new one touching a factory
local function TryPower(st, A, o, acu)
    if st.L.r54Full and (st.tick or 0) > 1800 and (st.energyRatio or 0) >= 0.9 and (st.massRatio or 0) < 0.5 then return false end   -- (round 54, power.lua)
    if Skipped(o, 'power', st.tick) then return false end
    if FinishNear(st, A, o, acu, o.catGen, kFinishBelow, kFinishReach, 'finishes a generator') then return true end
    local id = Cheapest(st, A, acu, 'power')
    if not id then return false end
    local x, z, byFactory = PowerPlace(st, A, o, id)
    if not x then
        o.skip.power = st.tick + kFailSkip
        return false
    end
    return Order(st, A, o, acu, { kind = 'power', id = id, x = x, z = z, hold = 300, what = byFactory and 'generator by a factory' or 'generator',
        count = 'power', skip = 'power', gen = true })
end

-- the next factory's kind: the second is the air one on big maps (and on an island), else the third when none stands
local function NextKind(st, o, land, air)
    -- (round 22, r22Types: no aircraft allowed)
    if st.L.r22Types and import('/moho64ui/reforged/types.lua').NoAir(st) then return 'landFactory' end
    if st.landPath == false and land >= 1 then return 'airFactory' end
    -- (round 15 M, P2, r15Small: a small map's air factory waits, ai.lua R15MNoAir)
    if st.L.r15Small and st.r15m and st.r15m.noAir then return 'landFactory' end
    -- (round 23, r23Open: the second is a land one: the air one at 2:37 on SCMP_009 made no engineer)
    if air == 0 and ((o.big and not (st.L.r23Open and land < 2)) or land + air >= 2) then return 'airFactory' end
    return 'landFactory'
end

-- a factory: a part-built one near finished first; an air factory beside our hydro when there is one, else by the
-- first factory, else anywhere near the start
local function TryFactory(st, A, o, acu, kind, why, here)
    if Skipped(o, 'factory', st.tick) then return false end
    if FinishNear(st, A, o, acu, st.cats.factory, kFinishBelow, kFinishReach, 'finishes a factory') then return true end
    local id = Cheapest(st, A, acu, kind)
    if not id then return false end
    local x, z
    if kind == 'airFactory' then
        local state, h = HydroAt(st, A, o)
        if (state == 'done' or state == 'part') and h then
            local hx, hz = A.PosOf(h)
            x, z = AdjacentTo(st, A, id, hx, hz, A.Fact(h:GetUnitId()).size or 6)
        end
    end
    if here then
        local ax, az = A.PosOf(acu)   -- (round 34: where he stands, no walk home for it)
        x, z = A.FindPlace(st, id, ax, az, 1, 8)
        if x and not Safe(st, A, x, z) then x = nil end
    end
    if not x and o.f1 then x, z = A.FindPlace(st, id, o.f1[1], o.f1[2], 1, 6) end
    if not x then x, z = A.FindPlace(st, id, st.x, st.z, 1, 12) end
    if not x then
        o.skip.factory = st.tick + kFailSkip
        return false
    end
    local what = (kind == 'airFactory') and 'air factory' or 'land factory'
    if why then what = what .. ' (' .. why .. ')' end
    return Order(st, A, o, acu, { kind = 'factory', id = id, x = x, z = z, hold = 500, what = what, count = 'factory', skip = 'factory', limit = kLimit.factory })
end

-- the first land factory, where the commander stands, touching as many mass points as can be (adjacency for the
-- extractors there): places along the sides of each point within kF1Reach, none on a point or a hydro's square, tried
-- with A.Free (given a size two less than the factory's, so that a place touching a point is not refused as on it).
-- The place: x, z and the points it touches (0: no place touching a point, the nearest free place by the nearest
-- point, else by the start), or nil. (o: only o.hydroId is read)
local function FirstFactoryPlace(st, A, o, acu, fid)
    local mid = Cheapest(st, A, acu, 'mex')
    local fs = A.Fact(fid).size or 8
    local ms = (mid and A.Fact(mid).size) or 2
    local h = (fs + ms) / 2
    local hh = (fs + ((o.hydroId and A.Fact(o.hydroId).size) or 6)) / 2   -- (a hydrocarbon plant's square kept clear)
    local ax, az = A.PosOf(acu)
    local spots = A.Spots and A.Spots()
    local near, hydros = {}, {}
    for _, s in ipairs((spots and spots.mass) or {}) do
        local x, z = PX(s), PZ(s)
        local d = A.Dist(x, z, ax, az)
        if d <= kF1Reach + h + 4 then table.insert(near, { x = x, z = z, d = d }) end
    end
    for _, s in ipairs((spots and spots.hydro) or {}) do
        local x, z = PX(s), PZ(s)
        if A.Dist(x, z, ax, az) <= kF1Reach + 20 then table.insert(hydros, { x = x, z = z }) end
    end
    local cands, seen = {}, {}
    for _, p in ipairs(near) do
        if p.d <= kF1Reach then
            for k = 1 - h, h - 1 do
                for _, off in ipairs({ { h, k }, { -h, k }, { k, h }, { k, -h } }) do
                    local x, z = p.x + off[1], p.z + off[2]
                    local key = string.format('%.0f:%.0f', x * 2, z * 2)
                    if not seen[key] then
                        seen[key] = true
                        local touch, clash = 0, false
                        for _, q in ipairs(near) do
                            local dx, dz = math.abs(q.x - x), math.abs(q.z - z)
                            if dx < h - 0.05 and dz < h - 0.05 then
                                clash = true
                                break
                            end
                            if (dx < h + 0.05 and dz < h - 0.05) or (dz < h + 0.05 and dx < h - 0.05) then touch = touch + 1 end
                        end
                        if not clash then
                            for _, q in ipairs(hydros) do
                                if math.abs(q.x - x) < hh and math.abs(q.z - z) < hh then
                                    clash = true
                                    break
                                end
                            end
                        end
                        if not clash and touch > 0 then
                            table.insert(cands, { x = x, z = z, touch = touch, d = A.Dist(x, z, ax, az) })
                        end
                    end
                end
            end
        end
    end
    table.sort(cands, function(a, b)
        if a.touch ~= b.touch then return a.touch > b.touch end
        if a.d ~= b.d then return a.d < b.d end
        if a.x ~= b.x then return a.x < b.x end
        return a.z < b.z
    end)
    local size = math.max(1, fs + ms - 4)
    for i = 1, math.min(kF1Tests, table.getn(cands)) do
        local c = cands[i]
        if A.Free(st, fid, c.x, c.z, size) then return c.x, c.z, c.touch end
    end
    -- (no place touching a point: the nearest free place by the nearest point, else by the start)
    local cx, cz = st.x, st.z
    local nearest
    for _, p in ipairs(near) do
        if p.d <= kF1Reach and (not nearest or p.d < nearest.d) then nearest = p end
    end
    if nearest then cx, cz = nearest.x, nearest.z end
    local x, z = A.FindPlace(st, fid, cx, cz, 1, 5)
    if not x then return nil end
    return x, z, 0
end

local function FirstFactory(st, A, o, acu)
    if Skipped(o, 'factory', st.tick) then return false end
    local fid = Cheapest(st, A, acu, 'landFactory')
    if not fid then return false end
    local x, z, touch = FirstFactoryPlace(st, A, o, acu, fid)
    if not x then
        o.skip.factory = st.tick + kFailSkip
        return false
    end
    local what = 'the first land factory (no place touching a point)'
    if touch > 0 then what = string.format('the first land factory, touching %d mass point%s', touch, touch == 1 and '' or 's') end
    local ok = Order(st, A, o, acu, { kind = 'factory', id = fid, x = x, z = z, hold = 500, count = 'factory', skip = 'factory',
        limit = kLimit.factory, what = what })
    if ok then o.f1 = { x, z } end
    return ok
end

-- a hand on the hydro: repair it part-built; follow its engineer on the way; build it if nobody has it and the
-- commander can
local function HelpHydro(st, A, o, acu)
    local state, u = HydroAt(st, A, o)
    if (state == 'part' or state == 'coming') and Skipped(o, 'help', st.tick) then return false end
    if state == 'part' then
        return HelpUnit(st, A, o, acu, u, 'help', 'help', 'helps finish the hydro')
    elseif state == 'coming' then
        -- (round 39, r39Go; off) straight there, not behind the engineer: following him he was 9 units short of M28AI's commander at 1:31 on
        -- SCMP_007, the plant stood at 2:06 and not at 1:52, and the energy store ran dry in between
        local h, ax, az = o.hydro, A.PosOf(acu)
        if st.L.r39Go and A.Dist(ax, az, h.x, h.z) > 12 then
            local d = A.Dist(ax, az, h.x, h.z)
            IssueClearCommands({ acu })
            IssueMove({ acu }, A.Ground(h.x + (ax - h.x) * 7 / d, h.z + (az - h.z) * 7 / d))
            o.job = { kind = 'gohydro', tick = st.tick, limit = kLimit.guard, hydro = true }
            Decision(st, A, o, 'help', "goes to the hydro's place ahead of its engineer")
            return true
        end
        HelpUnit(st, A, o, acu, u, 'guard', 'help', "goes with the hydro's engineer")
        o.job.hydro = true
        return true
    elseif state == 'open' then
        if Skipped(o, 'hydro', st.tick) then return false end
        local id = A.Best and A.Best(st, acu, 'hydro')
        local h = o.hydro
        if id and not Reserved(st, A, h.x, h.z, 2) and Safe(st, A, h.x, h.z) then
            return Order(st, A, o, acu, { kind = 'power', id = id, x = h.x, z = h.z, hold = 900, what = 'the hydro (no engineer on it)',
                count = 'hydro', skip = 'hydro', limit = kLimit.hydro })
        end
    end
    return false
end

-- ---------------------------------------------------------------------------------------------------------------
-- reclaim (the small savers)

local function PropEnergy(p)
    local e = p.MaxEnergyReclaim or p.EnergyReclaim or 0
    if type(e) ~= 'number' or e <= 0 then return 0 end
    local left = p:GetFractionComplete()
    if type(left) ~= 'number' then left = 1 end
    if type(p.ReclaimLeft) == 'number' then left = math.min(left, p.ReclaimLeft) end
    return e * left
end

-- the props in reach worth it (energy: trees; else mass: wrecks), the nearest first, queued
local function ReclaimAround(st, A, o, acu, r, energy, minV, text)
    local get = rawget(_G, 'GetReclaimablesInRect')
    if not get then return false end
    local isProp = rawget(_G, 'IsProp')
    local ax, az = A.PosOf(acu)
    local list = {}
    for _, p in (get(ax - r, az - r, ax + r, az + r) or {}) do
        if p and (not isProp or isProp(p)) and not p:BeenDestroyed() then
            local v
            if energy then v = PropEnergy(p) else v = A.PropMass(p) end
            if v >= minV then
                local px, _, pz = p:GetPositionXYZ()
                local d = A.Dist(ax, az, px, pz)
                if d <= r then table.insert(list, { p = p, d = d, id = tostring(p.EntityId or p:GetEntityId()) }) end
            end
        end
    end
    if not list[1] then return false end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    IssueClearCommands({ acu })
    for i = 1, math.min(kReclaimQueue, table.getn(list)) do IssueReclaim({ acu }, list[i].p) end
    o.job = { kind = 'reclaim', tick = st.tick, limit = kLimit.reclaim }
    Decision(st, A, o, 'reclaim', text)
    return true
end

-- eco/reclaim.lua when it is there (false: it is not; looked for once)
local ReclaimMod
local function ReclaimModule()
    if ReclaimMod == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/reclaim.lua')
        ReclaimMod = (ok and type(m) == 'table') and m or false
    end
    return ReclaimMod
end

-- wrecks in reach: the reclaim module's commander reclaim when it is there and gives an order, else our own
local function Wrecks(st, A, o, acu)
    local R = ReclaimModule()
    local f = R and rawget(R, 'CommanderReclaim')
    if f then
        local ok, did = pcall(f, st, A)
        if ok and did then
            o.job = { kind = 'reclaim', tick = st.tick, limit = kLimit.reclaim }
            Decision(st, A, o, 'reclaim', 'reclaims wrecks (the reclaim module)')
            return true
        end
    end
    return ReclaimAround(st, A, o, acu, kWreckReach, false, kWreckMin, 'reclaims wrecks in reach')
end

-- (round 8, E1/E2: st.L.eco_e1 / eco_e2) room under the T1 factory cap (eco/factories.lua's T1Room) for one of the
-- opening's extra factories (the float rule's, the third and fourth); true with neither flag, or no factories module
local FactoriesMod
local function CapRoom(st, A)
    if not (st.L and (st.L.eco_e1 or st.L.eco_e2)) then return true end
    if FactoriesMod == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/factories.lua')
        FactoriesMod = (ok and type(m) == 'table') and m or false
    end
    local f = FactoriesMod and rawget(FactoriesMod, 'T1Room')
    if not f then return true end
    local ok, room = pcall(f, st, A)
    if not ok then return true end
    return room ~= false
end

-- the float rule: energy full, both nets positive, 250+ mass in store: a factory, up to half the mass income (3 to 8)
local function Float(st, A, o, acu, land, air, stored)
    if (st.energyRatio or 0) < kFloatFull or stored < kFloatBank then return false end
    if (st.massIn or 0) <= (st.massAsk or 0) or (st.energyIn or 0) <= (st.energyAsk or 0) then return false end
    local cap = math.max(kFloatMin, math.min(kFloatMax, math.floor((st.massIn or 0) / 2)))
    if land + air >= cap then return false end
    if not CapRoom(st, A) then return false end
    return TryFactory(st, A, o, acu, NextKind(st, o, land, air), 'mass floating')
end

-- nothing else due, mass to spend: a hand on the nearest busy factory
local function Assist(st, A, o, acu)
    local ax, az = A.PosOf(acu)
    local best, bestD, bestId
    for _, f in ipairs(st.factories or {}) do
        if not A.Gone(f) and f:GetFractionComplete() >= 1 and not f:IsIdleState() and not EntityCategoryContains(categories.NAVAL, f) then
            local fx, fz = A.PosOf(f)
            local d = A.Dist(ax, az, fx, fz)
            local id = Id(f)
            if d < kAssistReach and (not bestD or d < bestD or (d == bestD and id < bestId)) then best, bestD, bestId = f, d, id end
        end
    end
    if not best then return false end
    return HelpUnit(st, A, o, acu, best, 'assist', 'assist', 'helps a factory (nothing else due)')
end

-- ---------------------------------------------------------------------------------------------------------------
-- enemies at hand

-- a unit type's longest weapon reach against the ground (anti-air and countermeasures left out), kept per type
local Ranges = {}
local function RangeOf(u)
    local uid = u:GetUnitId()
    local r = Ranges[uid]
    if r then return r end
    r = 0
    local bp = u:GetBlueprint()
    for _, w in ipairs((bp and bp.Weapon) or {}) do
        local rc = w.RangeCategory
        if rc ~= 'UWRC_AntiAir' and rc ~= 'UWRC_Countermeasure' and type(w.MaxRadius) == 'number' then
            r = math.max(r, w.MaxRadius)
        end
    end
    Ranges[uid] = r
    return r
end

-- an enemy that fights within kFightMargin of its own weapon range of the commander (what the brain sees)
local function EnemyClose(st, A, acu)
    local ax, az = A.PosOf(acu)
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, A.Ground(ax, az), kFightScan, 'Enemy') or {}) do
        if not A.Gone(u) then
            local r = RangeOf(u)
            if r > 0 then
                local ux, uz = A.PosOf(u)
                if A.Dist(ax, az, ux, uz) <= r + kFightMargin then return true end
            end
        end
    end
    return false
end

-- ---------------------------------------------------------------------------------------------------------------
-- the end

-- a land and an air factory standing, 250 E/s, 20 mass/s and the home zone's points all taken
local function Ended(st, A, o, acu)
    -- (round 23, r23Open: he goes on with generators while there is mass for them: at 3:53 the opening was over with the store at 95%)
    if st.L.r23Open and OutAtHydro(st, A) and (st.massRatio or 0) > GrowMod().N(st, 'opStore')
        and (st.energyIn or 0) + Coming(st, A, o) < ((st.eco.grow and st.eco.grow.eNeed) or 0) then return false end
    if (st.energyIn or 0) < kEndEnergy or (st.massIn or 0) < kEndMass then return false end
    local _, _, _, doneLand, doneAir = Census(st, A)
    if doneLand < 1 or (doneAir < 1 and not (st.L.r15Small and st.r15m and st.r15m.noAir)) then return false end
    local id = Cheapest(st, A, acu, 'mex')
    if id then
        for _, p in ipairs(HomePoints(st, A, o)) do
            if st.brain:CanBuildStructureAt(id, A.Ground(p.x, p.z)) then return false end
        end
    end
    return true
end

local function Summary(st, A, o)
    local mexes, land, air = Census(st, A)
    local c = o.count
    Say(st, A, string.format("opening done at %s (%s): E +%.0f, M +%.1f, %d mex, %d land + %d air factories; %d orders: %d extractors, %d generators, %d factories, %d hydro, %d helps, %d reclaims, %d assists; %d generators left for an engineer's, %d pauses for enemies in reach",
        T(st.tick or 0), o.why or '?', st.energyIn or 0, st.massIn or 0, mexes, land, air, o.orders,
        c.mex or 0, c.power or 0, c.factory or 0, c.hydro or 0, c.help or 0, c.reclaim or 0, c.assist or 0, o.drops, o.fights))
end

local function Finish(st, A, o, why)
    o.done = true
    o.doneTick = st.tick
    o.why = why
    local job = o.job
    o.job = nil
    -- (a hand lent, a guard or a reclaim is let go, so that the commander's own code finds it free; a build goes on)
    local acu = st.acu
    if job and job.kind ~= 'build' and acu and not A.Gone(acu) then IssueClearCommands({ acu }) end
    pcall(Summary, st, A, o)
end

-- ---------------------------------------------------------------------------------------------------------------
-- the commander's job under way

-- the small saver: its own generator under 10% built while an engineer of ours builds another nearby: it leaves its
-- own (finished later, first of all) and helps the engineer's
local function DropForEngineer(st, A, o, acu)
    if not acu:IsUnitState('Building') then return false end
    local mine = acu:GetFocusUnit()
    if not mine or A.Gone(mine) or not EntityCategoryContains(st.cats.power, mine) then return false end
    if mine:GetFractionComplete() >= kDropBelow then
        o.job.gen = false   -- (past 10%: kept)
        return false
    end
    local ax, az = A.PosOf(acu)
    local best, bestD
    for _, e in ipairs(st.engineers or {}) do
        if not A.Gone(e) and e:GetFractionComplete() >= 1 and e:IsUnitState('Building') then
            local g = e:GetFocusUnit()
            if g and g ~= mine and not A.Gone(g) and EntityCategoryContains(st.cats.power, g) and g:GetFractionComplete() < 1 then
                local gx, gz = A.PosOf(g)
                local d = A.Dist(ax, az, gx, gz)
                if d <= kDropReach and (not bestD or d < bestD) then best, bestD = g, d end
            end
        end
    end
    if not best then return false end
    o.drops = o.drops + 1
    HelpUnit(st, A, o, acu, best, 'help', 'help', "leaves its generator (under a tenth built) to help an engineer's")
    return true
end

-- true while the commander is busy with something: our job under way, or an order not of ours (left a while)
local function Busy(st, A, o, acu)
    local job = o.job
    local idle = acu:IsIdleState()
    if not job then
        if idle then
            o.foreign = nil
            return false
        end
        o.foreign = o.foreign or st.tick
        if st.tick - o.foreign > kForeignLimit and st.tick > kForeignLimit then
            IssueClearCommands({ acu })
            o.foreign = nil
            return false
        end
        return true
    end
    o.foreign = nil
    local age = st.tick - job.tick
    local limit = job.limit or kLimit.build
    if job.kind == 'build' then
        if idle and age > 2 then
            -- (over at once twice running: the places were no good; that decision waits. Once is let pass: its
            -- reservation keeps that place off, so the next try is elsewhere)
            if job.skip then
                if age < kFailTicks then
                    o.quick[job.skip] = (o.quick[job.skip] or 0) + 1
                    if o.quick[job.skip] >= 2 then
                        o.skip[job.skip] = st.tick + kFailSkip
                        o.quick[job.skip] = 0
                    end
                else
                    o.quick[job.skip] = 0
                end
            end
            o.job = nil
            return false
        end
        if age > limit and not acu:IsUnitState('Building') then
            IssueClearCommands({ acu })
            if job.skip then o.skip[job.skip] = st.tick + kFailSkip end
            o.job = nil
            return false
        end
        if job.gen then DropForEngineer(st, A, o, acu) end
        return true
    end
    local over = (idle and age > 2) or age > limit
    -- (round 39: on his way to the hydro: the moment the engineer has begun it, he helps)
    if job.kind == 'gohydro' and not over then
        local state = HydroAt(st, A, o)
        over = state ~= 'coming'
    end
    local t = job.target
    if not over and t then
        if A.Gone(t) then
            over = true
        elseif job.kind == 'help' then
            over = t:GetFractionComplete() >= 1
        elseif job.kind == 'guard' then
            over = t:IsIdleState() or (job.hydro and HydroAt(st, A, o) == 'done')
        elseif job.kind == 'assist' then
            over = t:IsIdleState()
        end
    end
    if over then
        -- (a repair that ended at once with the building still unfinished: no hands lent for a while)
        if job.kind == 'help' and idle and age < kFailTicks and t and not A.Gone(t) and t:GetFractionComplete() < 1 then
            o.skip.help = st.tick + kFailSkip
        end
        if not idle then IssueClearCommands({ acu }) end
        o.job = nil
        return false
    end
    return true
end

-- once: the categories, the hydro near home, the map's size
local function Setup(st, A, o, acu)
    if o.ready then return end
    o.ready = true
    o.catGen = st.cats.power + st.cats.hydro
    o.catHydro = st.cats.hydro
    o.catFinish = (st.cats.power + st.cats.hydro + st.cats.factory + st.cats.mex) * categories.TECH1
    local getList = rawget(_G, 'EntityCategoryGetUnitList')
    if getList then
        local ids = getList(st.cats.hydro) or {}
        table.sort(ids)
        o.hydroId = ids[1]
    end
    local spots = A.Spots and A.Spots()
    local best, bestD
    for _, s in ipairs((spots and spots.hydro) or {}) do
        local x, z = PX(s), PZ(s)
        local d = A.Dist(x, z, st.x, st.z)
        if d <= kHydroNear and (not bestD or d < bestD) then best, bestD = { x = x, z = z }, d end
    end
    if best then
        local ok, can = pcall(acu.CanPathTo, acu, A.Ground(best.x, best.z))
        if ok and can == false then best = nil end
    end
    if best then
        best.d = bestD
        o.hydro = best
        if HydroAt(st, A, o) == 'lost' then o.hydro = nil end
    end
    local ed = EnemyDist(st, A, o)
    o.big = ed >= kBigDist
    local plan = o.hydro and string.format('a hydro %.0f away (%d extractors first, then a hand on it)', o.hydro.d,
        o.hydro.d >= kHydroFar and kHydroMexFar or kHydroMexNear) or 'no hydro near (power and extractors by income steps)'
    Say(st, A, string.format('%s plan: %s; nearest enemy start %.0f away%s', T(st.tick or 0), plan, ed,
        o.big and string.format(' (big: power to %d, the second factory air)', kPower3Big) or ''))
end

-- ---------------------------------------------------------------------------------------------------------------
-- the decision

-- (round 18, with eco/grow.lua: the factory must never wait for energy, its engineers are the growth: three extractors, then
-- the commander itself builds the hydro (100 energy for the mass of two small generators), one generator at a time, and
-- the second factory once the first has made its first engineers)
-- (round 34, r34Fac; on since ui-110) the commander's own second factory as soon as the hydro stands, more while the mass lies unused. Measured
-- 2026-12-30 against M28AI, 24 games: from 2:30 to 4:00 our mass store stood 50 to 80% full on three maps of four, with one factory to
-- 3:15 (begun at 2:28 to 2:51 by one engineer) and so one engineer in 13 s; it began its second at about 2:00, and had three or four at
-- 4:00 and half as many engineers more at 5:00. e: gross energy a second for the 2nd, 3rd and 4th, m: the store's share it wants
R34 = { from = 1000, upto = 2700, most = 2, stored = 180, e = { 0, 90, 150, 200 }, m = { 0, 0.3, 0.4, 0.45 } }
local function Fac34(st, A, o, acu, F, land, air)
    if not st.L.r34Fac or st.tick < R34.from or st.tick > R34.upto or st.landPath == false then return false end
    local k = land + air + 1
    if land < 1 or k > (st.L.r34_most or R34.most) then return false end
    if (st.energyIn or 0) < R34.e[k] or (st.massRatio or 0) < R34.m[k] or (st.brain:GetEconomyStored('MASS') or 0) < R34.stored then return false end
    -- (round 40, r40Dry; off) not with the energy store near empty: a factory asks 2,400. SCMP_028: begun at 2:09 before the first small
    -- generator, the store at 2 % at 2:45, and no extractor for two minutes
    if st.L.r40Dry and (st.energyRatio or 0) < (st.L.r40_dryE or 0.3) then
        if not o.dry40 then
            o.dry40 = true
            Decision(st, A, o, 'help', 'the second factory waits for the energy store')
        end
        return false
    end
    return F.TryFactory(st, A, o, acu, 'landFactory', 'mass unused', OutThere39(st, A, o, acu))
end

-- (round 39, r39Near; off) his own factory where he stands by the finished hydro, not at home: OutAtHydro's three numbers belong to r23Open
-- and are not there without it, so it always said no, and he walked 45 units home for each (SCMP_007: begun at 2:37, M28AI's at 1:54)
function OutThere39(st, A, o, acu)
    if not st.L.r39Near then return OutAtHydro(st, A) end
    local ax, az = A.PosOf(acu)
    local Gr = GrowMod()
    return A.Dist(ax, az, st.x, st.z) > 25 and HydroAt(st, A, o) == 'done' and Gr.Close(st) < 0.75 and Gr.Threat(st) <= 0
end

-- (round 53, r53Acu; off) he does not stand and wait. Seen 2026-12-31 on SCMP_012 and 013: his second factory done at 2:11 to 2:14, then idle to
-- 2:45 to 2:55, until the mass store was 60 % full, while mass and energy both lay unused. Now the next factory as soon as it can be paid,
-- else a generator, up to r53_e gross energy a second for each factory
local function NoWait53(st, A, o, acu, F, land, air, E)
    if not st.L.r53Acu or st.landPath == false then return false end
    local have = land + air
    if have + 1 <= (st.L.r53_fac or 4) and (st.brain:GetEconomyStored('MASS') or 0) >= (st.L.r53_mass or 200)
        and (st.energyIn or 0) >= (st.L.r53_eFac or 45) * (have + 1) and (st.energyRatio or 0) >= 0.2
        and F.TryFactory(st, A, o, acu, 'landFactory', 'no waiting', OutThere39(st, A, o, acu)) then return true end
    return E < (st.L.r53_e or 80) * have and F.TryPower(st, A, o, acu)
end

function R18Opening(st, A, o, acu, F)
    local mexes, land, air, doneLand, doneAir = F.Census(st, A)
    local factories = land + air
    if factories == 0 then
        return F.FirstFactory(st, A, o, acu)
    elseif doneLand + doneAir == 0 then
        return F.FinishNear(st, A, o, acu, st.cats.factory, 1, 60, 'finishes the first factory')
    end
    local E = (st.energyIn or 0) + F.Coming(st, A, o)
    local h = F.HydroAt(st, A, o)
    local hydro = (h == 'open' or h == 'coming' or h == 'part')
    -- (r23Open: somebody else's now: nothing waits for it any more)
    if st.L.r23Open and h == 'lost' then o.hydro = nil end
    if mexes < 3 and F.TryMex(st, A, o, acu, 'reach') then return true end
    if hydro and F.HelpHydro(st, A, o, acu) then return true end
    if Fac34(st, A, o, acu, F, land, air) then return true end
    if E < 60 and F.TryPower(st, A, o, acu) then return true end
    if mexes < 4 and F.TryMex(st, A, o, acu, 'reach') then return true end
    -- (round 23, r23Open: after the hydro he builds generators to what is wanted, eco/grow.lua's need)
    if st.L.r23Open and h == 'done' and E < ((st.eco.grow and st.eco.grow.eNeed) or 0) and F.TryPower(st, A, o, acu) then return true end
    if E < math.max(100, R18OpenE * mexes) and F.TryPower(st, A, o, acu) then return true end
    if (st.tick or 0) < R18Second and (st.massRatio or 0) < 0.6 then
        if F.TryMex(st, A, o, acu, 'home') then return true end
        if E < 60 + R18OpenE * mexes and F.TryPower(st, A, o, acu) then return true end
        if NoWait53(st, A, o, acu, F, land, air, E) then return true end
        return false
    end
    return nil
end
R18OpenE, R18Second = 20, 1800

local function Decide(st, A, o, acu)
    if st.L and st.L.r18Grow then
        local r = R18Opening(st, A, o, acu, { Census = Census, FirstFactory = FirstFactory, FinishNear = FinishNear, Coming = Coming, HydroAt = HydroAt,
            TryMex = TryMex, HelpHydro = HelpHydro, TryPower = TryPower, TryFactory = TryFactory })
        if r then return end
        -- (nothing of that due before its time: the rest below only once the second factory's time has come)
        if r == false and (st.tick or 0) < R18Second and (st.massRatio or 0) < 0.6 then return end
    end
    local mexes, land, air, doneLand, doneAir = Census(st, A)
    local factories = land + air
    local stored = st.brain:GetEconomyStored('MASS') or 0
    local E = (st.energyIn or 0) + Coming(st, A, o)
    local needE = (st.energyRatio or 1) < kNeedRatio or (st.energyIn or 0) < (st.energyAskAvg or st.energyAsk or 0)
    local piling = (st.massRatio or 0) >= kPileRatio and stored >= kPileMass
    local perMex = kEnergyPerMex * mexes
    local scope = (E >= kOutsideE) and 'outside' or 'reach'

    -- the first land factory, touching mass points (finished first if it was left part-built)
    if factories == 0 then
        if FirstFactory(st, A, o, acu) then return end
    elseif doneLand + doneAir == 0 and FinishNear(st, A, o, acu, st.cats.factory, 1, 60, 'finishes the first factory') then
        return
    end

    -- the small savers: trees with the energy nearly gone, wrecks with the mass nearly gone
    if (st.energyRatio or 1) < kEnergyEmpty and st.tick - (o.treeTick or -9999) >= kSaverGap then
        o.treeTick = st.tick
        if ReclaimAround(st, A, o, acu, kTreeReach, true, kTreeMinE, 'reclaims trees in reach (energy nearly gone)') then return end
    end
    if (st.massRatio or 1) < kMassEmpty and st.tick - (o.wreckTick or -9999) >= kSaverGap then
        o.wreckTick = st.tick
        if Wrecks(st, A, o, acu) then return end
    end

    -- the float rule
    if factories > 0 and Float(st, A, o, acu, land, air, stored) then return end

    -- a hydro near: its extractors first, then a hand on it (the hydro's energy counts as coming from then on)
    local hstate = HydroAt(st, A, o)
    if hstate == 'open' or hstate == 'coming' or hstate == 'part' then
        local target = (o.hydro.d >= kHydroFar) and kHydroMexFar or kHydroMexNear
        if mexes < target and TryMex(st, A, o, acu, scope) then return end
        if HelpHydro(st, A, o, acu) then return end
    end

    -- power and extractors by income steps
    if E < math.max(kPower1, perMex) and TryPower(st, A, o, acu) then return end
    if mexes < kMex1 and TryMex(st, A, o, acu, scope) then return end
    if E < math.max(kPower2, perMex) and TryPower(st, A, o, acu) then return end
    local mexTarget = kMex2
    if table.getn(HomePoints(st, A, o)) > kManyPoints and stored >= kSomeBanked then mexTarget = kMex2Banked end
    if mexes < mexTarget and TryMex(st, A, o, acu, scope) then return end
    local target = o.big and kPower3Big or kPower3
    if E < math.max(target, perMex) and (needE or piling) and TryPower(st, A, o, acu) then return end
    -- the second factory
    if factories < 2 and TryFactory(st, A, o, acu, NextKind(st, o, land, air), 'the second') then return end
    -- the home zone's other extractors, power to the target, points just outside its reach above 120
    if TryMex(st, A, o, acu, 'home') then return end
    if E < math.max(target, perMex) and TryPower(st, A, o, acu) then return end
    if E >= kOutsideE and TryMex(st, A, o, acu, 'outside') then return end
    -- at the target: factories to 4, extractors to 5, an air factory if none, power towards the end's while needed
    -- (round 8, E1/E2: a land factory past the second only under the T1 cap; the first air factory, which the opening's
    -- end wants, is not held)
    if factories < kFactoryCap and (stored >= kAddFactoryBank or (st.massIn or 0) > (st.massAsk or 0)) then
        local kind = NextKind(st, o, land, air)
        if ((air == 0 and kind == 'airFactory') or CapRoom(st, A)) and TryFactory(st, A, o, acu, kind) then return end
    end
    if mexes < kMexCap and TryMex(st, A, o, acu, scope) then return end
    if air == 0 and not (st.L.r15Small and st.r15m and st.r15m.noAir) and TryFactory(st, A, o, acu, 'airFactory', 'for the end of the opening') then return end
    if E < math.max(kEndEnergy, perMex) and (needE or piling) and TryPower(st, A, o, acu) then return end

    -- nothing due: a part-built building nobody is on, wrecks in reach, a hand on a busy factory
    if FinishNear(st, A, o, acu, o.catFinish, 1, kFinishReach, 'finishes a part-built building', true) then return end
    if (st.massRatio or 1) < kReclaimBelow and st.tick - (o.wreckTick or -9999) >= kSaverGap then
        o.wreckTick = st.tick
        if Wrecks(st, A, o, acu) then return end
    end
    if (st.massRatio or 0) >= kAssistAbove and Assist(st, A, o, acu) then return end
end

local function Run(st, A, o)
    local acu = st.acu
    if not acu or A.Gone(acu) then
        -- (not yet there in the first seconds; gone after it was seen: the opening is over)
        if o.sawAcu or (st.tick or 0) > 300 then Finish(st, A, o, 'the commander is gone') end
        return
    end
    o.sawAcu = true
    if (st.tick or 0) >= kEndTick then
        Finish(st, A, o, '8 minutes')
        return
    end
    Setup(st, A, o, acu)
    if Ended(st, A, o, acu) then
        Finish(st, A, o, 'its targets met')
        return
    end
    -- an enemy in reach of its guns: no orders from here (the fighting is other code's)
    if EnemyClose(st, A, acu) then
        if not o.fighting then
            o.fighting = true
            o.fights = o.fights + 1
            if not o.fightSaid or st.tick - o.fightSaid >= 600 then
                o.fightSaid = st.tick
                Say(st, A, T(st.tick) .. ' an enemy within reach of its guns: the opening gives the commander no orders while it lasts')
            end
        end
        return
    end
    o.fighting = false
    if Busy(st, A, o, acu) then return end
    Decide(st, A, o, acu)
end

-- every economy step while the opening is not done
function Step(st, A)
    if not st or not A then return end
    local o = State(st)
    if o.done then return end
    if st.r19Fight then return end   -- (round 19, early.lua: he fights)
    -- (switched off: the commander is handed back at once)
    if st.L and st.L.eco_opening == false then
        o.done = true
        o.why = 'switched off'
        return
    end
    local ok, err = pcall(Run, st, A, o)
    if not ok then
        o.errors = o.errors + 1
        if o.errors <= 3 then LOG('Reforged eco opening army ' .. tostring(st.index) .. ': error: ' .. tostring(err)) end
        -- (an opening that keeps failing hands the commander back rather than holding it idle)
        if o.errors >= 5 and not o.done then
            o.done = true
            o.why = 'errors'
            LOG('Reforged eco opening army ' .. tostring(st.index) .. ': five errors, the commander handed back')
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the first factory's early engineers

-- the first factory: the oldest land factory standing (the next oldest if it is lost)
local function IsFirst(st, A, o, factory)
    local f = o.firstFactory
    if f and not A.Gone(f) then return f == factory end
    local best, bestId
    for _, u in ipairs(st.factories or {}) do
        if not A.Gone(u) and u:GetFractionComplete() >= 1 and EntityCategoryContains(st.cats.landFactory, u) then
            local id = Id(u)
            if not bestId or id < bestId then best, bestId = u, id end
        end
    end
    o.firstFactory = best
    return best ~= nil and best == factory
end

local function Want(st, A, factory)
    if st.L and st.L.eco_opening == false then return nil end
    if A.Gone(factory) or (st.tick or 0) >= kEndTick then return nil end
    local o = State(st)
    if not IsFirst(st, A, o, factory) then return nil end
    local n = table.getn(st.engineers or {})
    local seen = A.EnemyNear(st, st.x, st.z, kEnemyNearR) or 0
    local ed = EnemyDist(st, A, o)
    -- the enemy near, from 2:30: tanks level with the engineers (kTankMin at least), one for one
    if (seen > 0 or ed < kCloseStart) and st.tick >= kTankFrom then
        local tanks = st.brain:GetCurrentUnits(st.cats.tank) or 0
        -- (round 50, r50Hands: the clock's engineers first, a tank after each second one)
        if st.L.r50Hands and seen < kStrongEnemy and n < import('/moho64ui/reforged/eco/grow.lua').HandsLeast(st) and tanks >= math.floor((n - 4) / 2) then return 1 end
        if tanks < kTankMin or tanks < n then
            o.tankDue = st.tick
            return nil, 'tank'
        end
        return 1
    end
    -- engineers first: 4 (2 to 3 with enemies seen near the start); big maps up to 12 (6 on 10 km maps)
    local want = kFirstEngineers
    if st.L.r50Hands and seen < kStrongEnemy then want = math.max(want, import('/moho64ui/reforged/eco/grow.lua').HandsLeast(st)) end
    if seen > 0 and not (st.L.r50Hands and seen < kStrongEnemy) then
        want = (seen >= kStrongEnemy) and kFirstStrongEnemy or kFirstNearEnemy
    elseif ed >= kBigDist then
        local cap = (math.max(st.mapW or 0, st.mapH or 0) <= kSmallMap) and kSmallMapEngineers or kBigEngineers
        want = math.max(want, cap)
    end
    if n < want then return 1 end
    return nil
end

-- 1 (a first-tier engineer) or nil; nil, 'tank' when a tank is due (the caller then orders no engineer from elsewhere)
function WantEngineer(st, A, factory)
    if not st or not A or not factory then return nil end
    local ok, a, b = pcall(Want, st, A, factory)
    if ok then return a, b end
    return nil
end

-- ---------------------------------------------------------------------------------------------------------------
-- (round 11, E1d) for eco/script.lua, M28's observed opening (st.L.eco_e1d): the opening's placement and its look at
-- enemies in reach. While the script runs eco/eco.lua does not call Step; the script makes the state (Hold: the
-- commander held from ai.lua's own code as while the opening runs) and hands the commander over (HandOver).

-- the first hydrocarbon plant's blueprint in the game (as Setup reads it)
local function HydroIdOf(st)
    local getList = rawget(_G, 'EntityCategoryGetUnitList')
    if not getList then return nil end
    local ids = getList(st.cats.hydro) or {}
    table.sort(ids)
    return ids[1]
end

-- the first land factory's place where the commander stands, touching mass points: x, z, points touched (0: none), or nil
function FirstFactoryAt(st, A, acu, fid)
    return FirstFactoryPlace(st, A, { hydroId = HydroIdOf(st) }, acu, fid)
end

-- a free place for building `id` touching a host square of size cs at (cx, cz), or nil
function AdjacentPlace(st, A, id, cx, cz, cs)
    return AdjacentTo(st, A, id, cx, cz, cs)
end

-- an enemy that fights within its weapon range and kFightMargin of the commander
function EnemyInReach(st, A, acu)
    return EnemyClose(st, A, acu)
end

-- a place to build on: no enemy that fights there now, no danger remembered
function SafeAt(st, A, x, z)
    return Safe(st, A, x, z)
end

-- a place held for a build whose builder is still on it
function ReservedAt(st, A, x, z, tol)
    return Reserved(st, A, x, z, tol)
end

-- the opening's state made, not done
function Hold(st)
    State(st)
end

-- the opening done: the commander goes to ai.lua's own code (a build under way goes on)
function HandOver(st, A, why)
    local o = State(st)
    if o.done then return end
    o.done = true
    o.doneTick = st.tick
    o.why = why or 'handed over'
    o.job = nil
    Say(st, A, string.format('%s the opening handed over (%s)', T(st.tick or 0), o.why))
end
