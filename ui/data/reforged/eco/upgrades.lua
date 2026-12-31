-- Reforged AI, the round-7 economy: extractor upgrades and mass storage (ours, 2026-12-03 night). Written for this
-- project from a plain-words description (archive/ai-plans/m28-clean-room-economy.md, feature 6); nothing of it comes
-- from another AI's code. The contract every module follows: archive/ai-plans/round-7-build-contract.md.
--
-- Step(st, A), about once a second, decides which extractors go up a tier:
--   * not before 5:00 (sooner at 60+ mass a second, or 700 banked at a 40%+ store), never under 60% energy storage;
--   * the tier: one below our best factory (T1 extractors with a T2 factory, T2 with a T3); T1 even at T1 with 1000+
--     banked and good energy;
--   * a budget in "upgrade units" (T1->T2 is 1, T2->T3 is 2.5): at least 1 from 25 mass a second (2 from 120 when the
--     energy is not short), or 3% of (income - 20), or 1.25% of income, the largest; x1.5 when the enemy has more T3
--     extractors than we do (as far as we have SEEN them), x0.2 while stalling mass with more than one running;
--   * a start wants the net energy to stay positive after it, and 75%+ energy storage or a clearly positive net;
--   * past the budget, extra ones while a spare-economy test passes (the lowest of the last five readings);
--   * which: safe ones only (no enemy in or next to its zone, not cancelled in the last 45 s), T1 first, nearest home
--     first; when one finishes, its zone is first in line for the next (budget permitting);
--   * timers: each new T1 extractor gets a check 7 minutes on (5 for home on big maps; the first home one of a base
--     with 3+ points at 4:00); with a T2 factory the home zone always keeps one going up, if safe.
-- Jobs(st, A, zone, out), for the job board:
--   * priority 95: engineers helping each running upgrade (3 T1 engineers when power is fine, 5 with 3+ running and a
--     full energy store, 1 when power is low or mass piles up, none in an energy stall);
--   * priority 90: mass storage around the zone's T2/T3 extractors once the zone has no T1 left, or a T3, or 4+ T2: the
--     free place touching the most extractor output, 2 to 5 T1 engineers' worth.
-- Fair play: the enemy's extractors are counted only from what our army has seen (the engine's area search with
-- 'Enemy', each checked for a blip we have seen), remembered by mass point; no other army's brain is read.
--
-- Shared: st.eco.upgrades = { running, budget, units, list (the extractors going up: { m, x, z, tech, zone }), ... }.

local K = {
    stepTicks = 10,            -- decisions once a second
    -- when
    earlyTick = 3000,          -- not before 5:00 ...
    earlyIncome = 60,          -- ... unless the income is 60+ mass a second
    earlyBank = 700,           -- ... or 700 mass is banked
    earlyBankRatio = 0.4,      --     with the store 40%+ full
    energyGate = 0.6,          -- no upgrade decision under 60% energy storage
    startStore = 0.75,         -- a start wants 75%+ energy storage ...
    clearNetMin = 25,          -- ... or a net energy clearly positive after it: 25 a second and
    clearNetShare = 0.15,      --     15% of the gross
    -- which tier
    bankT1 = 1000,             -- T1 extractors even with T1 factories only, at 1000+ mass banked
    bankEnergy = 0.8,          --     and good energy (the store 80%+, power not short)
    -- the budget, in upgrade units
    unitsT1 = 1,               -- T1 -> T2
    unitsT2 = 2.5,             -- T2 -> T3
    floor1Income = 25,         -- at least 1 from 25 mass a second
    floor2Income = 120,        -- at least 2 from 120, when the energy is not short
    shareOver20 = 0.03,        -- or 3% of (income - 20)
    shareAll = 0.0125,         -- or 1.25% of the income, the largest
    enemyT3Mult = 1.5,         -- x1.5 when the enemy (as seen) has more T3 extractors than we do
    stallMult = 0.2,           -- x0.2 while stalling mass with more than one running
    stallRatio = 0.01,         -- (stalling mass without the stall module: the store under 1% and asking more than income)
    maxBudgetStarts = 2,       -- starts on the budget in one step
    -- the spare-economy test (extra upgrades past the budget)
    hist = 5,                  -- judged on the lowest of the last five readings (fresh ones after each start)
    spareEShare = 0.3,         -- energy margin: 30% of the gross (at least spareEMin) times the empty share of the store
    spareEMin = 20,
    spareMFloor = 2,           -- mass margin: +2 a second at an empty store ...
    spareDrainSec = 60,        -- ... down to -(stored / 60) a second at a full one
    spareEarlyIncome = 40,     -- early (before 5:00 and under 40 mass a second): both nets positive first
    -- which extractor
    safeRadius = 50,           -- the danger looked for around the extractor
    danger = 40,               -- A.Danger over this there: not safe (about one T1 tank)
    zoneDanger = 60,           -- the zone's danger over this: not safe
    runHold = 600,             -- an engineer ran from the zone in the last minute: not safe
    cancelHold = 450,          -- a cancelled (or lost, or refused) upgrade: that spot waits 45 s
    issueGrace = 30,           -- an order that has not begun in 3 s counts as refused
    homeRadius = 60,           -- (no zones) the home extractors: within this of our start
    -- chains and timers
    chainHold = 150,           -- a finished upgrade's zone is first in line for 15 s
    timer = 4200,              -- each new T1 extractor: a check 7 minutes on
    timerHomeBig = 3000,       -- 5 minutes for home on big maps
    bigMap = 1000,             -- big: 20 km and up
    firstHome = 2400,          -- the first home extractor of a base with 3+ points: at 4:00 of game time
    firstHomePoints = 3,
    timerRetry = 300,          -- a check that could not start: again in 30 s
    timerStore = 0.3,          -- a due check starts past the budget only from a 30%+ mass store
    -- the enemy's extractors, as seen
    enemyScan = 100,           -- looked for every 10 s
    enemyMemory = 6000,        -- remembered 10 minutes
    -- helpers (priority 95)
    prioHelp = 95,
    helpers = 3,               -- T1 engineers a running upgrade when power is fine
    helpersRich = 5,           -- with 3+ running and the energy store full
    helpersRichRunning = 3,
    helpersRichStore = 0.95,
    helpersLow = 1,            -- power low, or the energy store under half
    lowPowerStore = 0.5,
    helpersPile = 1,           -- mass piling up (the factories module builds factories then)
    pileRatio = 0.6,
    noHelpStore = 0.05,        -- none under 5% energy, or in an energy stall
    -- mass storage (priority 90)
    prioStorage = 90,
    storageT2 = 4,             -- a zone with 4+ T2 extractors (or no T1 left, or a T3)
    storageBpMin = 10,         -- 2 to 5 T1 engineers' worth, by the extractors it touches
    storageBpMax = 25,
    storageHold = 300,         -- the place reserved for 30 s when an engineer is sent
    storagePlan = 1200,        -- a plan nothing came of is dropped after 2 minutes
    storageReplan = 100,       -- a zone plans again at most every 10 s
    logTicks = 600,            -- the status line, once a minute
    -- round 8, track E2 (st.L.eco_e2; off by default: archive/ai-plans/round-8-plan.md)
    e2FirstFrom = 3000,        -- the first T2 extractor: begun from 5:00 while the mass is not stalling ...
    e2FirstBy = 3600,          -- ... and from 6:00 whatever the mass (energy permitting: EnergyGate); no T2 factory needed
    e2ReserveFrom = 3600,      -- from 6:00 this share of the income is reserved for upgrades (eco/factories.lua keeps the
    e2ReserveShare = 0.25,     --     same two numbers): past the budget, starts while the running upgrades draw less
                               --     mass than that; T1 extractors may go up with no T2 factory
    -- round 10, E1c (st.L.eco_e1c; off by default: archive/ai-plans/round-10-plan.md, "Eco (E1c)"; the shortfalls are
    -- eco/pace.lua's st.eco.e1c)
    e1cFrom = 3600,            -- from 6:00, T2 extractors the most behind the reference line: one T1 extractor up
    e1cEvery = 100,            --     (home first; no T2 factory needed), energy permitting, at most one every 10 s
    -- round 13, B (st.L.r13Spend, from the plan's hand-over: archive/ai-plans/round-13-plan.md, B): the upgrades' share of
    -- the income, r13Share (E2's reserve rule: past the budget, starts while the running upgrades draw less mass than
    -- it), T1 extractors up with no T2 factory, T2 ones to T3 from r13T3From; mass storage by every zone's finished T2
    r13Share = 0.35,
    r13T3From = 9600,
    r13Base = { 2, 3 },        -- upgrades at once from the hand-over by faction (UEF 2, Aeon 3; P1's calculator), more when
    r13PerUp = 20,             --     the share holds more at this much mass/s each
    r13Helpers = 2,            -- engineers helping each running upgrade
    -- round 15 E, P4 (st.L.ecoLive, from the plan's hand-over: eco/live.lua's budgets and forecast decide the starts;
    -- archive/ai-plans/round-15-plan.md, E): T1 extractors go up with no T2 factory; T2 ones to T3 once a T3 factory
    -- stands, or from liveT3From with liveT3T2 T2 extractors standing; liveHelpers engineers help each
    liveT3From = 9000,
    liveT3T2 = 15,
    liveHelpers = 2,
    livePrioHelp = 40,
    liveT3Helpers = 4,
    liveStorageMin = 2,        -- (storage only in a zone with this many T2/T3 extractors)
    liveStorageDraw = 8,       -- (a storage's draw for the budget's room: 200 mass in about 25 s)
}

-- the places around an extractor where a storage touches it: the four sides, then the four corners
local kOffsets = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

-- (read from the blueprints once; shared by the armies, the same for all)
local Draws = {}
local Outs = {}

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local function Tick(st)
    return st.tick or GetGameTick()
end

local function Key(x, z)
    return string.format('%d:%d', math.floor(x + 0.5), math.floor(z + 0.5))
end

local function On(st)
    local L = st.L
    if not L or not L.m28eco then return false end
    return L.eco_upgrades ~= false
end

local function UnitsOf(tech)
    if tech <= 1 then return K.unitsT1 end
    return K.unitsT2
end

local function NewMinute()
    return { budget = 0, chain = 0, extra = 0, timer = 0, home = 0, done = 0, cancelled = 0, lost = 0, failed = 0, plans = 0 }
end

local function State(st)
    st.eco = st.eco or {}
    local U = st.eco.upgrades
    if not U or not U.hist then
        U = {
            running = 0, budget = 0, units = 0, list = {},
            lastTick = -9999, hist = {}, prevUp = {}, issued = {}, cancelled = {}, chains = {},
            timers = {}, seenT1 = {}, firstHomeDone = false,
            enemyMex = {}, enemyTick = -9999, enemyT2 = 0, enemyT3 = 0,
            zoneSum = {}, keyZone = {}, zonesN = 0, zonesTick = -9999,
            plans = {}, planTick = {}, storageIdTick = -9999,
            logTick = 0, minute = NewMinute(), ourT2 = 0, ourT3 = 0, maxFrom = 0,
        }
        st.eco.upgrades = U
    end
    return U
end

-- what an upgrade draws a second while it runs, alone: energy and mass (the new tier's cost over its time at the
-- extractor's own build rate)
local function Draw(A, uid)
    local d = Draws[uid]
    if d then return d end
    local f = A.Fact(uid)
    local e, m = (f.tech <= 1) and 60 or 200, (f.tech <= 1) and 10 or 30
    local bp = GetUnitBlueprintByName(uid)
    local up = f.up and GetUnitBlueprintByName(f.up)
    if bp and up and bp.Economy and up.Economy then
        local rate, time = bp.Economy.BuildRate, up.Economy.BuildTime
        if type(rate) == 'number' and rate > 0 and type(time) == 'number' and time > 0 then
            e = (up.Economy.BuildCostEnergy or 0) * rate / time
            m = (up.Economy.BuildCostMass or 0) * rate / time
        end
    end
    d = { e = e, m = m }
    Draws[uid] = d
    return d
end

-- an extractor's mass a second (what a storage beside it multiplies)
local function MassOut(A, uid)
    local v = Outs[uid]
    if v then return v end
    local bp = GetUnitBlueprintByName(uid)
    v = bp and bp.Economy and bp.Economy.ProductionPerSecondMass
    if type(v) ~= 'number' or v <= 0 then
        local t = A.Fact(uid).tech
        v = (t <= 1 and 2) or (t == 2 and 6) or 18
    end
    Outs[uid] = v
    return v
end

-- ---------------------------------------------------------------------------------------------------------------
-- zones: each extractor's zone, by the mass point it stands on

local function ZoneMap(st, U)
    local zones = st.eco and st.eco.zones
    if type(zones) ~= 'table' or not zones[1] then
        U.pointZone, U.homeZone, U.zonesRef, U.zonesN = nil, nil, nil, 0
        return
    end
    local n = table.getn(zones)
    local tick = Tick(st)
    if U.pointZone and U.zonesRef == zones and U.zonesN == n and tick - U.zonesTick < 600 then return end
    local map, home = {}, nil
    for i = 1, n do
        local zone = zones[i]
        if type(zone) == 'table' then
            if zone.home and not home then home = zone end
            for _, p in ipairs(zone.points or {}) do
                local px, pz = p.x or p[1], p.z or p[2]
                if px and pz and not p.hydro then
                    local key = Key(px, pz)
                    if not map[key] then map[key] = zone end
                end
            end
        end
    end
    U.pointZone, U.homeZone, U.zonesRef, U.zonesN, U.zonesTick = map, home, zones, n, tick
    U.keyZone = {}
end

local function ZoneOf(st, A, U, x, z)
    if not U.pointZone then return nil end
    local key = Key(x, z)
    local zone = U.pointZone[key]
    if zone then return zone end
    local cached = U.keyZone[key]
    if cached ~= nil then return cached or nil end
    -- not on a known point (a marker a little off): the zone of the nearest point within 4, else the nearest centre
    local zones = st.eco.zones
    local n = table.getn(zones)
    local best, bestD
    for i = 1, n do
        local zn = zones[i]
        if type(zn) == 'table' then
            for _, p in ipairs(zn.points or {}) do
                local px, pz = p.x or p[1], p.z or p[2]
                if px and pz and not p.hydro then
                    local d = A.Dist(x, z, px, pz)
                    if d <= 4 and (not bestD or d < bestD) then best, bestD = zn, d end
                end
            end
        end
    end
    if not best then
        for i = 1, n do
            local zn = zones[i]
            if type(zn) == 'table' and zn.x and zn.z then
                local d = A.Dist(x, z, zn.x, zn.z)
                if not bestD or d < bestD then best, bestD = zn, d end
            end
        end
    end
    U.keyZone[key] = best or false
    return best
end

local function InZone(c, want)
    if not want then return true end
    if want == 'home' then
        if c.zone then return c.zone.home and true or false end
        return c.d <= K.homeRadius
    end
    return c.zone == want
end

-- the mass points of the home zone (no zones: those within reach of our start)
local function HomePoints(st, A, U)
    local n = 0
    if U.homeZone then
        for _, p in ipairs(U.homeZone.points or {}) do
            if not p.hydro then n = n + 1 end
        end
        return n
    end
    local spots = A.Spots and A.Spots()
    for _, s in ipairs(spots and spots.mass or {}) do
        local sx, sz = s.x or s[1], s.z or s[2]
        if sx and sz and A.Dist(sx, sz, st.x or 0, st.z or 0) <= K.homeRadius then n = n + 1 end
    end
    return n
end

-- ---------------------------------------------------------------------------------------------------------------
-- our extractors, and what became of the upgrades

-- our finished extractors, nearest home first (ties by entity id), and by their spot
local function OurMexes(st, A, U)
    local list, byKey = {}, {}
    local hx, hz = st.x or 0, st.z or 0
    for _, m in ipairs(st.mexes or {}) do
        if not A.Gone(m) and m:GetFractionComplete() >= 1 then
            local uid = m:GetUnitId()
            local f = A.Fact(uid)
            local x, z = A.PosOf(m)
            local sid = tostring(m:GetEntityId())
            local c = { m = m, uid = uid, sid = sid, id = tonumber(sid) or 0, tech = f.tech, up = f.up,
                x = x, z = z, key = Key(x, z), d = A.Dist(x, z, hx, hz),
                upgrading = m:IsUnitState('Upgrading') and true or false }
            c.zone = ZoneOf(st, A, U, x, z)
            table.insert(list, c)
        end
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.id ~= b.id then return a.id < b.id end
        return a.sid < b.sid
    end)
    for _, c in ipairs(list) do
        if not byKey[c.key] then byKey[c.key] = c end
    end
    return list, byKey
end

-- a finished extractor of a higher tier than p's on p's spot: the upgrade went through
local function Higher(st, A, p, byKey)
    local c = byKey[p.key]
    if c and c.m ~= p.m and c.tech > p.tech then return true end
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(st.cats.mex, A.Ground(p.x, p.z), 1.5, 'Ally') or {}) do
        if u ~= p.m and not A.Gone(u) and u:GetFractionComplete() >= 1 and A.Fact(u:GetUnitId()).tech > p.tech then
            return true
        end
    end
    return false
end

-- the upgrades seen going up last step: finished (a higher tier stands on the spot: its zone chains), lost (gone,
-- nothing higher there) or cancelled (still there, no longer upgrading); orders that never began count as refused
local function Track(st, A, U, list, byKey)
    local tick = Tick(st)
    local M = U.minute
    for _, p in ipairs(U.prevUp) do
        local m = p.m
        local gone = A.Gone(m)
        if gone or not m:IsUnitState('Upgrading') then
            if Higher(st, A, p, byKey) then
                M.done = M.done + 1
                if p.zone then table.insert(U.chains, { zone = p.zone, untilTick = tick + K.chainHold }) end
                -- (the old one may stand a moment longer: no new order on that spot meanwhile)
                if not gone then U.cancelled[p.key] = tick end
            elseif gone then
                M.lost = M.lost + 1
                U.cancelled[p.key] = tick
            else
                M.cancelled = M.cancelled + 1
                U.cancelled[p.key] = tick
            end
        end
    end
    local keep = {}
    for _, q in ipairs(U.issued) do
        if A.Gone(q.m) or q.m:IsUnitState('Upgrading') then
            -- (begun, or gone: the list above follows it from here)
        elseif tick - q.tick >= K.issueGrace then
            M.failed = M.failed + 1
            U.cancelled[q.key] = tick
        else
            table.insert(keep, q)
        end
    end
    U.issued = keep
    local now = {}
    for _, c in ipairs(list) do
        if c.upgrading then
            table.insert(now, { m = c.m, key = c.key, tech = c.tech, x = c.x, z = c.z, zone = c.zone })
        end
    end
    U.prevUp = now
    -- (an upgrade of ours has begun at some time: round 8's E2 forces only the first)
    if now[1] and not U.everUp then
        U.everUp = true
        U.firstUpTick = tick
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the enemy's extractors, as far as we have seen them (fair play: never another army's brain)

-- has our army ever seen this unit (a blip of it, seen at some time)? Without the engine call: the area search's word
local function SeenEver(st, u)
    if not u.GetBlip then return true end
    local ok, blip = pcall(u.GetBlip, u, st.index)
    if not ok then return true end
    if not blip then return false end
    if blip.IsSeenEver then
        local ok2, seen = pcall(blip.IsSeenEver, blip, st.index)
        if ok2 then return seen and true or false end
    end
    return true
end

local function ScanEnemy(st, A, U, list)
    local tick = Tick(st)
    if tick - U.enemyTick < K.enemyScan then return end
    U.enemyTick = tick
    local w, h = st.mapW, st.mapH
    if not w or not h then w, h = GetMapSize() end
    local r = math.sqrt(w * w + h * h) / 2 + 16
    local found = st.brain:GetUnitsAroundPoint(st.cats.mex, A.Ground(w / 2, h / 2), r, 'Enemy') or {}
    for _, u in ipairs(found) do
        if not A.Gone(u) and u:GetFractionComplete() >= 1 and SeenEver(st, u) then
            local x, z = A.PosOf(u)
            U.enemyMex[Key(x, z)] = { tech = A.Fact(u:GetUnitId()).tech, tick = tick }
        end
    end
    -- (our own extractor on a spot: whatever of theirs stood there is gone)
    for _, c in ipairs(list) do U.enemyMex[c.key] = nil end
    -- (counts only: the order of this walk decides nothing)
    local t2, t3 = 0, 0
    for key, e in pairs(U.enemyMex) do
        if tick - e.tick > K.enemyMemory then
            U.enemyMex[key] = nil
        elseif e.tech == 2 then
            t2 = t2 + 1
        elseif e.tech >= 3 then
            t3 = t3 + 1
        end
    end
    U.enemyT2, U.enemyT3 = t2, t3
end

-- ---------------------------------------------------------------------------------------------------------------
-- timers and summaries

-- each new T1 extractor: its own check 7 minutes on (5 for home on big maps; the first home one of a base with 3+
-- points at 4:00 of game time)
local function Schedule(st, A, U, list)
    local tick = Tick(st)
    local big = math.max(st.mapW or 0, st.mapH or 0) >= K.bigMap
    for _, c in ipairs(list) do
        if c.tech == 1 and not U.seenT1[c.sid] then
            U.seenT1[c.sid] = true
            local home = InZone(c, 'home')
            local due = tick + ((home and big) and K.timerHomeBig or K.timer)
            if home and not U.firstHomeDone then
                U.firstHomeDone = true
                if HomePoints(st, A, U) >= K.firstHomePoints then due = math.min(due, math.max(tick, K.firstHome)) end
            end
            table.insert(U.timers, { m = c.m, key = c.key, due = due })
        end
    end
end

-- per zone: the extractors by tier and those going up (for Jobs); and the list of all going up (for the board)
local function Summaries(U, list)
    local sums, ups = {}, {}
    for _, c in ipairs(list) do
        local zid = c.zone and c.zone.id
        if zid then
            local s = sums[zid]
            if not s then
                s = { t1 = 0, t2 = 0, t3 = 0, ups = {}, mexes = {} }
                sums[zid] = s
            end
            if c.tech <= 1 then s.t1 = s.t1 + 1 elseif c.tech == 2 then s.t2 = s.t2 + 1 else s.t3 = s.t3 + 1 end
            if c.upgrading then table.insert(s.ups, c) end
            table.insert(s.mexes, c)
        end
        if c.upgrading then table.insert(ups, c) end
    end
    U.zoneSum = sums
    U.list = ups
end

-- ---------------------------------------------------------------------------------------------------------------
-- the decision

-- the highest extractor tier that may go up: one below our best finished factory; T1 even at T1 when rich
local function MaxFrom(st, A, stored, goodEnergy)
    local best = 0
    for _, f in ipairs(st.factories or {}) do
        if not A.Gone(f) and f:GetFractionComplete() >= 1 then
            local t = A.Fact(f:GetUnitId()).tech
            if t > best and t <= 3 then best = t end
        end
    end
    local maxFrom = best - 1
    if maxFrom < 1 and stored >= K.bankT1 and goodEnergy then maxFrom = 1 end
    -- ([r17-2a] step 2a, item 4, st.L.r17Tech: the level's own extractor timing, which only the old Upgrades read, on
    -- both paths (the live calculator's too, which asks this with nothing stored): T1 extractors may go up from mexUpAt
    -- (6:00) with t2At (10) a second, T2 ones from t3MexAt (70), whatever our best factory; the live calculator's own
    -- gates (its clock, budgets, forecast) still decide each start)
    local L = st.L
    if L and L.r17Tech then
        local inc = st.massInAvg or st.massIn or 0
        if maxFrom < 1 and (st.tick or 0) >= (L.mexUpAt or 1e9) and inc >= (L.t2At or 1e9) then maxFrom = 1 end
        if maxFrom < 2 and inc >= (L.t3MexAt or 1e9) then maxFrom = 2 end
    end
    return maxFrom, best
end

-- the upgrade units to have under way
local function Target(U, inc, running, ourT3, energyShort, massStall)
    local floorT = 0
    if inc >= K.floor2Income and not energyShort then
        floorT = 2
    elseif inc >= K.floor1Income then
        floorT = 1
    end
    local t = math.max(floorT, K.shareOver20 * (inc - 20), K.shareAll * inc)
    if U.enemyT3 > ourT3 then t = t * K.enemyT3Mult end
    if massStall and running > 1 then t = t * K.stallMult end
    return t
end

-- [r25] an extractor near home, r25Near: only the extractor's own surroundings count, not the whole zone. One tank passing
-- at 45, or a flight in the zone a minute ago, kept every one of SCMP_013's down. nil: the rule above
function Safe25(st, A, c)
    if not (st.L and st.L.r25Near) or c.tech ~= 1 then return nil end
    local G = R18(st)
    local on, far = G and rawget(G, 'On25'), G and rawget(G, 'D25')
    if not (on and far and on(st)) then return nil end
    if not (A.Dist(c.x, c.z, st.x, st.z) <= 0.35 * (far(st) or 0) or (c.zone and c.zone.home)) then return nil end
    if A.EnemyNear and (A.EnemyNear(st, c.x, c.z, 30) or 0) > 0 then return false end
    if A.Danger and (A.Danger(st, c.x, c.z, 30) or 0) > 80 then return false end
    if c.zone and c.zone.lastRunTick and Tick(st) - c.zone.lastRunTick < 200 then return false end
    return true
end

-- safe: no enemy in or next to its zone (the zone's own word), no danger at the extractor, nobody ran from there lately
local function Safe(st, A, U, c)
    if c.safe ~= nil then return c.safe end
    local near = Safe25(st, A, c)
    if near ~= nil then
        c.safe = near
        return near
    end
    local ok = true
    local zone = c.zone
    if zone then
        if zone.enemyCombat or zone.ownership == 'theirs' or (zone.ownership == 'contested' and not zone.home) then
            ok = false
        elseif (zone.danger or 0) > K.zoneDanger then
            ok = false
        elseif zone.lastRunTick and Tick(st) - zone.lastRunTick < K.runHold then
            ok = false
        end
    end
    if ok and A.Danger and (A.Danger(st, c.x, c.z, K.safeRadius) or 0) > K.danger then ok = false end
    if ok and A.EnemyNear and (A.EnemyNear(st, c.x, c.z, K.safeRadius) or 0) > 0 then ok = false end
    c.safe = ok
    return ok
end

local function Eligible(st, A, U, c, maxFrom)
    if c.upgrading or not c.up or c.tech > maxFrom then return false end
    local m = c.m
    if A.Gone(m) or m:IsPaused() then return false end
    local t = U.cancelled[c.key]
    if t and Tick(st) - t < K.cancelHold then return false end
    for _, q in ipairs(U.issued) do
        if q.key == c.key then return false end
    end
    return m:CanBuild(c.up) and true or false
end

-- the first eligible, safe extractor: T1 first, then nearest home (the list's order); `want` a zone, 'home' or nil
local function Pick(st, A, U, list, maxFrom, want)
    for tech = 1, maxFrom do
        for _, c in ipairs(list) do
            if c.tech == tech and InZone(c, want) and Eligible(st, A, U, c, maxFrom) and Safe(st, A, U, c) then
                return c
            end
        end
    end
    return nil
end

-- a start: the net energy stays positive after it (with the draws begun this step), and the store is 75%+ or the net
-- clearly positive
local function EnergyGate(st, A, c, drawn)
    local ratio = st.energyRatio or 0
    if ratio < K.energyGate then return false end
    local gross = st.energyIn or 0
    local net = gross - math.max(st.energyAsk or 0, st.energyAskAvg or 0)
    local after = net - drawn - Draw(A, c.uid).e
    if after <= 0 then return false end
    if ratio >= K.startStore then return true end
    return after >= math.max(K.clearNetMin, K.clearNetShare * gross)
end

local function Start(st, A, U, c, why)
    IssueUpgrade({ c.m }, c.up)
    c.upgrading = true
    table.insert(U.issued, { m = c.m, key = c.key, tick = Tick(st) })
    U.minute[why] = (U.minute[why] or 0) + 1
    -- (the spare test waits for five fresh readings, which show this one's draw)
    U.hist = {}
    return Draw(A, c.uid).e
end

local function Reading(st, U)
    table.insert(U.hist, { e = (st.energyIn or 0) - (st.energyAsk or 0), m = (st.massIn or 0) - (st.massAsk or 0) })
    while table.getn(U.hist) > K.hist do table.remove(U.hist, 1) end
end

-- the spare-economy test, on the lowest of the last five readings: net energy over a margin that shrinks as the store
-- fills, net mass over a margin that falls below zero (more willing to spend) the fuller the mass store
local function Spare(st, U, early)
    local h = U.hist
    local n = table.getn(h)
    if n < K.hist then return false end
    local minE, minM
    for i = n - K.hist + 1, n do
        local r = h[i]
        if not minE or r.e < minE then minE = r.e end
        if not minM or r.m < minM then minM = r.m end
    end
    if early and (minE <= 0 or minM <= 0) then return false end
    local eR, mR = st.energyRatio or 0, st.massRatio or 0
    local eMargin = K.spareEShare * (1 - eR) * math.max(K.spareEMin, st.energyIn or 0)
    local stored = st.brain:GetEconomyStored('MASS') or 0
    local mMargin = K.spareMFloor * (1 - mR) - mR * stored / K.spareDrainSec
    return minE > eMargin and minM > mMargin
end

-- the due checks of new T1 extractors: one start a step at most, past the tier rule and the 5-minute rule, within the
-- budget or from a 30%+ mass store; a check that cannot start tries again in 30 s
local function RunTimers(st, A, U, byKey, drawn, roomy, massStall)
    local tick = Tick(st)
    local keep = {}
    local started, draw = nil, 0
    for _, t in ipairs(U.timers) do
        local c = byKey[t.key]
        if A.Gone(t.m) or not c or c.m ~= t.m or c.tech ~= 1 or c.upgrading then
            -- (gone, replaced, or already going up: this check is over)
        elseif t.due > tick then
            table.insert(keep, t)
        elseif not started and roomy and not massStall and Eligible(st, A, U, c, 1) and Safe(st, A, U, c)
            and EnergyGate(st, A, c, drawn) then
            draw = Start(st, A, U, c, 'timer')
            started = c
        else
            t.due = tick + K.timerRetry
            table.insert(keep, t)
        end
    end
    U.timers = keep
    return draw, started
end

-- (round 13, B, P1's calculator timings: work/eco-calc/plan15.txt) from the plan's hand-over the upgrades run by count
-- alone: r13Base[faction] at once (UEF 2, Aeon 3, else 2), more once the upgrades' share holds more (one per r13PerUp
-- mass/s of r13Share of the income: an upgrade with its two helpers draws about that); a finished upgrade's zone first,
-- then T1 first and nearest home, safe, energy permitting (EnergyGate); no other rule starts one. True: decided here
local function R13Decide(st, A, U, list, byKey, maxFrom)
    local tick = Tick(st)
    local running, spent = 0, 0
    local ourT2, ourT3 = 0, 0
    for _, c in ipairs(list) do
        if c.upgrading then running, spent = running + 1, spent + UnitsOf(c.tech) end
        if c.tech == 2 then ourT2 = ourT2 + 1 elseif c.tech >= 3 then ourT3 = ourT3 + 1 end
    end
    local inc = st.massInAvg or st.massIn or 0
    local fac = st.brain.GetFactionIndex and st.brain:GetFactionIndex() or 1
    local want = math.max(K.r13Base[fac] or 2, math.floor(K.r13Share * inc / K.r13PerUp))
    U.budget, U.maxFrom, U.ourT2, U.ourT3 = want, maxFrom, ourT2, ourT3
    local drawn, starts = 0, 0
    while running < want and starts < K.maxBudgetStarts and (st.energyRatio or 0) >= K.energyGate do
        local c, chain = nil, nil
        for _, ch in ipairs(U.chains) do
            if not c and not ch.used and ch.untilTick >= tick then
                c = Pick(st, A, U, list, maxFrom, ch.zone)
                if c then chain = ch end
            end
        end
        if not c then c = Pick(st, A, U, list, maxFrom, 'home') or Pick(st, A, U, list, maxFrom, nil) end
        if not c or not EnergyGate(st, A, c, drawn) then break end
        drawn = drawn + Start(st, A, U, c, chain and 'chain' or 'budget')
        if chain then chain.used = true end
        running, spent = running + 1, spent + UnitsOf(c.tech)
        starts = starts + 1
    end
    local keep = {}
    for _, ch in ipairs(U.chains) do
        if not ch.used and ch.untilTick >= tick then table.insert(keep, ch) end
    end
    U.chains = keep
    U.running, U.units = running, spent
    U.reserve, U.reserveDraw, U.reserveOpen = nil, nil, nil
    return true
end

-- (round 15 E, P4) eco/live.lua, loaded at the first ask (false: it did not load)
local LiveM = nil
local function Live()
    if LiveM == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/live.lua')
        LiveM = (ok and m) or false
    end
    return LiveM or nil
end

-- (round 15 E, st.L.ecoLive after the hand-over) the starts by the live calculator: while the extractor class's budget
-- has room and the forecast says the job can be paid for (no energy shortage over 90 s with it), the next safe extractor
-- goes up: a finished upgrade's zone first, then home, then the nearest; T1 first. True: decided here
local function LiveDecide(st, A, U, list, maxFrom)
    local Lv = Live()
    if not (Lv and Lv.Active(st)) then return false end
    local tick = Tick(st)
    local running, spent, ourT2, ourT3 = 0, 0, 0, 0
    for _, c in ipairs(list) do
        if c.upgrading then running, spent = running + 1, spent + UnitsOf(c.tech) end
        if c.tech == 2 then ourT2 = ourT2 + 1 elseif c.tech >= 3 then ourT3 = ourT3 + 1 end
    end
    if maxFrom < 1 then maxFrom = 1 end
    if maxFrom < 2 and tick >= K.liveT3From and ourT2 >= K.liveT3T2 then maxFrom = 2 end
    -- (round 16 split, r16Split: only the safe set goes up (eco/live.lua SafePoint); T2 to T3 from r16T3From, one at a
    -- time; the outer points stay tier 1)
    if st.L.r16Split then
        local safe = {}
        local t3up = 0
        for _, c in ipairs(list) do
            if Lv.SafePoint(st, c.x, c.z) then table.insert(safe, c) end
            if c.upgrading and c.tech == 2 then t3up = t3up + 1 end
        end
        list = safe
        maxFrom = 1
        if tick >= Lv.K.r16T3From and t3up == 0 then maxFrom = 2 end
    end
    local inc = (st.eco.live and st.eco.live.inc) or st.massInAvg or 0
    local cap = math.max(2, math.floor(inc / Lv.K.maxUpPer))
    U.budget, U.maxFrom, U.ourT2, U.ourT3 = cap, maxFrom, ourT2, ourT3
    local starts = 0
    while starts < K.maxBudgetStarts and running < cap do
        local c, chain = nil, nil
        for _, ch in ipairs(U.chains) do
            if not c and not ch.used and ch.untilTick >= tick then
                c = Pick(st, A, U, list, maxFrom, ch.zone)
                if c then chain = ch end
            end
        end
        if not c then c = Pick(st, A, U, list, maxFrom, 'home') or Pick(st, A, U, list, maxFrom, nil) end
        if not c then break end
        local d = Draw(A, c.uid)
        local br = 10
        local bp = GetUnitBlueprintByName(c.uid)
        if bp and bp.Economy and type(bp.Economy.BuildRate) == 'number' and bp.Economy.BuildRate > 0 then br = bp.Economy.BuildRate end
        -- (its draw counted with its helpers, the forecast's rate with the share of them that is there on average)
        local hx = 1 + K.liveHelpers * 5 / br
        local ok, pred, job = Lv.MayStart(st, A, 'up', d.m * hx, d.e * hx, c.up, br + K.liveHelpers * 5 * Lv.K.helperShare, c.uid)
        if not ok then break end
        Start(st, A, U, c, chain and 'chain' or 'budget')
        Lv.Started(st, 'up', c.m, d.m * hx, pred, c.uid .. '>' .. c.up, job)
        -- (round 16: one T2 to T3 at a time)
        if st.L.r16Split and c.tech >= 2 then maxFrom = 1 end
        if chain then chain.used = true end
        running, spent = running + 1, spent + UnitsOf(c.tech)
        starts = starts + 1
    end
    local keep = {}
    for _, ch in ipairs(U.chains) do
        if not ch.used and ch.untilTick >= tick then table.insert(keep, ch) end
    end
    U.chains = keep
    U.running, U.units = running, spent
    U.reserve, U.reserveDraw, U.reserveOpen = nil, nil, nil
    return true
end

-- (round 18, r18Grow: eco/grow.lua says whether the next upgrade may begin: sure, or a bet on the reclaim) the extractors:
-- a finished upgrade's zone first, then home, then the nearest; every tier 1 before a tier 2. True: decided here.
-- (Module globals, not locals: the step stands at Lua 5.0's 32 upvalues)
function R18(st)
    if not (st.L and st.L.r18Grow) then return nil end
    local E = import('/moho64ui/reforged/eco/eco.lua')
    local G = E.Module('grow')
    return (G and G.On(st)) and G or nil
end

-- [r25] one more second in eco/grow.lua's minute line under this name
function Count25(st, name)
    local M = st.eco and st.eco.grow and st.eco.grow.minute
    if M then M[name] = (M[name] or 0) + 1 end
end

-- [r25] while the small map's rules come first: may the calculator be asked all the same? With r25Loan, when its gate
-- (eco/grow.lua Gate25) is open; else the second is counted
function First25(st)
    local G = R18(st)
    if not G then return false end
    local gate = st.L.r25Loan and rawget(G, 'Gate25')
    if gate and gate(st) then return true end
    Count25(st, 'first')
    return false
end

function R18Decide(st, A, U, list, pick, start)
    local G = R18(st)
    if not G then return false end
    local tick = Tick(st)
    local running, spent, ourT2, ourT3 = 0, 0, 0, 0
    for _, c in ipairs(list) do
        if c.upgrading then running, spent = running + 1, spent + UnitsOf(c.tech) end
        if c.tech == 2 then ourT2 = ourT2 + 1 elseif c.tech >= 3 then ourT3 = ourT3 + 1 end
    end
    local maxFrom = math.min(2, ((st.L.maxTech or 3) - 1))
    U.budget, U.maxFrom, U.ourT2, U.ourT3 = 0, maxFrom, ourT2, ourT3
    U.running = running   -- [r25] (eco/grow.lua's loan asks for it in the loop)
    local starts = 0
    -- (round 40, r40Pay: the step that earns the most for its cost, by how long an extractor lives there; eco/payback.lua)
    local Pay = st.L.r40Pay and import('/moho64ui/reforged/eco/payback.lua')
    local Ok = Pay and function(c) return Eligible(st, A, U, c, maxFrom) and Safe(st, A, U, c) end
    local only = nil
    if Pay and U.no40 and tick < U.no40 then only = 1 end
    while starts < G.K.starts do
        local c, chain, value = nil, nil, 0
        if Pay then
            c, value = Pay.Pick(st, list, maxFrom, Ok, only)
            if c and Pay.StoreFirst(st, value) then break end
        end
        for from = 1, Pay and 0 or maxFrom do
            if not c then
                for _, ch in ipairs(U.chains) do
                    if not c and not ch.used and ch.untilTick >= tick then
                        c = pick(st, A, U, list, from, ch.zone)
                        if c and c.tech ~= from then c = nil end
                        if c then chain = ch end
                    end
                end
                if not c then c = pick(st, A, U, list, from, 'home') end
                if c and c.tech ~= from then c = nil end
                if not c then c = pick(st, A, U, list, from, nil) end
            end
        end
        if not c then
            -- [r25] (counted: a tier 1 extractor could go up and none is safe)
            if starts == 0 then
                for _, m in ipairs(list) do
                    if m.tech == 1 and Eligible(st, A, U, m, maxFrom) then
                        Count25(st, 'unsafe')
                        break
                    end
                end
            end
            break
        end
        local bp = GetUnitBlueprintByName(c.uid)
        local br = (bp and bp.Economy and bp.Economy.BuildRate) or 10
        local ok, pred, job, how, need = G.MayStart(st, A, 'up', c.up, br, c.uid, Pay and c.m or c.u)
        if Pay then
            st.eco.pay.upRefused = not ok
            -- (a step from tier 2 that asks more than all the steps may have, or energy that is not there: one from tier 1 meanwhile)
            if not ok and c.tech >= 2 and not only and (pred == 'energy' or (pred == 'share' and job and job.m > 0.8 * G.MostNow(st, job.ticks))) then
                U.no40 = tick + 300
                only = 1
            elseif not ok then
                break
            end
        elseif not ok then
            break
        end
        if ok then
        if Pay then Pay.Began(st, c) end
        start(st, A, U, c, chain and 'chain' or 'budget')
        G.Started(st, 'up', c.m, job, pred, how, need, c.uid .. '>' .. c.up)
        if chain then chain.used = true end
        running, spent = running + 1, spent + UnitsOf(c.tech)
        starts = starts + 1
        end
    end
    local keep = {}
    for _, ch in ipairs(U.chains) do
        if not ch.used and ch.untilTick >= tick then table.insert(keep, ch) end
    end
    U.chains = keep
    U.running, U.units = running, spent
    U.reserve, U.reserveDraw, U.reserveOpen = nil, nil, nil
    return true
end

local function Decide(st, A, U, list, byKey)
    local tick = Tick(st)
    -- (round 15 M, P2, r15Small: on a small map no extractor goes up while its rules come first, ai.lua R15MFirst:
    -- dev2's SCMP_016 4242 sent extractors up from 4:59 with its army 232 to 795 from 4:00 to 7:00)
    if st.L and st.L.r15Small and st.r15m and st.r15m.first and not First25(st) then return end
    if st.L and st.L.r18Grow and R18Decide(st, A, U, list, Pick, Start) then return end
    -- (round 15 E: the live calculator, with its flag, from the hand-over)
    if st.L and st.L.ecoLive and LiveDecide(st, A, U, list, MaxFrom(st, A, 0, false)) then return end
    local eR, mR = st.energyRatio or 0, st.massRatio or 0
    local stored = st.brain:GetEconomyStored('MASS') or 0
    local netE = (st.energyIn or 0) - (st.energyAsk or 0)
    local power, stall = st.eco.power, st.eco.stall
    local running, spent, ourT2, ourT3 = 0, 0, 0, 0
    for _, c in ipairs(list) do
        if c.upgrading then running, spent = running + 1, spent + UnitsOf(c.tech) end
        if c.tech == 2 then ourT2 = ourT2 + 1 elseif c.tech >= 3 then ourT3 = ourT3 + 1 end
    end
    local energyShort
    if power and power.low ~= nil then
        energyShort = power.low or eR < K.energyGate
    else
        energyShort = eR < K.energyGate or netE < 0
    end
    local massStall
    if stall and stall.mass ~= nil then
        massStall = stall.mass and true or false
    else
        massStall = mR < K.stallRatio and (st.massAsk or 0) > (st.massIn or 0)
    end
    local inc = st.massInAvg or st.massIn or 0
    local target = Target(U, inc, running, ourT3, energyShort, massStall)
    local maxFrom, bestFT = MaxFrom(st, A, stored, eR >= K.bankEnergy and not energyShort)
    -- ([r17-2a] r17Tech: the level's t2At / t3MexAt / mexUpAt are in MaxFrom)
    -- (round 8, E2: from 6:00 a share of the income is the upgrades', and T1 extractors may go up with no T2 factory)
    local e2 = st.L and st.L.eco_e2
    local reserveOn = e2 and tick >= K.e2ReserveFrom
    -- (round 13, B: from the plan's hand-over the upgrades' share, and T2 to T3 from r13T3From)
    local r13 = st.L and st.L.r13Spend and not (st.eco.plan and st.eco.plan.active)
    local share = K.e2ReserveShare
    if r13 then
        reserveOn, share = true, K.r13Share
        if tick >= K.r13T3From and maxFrom < 2 then maxFrom = 2 end
    end
    if reserveOn and maxFrom < 1 then maxFrom = 1 end
    -- (round 13, B: by count alone, P1's timings)
    if r13 then
        R13Decide(st, A, U, list, byKey, maxFrom)
        return
    end
    U.budget, U.maxFrom, U.ourT2, U.ourT3 = target, maxFrom, ourT2, ourT3
    local drawn = 0
    if eR >= K.energyGate then
        -- 0. (E2) the first T2 extractor begun by 6:00: from 5:00 while the mass is not stalling, from 6:00 whatever
        -- the mass; energy permitting; home first
        if e2 and not U.everUp and running == 0 and ourT2 + ourT3 == 0 and not U.issued[1] and tick >= K.e2FirstFrom
            and (not massStall or tick >= K.e2FirstBy) then
            local c = Pick(st, A, U, list, 1, 'home') or Pick(st, A, U, list, 1, nil)
            if c and EnergyGate(st, A, c, drawn) then
                drawn = drawn + Start(st, A, U, c, 'forced')
                running, spent = running + 1, spent + UnitsOf(c.tech)
                U.forcedTick = tick
            end
        end
        -- 0b. (round 10, E1c) from 6:00, T2 extractors the most behind the reference line (ties count): one T1
        -- extractor up, home first, energy permitting (this gate and EnergyGate), at most one every K.e1cEvery ticks
        local E1 = st.L and st.L.eco_e1c and st.eco.e1c
        if E1 and E1.short and E1.cnt and tick >= K.e1cFrom and tick - (U.e1cTick or -99999) >= K.e1cEvery then
            local s = E1.short.t2mex or 0
            if s > 0 and s >= (E1.maxShort or 0) - 0.000001 then
                local c = Pick(st, A, U, list, 1, 'home') or Pick(st, A, U, list, 1, nil)
                if c and EnergyGate(st, A, c, drawn) then
                    drawn = drawn + Start(st, A, U, c, 'e1c')
                    running, spent = running + 1, spent + UnitsOf(c.tech)
                    U.e1cTick = tick
                    E1.cnt.t2mex = E1.cnt.t2mex + 1
                end
            end
        end
        -- 1. with a T2 factory, the home zone always keeps one extractor going up, if safe
        if bestFT >= 2 and maxFrom >= 1 and not massStall then
            local busy = false
            for _, c in ipairs(list) do
                if c.upgrading and InZone(c, 'home') then
                    busy = true
                    break
                end
            end
            if not busy then
                local c = Pick(st, A, U, list, maxFrom, 'home')
                if c and EnergyGate(st, A, c, drawn) then
                    drawn = drawn + Start(st, A, U, c, 'home')
                    running, spent = running + 1, spent + UnitsOf(c.tech)
                end
            end
        end
        -- 2. the due checks of new T1 extractors
        local e, tc = RunTimers(st, A, U, byKey, drawn, spent < target or mR >= K.timerStore, massStall)
        if tc then
            drawn = drawn + e
            running, spent = running + 1, spent + UnitsOf(tc.tech)
        end
        -- 3. the budget, a finished upgrade's zone first; then extra ones while the economy is spare
        local timeOk = tick >= K.earlyTick or inc >= K.earlyIncome or (stored >= K.earlyBank and mR >= K.earlyBankRatio)
        if timeOk and maxFrom >= 1 then
            -- (E2: past the budget, starts on the reserve while the running upgrades draw less mass than it)
            local drawM, reserve = 0, 0
            if reserveOn then
                reserve = share * inc
                for _, c in ipairs(list) do
                    if c.upgrading then drawM = drawM + Draw(A, c.uid).m end
                end
            end
            local starts = 0
            while starts < K.maxBudgetStarts and (spent < target or (reserveOn and drawM < reserve)) do
                local c, chain = nil, nil
                for _, ch in ipairs(U.chains) do
                    if not c and not ch.used and ch.untilTick >= tick then
                        c = Pick(st, A, U, list, maxFrom, ch.zone)
                        if c then chain = ch end
                    end
                end
                if not c then c = Pick(st, A, U, list, maxFrom, nil) end
                if not c or not EnergyGate(st, A, c, drawn) then break end
                local why = chain and 'chain' or 'budget'
                if spent >= target then why = 'reserve' end
                drawn = drawn + Start(st, A, U, c, why)
                if reserveOn then drawM = drawM + Draw(A, c.uid).m end
                if chain then chain.used = true end
                running, spent = running + 1, spent + UnitsOf(c.tech)
                starts = starts + 1
            end
            if spent >= target and not massStall then
                local early = tick < K.earlyTick and inc < K.spareEarlyIncome
                if Spare(st, U, early) then
                    local c = Pick(st, A, U, list, maxFrom, nil)
                    if c and EnergyGate(st, A, c, drawn) then
                        drawn = drawn + Start(st, A, U, c, 'extra')
                        running, spent = running + 1, spent + UnitsOf(c.tech)
                    end
                end
            end
        end
    end
    local keep = {}
    for _, ch in ipairs(U.chains) do
        if not ch.used and ch.untilTick >= tick then table.insert(keep, ch) end
    end
    U.chains = keep
    U.running, U.units = running, spent
    -- (E2: the reserve as it stands, for the status line and for eco/factories.lua, which builds no float factory
    -- while the upgrades could use more of it: room in it, the energy store high enough, an extractor to go up)
    if reserveOn then
        local drawM = 0
        for _, c in ipairs(list) do
            if c.upgrading then drawM = drawM + Draw(A, c.uid).m end
        end
        U.reserve, U.reserveDraw = share * inc, drawM
        U.reserveOpen = (drawM < U.reserve and eR >= K.energyGate and Pick(st, A, U, list, maxFrom, nil) ~= nil) and true or false
    elseif U.reserve then
        U.reserve, U.reserveDraw, U.reserveOpen = nil, nil, nil
    end
end

local function Status(st, A, U)
    local tick = Tick(st)
    if tick - U.logTick < K.logTicks then return end
    U.logTick = tick
    local M = U.minute
    local text = string.format('running %d (%.1f units), budget %.1f, tiers that may go up <= %d; started %d this minute '
        .. '(budget %d, chain %d, extra %d, timer %d, home %d); finished %d, cancelled %d, lost %d, refused %d; '
        .. 'ours T2 %d T3 %d, seen enemy T2 %d T3 %d; timers waiting %d, storage plans %d',
        U.running, U.units, U.budget, math.max(0, U.maxFrom or 0),
        M.budget + M.chain + M.extra + M.timer + M.home + (M.forced or 0) + (M.reserve or 0) + (M.e1c or 0), M.budget, M.chain, M.extra,
        M.timer, M.home,
        M.done, M.cancelled, M.lost, M.failed, U.ourT2, U.ourT3, U.enemyT2, U.enemyT3, table.getn(U.timers), M.plans)
    -- (round 8, E2: the reserve and the forced first T2 extractor, only with the flag on)
    if st.L and st.L.eco_e2 then
        local first = 'not yet'
        if U.firstUpTick then
            first = string.format('%d:%02d', math.floor(U.firstUpTick / 600), math.mod(math.floor(U.firstUpTick / 10), 60))
            -- (forced: the forced order went in at most a few seconds before the upgrade was seen under way)
            local forced = U.forcedTick and U.firstUpTick >= U.forcedTick and U.firstUpTick - U.forcedTick <= K.issueGrace + K.stepTicks
            if forced then first = first .. ' (forced)' else first = first .. ' (own rules)' end
        end
        text = text .. string.format('; e2: reserve %.1f mass/s, drawn %.1f, open %s, started on it %d, forced %d; first T2 extractor begun %s',
            U.reserve or 0, U.reserveDraw or 0, U.reserveOpen and 'yes' or 'no', M.reserve or 0, M.forced or 0, first)
    end
    if A.Log then
        A.Log(st, 'upgrades', text)
    else
        LOG(string.format('Reforged eco upgrades army %d: %s', st.index or 0, text))
    end
    U.minute = NewMinute()
end

-- ---------------------------------------------------------------------------------------------------------------
-- mass storage

-- the storage blueprint (asked of one of our engineers, or the commander; again in 30 s while none can)
local function StorageId(st, A, U)
    if U.storageId then return U.storageId end
    local tick = Tick(st)
    if tick - U.storageIdTick < 300 then return nil end
    U.storageIdTick = tick
    local builder, bestId
    for _, e in ipairs(st.engineers or {}) do
        if not A.Gone(e) and e:GetFractionComplete() >= 1 then
            local id = tonumber(tostring(e:GetEntityId())) or 0
            if not bestId or id < bestId then builder, bestId = e, id end
        end
    end
    if not builder and st.acu and not A.Gone(st.acu) then builder = st.acu end
    if not builder then return nil end
    U.storageId = A.Best(st, builder, 'storage')
    return U.storageId
end

-- our (or an ally's) mass storage standing exactly there, finished or not
local function StorageAt(st, A, x, z)
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(st.cats.storage, A.Ground(x, z), 1.5, 'Ally') or {}) do
        if not A.Gone(u) then
            local ux, uz = A.PosOf(u)
            if math.abs(ux - x) < 1 and math.abs(uz - z) < 1 then return u end
        end
    end
    return nil
end

-- the output of the zone's extractors a storage at (x, z) would touch (sides and corners), and how many; 0 unless one
-- of them is T2 or T3
local function Touching(A, mexes, x, z, ssize)
    local score, count, high = 0, 0, false
    for _, c in ipairs(mexes) do
        if not A.Gone(c.m) then
            local h = (A.Fact(c.uid).size + ssize) / 2
            local dx, dz = math.abs(c.x - x), math.abs(c.z - z)
            if dx <= h + 0.25 and dz <= h + 0.25 and (dx >= h - 0.25 or dz >= h - 0.25) then
                score, count = score + MassOut(A, c.uid), count + 1
                if c.tech >= 2 then high = true end
            end
        end
    end
    if not high then return 0, 0 end
    return score, count
end

-- can a storage go exactly there: on the map, not over a mass point, not over a reserved build, and the engine agrees
-- (A.Free keeps every building 3 off the mass points, which is just where storage belongs)
local function Fits(st, A, sid, x, z, ssize)
    if x < 8 or z < 8 or x > (st.mapW or 0) - 8 or z > (st.mapH or 0) - 8 then return false end
    -- (P4, with ecoLive: nothing new inside their remembered artillery or missile reach outside our cover, P3's InReach)
    if st.L and st.L.ecoLive then
        local Lv = Live()
        if Lv and Lv.InTheirReach and Lv.InTheirReach(st, x, z) then return false end
    end
    local half = (ssize + 2) / 2 - 0.01
    local spots = A.Spots and A.Spots()
    for _, s in ipairs(spots and spots.mass or {}) do
        local sx, sz = s.x or s[1], s.z or s[2]
        if sx and sz and math.abs(sx - x) < half and math.abs(sz - z) < half then return false end
    end
    for _, r in ipairs(st.reserved or {}) do
        if r.x and r.z and r.size then
            local gap = (ssize + r.size) / 2 - 0.01
            if math.abs(x - r.x) < gap and math.abs(z - r.z) < gap then return false end
        end
    end
    if not st.brain:CanBuildStructureAt(sid, A.Ground(x, z)) then return false end
    -- ([r17-2b] r17AdjGuard: none of our land units on the place or within a step of it, ai.lua's R17Clear; the
    -- army's units waiting by an extractor kept its storage from being begun. Counted by PlanStorage)
    if st.L and st.L.r17AdjGuard and A.R17Clear and not A.R17Clear(st, x, z, ssize) then
        st.r17GStoreRef = true
        return false
    end
    return true
end

-- the free place beside the zone's T2/T3 extractors that touches the most extractor output (ties: nearer home, then
-- the place's key)
local function PlanStorage(st, A, U, zone, s, sid)
    local ssize = A.Fact(sid).size
    local seen = {}
    local best, bestScore, bestCount, bestD, bestKey
    st.r17GStoreRef = nil
    for _, c in ipairs(s.mexes) do
        if c.tech >= 2 and not A.Gone(c.m) then
            local h = (A.Fact(c.uid).size + ssize) / 2
            for _, off in ipairs(kOffsets) do
                local x, z = c.x + off[1] * h, c.z + off[2] * h
                local key = Key(x, z)
                if not seen[key] then
                    seen[key] = true
                    local score, count = Touching(A, s.mexes, x, z, ssize)
                    if score > 0 then
                        local d = A.Dist(x, z, st.x or 0, st.z or 0)
                        local better = not bestScore or score > bestScore
                            or (score == bestScore and (d < bestD or (d == bestD and key < bestKey)))
                        if better and Fits(st, A, sid, x, z, ssize) then
                            best, bestScore, bestCount, bestD, bestKey = { x = x, z = z }, score, count, d, key
                        end
                    end
                end
            end
        end
    end
    -- ([r17-2b] r17AdjGuard's count: a plan where a better place was refused for our units on it)
    if st.r17GStoreRef then
        st.r17GStore = (st.r17GStore or 0) + 1
        st.r17GStoreRef = nil
    end
    if not best then return nil end
    best.key = 'up:' .. tostring(zone.id) .. ':storage:' .. bestKey
    best.tick = Tick(st)
    best.count = bestCount
    return best
end

local function StorageRecord(zone, plan)
    local x, z = plan.x, plan.z
    local bp = math.max(K.storageBpMin, math.min(K.storageBpMax, 5 * (1 + (plan.count or 1))))
    return {
        key = plan.key, priority = K.prioStorage, zone = zone, bp = bp, minTech = 1, x = x, z = z,
        maxEngineers = math.ceil(bp / 5),
        Start = function(st, A, eng)
            if A.Gone(eng) then return false end
            local there = StorageAt(st, A, x, z)
            if there then
                if there:GetFractionComplete() >= 1 then return false end
                -- (finish first: help the part-built one)
                IssueClearCommands({ eng })
                IssueRepair({ eng }, there)
                eng.ReforgedJob = { kind = 'storage', tick = Tick(st), x = x, z = z }
                return true
            end
            local id = A.Best(st, eng, 'storage')
            if not id then return false end
            if not st.brain:CanBuildStructureAt(id, A.Ground(x, z)) then
                plan.bad = true
                return false
            end
            return A.Build(st, eng, 'storage', id, x, z, K.storageHold) and true or false
        end,
        Done = function(st, A, eng)
            if plan.bad then return true end
            local there = StorageAt(st, A, x, z)
            return (there and there:GetFractionComplete() >= 1) and true or false
        end,
    }
end

-- one storage job a zone at a time: around T2/T3 extractors once the zone has no T1 left, or a T3, or 4+ T2
local function StorageJob(st, A, U, zone, s, out)
    -- (round 40, r40Store: the places chosen over all zones at once, eco/payback.lua)
    if st.L.r40Store and R18(st) then return end
    -- (round 13, B: a zone's storage from its first finished T2)
    local r13 = st.L and st.L.r13Spend and not (st.eco.plan and st.eco.plan.active)
    -- (round 15 E: the live calculator's the same, and in a mass stall too: its budgets keep the store at 0)
    local live = st.L and st.L.ecoLive and not (st.eco.plan and st.eco.plan.active)
    if live then r13 = true end
    if not ((s.t1 == 0 and s.t2 + s.t3 > 0) or s.t3 > 0 or s.t2 >= K.storageT2 or (r13 and s.t2 > 0)) then return end
    -- (round 15 E: a zone with two T2/T3 extractors at least, where a storage may touch both)
    if live and s.t2 + s.t3 < K.liveStorageMin then return end
    if zone.enemyCombat then return end
    local stall = st.eco and st.eco.stall
    if stall and stall.mass and not live then return end
    -- (round 15 E: a storage is the extractor class's: only with room in its budget and the army fed)
    if live then
        local Lv = Live()
        local G = R18(st)
        if G then
            if not G.Room(st, K.liveStorageDraw) then return end
        elseif not (Lv and Lv.Room and Lv.Room(st, 'up', K.liveStorageDraw)) then return end
    end
    local sid = StorageId(st, A, U)
    if not sid then return end
    local tick = Tick(st)
    local plan = U.plans[zone.id]
    if plan then
        local there = StorageAt(st, A, plan.x, plan.z)
        if there then
            if there:GetFractionComplete() >= 1 then plan = nil end   -- (built: the next place)
        elseif plan.bad or tick - plan.tick > K.storagePlan
            or not st.brain:CanBuildStructureAt(sid, A.Ground(plan.x, plan.z)) then
            plan = nil
        end
        U.plans[zone.id] = plan
    end
    if not plan then
        if tick - (U.planTick[zone.id] or -9999) < K.storageReplan then return end
        U.planTick[zone.id] = tick
        plan = PlanStorage(st, A, U, zone, s, sid)
        if not plan then return end
        U.plans[zone.id] = plan
        U.minute.plans = U.minute.plans + 1
    end
    table.insert(out, StorageRecord(zone, plan))
end

-- ---------------------------------------------------------------------------------------------------------------
-- helpers on the running upgrades

local function HelperCount(st, U)
    local eR = st.energyRatio or 0
    local stall = st.eco and st.eco.stall
    if (stall and stall.energy) or eR < K.noHelpStore then return 0 end
    local power = st.eco and st.eco.power
    local n = K.helpers
    if (U.running or 0) >= K.helpersRichRunning and eR >= K.helpersRichStore then n = K.helpersRich end
    if (power and power.low) or eR < K.lowPowerStore then n = math.min(n, K.helpersLow) end
    if (st.massRatio or 0) >= K.pileRatio then n = math.min(n, K.helpersPile) end
    -- (round 13, B: P1's two a running upgrade)
    if st.L and st.L.r13Spend and not (st.eco.plan and st.eco.plan.active) then n = K.r13Helpers end
    -- (round 15 E: liveHelpers a running upgrade while power is fine)
    if st.L and st.L.ecoLive and not (st.eco.plan and st.eco.plan.active) and not (power and power.low) then n = K.liveHelpers end
    -- (none while the army is short of its floor: the helpers' mass goes back to the factories)
    if st.L and st.L.ecoLive and not (st.eco.plan and st.eco.plan.active) and st.eco.live and st.eco.live.unitsShort then n = 0 end
    if st.L and st.L.r18Grow and R18(st) then n = R18(st).K.helpers end
    return n
end

local function HelpJob(zone, c, n)
    local mex = c.m
    return {
        key = 'up:' .. tostring(zone.id) .. ':help:' .. c.sid,
        priority = K.prioHelp, zone = zone, bp = 5 * n, minTech = 1, x = c.x, z = c.z, maxEngineers = n,
        Start = function(st, A, eng)
            if A.Gone(eng) or A.Gone(mex) or not mex:IsUnitState('Upgrading') then return false end
            IssueClearCommands({ eng })
            IssueGuard({ eng }, mex)
            eng.ReforgedJob = { kind = 'help', tick = Tick(st), target = mex }
            return true
        end,
        Done = function(st, A, eng)
            if A.Gone(mex) then return true end
            return not mex:IsUnitState('Upgrading')
        end,
    }
end

-- ---------------------------------------------------------------------------------------------------------------
-- the module's two calls

-- (round 40) eco/payback.lua's step, with what it needs of this file
H40 = { Fits = Fits, StorageAt = StorageAt, StorageId = StorageId, MassOut = MassOut }
function Pay40(st, A, U, list)
    import('/moho64ui/reforged/eco/payback.lua').Step(st, A, U, list, H40, function(c) return Safe(st, A, U, c) end)
end

function Step(st, A)
    if not st or not A or not st.brain or not On(st) then return end
    local U = State(st)
    local tick = Tick(st)
    if tick - U.lastTick < K.stepTicks then return end
    U.lastTick = tick
    ZoneMap(st, U)
    Reading(st, U)
    local list, byKey = OurMexes(st, A, U)
    Track(st, A, U, list, byKey)
    ScanEnemy(st, A, U, list)
    Schedule(st, A, U, list)
    Summaries(U, list)
    if (st.L.r40Pay or st.L.r40Store) and R18(st) then Pay40(st, A, U, list) end
    Decide(st, A, U, list, byKey)
    Status(st, A, U)
end

function Jobs(st, A, zone, out)
    if not st or not A or not zone or not out or not On(st) then return end
    -- (round 15 E: eco/live.lua's jobs (help on factory steps; with ecoHold, eco/hold.lua's rebuilds and guards), in
    -- every zone, also one with no extractor of ours left)
    if st.L.ecoLive then
        local Lv = Live()
        if Lv and Lv.Jobs then Lv.Jobs(st, A, zone, out) end
    end
    local U = st.eco and st.eco.upgrades
    if not U or not U.zoneSum or zone.id == nil then return end
    if st.L.r40Store and R18(st) then import('/moho64ui/reforged/eco/payback.lua').Jobs(st, A, zone, out, H40) end
    local s = U.zoneSum[zone.id]
    if not s then return end
    local n = HelperCount(st, U)
    if n > 0 then
        for _, c in ipairs(s.ups) do
            if not A.Gone(c.m) and c.m:IsUnitState('Upgrading') and not c.m:IsPaused() then
                -- (round 16: the one T2 to T3 at a time gets liveT3Helpers)
                local rec = HelpJob(zone, c, (st.L.r16Split and c.tech >= 2) and math.max(n, K.liveT3Helpers) or n)
                -- (round 15 E: the live calculator's helpers come after power, extractors and the reclaim floor)
                if st.L.ecoLive and not (st.eco.plan and st.eco.plan.active) then rec.priority = K.livePrioHelp end
                table.insert(out, rec)
            end
        end
    end
    StorageJob(st, A, U, zone, s, out)
end
