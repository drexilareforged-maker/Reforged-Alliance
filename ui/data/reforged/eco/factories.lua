-- Reforged AI, the economy (round 7, 2026-12-03 night): factory count, land or air, and tech timing.
--
-- Ours, written for this project from the plain-words description archive/ai-plans/m28-clean-room-economy.md
-- (features 7 and 8); nothing of it comes from another AI's code. The contract every eco module follows:
-- archive/ai-plans/round-7-build-contract.md.
--
-- Jobs(st, A, zone, out)     the home zone's factory jobs for the job board (eco/board.lua):
--     50   early factories: from ~110 E/s, 10 mass/s and 100 banked, once 3:20 have passed (or 15 mass/s, or a 5 km
--          map): two, four with 3+ mass points in the zone, plus the extras (small map from the bank, out-teching a
--          near enemy we have seen, the enemy still tier 1 as far as we have seen with 300-800 banked, 2+ extractor
--          upgrades under way)
--     100  more factories as the mass piles up: one per 12 mass/s of income at T1 (22 at T2, 55 at T3) and more on a
--          60%+ store with no mass stall for two minutes; always a second; none while factories sat idle or energy stalls
--     finish first: each part-built factory in the zone gets helpers (at the same priority), and no new factory of a
--     kind is begun while one of that kind stands part-built, unless the mass is high
--     land or air by the distance to the nearest enemy start: near (< 350) 5 land first (4 with an air factory), then
--     one air per four land; 350-500 2 land, then one to one; far 4 to 1 land first, then 1 to 4 air per land
-- Step(st, A)               tech timing: a T1 factory goes up after the units it has made (27-35: fewer on a high
--     income or once we have T2, more on low power), gated by its zone (no other upgrade there, no enemies), power
--     (200 E/s, 400 for air; no stall), the neighbour zones' extractor engineers and 1.5 engineers per mass point
--     (else engineers first); the first tier-2 land factory at 40 mass/s and 250 E/s with no extractor going up; T3
--     land after 4-6 T2 land factories at home with 90 mass/s or a T3 / four T2 extractors; T3 air after ~5 T2 aircraft
--     (15 units) from that factory, at once if we have seen enemy T3 air; one upgrade at a time until a T2 factory
--     stands. Never on a factory that is building: the order goes in when it stands idle.
--     And the bookkeeping: units each factory has begun, factories sitting idle, the enemy tech we have seen.
-- WantEngineer(st, A, f)    the tier of engineer this idle factory should make now, or nil (army units): the opening
--     first while it runs, then a factory's own "engineers before my upgrade", then the board's EngineersWanted.
--
-- State: st.eco.factories. On units: f.EcoMade / f.EcoMadeTop (units it has begun / of its own tier), f.EcoFocus,
-- f.EcoIdleAt, f.EcoUpgradeIssued (the tick we ordered its upgrade: ai.lua's Factories should leave the factory alone
-- that tick, the engine shows 'Upgrading' a tick later), f.EcoEngFirst, f.EcoEngineerBp (the engineer blueprint the
-- tier WantEngineer returned stands for), eng.EcoFactory (an engineer's factory job).
-- Lua 5.0 (the game's): table.getn, no '#', no '%'. Deterministic: decisions over lists sorted by entity id.

-- ---------------------------------------------------------------------------------------------------------------
-- the numbers (rounded, from the description; the tuning may change them)

-- early factories, the home zone (priority 50)
kEarlyPriority = 50
kEarlyEnergy = 60           -- gross energy income per second
kEarlyMass = 7              -- mass income per second
kEarlyBanked = 100          -- mass in store
kEarlyTick = 1200           -- 2:00 of game time (the description's 3:20; round 7's first test: the 2nd factory came at 4:54, M28 had 5) ...
kEarlyIncome = 10           -- ... or this much mass income, or a small map
kSmallMap = 256             -- a 5 km map
kEarlyBase = 2              -- at least two
kEarlyRich = 4              -- four with this many mass points in the zone:
kEarlyRichPoints = 3
kEarlyCap = 8
kSmallExtraMax = 3          -- small maps: one more per 200 banked, three at most
kSmallBankPerExtra = 200
kOutTechExtra = 2           -- we out-tech a near enemy (by what we have seen of it)
kEnemyT1BankLow = 300       -- the enemy still tier 1 (seen): one more at 300 banked, four at 800
kEnemyT1BankHigh = 800
kEnemyT1ExtraMax = 4
kMexUpExtraAt = 2           -- this many extractor upgrades under way: one more
kMexUpExtra = 1

-- more factories (priority 100)
kMorePriority = 100
kPerTier = { 8, 16, 40 }    -- mass/s of income one factory of the tier stands for
kAlwaysFactories = 2        -- always a second factory (once the opening is over or 3:20 have passed)
kFloatRatio = 0.6           -- mass store share that counts as piling up ...
kFloatRich = 0.9            -- ... two at once from this
kFloatNoStallTicks = 1200   -- ... with no mass stall for two minutes
kIdleBlockTicks = 300       -- a land factory sat idle in the last 30 s: no more factories
kEnergyStallTicks = 100     -- an energy stall in the last 10 s: no more factories
kMaxFactories = 30
kMassHighRatio = 0.6        -- "mass is high": a new factory even while one stands part-built

-- land or air
kNear = 350
kMid = 500
kFar = 1000                 -- the far rule reaches its extreme here
kNearLandFirst = 5
kNearLandFirstWithAir = 4
kNearAirPerLand = 0.25
kMidLandFirst = 2
kMidAirPerLand = 0.34   -- (the integrator, round 7: the description says one to one; M28 in our games builds about 9 land to 1 air)
kFarLandFirstMax = 4
kFarLandFirstMin = 1
kFarAirPerLandMin = 1
kFarAirPerLandMax = 4

-- the jobs
kNewBP = 10                 -- one engineer begins a factory ...
kHelpBP = 15                -- ... and helpers finish it (more when the mass is high)
kHelpBPRich = 25
kHelpMax = 6
kHoldTicks = 600            -- a begun factory's place is held this long
kPendingTicks = 300         -- a factory order not yet begun counts as on its way this long
kGraceTicks = 30            -- an engineer idle this long after its start is done
kPlaceRingsNear = 8
kPlaceRingsFar = 16
kHomeRadius = 120           -- the home base: this near our start (whatever zone the grid gives it)

-- tech timing
kDecideTicks = 20           -- the upgrade choice is made this often; the order goes in when the factory is idle
kPlanTicks = 45             -- a choice not carried out by then is dropped (made again if it still holds)
kUnitsBase = 31             -- a T1 land factory goes up after this many units ...
kUnitsLess = 4              -- ... fewer on a high income, fewer again once we have T2 ...
kUnitsMore = 4              -- ... more while power is low
kUnitsMin = 20
kUnitsMax = 40
kHighIncome = 40            -- mass/s
kAirUnitsT1 = 20            -- a T1 air factory goes up after this many units
kUpEnergyLand = 200         -- gross E/s for a land factory's upgrade
kUpEnergyAir = 400          -- ... an air factory's
kEngPerPoint = 1.5          -- engineers standing per mass point of the zone, else engineers first
kEngFirstTicks = 300        -- a factory's "engineers first" holds this long unless renewed
kHQMass = 40                -- the first T2 land factory by the income: mass/s ...
kHQEnergy = 250             -- ... and E/s, with no extractor going up
kT3LandT2Factories = 5      -- T3 land after this many T2 land factories at home (4 on a rich income, 6 on low power)
kT3LandRich = 120
kT3LandMass = 90            -- ... and this much mass/s, or a T3 extractor, or this many T2 ones:
kT3LandT2Mex = 4
kR17T3T2 = 2                -- ([r17-2a] r17Tech: T2 land factories at home for T3 land from the level's t3At income)
kR17TopSlack = 12           -- ([r17-2a] r17EngCap: T2/T3 builders this many over the board's engineer cap)
kR17SinkIdle = 3            -- ([r17-2a] r17Sink: idle factories that hold the full store's new factory)
kT3LandEnergy = 500         -- (not in the description: a T3 factory's draw wants a T2 power base)
kFewTopEngineers = 2        -- fewer T2+ engineers than this: one first, before a T3 upgrade
kAirT3Units = 5             -- T3 air after this many T2 aircraft from the factory ...
kAirT3AnyUnits = 15         -- ... or this many units
kAirT3Mass = 60             -- (not in the description: the T3 air upgrade is dear)
kAirT3Energy = 1000
kEnemyRadius = 60           -- no enemy this near the factory
kZoneUpgrades = 1           -- factory upgrades at once in one zone ...
kZoneUpgradeIncomeStep = 100 -- ... one more per this much mass/s (0: never more)
kIssuedTicks = 30           -- our upgrade order counts as under way this long before the engine shows it
kRunTicks = 300             -- a neighbour zone an engineer ran from lately is not "waiting"

-- the rest
kScanTicks = 100            -- the enemy tech we have seen, looked at every 10 s
kLogTicks = 600             -- a status line a minute
kFallbackEngineers = 8      -- with no board: keep this many engineers
kOpeningAskTicks = 4800     -- the opening's WantEngineer is asked to 8:00 even once it is done (its own window)

-- round 8, track E (archive/ai-plans/round-8-plan.md); each rule behind its flag in st.L, off by default (eco2 is the
-- baseline). E2 is meant on top of E1.
-- E1 (st.L.eco_e1): the early army
kE1From = 1800              -- from 3:00 each land factory alternates engineer and army unit (before, the opening's rules)
kE1CapPer = 8               -- T1 factories (standing, going up, part-built, on the way; land and air): one per this
kE1CapMin = 2               --     much mass/s of income, and this many at least
-- E2 (st.L.eco_e2): tech in place of width
kE2CapTick = 4800           -- after 8:00 the T1 cap is one per kE2CapPer mass/s
kE2CapPer = 10
kE2ReserveFrom = 3600       -- from 6:00 this share of the income is the upgrades' (eco/upgrades.lua keeps the same two
kE2Reserve = 0.25           --     numbers): the factory counts work from the rest, and no float factory while the
                            --     extractor upgrades could use more of it
kE2HQFrom = 3600            -- the first T2 land factory (HQ) upgrade: from 6:00 when the mass is not stalling ...
kE2HQBy = 3900              -- ... and from 6:30 whatever the mass, energy permitting: no energy stall, and ...
kE2HQEnergyStore = 0.5      -- ... the energy store half full or kHQEnergy E/s of income

-- round 9, E1b, the early rule (st.L.eco_e1b; off by default; meant with m28eco on, in place of eco_e1:
-- archive/ai-plans/round-9-plan.md section 2). With it off nothing below is read.
kE1bNoCapUntil = 6000       -- no T1 factory cap before 10:00 (then E1's / E2's, as their flags say)
kE1bFirstUntil = 1800       -- before 3:00 the first land factory makes engineers back to back ...
kE1bFirstEngineers = 10     -- ... while we have fewer than this (standing and being made)
kE1bLineTicks = { 1800, 3000, 3600, 4800 }  -- the engineer line: from 3:00 the land factories alternate engineer and
kE1bLine = { 10, 26, 45, 65 }               --     tank below it (10 at 3:00, 26 at 5:00, 45 at 6:00, 65 at 8:00,
                            --     straight lines between, held after), and make tanks only at or over it ...
kE1bLineHoldUntil = 4800    -- ... until 8:00; after, at or over the line the board's wants, still alternating
kE1bLand = 2                -- the early set by 3:00: two land factories ...
kE1bAir = 1                 -- ... and an air factory,
kE1bFactoryFrom = 1200      -- ... listed from 2:00 (the first factory standing) ...
kE1bFactoryPriority = 12    -- ... at this priority (after power's 10, ahead of power 15, reclaim and extractors) ...
kE1bHelpBP = 20             -- ... a part-built one of the set wants this much build power (4 T1 engineers)
kE1bFloatRatio = 0.5        -- the float rule: the mass store over this: power under its floor (eco/power.lua), else a
kE1bFloatPriority = 50      --     factory when every land factory is busy (at this priority), else engineers

-- round 10, E1c, the reference line (st.L.eco_e1c; off by default; meant with m28eco on and without eco_e1 / eco_e1b:
-- archive/ai-plans/round-10-plan.md, "Eco (E1c)"; the shortfalls are eco/pace.lua's st.eco.e1c). With it off nothing
-- below is read.
kE1cOpeningUntil = 1800     -- before 3:00 the opening's word on its first factory stands (its engineers, its tanks)
kE1cEngOver = 1.5           -- an engineer serves the board's items (factories, extractors, energy) only while we have
                            --     fewer than this many times the reference's engineers
kE1cTankMass = 55           -- (an army unit ordered since the last count: about a T1 tank's mass)
kE1cBoardItems = { 'mex', 'energy', 'fac' }   -- the items engineers serve through the board (tie order)
kE1cNewMax = 3              -- factories behind: engineers on the new-factory job, one per factory short, at most this
kE1cT2From = 3600           -- T2 factories from 6:00, when they are the most behind:
kE1cT2Every = 300           -- ... one upgrade begun at most every 30 s ...
kE1cT2EnergyStore = 0.5     -- ... energy permitting: no stall, and the store half full or kHQEnergy E/s of income

-- round 12, P2 (st.L.eco_r12board; archive/ai-plans/round-12-plan.md, P2): from 10:00 one T1 factory (land and air,
-- standing, part-built, on the way) per kR12CapPer mass/s of income, through the T1 cap above (none on a store over
-- 80%, as there). With the flag off nothing below is read.
kR12CapFrom = 6000
kR12CapPer = 10
-- and (E1c's turn of a land factory) engineers for the reclaim by value: while the board finds reclaim for the engineers
-- it tries (st.eco.board.r12.recWant) and we have fewer than kR12EngOfRef x the reference's engineers, every other unit of each
-- land factory a T1 engineer
kR12EngOfRef = 1.0

-- round 13, B (st.L.r13Spend, from the plan's hand-over; archive/ai-plans/round-13-plan.md, B): tech in order, one factory
-- upgrade at a time: the T2 land HQ, then a T2 air HQ, then T1 land factories up to support factories (the cheapest
-- T2 land factory they may go up to; kR13Ups at once) to kR13T2Land T2 land factories, then the T3 land HQ (from
-- kR13T3From with kR13T3Mass mass/s); no other factory upgrades; once a T2 land factory stands, new factories only of tier 2 (support
-- factories, begun by T2 engineers) in place of more T1 ones (air: a first one may be T1); factories in all at most one
-- per kR13FacPer mass/s (kR13FacMin at least). With the flag off nothing below is read.
kR13T3From = 9600
kR13T3Mass = 150
kR13FacPer = 10
kR13FacMin = 4
kR13HQEnergyStore = 0.3
kR13T2Land = 4              -- (after the HQs, T1 land factories go up to support factories, kR13Ups at once, to this many T2)
kR13Ups = 2
kR13WaitTicks = 30           -- (a tech step's factory busy this long: its build is dropped for the upgrade)

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local Loaded = {}
local function Mod(name)
    local m = Loaded[name]
    if m == nil then
        local ok, r = pcall(import, '/moho64ui/reforged/eco/' .. name .. '.lua')
        if ok and r then m = r else m = false end
        Loaded[name] = m
    end
    if m then return m end
    return nil
end

local function On(st)
    if not st or not st.brain or not st.L then return false end
    return st.L.eco_factories ~= false
end

local function State(st)
    st.eco = st.eco or {}
    local S = st.eco.factories
    if not S then
        S = { why = {}, begun = 0, started = 0, helped = 0, handed = 0, made = 0, enemyTech = 1, enemyT3Air = false,
              lastMassStall = 0, logTick = 0, upTick = -9999, scanTick = -9999, handTick = -1, handNow = { 0, 0, 0 },
              early = 0, more = 0, engWant = { 0, 0, 0 }, censusTick = -1, pendTick = -1 }
        st.eco.factories = S
    end
    return S
end

local function Why(S, what)
    S.why[what] = (S.why[what] or 0) + 1
    return false
end

local function Id(u)
    return tonumber(u:GetEntityId()) or 0
end

local function Tier(t)
    if type(t) ~= 'number' or t < 1 then return 1 end
    if t > 3 then return 3 end
    return math.floor(t)
end

local function Log(st, A, text)
    if A and type(A.Log) == 'function' then
        A.Log(st, 'factories', text)
    else
        LOG(string.format('Reforged eco factories army %d: %s', st.index or 0, text))
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the economy as the rules read it

local function MassIn(st)
    return st.massInAvg or st.massIn or 0
end

local function Stored(st)
    return st.brain:GetEconomyStored('MASS') or 0
end

local function MassHigh(st)
    return (st.massRatio or 0) >= kMassHighRatio
end

-- mass short: the store nearly empty with the spending above the income
local function MassShort(st)
    return (st.massRatio or 1) < 0.1 and (st.massIn or 0) < (st.massAsk or 0)
end

local function MassStalled(st)
    local sl = st.eco and st.eco.stall
    if sl and sl.mass then return true end
    return (st.massRatio or 1) < 0.01 and (st.massIn or 0) < (st.massAsk or 0) * 0.7
end

-- an energy stall now (power.lua's flag, the stall manager's, or the store itself)
local function EnergyStalled(st)
    local p = st.eco and st.eco.power
    local sl = st.eco and st.eco.stall
    if p and p.stalled then return true end
    if sl and sl.energy then return true end
    return (st.energyRatio or 1) < 0.05 and (st.energyIn or 0) < (st.energyAsk or 0)
end

-- ... or in the last ten seconds
local function EnergyStalledLately(st)
    -- (the integrator, round 7's first test: with the mass store this full a short energy dip held every new factory
    -- back 22 times a minute while +50 mass a second went to waste; the power module now builds power then too)
    if (st.massRatio or 0) >= kFloatRich then return false end
    if EnergyStalled(st) then return true end
    local p = st.eco and st.eco.power
    return p ~= nil and p.stallTick ~= nil and (st.tick or 0) - p.stallTick < kEnergyStallTicks
end

local function PowerLow(st)
    local p = st.eco and st.eco.power
    return (p and p.low) and true or false
end

local function OpeningDone(st)
    local o = st.eco and st.eco.opening
    if not o or (st.L and st.L.eco_opening == false) then return true end
    return o.done and true or false
end

-- (round 13, B) the spending shares run: the flag on, the plan not running
local function R13On(st)
    if not (st.L and st.L.r13Spend) then return false end
    local P = st.eco and st.eco.plan
    return not (P and P.active)
end

-- (round 13, B) the engineer tier a new factory job wants: tier 2 (support factories) once a T2 land factory stands,
-- T1 air only for a first air factory; nil: no such job
local function R13Mt(st, C, kind, mt)
    if C.landTier[2] + C.landTier[3] == 0 then return mt end
    if kind == 'airFactory' and C.air == 0 then return mt end
    if kind == 'airFactory' and (st.airTech or 0) < 2 then return nil end
    return math.max(mt or 1, 2)
end

-- (round 10, E1c) the reference line's state (eco/pace.lua), or nil: the flag off, or no reference
local function E1cState(st)
    if not (st.L and st.L.eco_e1c) then return nil end
    local E = st.eco and st.eco.e1c
    if E and E.short and E.ref and E.ours and E.cnt then return E end
    return nil
end

-- (E1c) the share of the reference we are short of (eco/pace.lua's Share)
local function E1cShare(ref, ours)
    if ref <= 0 then
        if ours > 0 then return -1 end
        return 0
    end
    local s = (ref - ours) / ref
    if s < -1 then s = -1 end
    return s
end

-- (E1c) is the item the most behind of all (ties count), and behind?
local function E1cMost(E, item)
    local s = E.short[item] or 0
    return s > 0 and s >= (E.maxShort or 0) - 0.000001
end

-- the nearest enemy start (public knowledge), or nil
local function NearestEnemy(st)
    local best
    for _, e in (st.enemies or {}) do
        if e.x and e.z then
            local d = VDist2(st.x, st.z, e.x, e.z)
            if not best or d < best then best = d end
        end
    end
    return best
end

-- ---------------------------------------------------------------------------------------------------------------
-- zones

local function ZoneById(st, id)
    local zones = st.eco and st.eco.zones
    if not zones or id == nil then return nil end
    local z = zones[id]
    if type(z) == 'table' and z.id == id then return z end
    for i = 1, table.getn(zones) do
        if type(zones[i]) == 'table' and zones[i].id == id then return zones[i] end
    end
    return nil
end

-- the zone a unit stands in (cached on the unit for a minute: factories do not move), or nil without zones
local function ZoneOf(st, A, u)
    if u.EcoZoneId and (st.tick or 0) - (u.EcoZoneTick or 0) < 600 then
        local z = ZoneById(st, u.EcoZoneId)
        if z then return z end
    end
    if not (st.eco and st.eco.zones and st.eco.zones[1]) then return nil end
    local Z = Mod('zones')
    if not (Z and Z.ZoneAt) then return nil end
    local x, zz = A.PosOf(u)
    local ok, r = pcall(Z.ZoneAt, st, x, zz)
    if ok and type(r) == 'table' then
        u.EcoZoneId, u.EcoZoneTick = r.id, st.tick or 0
        return r
    end
    return nil
end

-- (the base near our start counts as the home zone whatever cell of the grid it falls in: the regions grow from the
-- mass points, and a neighbour's can reach into the base)
local function InZone(st, A, zone, u)
    local x, z = A.PosOf(u)
    if zone.home and A.Dist(x, z, st.x, st.z) < kHomeRadius then return true end
    local zr = ZoneOf(st, A, u)
    if zr then return zr.id == zone.id end
    return A.Dist(x, z, zone.x, zone.z) < kHomeRadius
end

local function Home(st, A, r, zone)
    if zone and zone.home then return true end
    return A.Dist(r.x, r.z, st.x, st.z) < kHomeRadius
end

local function HomeZone(st)
    local E = st.eco
    if not E or not E.zones then return nil end
    local z = ZoneById(st, E.homeZone)
    if z then return z end
    for i = 1, table.getn(E.zones) do
        if type(E.zones[i]) == 'table' and E.zones[i].home then return E.zones[i] end
    end
    return nil
end

-- a factory's zone for the upgrade rules (the home zone for the base round our start), and a key for counting
-- upgrades per zone
local function UpZone(st, A, r)
    local z = ZoneOf(st, A, r.f)
    if Home(st, A, r, z) then
        local h = HomeZone(st) or z
        return h, 'home'
    end
    if z then return z, z.id end
    return nil, 0
end

-- the zone's mass points (hydrocarbon points left out)
local function MassPoints(zone)
    local n = 0
    for _, p in ((zone and zone.points) or {}) do
        if not p.hydro then n = n + 1 end
    end
    return n
end

-- ---------------------------------------------------------------------------------------------------------------
-- counts (each made once a tick)

-- our engineers by tier: standing, and being made
local function Engineers(st, A, S)
    if S.eng and S.engTick == st.tick then return S.eng end
    local E = { done = { 0, 0, 0 }, making = { 0, 0, 0 }, total = 0 }
    for _, e in (st.engineers or {}) do
        if not A.Gone(e) then
            local t = Tier(A.Fact(e:GetUnitId()).tech)
            if e:GetFractionComplete() >= 1 then
                E.done[t] = E.done[t] + 1
                E.total = E.total + 1
            else
                E.making[t] = E.making[t] + 1
            end
        end
    end
    S.eng, S.engTick = E, st.tick
    return E
end

-- engineers of tier t or better, standing and being made
local function EngineersAtLeast(E, t)
    local n = 0
    for k = Tier(t), 3 do n = n + E.done[k] + E.making[k] end
    return n
end

-- our extractors: going up, and standing at T2 / T3
local function Mexes(st, A, S)
    if S.mex and S.mexTick == st.tick then return S.mex end
    local M = { up = 0, t2 = 0, t3 = 0 }
    for _, m in (st.mexes or {}) do
        if not A.Gone(m) and m:GetFractionComplete() >= 1 then
            if m:IsUnitState('Upgrading') then M.up = M.up + 1 end
            local t = A.Fact(m:GetUnitId()).tech
            if t == 2 then M.t2 = M.t2 + 1 elseif t >= 3 then M.t3 = M.t3 + 1 end
        end
    end
    S.mex, S.mexTick = M, st.tick
    return M
end

local function FactoryAt(st, A, x, z)
    local list = st.brain:GetUnitsAroundPoint(categories.STRUCTURE * categories.FACTORY, A.Ground(x, z), 3, 'Ally') or {}
    for _, u in list do
        if not A.Gone(u) and u:GetArmy() == st.index then return true end
    end
    return false
end

-- Our land and air factories, each counted once: the shell an upgrade builds on the old factory's spot is not a
-- second factory. C.list (all, by id), C.part (part-built), C.upgrading (going up, at their present tier),
-- C.landTier / C.airTier (standing, by tier), C.capacity (mass/s of income the factories stand for).
local function Census(st, A, S)
    if S.census and S.censusTick == st.tick then return S.census end
    local C = { list = {}, part = {}, upgrading = {}, total = 0, land = 0, air = 0,
                landTier = { 0, 0, 0 }, airTier = { 0, 0, 0 }, capacity = 0 }
    local factories = st.factories or {}
    local shells, ups = {}, {}
    for _, f in factories do
        if not A.Gone(f) and f:GetFractionComplete() >= 1 and f:IsUnitState('Upgrading') then
            local fu = f:GetFocusUnit()
            if fu and not A.Gone(fu) then shells[Id(fu)] = true end
            local x, z = A.PosOf(f)
            table.insert(ups, { x = x, z = z })
        end
    end
    for _, f in factories do
        if not A.Gone(f) then
            local isAir = EntityCategoryContains(categories.AIR, f)
            local isLand = (not isAir) and EntityCategoryContains(categories.LAND, f)
            if isAir or isLand then
                local id = Id(f)
                local x, z = A.PosOf(f)
                local done = f:GetFractionComplete() >= 1
                local shell = false
                if not done then
                    if shells[id] then
                        shell = true
                    else
                        for _, u in ups do
                            if math.abs(u.x - x) < 1.5 and math.abs(u.z - z) < 1.5 then
                                shell = true
                                break
                            end
                        end
                    end
                end
                if not shell then
                    local tech = Tier(A.Fact(f:GetUnitId()).tech)
                    local upgrading = false
                    if done then
                        upgrading = f:IsUnitState('Upgrading') or (f.EcoUpgradeIssued ~= nil and st.tick - f.EcoUpgradeIssued < kIssuedTicks)
                    end
                    local r = { f = f, id = id, air = isAir, tech = tech, done = done, x = x, z = z, upgrading = upgrading and true or false }
                    -- ([r17-2a] r17Sink: the finished factories standing idle, and the tier-1 land ones among them)
                    if st.L.r17Sink and done and not upgrading and f:IsIdleState() and not f:IsPaused() then
                        C.idle = (C.idle or 0) + 1
                        if tech == 1 and not isAir then C.idleLand1 = (C.idleLand1 or 0) + 1 end
                    end
                    -- (round 19, r19Outlet: the idle ones, the first to go up)
                    if st.L.r19Outlet and done and not upgrading and f:IsIdleState() and not f:IsPaused() then
                        r.idle = true
                        if not isAir and tech == 1 and not st.L.r17Sink then C.idleLand1 = (C.idleLand1 or 0) + 1 end
                    end
                    table.insert(C.list, r)
                    C.total = C.total + 1
                    if isAir then C.air = C.air + 1 else C.land = C.land + 1 end
                    if done then
                        local tt = C.landTier
                        if isAir then tt = C.airTier end
                        tt[tech] = tt[tech] + 1
                        if r.upgrading then table.insert(C.upgrading, r) end
                    else
                        table.insert(C.part, r)
                    end
                    C.capacity = C.capacity + kPerTier[tech]
                end
            end
        end
    end
    local byId = function(a, b) return a.id < b.id end
    table.sort(C.list, byId)
    table.sort(C.part, byId)
    table.sort(C.upgrading, byId)
    S.census, S.censusTick = C, st.tick
    return C
end

-- Factory orders on their way (an engineer or the commander walking to the place, nothing standing there yet), by
-- kind. Read off the builders' jobs (A.Build's eng.ReforgedJob), so the opening's are counted too.
local function Pending(st, A, S)
    if S.pend and S.pendTick == st.tick then return S.pend end
    local P = { land = 0, air = 0, t1 = 0 }
    local function look(e)
        if A.Gone(e) then return end
        local j = e.ReforgedJob
        if not (j and j.kind == 'factory' and j.id and j.x and j.z) then return end
        if st.tick - (j.tick or 0) >= kPendingTicks or e:IsIdleState() then return end
        -- (an engineer the board has since given another job is not on its way to this one)
        local rec = e.EcoJob
        if rec and e ~= st.acu and type(rec.key) == 'string' and string.sub(rec.key, 1, 8) ~= 'factory:' then return end
        if FactoryAt(st, A, j.x, j.z) then return end
        if A.Fact(j.id).air then P.air = P.air + 1 else P.land = P.land + 1 end
        -- (round 8: the tier-1 ones, for the T1 cap)
        if (A.Fact(j.id).tech or 1) <= 1 then P.t1 = P.t1 + 1 end
    end
    for _, e in (st.engineers or {}) do look(e) end
    if st.acu then look(st.acu) end
    S.pend, S.pendTick = P, st.tick
    return P
end

-- ---------------------------------------------------------------------------------------------------------------
-- round 8, track E: the T1 cap (E1, E2) and the upgrades' reserve (E2)

local function Clock(t)
    return string.format('%d:%02d', math.floor(t / 600), math.mod(math.floor(t / 10), 60))
end

-- the T1 factory cap now (one per kE1CapPer mass/s; E2: one per kE2CapPer after 8:00; E1b: none before 10:00), or nil
-- (no flag)
local function CapT1(st)
    local L = st.L
    if not L then return nil end
    if R18(st) then return nil end
    local per
    if L.eco_e1b then
        -- (round 9, E1b: no cap before 10:00; from then E1's, and E2's over it, whatever E2's own start)
        if (st.tick or 0) < kE1bNoCapUntil then return nil end
        if L.eco_e1 then per = kE1CapPer end
        if L.eco_e2 then per = kE2CapPer end
    else
        if L.eco_e1 then per = kE1CapPer end
        if L.eco_e2 and (st.tick or 0) >= kE2CapTick then per = kE2CapPer end
    end
    -- (round 12, P2: after 10:00 one T1 factory per kR12CapPer mass/s)
    if L.eco_r12board and (st.tick or 0) >= kR12CapFrom then per = kR12CapPer end
    if not per then return nil end
    -- (the integrator, round 8's first E1 games: the cap held new factories 30 to 55 times a minute with the mass store
    -- at 100% and 2 to 3 factories; a full store means too few factories, so no cap then, and the income read now, not
    -- the smoothed one that lags a growing economy)
    if (st.massRatio or 0) >= 0.8 then return nil end
    return math.max(kE1CapMin, math.floor(math.max(st.massIn or 0, MassIn(st)) / per))
end

-- our T1 factories against the cap, land and air: standing (going up too), part-built and on the way
local function CountT1(st, A, S)
    local C = Census(st, A, S)
    local P = Pending(st, A, S)
    local n = C.landTier[1] + C.airTier[1] + P.t1
    for _, r in C.part do
        if r.tech <= 1 then n = n + 1 end
    end
    return n
end

-- the income the factory counts work from: from 6:00 (E2) without the upgrades' reserve
local function FactoryIncome(st, mi)
    if st.L and st.L.eco_e2 and (st.tick or 0) >= kE2ReserveFrom then return mi * (1 - kE2Reserve) end
    return mi
end

-- (E2) could the extractor upgrades use more of their reserve now? (eco/upgrades.lua's word)
local function ReserveOpen(st)
    if not (st.L and st.L.eco_e2) or (st.tick or 0) < kE2ReserveFrom then return false end
    local U = st.eco and st.eco.upgrades
    return (U and U.reserveOpen) and true or false
end

-- ---------------------------------------------------------------------------------------------------------------
-- land or air

-- the air factories wanted beside `land` land factories, by the distance to the nearest enemy start
local function AirWanted(st, land, air)
    local d = NearestEnemy(st) or kFar
    local first, per
    if d < kNear then
        first = kNearLandFirst
        if air > 0 then first = kNearLandFirstWithAir end
        per = kNearAirPerLand
    elseif d < kMid then
        first, per = kMidLandFirst, kMidAirPerLand
    else
        local t = math.min(1, math.max(0, (d - kMid) / math.max(1, kFar - kMid)))
        first = math.floor(kFarLandFirstMax - (kFarLandFirstMax - kFarLandFirstMin) * t + 0.5)
        per = kFarAirPerLandMin + (kFarAirPerLandMax - kFarAirPerLandMin) * t
    end
    if land < first then return 0 end
    return 1 + math.floor((land - first) * per)
end

-- (round 22, r22Types: what the game's options forbid, types.lua)
local function Types() return import('/moho64ui/reforged/types.lua') end

-- the kind of the next factory: 'landFactory' or 'airFactory'
local function NextKind(st, A, C, P)
    local land, air = C.land + P.land, C.air + P.air
    if st.L.r22Types and Types().NoAir(st) then return 'landFactory' end   -- (round 22: no aircraft allowed)
    if st.landPath == false then
        -- (an island start: one land factory for the engineers, the rest air)
        if land < 1 then return 'landFactory' end
        return 'airFactory'
    end
    -- (round 15 M, r15Small: a small map's air factory waits for three land factories and for 6:00 or their aircraft)
    if st.L.r15Small and st.r15m and st.r15m.noAir then return 'landFactory' end
    -- ([r17-2a] r17Sink: no new air factory while one of ours stands idle: the air rule (ai.lua Factories, the fields'
    -- levels) caps the aircraft, and on a full store SCMP_028 Extreme stood 23 T1 air factories, 22 of them idle)
    if st.L.r17Sink then
        for _, r in C.list do
            if r.air and r.done and not r.upgrading and not A.Gone(r.f) and r.f:IsIdleState() and not r.f:IsPaused() then
                return 'landFactory'
            end
        end
    end
    if air < AirWanted(st, land, air) then return 'airFactory' end
    return 'landFactory'
end

-- ---------------------------------------------------------------------------------------------------------------
-- how many factories

-- the early factories wanted in the home zone (priority 50); 0 while the economy is not there yet
local function EarlyTarget(st, A, S, zone, C, mi, stored)
    if not zone.home then return 0 end
    local small = math.max(st.mapW or 1024, st.mapH or 1024) <= kSmallMap
    if (st.energyIn or 0) < kEarlyEnergy or mi < kEarlyMass or stored < kEarlyBanked then
        Why(S, 'early: economy')
        return 0
    end
    if (st.tick or 0) < kEarlyTick and mi < kEarlyIncome and not small then
        Why(S, 'early: too soon')
        return 0
    end
    local n = kEarlyBase
    if MassPoints(zone) >= kEarlyRichPoints then n = kEarlyRich end
    local extra = 0
    if small then extra = math.max(extra, math.min(kSmallExtraMax, math.floor(stored / kSmallBankPerExtra))) end
    local d = NearestEnemy(st)
    local ours = math.max(st.landTech or 0, st.airTech or 0)
    if d and d < kNear and ours > (S.enemyTech or 1) then extra = math.max(extra, kOutTechExtra) end
    if (S.enemyTech or 1) <= 1 and stored >= kEnemyT1BankLow then
        local span = math.max(1, kEnemyT1BankHigh - kEnemyT1BankLow)
        extra = math.max(extra, math.min(kEnemyT1ExtraMax, 1 + math.floor((stored - kEnemyT1BankLow) * (kEnemyT1ExtraMax - 1) / span)))
    end
    if Mexes(st, A, S).up >= kMexUpExtraAt then extra = math.max(extra, kMexUpExtra) end
    return math.min(kEarlyCap, n + extra)
end

-- the factories wanted in all by the income and the store (priority 100)
local function MoreTarget(st, A, S, C, P, mi)
    local have = C.total + P.land + P.air
    local base = have
    if OpeningDone(st) or (st.tick or 0) >= kEarlyTick then base = math.max(have, kAlwaysFactories) end
    -- (the integrator, round 7's panel: factories idle while the mass piles up are not a sign of enough factories)
    if S.idleTick and st.tick - S.idleTick < kIdleBlockTicks and (st.massRatio or 0) < kFloatRatio then
        Why(S, 'more: factories sat idle')
        return base
    end
    if EnergyStalledLately(st) then
        Why(S, 'more: energy stall')
        return base
    end
    local want = base
    -- (the income over what the factories stand for, a factory on its way counted as a T1 one)
    if mi > C.capacity + (P.land + P.air) * kPerTier[1] then want = math.max(want, have + 1) end
    -- (the mass piling up, with no stall for two minutes)
    if (st.massRatio or 0) >= kFloatRatio and st.tick - (S.lastMassStall or 0) >= kFloatNoStallTicks then
        -- ([r17-2a] r17Sink: no new factory for the pile while kR17SinkIdle of ours stand idle: the wave-3 smoke's SCMP_009
        -- Extreme stood 70 factories at 20:00, 59 of them idle (55 tier-1 land ones under eco\siege.lua's tier-1 army
        -- cap), with 17,750 mass lost to the full store; the pile goes to their tier steps instead, eco\live.lua TechWant)
        if st.L.r17Sink and (C.idle or 0) >= kR17SinkIdle then
            S.r17SinkHeld = (S.r17SinkHeld or 0) + 1
            Why(S, 'more: r17 sink, factories idle')
        elseif ReserveOpen(st) then
            -- (E2: the pile is the upgrades' while they could use more of their reserve)
            S.e2Float = (S.e2Float or 0) + 1
            Why(S, 'more: e2 reserve for the upgrades')
        else
            local add = 1
            if st.massRatio >= kFloatRich then add = 2 end
            want = math.max(want, have + add)
        end
    end
    return math.min(kMaxFactories, want)
end

-- ---------------------------------------------------------------------------------------------------------------
-- the jobs

local function BuilderDone(st, A, eng)
    if A.Gone(eng) then return true end
    local j = eng.EcoFactory
    if not j then return true end
    if j.target and (A.Gone(j.target) or j.target:GetFractionComplete() >= 1) then return true end
    return st.tick - (j.tick or 0) > kGraceTicks and eng:IsIdleState()
end

-- an engineer's hand on a part-built factory (repair carries on the build)
local function StartHelp(st, A, S, f, eng)
    if A.Gone(eng) or A.Gone(f) or f:GetFractionComplete() >= 1 then return false end
    IssueClearCommands({ eng })
    IssueRepair({ eng }, f)
    eng.ReforgedJob = { kind = 'help', tick = st.tick, target = f }
    eng.EcoFactory = { tick = st.tick, target = f }
    S.helped = S.helped + 1
    return true
end

-- the part-built factory of the kind in the zone nearest the engineer (ties by id), or nil
local function NearestPart(st, A, C, zone, isAir, eng)
    local ex, ez = A.PosOf(eng)
    local best, bestD
    for _, r in C.part do
        if r.air == isAir and not A.Gone(r.f) and InZone(st, A, zone, r.f) then
            local d = A.Dist(ex, ez, r.x, r.z)
            if not bestD or d < bestD then best, bestD = r, d end
        end
    end
    return best
end

-- the factory blueprint to begin: no higher a tier than that kind stands at now (tech comes by upgrades, feature 8),
-- T1 for the early ones, never over the level's top tier
local function PickFactory(st, A, eng, kind, cheap)
    local list = A.Choices(st, eng, kind) or {}
    local top = st.landTech or 0
    if kind == 'airFactory' then top = st.airTech or 0 end
    local cap = math.max(1, top)
    if cheap then cap = 1 end
    cap = math.min(cap, (st.L and st.L.maxTech) or 3)
    for _, id in list do
        if A.Fact(id).tech <= cap then return id end
    end
    return list[table.getn(list)]
end

-- where a new factory goes: beside the zone's factories, else our start (home) or the zone's centre
local function SiteCentre(st, A, S, zone)
    local C = Census(st, A, S)
    local sx, sz, n = 0, 0, 0
    for _, r in C.list do
        if r.done and InZone(st, A, zone, r.f) then sx, sz, n = sx + r.x, sz + r.z, n + 1 end
    end
    if n > 0 then return sx / n, sz / n end
    if zone.home then return st.x, st.z end
    return zone.x, zone.z
end

local function StartNew(st, A, zone, kind, cheap, eng)
    if not On(st) or A.Gone(eng) then return false end
    local S = State(st)
    local C = Census(st, A, S)
    local isAir = (kind == 'airFactory')
    -- (finish first, asked again: one may have been begun since the list was made)
    if not MassHigh(st) then
        local r = NearestPart(st, A, C, zone, isAir, eng)
        if r then return StartHelp(st, A, S, r.f, eng) end
    end
    -- (round 10, E1c: the mass brake, the store at 0% and stalled 10 s: no new factory; asked again here)
    local E1 = E1cState(st)
    if E1 and E1.brake then
        E1.cnt.facHeld = E1.cnt.facHeld + 1
        return Why(S, 'new factory: e1c brake')
    end
    local id = PickFactory(st, A, eng, kind, cheap)
    if not id then
        -- (the other kind when this one cannot be built: the lobby's restrictions, a faction without it)
        if isAir then kind = 'landFactory' else kind = 'airFactory' end
        id = PickFactory(st, A, eng, kind, cheap)
    end
    if not id then return Why(S, 'new factory: no blueprint') end
    -- (E1/E2: no tier-1 factory past the T1 cap; asked again here, one may have been begun since the list was made)
    local cap = CapT1(st)
    if cap and A.Fact(id).tech <= 1 and CountT1(st, A, S) >= cap then
        S.capHeld = (S.capHeld or 0) + 1
        return Why(S, 'new factory: T1 cap')
    end
    local cx, cz = SiteCentre(st, A, S, zone)
    local x, z = A.FindPlace(st, id, cx, cz, 1, kPlaceRingsNear)
    if not x then x, z = A.FindPlace(st, id, cx, cz, kPlaceRingsNear + 1, kPlaceRingsFar) end
    if not x then return Why(S, 'new factory: no place') end
    -- (P4, with ecoLive: no new factory inside their remembered artillery or missile reach outside our cover, P3's InReach)
    if st.L.ecoLive then
        local Lv = Mod('live')
        if Lv and Lv.InTheirReach and Lv.InTheirReach(st, x, z) then return Why(S, 'new factory: in their reach') end
    end
    if not A.Build(st, eng, 'factory', id, x, z, kHoldTicks) then return Why(S, 'new factory: refused') end
    eng.EcoFactory = { tick = st.tick, x = x, z = z, id = id }
    S.started = S.started + 1
    S.pendTick = -1
    return true
end

local function HelpJob(st, A, zone, r, prio, high)
    local f = r.f
    local bp = kHelpBP
    if high then bp = kHelpBPRich end
    return {
        key = 'factory:' .. tostring(zone.id) .. ':help:' .. tostring(r.id),
        priority = prio, zone = zone, bp = bp, minTech = 1, x = r.x, z = r.z, maxEngineers = kHelpMax,
        Start = function(st2, A2, eng) return StartHelp(st2, A2, State(st2), f, eng) end,
        Done = function(st2, A2, eng)
            if A2.Gone(f) or f:GetFractionComplete() >= 1 then return true end
            return BuilderDone(st2, A2, eng)
        end,
    }
end

-- (the integrator, round 7's panel: a begun factory counted as on its way at once, so the next look listed no job for
-- it, the board took its engineer for another job before it got there, and the factory was never built: 93 begun for
-- 11 standing. Each begun factory's job is now listed again, under its own key, while its engineer is on it)
-- (mt: the lowest engineer tier that may take it, 1 when nil; round 8's T1 cap asks for 2 when no T1 may be begun)
-- (mx: the engineers that may take it, 2 when nil; round 9's E1b jobs take one, its helpers come by HelpJob)
local function NewJob(st, A, S, zone, kind, prio, slot, cheap, mt, mx)
    local cx, cz = SiteCentre(st, A, S, zone)
    local what = 'land'
    if kind == 'airFactory' then what = 'air' end
    local key = 'factory:' .. tostring(zone.id) .. ':' .. slot .. ':' .. what
    return {
        key = key,
        priority = prio, zone = zone, bp = kNewBP, minTech = mt or 1, x = cx, z = cz, maxEngineers = mx or 2,
        Start = function(st2, A2, eng)
            local ok = StartNew(st2, A2, zone, kind, cheap, eng)
            if ok then
                local S2 = State(st2)
                S2.active = S2.active or {}
                S2.active[key] = { kind = kind, prio = prio, slot = slot, cheap = cheap, zone = zone.id, mt = mt, mx = mx }
                S2.seq = (S2.seq or 0) + 1
                -- (round 9, E1b: the factories its early set and its float rule began, for the minute line)
                if string.sub(slot, 1, 5) == 'float' then
                    S2.e1bFloatBegun = (S2.e1bFloatBegun or 0) + 1
                elseif string.sub(slot, 1, 3) == 'e1b' then
                    S2.e1bEarlyBegun = (S2.e1bEarlyBegun or 0) + 1
                end
            end
            return ok
        end,
        Done = function(st2, A2, eng) return BuilderDone(st2, A2, eng) end,
    }
end

-- the begun factories' jobs, listed again while an engineer still holds one (keys in order)
local function ActiveJobs(st, A, S, zone, out)
    if not S.active then return 0 end
    local keys = {}
    for k, a in S.active do
        if a.zone == zone.id then table.insert(keys, k) end
    end
    table.sort(keys)
    local held = {}
    for _, e in (st.engineers or {}) do
        local j = not A.Gone(e) and e.EcoJob
        if j and j.key and S.active[j.key] and not BuilderDone(st, A, e) then held[j.key] = true end
    end
    local n = 0
    for _, k in keys do
        local a = S.active[k]
        if held[k] then
            table.insert(out, NewJob(st, A, S, zone, a.kind, a.prio, a.slot, a.cheap, a.mt, a.mx))
            n = n + 1
        else
            S.active[k] = nil
        end
    end
    return n
end

-- the tier a new factory of the kind would be begun at by an engineer that can build it (PickFactory's rule)
local function NewTier(st, kind, cheap)
    if cheap then return 1 end
    local top = st.landTech or 0
    if kind == 'airFactory' then top = st.airTech or 0 end
    return math.min(math.max(1, top), (st.L and st.L.maxTech) or 3)
end

-- (E1/E2) the engineer tier a new factory job wants under the T1 cap: 1 (room for a T1, or no cap), 2 (no room: only
-- an engineer of tier 2 or more takes it, and it begins a tier-2 factory), nil (no room and no tier 2 of the kind:
-- no job). n: our T1 factories counted against the cap.
local function CapTier(st, S, kind, cheap, n, cap)
    if not cap or n < cap then return 1 end
    if NewTier(st, kind, cheap) < 2 then
        S.capHeld = (S.capHeld or 0) + 1
        Why(S, 'new factory: T1 cap')
        return nil
    end
    return 2
end

-- (E1b) can we build an air factory at all (the lobby's restrictions, a faction or mod without one)? Asked of the
-- commander, else our first standing engineer, once a minute; true when there is nobody to ask
local function E1bAirOk(st, A, S)
    if S.e1bAirOk ~= nil and (st.tick or 0) - (S.e1bAirTick or 0) < 600 then return S.e1bAirOk end
    local b = st.acu
    if not b or A.Gone(b) then
        b = nil
        local list = st.engineers or {}
        for i = 1, table.getn(list) do
            local e = list[i]
            if not A.Gone(e) and e:GetFractionComplete() >= 1 then
                b = e
                break
            end
        end
    end
    if not b then return true end
    S.e1bAirOk = A.Best(st, b, 'airFactory') ~= nil
    S.e1bAirTick = st.tick or 0
    return S.e1bAirOk
end

-- (E1b) the early set: the second land factory and the air factory by 3:00, listed from 2:00 once the first factory
-- stands, each at kE1bFactoryPriority for one engineer to begin (its helpers come by the part-built factory's job, at
-- the same priority with kE1bHelpBP). Counted: standing, part-built and on the way (the opening's commander's too).
-- True when it listed one: the rest of the new-factory rules wait for the set.
local function E1bEarlyJobs(st, A, S, zone, C, P, out)
    if (st.tick or 0) < kE1bFactoryFrom then return false end
    if C.total - table.getn(C.part) < 1 then return false end
    local land, air = C.land + P.land, C.air + P.air
    local wantLand = kE1bLand
    if st.landPath == false then wantLand = 1 end
    local slot = 'e1b' .. tostring(S.seq or 0)
    local listed = false
    if land < wantLand then
        table.insert(out, NewJob(st, A, S, zone, 'landFactory', kE1bFactoryPriority, slot, true, 1, 1))
        listed = true
    end
    if air < kE1bAir and E1bAirOk(st, A, S) then
        table.insert(out, NewJob(st, A, S, zone, 'airFactory', kE1bFactoryPriority, slot, true, 1, 1))
        listed = true
    end
    return listed
end

-- The home zone's factory jobs (the board calls this about once a second for each zone we own or expand into).
function Jobs(st, A, zone, out)
    if not On(st) or not A or type(zone) ~= 'table' or type(out) ~= 'table' then return end
    if not zone.home then return end
    if st.L.r27Post then Mod('post').Jobs(st, A, zone, out) end   -- (round 27: factories on rich empty ground)
    local S = State(st)
    local C = Census(st, A, S)
    local P = Pending(st, A, S)
    -- (E2: from 6:00 the counts work from the income less the upgrades' reserve)
    local mi = FactoryIncome(st, MassIn(st))
    local stored = Stored(st)
    local early = EarlyTarget(st, A, S, zone, C, mi, stored)
    local more = MoreTarget(st, A, S, C, P, mi)
    S.early, S.more = early, more
    local high = MassHigh(st)
    local complete = C.total - table.getn(C.part)
    -- (round 9, E1b: while the early set is not all standing, part-built factories at its priority and build power)
    local e1b = st.L.eco_e1b and true or false
    local e1bSet = e1b and complete < kE1bLand + kE1bAir
    -- finish first: every part-built factory of ours in the zone gets its helpers
    local partLand, partAir = 0, 0
    for _, r in C.part do
        if not A.Gone(r.f) and InZone(st, A, zone, r.f) then
            if r.air then partAir = partAir + 1 else partLand = partLand + 1 end
            local prio = kMorePriority
            if complete < early then prio = kEarlyPriority end
            if R18(st) then prio = R18(st).K.facPrio end
            local job = HelpJob(st, A, zone, r, prio, high)
            if e1bSet then job.priority, job.bp = kE1bFactoryPriority, math.max(job.bp, kE1bHelpBP) end
            table.insert(out, job)
        end
    end
    ActiveJobs(st, A, S, zone, out)
    -- (E1b: the second land factory and the air factory by 3:00 first)
    local Gr = R18(st)
    if e1b and not Gr and E1bEarlyJobs(st, A, S, zone, C, P, out) then return end
    local have = C.total + P.land + P.air
    local want = math.max(early, more)
    local isleKind
    -- (round 18: as many as the income keeps busy, eco/grow.lua)
    if Gr then
        want = C.air + P.air + Gr.FactoryWant(st, C.land + P.land, st.tick)
        if st.L.r22Types and Types().NoT1(st) and C.landTier[2] + C.landTier[3] == 0 then want = math.min(want, 2) end
        if (st.massIn or 0) >= Gr.K.airFrom and C.air + P.air < 1 then want = want + 1 end
        early = 0
        -- (round 22, isle.lua: no land way to any enemy, a wide water: the hands to spend the income with are air factories)
        if st.isle and st.isle.air then
            want, isleKind = import('/moho64ui/reforged/isle.lua').Factories(st, C.land + P.land, C.air + P.air, Gr.FactoryWant(st, have, st.tick))
        end
    end
    -- (E1b, the float rule: the mass store over half, energy at its floor and every land factory busy (none part-built
    -- or on the way either): one more factory, begun by one engineer)
    local float = false
    if e1b and not Gr and S.e1bFloat == 'factory' and want <= have then
        want = have + 1
        float = true
    end
    -- (round 10, E1c: factories behind the reference line 45 s ahead: one more at least (not in an energy stall), its
    -- job for one engineer per factory short, kE1cNewMax at most (the board ranks it by how far behind we are); under
    -- the mass brake no new factory at all)
    local E1 = E1cState(st)
    local e1cN
    if E1 and not Gr then
        local gap = math.ceil((E1.ref.fac or 0) - (E1.ours.fac or 0))
        if gap > 0 then
            if want <= have and not EnergyStalled(st) then want = have + 1 end
            e1cN = math.max(1, math.min(kE1cNewMax, gap))
        end
        if E1.brake and want > have and not (st.L.r15Small and st.r15m and st.r15m.first) then
            Why(S, 'new factory: e1c brake')
            return
        end
    end
    -- (round 13, B: factories in all at most one per kR13FacPer mass/s)
    local r13 = R13On(st)
    if r13 then want = math.min(want, math.max(kR13FacMin, math.floor(MassIn(st) / kR13FacPer))) end
    -- (round 15 M, r15Small: a small map's land factories on the Rush AI's clock to 6:00, ai.lua R15MFactories)
    -- (round 23, r23Open: not while the first hydro is awaited: two factories begun at 1:35 on SCMP_016 kept the energy at nothing)
    if st.L.r15Small and st.r15m and (st.r15m.facWant or 0) > want and not (Gr and st.L.r23Open and Gr.HydroWaited(st, Gr.N(st, 'opHold'))) then want = st.r15m.facWant end
    if have >= want then return end
    local kind = NextKind(st, A, C, P)
    if Gr and st.landPath ~= false then
        kind = 'landFactory'
        if C.land + P.land >= math.min(4, Gr.FactoryWant(st, C.land + P.land, st.tick)) and C.air + P.air < 1 + math.floor((st.massIn or 0) / 90) and (st.massIn or 0) >= Gr.K.airFrom then kind = 'airFactory' end
        -- (round 23, r23Open: two land ones before the first air one, as the commander's)
        if st.L.r23Open and C.land + P.land < 2 then kind = 'landFactory' end
        if kind == 'airFactory' and st.L.r22Types and Types().NoAir(st) then kind = 'landFactory' end
    end
    if isleKind then kind = isleKind end
    local part = partLand
    if kind == 'airFactory' then part = partAir end
    if part > 0 and not high then
        Why(S, 'new factory: the part-built one first')
        return
    end
    -- (E1/E2: the T1 cap; with no flag no cap, and mt is 1)
    local cap = CapT1(st)
    local nT1 = 0
    if cap then
        nT1 = CountT1(st, A, S)
        S.capT1, S.countT1 = cap, nT1
    end
    local mt = CapTier(st, S, kind, have < early, nT1, cap)
    if not mt then return end
    -- (round 13, B: tier 2 only once a T2 land factory stands)
    if r13 then
        mt = R13Mt(st, C, kind, mt)
        if not mt then return Why(S, 'r13: no T1 factory past the HQ') end
    end
    local prio = kMorePriority
    if have < early then prio = kEarlyPriority end
    -- (round 18: the hands to spend with come right after urgent power, before the next extractors)
    if Gr then prio = Gr.K.facPrio end
    if float then
        if kE1bFloatPriority < prio then prio = kE1bFloatPriority end
        table.insert(out, NewJob(st, A, S, zone, kind, prio, 'float' .. tostring(S.seq or 0), have < early, mt, 1))
        return
    end
    -- (E1c: e1cN engineers may take it, each beginning its own; nil without the flag: two, as before)
    table.insert(out, NewJob(st, A, S, zone, kind, prio, 'new' .. tostring(S.seq or 0), have < early, mt, e1cN))
    if E1 and e1cN then E1.cnt.facJobs = E1.cnt.facJobs + 1 end
    -- (a second start at once while the mass piles up; its kind with the first counted)
    if high and want - have >= 2 then
        local P2 = { land = P.land, air = P.air }
        if kind == 'airFactory' then P2.air = P2.air + 1 else P2.land = P2.land + 1 end
        local kind2 = isleKind or NextKind(st, A, C, P2)
        local prio2 = kMorePriority
        if have + 1 < early then prio2 = kEarlyPriority end
        local mt2 = CapTier(st, S, kind2, have + 1 < early, nT1 + 1, cap)
        if r13 and mt2 then mt2 = R13Mt(st, C, kind2, mt2) end
        if mt2 then
            table.insert(out, NewJob(st, A, S, zone, kind2, prio2, 'new' .. tostring((S.seq or 0) + 1) .. 'b', have + 1 < early, mt2))
        end
    end
end

-- (E1/E2, for eco/opening.lua's own factories) may a new tier-1 factory be begun now? true with no cap
function T1Room(st, A)
    if not On(st) or not A or not st.tick then return true end
    local cap = CapT1(st)
    if not cap then return true end
    local S = State(st)
    if CountT1(st, A, S) < cap then return true end
    S.capHeld = (S.capHeld or 0) + 1
    Why(S, 'opening factory: T1 cap')
    return false
end

-- ---------------------------------------------------------------------------------------------------------------
-- the bookkeeping

-- the units each factory has begun (a new focus unit while it builds), and the land factories sitting idle (idle at
-- two looks in a row: ai.lua's Factories orders between our looks, so a factory still idle had nothing ordered)
local function Track(st, A, S)
    local prev = S.sampleTick
    for _, f in (st.factories or {}) do
        if not A.Gone(f) and f:GetFractionComplete() >= 1 and not f:IsUnitState('Upgrading') then
            if f:IsUnitState('Building') then
                local fu = f:GetFocusUnit()
                if fu and not A.Gone(fu) then
                    local id = Id(fu)
                    if id ~= f.EcoFocus then
                        f.EcoFocus = id
                        f.EcoMade = (f.EcoMade or 0) + 1
                        if A.Fact(fu:GetUnitId()).tech >= A.Fact(f:GetUnitId()).tech then f.EcoMadeTop = (f.EcoMadeTop or 0) + 1 end
                        S.made = S.made + 1
                        -- (E1, and round 9's E1b: what a land factory began last, an engineer or the army's, for its turns)
                        if st.L and (st.L.eco_e1 or st.L.eco_e1b) and EntityCategoryContains(categories.LAND, f) and not EntityCategoryContains(categories.AIR, f) then
                            local isEng = EntityCategoryContains(categories.ENGINEER, fu)
                            if isEng then f.EcoE1Last = 'eng' else f.EcoE1Last = 'army' end
                            if st.tick >= kE1From then
                                if isEng then S.e1Eng = (S.e1Eng or 0) + 1 else S.e1Army = (S.e1Army or 0) + 1 end
                            end
                        end
                    end
                end
            elseif f:IsIdleState() and not f:IsPaused() and EntityCategoryContains(categories.LAND, f)
                and not EntityCategoryContains(categories.AIR, f)
                and not (f.EcoUpgradeIssued and st.tick - f.EcoUpgradeIssued < kIssuedTicks) then
                if prev and f.EcoIdleAt == prev then S.idleTick = st.tick end
                f.EcoIdleAt = st.tick
            end
        end
    end
    S.sampleTick = st.tick
end

-- (E1b) every land factory standing is at work (building or going up, not paused), and none is part-built or on its
-- way (of either kind): the float rule's "every factory busy". Air factories are left out: ours may stand idle by the
-- level's own rules, and the line's engineers and tanks come from the land ones
local function LandAllBusy(st, A, S)
    local C = Census(st, A, S)
    local P = Pending(st, A, S)
    if C.part[1] or P.land + P.air > 0 then return false end
    local n = 0
    for _, r in C.list do
        if r.done and not r.air then
            local f = r.f
            if A.Gone(f) or f:IsPaused() then return false end
            if not (r.upgrading or f:IsUnitState('Building') or f:IsUnitState('Upgrading')) then return false end
            n = n + 1
        end
    end
    return n > 0
end

-- (E1b) the float rule, every step: with the mass store over half, the spending to add, in this order: power while
-- energy is under its floor (eco/power.lua's e1bUnder; power.lua sizes that itself), a factory when every land factory
-- is busy (Jobs), else engineers (WantEngineer: below the line, an engineer on every turn). S.e1bFloat, and the ticks
-- spent in each for the minute line.
local function E1bFloat(st, A, S)
    local tick = st.tick or 0
    local dt = tick - (S.e1bPrevTick or tick)
    S.e1bPrevTick = tick
    S.e1bFloat = nil
    if (st.massRatio or 0) <= kE1bFloatRatio then return end
    local p = st.eco and st.eco.power
    local kind = 'engineers'
    if p and p.e1bUnder then
        kind = 'power'
    elseif LandAllBusy(st, A, S) then
        kind = 'factory'
    end
    S.e1bFloat = kind
    local ft = S.e1bFloatTicks
    if not ft then
        ft = { power = 0, factory = 0, engineers = 0 }
        S.e1bFloatTicks = ft
    end
    ft[kind] = ft[kind] + dt
end

-- (E1b) the engineer line at a tick: straight lines between kE1bLine's points, held before the first and after the last
local function E1bLine(tick)
    local T, V = kE1bLineTicks, kE1bLine
    local n = table.getn(T)
    if n < 1 then return 0 end
    if tick <= T[1] then return V[1] end
    for i = 2, n do
        if tick <= T[i] then
            return math.floor(V[i - 1] + (V[i] - V[i - 1]) * (tick - T[i - 1]) / math.max(1, T[i] - T[i - 1]))
        end
    end
    return V[n]
end

-- (E1b) our engineers of every tier, standing and being made (st.engineers holds both)
local function E1bEngineers(st, A, S)
    local E = Engineers(st, A, S)
    local n = 0
    for t = 1, 3 do n = n + E.done[t] + E.making[t] end
    return n, E
end

-- the enemy tech we have seen (the engine hands our brain only the enemy units it holds intel of); remembered
local function ScanEnemy(st, A, S)
    if st.tick - S.scanTick < kScanTicks then return end
    S.scanTick = st.tick
    local w, h = st.mapW or 512, st.mapH or 512
    local c = A.Ground(w / 2, h / 2)
    local r = math.sqrt(w * w + h * h) / 2 + 20
    local b = st.brain
    if S.enemyTech < 3 and (b:GetNumUnitsAroundPoint(categories.TECH3 + categories.EXPERIMENTAL, c, r, 'Enemy') or 0) > 0 then
        S.enemyTech = 3
        Log(st, A, string.format('enemy tier 3 seen at %d:%02d', math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
    elseif S.enemyTech < 2 and (b:GetNumUnitsAroundPoint(categories.TECH2, c, r, 'Enemy') or 0) > 0 then
        S.enemyTech = 2
        Log(st, A, string.format('enemy tier 2 seen at %d:%02d', math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
    end
    if not S.enemyT3Air and (b:GetNumUnitsAroundPoint(categories.AIR * categories.MOBILE * (categories.TECH3 + categories.EXPERIMENTAL), c, r, 'Enemy') or 0) > 0 then
        S.enemyT3Air = true
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- tech timing

local function Safe(st, A, r, zone)
    if zone and zone.enemyCombat then return false end
    return (A.EnemyNear(st, r.x, r.z, kEnemyRadius) or 0) <= 0
end

-- the zones an engineer has a board job in (the record's zone is an id; a record also accepted)
local function BusyZones(st, A)
    local busy = {}
    for _, e in (st.engineers or {}) do
        if not A.Gone(e) and e.EcoJob then
            local jid = e.EcoJob.zone
            if type(jid) == 'table' then jid = jid.id end
            if jid ~= nil then busy[jid] = true end
        end
    end
    return busy
end

-- a neighbour zone still waiting for extractor engineers: empty points, safe and walkable, nobody on a job there
local function NeighbourWaiting(st, A, zone, busy)
    if not zone or type(zone.neighbours) ~= 'table' then return false end
    for _, nid in zone.neighbours do
        local nz = nid
        if type(nid) ~= 'table' then nz = ZoneById(st, nid) end
        if nz and nz.pathable ~= false and nz.ownership ~= 'theirs' and not nz.enemyCombat
            and table.getn(nz.empty or {}) > 0 and not busy[nz.id]
            and not (nz.lastRunTick and st.tick - nz.lastRunTick < kRunTicks) then
            return true
        end
    end
    return false
end

-- the units a T1 land factory makes before it goes up
local function Threshold(st, mi)
    local n = kUnitsBase
    if mi >= kHighIncome then n = n - kUnitsLess end
    if (st.landTech or 0) >= 2 then n = n - kUnitsLess end
    if PowerLow(st) then n = n + kUnitsMore end
    return math.max(kUnitsMin, math.min(kUnitsMax, n))
end

local function Plan(st, S, c, why)
    S.plan = { f = c.r.f, up = c.up, tick = st.tick, why = why, from = c.r.tech, air = c.r.air, made = c.made }
    return true
end

-- (E2) the first tier-2 land factory (HQ) upgrade begun by 6:30: from 6:00 while the mass is not stalling, from 6:30
-- whatever the mass; energy permitting (Decide's energy-stall gate first, then the store half full or the HQ's E/s).
-- The home T1 land factory that has made the most units (ties: the lowest id). True when it planned one.
local function E2HQ(st, A, S, C)
    if not (st.L and st.L.eco_e2) or st.tick < kE2HQFrom then return false end
    if C.landTier[2] + C.landTier[3] > 0 or C.upgrading[1] then return false end
    if st.tick < kE2HQBy and MassStalled(st) then
        Why(S, 'e2 HQ: mass stall')
        return false
    end
    if (st.energyRatio or 0) < kE2HQEnergyStore and (st.energyIn or 0) < kHQEnergy then
        Why(S, 'e2 HQ: energy')
        return false
    end
    local maxTech = (st.L and st.L.maxTech) or 3
    local best
    for _, r in C.list do
        if r.done and not r.air and r.tech == 1 and not r.upgrading then
            local up = A.Fact(r.f:GetUnitId()).up
            if up and A.Fact(up).tech <= maxTech and r.f:CanBuild(up) then
                local z = UpZone(st, A, r)
                if Home(st, A, r, z) and Safe(st, A, r, z) then
                    local made = r.f.EcoMade or 0
                    if not best or made > best.made then best = { r = r, up = up, made = made } end
                end
            end
        end
    end
    if not best then
        Why(S, 'e2 HQ: no home T1 land factory free and safe')
        return false
    end
    Plan(st, S, best, 'e2: the first tier 2 land by 6:30')
    S.plan.e2 = true
    return true
end

-- (round 10, E1c) from 6:00, with T2 factories the most behind the reference line: one T1 factory goes up, at most one
-- begun every kE1cT2Every ticks, one at a time until a T2 factory stands, energy permitting (Decide's energy-stall gate
-- first, then the store half full or kHQEnergy E/s), none under the mass brake. The candidate: a T1 factory standing,
-- not going up, safe; land before air, home before away, the most units made, the lowest id. True when it planned one.
local function E1cT2(st, A, S, C)
    local E1 = E1cState(st)
    if not E1 or st.tick < kE1cT2From or not E1cMost(E1, 't2fac') then return false end
    if E1.brake then return Why(S, 'e1c T2 factory: brake') end
    if st.tick - (S.e1cT2Tick or -99999) < kE1cT2Every then return false end
    local haveT2 = C.landTier[2] + C.landTier[3] + C.airTier[2] + C.airTier[3] > 0
    if C.upgrading[1] and not haveT2 then return Why(S, 'e1c T2 factory: one at a time early') end
    if (st.energyRatio or 0) < kE1cT2EnergyStore and (st.energyIn or 0) < kHQEnergy then
        return Why(S, 'e1c T2 factory: energy')
    end
    local maxTech = (st.L and st.L.maxTech) or 3
    local best, bestKey
    for i = 1, table.getn(C.list) do
        local r = C.list[i]
        if r.done and r.tech == 1 and not r.upgrading then
            local up = A.Fact(r.f:GetUnitId()).up
            if up and A.Fact(up).tech <= maxTech and r.f:CanBuild(up) then
                local z = UpZone(st, A, r)
                if Safe(st, A, r, z) then
                    local made = r.f.EcoMade or 0
                    -- (the order: land, home, units made, then the lowest id: C.list is in id order, ties keep the first)
                    local key = 0
                    if not r.air then key = key + 2 end
                    if Home(st, A, r, z) then key = key + 1 end
                    if not best or key > bestKey or (key == bestKey and made > best.made) then
                        best, bestKey = { r = r, up = up, made = made }, key
                    end
                end
            end
        end
    end
    if not best then return Why(S, 'e1c T2 factory: no T1 factory free and safe') end
    Plan(st, S, best, 'e1c: T2 factories the most behind')
    S.plan.e1c = true
    return true
end

-- (round 13, B) tech in order, one factory upgrade at a time; true: the decision is this rule's (nothing else goes up)
local function R13Tech(st, A, S, C)
    -- (one at a time; two support factories at once once the land HQ stands)
    local nUp = table.getn(C.upgrading)
    local hq = C.landTier[2] + C.landTier[3] > 0
    -- (before the land HQ only a land upgrade under way holds it: an air one or another rule's does not)
    if not hq then
        nUp = 0
        for i = 1, table.getn(C.upgrading) do
            if not C.upgrading[i].air then nUp = nUp + 1 end
        end
    end
    if nUp >= kR13Ups or (nUp >= 1 and not (hq and C.landTier[2] + C.landTier[3] + nUp < kR13T2Land + 1)) then
        Why(S, 'r13 tech: one at a time')
        return true
    end
    local want
    if C.landTier[2] + C.landTier[3] == 0 then
        want = 'land2'
    elseif C.airTier[2] + C.airTier[3] == 0 and C.air > 0 then
        want = 'air2'
    elseif C.landTier[2] + C.landTier[3] < kR13T2Land then
        want = 'support'
    elseif C.landTier[3] == 0 and st.tick >= kR13T3From and MassIn(st) >= kR13T3Mass then
        want = 'land3'
    end
    if not want then return true end
    if (st.energyRatio or 0) < kR13HQEnergyStore and (st.energyIn or 0) < kHQEnergy then
        Why(S, 'r13 tech: energy')
        return true
    end
    local wantAir = (want == 'air2')
    local cheapest = (want == 'support')
    local wantTech = 1
    if want == 'land3' then wantTech = 2 end
    local maxTech = (st.L and st.L.maxTech) or 3
    local best, bestKey
    for i = 1, table.getn(C.list) do
        local r = C.list[i]
        if r.done and not r.upgrading and r.tech == wantTech and (r.air and true or false) == wantAir then
            local up = A.Fact(r.f:GetUnitId()).up
            -- (a support factory: the cheapest tier-2 land factory it may go up to, the HQ when there is no other)
            if cheapest then
                local list = A.Choices(st, r.f, 'landFactory') or {}
                for j = 1, table.getn(list) do
                    local id = list[j]
                    if A.Fact(id).tech == 2 and (not up or A.Fact(id).mass < A.Fact(up).mass or A.Fact(up).tech ~= 2) then up = id end
                end
            end
            if up and A.Fact(up).tech <= maxTech and r.f:CanBuild(up) then
                local z = UpZone(st, A, r)
                if Safe(st, A, r, z) then
                    local key = 0
                    if Home(st, A, r, z) then key = 1 end
                    local made = r.f.EcoMade or 0
                    if not best or key > bestKey or (key == bestKey and made > best.made) then
                        best, bestKey = { r = r, up = up, made = made }, key
                    end
                end
            end
        end
    end
    if not best then
        Why(S, 'r13 tech: no factory for ' .. want)
        return true
    end
    Plan(st, S, best, 'r13: ' .. want)
    -- (since when this factory has been the choice, for Execute's wait)
    local pk = S.r13Pick
    if not (pk and pk.f == best.r.f) then
        pk = { f = best.r.f, tick = st.tick }
        S.r13Pick = pk
    end
    S.plan.r13 = pk.tick
    return true
end

-- (round 15 E, P4, st.L.ecoLive after the hand-over) the factories' tier steps by eco/live.lua: the step it wants next
-- (the T2 land HQ, the T3 land HQ, support factories by the income, a T2 air factory), begun when the tech class's
-- budget has room and the forecast says it can be paid for. The factory: standing, not going up, safe; home first, the
-- most units made (ties: the lowest id). True: decided here (no other rule upgrades a factory)
local function LiveTech(st, A, S, C)
    local Lv = Mod('live')
    if not (Lv and Lv.Active and Lv.Active(st)) then return false end
    local Gr = R18(st)
    local want
    if Gr then want = Gr.TechWant(st, C) else want = Lv.TechWant(st, C) end
    if not want then return true end
    -- (round 22, isle.lua's steps: 'air3', and 'airs2' and 'airs3', the air factories after the first)
    local wantAir = (want == 'air2' or want == 'air3' or want == 'airs2' or want == 'airs3')
    local cheapest = (want == 'support' or want == 'support3' or want == 'airs2' or want == 'airs3')
    local wantTech = 1
    if want == 'land3' or want == 'support3' or want == 'air3' or want == 'airs3' then wantTech = 2 end
    local maxTech = (st.L and st.L.maxTech) or 3
    local best, bestKey
    local outlet = Gr and Gr.Out(st, 'Steps')
    for i = 1, table.getn(C.list) do
        local r = C.list[i]
        if r.done and not r.upgrading and r.tech == wantTech and (r.air and true or false) == wantAir then
            local up = A.Fact(r.f:GetUnitId()).up
            -- (a support factory: the cheapest tier-2 land factory it may go up to, the HQ when there is no other)
            if cheapest then
                local list = A.Choices(st, r.f, wantAir and 'airFactory' or 'landFactory') or {}
                for j = 1, table.getn(list) do
                    local id = list[j]
                    if A.Fact(id).tech == wantTech + 1 and (not up or A.Fact(id).mass < A.Fact(up).mass or A.Fact(up).tech ~= wantTech + 1) then up = id end
                end
            end
            if up and A.Fact(up).tech <= maxTech and r.f:CanBuild(up) then
                local z = UpZone(st, A, r)
                if Safe(st, A, r, z) then
                    local key = 0
                    if Home(st, A, r, z) then key = 1 end
                    -- (round 19, r19Outlet: one that stands idle first, no build is dropped for its step)
                    if outlet and r.idle then key = key + 2 end
                    local made = r.f.EcoMade or 0
                    if not best or key > bestKey or (key == bestKey and made > best.made) then
                        best, bestKey = { r = r, up = up, made = made }, key
                    end
                end
            end
        end
    end
    if not best then
        Why(S, 'live tech: no factory for ' .. want)
        return true
    end
    local fid = best.r.f:GetUnitId()
    local ubp = GetUnitBlueprintByName(best.up)
    local fbp = GetUnitBlueprintByName(fid)
    local br = (fbp and fbp.Economy and fbp.Economy.BuildRate) or 20
    local e = (ubp and ubp.Economy) or {}
    local t = math.max(1, e.BuildTime or 1)
    local m, en = e.BuildCostMass or 0, e.BuildCostEnergy or 0
    if (e.ReforgedUpgradeDifference or e.DifferentialUpgradeCostCalculation) and fbp and fbp.Economy then  -- [r17-tick] (the Reforged factories' field first)
        m = math.max(0, m - (fbp.Economy.BuildCostMass or 0))
        en = math.max(0, en - (fbp.Economy.BuildCostEnergy or 0))
    end
    -- (its draw counted with its helpers, eco/live.lua's Jobs: 2 on a support factory, else 4; the forecast's rate with
    -- the share of them there on average)
    local nh = Lv.K.facHelpers
    if cheapest then nh = Lv.K.facHelpersSupport end
    local brh = br + nh * 5
    local ok, pred, job, how, need
    if Gr then
        ok, pred, job, how, need = Gr.MayStart(st, A, 'tech', best.up, br, fid, nil, want == 'land2' or want == 'land3' or want == 'air3' or (st.isle and st.isle.air and want == 'air2') or (outlet and cheapest))
    else
        ok, pred, job = Lv.MayStart(st, A, 'tech', m * brh / t, en * brh / t, best.up, br + nh * 5 * Lv.K.helperShare, fid, want == 'land2')
    end
    if not ok then
        Why(S, 'live tech: ' .. want .. ' ' .. tostring(pred))
        return true
    end
    br = brh
    Plan(st, S, best, 'live: ' .. want)
    if outlet and cheapest then best.r.f.R19Support = true else best.r.f.R19Support = nil end
    -- (since when this factory has been the choice, for Execute's wait; the forecast's word for the log)
    local pk = S.livePick
    if not (pk and pk.f == best.r.f) then
        pk = { f = best.r.f, tick = st.tick }
        S.livePick = pk
    end
    S.plan.live = pk.tick
    S.plan.livePred, S.plan.liveDraw, S.plan.liveJob = pred, m * br / t, job
    if Gr then S.plan.grow = { how, need } end
    return true
end

-- the factory to upgrade next (S.plan), or none; at most one
local function Decide(st, A, S)
    S.plan = nil
    local C = Census(st, A, S)
    if not C.list[1] then return end
    -- (round 19, r19Outlet: a short energy dip held a third of the looks from 8:00 to 15:00 with the mass store full; now
    -- only while a step is already going up, eco/grow.lua's forecast says the rest)
    if EnergyStalled(st) and not (C.upgrading[1] == nil and R18(st) and R18(st).Out(st, 'Steps')) then return Why(S, 'upgrade: energy stall') end
    -- (round 15 M, P2, r15Small: on a small map no factory goes up while its rules come first, ai.lua R15MFirst: dev2's
    -- SCMP_016 4242 took its only land factory up at 3:15 and stood on one factory to 8:00)
    if st.L.r15Small and st.r15m and st.r15m.first then return Why(S, 'upgrade: r15 small map, the army first') end
    -- (round 13, B: tech in order, and nothing else)
    if R13On(st) and R13Tech(st, A, S, C) then return end
    -- (round 15 E: the live calculator's tier steps, and nothing else)
    -- ([r17-2a] r17Early: from 6:30 E2's first T2 land factory comes before the live calculator's say, which held it
    -- "early" on a poor map's income; E2HQ itself waits for no T2 land factory standing and none going up)
    if st.L.r17Early and not R18(st) and st.tick >= kE2HQBy and E2HQ(st, A, S, C) then return end
    if st.L.ecoLive and LiveTech(st, A, S, C) then return end
    if E2HQ(st, A, S, C) then return end
    -- (round 10, E1c: T2 factories the most behind the reference line)
    if E1cT2(st, A, S, C) then return end
    if MassStalled(st) then return Why(S, 'upgrade: mass stall') end
    local mi = MassIn(st)
    local energy = st.energyIn or 0
    local haveT2 = C.landTier[2] + C.landTier[3] + C.airTier[2] + C.airTier[3] > 0
    if C.upgrading[1] and not haveT2 then return Why(S, 'upgrade: one at a time early') end
    local perZone = kZoneUpgrades
    if kZoneUpgradeIncomeStep > 0 then perZone = perZone + math.floor(mi / kZoneUpgradeIncomeStep) end
    local byZone = {}
    local landUp2, landUp3, airUp3 = 0, 0, 0
    for _, r in C.upgrading do
        local _, k = UpZone(st, A, r)
        byZone[k] = (byZone[k] or 0) + 1
        if r.air then
            if r.tech == 2 then airUp3 = airUp3 + 1 end
        elseif r.tech == 1 then
            landUp2 = landUp2 + 1
        elseif r.tech == 2 then
            landUp3 = landUp3 + 1
        end
    end
    -- the candidates: standing, not going up, with a next tier they may build; the most units made first
    local maxTech = (st.L and st.L.maxTech) or 3
    local cands = {}
    for _, r in C.list do
        if r.done and not r.upgrading and r.tech < 3 then
            local up = A.Fact(r.f:GetUnitId()).up
            if up and A.Fact(up).tech <= maxTech and r.f:CanBuild(up) then
                table.insert(cands, { r = r, up = up, made = r.f.EcoMade or 0, top = r.f.EcoMadeTop or 0 })
            end
        end
    end
    if not cands[1] then return end
    table.sort(cands, function(a, b)
        if a.made ~= b.made then return a.made > b.made end
        return a.r.id < b.r.id
    end)
    local M = Mexes(st, A, S)
    local E = Engineers(st, A, S)
    local busy
    local function Room(r)
        local z, k = UpZone(st, A, r)
        return (byZone[k] or 0) < perZone, z
    end

    -- ([r17-2a] step 2a, item 4, st.L.r17Tech: the level's own tech timing, which only the old Upgrades read: the first
    -- T2 land factory from twice the level's t2At (20 mass/s at Advanced and Extreme, not 40), and T3 land from the
    -- level's t3At (40) with kR17T3T2 T2 land factories at home in place of 4 to 6. The r17-perf matrix: NO_T3 in 7
    -- Advanced and 4 Extreme games, NO_T2 in 4 and 6, at +13 to +35 of income)
    local hqMass = kHQMass
    if st.L and st.L.r17Tech and st.L.t2At then hqMass = math.min(kHQMass, 2 * st.L.t2At) end
    -- 1. the first T2 land factory by the income (the central rule): 40 mass/s, 250 E/s, no extractor going up
    if C.landTier[2] + C.landTier[3] == 0 and landUp2 == 0 and mi >= hqMass and energy >= kHQEnergy and M.up == 0 then
        for _, c in cands do
            if not c.r.air and c.r.tech == 1 then
                local room, z = Room(c.r)
                if room and Home(st, A, c.r, z) and Safe(st, A, c.r, z) then
                    return Plan(st, S, c, 'the first tier 2 by the income')
                end
            end
        end
    end

    -- 2. a T1 factory after the units it has made, with its gates (else, short of engineers, engineers first)
    local need = Threshold(st, mi)
    for _, c in cands do
        local r = c.r
        local units = need
        if r.air then units = kAirUnitsT1 end
        if r.tech == 1 and c.made >= units then
            local room, z = Room(r)
            local power = kUpEnergyLand
            if r.air then power = kUpEnergyAir end
            if energy < power then
                Why(S, 'upgrade: energy income')
            elseif not room then
                Why(S, 'upgrade: another upgrade in its zone')
            elseif not Safe(st, A, r, z) then
                Why(S, 'upgrade: enemies near')
            else
                busy = busy or BusyZones(st, A)
                if NeighbourWaiting(st, A, z, busy) then
                    Why(S, 'upgrade: a neighbour zone waits for engineers')
                else
                    local wantEng = math.ceil(kEngPerPoint * MassPoints(z))
                    if E.total < wantEng then
                        r.f.EcoEngFirst = { tick = st.tick, tier = 1, need = wantEng }
                        Why(S, 'upgrade: engineers first')
                    else
                        return Plan(st, S, c, string.format('after %d units', c.made))
                    end
                end
            end
        end
    end

    -- 3. T3 land: 4 to 6 T2 land factories at home, and 90 mass/s or a T3 extractor or four T2 ones
    local homeT2 = 0
    for _, r in C.list do
        if r.done and not r.air and r.tech == 2 and Home(st, A, r, ZoneOf(st, A, r.f)) then homeT2 = homeT2 + 1 end
    end
    local needT2 = kT3LandT2Factories
    if mi >= kT3LandRich then needT2 = needT2 - 1 end
    if PowerLow(st) then needT2 = needT2 + 1 end
    if st.L and st.L.r17Tech and st.L.t3At and mi >= st.L.t3At then needT2 = math.min(needT2, kR17T3T2) end
    if homeT2 >= needT2 and (mi >= kT3LandMass or M.t3 >= 1 or M.t2 >= kT3LandT2Mex) then
        if energy < kT3LandEnergy then
            Why(S, 'upgrade T3 land: energy income')
        elseif C.landTier[3] == 0 and landUp3 > 0 then
            Why(S, 'upgrade T3 land: one at a time')
        else
            for _, c in cands do
                local r = c.r
                if not r.air and r.tech == 2 then
                    local room, z = Room(r)
                    if room and Home(st, A, r, z) and Safe(st, A, r, z) then
                        if EngineersAtLeast(E, 2) < kFewTopEngineers then
                            r.f.EcoEngFirst = { tick = st.tick, tier = 2, need = kFewTopEngineers }
                            return Why(S, 'upgrade T3 land: an engineer first')
                        end
                        return Plan(st, S, c, 'tier 3 land')
                    end
                end
            end
        end
    end

    -- 4. T3 air: after about 5 T2 aircraft (or 15 units) from that factory; at once if we have seen enemy T3 air
    for _, c in cands do
        local r = c.r
        if r.air and r.tech == 2 and (c.top >= kAirT3Units or c.made >= kAirT3AnyUnits or S.enemyT3Air) then
            local room, z = Room(r)
            if mi < kAirT3Mass or energy < kAirT3Energy then
                Why(S, 'upgrade T3 air: economy')
            elseif C.airTier[3] == 0 and airUp3 > 0 then
                Why(S, 'upgrade T3 air: one at a time')
            elseif room and Safe(st, A, r, z) then
                return Plan(st, S, c, 'tier 3 air')
            end
        end
    end
end

-- the chosen upgrade goes in once its factory stands idle (never on a factory that is building)
local function Execute(st, A, S)
    local p = S.plan
    if not p then return end
    local f = p.f
    if A.Gone(f) or f:GetFractionComplete() < 1 or f:IsUnitState('Upgrading') or st.tick - p.tick > kPlanTicks then
        S.plan = nil
        return
    end
    if f:IsPaused() then return end
    if not f:IsIdleState() then
        -- (round 13, B: a tech step waits kR13WaitTicks for the factory to stand idle, then its build is dropped for it)
        -- (round 15 E: the live calculator's steps the same)
        if not ((p.r13 and st.tick - p.r13 >= kR13WaitTicks) or (p.live and st.tick - p.live >= kR13WaitTicks)) then return end
        IssueClearCommands({ f })
    end
    IssueUpgrade({ f }, p.up)
    f.EcoUpgradeIssued = st.tick
    -- (round 15 E: its draw counted, its prediction followed to the finish)
    if p.grow and R18(st) then
        R18(st).Started(st, 'tech', f, p.liveJob, p.livePred, p.grow[1], p.grow[2], f:GetUnitId() .. '>' .. tostring(p.up))
    elseif p.live then
        local Lv = Mod('live')
        if Lv and Lv.Started then Lv.Started(st, 'tech', f, p.liveDraw or 0, p.livePred, f:GetUnitId() .. '>' .. tostring(p.up), p.liveJob) end
    end
    f.EcoEngFirst = nil
    S.plan = nil
    S.begun = S.begun + 1
    S.censusTick = -1
    -- (E2's status: when the first tier-2 land upgrade was begun, and by which rule)
    if st.L and st.L.eco_e2 and not p.air and p.from == 1 and not S.e2HQAt then
        S.e2HQAt = st.tick
        S.e2HQForced = p.e2 and true or false
    end
    -- (round 10, E1c: its T2 upgrades, for its pace and the minute line)
    if p.e1c then
        S.e1cT2Tick = st.tick
        local E1 = st.eco and st.eco.e1c
        if E1 and E1.cnt then E1.cnt.t2fac = E1.cnt.t2fac + 1 end
    end
    local kind = 'land'
    if p.air then kind = 'air' end
    Log(st, A, string.format('%s factory %s goes from tier %d to %s (%s) at %d:%02d', kind, tostring(f:GetEntityId()),
        p.from or 0, tostring(p.up), p.why or '-', math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60)))
end

-- (E1b) its part of the minute line: the engineer line, the turns, the early set, the float rule and the assists
-- (eco/board.lua's count, read as the change since the last line). The minute's counters start again after it.
local function E1bStatus(st, A, S)
    local have = E1bEngineers(st, A, S)
    local ft = S.e1bFloatTicks or {}
    local B = st.eco and st.eco.board
    local assists = (B and B.e1bAssists) or 0
    local newAssists = assists - (S.e1bAssistsSeen or 0)
    S.e1bAssistsSeen = assists
    local text = string.format('; e1b engineer line %d, have %d; before 3:00 the first factory made %d; from 3:00 engineer turns %d, army turns %d, held at the line %d, begun eng %d army %d; early set begun %d; e1b float adds: power %d, factory %d, engineers %d (s with the store over half; now %s), float factories begun %d, float engineers %d; assists %d',
        E1bLine(st.tick or 0), have, S.e1bFirstMade or 0, S.e1bEngTurns or 0, S.e1bArmyTurns or 0, S.e1bHeld or 0,
        S.e1Eng or 0, S.e1Army or 0, S.e1bEarlyBegun or 0,
        math.floor((ft.power or 0) / 10), math.floor((ft.factory or 0) / 10), math.floor((ft.engineers or 0) / 10),
        tostring(S.e1bFloat or 'off'), S.e1bFloatBegun or 0, S.e1bFloatEng or 0, newAssists)
    S.e1bFirstMade, S.e1bEngTurns, S.e1bArmyTurns, S.e1bHeld, S.e1bEarlyBegun = 0, 0, 0, 0, 0
    S.e1bFloatBegun, S.e1bFloatEng = 0, 0
    S.e1bFloatTicks = { power = 0, factory = 0, engineers = 0 }
    return text
end

local function Status(st, A, S)
    local C = Census(st, A, S)
    local P = Pending(st, A, S)
    local ups = {}
    for _, r in C.upgrading do
        if r.air then table.insert(ups, 'air T' .. r.tech) else table.insert(ups, 'land T' .. r.tech) end
    end
    local whys = {}
    for k, n in S.why do table.insert(whys, k .. ' x' .. n) end
    table.sort(whys)
    S.why = {}
    local w = S.engWant or { 0, 0, 0 }
    local nextKind = 'land'
    if NextKind(st, A, C, P) == 'airFactory' then nextKind = 'air' end
    local upText = ''
    if ups[1] then upText = ' (' .. table.concat(ups, ', ') .. ')' end
    local planText = ''
    if S.plan then planText = '; next upgrade: ' .. tostring(S.plan.why) end
    local seen = ''
    if S.enemyT3Air then seen = ', T3 air' end
    local held = 'nothing'
    if whys[1] then held = table.concat(whys, ', ') end
    -- (round 8, track E: a field per flag, only when it is on)
    local extra = ''
    local L = st.L or {}
    if L.eco_e1 then
        extra = extra .. string.format('; e1: army turns %d, begun from 3:00 eng %d army %d', S.e1Turns or 0, S.e1Eng or 0, S.e1Army or 0)
    end
    if L.eco_e1b then
        extra = extra .. E1bStatus(st, A, S)
    end
    S.e1Turns, S.e1Eng, S.e1Army = 0, 0, 0
    if S.capT1 then
        extra = extra .. string.format('; cap t1 %d, have %d, held %d', S.capT1, S.countT1 or 0, S.capHeld or 0)
        S.capHeld = 0
    end
    -- (round 12, P2: only with the flag)
    if L.eco_r12board then
        extra = extra .. string.format('; r12: engineers for the reclaim by value this minute %d', S.r12Eng or 0)
        S.r12Eng = 0
    end
    -- ([r17-2a] r17EngCap: engineers the cap refused this minute, every rule's asks counted)
    if L.r17EngCap then
        extra = extra .. string.format('; r17: engineers held by the cap this minute %d', S.r17CapHeld or 0)
        S.r17CapHeld = 0
    end
    -- ([r17-2a] r17Sink: the full store's new factories held by idle ones this minute, and the idle ones now)
    if L.r17Sink then
        extra = extra .. string.format('; r17 sink: new factories held by idle ones this minute %d, idle now %d (tier-1 land %d)',
            S.r17SinkHeld or 0, C.idle or 0, C.idleLand1 or 0)
        S.r17SinkHeld = 0
    end
    -- (round 13, B: only with the flag)
    if L.r13Spend then
        extra = extra .. string.format('; r13: units of the mix table ordered this minute %d', S.r13Units or 0)
        S.r13Units = 0
    end
    if L.eco_e2 then
        local hq = 'not yet'
        if S.e2HQAt then
            hq = Clock(S.e2HQAt)
            if S.e2HQForced then hq = hq .. ' (forced)' else hq = hq .. ' (own rules)' end
        end
        local mi = MassIn(st)
        extra = extra .. string.format('; e2: first T2 land begun %s, factories count on %.0f of %.0f mass/s, float held for upgrades %d',
            hq, FactoryIncome(st, mi), mi, S.e2Float or 0)
        S.e2Float = 0
    end
    Log(st, A, string.format('land %d (T1 %d T2 %d T3 %d), air %d (T1 %d T2 %d T3 %d), %d part-built, %d on the way, for %d mass/s; upgrades running %d%s, begun %d%s; wanted: early %d, more %d, next %s; begun %d, helped %d; engineers wanted T1 %d T2 %d T3 %d, %d ordered this minute; %d units made; enemy tech seen %d%s; held: %s',
        C.land, C.landTier[1], C.landTier[2], C.landTier[3], C.air, C.airTier[1], C.airTier[2], C.airTier[3],
        table.getn(C.part), P.land + P.air, math.floor(C.capacity), table.getn(C.upgrading), upText, S.begun, planText,
        S.early or 0, S.more or 0, nextKind, S.started, S.helped, w[1] or 0, w[2] or 0, w[3] or 0, S.handed, S.made,
        S.enemyTech or 1, seen, held) .. extra)
    S.handed = 0
end

function Step(st, A)
    if not On(st) or not A then return end
    local S = State(st)
    if not st.tick then return end
    if (st.massRatio or 1) < 0.02 and (st.massIn or 0) < (st.massAsk or 0) then S.lastMassStall = st.tick end
    Track(st, A, S)
    ScanEnemy(st, A, S)
    if st.tick - S.upTick >= kDecideTicks then
        S.upTick = st.tick
        Decide(st, A, S)
    end
    Execute(st, A, S)
    -- (round 9, E1b: the float rule's choice, read by Jobs and WantEngineer this step)
    if st.L.eco_e1b then E1bFloat(st, A, S) end
    -- (E1/E2: the T1 cap and our count against it, for the status line and the stall manager, eco/stall.lua)
    S.capT1 = CapT1(st)
    if S.capT1 then S.countT1 = CountT1(st, A, S) end
    if st.tick - S.logTick >= kLogTicks then
        S.logTick = st.tick
        Status(st, A, S)
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- engineers from the factories

-- the board's engineers wanted by tier: its own table for this tick (the board's NoteOrdered takes one off it), or,
-- with no board, a few T1 engineers of our own count
local function BoardWant(st, A, S, E)
    if S.want and S.wantTick == st.tick then return S.want end
    local w
    S.wantFromBoard = false
    if not (st.L and st.L.eco_board == false) then
        local B = Mod('board')
        if B and B.EngineersWanted then
            local ok, r = pcall(B.EngineersWanted, st, A)
            if ok and type(r) == 'table' then
                for t = 1, 3 do r[t] = tonumber(r[t]) or 0 end
                w = r
                S.wantFromBoard = true
            end
        end
    end
    if not w then
        w = { math.max(0, kFallbackEngineers - E.total - E.making[1] - E.making[2] - E.making[3]), 0, 0 }
        if MassShort(st) then w[1] = 0 end
    end
    S.want, S.wantTick = w, st.tick
    S.engWant = { w[1], w[2], w[3] }
    return w
end

-- an engineer of tier t taken off this tick's wants. The board's own table is left to the caller: ai.lua's
-- EcoEngineer calls eco.NoteOrdered (the board's) once the order has gone in; our fallback table we keep ourselves
local function Note(st, S, t)
    local w = S.want
    if not w or S.wantTick ~= st.tick or S.wantFromBoard then return end
    w[t] = math.max(0, (w[t] or 0) - 1)
end

-- another land factory standing idle that could make an engineer of tier t (and, given `below`, of a lower tier than
-- that): it makes the engineer, this factory makes army units
local function OtherLandFree(st, A, factory, t, below)
    for _, f in (st.factories or {}) do
        if f ~= factory and not A.Gone(f) and f:GetFractionComplete() >= 1 and not f:IsUnitState('Upgrading')
            and EntityCategoryContains(categories.LAND, f) and not EntityCategoryContains(categories.AIR, f)
            and f:IsIdleState() and not f:IsPaused()
            and not (f.EcoUpgradeIssued and st.tick - f.EcoUpgradeIssued < kIssuedTicks) then
            local ft = A.Fact(f:GetUnitId()).tech
            if ft >= t and (not below or ft < below) then return true end
        end
    end
    return false
end

-- the factory makes an engineer of tier t, if it can: the tier, with the blueprint on factory.EcoEngineerBp
local function Hand(st, A, S, factory, t)
    -- (round 17 step 2a, r17EngCap, from 3:00: no engineer over the board's cap, eco/board.lua's EngineerCap, whichever
    -- rule asks; T2 and T3 builders up to kR17TopSlack over it, for the steps only they build)
    if st.L and st.L.r17EngCap and (st.tick or 0) >= 1800 then
        local B = Mod('board')
        local cap = B and B.EngineerCap and B.EngineerCap(st)
        if cap then
            local E = Engineers(st, A, S)
            local n = E.total + E.making[1] + E.making[2] + E.making[3] + S.handNow[1] + S.handNow[2] + S.handNow[3]
            if n >= cap + ((t >= 2) and kR17TopSlack or 0) then
                S.r17CapHeld = (S.r17CapHeld or 0) + 1
                return nil
            end
        end
    end
    for _, id in (A.Choices(st, factory, 'engineer') or {}) do
        if A.Fact(id).tech == t then
            S.handNow[t] = S.handNow[t] + 1
            S.handed = S.handed + 1
            factory.EcoEngineerBp = id
            Note(st, S, t)
            -- (E1, E1b: its next turn is the army's; Track confirms it once the engineer is begun)
            if st.L and (st.L.eco_e1 or st.L.eco_e1b) then factory.EcoE1Last = 'eng' end
            return t
        end
    end
    return nil
end

-- (E1b) the oldest land factory standing (the lowest entity id), kept while it stands
local function E1bFirstLand(st, A, S)
    local f = S.e1bFirstF
    if f and not A.Gone(f) then return f end
    local best, bestId
    for _, u in (st.factories or {}) do
        if not A.Gone(u) and u:GetFractionComplete() >= 1 and EntityCategoryContains(categories.LAND, u)
            and not EntityCategoryContains(categories.AIR, u) then
            local id = Id(u)
            if not bestId or id < bestId then best, bestId = u, id end
        end
    end
    S.e1bFirstF = best
    return best
end

-- (E1b) a land factory's turn under the early rule: returns the tier (an engineer, handed), nil and true (army units),
-- or nil and false (not decided here: the rules below as before).
--   before 3:00  the first land factory makes engineers back to back while we have fewer than 10 (with the float rule's
--                "engineers", any land factory); at 10, or another factory: as before (the opening, the board)
--   from 3:00    below the line (26 / 45 / 65 at 5 / 6 / 8 min): engineer and army unit in turn (the float rule's
--                "engineers": an engineer every turn); at or over it: army units only until 8:00, then the board's wants,
--                still in turn. The engineer's tier: the highest the board wants that this factory makes, else T1.
local function E1bWant(st, A, S, factory, ftech)
    local tick = st.tick
    local have, E = E1bEngineers(st, A, S)
    for t = 1, 3 do have = have + S.handNow[t] end
    local float = S.e1bFloat == 'engineers'
    if tick < kE1bFirstUntil then
        if have < kE1bFirstEngineers then
            local first = E1bFirstLand(st, A, S) == factory
            if first or float then
                local got = Hand(st, A, S, factory, 1)
                if got then
                    if first then
                        S.e1bFirstMade = (S.e1bFirstMade or 0) + 1
                    else
                        S.e1bFloatEng = (S.e1bFloatEng or 0) + 1
                    end
                    return got, true
                end
            end
        end
        return nil, false
    end
    if have >= E1bLine(tick) then
        if tick < kE1bLineHoldUntil then
            S.e1bHeld = (S.e1bHeld or 0) + 1
            return nil, true
        end
        if factory.EcoE1Last == 'eng' then
            S.e1bArmyTurns = (S.e1bArmyTurns or 0) + 1
            return nil, true
        end
        return nil, false
    end
    local engTurn = factory.EcoE1Last ~= 'eng'
    if not engTurn and not float then
        S.e1bArmyTurns = (S.e1bArmyTurns or 0) + 1
        return nil, true
    end
    local want = BoardWant(st, A, S, E)
    local t = 1
    for k = ftech, 2, -1 do
        if (want[k] or 0) > 0 then
            t = k
            break
        end
    end
    local got = Hand(st, A, S, factory, t)
    if not got and t > 1 then got = Hand(st, A, S, factory, 1) end
    if got then
        if engTurn then
            S.e1bEngTurns = (S.e1bEngTurns or 0) + 1
        else
            S.e1bFloatEng = (S.e1bFloatEng or 0) + 1
        end
        return got, true
    end
    return nil, true
end

-- (round 10, E1c) a land factory's turn under the reference line: the tier (an engineer, handed), nil and true (army
-- units), or nil and false (not decided here: no reference state). Before 3:00 the opening's word on its first factory
-- stands (an engineer, or a tank). Else the most behind of what the factory can serve, 45 s ahead: engineers (ours and
-- those ordered since the last count) or, while we have fewer than kE1cEngOver x the reference's engineers, factories /
-- extractors / energy with board work no engineer took (eco/board.lua's e1cUnmet): an engineer; army mass (the army
-- units ordered since the last count at kE1cTankMass each): an army unit. Ties: an engineer. The engineer's tier: the
-- highest the board wants that this factory makes, else T1.
local function E1cWant(st, A, S, factory, ftech)
    local E1 = E1cState(st)
    if not E1 then return nil, false end
    if st.tick < kE1cOpeningUntil and st.L.eco_opening ~= false then
        local O = Mod('opening')
        if O and O.WantEngineer then
            local ok, r, why = pcall(O.WantEngineer, st, A, factory)
            if ok and type(r) == 'number' then
                local got = Hand(st, A, S, factory, Tier(math.min(r, ftech)))
                if got then
                    E1.cnt.opening = E1.cnt.opening + 1
                    E1.handed = (E1.handed or 0) + 1
                    return got, true
                end
            elseif ok and (r == false or why == 'tank') then
                E1.cnt.opening = E1.cnt.opening + 1
                E1.armyAdd = (E1.armyAdd or 0) + 1
                return nil, true
            end
        end
    end
    local ref, ours = E1.ref, E1.ours
    local oursEng = (ours.eng or 0) + (E1.handed or 0)
    -- (round 12, P2: engineers for the reclaim by value while the board finds reclaim for them and we have fewer
    -- than kR12EngOfRef x the reference's engineers: every other unit of each land factory a T1 engineer, the army
    -- the rest; not while mass is short)
    if st.L.eco_r12board then
        local B = st.eco.board
        local R12 = B and B.r12
        if R12 and (R12.recWant or 0) > 0 and oursEng < (ref.eng or 0) * kR12EngOfRef and not MassShort(st) then
            if factory.EcoR12Last == 'eng' then
                factory.EcoR12Last = nil
            else
                local got = Hand(st, A, S, factory, 1)
                if got then
                    factory.EcoR12Last = 'eng'
                    E1.handed = (E1.handed or 0) + 1
                    E1.cnt.engFor = E1.cnt.engFor + 1
                    S.r12Eng = (S.r12Eng or 0) + 1
                    return got, true
                end
            end
        end
    end
    local best = E1cShare(ref.eng or 0, oursEng)
    local via = nil
    local B = st.eco.board
    local un = B and B.e1cUnmet
    if un and oursEng < (ref.eng or 0) * kE1cEngOver then
        for i = 1, table.getn(kE1cBoardItems) do
            local k = kE1cBoardItems[i]
            if (un[k] or 0) > 0 and (E1.short[k] or 0) > best then best, via = E1.short[k], k end
        end
    end
    local armyShort = E1cShare(ref.army or 0, (ours.army or 0) + (E1.armyAdd or 0) * kE1cTankMass)
    if armyShort > best then
        E1.cnt.army = E1.cnt.army + 1
        E1.armyAdd = (E1.armyAdd or 0) + 1
        return nil, true
    end
    local want = BoardWant(st, A, S, Engineers(st, A, S))
    local t = 1
    for k = ftech, 2, -1 do
        if (want[k] or 0) > 0 then
            t = k
            break
        end
    end
    local got = Hand(st, A, S, factory, t)
    if not got and t > 1 then got = Hand(st, A, S, factory, 1) end
    if got then
        E1.handed = (E1.handed or 0) + 1
        if via then E1.cnt.engFor = E1.cnt.engFor + 1 else E1.cnt.engDirect = E1.cnt.engDirect + 1 end
        return got, true
    end
    -- (no engineer this factory can make: the army's)
    E1.cnt.army = E1.cnt.army + 1
    E1.armyAdd = (E1.armyAdd or 0) + 1
    return nil, true
end

-- The tier of engineer this idle factory should make now, or nil (army units).
function R18(st)
    if not (st.L and st.L.r18Grow) then return nil end
    local G = Mod('grow')
    return (G and G.On(st)) and G or nil
end

function R18Want(st, A, S, factory, ftech, E, boardWant, hand)
    local G = R18(st)
    local n = E.total + E.making[1] + E.making[2] + E.making[3] + S.handNow[1] + S.handNow[2] + S.handNow[3]
    local want = boardWant(st, A, S, E)
    -- (round 22, isle.lua: the tier-1 factories, most of them air, leave room for the engineers who build the big generators)
    if st.isle and st.isle.air then
        local r = import('/moho64ui/reforged/isle.lua').EngTier(st, ftech, E, S.handNow)
        if r == 0 then return nil end
        if r then
            local got = hand(st, A, S, factory, r)
            if got then return got end
        end
    end
    if n >= G.EngineersWant(st) then return nil end
    if st.L.r61Float and import('/moho64ui/reforged/eco/float.lua').Turn(st, factory, n) then return nil end   -- (round 61)
    if n >= G.EngineersFirst(st) and G.UnitTurn(st) and not (st.L.r23Turn and G.HandsTurn(st, factory, n)) then
        -- (round 29, r29Hands with r29_turn: a part of the factories makes engineers while hands are missing)
        local C = st.L.r29_turn and Census(st, A, S)
        if not (C and Mod('hands').Turn(st, n, E.making[1] + S.handNow[1], C.landTier[1] + C.landTier[2] + C.landTier[3])) then return nil end
    end
    local t = 1
    for k = ftech, 2, -1 do
        if (want[k] or 0) > 0 then
            t = k
            break
        end
    end
    local got = hand(st, A, S, factory, t)
    if not got and t > 1 then got = hand(st, A, S, factory, 1) end
    return got
end

local function WantCore(st, A, factory)
    if not On(st) or not A or not factory or A.Gone(factory) then return nil end
    if factory:GetFractionComplete() < 1 or factory:IsUnitState('Upgrading') then return nil end
    local S = State(st)
    if not st.tick then return nil end
    if factory.EcoUpgradeIssued and st.tick - factory.EcoUpgradeIssued < kIssuedTicks then return nil end
    if S.handTick ~= st.tick then
        S.handTick = st.tick
        S.handNow = { 0, 0, 0 }
    end
    local ftech = Tier(A.Fact(factory:GetUnitId()).tech)
    local isLand = EntityCategoryContains(categories.LAND, factory) and not EntityCategoryContains(categories.AIR, factory)
    -- (round 22, isle.lua: with no land way to any enemy the air factories make the engineers as well)
    if st.isle and st.isle.air then isLand = true end
    -- (round 16, r16Split: below the security target, with our engineers at the plan's count, the turn is the army's)
    if isLand and st.L.r16Split and not R18(st) then
        local Lv = Mod('live')
        if Lv and Lv.ArmyFirst and Lv.ArmyFirst(st, A) then return nil end
    end
    -- (round 19, r19Outlet: hands for the experimentals and the T3 factories while the store is half full)
    if isLand and ftech >= 3 and R18(st) and R18(st).Out(st, 'Exp') then
        local E = Engineers(st, A, S)
        if E.done[3] + E.making[3] + S.handNow[3] < R18(st).TopWant(st) then
            local got = Hand(st, A, S, factory, 3)
            if got then return got end
        end
    end
    -- (round 15 E, st.L.ecoLive after the hand-over: a T2/T3 land factory makes the T2/T3 builders first, eco/live.lua's
    -- WantTop: the big generators and the T3 steps need them)
    if isLand and ftech >= 2 and st.L.ecoLive then
        local Lv = Mod('live')
        local t = Lv and Lv.WantTop and Lv.WantTop(st, A, ftech)
        if t then
            local got = Hand(st, A, S, factory, Tier(math.min(t, ftech)))
            if got then return got end
        end
    end
    -- (round 27, r27Post: a factory out there makes the engineers for the points round it first)
    if isLand and st.L.r27Post then
        local yes, p = Mod('post').Wants(st, A, factory)
        if yes then
            local got = Hand(st, A, S, factory, 1)
            if got then
                Mod('post').Made(st, p)
                return got
            end
        end
    end
    -- (round 18: engineers by the income, eco/grow.lua, in place of the reference line's)
    if isLand and R18(st) then return R18Want(st, A, S, factory, ftech, Engineers(st, A, S), BoardWant, Hand) end
    -- (round 10, E1c: the reference line decides for every land factory, in place of E1's and E1b's rules)
    if isLand and st.L.eco_e1c then
        local r, decided = E1cWant(st, A, S, factory, ftech)
        if decided then return r end
    end
    -- (round 9, E1b: the early rule decides first, and in place of E1's turns)
    if isLand and st.L.eco_e1b then
        local r, decided = E1bWant(st, A, S, factory, ftech)
        if decided then return r end
    end
    -- (E1) from 3:00 a land factory alternates: after an engineer, an army unit (nil: ai.lua orders the army's). With
    -- no engineer wanted on its engineer turn it makes the army's too, and the next turn may be an engineer again
    if isLand and st.L.eco_e1 and not st.L.eco_e1b and st.tick >= kE1From and factory.EcoE1Last == 'eng' then
        S.e1Turns = (S.e1Turns or 0) + 1
        return nil
    end
    local E = Engineers(st, A, S)
    -- (the board's wants for this tick, asked before any order, so every engineer ordered comes off them)
    local want = BoardWant(st, A, S, E)
    -- the opening has its say first while it runs (and to 8:00: its first factory's rules last that long and it ends
    -- them itself): a number is the tier; false, or nil with 'tank', army units; plain nil leaves it to the board
    -- (E1b: from 3:00 its line is the first factory's rule too)
    if (not OpeningDone(st) or st.tick < kOpeningAskTicks) and not (st.L and st.L.eco_opening == false)
        and not (st.L.eco_e1b and st.tick >= kE1bFirstUntil) then
        local O = Mod('opening')
        if O and O.WantEngineer then
            local ok, r, why = pcall(O.WantEngineer, st, A, factory)
            if ok and type(r) == 'number' then
                local got = Hand(st, A, S, factory, Tier(math.min(r, ftech)))
                if got then return got end
            elseif ok and (r == false or why == 'tank') then
                return nil
            end
        end
    end
    -- engineers before this factory's upgrade (its gate: 1.5 engineers per mass point, or a T2 one before T3)
    local ef = factory.EcoEngFirst
    if ef and st.tick - (ef.tick or 0) < kEngFirstTicks and not MassShort(st) then
        local tier = Tier(ef.tier)
        local have = EngineersAtLeast(E, tier)
        for k = tier, 3 do have = have + S.handNow[k] end
        if have < (ef.need or 0) then
            local got = Hand(st, A, S, factory, Tier(math.min(tier, ftech)))
            if got then return got end
        end
    end
    -- the board's demand (it counts the engineers being made already), only from factories of the tier or above
    for t = ftech, 1, -1 do
        if (want[t] or 0) > 0 then
            local defer = false
            if not isLand then
                -- (air factories only while the land ones are busy)
                defer = OtherLandFree(st, A, factory, t, nil)
            elseif t < ftech then
                -- (a lower tier's engineer from a lower-tier factory standing idle, if there is one)
                defer = OtherLandFree(st, A, factory, t, ftech)
            end
            if not defer then
                local got = Hand(st, A, S, factory, t)
                if got then return got end
            end
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------------------------------------------
-- round 13, B (st.L.r13Spend, from the plan's hand-over; C2's unit-mix table, archive/ai-plans/round-13-mix-table.md):
-- the army's turn of a tier-2 or tier-3 land factory makes the table's body, ordered through ai.lua's engineer hook
-- (the blueprint left on factory.EcoEngineerBp, the tier 3 handed back, which the board's wants never hold: T3
-- engineer wants are not in this file's play). Tier 2: direct-fire land units (no indirect fire, AA, shields,
-- engineers, scouts) and T2 mobile flak at kR13FlakEvery direct-fire units to one; the dearest direct-fire unit twice to
-- each other one (UEF Pillar 2 : Mongoose 1; Aeon Obsidian and Blaze). Tier 3: the cheapest tier-3 direct-fire land unit
-- (Titan, Harbinger; not Percivals, Sprite Strikers). Counts are our standing units of each blueprint; ties by id.
kR13FlakEvery = 6

local R13Lists = {}   -- (the candidates by factory blueprint, made once: { df = { ids, dearest first }, flak = { ids } })

local function R13Candidates(st, A, f)
    local uid = f:GetUnitId()
    local c = R13Lists[uid]
    if c then return c end
    local tech = A.Fact(uid).tech
    local base = categories.LAND * categories.MOBILE - categories.ENGINEER - categories.COMMAND - categories.SUBCOMMANDER
    local tcat = categories.TECH2
    if tech >= 3 then tcat = categories.TECH3 end
    local dfCat = base * categories.DIRECTFIRE * tcat - categories.ANTIAIR - categories.INDIRECTFIRE - categories.SHIELD
        - categories.SCOUT - categories.EXPERIMENTAL
    local df, flak = {}, {}
    for _, id in (EntityCategoryGetUnitList(dfCat) or {}) do
        -- [r17-2a] (ai.lua's r17Picks: no unit whose weapon is its own death; Cybran's Fire Beetle was the dearest)
        if f:CanBuild(id) and not (st.L and st.L.r17Picks and A.Fact(id).suicide) then table.insert(df, id) end
    end
    if tech == 2 then
        for _, id in (EntityCategoryGetUnitList(base * categories.ANTIAIR * categories.TECH2) or {}) do
            if f:CanBuild(id) then table.insert(flak, id) end
        end
        table.sort(flak)
    end
    if tech >= 3 then
        -- (the cheapest only)
        table.sort(df, function(a, b)
            local ma, mb = A.Fact(a).mass, A.Fact(b).mass
            if ma ~= mb then return ma < mb end
            return a < b
        end)
        if df[1] then df = { df[1] } end
    else
        table.sort(df, function(a, b)
            local ma, mb = A.Fact(a).mass, A.Fact(b).mass
            if ma ~= mb then return ma > mb end
            return a < b
        end)
    end
    c = { df = df, flak = flak }
    R13Lists[uid] = c
    return c
end

-- our standing mobile land units by blueprint (made once a tick)
local function R13Counts(st)
    local S = State(st)
    if S.r13CountTick == st.tick and S.r13Counts then return S.r13Counts end
    local n = {}
    for _, u in (st.brain:GetListOfUnits(categories.LAND * categories.MOBILE, false) or {}) do
        if not u.Dead and u:GetFractionComplete() >= 1 then
            local id = u:GetUnitId()
            n[id] = (n[id] or 0) + 1
        end
    end
    S.r13Counts, S.r13CountTick = n, st.tick
    return n
end

local function R13Unit(st, A, f)
    if A.Gone(f) or f:IsPaused() or not EntityCategoryContains(categories.LAND, f) or EntityCategoryContains(categories.AIR, f) then
        return nil
    end
    if A.Fact(f:GetUnitId()).tech < 2 then return nil end
    local c = R13Candidates(st, A, f)
    if not c.df[1] then return nil end
    local pick
    if c.flak[1] then
        local n = R13Counts(st)
        local dfN, flakN = 0, 0
        for i = 1, table.getn(c.df) do dfN = dfN + (n[c.df[i]] or 0) end
        for i = 1, table.getn(c.flak) do flakN = flakN + (n[c.flak[i]] or 0) end
        if flakN * kR13FlakEvery < dfN then pick = c.flak[1] end
    end
    if not pick then
        local best, bestS
        for i = 1, table.getn(c.df) do
            local id = c.df[i]
            local w = 1
            if i == 1 then w = 2 end
            local s = (R13Counts(st)[id] or 0) / w
            if not bestS or s < bestS then best, bestS = id, s end
        end
        pick = best
    end
    if not pick then return nil end
    f.EcoEngineerBp = pick
    local S = State(st)
    S.r13Units = (S.r13Units or 0) + 1
    return 3
end

-- The tier of engineer this idle factory should make now, or nil (army units); round 13 B: on the army's turn of a
-- T2 or T3 land factory, the mix table's unit instead (handed back as tier 3, its blueprint on the factory)
function WantEngineer(st, A, factory)
    local r = WantCore(st, A, factory)
    if r == nil and R13On(st) and factory and On(st) and st.tick then return R13Unit(st, A, factory) end
    return r
end
