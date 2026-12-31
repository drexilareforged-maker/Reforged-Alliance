-- Reforged AI, the economy: the live calculator and the class budgets (round 15 E, P4, 2026-12-04 night; flag
-- st.L.ecoLive, meant with m28eco and the development line's board; archive/ai-plans/round-15-plan.md, E). Ours,
-- written for this project; nothing of it comes from another AI's code. The reason given: M28 wins by reclaiming far
-- more and moving up tiers faster, so the in-game economy calculator stays in use rather than shelved.
--
-- Every 5 s (the ledger), one walk over our units:
--   * what each build under way draws (its builders' rates x its cost over its build time; a factory's tier step at
--     the difference in cost), by class: up (extractor upgrades, tier-2/3 extractors, mass storage), tech (factory tier
--     steps, tier-2/3 factories), def (other structures), units (army), eng (engineers), power, mex (tier-1
--     extractors), fac (tier-1 factories), other; times the engine's share of what is asked that is paid (eff);
--   * the income ahead: what our units produce plus the reclaim rate (P1's st.reclaimRate when it is there, else ours
--     over the last 60 s; st.reclaimAhead logged);
--   * the forecast state for the engine's ReforgedFast.EcoForecast (the calculator's measured rules), 90 s ahead.
-- The budgets (plan item E): each class with a share (up 0.35, tech 0.15; the units take the rest) accrues it of the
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
    energyMarginHold = 0.3,  -- (with ecoHold: 0.3)
    errMax = 100,            -- predictions off by more than this on average (ticks) ...
    errMin = 6,              -- ... over this many finished: the budgets alone
    storeGate = 0.5,         -- (budgets alone) an upgrade wants the energy store over this and a net that stays positive
    reclaimWindow = 600,     -- our own reclaim rate over the last 60 s
    soonTicks = 300,         -- energy short within 30 s in the forecast: power is low
    -- the T2 extractor line (tick, count): the share's "behind" and "ahead"
    line = { { 6000, 1 }, { 7200, 5 }, { 9000, 13 }, { 10800, 20 }, { 12000, 26 }, { 15000, 38 }, { 18000, 48 } },
    -- factory tier steps
    t2Land = { 60, 20, 1, 10 },  -- T2 land factories wanted: 1 + (income ahead - 60) / 20, at least 1, at most 10
    t2LandSiegeMax = 12,     -- (P3's st.r15.wantT2Fac as a floor, at most this ...
    siegeEnergy = 0.3,       --  ... with the energy store over this, no shortage foretold, the army fed ...
    siegeLandMin = 3,        --  ... and this many land factories standing)
    hqLandMin = 2,           -- the T2 land HQ with this many land factories standing at least
    keepT1 = 2,              -- support steps leave this many T1 land factories at least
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
    if upgrading and (e.ReforgedUpgradeDifference or e.DifferentialUpgradeCostCalculation) then  -- [r17-tick] (the Reforged factories' field first)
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
    local topPaused, topIdle = 0, 0
    local topWhy = {}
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
                    if u:IsPaused() then topPaused = topPaused + 1 elseif u:IsIdleState() then topIdle = topIdle + 1 end
                    -- (a T2/T3 builder with no board job: why, for the log, the first few)
                    if not (job and type(job.key) == 'string') and table.getn(topWhy) < 4 then
                        local ux, uz = A.PosOf(u)
                        local rj = u.ReforgedJob
                        table.insert(topWhy, string.format('%s%s%s %s %.0f out', u:IsIdleState() and 'idle' or 'busy',
                            (u.EcoRunUntil and u.EcoRunUntil > st.tick) and ' running' or '', u.EcoScript and ' script' or '',
                            (rj and rj.kind) or '-', A.Dist(ux, uz, st.x or 0, st.z or 0)))
                    end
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
    -- (round 16 split, r16Split: the units and defence together against the security rule's share)
    if st.L.r16Split and L.r16 then
        L.unitsShort = (D.units + D.def) * eff < L.r16.floor * L.inc
    else
        L.unitsShort = D.units * eff < ((st.L and st.L.ecoLiveUnits) or K.unitsFloor) * L.inc
    end
    L.t2, L.t3, L.ups, L.f2, L.f3 = t2, t3, ups, f2, f3
    L.helpUp, L.helpFac = helpUp, helpFac
    L.engN = eng
    -- (the board's power jobs of the last cycle by the tier they want, and their build power short)
    local pj = { 0, 0, 0 }
    local B = st.eco.board
    for _, j in ipairs((B and B.jobs) or {}) do
        if type(j.key) == 'string' and string.sub(j.key, 1, 6) == 'power:' then
            local t = math.max(1, math.min(3, j.minTech or 1))
            pj[t] = pj[t] + 1
        end
    end
    L.topDiag = string.format('T2/T3 paused %d idle %d (no job: %s); power jobs T1 %d T2 %d T3 %d', topPaused, topIdle,
        table.concat(topWhy, ', '), pj[1], pj[2], pj[3])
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
    -- (round 16 split: the security rule's)
    if st.L.r16Split and L.r16 then return L.r16.up end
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
    if st.L.r16Split and L and L.r16 then return L.r16.tech end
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
    if from and (e.ReforgedUpgradeDifference or e.DifferentialUpgradeCostCalculation) then  -- [r17-tick] (the Reforged factories' field first)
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
    -- ([r17-2a] r17Early: from K.r17EarlyBy the income floor holds no more, the clock still does: on a poor map the
    -- income never reaches it on tier-1 extractors, SCMP_013 Advanced stood at T1 to 30:00 on 13-22 a second with 10
    -- factories, "live tech: land2 early" x27 a minute, and the budgets, the army floor and the energy gates still hold)
    if (st.tick or 0) < from or ((L.inc or 0) < least and not (st.L and st.L.r17Early and (st.tick or 0) >= K.r17EarlyBy)) then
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
    local margin = K.energyMargin
    if st.L.ecoHold then margin = K.energyMarginHold end
    local need = math.max(st.energyAsk or 0, st.energyAskAvg or 0) + room * K.upEPerMass - (st.energyIn or 0) * (1 - margin)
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
    -- (the land factories standing: the T2 HQ wants two at least, and no step takes the T1 ones under kKeepT1: seed 3
    -- start 1 (P3) had 2 land factories at 10:59, both tier 2, energy 0 and an army of 555, and lost at 14:25)
    local landAll = C.landTier[1] + C.landTier[2] + C.landTier[3]
    local t1Left = C.landTier[1] - landUp
    if hq == 0 then
        if landUp > 0 or landAll < K.hqLandMin then return nil end
        return 'land2'
    end
    if nUp >= K.techAtOnce then return nil end
    -- (the T3 land HQ, before more support factories once its time has come)
    local t3up = false
    for i = 1, nUp do
        local r = C.upgrading[i]
        if not r.air and r.tech == 2 then t3up = true end
    end
    -- ([r17-2a] r17Tech: the level's t3At (40 at Advanced and Extreme), which only the old Upgrades read, as the
    -- income floor from 13:00 when it is the lower)
    local t3Income = K.t3Income
    if st.L and st.L.r17Tech and st.L.t3At then t3Income = math.min(t3Income, st.L.t3At) end
    if C.landTier[3] == 0 and not t3up and C.landTier[2] > 0
        and (tick >= K.t3By or (tick >= K.t3From and (L.inc or 0) >= t3Income)) then
        return 'land3'
    end
    local p = K.t2Land
    local want = math.max(p[3], math.min(p[4], 1 + math.floor(((L.inc or 0) - p[1]) / p[2])))
    -- (round 15 S, P3's signal: the T2 land factories the duel group needs, eco/siege.lua's st.r15.wantT2Fac, a floor;
    -- each step still begins only when the tech budget and the forecast say it can be paid for)
    -- (from the seed-3 finding: the floor only with the energy store over 30% and no shortage in the
    -- forecast, the army's floor met (r15Small's st.r15m.first false), and 3 land factories standing at least)
    local r15 = st.r15
    if type(r15) == 'table' and type(r15.wantT2Fac) == 'number' then
        L.siegeT2 = r15.wantT2Fac
        local eOk = (st.energyRatio or 0) > K.siegeEnergy and (L.fStallE or 0) <= K.stallTol and not L.energySoon
        local armyOk = not L.unitsShort and not (st.r15m and st.r15m.first)
        if eOk and armyOk and landAll >= K.siegeLandMin then
            want = math.max(want, math.min(K.t2LandSiegeMax, r15.wantT2Fac))
        else
            L.siegeHeld = (L.siegeHeld or 0) + 1
        end
    end
    -- ([r17-2a] r17Sink: on a full store, one tier-1 land factory standing idle after another goes up to a support
    -- factory, to K.r17SinkMax tier-2+ land factories: eco\siege.lua caps the tier-1 army once a tier-2 land factory
    -- stands, and the wave-3 smoke's SCMP_009 Extreme stood 55 idle tier-1 land factories by 7 tier-2 ones at 20:00
    -- with 17,750 mass lost to the full store. Each step still passes MayStart's budget and forecast)
    if st.L and st.L.r17Sink and (st.massRatio or 0) >= K.r17SinkFull and (C.idleLand1 or 0) >= K.r17SinkIdle then
        local sink = math.min(K.r17SinkMax, C.landTier[2] + C.landTier[3] + landUp + 1)
        if sink > want then
            want = sink
            L.r17SinkAsks = (L.r17SinkAsks or 0) + 1
        end
    end
    if C.landTier[2] + C.landTier[3] + landUp < want and t1Left > K.keepT1 then return 'support' end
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

-- (eco/hold.lua, ecoHold's: loaded at the first ask; false: it did not load)
local HoldM = nil
local function Hold()
    if HoldM == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/hold.lua')
        HoldM = (ok and m) or false
    end
    return HoldM or nil
end

-- (round 16, the navy ready on the board, flag st.L.r16Yard, off until C2's naval set passes in the arena: one naval
-- yard by the water nearest our start (within yardR), from yardFrom with yardIncome ahead; its units are ai.lua's
-- naval factory orders (bpNavy, bpNavyAA, r11Navy when on) and Navy())
K.yardFrom, K.yardIncome, K.yardR, K.yardPrio = 6000, 60, 160, 50

local function YardPlace(st, A, id)
    local hx, hz = st.x or 0, st.z or 0
    -- ([r17-2a] r17Navy: out to K.r17R, bp19's 220; a search that found no place is not made again for 5 minutes)
    local R = K.yardR
    if st.L.r17Navy then
        R = K.r17R
        if st.r17YardNone and (st.tick or 0) - st.r17YardNone < 3000 then return nil end
    end
    for r = 20, R, 10 do
        for i = 0, 15 do
            local a = i * 0.392699
            local x, z = hx + r * math.cos(a), hz + r * math.sin(a)
            if GetSurfaceHeight(x, z) > GetTerrainHeight(x, z) + 1 and st.brain:CanBuildStructureAt(id, A.Ground(x, z)) then
                return x, z
            end
        end
    end
    if st.L.r17Navy then st.r17YardNone = st.tick or 0 end
    return nil
end

local function YardJob(st, zone)
    return {
        key = 'live:yard', priority = K.yardPrio, zone = zone, bp = 10, minTech = 1, x = st.x, z = st.z, maxEngineers = 2,
        Start = function(st, A, eng)
            if A.Gone(eng) then return false end
            local id = (A.Choices(st, eng, 'navalFactory') or {})[1]
            if not id then return false end
            -- (the cheapest: the list is best first)
            local list = A.Choices(st, eng, 'navalFactory') or {}
            id = list[table.getn(list)] or id
            local x, z = YardPlace(st, A, id)
            if not x then return false end
            return A.Build(st, eng, 'factory', id, x, z, 600) and true or false
        end,
        Done = function(st, A, eng)
            if A.Gone(eng) then return true end
            return eng:IsIdleState() and true or false
        end,
    }
end

-- [r17-2a] (round 17 step 2a, item 4: the navy wired into the development
-- line; the matrix r17-perf flagged NO_NAVY 4 times at Advanced and 9 at Extreme). The yard came at 10:00
-- with +60 mass ahead (K.yardFrom, K.yardIncome), which those games never had: Extreme's +13 to +35 at 5-10 min. Now,
-- with st.L.r17Navy, by ai.lua's bp19 / bp27 rules (NavalBuilds, which only the old engineer stage ran): from 5:00
-- (K.r17From; from 3:00 where no enemy start can be reached over land, K.r17FromWater; at once when a ship of theirs
-- is remembered), with +K.r17Income ahead; a second yard once eight ships of theirs are remembered and the store holds
-- a third; and (bpNavyAA) two anti-air turrets on the land nearest each finished yard. The units are ai.lua's naval
-- factory orders (bpNavy, bpNavyAA) and its Navy() as before. Logged: 'Reforged eco live army N: yard ...'
K.r17From, K.r17FromWater, K.r17Income, K.r17R = 3000, 1800, 12, 220
K.r17EarlyBy = 4500   -- ([r17-2a] r17Early: MayStart's income floor for 'up' and 'tech' holds to 7:30, no later)
K.r17SinkFull, K.r17SinkIdle, K.r17SinkMax = 0.8, 3, 24   -- ([r17-2a] r17Sink: TechWant's support steps on a full store)

local function R17Ships(st)
    local ships = st.cmd and st.cmd.ships
    return ships and table.getn(ships) or 0
end

local function R17YardWanted(st)
    local nShips = R17Ships(st)
    local from = (st.landPath == false) and K.r17FromWater or K.r17From
    if (st.tick or 0) < from and nShips == 0 then return 0 end
    if ((st.eco.live and st.eco.live.inc) or (st.massIn or 0)) < K.r17Income and nShips == 0 and st.landPath ~= false then return 0 end
    if nShips >= 8 and (st.massRatio or 0) > 0.3 then return 2 end
    return 1
end

-- the land nearest a yard, on the way home (bp27's rule)
local function R17Shore(st, fx, fz)
    local dx, dz = (st.x or 0) - fx, (st.z or 0) - fz
    local d = math.max(1, math.sqrt(dx * dx + dz * dz))
    for step = 4, math.min(60, d), 4 do
        local x, z = fx + dx / d * step, fz + dz / d * step
        if GetSurfaceHeight(x, z) <= GetTerrainHeight(x, z) + 0.1 then return x, z end
    end
    return nil
end

local function R17YardAAJob(st, zone, f, fx, fz)
    return {
        key = 'live:yardAA:' .. tostring(f:GetEntityId()), priority = K.yardPrio + 2, zone = zone, bp = 5, minTech = 1,
        x = fx, z = fz, maxEngineers = 1,
        Start = function(st, A, eng)
            if A.Gone(eng) or A.Gone(f) then return false end
            local lx, lz = R17Shore(st, fx, fz)
            if not lx then f.ReforgedAA = 2 return false end
            local list = A.Choices(st, eng, 'antiAir') or {}
            local id = list[table.getn(list)]
            if not id then return false end
            local px, pz = A.FindPlace(st, id, lx, lz, 0, 3)
            if not px then return false end
            if A.Build(st, eng, 'navalAA', id, px, pz, 400) then
                f.ReforgedAA = (f.ReforgedAA or 0) + 1
                st.navalAA = (st.navalAA or 0) + 1
                A.Log(st, 'live', string.format('yard anti-air %s at %.0f, %.0f by the yard at %.0f, %.0f (%d)', id, px, pz, fx, fz, f.ReforgedAA))
                return true
            end
            return false
        end,
        Done = function(st, A, eng)
            if A.Gone(eng) then return true end
            return eng:IsIdleState() and true or false
        end,
    }
end

local function R17NavyJobs(st, A, zone, out)
    if not (st.L.r17Navy and zone.home) then return end
    local want = R17YardWanted(st)
    if st.r17YardNone and (st.tick or 0) - st.r17YardNone < 3000 then want = 0 end
    -- (round 41, r41Yard: eco/yard.lua has the yard, its place, its hands and how each try ended)
    if st.L.r41Yard then
        local ok, err = pcall(import('/moho64ui/reforged/eco/yard.lua').Jobs, st, A, zone, out, (st.eco.live and st.eco.live.inc) or st.massIn or 0)
        if not ok then WARN('Reforged yard army ' .. tostring(st.index) .. ': ' .. tostring(err)) end
        want = 0
    end
    if want > 0 and (st.navalFactories or 0) < want then
        local j = YardJob(st, zone)
        local start = j.Start
        j.Start = function(st2, A2, eng)
            local ok = start(st2, A2, eng)
            if ok then
                st2.r17Yards = (st2.r17Yards or 0) + 1
                A2.Log(st2, 'live', string.format('yard ordered (%d of %d wanted; their ships remembered %d; land way %s)',
                    (st2.navalFactories or 0) + 1, want, R17Ships(st2), tostring(st2.landPath)))
            end
            return ok
        end
        table.insert(out, j)
    end
    if not st.L.bpNavyAA then return end
    for _, f in (st.factories or {}) do
        if not A.Gone(f) and EntityCategoryContains(categories.NAVAL, f) and f:GetFractionComplete() >= 1 and (f.ReforgedAA or 0) < 2 then
            local fx, fz = A.PosOf(f)
            if A.Dist(fx, fz, st.x or 0, st.z or 0) <= K.r17R + 40 then table.insert(out, R17YardAAJob(st, zone, f, fx, fz)) end
        end
    end
end

function Jobs(st, A, zone, out)
    if not Active(st) or not zone or zone.id == nil then return end
    if st.L.r17Navy then
        R17NavyJobs(st, A, zone, out)
    elseif st.L.r16Yard and zone.home and (st.tick or 0) >= K.yardFrom and (st.navalFactories or 0) == 0
        and ((st.eco.live and st.eco.live.inc) or 0) >= K.yardIncome then
        table.insert(out, YardJob(st, zone))
    end
    -- (ecoHold: the rebuilds of our lost extractors and the guards of raided zones, every zone)
    if st.L.ecoHold then
        local Hm = Hold()
        if Hm and Hm.Jobs then Hm.Jobs(st, A, zone, out) end
    end
    local er = st.energyRatio or 0
    if er < 0.2 then return end
    if not zone.home then return end
    for _, f in (st.factories or {}) do
        if not A.Gone(f) and f:GetFractionComplete() >= 1 and f:IsUnitState('Upgrading') and not f:IsPaused() then
            local x, z = A.PosOf(f)
            if A.Dist(x, z, st.x or 0, st.z or 0) <= K.facHelpRange then
                local fu = f:GetFocusUnit()
                local n = K.facHelpers
                if fu and not fu.Dead and Is(categories.REFORGEDSUPPORT or categories.SUPPORTFACTORY, fu) then n = K.facHelpersSupport end  -- [r17-tick] (the Reforged support factories' category first)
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
        .. 'energy want %.0f%s (forecast short %s ticks); engineers T1 %d T2 %d T3 %d (T2/T3 on: %s; %s); predictions %d, off %.1f s%s%s',
        Active(st) and 'on' or 'measuring', Clock(st.tick), L.inc, L.prod, L.rec, L.recP1 and "(P1's)" or '(ours)', L.recOwn,
        type(recAhead) == 'number' and string.format('%.0f', recAhead) or '-',
        math.floor(100 * (st.massRatio or 0)), math.floor(100 * (st.energyRatio or 0)), L.eff, total, table.concat(parts, ', '),
        (L.D.up or 0) * L.eff, (L.D.tech or 0) * L.eff, (L.D.units or 0) * L.eff, sh.up or 0, sh.tech or 0, L.bal.up or 0,
        L.bal.tech or 0, L.t2, L.t3, L.ups, LineAt(st.tick), L.helpUp or 0, L.f2, L.f3, L.helpFac or 0, tostring(L.siegeT2 or '-') .. ((st.L.r17Sink and L.r17SinkAsks) and string.format('; r17 sink: support steps asked %d times', L.r17SinkAsks) or ''), M.started, M.techStarted, M.refBudget, M.refEnergy, M.refArmy, M.refEarly or 0, M.refSmall or 0, L.unitsShort and ' (units short now)' or '',
        L.energyWant or 0, L.energySoon and ' soon' or '', tostring(L.fStallE or '-'), (L.engN or {})[1] or 0, (L.engN or {})[2] or 0,
        (L.engN or {})[3] or 0, L.topJobs or '-', L.topDiag or '-', L.errN,
        L.errN > 0 and L.errSum / L.errN / 10 or 0, L.budgetsAlone and ', budgets alone' or '', R16Text(st, L)))
    L.minute = NewMinute()
end

-- (st.L.ecoLiveEarly, a variant: while the calculator's plan still runs, from earlyFrom, up to earlyMax extractor
-- upgrades at once on our nearest safe T1 extractors within earlyRange of home, one start every earlyEvery ticks, while
-- the income ahead is earlyIncome or more and energy is plentiful (the store over earlyStore, the net over earlyNet with
-- the upgrade's draw, no shortage in the forecast with it))
local function Early(st, A, L)
    if not ((st.L.ecoLiveEarly or st.L.r16Split) and PlanHolds(st) and L.s) or st.tick < K.earlyFrom then return end
    if st.tick - (L.earlyTick or -9999) < K.earlyEvery or (L.inc or 0) < K.earlyIncome then return end
    if (L.ups or 0) + table.getn(L.startedHere) >= K.earlyMax or (st.energyRatio or 0) < K.earlyStore then return end
    local best, bestD
    for _, m in ipairs(st.mexes or {}) do
        if not Gone(m) and m:GetFractionComplete() >= 1 and not m:IsUnitState('Upgrading') and not m:IsPaused() then
            local f = A.Fact(m:GetUnitId())
            local x, z = A.PosOf(m)
            -- (round 16: only the safe set, the T2 extractors by about 13:00 there)
            if (f.tech or 1) == 1 and f.up and m:CanBuild(f.up) and SafePoint(st, x, z) then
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
    -- (the army fed and 3 land factories standing, as for P3's floor)
    if L.unitsShort or (st.r15m and st.r15m.first) then return end
    local nLand = 0
    for _, f in ipairs(st.factories or {}) do
        if not Gone(f) and f:GetFractionComplete() >= 1 and Is(categories.LAND, f) and not Is(categories.AIR, f) then nLand = nLand + 1 end
    end
    if nLand < K.siegeLandMin then return end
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

-- ---------------------------------------------------------------------------------------------------------------
-- round 16, section 2 (the review, archive/ai-plans/round-16-plan.md; flag st.L.r16Split): security first, then height.
--   * The army and home defence sized to the threat: target = 1.5 x the enemy mass seen within 250 of home in the last 2
--     minutes (the threat map's armed mobile units, mass x health), at least the floor (4k at 10:00, 8k at 15:00, 15k at
--     20:00, straight lines between, 0 at 0:00). Ours = our armed mobile units' mass + our defences within 250 of home.
--     Below the target 60% of the income ahead is the units' and defence's (the floor of unitsShort, units + def
--     drawn); at or over it 25%. The rest: the extractors 65% of it, the factory steps 20% (the last 15% the
--     engineers', power's and the rest's).
--   * Upgrades only on the safe set (SafePoint): within r16Ring of home or r16Umbrella of the siege set's place (P3's
--     st.r15.p), not by the shore (water within r16Shore), no extractor of ours lost within r16LossR in the last 3 min,
--     no armed enemy remembered within r16Reach in the last 3 min. T1 to T2 on all of it; T2 to T3 from 14:00, one at a
--     time; outer points stay tier 1 (upgrades.lua LiveDecide).
-- With the flag off nothing below runs.
K.r16Floors = { { 0, 0 }, { 6000, 4000 }, { 9000, 8000 }, { 12000, 15000 } }
K.r16Ratio, K.r16Home, K.r16Window = 1.5, 250, 1200
K.r16Below, K.r16Above = 0.60, 0.25
K.r16UpOfRest, K.r16TechOfRest = 0.65, 0.20
K.r16Ring, K.r16Umbrella, K.r16Shore, K.r16LossR, K.r16Reach, K.r16Memory = 200, 70, 45, 40, 70, 1800
K.r16ReachPad = 10
K.r16CountDef = false
K.r16EngFallback = 60
K.r16T3From = 8400
K.r16ShoreFrom = 100

local function Floor16(tick)
    local pts = K.r16Floors
    local n = table.getn(pts)
    if tick >= pts[n][1] then return pts[n][2] end
    for i = 2, n do
        local a, b = pts[i - 1], pts[i]
        if tick <= b[1] then return a[2] + (b[2] - a[2]) * (tick - a[1]) / (b[1] - a[1]) end
    end
    return pts[n][2]
end

-- water within r at 8 points round (x, z): a shore point
local function Shore(x, z, r)
    for i = 0, 7 do
        local a = i * 0.785398
        for _, d in ipairs({ r * 0.5, r }) do
            local px, pz = x + d * math.cos(a), z + d * math.sin(a)
            if GetSurfaceHeight(px, pz) > GetTerrainHeight(px, pz) + 0.3 then return true end
        end
    end
    return false
end

-- (P3's eco/siege.lua InReach(st, x, z): within their remembered artillery or missile reach and outside our cover)
local SiegeM = nil
function InTheirReach(st, x, z)
    if SiegeM == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/siege.lua')
        SiegeM = (ok and m and rawget(m, 'InReach')) or false
    end
    if not SiegeM then return false end
    local ok, v = pcall(SiegeM, st, x, z)
    return (ok and v) and true or false
end

-- [r25] eco/grow.lua while round 25's rules hold for this army (its On25), else nil. A module global, for the upvalues
function Grow25(st)
    if not (st.L and st.L.r18Grow and st.eco and st.eco.grow) then return nil end
    local G = import('/moho64ui/reforged/eco/grow.lua')
    local on, far = rawget(G, 'On25'), rawget(G, 'D25')
    return (on and far and on(st)) and G or nil
end

local function R16(st, A, L)
    local R = L.r16 or { hist = {}, lost = {}, keys = {}, near = {}, shore = {}, safe = {}, safeN = 0, logs = 0 }
    L.r16 = R
    local tick = st.tick
    local hx, hz = st.x or 0, st.z or 0
    local c = categories
    -- ours: armed mobile units, and defences within r16Home of home
    local ours = 0
    local armed = c.MOBILE * (c.DIRECTFIRE + c.INDIRECTFIRE + c.ANTIAIR + c.BOMBER + c.GROUNDATTACK + c.ANTINAVY) - c.ENGINEER - c.COMMAND
    for _, u in (st.brain:GetListOfUnits(armed, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then ours = ours + (A.Fact(u:GetUnitId()).mass or 0) end
    end
    -- (the defences within r16Home counted only with r16CountDef: p4r16c-777-A counted 11k at 15:00 with them, the
    -- target "met" from 12:00, while its mobile army was 5.2k against the gate's 8k)
    if K.r16CountDef then
        for _, u in (st.brain:GetListOfUnits(c.STRUCTURE * (c.DEFENSE + c.SHIELD + c.ANTIMISSILE), false) or {}) do
            if not Gone(u) then
                local x, z = A.PosOf(u)
                if A.Dist(x, z, hx, hz) <= K.r16Home then ours = ours + (A.Fact(u:GetUnitId()).mass or 0) * u:GetFractionComplete() end
            end
        end
    end
    -- theirs: the threat map's armed mobile units within r16Home of home, the most of the last r16Window
    local seen = 0
    local T = st.cmd and st.cmd.T
    local mems = {}
    -- [r25] and beside it what is really near home: on SCMP_013 the starts are 207 apart, so within r16Home of home was
    -- their base too. Their commander counts on our half only
    local G25 = Grow25(st)
    local seen25, rr25, rc25 = nil, 0, 0
    if G25 then
        local D = G25.D25(st) or 9999
        local r = math.max(110, math.min(K.r16Home, 0.6 * D))
        seen25, rr25, rc25 = 0, r * r, 0.25 * D * D
    end
    if T then
        for _, id in T.order do
            local m = T.mem[id]
            if m and m.stats and m.stats.dps > 0 and not m.scout then
                local dx, dz = m.x - hx, m.z - hz
                if dx * dx + dz * dz <= (K.r16Home + K.r16Reach) * (K.r16Home + K.r16Reach) then
                    table.insert(mems, m)
                    if m.mobile and dx * dx + dz * dz <= K.r16Home * K.r16Home then seen = seen + (m.land or 0) + (m.air or 0) end
                    if seen25 and m.mobile and dx * dx + dz * dz <= rr25 and (not m.command or dx * dx + dz * dz <= rc25) then
                        seen25 = seen25 + (m.land or 0) + (m.air or 0)
                    end
                end
            end
        end
    end
    table.insert(R.hist, { tick, seen, seen25 })
    while table.getn(R.hist) > 1 and tick - R.hist[1][1] > K.r16Window do table.remove(R.hist, 1) end
    local most = 0
    for _, h in ipairs(R.hist) do
        if h[2] > most then most = h[2] end
    end
    -- [r25] (read by eco/grow.lua: seen25 the most of the window, near25 this look's; nil where round 25 is not at work)
    R.near25, R.seen25 = seen25, nil
    if seen25 then
        local top = 0
        for _, h in ipairs(R.hist) do
            if (h[3] or 0) > top then top = h[3] end
        end
        R.seen25 = top
    end
    local target = math.max(Floor16(tick), K.r16Ratio * most)
    R.ours, R.seen, R.target = ours, most, target
    R.below = ours < target
    R.floor = R.below and K.r16Below or K.r16Above
    local rest = 1 - R.floor
    R.up, R.tech = rest * K.r16UpOfRest, rest * K.r16TechOfRest
    if st.r15m and st.r15m.first then R.up, R.tech = 0, 0 end
    -- the points: our extractors now; one gone since the last look is a loss there
    local now = {}
    for _, m in ipairs(st.mexes or {}) do
        if not Gone(m) and m:GetFractionComplete() >= 1 then
            local x, z = A.PosOf(m)
            local k = string.format('%d:%d', math.floor(x + 0.5), math.floor(z + 0.5))
            now[k] = { x = x, z = z }
        end
    end
    for _, k in ipairs(R.keys) do
        if not now[k] then R.lost[k] = { tick = tick, x = R.near[k] and R.near[k].x, z = R.near[k] and R.near[k].z } end
    end
    local lostKeys = {}
    for k, l in pairs(R.lost) do table.insert(lostKeys, k) end
    for _, k in ipairs(lostKeys) do
        if tick - R.lost[k].tick > K.r16Memory then R.lost[k] = nil end
    end
    local keys = {}
    for k, p in pairs(now) do table.insert(keys, k) end
    table.sort(keys)
    R.keys = keys
    -- each point's last enemy within reach (the threat map, buildings and units of theirs that fight)
    for _, k in ipairs(keys) do
        local p = now[k]
        local rec = R.near[k] or { x = p.x, z = p.z, enemy = -99999 }
        rec.x, rec.z = p.x, p.z
        -- (in reach: within the unit's own weapon range and a margin; p4r16b: with a flat 70, 5 to 6 of the 10 points
        -- within 150 of home were out from 8:00 on raiders passing by)
        for _, m in ipairs(mems) do
            local dx, dz = m.x - p.x, m.z - p.z
            local r = ((m.stats and m.stats.range) or 30) + K.r16ReachPad
            if dx * dx + dz * dz <= r * r and (m.tick or 0) > rec.enemy then rec.enemy = m.tick or tick end
        end
        R.near[k] = rec
        if R.shore[k] == nil then R.shore[k] = Shore(p.x, p.z, K.r16Shore) end
    end
    -- the safe set
    local safe, n = {}, 0
    local cnt = { inside = 0, shore = 0, enemy = 0, lost = 0 }
    local sp = st.r15 and st.r15.p
    for _, k in ipairs(keys) do
        local p = R.near[k]
        local inside = A.Dist(p.x, p.z, hx, hz) <= K.r16Ring or (sp and sp.x and A.Dist(p.x, p.z, sp.x, sp.z) <= K.r16Umbrella)
        local ok = inside and true or false
        if ok then cnt.inside = cnt.inside + 1 end
        -- (the shore only past r16ShoreFrom of home: in 32 games' loss lines their ships killed 1 extractor within 150
        -- of our start and 123 beyond it)
        if ok and R.shore[k] and A.Dist(p.x, p.z, hx, hz) > K.r16ShoreFrom then
            ok = false
            cnt.shore = cnt.shore + 1
        end
        if ok and tick - (p.enemy or -99999) <= K.r16Memory then
            ok = false
            cnt.enemy = cnt.enemy + 1
        end
        -- (P3: in their remembered artillery or missile reach outside our cover: not safe)
        if ok and InTheirReach(st, p.x, p.z) then
            ok = false
            cnt.reach = (cnt.reach or 0) + 1
        end
        if ok then
            for lk, l in pairs(R.lost) do
                if l.x and tick - l.tick <= K.r16Memory and A.Dist(l.x, l.z, p.x, p.z) <= K.r16LossR then ok = false end
            end
            if not ok then cnt.lost = cnt.lost + 1 end
        end
        if ok then
            safe[k] = true
            n = n + 1
        end
    end
    R.safe, R.safeN, R.cnt = safe, n, cnt
end

function R16Text(st, L)
    local R = st.L.r16Split and L.r16
    if not R then return '' end
    local t2safe, t3safe = 0, 0
    for _, m in ipairs(st.mexes or {}) do
        if not Gone(m) and m:GetFractionComplete() >= 1 then
            local p = m:GetPosition()
            if R.safe[string.format('%d:%d', math.floor(p[1] + 0.5), math.floor(p[3] + 0.5))] then
                if Is(categories.TECH2, m) then t2safe = t2safe + 1 elseif Is(categories.TECH3, m) then t3safe = t3safe + 1 end
            end
        end
    end
    local c = R.cnt or {}
    local turns = R.armyTurns or 0
    R.armyTurns = 0
    return string.format('; r16: army turns %d (engineers %d, the plan %.0f); army and defence %.0f of target %.0f (theirs seen %.0f), %s, units+def floor %.2f; safe set %d points (T2 %d, T3 %d; inside %d, out for the shore %d, enemy in reach %d, their artillery or missile reach %d, a loss near %d)',
        turns, R.engHave or 0, R.engWant or 0, R.ours or 0, R.target or 0, R.seen or 0, R.below and 'below' or 'met', R.floor or 0, R.safeN or 0, t2safe, t3safe,
        c.inside or 0, c.shore or 0, c.enemy or 0, c.reach or 0, c.lost or 0)
end

-- (round 16, the review: below the security target the factories make army; engineers only up to the plan's count)
-- the calculator's plan's engineer count at a tick (its minutes' counts, straight lines between, its last after its
-- end), or r16EngFallback without a plan
local function PlanEng(st, tick)
    local P = st.eco and st.eco.plan
    local rows = P and P.seat and P.seat.minutes
    if not (rows and rows[1]) then return K.r16EngFallback end
    local m = math.floor(tick / 600)
    local n = table.getn(rows)
    if m >= n then return rows[n].eng or K.r16EngFallback end
    local a = (m >= 1 and rows[m] and rows[m].eng) or 0
    local b = rows[m + 1] and rows[m + 1].eng or a
    return a + (b - a) * (tick - m * 600) / 600
end

-- true: this land factory's turn is the army's (round 16, while below the security target with our engineers at the
-- plan's count or over)
function ArmyFirst(st, A)
    if not (st.L and st.L.r16Split and Active(st)) then return false end
    local L = st.eco and st.eco.live
    local R = L and L.r16
    if not (R and R.below) then return false end
    local n = L.engN or { 0, 0, 0 }
    local have = (n[1] or 0) + (n[2] or 0) + (n[3] or 0)
    local want = PlanEng(st, st.tick or 0)
    R.engWant, R.engHave = want, have
    if have >= want then
        R.armyTurns = (R.armyTurns or 0) + 1
        return true
    end
    return false
end

-- is the extractor at (x, z) in the safe set (round 16)? true without the flag
function SafePoint(st, x, z)
    if not (st.L and st.L.r16Split) then return true end
    local L = st.eco and st.eco.live
    local R = L and L.r16
    if not R then return false end
    return R.safe[string.format('%d:%d', math.floor(x + 0.5), math.floor(z + 0.5))] and true or false
end

function Step(st, A)
    if not st or not A or not st.brain or not st.L or not st.L.ecoLive then return end
    local L = State(st)
    if st.tick - L.ledgerTick >= K.ledgerTicks then
        if st.L.r16Split then R16(st, A, L) end
        Ledger(st, A, L)
        EnergyAhead(st, L)
    end
    if st.L.ecoLiveEarly or st.L.r16Split then Early(st, A, L) end
    if st.L.ecoLiveHQ ~= false then EarlyHQ(st, A, L) end
    if st.L.ecoHold then
        local Hm = Hold()
        if Hm and Hm.Step then Hm.Step(st, A) end
    end
    if L.preds[1] then Follow(st, A, L) end
    Status(st, A, L)
end
