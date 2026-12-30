-- Reforged AI economy (round 7): the stall manager, the pausing part of feature 9 of
-- archive/ai-plans/m28-clean-room-economy.md. Written from that plain-words description and the round 7 contract only.
--
-- Every economy step (Step, called by eco/eco.lua after power, reclaim and expansion):
--   mass stall    mass storage under 1% and spending 20%+ over income: units are paused until the estimated draw cut
--                 is about 80% of the deficit, the least important first: engineers on missile defence, engineer
--                 stations, the spare extractor upgrades (the one nearest done keeps going), first- then second-tier
--                 land factories, engineers on low-value jobs (board priority 100+), then upgrade helpers and storage
--                 builders. With enemies at our base the land factories go last. Back on, the most important first,
--                 once storage is over 0.5% and income covers spending again, as far as the income surplus and a slice
--                 of the store pay for. Mass is left alone while an energy stall is handled.
--   energy stall  from 2 minutes; energy storage under 8%, or under 60% with the net under 20 E/s: fabricators (their
--                 production switch), engineers on missile defence, artillery buildings, air factories, engineers on
--                 other non-power jobs (before 3 minutes even extractor building), until the net reaches +25. Never
--                 power builders (an EcoJob key starting 'power', or a generator as the target). Back on once storage
--                 is over 25% with the net holding, as far as the net above 20 (and above 60%, a slice of the store).
-- A unit's draw is estimated from the blueprint it builds: its build rate x the target's BuildCostMass (Energy) /
-- BuildTime. Only units this module paused come back on (u.EcoPaused = true); units paused by anyone else (ai.lua's
-- Shed marks u.ReforgedShed) are never touched.
--
-- Shared: st.eco.stall = { mass = bool, energy = bool, paused = count, massPaused = n, energyPaused = n,
--                          heldMass = mass/s held back, heldEnergy = E/s held back, list = { records } }

-- ---------------------------------------------------------------------------------------------------------------
-- Numbers (the tuning's to change)

local kMassEmpty = 0.01          -- mass storage counts as empty under this share ...
local kMassOver = 1.2            -- ... and the mass stall is on with spending this many times income or more
local kMassCut = 0.8             -- the share of the deficit to cut by pausing
local kMassClear = 0.005         -- the mass stall is over once storage is above this share ...
local kMassCover = 1.03          -- ... and income is this many times spending (the hysteresis)
local kMassDrainSecs = 20        -- units come back on as far as the income surplus plus the store over this many s
local kMassAllClear = 0.2        -- above this storage share every mass-paused unit may come back on

local kEnergyFromTick = 1200     -- energy stalls are handled from 2 minutes in
local kEnergyMexUntil = 1800     -- before 3 minutes even engineers building extractors pause for energy
local kEnergyLow = 0.08          -- the energy stall: storage under this share ...
local kEnergyMid = 0.6           -- ... or under this share ...
local kEnergyNetMin = 20         -- ... with the net under this (E/s)
local kEnergyNetWant = 25        -- pausing goes on until the estimated net is at least this
local kEnergyRefill = 0.05       -- under kEnergyLow the net wanted grows by this share of gross energy (a refill)
local kEnergyOff = 0.25          -- the energy stall is over once storage is above this share with the net holding
local kEnergyDrainSecs = 30      -- above kEnergyMid units come back on as far as the store above it over this many s
local kEnergyAllClear = 0.9      -- above this storage share every energy-paused unit may come back on (energy-wise)

local kBaseRadius = 60           -- enemies within this of our start ...
local kBaseThreat = 100          -- ... worth more than this (mass x health) keep the land factories running longest
local kMinDraw = 0.05            -- a unit drawing less than this a second is not worth pausing

-- the board's priorities (the contract's table)
local kPrioStorage = 90          -- mass storage
local kPrioHelp = 95             -- helping extractor upgrades
local kPrioLow = 100             -- low-value jobs: this and above

-- importance in a mass stall: the lowest pauses first and comes back last
local kRankMassTmd = 10
local kRankMassStation = 20
local kRankMassUpgrade = 30
local kRankMassLandT1 = 40
local kRankMassLandT2 = 50
local kRankMassLowJob = 60       -- + 0..2 by the job's priority, the least important first
local kRankMassOther = 65        -- an engineer on a build of unknown priority (not power, not an extractor)
local kRankMassHelper = 70
local kRankMassStorage = 75
local kRankMassLandT1Defended = 90
local kRankMassLandT2Defended = 95

-- importance in an energy stall
local kRankEnergyFab = 10
local kRankEnergyTmd = 20
local kRankEnergyArtillery = 30
local kRankEnergyAir = 40
local kRankEnergyUpgrade = 5     -- (round 22, isle.lua: extractors going up with a full mass store)
local kRankEnergyEngineer = 50   -- + 0..2 by the job's priority (+1 when unknown)
local kRankEnergyMex = 60        -- engineers building extractors, before kEnergyMexUntil only

local kToggle = 'RULEUTC_ProductionToggle'   -- a fabricator's production switch ...
local kToggleBit = 4                          -- ... as the engine numbers it
local kHuge = 1e12

-- round 8, track E2 (st.L.eco_e2; off by default: archive/ai-plans/round-8-plan.md). In a mass stall, without enemies at
-- our base: the tier-1 factories past the T1 cap (eco/factories.lua's st.eco.factories.capT1; the newest past it) pause
-- before the extractor upgrades (kRankMassUpgrade) and come back after them; a factory going up a tier (the HQ
-- upgrade) pauses after the tier-1 factories. Module fields, not locals (the 32-upvalue limit).
kE2RankBeyond = 25
kE2RankHQ = 45

-- round 12, P2 (st.L.eco_r12board, while the calculator's plan does not run): with the mass store over kR12FloatRatio
-- (mass going to waste) the energy stall is called only under kR12EnergyMid of storage with a thin net (else under
-- 60%): pausing the builders on a full mass store wastes mass. Module fields; with the flag off nothing is read.
kR12FloatRatio = 0.9
kR12EnergyMid = 0.25

-- the kinds, in the order the minute line lists them ('beyondCap' and 'hqUpgrade' only with E2)
local kKinds = { 'fabricator', 'tmd', 'station', 'upgrade', 'artillery', 'landFactory', 'airFactory', 'engineer',
    'helper', 'storage', 'extractor', 'beyondCap', 'hqUpgrade' }

-- ---------------------------------------------------------------------------------------------------------------
-- Small helpers

local function Gone(u)
    return (not u) or u.Dead or u:BeenDestroyed()
end

local function Id(u)
    return tonumber(u:GetEntityId()) or 0
end

local function Is(cat, u)
    if not cat then return false end
    return EntityCategoryContains(cat, u) and true or false
end

-- categories that may be missing in a mod set, read once and safely
local Cats = nil
local function SafeCat(f)
    local ok, c = pcall(f)
    if ok then return c end
    return nil
end
local function ModuleCats()
    if Cats then return Cats end
    Cats = {
        station = SafeCat(function() return categories.ENGINEERSTATION * categories.STRUCTURE end),
        fab = SafeCat(function() return categories.MASSFABRICATION * categories.STRUCTURE end),
        artillery = SafeCat(function() return categories.ARTILLERY * categories.STRUCTURE end),
        land = SafeCat(function() return categories.STRUCTURE * categories.FACTORY * categories.LAND end),
        air = SafeCat(function() return categories.STRUCTURE * categories.FACTORY * categories.AIR end),
    }
    return Cats
end

-- a blueprint's build cost and time, read once
local Costs = {}
local function CostOf(id, bp)
    local c = id and Costs[id]
    if c then return c end
    if not bp and id then
        local get = rawget(_G, 'GetUnitBlueprintByName')
        if get then bp = get(id) end
    end
    local eco = (bp and bp.Economy) or {}
    c = { m = eco.BuildCostMass or 0, e = eco.BuildCostEnergy or 0, t = math.max(0.1, eco.BuildTime or 1) }
    if bp and id then Costs[id] = c end
    return c
end

local function Rate(A, u)
    if A.BuildRate then return A.BuildRate(u) end
    local r = u.GetBuildRate and u:GetBuildRate()
    return math.max(1, type(r) == 'number' and r or 5)
end

-- mass/s and energy/s a builder spends on a target under construction
local function DrawOn(A, u, t)
    if not t or not t.GetUnitId then return 0, 0 end
    local c = CostOf(t:GetUnitId(), t:GetBlueprint())
    local r = Rate(A, u)
    return r * c.m / c.t, r * c.e / c.t
end

-- an upgrade whose new unit cannot be read: what its blueprint upgrades to
local function UpgradeDraw(A, u)
    local f = A.Fact and A.Fact(u:GetUnitId())
    local up = f and f.up
    if not up then return 0, 0 end
    local c = CostOf(up, nil)
    local r = Rate(A, u)
    return r * c.m / c.t, r * c.e / c.t
end

-- the unit a builder is working on (its focus, else the scripts' UnitBeingBuilt), or nil
local function Focus(u)
    local t = u.GetFocusUnit and u:GetFocusUnit()
    if t and (t == u or type(t) ~= 'table' or not t.GetUnitId or Gone(t)) then t = nil end
    if not t then
        t = u.UnitBeingBuilt
        if t and (t == u or type(t) ~= 'table' or not t.GetUnitId or Gone(t)) then t = nil end
    end
    return t
end

-- what a builder is putting build power into now (a unit under construction) and the unit it guards (assists);
-- nil when it builds nothing (walking, reclaiming, idle)
local function Work(u)
    if u:IsUnitState('Reclaiming') or u:IsUnitState('Capturing') then return nil end
    local g = u.GetGuardedUnit and u:GetGuardedUnit()
    if g and (type(g) ~= 'table' or not g.GetUnitId or Gone(g)) then g = nil end
    local t
    if u:IsUnitState('Building') or u:IsUnitState('Repairing') or u:IsUnitState('Upgrading') then t = Focus(u) end
    if not t and g and (g:IsUnitState('Upgrading') or g:IsUnitState('Building')) then t = Focus(g) end
    if not t or t:GetFractionComplete() >= 1 then return nil end
    return t, g
end

local function KindOf(st, t)
    local c = st.cats or {}
    if Is(c.power, t) or Is(c.hydro, t) then return 'power' end
    if Is(c.mex, t) then return 'mex' end
    if Is(c.tmd, t) then return 'tmd' end
    if Is(c.storage, t) then return 'storage' end
    return 'other'
end

local function PowerKey(key)
    return type(key) == 'string' and string.sub(key, 1, 5) == 'power'
end

-- the board's priorities by job key, if the board keeps its jobs where we can read them (filled once per scan)
local function BoardPriorities(st)
    local out = {}
    local b = st.eco and st.eco.board
    if type(b) ~= 'table' then return out end
    for _, name in ipairs({ 'byKey', 'jobsByKey' }) do
        local t = b[name]
        if type(t) == 'table' then
            for k, j in pairs(t) do
                if type(k) == 'string' and type(j) == 'table' and type(j.priority) == 'number' then out[k] = j.priority end
            end
        end
    end
    for _, name in ipairs({ 'jobs', 'list' }) do
        local t = b[name]
        if type(t) == 'table' then
            for _, j in ipairs(t) do
                if type(j) == 'table' and type(j.key) == 'string' and type(j.priority) == 'number' then out[j.key] = j.priority end
            end
        end
    end
    return out
end

-- an engineer's job priority (nil when unknown) and job key
local function JobInfo(e, prios)
    local j = e.EcoJob
    if type(j) ~= 'table' then return nil, nil end
    local key = j.key
    local p = j.priority
    -- (the integrator: the board keeps it as `prio`)
    if type(p) ~= 'number' then p = j.prio end
    if type(p) ~= 'number' and type(j.job) == 'table' then p = j.job.priority end
    if type(p) ~= 'number' and type(key) == 'string' and prios then p = prios[key] end
    if type(p) ~= 'number' then p = nil end
    return p, key
end

-- a job priority as a rank offset 0..2: the less important (higher number) the smaller
local function Sub(p)
    local s = (200 - p) / 100
    if s < 0 then s = 0 elseif s > 2 then s = 2 end
    return s
end

-- is a unit's production switch off already (by anyone)? nil when the engine will not say
local function ToggleOn(u)
    if not u.GetScriptBit then return nil end
    local ok, v = pcall(u.GetScriptBit, u, kToggleBit)
    if ok and type(v) == 'boolean' then return v end
    ok, v = pcall(u.GetScriptBit, u, kToggle)
    if ok and type(v) == 'boolean' then return v end
    return nil
end

-- what an artillery building draws: the engine's reading when it gives one, else its weapons' charging draw
local ArtDraw = {}
local function ArtilleryDraw(u)
    if u.GetConsumptionPerSecondEnergy then
        local ok, v = pcall(u.GetConsumptionPerSecondEnergy, u)
        if ok and type(v) == 'number' then return v end
    end
    local id = u:GetUnitId()
    local d = ArtDraw[id]
    if d then return d end
    d = 0
    local bp = u:GetBlueprint()
    for _, w in ipairs((bp and bp.Weapon) or {}) do
        local x = w.EnergyDrainPerSecond or 0
        if x <= 0 and (w.EnergyRequired or 0) > 0 then x = w.EnergyRequired * (w.RateOfFire or 0.1) end
        d = d + x
    end
    ArtDraw[id] = d
    return d
end

-- a unit we may pause: alive, finished, not paused by anyone, not ours already, not ai.lua's Shed's
local function Free(u)
    return not Gone(u) and not u.EcoPaused and not u.ReforgedShed and u:GetFractionComplete() >= 1 and not u:IsPaused()
end

-- class: 'builder' (engineers, stations: released when given other work), 'work' (factories, upgrades: released
-- when their build goes), 'static' (fabricators, artillery)
local function Add(out, u, rank, mass, energy, kind, class, key, target, guard, how)
    table.insert(out, { u = u, id = Id(u), rank = rank, mass = mass or 0, energy = energy or 0, kind = kind,
        class = class, key = key, target = target, guard = guard, how = how or 'pause' })
end

local function ByRankUp(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.id < b.id
end

local function ByRankDown(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    return a.id < b.id
end

local function NewMinute()
    return { paused = 0, released = 0, mass = 0, energy = 0, held = 0, kinds = {} }
end

local function Log(st, A, text)
    if A.Log then
        A.Log(st, 'stall', text)
    else
        LOG(string.format('Reforged eco stall army %d: %s', st.index or 0, text))
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Candidates

-- (split in four: Lua 5.0 allows a function 32 upvalues)

-- engineers: missile defence first; low-value jobs, helpers and storage builders last; never power or extractors
-- (round 20: the crew of a point the army covers builds on)
local function Front20(st, e) return st.front and st.front.cover and import('/moho64ui/reforged/eco/front.lua').Crew(e) end

local function MassEngineers(st, A, prios, out)
    for _, e in ipairs(st.engineers or {}) do
        if Free(e) and not Front20(st, e) then
            local t, g = Work(e)
            if t then
                local kind = KindOf(st, t)
                local p, key = JobInfo(e, prios)
                local helper = (g and g:IsUnitState('Upgrading')) and true or false
                local rank, label = nil, 'engineer'
                if kind == 'power' or (kind == 'mex' and not helper) then
                    rank = nil
                elseif kind == 'tmd' then
                    rank, label = kRankMassTmd, 'tmd'
                elseif helper or p == kPrioHelp then
                    rank, label = kRankMassHelper, 'helper'
                elseif kind == 'storage' or p == kPrioStorage then
                    rank, label = kRankMassStorage, 'storage'
                elseif p then
                    if p >= kPrioLow then rank = kRankMassLowJob + Sub(p) end
                else
                    rank = kRankMassOther
                end
                if rank then
                    local m, en = DrawOn(A, e, t)
                    Add(out, e, rank, m, en, label, 'builder', key, t, g)
                end
            end
        end
    end
end

-- engineer stations
local function MassStations(st, A, mc, out)
    if not (mc.station and st.brain) then return end
    for _, s in ipairs(st.brain:GetListOfUnits(mc.station, false) or {}) do
        if Free(s) then
            local t, g = Work(s)
            if t then
                local m, en = DrawOn(A, s, t)
                Add(out, s, kRankMassStation, m, en, 'station', 'builder', nil, t, g)
            end
        end
    end
end

-- extractor upgrades: all but the one nearest done
local function MassUpgrades(st, A, out)
    local ups = {}
    local keep, keepProg, keepId = nil, 0, 0
    for _, m in ipairs(st.mexes or {}) do
        if not Gone(m) and m:IsUnitState('Upgrading') then
            local t = Focus(m)
            local prog = m.GetWorkProgress and m:GetWorkProgress()
            if (type(prog) ~= 'number' or prog <= 0) and t then prog = t:GetFractionComplete() end
            if type(prog) ~= 'number' then prog = 0 end
            local id = Id(m)
            if not keep or prog > keepProg or (prog == keepProg and id < keepId) then keep, keepProg, keepId = m, prog, id end
            table.insert(ups, { u = m, t = t })
        end
    end
    -- (round 13, B: the upgrades are a share of their own: in a mass stall they pause after the factories and helpers)
    local rank = kRankMassUpgrade
    -- (round 15 E, P4: the live calculator's budgets the same, st.L.ecoLive)
    -- (round 15 E: tried, the upgrades pausing before the factories again while the army is short of its floor:
    -- p4live5-777-B, T2 extractors 5 at 15:00 (p4live3 11), 8 to 10 upgrades stood paused half-built, the army no
    -- larger (6,797 to 6,431): taken out)
    if st.L and (st.L.r13Spend or st.L.ecoLive) and not (st.eco.plan and st.eco.plan.active) then rank = kR13RankUpgrade end
    for _, r in ipairs(ups) do
        if r.u ~= keep and Free(r.u) then
            local m, en
            if r.t then m, en = DrawOn(A, r.u, r.t) else m, en = UpgradeDraw(A, r.u) end
            Add(out, r.u, rank, m, en, 'upgrade', 'work', nil, r.t, nil)
        end
    end
end

-- (E2) our tier-1 factories past the T1 cap: the standing ones, land and air, in id order; those after the first
-- `cap` are past it. A set of ids, or nil (no E2, or no cap)
local function BeyondCap(st, A)
    local F = st.eco and st.eco.factories
    local cap = F and F.capT1
    if type(cap) ~= 'number' then return nil end
    local ids = {}
    for _, f in ipairs(st.factories or {}) do
        if not Gone(f) and f:GetFractionComplete() >= 1 and (Is(categories.LAND, f) or Is(categories.AIR, f)) then
            local fact = A.Fact and A.Fact(f:GetUnitId())
            if ((fact and fact.tech) or 1) <= 1 then table.insert(ids, Id(f)) end
        end
    end
    table.sort(ids)
    local out = {}
    for i = math.max(0, cap) + 1, table.getn(ids) do out[ids[i]] = true end
    return out
end

-- land factories, first tier then second (with enemies at the base: after everything else)
local function MassFactories(st, A, mc, defended, out)
    local landCat = (st.cats and st.cats.landFactory) or mc.land
    -- (E2: without enemies at the base, the tier-1 factories past the cap first, the factory upgrades after the T1s)
    local e2 = (st.L and st.L.eco_e2 and not defended) and true or false
    local beyond = nil
    if e2 then beyond = BeyondCap(st, A) end
    for _, f in ipairs(st.factories or {}) do
        if Free(f) and Is(landCat, f) then
            local fact = A.Fact and A.Fact(f:GetUnitId())
            local tech = (fact and fact.tech) or 1
            if tech <= 2 then
                local t = Work(f)
                if t then
                    local m, en = DrawOn(A, f, t)
                    local rank
                    local label = 'landFactory'
                    if defended then
                        rank = (tech == 1) and kRankMassLandT1Defended or kRankMassLandT2Defended
                    else
                        rank = (tech == 1) and kRankMassLandT1 or kRankMassLandT2
                    end
                    -- (round 13, B: a factory going up is the tech share: it pauses after the other factories)
                    if st.L and (st.L.r13Spend or st.L.ecoLive) and f:IsUnitState('Upgrading') and not (st.eco.plan and st.eco.plan.active) then
                        rank, label = kR13RankUpgrade, 'hqUpgrade'
                    end
                    if e2 then
                        if f:IsUnitState('Upgrading') then
                            rank, label = kE2RankHQ, 'hqUpgrade'
                        elseif beyond and beyond[Id(f)] then
                            rank, label = kE2RankBeyond, 'beyondCap'
                        end
                    end
                    -- ([r17-2a] r17Early: the first T2 land factory going up, none standing yet, pauses after the T1 land
                    -- factories, also while r16Split calls our army below its target: SCMP_013 Advanced began it at 6:31
                    -- and it was still going up at 23:00, paused before the ten T1 factories in every mass stall)
                    if st.L and st.L.r17Early and tech == 1 and (st.landTech or 1) < 2 and f:IsUnitState('Upgrading') then
                        rank = math.max(rank, ((defended and kRankMassLandT1Defended) or kRankMassLandT1) + 2)
                        label = 'hqUpgrade'
                    end
                    Add(out, f, rank, m, en, label, 'work', nil, t, nil)
                end
            end
        end
    end
end

local function MassCandidates(st, A)
    local out = {}
    local mc = ModuleCats()
    local defended = false
    if A.EnemyNear and st.x and st.z then defended = (A.EnemyNear(st, st.x, st.z, kBaseRadius) or 0) > kBaseThreat end
    -- (round 16, P4, r16Split: while our army is under the security target (eco/live.lua), the land factories pause
    -- last, as with enemies at the base: p4r16d-777-A drew 9 to 26% of its mass into units from 12:00 to 17:00 with
    -- 60% wanted, its factories paused first in every mass stall)
    local live = st.L and st.L.r16Split and st.eco.live and st.eco.live.r16
    if live and live.below then defended = true end
    MassEngineers(st, A, BoardPriorities(st), out)
    MassStations(st, A, mc, out)
    MassUpgrades(st, A, out)
    MassFactories(st, A, mc, defended, out)
    return out
end

local function EnergyCandidates(st, A)
    local out = {}
    local mc = ModuleCats()
    local prios = BoardPriorities(st)
    local brain = st.brain
    -- fabricators: their production switch
    if mc.fab and brain then
        for _, u in ipairs(brain:GetListOfUnits(mc.fab, false) or {}) do
            if Free(u) and u.SetScriptBit and ToggleOn(u) ~= true then
                local bp = u:GetBlueprint()
                local d = (bp and bp.Economy and bp.Economy.MaintenanceConsumptionPerSecondEnergy) or 0
                if d > 0 then Add(out, u, kRankEnergyFab, 0, d, 'fabricator', 'static', nil, nil, nil, 'toggle') end
            end
        end
    end
    -- artillery buildings (what they draw charging their guns)
    if mc.artillery and brain then
        for _, u in ipairs(brain:GetListOfUnits(mc.artillery, false) or {}) do
            if Free(u) then
                local d = ArtilleryDraw(u)
                if d > 0 then Add(out, u, kRankEnergyArtillery, 0, d, 'artillery', 'static') end
            end
        end
    end
    -- (round 22, no land way to any enemy: with a full mass store the extractors' upgrades wait first, the air factories last)
    local isle = st.isle and st.isle.air
    if isle and import('/moho64ui/reforged/isle.lua').EnergyBound(st) then
        MassUpgrades(st, A, out)
        for _, c in ipairs(out) do if c.kind == 'upgrade' then c.rank = kRankEnergyUpgrade end end
    end
    -- air factories
    local airCat = (st.cats and st.cats.airFactory) or mc.air
    for _, f in ipairs(st.factories or {}) do
        if Free(f) and Is(airCat, f) then
            local t = Work(f)
            if t then
                local m, en = DrawOn(A, f, t)
                Add(out, f, isle and kRankEnergyMex + 1 or kRankEnergyAir, m, en, 'airFactory', 'work', nil, t, nil)
            end
        end
    end
    -- engineers on non-power jobs (missile defence first; very early even extractors, last)
    for _, e in ipairs(st.engineers or {}) do
        if Free(e) and not Front20(st, e) then
            local t, g = Work(e)
            if t then
                local kind = KindOf(st, t)
                local p, key = JobInfo(e, prios)
                local helper = (g and g:IsUnitState('Upgrading')) and true or false
                local rank, label = nil, 'engineer'
                if kind == 'power' or PowerKey(key) then
                    rank = nil
                elseif kind == 'tmd' then
                    rank, label = kRankEnergyTmd, 'tmd'
                elseif kind == 'mex' and not helper then
                    if (st.tick or 0) < kEnergyMexUntil then rank, label = kRankEnergyMex, 'extractor' end
                else
                    rank = kRankEnergyEngineer + (p and Sub(p) or 1)
                    if helper then label = 'helper' elseif kind == 'storage' then label = 'storage' end
                end
                if rank then
                    local m, en = DrawOn(A, e, t)
                    Add(out, e, rank, m, en, label, 'builder', key, t, g)
                end
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------------------------------------------------------
-- Pausing and releasing

local function Pause(st, S, c, why)
    local u = c.u
    if c.how == 'toggle' then
        local ok = pcall(u.SetScriptBit, u, kToggle, true)
        if not ok then return false end
        -- (the engine's reading is trusted later only if it shows the switch off now)
        c.bitRead = (ToggleOn(u) == true)
    else
        u:SetPaused(true)
    end
    u.EcoPaused = true
    c.why = why
    c.tick = st.tick or 0
    table.insert(S.list, c)
    local w = S.min
    w.paused = w.paused + 1
    if why == 'mass' then w.mass = w.mass + 1 else w.energy = w.energy + 1 end
    w.kinds[c.kind] = (w.kinds[c.kind] or 0) + 1
    return true
end

-- pause the candidates, least important first, until their estimated draw covers the need
local function PauseFor(st, S, why, need, list)
    table.sort(list, ByRankUp)
    local cut = 0
    for _, c in ipairs(list) do
        if cut >= need then break end
        local d = (why == 'mass') and c.mass or c.energy
        if d >= kMinDraw and Pause(st, S, c, why) then cut = cut + d end
    end
    return cut
end

-- switch one of ours back on (a unit ai.lua's Shed also paused stays paused: it is Shed's now)
local function Release(S, r)
    local u = r.u
    if Gone(u) or not u.EcoPaused then return end
    u.EcoPaused = nil
    if u.ReforgedShed then return end
    if r.how == 'toggle' then
        if u.SetScriptBit then pcall(u.SetScriptBit, u, kToggle, false) end
    elseif u:IsPaused() then
        u:SetPaused(false)
    end
    S.min.released = S.min.released + 1
end

-- has a paused unit been given other work (or lost its build)? Then it goes back on at once, so a new job is never
-- held up. State-free checks only: a paused builder may not report itself as building.
local function Moved(r)
    if r.class == 'static' then return false end
    local u, t = r.u, r.target
    if t and (Gone(t) or t:GetFractionComplete() >= 1) then return true end
    local f = u.GetFocusUnit and u:GetFocusUnit()
    if t and f and f ~= u and f ~= t and f ~= r.guard then return true end
    if r.class ~= 'builder' then return false end
    local j = u.EcoJob
    local key = (type(j) == 'table') and j.key or nil
    if key ~= r.key or PowerKey(key) then return true end
    local g = u.GetGuardedUnit and u:GetGuardedUnit()
    if g ~= r.guard then return true end
    if u:IsUnitState('Moving') then return true end
    return false
end

-- drop the dead, units someone else switched back on or took over, and send reassigned builders back to work
local function Tidy(S)
    local keep = {}
    for _, r in ipairs(S.list) do
        local u = r.u
        local stay = true
        if Gone(u) or not u.EcoPaused then
            stay = false
        elseif u.ReforgedShed then
            u.EcoPaused = nil
            stay = false
        elseif r.how == 'pause' and not u:IsPaused() then
            u.EcoPaused = nil
            stay = false
        elseif r.how == 'toggle' and r.bitRead and ToggleOn(u) == false then
            u.EcoPaused = nil
            stay = false
        elseif Moved(r) then
            Release(S, r)
            stay = false
        end
        if stay then table.insert(keep, r) end
    end
    S.list = keep
end

-- back on, the most important first, as far as the economy pays for each (in order: the first that does not fit
-- holds back the rest of its kind of stall)
local function Unpause(st, S, mIn, mAsk, mRatio, eIn, eAsk, eRatio)
    local brain = st.brain
    local mLeft, eLeft
    if mRatio >= kMassAllClear then
        mLeft = kHuge
    elseif S.mass then
        mLeft = mIn - mAsk
    else
        mLeft = (mIn - mAsk) + (brain:GetEconomyStored('MASS') or 0) / kMassDrainSecs
    end
    local eNet = eIn - eAsk
    if eRatio >= kEnergyAllClear then
        eLeft = kHuge
    elseif eRatio >= kEnergyMid then
        local stored = brain:GetEconomyStored('ENERGY') or 0
        local max = stored / math.max(0.001, eRatio)
        eLeft = eNet - kEnergyNetMin + (stored - kEnergyMid * max) / kEnergyDrainSecs
    else
        eLeft = eNet - kEnergyNetMin
    end
    local order = {}
    for _, r in ipairs(S.list) do table.insert(order, r) end
    table.sort(order, ByRankDown)
    local holdE = S.energy
    local holdM = S.mass or S.energy
    local any = false
    for _, r in ipairs(order) do
        if r.why == 'energy' and not holdE then
            -- (a fabricator or an artillery piece draws no mass: a mass shortage does not hold it)
            if r.energy <= eLeft and (r.mass < kMinDraw or r.mass <= mLeft) then
                Release(S, r)
                r.done = true
                any = true
                eLeft = eLeft - r.energy
                mLeft = mLeft - r.mass
            else
                holdE = true
            end
        elseif r.why == 'mass' and not holdM then
            -- (energy is the energy stall's business: a land factory back on is not held for a thin energy net)
            if r.mass <= mLeft then
                Release(S, r)
                r.done = true
                any = true
                mLeft = mLeft - r.mass
                eLeft = eLeft - r.energy
            else
                holdM = true
            end
        end
    end
    if any then
        local keep = {}
        for _, r in ipairs(S.list) do
            if not r.done then table.insert(keep, r) end
        end
        S.list = keep
    end
end

-- one status line a minute, for the minute just ended, when anything was paused in it
local function Minute(st, A, S, tick)
    local m = math.floor(tick / 600)
    if S.minute == m then return end
    local w = S.min
    if S.minute >= 0 and w and (w.paused > 0 or w.held > 0) then
        local parts = {}
        for _, k in ipairs(kKinds) do
            local c = w.kinds[k]
            if c and c > 0 then table.insert(parts, k .. ' ' .. c) end
        end
        Log(st, A, string.format('minute %d: paused %d (mass %d, energy %d) [%s], back on %d, held up to %d, %d now; mass %s %.1f%% +%.1f/-%.1f; energy %s %.0f%% +%.0f/-%.0f',
            S.minute, w.paused, w.mass, w.energy, table.concat(parts, ', '), w.released, w.held, table.getn(S.list),
            S.mass and 'STALL' or 'ok', (st.massRatio or 0) * 100, st.massIn or 0, st.massAsk or 0,
            S.energy and 'STALL' or 'ok', (st.energyRatio or 0) * 100, st.energyIn or 0, st.energyAsk or 0))
    end
    S.minute = m
    S.min = NewMinute()
end

local function Counts(S)
    local mp, ep, hm, he = 0, 0, 0, 0
    for _, r in ipairs(S.list) do
        if r.why == 'mass' then mp = mp + 1 else ep = ep + 1 end
        hm = hm + r.mass
        he = he + r.energy
    end
    S.paused = mp + ep
    S.massPaused, S.energyPaused = mp, ep
    S.heldMass, S.heldEnergy = hm, he
    if S.paused > S.min.held then S.min.held = S.paused end
end

-- ---------------------------------------------------------------------------------------------------------------
-- The step

-- round 13, B (st.L.r13Spend, from the plan's hand-over; archive/ai-plans/round-13-plan.md, B): the units' share. While the
-- mass store is under kR13PauseStore, only as many land factories build as kR13UnitShare of the income pays for at
-- kR13FacDraw a factory (T2 and T3 ones first, counting double; two T1 at least while no T2 stands), and once a T2 land
-- factory stands at most kR13Screen T1 ones (a screen); the others pause ('spend'), the oldest come back first as the
-- room grows, and all at kR13FreeStore or more.
-- Module fields; with the flag off nothing of it runs
kR13Screen = 3
kR13PauseStore = 0.1
kR13FreeStore = 0.25
kR13RankUpgrade = 80        -- (and in a mass stall the extractor upgrades pause after the land factories and helpers)
kR13UnitShare = 0.35        -- the land factories building at once: their draw about this share of the income (with the
kR13NoDefShare = 0.15       -- defence share, kR13NoDefShare, added while P3's r13Def is off) ...
kR13FacDraw = 4             -- ... a T1 factory about this much mass/s (a T2 or T3 one counts double), two at least

local function R13Govern(st, A, S)
    local landCat = st.cats and st.cats.landFactory
    if not landCat then return end
    local hi, t1, t2 = {}, {}, 0
    for _, f in ipairs(st.factories or {}) do
        if not Gone(f) and f:GetFractionComplete() >= 1 and Is(landCat, f) and not f:IsUnitState('Upgrading') then
            local fact = A.Fact and A.Fact(f:GetUnitId())
            local tech = (fact and fact.tech) or 1
            if tech >= 2 then
                t2 = t2 + 1
                table.insert(hi, f)
            else
                table.insert(t1, f)
            end
        end
    end
    local mRatio = st.massRatio or 0
    if mRatio >= kR13FreeStore then
        local keep = {}
        for _, r in ipairs(S.list) do
            if r.why == 'spend' then Release(S, r) else table.insert(keep, r) end
        end
        S.list = keep
        return
    end
    if mRatio >= kR13PauseStore then return end
    -- (the room: the units' share of the income in factory draws, the T2 and T3 ones first, each counting double)
    local share = kR13UnitShare
    if not st.L.r13Def then share = share + kR13NoDefShare end
    local room = math.max(2, math.floor(share * (st.massInAvg or st.massIn or 0) / kR13FacDraw))
    table.sort(hi, function(a, b) return Id(a) < Id(b) end)
    table.sort(t1, function(a, b) return Id(a) < Id(b) end)
    room = room - 2 * table.getn(hi)
    local screen = table.getn(t1)
    if t2 > 0 then screen = kR13Screen end
    local keepT1 = math.max(0, math.min(screen, room))
    if t2 == 0 then keepT1 = math.max(2, keepT1) end
    for i = keepT1 + 1, table.getn(t1) do
        local f = t1[i]
        if Free(f) then
            local t = Work(f)
            if t then
                local m, en = DrawOn(A, f, t)
                Pause(st, S, { u = f, id = Id(f), rank = 0, mass = m, energy = en, kind = 'landFactory', class = 'work',
                    target = t, how = 'pause' }, 'spend')
            end
        end
    end
    -- (those past the room now that it has grown: back on, the oldest first)
    local keep = {}
    for _, r in ipairs(S.list) do
        local back = false
        if r.why == 'spend' then
            for i = 1, keepT1 do
                if t1[i] == r.u then back = true end
            end
        end
        if back then Release(S, r) else table.insert(keep, r) end
    end
    S.list = keep
end

function Step(st, A)
    if type(st) ~= 'table' or type(A) ~= 'table' then return end
    st.eco = st.eco or {}
    local S = st.eco.stall
    if type(S) ~= 'table' or type(S.list) ~= 'table' then
        S = { mass = false, energy = false, paused = 0, massPaused = 0, energyPaused = 0, heldMass = 0, heldEnergy = 0,
            list = {}, minute = -1, min = NewMinute() }
        st.eco.stall = S
    end
    S.min = S.min or NewMinute()
    S.minute = S.minute or -1
    local L = st.L or {}
    if not L.m28eco or L.eco_stall == false or not st.brain then
        -- off: whatever we still hold goes back on
        if S.list[1] then
            for _, r in ipairs(S.list) do Release(S, r) end
            S.list = {}
        end
        S.mass, S.energy = false, false
        Counts(S)
        return
    end
    local tick = st.tick or GetGameTick()
    Minute(st, A, S, tick)
    if S.list[1] then Tidy(S) end

    local mIn, mAsk, mRatio = st.massIn or 0, st.massAsk or 0, st.massRatio or 0
    local eIn, eAsk, eRatio = st.energyIn or 0, st.energyAsk or 0, st.energyRatio or 0
    local eNet = eIn - eAsk

    -- energy: on from 2 minutes when storage is low, or middling with a thin net; over once it has recovered
    -- (round 12, P2: on a mass store going to waste, middling is under kR12EnergyMid)
    local mid = kEnergyMid
    if L.eco_r12board and mRatio >= kR12FloatRatio and not (st.eco.plan and st.eco.plan.active) then mid = kR12EnergyMid end
    local eCond = tick >= kEnergyFromTick and (eRatio < kEnergyLow or (eRatio < mid and eNet < kEnergyNetMin))
    if eCond then
        S.energy = true
    elseif S.energy and (eRatio >= mid or (eRatio > kEnergyOff and eNet >= kEnergyNetMin)) then
        S.energy = false
    end
    -- mass: on when storage is empty and spending runs 20%+ over income; over once storage shows and income covers
    local mCond = mRatio < kMassEmpty and mAsk > mIn * kMassOver
    -- (round 18: what can wait is held by eco/grow.lua's valve, and an upgrade begun is never stopped for mass)
    if L.r18Grow and L.r18Valve ~= false and st.eco.grow then mCond, S.mass = false, false end
    if mCond then
        S.mass = true
    elseif S.mass and (mRatio >= kMassAllClear or (mRatio > kMassClear and mIn >= mAsk * kMassCover)) then
        S.mass = false
    end

    -- pause (the scans run only here, in a stall)
    if S.energy and eCond then
        local want = kEnergyNetWant
        if eRatio < kEnergyLow then want = want + kEnergyRefill * eIn end
        local need = want - eNet
        if need > 0 then PauseFor(st, S, 'energy', need, EnergyCandidates(st, A)) end
    elseif S.mass and mCond and not S.energy then
        local need = kMassCut * (mAsk - mIn)
        if need > 0 then PauseFor(st, S, 'mass', need, MassCandidates(st, A)) end
    end

    -- (round 13, B: the T1 land factories a screen once a T2 land factory stands)
    if L.r13Spend and not (st.eco.plan and st.eco.plan.active) then R13Govern(st, A, S) end
    -- back on
    if S.list[1] then Unpause(st, S, mIn, mAsk, mRatio, eIn, eAsk, eRatio) end
    Counts(S)
end
