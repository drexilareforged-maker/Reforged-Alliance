-- Reforged AI, the economy: the live calculator and the class budgets (round 15 E, P4, 2026-12-04 night; flag
-- st.L.ecoLive, meant with m28eco and the development line's board; archive/ai-plans/round-15-plan.md, E). Ours,
-- written for this project; nothing of it comes from another AI's code. The user: "M28 beats us because it reclaims way
-- more and builds into higher tiers faster ... It makes no sense to shelf [the in-game AI economy calculator]".
--
-- Every 5 s (the ledger), one walk over our units:
--   * what each build under way draws (its builders' rates x its cost over its build time; a factory's tier step at
--     the difference in cost), by class: up (extractor upgrades, tier-2/3 extractors, mass storage), tech (factory tier
--     steps, tier-2/3 factories), def (other structures), units (army), eng (engineers), power, mex (tier-1
--     extractors), fac (tier-1 factories), other; times the engine's share of what is asked that is paid (eff);
--   * the income ahead: what our units produce plus the reclaim rate (P1's st.reclaimRate when it is there, else ours
--     over the last 60 s; st.reclaimAhead logged);
--   * the forecast state for the engine's ReforgedFast.EcoForecast (the calculator's measured rules), 90 s ahead.
-- The budgets (Fable's E): each class with a share (up 0.35, tech 0.15; the units take the rest) accrues it of the
-- income ahead and pays what it draws (no balance builds up while the plan runs); a job of the class starts when its
-- draw, its planned helpers' included, fits the share plus the balance spread over a minute. The extractor share is
-- set by the T2 extractor line: 0.45 while behind it, 0.25 when well ahead. The army fed: while the units draw under
-- 0.25 of the income ahead (unitsShort), no more up / tech begin (but the first T2 land factory) and the upgrades lose
-- their helpers; in a mass stall the upgrades pause after the land factories (stall.lua).
-- "Can this job be paid for now": the forecast with the job shows no energy shortage over 90 s; its finish is foretold
-- as the budgets pay (in a mass stall without the factories' units, which pause first) with the share of its helpers
-- there on average. Each prediction is logged against the actual finish; once the mean is over 10 s off (six or more),
-- the budgets decide alone (energy by the store). Energy ahead: what is asked plus what the extractor class may still
-- begin (6 energy a mass) kept under the income less a fifth, and the forecast's shortage, want power (power.lua: the
-- priority-15 generator job, the best tier our engineers build; T2 land factories make T2 builders first).
-- The calls (upgrades.lua, factories.lua, power.lua, stall.lua read them behind the same flag):
--   Active(st)                          the flag on and the plan handed over
--   MayStart(st, A, cls, dm, de, upId, br, fromId, first)   true, or false and why; the forecast's predicted ticks second
--   Started(st, cls, u, dm, pred, what) a start: its draw counted now, its prediction followed to the finish
--   ShareUp(st), TechWant(st, C)        the extractor share now; the factory tier step wanted next
--   WantTop(st, A, ftech)               the tier of engineer a T2/T3 land factory should make now (T2/T3 builders), or nil
--   Jobs(st, A, zone, out)              help on our factories' tier steps (the board's priority 40)
--   Room(st, cls, dm)                   room in a class's budget without the forecast (mass storage asks it)
-- State: st.eco.live.
-- Lua 5.0 (the game's): table.getn, math.mod; deterministic (sums over our units; lists in id order; no unit keys).

K = {
    ledgerTicks = 50,        -- the ledger every 5 s
    shareUp = 0.35,          -- the classes' shares of the income ahead
    shareUpBehind = 0.45,    --   (the extractor share while our T2 extractors are behind the line ...
    shareUpAhead = 0.25,     --    ... and when this many ahead of it)
    aheadBy = 3,
    shareTech = 0.15,
    -- (v3: the shares by the income ahead; behind the line +0.05, three ahead -0.10 (0.10 at least))
    upLo = { 100, 0.20 }, upHi = { 160, 0.35 }, behindAdd = 0.05, aheadCut = 0.10, aheadMin = 0.10,
    techLo = { 100, 0.10 }, techHi = { 160, 0.15 },
    keepSecs = 60,           -- a class's balance holds at most this many seconds of its share ...
    debtSecs = 30,           -- ... and owes at most this many
    spreadSecs = 60,         -- the balance spread over this many seconds in a start's room
    pileStore = 0.4,         -- the mass store over this: every class may start (mass is piling up)
    maxUpPer = 10,           -- extractor upgrades at once: one per this much income (two at least)
    horizon = 900,           -- the forecast's 90 s
    longHorizon = 3000,      -- a finish past it is looked for to 5 minutes, for the log
    stallTol = 20,           -- energy short in the forecast for more ticks than this: "not now"
    upFrom = 4200,           -- no extractor upgrade before 7:00 or under this income ahead ...
    upIncome = 35,
    techFrom = 3600,         -- ... no factory step before 6:00 or under this
    techIncome = 30,
    firstMax = 2,            -- the first job of a class may draw at most this many times its share
    smallLand = 3,           -- (a small map with r15Small: land factories standing before any up / tech start)
    hqFrom = 4200,           -- the T2 land HQ while the plan still runs: from 7:00 (done by about 9:00) ...
    hqIncome = 40,           -- ... with this much income ahead (and the energy store over half) ...
    hqWait = 300,            -- ... on an idle home land factory, or after 30 s the lowest-id one, its build dropped
    paidStore = 0.05,        -- the mass store under this: a start's finish foretold as paid ahead of the factories' units
    helperShare = 0.4,       -- of a start's planned helpers, the share there on average over the build (for its forecast)
    unitsFloor = 0.35,       -- the units' floor: under this share of the income ahead drawn, no more up / tech begin
    upEPerMass = 6,          -- energy an extractor upgrade asks per mass (T1 to T2: 5,400 for 900)
    energyMargin = 0.2,      -- energy ahead: the asked plus the upgrades' room kept under the income less this share
    errMax = 100,            -- predictions off by more than this on average (ticks) ...
    errMin = 6,              -- ... over this many finished: the budgets alone
    storeGate = 0.5,         -- (budgets alone) an upgrade wants the energy store over this and a net that stays positive
    reclaimWindow = 600,     -- our own reclaim rate over the last 60 s
    soonTicks = 300,         -- energy short within 30 s in the forecast: power is low
    -- the T2 extractor line (tick, count): the share's "behind" and "ahead"
    line = { { 6000, 1 }, { 7200, 5 }, { 9000, 13 }, { 10800, 20 }, { 12000, 26 }, { 15000, 38 }, { 18000, 48 } },
    -- factory tier steps
    t2Land = { 60, 20, 1, 10 },  -- T2 land factories wanted: 1 + (income ahead - 60) / 20, at least 1, at most 10
    t2LandSiegeMax = 12,     -- (P3's st.r15.wantT2Fac as a floor, at most this)
    t3From = 7800,           -- the T3 land HQ: from 13:00 with this much income ahead ...
    t3Income = 110,
    t3By = 9600,             -- ... and from 16:00 whatever the income
    air2From = 7200,         -- a T2 air factory (when we have air factories) from 12:00
    techAtOnce = 2,          -- factory steps under way at once (one before a T2 land factory stands)
    facHelpers = 4,          -- engineers helping a factory's tier step (T2 HQ, T3 HQ; 2 on a support factory)
    facHelpersSupport = 2,
    facHelpRange = 150,      -- (factories this near our start; the jobs are the home zone's)
    prioHelp = 40,           -- (after power, extractors and the reclaim floor; before factories at 50)
    -- the higher-tier engineers a T2/T3 land factory makes first
    t2Eng = 6, t2EngPer = 30, t2EngMax = 12, t3Eng = 3, t2EngPower = 4,
    logTicks = 600,
    -- (the variant ecoLiveEarly: upgrades while the plan runs)
    earlyFrom = 4200, earlyMax = 2, earlyRange = 150, earlyEvery = 150, earlyIncome = 40, earlyStore = 0.7, earlyNet = 50,
}

local kClasses = { 'up', 'tech', 'def', 'units', 'eng', 'power', 'mex', 'fac', 'other' }

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local function Gone(u)
    return (not u) or u.Dead or u:BeenDestroyed()
end

local function Num(u, m)
    local f = u[m]
    if not f then return 0 end
    local ok, v = pcall(f, u)
    if ok and type(v) == 'number' then return v end
    return 0
end

local function Clock(t)
    return string.format('%d:%02d', math.floor(t / 600), math.mod(math.floor(t / 10), 60))
end

local function Is(cat, u)
    return cat and EntityCategoryContains(cat, u) and true or false
end

local function PlanHolds(st)
    local P = st.eco and st.eco.plan
    return (P and P.active) and true or false
end

function Active(st)
    return (st and st.L and st.L.m28eco and st.L.ecoLive and not PlanHolds(st)) and true or false
end

local function NewMinute()
    local m = { started = 0, refBudget = 0, refEnergy = 0, refArmy = 0, refMax = 0, techStarted = 0, mass = {} }
    for i = 1, table.getn(kClasses) do m.mass[kClasses[i]] = 0 end
    return m
end

function State(st)
    st.eco = st.eco or {}
    local L = st.eco.live
    if not L then
        L = { D = {}, E = {}, bal = {}, eff = 1, inc = 0, prod = 0, rec = 0, recOwn = 0, recP1 = false, recHist = {},
              ledgerTick = -9999, lastTick = -9999, logTick = 0, preds = {}, errSum = 0, errN = 0, budgetsAlone = false,
              energyWant = 0, energySoon = false, s = nil, minute = NewMinute(), t2 = 0, t3 = 0, ups = 0, f2 = 0, f3 = 0,
              engTier = { 0, 0, 0 }, engTick = -1, startedHere = {} }
        for i = 1, table.getn(kClasses) do
            local c = kClasses[i]
            L.D[c], L.E[c], L.bal[c] = 0, 0, 0
        end
        st.eco.live = L
    end
    return L
end

-- the class of a build: by what is built (f) and how (u, the builder)
local function ClassOf(u, f)
    local c = categories
    if Is(c.MOBILE, f) then
        if Is(c.ENGINEER, f) then return 'eng' end
        return 'units'
    end
    if Is(c.MASSEXTRACTION, f) then
        if Is(c.TECH1, f) then return 'mex' end
        return 'up'
    end
    if Is(c.MASSSTORAGE, f) then return 'up' end
    if Is(c.FACTORY, f) then
        if Is(c.TECH1, f) and not u:IsUnitState('Upgrading') then return 'fac' end
        return 'tech'
    end
    if Is(c.ENERGYPRODUCTION, f) or Is(c.ENERGYSTORAGE, f) then return 'power' end
    if Is(c.STRUCTURE, f) then return 'def' end
    return 'other'
end

-- the T2 extractor line at a tick: straight lines between its points
local function LineAt(tick)
    local pts = K.line
    local n = table.getn(pts)
    if tick <= pts[1][1] then return pts[1][2] * tick / pts[1][1] end
    for i = 2, n do
        local a, b = pts[i - 1], pts[i]
        if tick <= b[1] then return a[2] + (b[2] - a[2]) * (tick - a[1]) / (b[1] - a[1]) end
    end
    return pts[n][2]
end

-- ---------------------------------------------------------------------------------------------------------------
-- the ledger: one walk over our units

local function ReclaimRate(st, L)
    local v = 0
    local ok, stat = pcall(st.brain.GetArmyStat, st.brain, 'Economy_Reclaimed_Mass', 0.0)
    if ok and type(stat) == 'table' then v = stat.Value or 0 end
    table.insert(L.recHist, { st.tick, v })
    while table.getn(L.recHist) > 1 and st.tick - L.recHist[1][1] > K.reclaimWindow do table.remove(L.recHist, 1) end
    local h0 = L.recHist[1]
    local own = 0
    if h0 and st.tick > h0[1] then own = (v - h0[2]) / ((st.tick - h0[1]) / 10) end
    L.recOwn = own
    local p1 = st.reclaimRate
    if type(p1) == 'number' then
        L.recP1 = true
        return p1
    end
    L.recP1 = false
    return own
end

-- what a builder draws a second on what it builds (mass, energy), and the forecast's job record of it
local function DrawOn(u, f, upgrading)
    local e = f:GetBlueprint().Economy or {}
    local t = e.BuildTime or 0
    if t <= 0 then return 0, 0 end
    local br = Num(u, 'GetBuildRate')
    local m, en = e.BuildCostMass or 0, e.BuildCostEnergy or 0
    if upgrading and e.DifferentialUpgradeCostCalculation then
        local ue = u:GetBlueprint().Economy or {}
        m = math.max(0, m - (ue.BuildCostMass or 0))
        en = math.max(0, en - (ue.BuildCostEnergy or 0))
    end
    return m * br / t, en * br / t
end

local function Ledger(st, A, L)
    local brain = st.brain
    local D, E = {}, {}
    for i = 1, table.getn(kClasses) do D[kClasses[i]], E[kClasses[i]] = 0, 0 end
    local s = { m = brain:GetEconomyStored('MASS'), e = brain:GetEconomyStored('ENERGY'), pm = 0, pmu = 0, pe = 0, up = 0, jobs = {} }
    local rm, re = brain:GetEconomyStoredRatio('MASS'), brain:GetEconomyStoredRatio('ENERGY')
    s.cm = (rm > 0.01) and s.m / rm or (L.cm or 650)
    s.ce = (re > 0.01) and s.e / re or (L.ce or 4000)
    L.cm, L.ce = s.cm, s.ce
    local groups, order = {}, {}
    local t2, t3, ups = 0, 0, 0
    local mexCat, facCat = categories.MASSEXTRACTION * categories.STRUCTURE, categories.FACTORY * categories.STRUCTURE
    local f2, f3 = 0, 0
    local helpUp, helpFac = 0, 0
    local engCat = categories.ENGINEER * categories.MOBILE - categories.COMMAND - categories.SUBCOMMANDER
    local eng, topJobs = { 0, 0, 0 }, {}
    for _, u in (brain:GetListOfUnits(categories.ALLUNITS - categories.WALL, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then
            local bp = u:GetBlueprint()
            local eco = bp.Economy or {}
            local upgrading = u:IsUnitState('Upgrading')
            local paused = u.IsPaused and u:IsPaused()
            local pm = upgrading and (eco.ProductionPerSecondMass or 0) or Num(u, 'GetProductionPerSecondMass')
            local pe = upgrading and (eco.ProductionPerSecondEnergy or 0) or Num(u, 'GetProductionPerSecondEnergy')
            local upk = paused and 0 or (eco.MaintenanceConsumptionPerSecondEnergy or 0)
            if upk > 0 and pm > 0 then s.pmu = s.pmu + pm else s.pm = s.pm + pm end
            s.pe = s.pe + pe
            s.up = s.up + upk
            if Is(mexCat, u) then
                if Is(categories.TECH2, u) then t2 = t2 + 1 elseif Is(categories.TECH3, u) then t3 = t3 + 1 end
                if upgrading then ups = ups + 1 end
            elseif Is(facCat, u) and Is(categories.LAND, u) then
                if Is(categories.TECH2, u) then f2 = f2 + 1 elseif Is(categories.TECH3, u) then f3 = f3 + 1 end
            end
            local job = u.EcoJob
            if Is(engCat, u) then
                local et = Is(categories.TECH3, u) and 3 or (Is(categories.TECH2, u) and 2 or 1)
                eng[et] = eng[et] + 1
                if et >= 2 then
                    local k = (job and type(job.key) == 'string') and string.gsub(job.key, ':.*$', '') or 'none'
                    if job and type(job.key) == 'string' and string.find(job.key, ':help:', 1, true) then k = 'help' end
                    topJobs[k] = (topJobs[k] or 0) + 1
                end
            end
            if job and type(job.key) == 'string' then
                if string.find(job.key, ':help:', 1, true) and string.sub(job.key, 1, 3) == 'up:' then
                    helpUp = helpUp + 1
                elseif string.find(job.key, ':fachelp:', 1, true) then
                    helpFac = helpFac + 1
                end
            end
            local fu = (not paused) and u.GetFocusUnit and u:GetFocusUnit()
            if fu and fu ~= u and not fu.Dead and fu.IsUnitState and fu.GetFractionComplete and fu:GetFractionComplete() < 1 then
                local dm, de = DrawOn(u, fu, upgrading)
                local c = ClassOf(u, fu)
                D[c], E[c] = D[c] + dm, E[c] + de
                local id = fu:GetEntityId()
                local g = groups[id]
                if not g then
                    g = { u = fu, m = 0, e = 0, br = 0, from = upgrading and u or nil,
                          factory = Is(categories.FACTORY, u) and not upgrading, mobile = Is(categories.MOBILE, u) }
                    groups[id] = g
                    table.insert(order, id)
                end
                g.m, g.e, g.br = g.m + dm, g.e + de, g.br + Num(u, 'GetBuildRate')
            end
        end
    end
    table.sort(order, function(a, b) return tostring(a) < tostring(b) end)
    for _, id in ipairs(order) do
        local g = groups[id]
        local e = g.u:GetBlueprint().Economy or {}
        local t = math.max(1, e.BuildTime or 1)
        local job = { m = g.m, e = g.e, dF = g.br / t / 10, left = 1 - g.u:GetFractionComplete(), at = 0,
            ym = e.ProductionPerSecondMass or 0, ye = e.ProductionPerSecondEnergy or 0,
            yu = e.MaintenanceConsumptionPerSecondEnergy or 0, ycm = e.StorageMass or 0, yce = e.StorageEnergy or 0,
            again = g.factory and 20 or 0, low = g.factory and g.u.IsUnitState and Is(categories.MOBILE, g.u) }
        if g.from then
            local f = g.from:GetBlueprint().Economy or {}
            job.ym = job.ym - (f.ProductionPerSecondMass or 0)
            job.ye = job.ye - (f.ProductionPerSecondEnergy or 0)
            job.yu = job.yu - (f.MaintenanceConsumptionPerSecondEnergy or 0)
            job.ycm, job.yce = job.ycm - (f.StorageMass or 0), job.yce - (f.StorageEnergy or 0)
        end
        table.insert(s.jobs, job)
    end
    -- (the reclaim ahead: P1's rate, else ours over the last minute, as income no producer makes)
    local rec = ReclaimRate(st, L)
    L.prod = s.pm + s.pmu
    L.rec = rec
    s.pm = s.pm + rec
    L.inc = L.prod + rec
    -- (the engine's share of what is asked that is paid: what the classes really draw)
    local ask = (brain:GetEconomyRequested('MASS') or 0) * 10
    local okU, use = pcall(brain.GetEconomyUsage, brain, 'MASS')
    if okU and type(use) == 'number' then
        use = use * 10
    else
        use = ask
        if s.m < 1 then use = math.min(ask, st.massIn or 0) end
    end
    local eff = 1
    if ask > 0.5 then eff = math.max(0, math.min(1, use / ask)) end
    -- (the balances: each class's share accrued, what it drew paid, over the time since the last ledger)
    local dt = 0
    if L.ledgerTick > 0 then dt = math.min(10, (st.tick - L.ledgerTick) / 10) end
    -- (while the plan runs nothing of the classes' is begun by the budgets: no balance builds up)
    local acc = Active(st) and dt or 0
    local shares = { up = ShareUp(st, L, t2, ups), tech = ShareTech(st, L) }
    -- (P2's contract with r15Small: while st.r15m.first (a small map before 6:00, then while our land army is under 1.2x
    -- the enemy army seen, to 10:00), the up and tech shares are 0 and accrue nothing: their mass is the army's. P2's
    -- Decide guards in upgrades.lua and factories.lua hold the starts the same)
    local first = st.L and st.L.r15Small and st.r15m and st.r15m.first
    if first then
        shares.up, shares.tech = 0, 0
        L.bal.up, L.bal.tech = 0, 0
    end
    L.first = first and true or false
    for c, sh in pairs(shares) do
        local cap, debt = sh * L.inc * K.keepSecs, sh * L.inc * K.debtSecs
        L.bal[c] = math.max(-debt, math.min(cap, (L.bal[c] or 0) + (sh * L.inc - D[c] * eff) * acc))
    end
    L.shares = shares
    for i = 1, table.getn(kClasses) do
        local c = kClasses[i]
        L.minute.mass[c] = L.minute.mass[c] + D[c] * eff * dt
    end
    L.D, L.E, L.eff, L.s = D, E, eff, s
    L.unitsShort = D.units * eff < ((st.L and st.L.ecoLiveUnits) or K.unitsFloor) * L.inc
    L.t2, L.t3, L.ups, L.f2, L.f3 = t2, t3, ups, f2, f3
    L.helpUp, L.helpFac = helpUp, helpFac
    L.engN = eng
    local tj = {}
    for k, n in pairs(topJobs) do table.insert(tj, k .. ' ' .. n) end
    table.sort(tj)
    L.topJobs = table.concat(tj, ', ')
    L.ledgerTick = st.tick
    L.startedHere = {}
end

-- the extractor share now: higher while our T2 extractors (and those going up) are behind the line, lower well ahead
-- a share by the income ahead: lo = { income, share } and under, hi = { income, share } and over, straight between
local function ByIncome(inc, lo, hi)
    if inc <= lo[1] then return lo[2] end
    if inc >= hi[1] then return hi[2] end
    return lo[2] + (hi[2] - lo[2]) * (inc - lo[1]) / (hi[1] - lo[1])
end

function ShareUp(st, L, t2, ups)
    L = L or (st.eco and st.eco.live)
    local base = (st.L and st.L.ecoLiveUp) or K.shareUp
    if not L then return base end
    -- (v3: by the income ahead, 0.20 at 100 and under to 0.35 at 160: panel p4e2 (0.35 / 0.45 behind on +85 to +130)
    -- lost earlier than r14base in its first 4 games, the army at 15:00 a half to two thirds of r14base's)
    if not (st.L and st.L.ecoLiveUp) then base = ByIncome(L.inc or 0, K.upLo, K.upHi) end
    t2 = t2 or L.t2 or 0
    ups = ups or L.ups or 0
    local have = t2 + (L.t3 or 0) + ups
    local line = LineAt(st.tick or 0)
    if have < line then return base + K.behindAdd end
    if have >= line + K.aheadBy then return math.max(K.aheadMin, base - K.aheadCut) end
    return base
end

function ShareTech(st, L)
    if st.L and st.L.ecoLiveTech then return st.L.ecoLiveTech end
    return ByIncome((L and L.inc) or 0, K.techLo, K.techHi)
end

-- ---------------------------------------------------------------------------------------------------------------
-- the forecast: "can this job be paid for now"

local function FastForecast()
    local F = rawget(_G, 'ReforgedFast')
    return F and F.EcoForecast
end

-- a build to begin now: what it asks and adds (the blueprint's numbers; a tier step from `fromId`)
local function JobOf(upId, br, fromId)
    local bp = __blueprints[upId]
    local e = (bp and bp.Economy) or {}
    local t = math.max(1, e.BuildTime or 1)
    local m, en = e.BuildCostMass or 0, e.BuildCostEnergy or 0
    local from = fromId and __blueprints[fromId]
    local fe = (from and from.Economy) or {}
    if from and e.DifferentialUpgradeCostCalculation then
        m = math.max(0, m - (fe.BuildCostMass or 0))
        en = math.max(0, en - (fe.BuildCostEnergy or 0))
    end
    local job = { m = m * br / t, e = en * br / t, dF = br / t / 10, left = 1, at = 0,
        ym = e.ProductionPerSecondMass or 0, ye = e.ProductionPerSecondEnergy or 0,
        yu = e.MaintenanceConsumptionPerSecondEnergy or 0, ycm = e.StorageMass or 0, yce = e.StorageEnergy or 0, again = 0 }
    if from then
        job.ym = job.ym - (fe.ProductionPerSecondMass or 0)
        job.ye = job.ye - (fe.ProductionPerSecondEnergy or 0)
        job.yu = job.yu - (fe.MaintenanceConsumptionPerSecondEnergy or 0)
    end
    return job
end

-- the forecast state with the jobs begun since the ledger and one more
-- (paid: the jobs our stall manager pauses first in a mass stall, the factories' units, left out: a start of the
-- budgets is paid ahead of them, so its finish is foretold without them)
local function With(L, extra, paid)
    local s = L.s
    local w = { m = s.m, e = s.e, cm = s.cm, ce = s.ce, pm = s.pm, pmu = s.pmu, pe = s.pe, up = s.up, jobs = {} }
    for _, j in ipairs(s.jobs) do
        if not (paid and j.low) then table.insert(w.jobs, j) end
    end
    for _, j in ipairs(L.startedHere) do table.insert(w.jobs, j) end
    if extra then table.insert(w.jobs, extra) end
    return w
end

-- may a job of class cls drawing dm mass and de energy a second begin now? true, or false and why; then the forecast's
-- ticks to its finish (nil without a forecast)
function MayStart(st, A, cls, dm, de, upId, br, fromId, first)
    local L = State(st)
    if not L.s then return false, 'no ledger yet' end
    local sh = L.shares and L.shares[cls] or 0
    local room = sh * L.inc + (L.bal[cls] or 0) / K.spreadSecs
    local pile = (st.massRatio or 0) >= K.pileStore
    -- (not too early: after an early hand-over (the plan off course at 2:36, seed 3 start 1) one upgrade took all of an
    -- income of 5 to 9 for four minutes, and the game was lost at 13:41 (r14base 29:14))
    local from, least = K.upFrom, K.upIncome
    if cls == 'tech' then from, least = K.techFrom, K.techIncome end
    if (st.tick or 0) < from or (L.inc or 0) < least then
        L.minute.refEarly = (L.minute.refEarly or 0) + 1
        return false, 'early'
    end
    -- (a small map with r15Small: P2's clock and army floor first (ai.lua R15M, st.r15m): three land factories standing,
    -- none still wanted on its clock, and our land army not short of 1.2 times the enemy army seen. The scoreboard dev2,
    -- SCMP_016 seed 4242 against Rush: with no calculator's plan there extractors went up from 3:00 to 7:00 on 31 a second
    -- (30 to 73% of the mass), one land factory to 8:00, army 232 to 795 at 4 to 7 min, lost at 12:56)
    local sm = st.L.r15Small and st.r15m
    if sm and sm.small and ((sm.landDone or 0) < K.smallLand or (sm.facWant or 0) > (sm.landDone or 0) or sm.behind) then
        L.minute.refSmall = (L.minute.refSmall or 0) + 1
        return false, 'small map'
    end
    if not pile and (L.D[cls] or 0) > 0 and (L.D[cls] or 0) + dm > room then
        L.minute.refBudget = L.minute.refBudget + 1
        return false, 'budget'
    end
    -- (the first of a class may exceed its share, but not by more than firstMax times)
    if not pile and (L.D[cls] or 0) <= 0 and dm > K.firstMax * math.max(room, sh * L.inc) then
        L.minute.refBudget = L.minute.refBudget + 1
        return false, 'budget'
    end
    -- (the army fed: while the units draw under their floor of the income, no more of this class begins; one of it
    -- may run, and the first T2 land factory always may)
    if not pile and not first and (L.D[cls] or 0) > 0 and L.unitsShort then
        L.minute.refArmy = L.minute.refArmy + 1
        return false, 'army'
    end
    -- (the energy store over half for any start, the forecast's word or not: p4e2-3-A began 4 upgrades at 8:04 on a
    -- 35% store that the forecast passed, and the energy stood at 0 to 40% for the next nine minutes)
    if (st.energyRatio or 0) < K.storeGate then
        L.minute.refEnergy = L.minute.refEnergy + 1
        L.energyWant = math.max(L.energyWant or 0, de)
        return false, 'energy'
    end
    local Fc = FastForecast()
    local job = upId and JobOf(upId, br or 10, fromId)
    if Fc and job and not L.budgetsAlone then
        local w = With(L, job)
        local f = Fc(w, K.horizon)
        local n = table.getn(w.jobs)
        local pred = f.finish and f.finish[n] or -1
        if (f.stallE or 0) > K.stallTol then
            L.minute.refEnergy = L.minute.refEnergy + 1
            L.energyWant = math.max(L.energyWant or 0, de + (job.yu or 0))
            return false, 'energy'
        end
        -- (the finish foretold as the budgets pay: in a mass stall without the factories' units)
        if (st.massRatio or 0) < K.paidStore then
            w = With(L, job, true)
            n = table.getn(w.jobs)
            f = Fc(w, K.horizon)
            pred = f.finish and f.finish[n] or -1
        end
        if pred < 0 then
            local g = Fc(w, K.longHorizon)
            pred = g.finish and g.finish[n] or -1
        end
        return true, pred, job
    end
    -- (budgets alone, or no forecast: the energy store over half and a net that stays positive)
    local net = (st.energyIn or 0) - math.max(st.energyAsk or 0, st.energyAskAvg or 0)
    if (st.energyRatio or 0) < K.storeGate or net - de <= 0 then
        L.minute.refEnergy = L.minute.refEnergy + 1
        L.energyWant = math.max(L.energyWant or 0, de)
        return false, 'energy'
    end
    local pred = nil
    if Fc and job then
        local w = With(L, job, (st.massRatio or 0) < K.paidStore)
        local f = Fc(w, K.longHorizon)
        pred = f.finish and f.finish[table.getn(w.jobs)] or -1
    end
    return true, pred, job
end

-- room in a class's budget for a draw of dm (no forecast): the share plus the balance, the army fed; or the store piling
function Room(st, cls, dm)
    local L = st.eco and st.eco.live
    if not (L and L.s and Active(st)) then return false end
    if (st.massRatio or 0) >= K.pileStore then return true end
    if L.unitsShort then return false end
    local sh = L.shares and L.shares[cls] or 0
    return (L.D[cls] or 0) + dm <= sh * L.inc + (L.bal[cls] or 0) / K.spreadSecs
end

-- a start: its draw counted at once (the next start sees it), its prediction followed
function Started(st, cls, u, dm, pred, what, job)
    local L = State(st)
    L.D[cls] = (L.D[cls] or 0) + dm
    if job then table.insert(L.startedHere, job) end
    if cls == 'up' then L.minute.started = L.minute.started + 1 else L.minute.techStarted = L.minute.techStarted + 1 end
    if u and not Gone(u) then
        local x, z = A_PosOf(u)
        local f = GetUnitBlueprintByName(u:GetUnitId())
        local tech = 1
        for _, c in (f and f.Categories or {}) do
            if c == 'TECH2' then tech = 2 elseif c == 'TECH3' then tech = 3 end
        end
        table.insert(L.preds, { u = u, x = x, z = z, tech = tech, cls = cls, start = st.tick,
            pred = (pred and pred >= 0) and (st.tick + pred) or nil, what = what or '' })
    end
end

function A_PosOf(u)
    local p = u:GetPosition()
    return p[1], p[3]
end

-- the predictions whose upgrade is over: finished (something of a higher tier of the class stands there), lost or
-- cancelled (dropped); each finished one logged against its prediction
local function Follow(st, A, L)
    local keep = {}
    for _, p in ipairs(L.preds) do
        local u = p.u
        local over, done = false, false
        if Gone(u) then
            over = true
            local cat = (p.cls == 'up') and (categories.MASSEXTRACTION * categories.STRUCTURE) or (categories.FACTORY * categories.STRUCTURE)
            for _, v in (st.brain:GetUnitsAroundPoint(cat, A.Ground(p.x, p.z), 2, 'Ally') or {}) do
                if not Gone(v) and v:GetFractionComplete() >= 1 and (A.Fact(v:GetUnitId()).tech or 1) > p.tech then done = true end
            end
        elseif not u:IsUnitState('Upgrading') and st.tick - p.start > 50 then
            over = true
        end
        if not over then
            table.insert(keep, p)
        elseif done then
            local took = st.tick - p.start
            local text
            if p.pred then
                local off = st.tick - p.pred
                L.errSum, L.errN = L.errSum + math.abs(off), L.errN + 1
                text = string.format('%s %s begun %s, predicted %s (%.0f s), finished %s (%.0f s), off %+.0f s; mean off %.1f s over %d',
                    p.cls, p.what, Clock(p.start), Clock(p.pred), (p.pred - p.start) / 10, Clock(st.tick), took / 10, off / 10,
                    L.errSum / L.errN / 10, L.errN)
            else
                text = string.format('%s %s begun %s, no prediction, finished %s (%.0f s)', p.cls, p.what, Clock(p.start),
                    Clock(st.tick), took / 10)
            end
            A.Log(st, 'live', 'PRED ' .. text)
            if not L.budgetsAlone and L.errN >= K.errMin and L.errSum / L.errN > K.errMax then
                L.budgetsAlone = true
                A.Log(st, 'live', string.format('%s: the predictions are %.1f s off on average over %d: the budgets decide alone from here',
                    Clock(st.tick), L.errSum / L.errN / 10, L.errN))
            end
        end
    end
    L.preds = keep
end

-- energy ahead: what the forecast with everything under way says (power.lua reads energyWant and energySoon)
local function EnergyAhead(st, L)
    L.energyWant, L.energySoon = 0, false
    -- (ahead of the upgrades: what the extractor class may still begin within its share, at the energy an upgrade asks
    -- for each mass (6 for T1 to T2), on top of what is asked now, against the income less a tenth)
    local room = math.max(0, (L.shares and L.shares.up or 0) * (L.inc or 0) - (L.D.up or 0) * (L.eff or 1))
    local need = math.max(st.energyAsk or 0, st.energyAskAvg or 0) + room * K.upEPerMass - (st.energyIn or 0) * (1 - K.energyMargin)
    if need > 0 then L.energyWant = need end
    local Fc = FastForecast()
    if Fc and not L.budgetsAlone and L.s then
        local f = Fc(With(L, nil), K.horizon)
        L.fStallE, L.fFirstE = f.stallE or 0, f.firstE or -1
        if (f.stallE or 0) > K.stallTol then
            local ask = L.s.up
            for _, j in ipairs(L.s.jobs) do ask = ask + (j.e or 0) end
            L.energyWant = math.max(L.energyWant, 1, ask - L.s.pe)
            L.energySoon = (f.firstE or -1) >= 0 and f.firstE <= K.soonTicks
        end
    else
        local net = (st.energyIn or 0) - (st.energyAsk or 0)
        if (st.energyRatio or 0) < 0.3 and net < 0 then
            L.energyWant = math.max(L.energyWant, -net)
            L.energySoon = (st.energyRatio or 0) < 0.1
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the factories' tier steps and their builders

-- the step wanted next, from the census of eco/factories.lua (C): 'land2', 'land3', 'support', 'air2' or nil
function TechWant(st, C)
    local L = State(st)
    local tick = st.tick or 0
    local hq = C.landTier[2] + C.landTier[3]
    local nUp = table.getn(C.upgrading)
    local landUp = 0
    for i = 1, nUp do
        if not C.upgrading[i].air then landUp = landUp + 1 end
    end
    if hq == 0 then
        if landUp > 0 then return nil end
        return 'land2'
    end
    if nUp >= K.techAtOnce then return nil end
    -- (the T3 land HQ, before more support factories once its time has come)
    local t3up = false
    for i = 1, nUp do
        local r = C.upgrading[i]
        if not r.air and r.tech == 2 then t3up = true end
    end
    if C.landTier[3] == 0 and not t3up and C.landTier[2] > 0
        and (tick >= K.t3By or (tick >= K.t3From and (L.inc or 0) >= K.t3Income)) then
        return 'land3'
    end
    local p = K.t2Land
    local want = math.max(p[3], math.min(p[4], 1 + math.floor(((L.inc or 0) - p[1]) / p[2])))
    -- (round 15 S, P3's signal: the T2 land factories the duel group needs, eco/siege.lua's st.r15.wantT2Fac, a floor;
    -- each step still begins only when the tech budget and the forecast say it can be paid for)
    local r15 = st.r15
    if type(r15) == 'table' and type(r15.wantT2Fac) == 'number' then
        want = math.max(want, math.min(K.t2LandSiegeMax, r15.wantT2Fac))
        L.siegeT2 = r15.wantT2Fac
    end
    if C.landTier[2] + C.landTier[3] + landUp < want then return 'support' end
    if C.air > 0 and C.airTier[2] + C.airTier[3] == 0 and tick >= K.air2From then
        local airUp = false
        for i = 1, nUp do
            if C.upgrading[i].air then airUp = true end
        end
        if not airUp then return 'air2' end
    end
    return nil
end

-- the tier of engineer a T2/T3 land factory should make now: T2 builders to t2Eng (+1 per t2EngPer of income past 100,
-- t2EngMax at most), T3 builders to t3Eng from a T3 factory; nil: none
function WantTop(st, A, ftech)
    if not Active(st) or ftech < 2 then return nil end
    local L = State(st)
    if L.engTick ~= st.tick then
        L.engTick = st.tick
        local n = { 0, 0, 0 }
        for _, e in (st.engineers or {}) do
            if not A.Gone(e) then
                local t = A.Fact(e:GetUnitId()).tech or 1
                if t >= 1 and t <= 3 then n[t] = n[t] + 1 end
            end
        end
        L.engTier = n
    end
    local n = L.engTier
    if ftech >= 3 and n[3] < K.t3Eng then return 3 end
    local want = math.min(K.t2EngMax, K.t2Eng + math.max(0, math.floor(((L.inc or 0) - 100) / K.t2EngPer)))
    -- (more while energy is wanted: new T2 builders come free to the board, whose power job (15) takes them first)
    if (L.energyWant or 0) > 0 then want = want + K.t2EngPower end
    if n[2] + n[3] < want then return 2 end
    return nil
end

-- help on the factories' tier steps in the zone (the T2 / T3 HQ 4 engineers, a support factory 2)
local function FacHelpJob(zone, f, n, x, z)
    return {
        key = 'live:' .. tostring(zone.id) .. ':fachelp:' .. tostring(f:GetEntityId()),
        priority = K.prioHelp, zone = zone, bp = 5 * n, minTech = 1, x = x, z = z, maxEngineers = n,
        Start = function(st, A, eng)
            if A.Gone(eng) or A.Gone(f) or not f:IsUnitState('Upgrading') then return false end
            IssueClearCommands({ eng })
            IssueGuard({ eng }, f)
            eng.ReforgedJob = { kind = 'help', tick = st.tick, target = f }
            return true
        end,
        Done = function(st, A, eng)
            if A.Gone(f) then return true end
            return not f:IsUnitState('Upgrading')
        end,
    }
end

function Jobs(st, A, zone, out)
    if not Active(st) or not zone or zone.id == nil then return end
    local er = st.energyRatio or 0
    if er < 0.2 then return end
    if not zone.home then return end
    for _, f in (st.factories or {}) do
        if not A.Gone(f) and f:GetFractionComplete() >= 1 and f:IsUnitState('Upgrading') and not f:IsPaused() then
            local x, z = A.PosOf(f)
            if A.Dist(x, z, st.x or 0, st.z or 0) <= K.facHelpRange then
                local fu = f:GetFocusUnit()
                local n = K.facHelpers
                if fu and not fu.Dead and Is(categories.SUPPORTFACTORY, fu) then n = K.facHelpersSupport end
                table.insert(out, FacHelpJob(zone, f, n, x, z))
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the step: the ledger every 5 s, the predictions followed, the energy ahead, a line a minute

local function Status(st, A, L)
    if st.tick - L.logTick < K.logTicks then return end
    L.logTick = st.tick
    local M = L.minute
    local parts, total = {}, 0
    for i = 1, table.getn(kClasses) do total = total + M.mass[kClasses[i]] end
    for i = 1, table.getn(kClasses) do
        local c = kClasses[i]
        table.insert(parts, string.format('%s %.0f (%d%%)', c, M.mass[c], math.floor(100 * M.mass[c] / math.max(1, total) + 0.5)))
    end
    local recAhead = st.reclaimAhead
    local sh = L.shares or {}
    A.Log(st, 'live', string.format('%s %s: income ahead %.1f (production %.1f, reclaim %.1f %s, ours %.1f, ahead %s); store mass %d%% energy %d%%, paid share %.2f; '
        .. 'drawn this minute %.0f: %s; now up %.1f tech %.1f units %.1f; shares up %.2f tech %.2f, balances up %.0f tech %.0f; '
        .. 'T2 extractors %d T3 %d going up %d (line %.1f, helpers %d), T2/T3 land factories %d/%d (helpers %d, siege wants %s); started up %d tech %d, refused budget %d energy %d army %d early %d small %d%s; '
        .. 'energy want %.0f%s (forecast short %s ticks); engineers T1 %d T2 %d T3 %d (T2/T3 on: %s); predictions %d, off %.1f s%s',
        Active(st) and 'on' or 'measuring', Clock(st.tick), L.inc, L.prod, L.rec, L.recP1 and "(P1's)" or '(ours)', L.recOwn,
        type(recAhead) == 'number' and string.format('%.0f', recAhead) or '-',
        math.floor(100 * (st.massRatio or 0)), math.floor(100 * (st.energyRatio or 0)), L.eff, total, table.concat(parts, ', '),
        (L.D.up or 0) * L.eff, (L.D.tech or 0) * L.eff, (L.D.units or 0) * L.eff, sh.up or 0, sh.tech or 0, L.bal.up or 0,
        L.bal.tech or 0, L.t2, L.t3, L.ups, LineAt(st.tick), L.helpUp or 0, L.f2, L.f3, L.helpFac or 0, tostring(L.siegeT2 or '-'), M.started, M.techStarted, M.refBudget, M.refEnergy, M.refArmy, M.refEarly or 0, M.refSmall or 0, L.unitsShort and ' (units short now)' or '',
        L.energyWant or 0, L.energySoon and ' soon' or '', tostring(L.fStallE or '-'), (L.engN or {})[1] or 0, (L.engN or {})[2] or 0,
        (L.engN or {})[3] or 0, L.topJobs or '-', L.errN,
        L.errN > 0 and L.errSum / L.errN / 10 or 0, L.budgetsAlone and ', budgets alone' or ''))
    L.minute = NewMinute()
end

-- (st.L.ecoLiveEarly, a variant: while the calculator's plan still runs, from earlyFrom, up to earlyMax extractor
-- upgrades at once on our nearest safe T1 extractors within earlyRange of home, one start every earlyEvery ticks, while
-- the income ahead is earlyIncome or more and energy is plentiful (the store over earlyStore, the net over earlyNet with
-- the upgrade's draw, no shortage in the forecast with it))
local function Early(st, A, L)
    if not (st.L.ecoLiveEarly and PlanHolds(st) and L.s) or st.tick < K.earlyFrom then return end
    if st.tick - (L.earlyTick or -9999) < K.earlyEvery or (L.inc or 0) < K.earlyIncome then return end
    if (L.ups or 0) + table.getn(L.startedHere) >= K.earlyMax or (st.energyRatio or 0) < K.earlyStore then return end
    local best, bestD
    for _, m in ipairs(st.mexes or {}) do
        if not Gone(m) and m:GetFractionComplete() >= 1 and not m:IsUnitState('Upgrading') and not m:IsPaused() then
            local f = A.Fact(m:GetUnitId())
            if (f.tech or 1) == 1 and f.up and m:CanBuild(f.up) then
                local x, z = A.PosOf(m)
                local d = A.Dist(x, z, st.x or 0, st.z or 0)
                if d <= K.earlyRange and (not bestD or d < bestD) and (A.EnemyNear(st, x, z, 50) or 0) <= 0 then best, bestD = m, d end
            end
        end
    end
    if not best then return end
    local uid = best:GetUnitId()
    local up = A.Fact(uid).up
    local bp, ubp = __blueprints[uid], __blueprints[up]
    local br = (bp and bp.Economy and bp.Economy.BuildRate) or 10
    local e = (ubp and ubp.Economy) or {}
    local t = math.max(1, e.BuildTime or 1)
    local dm, de = (e.BuildCostMass or 0) * br / t, (e.BuildCostEnergy or 0) * br / t
    local net = (st.energyIn or 0) - math.max(st.energyAsk or 0, st.energyAskAvg or 0)
    if net - de < K.earlyNet then return end
    local job = JobOf(up, br, uid)
    local pred = nil
    local Fc = FastForecast()
    if Fc then
        local w = With(L, job)
        local f = Fc(w, K.horizon)
        if (f.stallE or 0) > K.stallTol then return end
        pred = f.finish and f.finish[table.getn(w.jobs)] or -1
    end
    IssueUpgrade({ best }, up)
    L.earlyTick = st.tick
    L.earlyN = (L.earlyN or 0) + 1
    Started(st, 'up', best, dm, pred, uid .. '>' .. up .. ' early', job)
end

-- the T2 land HQ by about 9:00 while the calculator's plan still runs (it hands over at 10:00 on Seton's Clutch; P3:
-- the UEF seat's raid at 12:00 wants tier-2 land by 9:00): once, from hqFrom, with hqIncome ahead and the energy store
-- over half, no T2 land factory standing or going up, a home T1 land factory goes up: an idle one, or after hqWait the
-- lowest-id one (its build dropped). Its draw and prediction are followed as a tech start's
local function EarlyHQ(st, A, L)
    -- (only while P3's siege module runs (st.r15, r15Siege / r15Spot): p4v4-777-A without it, the HQ begun at 7:31 cost
    -- the plan a factory, army 3,575 at 10:00 to 4,353, defeat 28:39 to v3's 32:01)
    if not st.r15 then return end
    if L.hqDone or not PlanHolds(st) or not L.s or st.tick < K.hqFrom then return end
    if (L.inc or 0) < K.hqIncome or (st.energyRatio or 0) < K.storeGate then return end
    local best, bestIdle, bestId
    for _, f in ipairs(st.factories or {}) do
        if not Gone(f) and f:GetFractionComplete() >= 1 and Is(categories.LAND, f) and not Is(categories.AIR, f)
            and not Is(categories.NAVAL, f) then
            local fact = A.Fact(f:GetUnitId())
            if (fact.tech or 1) >= 2 or f:IsUnitState('Upgrading') then
                L.hqDone = st.tick
                return
            end
            local x, z = A.PosOf(f)
            if fact.up and f:CanBuild(fact.up) and not f:IsPaused() and A.Dist(x, z, st.x or 0, st.z or 0) <= K.facHelpRange then
                local idle = f:IsIdleState() and 1 or 0
                local id = tonumber(f:GetEntityId()) or 0
                if not best or idle > bestIdle or (idle == bestIdle and id < bestId) then best, bestIdle, bestId = f, idle, id end
            end
        end
    end
    if not best then return end
    if bestIdle == 0 then
        if st.tick < K.hqFrom + K.hqWait then return end
        IssueClearCommands({ best })
    end
    local uid = best:GetUnitId()
    local up = A.Fact(uid).up
    local bp, ubp = __blueprints[uid], __blueprints[up]
    local br = (bp and bp.Economy and bp.Economy.BuildRate) or 20
    local job = JobOf(up, br, uid)
    local pred = nil
    local Fc = FastForecast()
    if Fc then
        local w = With(L, job)
        local f = Fc(w, K.longHorizon)
        pred = f.finish and f.finish[table.getn(w.jobs)] or -1
    end
    IssueUpgrade({ best }, up)
    best.EcoUpgradeIssued = st.tick
    L.hqDone = st.tick
    Started(st, 'tech', best, job.m or 0, pred, uid .. '>' .. up .. ' during the plan', job)
    A.Log(st, 'live', string.format('%s: the T2 land HQ begun during the plan (%s to %s, factory %s, income ahead %.0f)',
        Clock(st.tick), uid, up, tostring(best:GetEntityId()), L.inc or 0))
end

function Step(st, A)
    if not st or not A or not st.brain or not st.L or not st.L.ecoLive then return end
    local L = State(st)
    if st.tick - L.ledgerTick >= K.ledgerTicks then
        Ledger(st, A, L)
        EnergyAhead(st, L)
    end
    if st.L.ecoLiveEarly then Early(st, A, L) end
    if st.L.ecoLiveHQ ~= false then EarlyHQ(st, A, L) end
    if L.preds[1] then Follow(st, A, L) end
    Status(st, A, L)
end
