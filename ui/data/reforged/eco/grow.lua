-- Reforged AI, round 18 (2026-12-28; flag st.L.r18Grow, Advanced and Extreme): growing by its own numbers. Ours, written for
-- this project. The idea: scale as high as its own economy allows, rather than follow what the enemy does; always keep a small
-- buffer; and start an upgrade the income alone would not pay for, when what the engineers are reclaiming is likely to cover
-- it: a judged risk that has to come out right nearly every time.
--
-- What it does, once a second:
--   Reclaim   every engineer of ours on a reclaim order by itself: what it took in over the last K.window ticks (its own
--             average, its walks in it), and its queued orders played forward (the engine's ReforgedFast.ReclaimAhead: the walk, then
--             the work). Added up they are the reclaim ahead, second by second. An engineer lost is out of the sum at once.
--   Books     what our units really make and ask (ReforgedFast.EcoUnits: adjacency, the commander's and support commanders'
--             upgrades, fabricators, the Paragon), the builds under way with what they will add. The commitments (upgrades,
--             factory steps, power, extractors, storages) apart from what can wait (units, new factories, defences).
--   Valve     what can wait is held while the commitments and the buffer need the mass: units first in line to stop,
--             never an upgrade that has begun. It comes back the moment there is room.
--   MayStart  "may this upgrade begin now?": the forecast to its end with the buffer kept, three ways: without any reclaim
--             (it holds: SURE), with the reclaim ahead at the trust it has earned (it holds: a BET; need = the share of the
--             expected reclaim it takes to come out right), else no. The trust: how much of what was foretold came in, from
--             the checks of this game and K.odds (measured in the lab).
--   Follow    every start to its end: the seconds the mass ran dry while it ran. A bet is right with none (K.dryTol).
-- The calls (upgrades.lua, factories.lua, live.lua, power.lua, stall.lua and ai.lua read them behind the flag):
--   On(st)   Step(st, A)   MayStart(...)   Started(...)   EnergyWant(st)   Threat(st)   MayUnit(st)   EngineersWant(st)
--   FactoryWant(st, land, air)   Army share: ArmyShare(st)
-- State: st.eco.grow. Lua 5.0; no dice, no clock; sums in the engine's unit order.

K = {
    window = 200,            -- an engineer's own average over 20 s
    aheadEvery = 30,         -- its orders played forward every 3 s ...
    buckets = 18, bucketT = 100,   -- ... 180 s ahead in tens
    items = 16,              -- ... its next 16 orders
    lost = 50,               -- off the reclaim this long: out of the sum
    -- (measured 2026-12-28 on the risk bench, 970 looks 90 s ahead: the orders played forward tell far more than the
    -- averages, 0.79 against 0.41 and 0.27) the shares of what the orders foretell: the item under work, the items after
    -- it; and the going on: a share of the army's last minute, and so much a second for each engineer at work
    dNow = 0.8, dLater = 0.45, dNaive = 0.18, dWork = 1.6,
    -- how much of the expected comes in, by who is at it: { reclaimers at least, at work at least, the share that came in
    -- (or more) in 90, 80, 70 and 50 of a hundred looks }
    odds = { { 20, 1, 0.79, 1.02, 1.27, 1.47 }, { 1, 3, 0.59, 0.84, 1.00, 1.32 }, { 1, 1, 0.38, 0.62, 0.78, 1.15 }, { 0, 0, 0.10, 0.26, 0.58, 1.26 } },
    risk = 0.9,              -- a bet is placed when it comes out right this often or more
    checks = 12,             -- this game's own word: its last twelve checks (every checkEvery ticks, checkT ahead)
    checkEvery = 150, checkT = 600,
    -- the buffer: seconds of income kept in the store (at least bufMin mass, at most bufShare of the store)
    bufSecs = 3, bufMin = 40, bufShare = 0.25,
    dryTol = 2,              -- seconds dry that still count as right
    -- the shares: what the units may draw of the income (Threat raises it)
    army = 0.35, armyLow = 0.3, armyHigh = 0.6,
    armyFloor = 0.7,         -- this much of the units' share is theirs whatever the upgrades ask, from armyFrom on
    armyFrom = 2400, armyFull = 6000,
    engFirst = 16,           -- so many engineers before a factory's turn is the units' ...
    engClose = 6,            -- ... this many with the enemy's start close by, or his army seen well over ours
    closeFar = 450, closeNear = 220, closeFrom = 900, closeFull = 3000, closeMore = 0.15,   -- (Close: the units' share by the way to the enemy)
    upEng = 14, upBy = 4200, -- no extractor goes up before so many engineers stand, or this tick
    lowE = 0.2,              -- an upgrade leaves this much of the energy store
    facPer = 9, facMax = 10, facPer2 = 20,   -- land factories: one per so much income before the T2 HQ, and after it
    airFrom = 45,            -- the first air factory from this income
    powerRich = 0.8,         -- (this share while mass piles up and the energy is short)
    powerAsk = 0.4,          -- generators under way ask at most this share of the energy income (eco/power.lua)
    hqStore = 0.3, hqPart = 0.22,   -- the first T2 and T3 land factory: begun with this much of the cost in the store, or asking this part of the income at most
    engIdle = 8,             -- so many engineers may be out for reclaim without any at work before no more are made
    engPer = 1.0, engLeast = 3, engMin = 2.5, engCap = 110,
    perFactory = 4.5,        -- what a tier-1 land factory spends a second
    late = 1.3,              -- a job foretold to take over this many times its own time is refused
    mexShare = 0.65, recShare = 0.2, recFrom = 8,   -- (of the engineers: at most on extractors, at least on reclaim, from this many)
    defShare = 0.08,         -- the defences' share of what is spent (ai.lua R13Share)
    openE = 0.33,
    fac2At = 1800,           -- (3:00: no second factory before, while the store is under 60%)
    -- (round 19, r19Open: nothing lies idle in the opening. Measured against M28 on 007, 012 and 016: the same to 2:00, then 2, 3, 6
    -- and 10 factories of its at 3:00 to 6:00 against 1, 2, 4 and 6, our store 45 to 65% full; 12 engineers at 4:00 against 5)
    fac2Open = 1000, facPerOpen = 6, facOpenMax = 12, idle1 = 0.3, idle2 = 0.55, openUntil = 6000,
    engFrom = 1200, engEvery = 200, engOpen = 6,
    starts = 3,              -- begun in one step at most
    facPrio = 16,            -- the board's priority of a factory that is wanted
    helpers = 0,             -- engineers helping an extractor's upgrade
    t2At = 22, t2By = 4200, t3At = 55, t2Per = 30, t2Max = 16,   -- the factories' steps: the income for the first T2, the clock; the T3; T2 land per income
    tau = 5,                 -- the valve: the store over the buffer is spent over this many seconds
    energyPerMass = 6.6,     -- what an upgrade asks of energy for a mass (T1 to T2 6.0, T2 to T3 6.9)
    energyLead = 1.15,       -- the energy ahead of the need by this
    growMin = 1.15, growMax = 2,   -- what is asked will have grown by the time a generator begun now stands: as it grew in the last minute
    logTicks = 600,
    -- (round 19, r19Outlet: the income becomes a modern army; the parts below, Out)
    oFrom = 4800,            -- T1 land factories go up from 8:00 on (once the first T2 one stands)
    oFromInc = 75,           -- ... and nothing of all this before the income was once so high
    oDraw = { 4.5, 9, 18 },  -- what a land factory of tier 1, 2 and 3 spends a second
    oAhead = 1800,           -- the income foretold so far ahead: the last minute's growth goes on, at most oAheadMax times
    oAheadMax = 1.6,
    oPer = 15, oPerFrom = 60,   -- T2+ land factories: one per so much income at least, from this income
    oStore = 90,             -- the store over twice the buffer is to be spent in this many seconds
    oMost = 24,              -- T2+ land factories by the steps
    oUp = { 60, 120, 200 },  -- two, three and four steps at once from these incomes; one more with the store over oUpStore
    oUpStore = 0.6,
    oKeep1 = 6, oKeep0 = 10, -- two T1 land factories stay until so many T2+ stand, then one, then none
    oHQ = 3, oHQInc = 75,   -- the T3 HQ step with so many T2 land factories (one fewer from oHQInc): the others go on making units
    oThird = 6,              -- so many T2+ first, then every other step makes a T3 support factory
    oT1Stop = 3,             -- T1 factories make no tanks with so many T2+ standing (the store under 70%)
    oCap = 0.85, oCapHard = 0.93,   -- the unit cap: no T1 units, storages and more engineers over the first; the old T1 units go over the second
    oCapEng = 45,            -- ... but for so many engineers
    oExpStore = 0.6, oExpMass = 8000, oExpInc = 250,   -- an experimental begins with the store this full, or this much in it, and this income
    oRich = 0.5, oRichMass = 5000,   -- the store that keeps T3 engineers and spare hands at the experimentals and factories
    oUnitBufs = 6, oUnitMass = 1500,   -- units are begun with so many buffers (and this much) in the store: 70% of a store of 67,000 came never
    oLate = 0.2, oLateFrom = 10800, oLateFull = 15600,   -- ... and so much more from 18:00 on, in full at 26:00: an extractor's last step begun
                             -- after that pays back when the store is full anyway (130,000 to 440,000 lost there by 40:00)
    oLow = 0.22, oLowFrom = 6000, oLowUntil = 9000,   -- the units' share with no enemy about until then (0.3: made 6% and 10% less at 15:00 on two maps of three, the army the same)
    oExpPrio = 14.5,         -- ... before the T3 engineers' other jobs (at 42 none came to it in Oa1 with the store full from 31:00)
    oOneBook = true,         -- a support factory's step comes off the units' firm part of the income (Step): one account, not two
    oCredit = 0.5,           -- T1 factories make tanks when the units' account stands over this part of its most: the T2+ ones cannot spend it
    oExpOne = true,          -- one experimental at a time (B01 and Owb1 had up to four unfinished ones, 112,000 mass, none stood at 40:00)
    oExpRoom = true, oExpWait = 900,   -- at the unit cap the factories leave a place to an experimental whose builder stands ready, so long at most
    oTopPer = 60, oTopMax = 12,   -- T3 engineers with the store half full: one per so much income (six times a T1 one's hands, a place each in the unit cap)
}

-- (round 23) the numbers of its steps, by the flag they belong to (ai.lua R23). K is one table for every army, and in a game
-- against ourselves one army may have a flag the other has not: so a step never writes into K, it asks N(st, name). A name
-- stands under one flag only
K23 = {
    r23Hop = { hopR = 90, hopTries = 3 },   -- the next point: within this, so many of the nearest tried
    r23T1 = {},
    r23Energy = {
        eFloor = 10, eFloorBig = 12,       -- energy made at least, for each mass of the extractors' income (and half the reclaim) ...
        eFloorAt = 80, eFloorTo = 100,     -- ... the first up to this income, the second from that one on, even between them ...
        eFloorFrom = 100,                  -- ... from this much energy on (the first hydro)
        eStopTick = 3000, eStopStore = 0.95, eStopOver = 1.25,   -- from here on nothing new over this store and so many times what is asked
        eKeep = 400,                       -- two tier-2 engineers and this much energy: the job stays while anything is under way
        eHelp = 12, eHelpLow = 4, eHelpDry = 0.10,   -- hands on one big generator under way; with the store under this
    },
    r23Hands = {
        handsUntil = 3000,                     -- the shares below until 5:00
        handsPow = 0.3, handsPowLow = 0.45,    -- of the engineers: on power at most, and with the energy store under 10%
        handsMex = 0.45,                       -- on extractors before the factories are served
        handsE = 10,                           -- power before the extractors while the energy made is under so much for each mass
    },
    r23Hydro = { hyMin = 2, hyUntil = 3000 },   -- engineers on power at least while the first hydro is awaited, no later than this
    r23Open = {
        opHold = 1650,                     -- to here factories and chained points wait for the first hydro, and the small-map factory clock
        opFar = 90, opFarFrom = 3000,      -- no hydro farther from home than this before this tick
        opHost = 40,                       -- the commander's generators within this of the first factory ...
        opOut = 30, opClose = 0.5,         -- ... or beside the hydro when it is this far out, with the enemy's start this little close and nobody about:
        opEnd = 3600, opStore = 0.2,       -- then his opening lasts to here while the store is over this
    },
    r23Share = {},
    r23Fac = {},
    r23Field = {},
    r23Place = { plWait = 200, plSpeed = 1.2, plBad = 1800 },   -- a builder's way to a generator's place: ticks, and world units a second; the place left alone so long
    r23Turn = { tuLess = 0.5 },            -- engineers under this share of those wanted
}
K23Flags = { 'r23Hop', 'r23T1', 'r23Energy', 'r23Hands', 'r23Hydro', 'r23Open', 'r23Share', 'r23Fac', 'r23Field', 'r23Place', 'r23Turn' }

-- the number for this army: K23's when it plays with the flag the number belongs to, else K's (nil for a new one).
-- (TEST ONLY: a test game's r23K = { name = number } goes before K23's, for this army alone and only with the flag on)
function N(st, name)
    local L = st.L
    for i = 1, table.getn(K23Flags) do
        local flag = K23Flags[i]
        local v = K23[flag][name]
        if v ~= nil then
            if not (L and L[flag]) then return K[name] end
            if L.r23K and L.r23K[name] ~= nil then return L.r23K[name] end
            return v
        end
    end
    return K[name]
end

-- [r25] (round 25: small and poor maps, one enemy. The units' share of the income is lent to one upgrade at a time) its numbers. As
-- K23: never written into, a name once; a step asks N25(st, name)
K25 = {
    offAt = 60, onAt = 45,           -- no small economy any more from this income on, and again one under the other
    -- r25Loan
    loFrom = 2400, loFacs = 3, loArmy = 300, loKnown = 0.9, loThreat = 1,   -- the gate (Gate25): tick, land factories, our army, its part of theirs known
    loHands = 6, loBy = 3600, loEng = 14,   -- engineers before any upgrade; with the gate closed none before this tick, and to upBy not under so many
    loGrow = 0.7,                    -- their army grows by this part of our income ...
    loNeed = 0.8,                    -- ... and ours is to be this part of it when the upgrade ends
    loLeast = 0.15,                  -- the units keep this part of the income whatever the loan asks
    loSecs = 20,                     -- (the time left, at least, seconds)
    loRetry = 20,                    -- a refused loan asks again after so many ticks
    loOne = 25,                      -- no other extractor goes up beside a loan under this income
    loGrace = 50,                    -- (an upgrade ordered says so after a moment, ticks)
    -- r25Pause
    paNear = 0.5, paKnown = 0.6, paLooks = 3,          -- paused: near home over this part of ours, and ours under this part of theirs known
    paNearOn = 0.25, paKnownOn = 0.8, paMost = 900,    -- ... on again
    paBuf = 0.35, paUnits = 0.5, paMassLooks = 10,     -- the loan alone: the store under this part of the buffer, the units under this part of their firm share
    paBufOn = 60, paMassMost = 300,                    -- ... on again: so much over the buffer, or so long
    paDone = 0.85, paRest = 300,     -- not so near its end, nor so soon again
    waStep = 0.05, waMost = 0.15,    -- a loan the store could not carry makes the next dearer, one that went well cheaper
    -- r25Tech
    teWait = 600, teFresh = 100,     -- the extractors' loan waits so long for the first tier-2 land factory
    -- r25Hands
    haMost = 2, haLeast = 8, haSmooth = 0.04,
    haSmall = 1,                     -- (0: the small things at home are left alone, eco/reclaim.lua)
}
function N25(st, name)
    local own = st.L and st.L.r25K   -- (TEST ONLY: a test game's numbers for this army)
    if own and own[name] ~= nil then return own[name] end
    return K25[name]
end

local Fast = nil
local function F()
    if Fast == nil then
        Fast = rawget(_G, 'ReforgedFast') or false
        if Fast and not (Fast.EcoUnits and Fast.Reclaimers and Fast.ReclaimAhead) then Fast = false end
    end
    return Fast or nil
end

-- (TEST ONLY: a test game's r18K puts other numbers in K)
local function Tune(st)
    if st.L.r18K and not st.r18Tuned then
        st.r18Tuned = true
        for k, v in st.L.r18K do K[k] = v end
    end
end

function On(st)
    if st and st.eco and st.eco.plan and st.eco.plan.active then return false end
    return (st and st.L and st.L.r18Grow and F()) and true or false
end

local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end
local function Is(cat, u) return cat and EntityCategoryContains(cat, u) and true or false end
local function Clock(t) return string.format('%d:%02d', math.floor(t / 600), math.mod(math.floor(t / 10), 60)) end

local function NewMinute()
    return { sure = 0, bet = 0, noMass = 0, noEnergy = 0, noShare = 0, held = 0, dry = 0, secs = 0, unitsHeld = 0,
        first = 0, hands = 0, army = 0, loan = 0, busy = 0, unsafe = 0, loans = 0, paused = 0 }   -- [r25]
end

function State(st)
    st.eco = st.eco or {}
    local G = st.eco.grow
    if not G then
        G = { tick = -9999, eng = {}, engN = 0, rate = 0, aheadTick = -9999, exp = {}, trust = 0.1, fit = 1, ratios = {}, checks = {},
              checkTick = 0, recHist = {}, bets = {}, begun = {}, held = {}, heldN = 0, unitBal = 0, minute = NewMinute(), logTick = 0,
              n = { sure = 0, sureDry = 0, bet = 0, right = 0, wrong = 0, lost = 0, dryS = 0 }, buf = K.bufMin,
              wait25 = {}, wary = 0, armyLooks = 0, massLooks = 0 }   -- [r25]
        for i = 1, K.buckets do G.exp[i] = 0 end
        st.eco.grow = G
    end
    return G
end

-- ---------------------------------------------------------------------------------------------------------------
-- the reclaim ahead, engineer by engineer

local function Taken(st)
    local ok, stat = pcall(st.brain.GetArmyStat, st.brain, 'Economy_Reclaimed_Mass', 0.0)
    return (ok and type(stat) == 'table' and stat.Value) or 0
end

local function Reclaim(st, A, G)
    local tick = st.tick
    local rows, n = F().Reclaimers(st.index)
    for i = 0, n - 1 do
        local u, got, work = rows[i * 5 + 1], rows[i * 5 + 2], rows[i * 5 + 4]
        local id = u:GetEntityId()
        local r = G.eng[id]
        if not r then
            r = { u = u, h = {}, rate = 0 }
            G.eng[id] = r
        end
        table.insert(r.h, { tick, got })
        while r.h[2] and tick - r.h[2][1] >= K.window do table.remove(r.h, 1) end
        local h0 = r.h[1]
        r.rate = tick > h0[1] and (got - h0[2]) * 10 / math.max(50, tick - h0[1]) or 0
        r.work, r.seen = work, tick
    end
    if tick - G.aheadTick >= K.aheadEvery then
        G.aheadTick = tick
        local a, m = F().ReclaimAhead(st.index, K.buckets, K.bucketT, K.items)
        for i = 0, m - 1 do
            local r = G.eng[a[i * 7 + 1]:GetEntityId()]
            if r then
                r.next, r.queue, r.qEnd = a[i * 7 + 3], a[i * 7 + 4], a[i * 7 + 5]
                r.now, r.later, r.qTick = a[i * 7 + 6], a[i * 7 + 7], tick
            end
        end
    end
    -- (the lost, and those off the reclaim for a while: out of the sum; sums only, the order of this walk decides nothing)
    local rate, count, working = 0, 0, 0
    local qNow, qLater, cont = {}, {}, {}
    for i = 1, K.buckets do qNow[i], qLater[i], cont[i] = 0, 0, 0 end
    local ids = {}
    for id, r in G.eng do table.insert(ids, id) end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local r = G.eng[id]
        if Gone(r.u) or tick - r.seen > K.lost then
            G.eng[id] = nil
        else
            rate = rate + r.rate
            count = count + 1
            if r.work == 1 then working = working + 1 end
            local from = 0
            if r.now and tick - r.qTick <= K.aheadEvery * 3 then
                for i = 1, K.buckets do
                    qNow[i] = qNow[i] + r.now[i]
                    qLater[i] = qLater[i] + r.later[i]
                end
                from = (r.qEnd or 0) >= 0 and (r.qEnd or 0) or 9999
            end
            -- (after its orders its own average goes on)
            for i = 1, K.buckets do
                local a, b = (i - 1) * K.bucketT / 10, i * K.bucketT / 10
                local part = math.max(0, math.min(1, (b - from) / (b - a)))
                if part > 0 then cont[i] = cont[i] + r.rate * part * (b - a) end
            end
        end
    end
    G.rate, G.engN, G.working = rate, count, working
    local secs = K.bucketT / 10
    local model = (st.L and st.L.r18Model) or 3
    -- (the army's rate over the last minute: the naive foretelling, kept for the comparison)
    local got = Taken(st)
    table.insert(G.recHist, { tick, got })
    while G.recHist[2] and tick - G.recHist[1][1] > 600 do table.remove(G.recHist, 1) end
    local g0 = G.recHist[1]
    G.naive = tick > g0[1] and (got - g0[2]) * 10 / (tick - g0[1]) or 0
    for i = 1, K.buckets do
        local v
        if model == 0 then
            v = G.naive * secs
        elseif model == 1 then
            v = rate * secs
        else
            v = K.dNow * qNow[i] + K.dLater * qLater[i] + (K.dNaive * G.naive + K.dWork * working) * secs
        end
        G.exp[i] = v / secs
    end
    G.qNow, G.qLater, G.cont, G.taken = qNow, qLater, cont, got
end

local function Sum(list, ticks, secs)
    local s = 0
    for i = 1, K.buckets do
        local a = (i - 1) * K.bucketT
        if a >= ticks then break end
        s = s + list[i] * (secs and K.bucketT / 10 or 1)
    end
    return s
end

-- what was foretold against what came in: the trust (K.odds for so many engineers, times G.fit, this game's own word),
-- and a line for the lab
local function Checks(st, A, G)
    local tick = st.tick
    if tick - G.checkTick >= K.checkEvery then
        G.checkTick = tick
        table.insert(G.checks, { tick = tick, got = G.taken, exp = Sum(G.exp, K.checkT, true), n = G.engN, w = G.working, naive = G.naive, rate = G.rate,
            q30 = Sum(G.qNow, 300), q60 = Sum(G.qNow, 600), q90 = Sum(G.qNow, 900), l30 = Sum(G.qLater, 300), l60 = Sum(G.qLater, 600), l90 = Sum(G.qLater, 900),
            c30 = Sum(G.cont, 300), c60 = Sum(G.cont, 600), c90 = Sum(G.cont, 900) })
    end
    local keep = {}
    for _, c in ipairs(G.checks) do
        local age = tick - c.tick
        if age >= 300 and not c.a30 then c.a30 = G.taken - c.got end
        if age >= 600 and not c.a60 then
            c.a60 = G.taken - c.got
            if c.exp >= 40 then
                table.insert(G.ratios, c.a60 / c.exp)
                if table.getn(G.ratios) > K.checks then table.remove(G.ratios, 1) end
            end
        end
        if age >= 900 then
            c.a90 = G.taken - c.got
            if st.L.r18Look and (c.a90 > 0 or c.exp > 0) then
                LOG(string.format('REC army %d %d n %d w %d naive %.2f rate %.2f q %.0f %.0f %.0f l %.0f %.0f %.0f c %.0f %.0f %.0f got %.0f %.0f %.0f exp %.0f trust %.2f',
                    st.index, c.tick, c.n, c.w or 0, c.naive, c.rate, c.q30, c.q60, c.q90, c.l30, c.l60, c.l90, c.c30, c.c60, c.c90, c.a30 or 0, c.a60 or 0, c.a90, c.exp, G.trust))
            end
        else
            table.insert(keep, c)
        end
    end
    G.checks = keep
    -- (this game's own word: where less than foretold comes in, the shares shrink; the median of its last checks, from 0.4,
    -- and never grown)
    local n = table.getn(G.ratios)
    G.fit = 1
    if n >= 4 then
        local s = {}
        for i = 1, n do s[i] = G.ratios[i] end
        table.sort(s)
        G.fit = math.max(0.4, math.min(1, 0.3 + 0.7 * s[math.floor((n + 1) / 2)]))
    end
    G.odds = K.odds[table.getn(K.odds)]
    for i = table.getn(K.odds), 1, -1 do
        local o = K.odds[i]
        if G.engN >= o[1] and (G.working or 0) >= o[2] then G.odds = o end
    end
    G.trust = st.L.r18Trust or ShareAt(G, st.L.r18Risk or K.risk)
end

-- the share of the expected reclaim that comes in at least with this probability, and the other way round
function ShareAt(G, p)
    local o, f = G.odds, G.fit
    if not o then return 0.1 end
    if p >= 0.9 then return o[3] * f * (1 - p) / 0.1 end
    if p >= 0.8 then return f * (o[4] + (o[3] - o[4]) * (p - 0.8) / 0.1) end
    if p >= 0.7 then return f * (o[5] + (o[4] - o[5]) * (p - 0.7) / 0.1) end
    return f * (o[6] + (o[5] - o[6]) * math.max(0, p - 0.5) / 0.2)
end

function OddsOf(G, share)
    local o, f = G.odds, G.fit
    if not o or share <= 0 then return 1 end
    local s = share / f
    if s <= o[3] then return 1 - 0.1 * s / o[3] end
    if s <= o[4] then return 0.9 - 0.1 * (s - o[3]) / (o[4] - o[3]) end
    if s <= o[5] then return 0.8 - 0.1 * (s - o[4]) / (o[5] - o[4]) end
    if s <= o[6] then return 0.7 - 0.2 * (s - o[5]) / (o[6] - o[5]) end
    return 0.3
end

-- ---------------------------------------------------------------------------------------------------------------
-- the books

-- the kinds of builds: commitments are paid first; what can wait is held in this order (low first)
local kWaits = { units = 1, def = 2, front = 2.5, store = 3, eng = 4, fac = 5, power = 6 }
local kLate = { eng = true, store = true, power = true, fac = true }   -- (held only when the store runs out)

local function KindOf(u, f, upgrading)
    local c = categories
    if Is(c.MOBILE, f) then
        if Is(c.ENGINEER, f) then return 'eng' end
        return 'units'
    end
    if Is(c.MASSEXTRACTION, f) then return (upgrading or not Is(c.TECH1, f)) and 'up' or 'mex' end
    if Is(c.MASSSTORAGE, f) then return 'store' end
    if Is(c.FACTORY, f) then return upgrading and 'tech' or 'fac' end
    if Is(c.ENERGYPRODUCTION, f) or Is(c.ENERGYSTORAGE, f) then return 'power' end
    if Is(c.MASSPRODUCTION, f) then return 'up' end
    -- (round 20, r20Point: what the crew of a point builds, eco/front.lua: held after the units and the home defences)
    if u.EcoJob and import('/moho64ui/reforged/eco/front.lua').Crew(u) then return 'front' end
    -- (round 22: the launcher that decides the game is no defence to be held after the units: a commitment)
    if u.EcoJob and type(u.EcoJob.key) == 'string' and string.sub(u.EcoJob.key, 1, 5) == 'isle:' then return 'other' end
    return 'def'
end

local function CostOf(bp, from)
    local e = bp.Economy or {}
    local m, en = e.BuildCostMass or 0, e.BuildCostEnergy or 0
    if from and (e.ReforgedUpgradeDifference or e.DifferentialUpgradeCostCalculation) then
        local fe = from.Economy or {}
        m, en = math.max(0, m - (fe.BuildCostMass or 0)), math.max(0, en - (fe.BuildCostEnergy or 0))
    end
    return m, en, math.max(1, e.BuildTime or 1)
end

-- what a finished build adds (a tier step: over what stood there)
-- (the storages beside an extractor stay beside it: what it makes now over its blueprint's goes on. The table test of
-- 2026-12-28, lab/tabletest.lua: with four storages a step from tier 1 to 2 gives 6 to 6.5, not 4. The Paragon: up to its blueprint's most)
local function Yield(job, bp, from, u)
    local e, f = bp.Economy or {}, (from and from.Economy) or {}
    local fm = f.ProductionPerSecondMass or 0
    local more = 1
    if u and fm > 0 and u.GetProductionPerSecondMass then
        local now = u:GetProductionPerSecondMass()
        if type(now) == 'number' and now > fm then more = math.min(3, now / fm) end
    end
    job.ym = (math.max(e.ProductionPerSecondMass or 0, e.MaxMass or 0) - fm) * more
    job.ye = math.max(e.ProductionPerSecondEnergy or 0, e.MaxEnergy or 0) - (f.ProductionPerSecondEnergy or 0)
    job.yu = (e.MaintenanceConsumptionPerSecondEnergy or 0) - (f.MaintenanceConsumptionPerSecondEnergy or 0)
    job.ycm = (e.StorageMass or 0) - (f.StorageMass or 0)
    job.yce = (e.StorageEnergy or 0) - (f.StorageEnergy or 0)
end

-- (for the table test: what the calculator says a finished building or an upgrade adds)
function YieldOf(id, fromId, u)
    local job = {}
    Yield(job, __blueprints[id], fromId and __blueprints[fromId], u)
    return job
end

local function Books(st, A, G)
    local brain = st.brain
    local b = { m = brain:GetEconomyStored('MASS'), e = brain:GetEconomyStored('ENERGY'), pm = 0, pmu = 0, pe = 0, up = 0, jobs = {},
        ask = { up = 0, tech = 0, power = 0, mex = 0, store = 0, eng = 0, units = 0, fac = 0, def = 0, front = 0, other = 0 }, askE = 0, waits = {}, n = { up = 0, tech = 0 } }
    local rm, re = brain:GetEconomyStoredRatio('MASS'), brain:GetEconomyStoredRatio('ENERGY')
    b.cm = (rm > 0.01) and b.m / rm or (G.b and G.b.cm) or 650
    b.ce = (re > 0.01) and b.e / re or (G.b and G.b.ce) or 4000
    local rows, n = F().EcoUnits(st.index)
    local groups, order = {}, {}
    local askM = 0
    for i = 0, n - 1 do
        local u, pm, pe, cm, ce = rows[i * 5 + 1], rows[i * 5 + 2], rows[i * 5 + 3], rows[i * 5 + 4], rows[i * 5 + 5]
        if not Gone(u) then
            local bp = u:GetBlueprint()
            local upk = (bp.Economy and bp.Economy.MaintenanceConsumptionPerSecondEnergy) or 0
            -- (the Paragon makes what is asked, up to its blueprint's most: as good as enough of both)
            if pm + pe > 0 and Is(categories.EXPERIMENTAL * categories.STRUCTURE, u) then
                pm = math.max(pm, (bp.Economy and bp.Economy.MaxMass) or 0)
                pe = math.max(pe, (bp.Economy and bp.Economy.MaxEnergy) or 0)
            end
            if pm > 0 then
                if ce > 0 and cm == 0 and upk > 0 then b.pmu = b.pmu + pm else b.pm = b.pm + pm end
            end
            b.pe = b.pe + pe
            if cm > 0 or ce > 0 then
                b.askE = b.askE + ce
                askM = askM + cm
                local paused = u.IsPaused and u:IsPaused()
                local f = u.GetFocusUnit and u:GetFocusUnit()
                if f and f ~= u and not f.Dead and f.GetFractionComplete and f:GetFractionComplete() < 1 and f.GetBlueprint then
                    if not paused then
                        local upgrading = u:IsUnitState('Upgrading')
                        local id = f:GetEntityId()
                        local g = groups[id]
                        if not g then
                            g = { u = f, m = 0, e = 0, br = 0, builders = {} }
                            groups[id] = g
                            table.insert(order, g)
                        end
                        g.m, g.e = g.m + cm, g.e + ce
                        g.br = g.br + ((u.GetBuildRate and u:GetBuildRate()) or 0)
                        if upgrading then g.from = bp g.up = u end
                        if Is(categories.FACTORY, u) then g.factory = u end
                        table.insert(g.builders, u)
                    end
                elseif cm > 0 then
                    -- (an upgrade of a commander, a missile: to its end by its own progress, a minute when it does not say)
                    if not paused then
                        local left = 60
                        local prog = u.GetWorkProgress and u:GetWorkProgress() or 0
                        local wm = u.WorkItemBuildCostMass
                        if type(wm) == 'number' and wm > 0 then left = math.max(1, (1 - prog) * wm / cm) end
                        b.ask.other = b.ask.other + cm
                        table.insert(b.jobs, { m = cm, e = ce, dF = 1 / (left * 10), left = 1, at = 0 })
                    end
                else
                    b.up = b.up + ce
                end
            end
        end
    end
    -- (and the builders the engine shows with nothing asked but paused by us: their commitments still stand)
    for _, g in ipairs(order) do
        local f = g.u
        local bp = f:GetBlueprint()
        local kind = KindOf(g.builders[1], f, g.up and true or false)
        local cm, ce, t = CostOf(bp, g.from)
        local job = { m = g.m, e = g.e, dF = g.br / t / 10, left = 1 - f:GetFractionComplete(), at = 0, again = 0 }
        Yield(job, bp, g.from, g.up)
        -- (a factory goes on with the like, an engineer with its next build of the kind)
        if kind == 'units' or kind == 'eng' then job.again = 25 elseif kind == 'mex' or kind == 'power' or kind == 'store' then job.again = 60 end
        if kWaits[kind] and not kLate[kind] then job.flex = 1 end
        job.kind = kind
        job.unit, job.builders = f, g.builders   -- (round 19: eco/first.lua holds them)
        b.ask[kind] = b.ask[kind] + g.m
        -- (round 19, r19Outlet: a support factory's step is the army's spending, below)
        if kind == 'tech' and g.up and g.up.R19Support then b.supp = (b.supp or 0) + g.m end
        if b.n[kind] then b.n[kind] = b.n[kind] + 1 end
        table.insert(b.jobs, job)
        if kWaits[kind] and not (kind == 'power' and (st.energyRatio or 1) < 0.35) and not (kind == 'front' and job.left <= 0.5) then
            local tech = g.factory and (A.Fact(g.factory:GetUnitId()).tech or 1) or 0
            -- (round 19, r19Outlet: an experimental was the first thing held; it is the last of the units)
            if not g.factory and kind == 'units' and Out(st, 'Exp') then tech = 4 end
            table.insert(b.waits, { rank = kWaits[kind] * 10 + tech, m = g.m, e = g.e, kind = kind, builders = g.builders, id = tonumber(tostring(f:GetEntityId())) or 0,
                left = job.left })
        end
        if kind == 'up' or kind == 'tech' then
            job.owed = cm * job.left
        end
    end
    b.prod = b.pm + b.pmu
    -- (round 22, isle.lua: the missile in a silo asks beside what the engine lists)
    if st.isle and st.isle.on then
        local m, e = import('/moho64ui/reforged/isle.lua').SiloAsk(st, askM, b.askE)
        if m + e > 0 then
            b.ask.other, b.askE = b.ask.other + m, b.askE + e
            table.insert(b.jobs, { m = m, e = e, dF = 1 / 1200, left = 1, at = 0 })
        end
    end
    b.commit = b.ask.up + b.ask.tech + b.ask.power + b.ask.mex + b.ask.store + b.ask.eng + b.ask.fac + b.ask.other
    -- (round 19, r19Outlet: the units' account pays the support factories' steps, not the upgrades' share: with them among the
    -- commitments the extractors fell behind, 63 against 81 made at 10:00 in Ob3)
    b.commit = b.commit - (b.supp or 0)
    b.wait = b.ask.units + b.ask.def + b.ask.front
    G.flexSum = (G.flexSum or 0) + b.wait * math.min(1, (brain:GetEconomyUsage('MASS') or 0) / math.max(0.1, brain:GetEconomyRequested('MASS') or 0.1))
    G.b = b
    G.begun = {}
    G.buf = math.min(K.bufShare * b.cm, math.max(K.bufMin, K.bufSecs * (b.prod + G.rate)))
    if st.L.r18Buf then G.buf = st.L.r18Buf end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the shares

-- [r25] a small map with one enemy and a small economy: where the rules of round 25 may act at all
function On25(st)
    if not (st.L and st.L.r18Grow and st.r15m and st.r15m.small) then return false end
    if st.isle and (st.isle.on or st.isle.air) then return false end
    return table.getn(st.enemies or {}) == 1 and not State(st).off25
end

-- [r25] ... and from when they may change what we do: the opening is as it was
function Acts25(st) return st.tick >= N25(st, 'loFrom') and On25(st) end

-- [r25] the way to the enemy's start
function D25(st)
    local e = st.enemies and st.enemies[1]
    if not e then return 9999 end
    local G = State(st)
    if not G.d25 or G.d25x ~= e.x or G.d25z ~= e.z then G.d25, G.d25x, G.d25z = VDist2(e.x, e.z, st.x, st.z), e.x, e.z end
    return G.d25
end

-- [r25] Threat0 with what came really near (R16's seen25): 250 of home is their own base where the starts are 207 apart
function Threat25(st)
    if st.L and st.L.r23TestThreat then return st.L.r23TestThreat end
    local R = st.eco and st.eco.live and st.eco.live.r16
    if (st.isle and st.isle.air) or not (R and R.seen25) then return Threat0(st) end
    if R.seen25 < 200 then return 0 end
    return math.min(1.5, R.seen25 / math.max(1, R.ours or 0))
end

function Threat(st)
    if st.L and st.L.r25Threat and Acts25(st) then return Threat25(st) end
    return Threat0(st)
end

-- enemies near home (eco/live.lua's R16 keeps what the threat map remembers within 250 of home in the last 2 minutes)
-- against our army: 0 none to speak of, 1 they are as strong as we are there
-- (TEST ONLY: a test game's r23TestThreat is the answer itself. The quiet test place has no enemy, and no rule with a
-- threat condition would ever act there)
function Threat0(st)
    if st.L and st.L.r23TestThreat then return st.L.r23TestThreat end
    -- (round 22: no land way to any enemy: what is near and can come over the water)
    if st.isle and st.isle.air then return import('/moho64ui/reforged/isle.lua').Threat(st) end
    local R = st.eco and st.eco.live and st.eco.live.r16
    if not R then return 0 end
    local seen, ours = R.seen or 0, R.ours or 0
    if seen < 200 then return 0 end
    return math.min(1.5, seen / math.max(1, ours))
end

-- how close the nearest enemy's start is: 0 at closeFar or more, 1 at closeNear or less. Close by, units come earlier and
-- take more (lab game F1f, 321 away: two units against 29 at 5:00, and the game lost at 11:38)
function Close(st)
    if st.isle and st.isle.air then return 0 end   -- (round 22: nobody walks over)
    local G = State(st)
    if G.close then return G.close end
    local best
    for _, e in (st.enemies or {}) do
        local d = e.x and VDist2(e.x, e.z, st.x, st.z)
        if d and (not best or d < best) then best = d end
    end
    if not best then return 0 end
    G.close = math.max(0, math.min(1, (K.closeFar - best) / (K.closeFar - K.closeNear)))
    return G.close
end

local function ArmyShare18(st)
    if st.L and st.L.r18Army then return st.L.r18Army end
    local t, c = Threat(st), Close(st) * K.closeMore
    if Out(st, 'Steps') then
        -- (both only for an income that has upgrades to pay: from oPerFrom; the late part grows from 150 to 300)
        local inc = State(st).b and State(st).b.prod or 0
        if t <= 0 and st.tick >= K.oLowFrom and st.tick < K.oLowUntil and inc >= K.oPerFrom then return K.oLow + c end
        c = c + K.oLate * math.max(0, math.min(1, (st.tick - K.oLateFrom) / (K.oLateFull - K.oLateFrom))) * math.max(0, math.min(1, (inc - 150) / 150))
    end
    if t <= 0.3 then return ((t <= 0) and K.armyLow or K.army) + c end
    return math.min(math.max(K.armyHigh, K.army + c), K.army + c + (t - 0.3) * 0.45)
end
-- (round 19, r19Parity: and as many units as the neighbour shows, eco/parity.lua)
local function Parity(st)
    if st.L and st.L.r19Parity then return import('/moho64ui/reforged/eco/parity.lua') end
    return nil
end
function ArmyShare(st)
    local v = ArmyShare18(st)
    if st.isle and st.isle.air then return import('/moho64ui/reforged/isle.lua').Share(st, v) end   -- (round 22)
    local Pa = Parity(st)
    return Pa and Pa.Share(st, v) or v
end

-- (round 23) growth's share of the income, for Most and EnergyWant alike: what the units' share leaves
function GrowthShare(st)
    return 1 - ArmyShare(st)
end

-- ---------------------------------------------------------------------------------------------------------------
-- the forecast

-- (round 19) a part of r19Outlet: on with the flag unless its own switch says false (r19OutSteps, r19OutT1, r19OutRaid,
-- r19OutExp, r19OutCap). Each measured alone on six games with seeds it was not tuned on (our army at 30:00 and 38:00 against
-- the same game without the flag; all on 1.43 and 1.81): without Steps 1.16 and 1.36, Raid 1.27 and 1.75, Exp 1.30 and 1.69,
-- T1 1.38 and 1.83 (again: 1.35 and 1.69), Cap 1.43 and 1.65. Taken out: no new factory beside an idle one (the same
-- games to the last digit)
function Out(st, part)
    if not (st and st.L and st.L.r19Outlet) or not On(st) then return false end
    -- (from the first oFromInc of income on. Without it the poor maps lost by it: made at 25:00 0.60 and 0.36 of the same
    -- games' without the flag on SCMP_012, 0.84 and 0.71 on SCMP_016, one game lost at 32:00 (OZ14). The raid group alone is
    -- left out from the start: the first T2 factories' first order)
    if part ~= 'Raid' then
        local G = State(st)
        if not G.oOn then
            if not G.b or G.b.prod < K.oFromInc then return false end
            G.oOn = st.tick
        end
    end
    return not part or st.L['r19Out' .. part] ~= false
end

-- how full the unit cap is (0 to 1), looked at once a second
function CapFill(st)
    local G = State(st)
    if not G.capTick or st.tick - G.capTick >= 10 then
        G.capTick = st.tick
        local cap = GetArmyUnitCap(st.index) or 0
        G.capFill = cap > 0 and (GetArmyUnitCostTotal(st.index) or 0) / cap or 0
    end
    return G.capFill
end

-- what the units may draw three minutes from now (mass a second): their share of the income foretold, and the store
function UnitNeed(st)
    local G = State(st)
    local b = G.b
    if not b then return 0 end
    local H = G.prodHist and G.prodHist[1]
    local ahead = b.prod
    if H and st.tick - H[1] >= 300 then ahead = ahead + math.max(0, b.prod - H[2]) * K.oAhead / (st.tick - H[1]) end
    ahead = math.min(ahead, b.prod * K.oAheadMax)
    return ArmyShare(st) * ahead + math.max(0, b.m - 2 * G.buf) / K.oStore, ahead
end

-- the units' firm part of the income: no forecast counts on it
function UnitFloor0(st)
    local b = State(st).b
    local c = Close(st)
    local from, full = K.armyFrom - c * (K.armyFrom - K.closeFrom), K.armyFull - c * (K.armyFull - K.closeFull)
    local Pa = Parity(st)
    local behind = Pa and Pa.Behind(st) or 0
    if not b or (st.tick < from and behind <= 0.1) then return 0 end
    local ramp = math.max(math.min(1, behind * 1.5), math.min(1, (st.tick - from) / (full - from)))
    return (K.armyFloor + c * (1 - K.armyFloor)) * ArmyShare(st) * b.prod * ramp
end

-- [r25] ... while an upgrade has the units' share on loan: what our army needs to stand against what theirs can be in secs
-- seconds. And that army of theirs
function Floor25(st, secs)
    local G = State(st)
    local b, S = G.b, st.r15m
    if not b or not S then return UnitFloor0(st), 0 end
    local E = math.max(S.known or 0, S.ours or 0) + N25(st, 'loGrow') * b.prod * secs
    local need = math.max(0, (N25(st, 'loNeed') + (G.wary or 0)) * E - (S.ours or 0)) / secs
    return math.min(UnitFloor0(st), math.max(N25(st, 'loLeast') * b.prod, need)), E
end

-- [r25] does a loan run? (paused, the units have their full part; and past offAt, where nothing keeps the two armies' numbers
-- fresh: the rest of the loan is paid beside it)
function Lent(st)
    local o = State(st).loan
    return o ~= nil and not Gone(o.u) and not o.u:IsPaused() and On25(st)
end

function UnitFloor(st)
    local o = State(st).loan
    if not Lent(st) then return UnitFloor0(st) end
    local floor = Floor25(st, math.max(N25(st, 'loSecs'), o.ticks / 10 * (1 - (o.u:GetWorkProgress() or 0))))
    return floor
end

-- [r25] may the units' share be lent at all? (their army near home by Threat25, whatever r25Threat says)
function Gate25(st)
    local S = st.r15m
    return On25(st) and st.tick >= N25(st, 'loFrom') and (S.landDone or 0) >= N25(st, 'loFacs') and (S.ours or 0) >= N25(st, 'loArmy')
        and S.ours >= N25(st, 'loKnown') * (S.known or 0) and Threat25(st) < N25(st, 'loThreat')
end

local function Ahead(G, share)
    if share <= 0 then return nil end
    local rec = {}
    for i = 1, K.buckets do rec[i] = G.exp[i] * share end
    return rec
end

-- (floor, floorM: [r25] a loan's own. The others go by the units' full part, so a loan makes nobody else's forecast softer)
local function Foretell(G, job, share, ticks, floor, floorM)
    local b = G.b
    local s = { m = b.m, e = b.e, cm = b.cm, ce = b.ce, pm = b.pm - (floor or G.floor0 or 0), pmu = b.pmu, pe = b.pe, up = b.up, jobs = {}, rec = Ahead(G, share), recT = K.bucketT, floorM = floorM or G.buf }
    for _, j in ipairs(b.jobs) do table.insert(s.jobs, j) end
    for _, j in ipairs(G.begun) do table.insert(s.jobs, j) end
    if job then table.insert(s.jobs, job) end
    local f = F().EcoForecast(s, ticks)
    return f, table.getn(s.jobs)
end

-- a build to begin now, at build rate br
local function JobOf(upId, br, fromId, u)
    local bp, from = __blueprints[upId], fromId and __blueprints[fromId]
    local cm, ce, t = CostOf(bp, from)
    local job = { m = cm * br / t, e = ce * br / t, dF = br / t / 10, left = 1, at = 0, again = 0 }
    Yield(job, bp, from, u)
    job.cost, job.costE, job.ticks = cm, ce, t / br * 10
    return job
end

-- does it hold: the store never dry, the job done in time
-- (base: the seconds dry foretold without it, for a factory step: a small part of the income is not refused for what the
-- others will be short of anyway)
local function Holds(f, n, job, base)
    local fin = f.finish[n]
    if fin < 0 or fin > job.ticks * K.late then return false end
    return (f.stallM or 0) <= 10 + (base or 0)
end

-- the most the commitments may ask, over the next secs seconds
local function Most(st, G, ticks)
    local b = G.b
    local span = math.min(ticks, K.buckets * K.bucketT)
    local rec = Sum(G.exp, span, true) / (span / 10)
    -- (the reclaim at its median here: whether a bet is good is for the odds, MayStart)
    local r = st.L.r18Trust or math.min(1, ShareAt(G, 0.5))
    return GrowthShare(st) * (b.prod + r * rec) + math.max(0, b.m - G.buf) / (ticks / 10)
end

-- (round 40, eco/upgrades.lua) the same, for a job of so many ticks
function MostNow(st, ticks)
    local G = State(st)
    return G.b and Most(st, G, math.max(10, ticks or 600)) or 0
end

-- (round 22, r22Cap: eco/cap.lua, the unit limit's word)
function CapPart(st)
    if st.L and st.L.r22Cap then return import('/moho64ui/reforged/eco/cap.lua') end
    return nil
end

-- room for a small commitment (a storage)?
function Room(st, dm)
    local G = State(st)
    if not G.b then return false end
    -- (round 19, r19Outlet: 123 storages stood in A01 when the unit cap stopped its army at 585)
    if Out(st, 'Cap') and CapFill(st) >= K.oCap then return false end
    local Cap = CapPart(st)
    if Cap and not Cap.Storage(st) then return false end
    return G.b.commit + dm <= Most(st, G, 600)
end

-- hands before upgrades: the reason why no extractor may go up yet, or nil
function HandsFirst(st, G)
    local n = st.eco.live and st.eco.live.engAll or 99
    if st.L.r25Loan and On25(st) then   -- [r25]
        if n < N25(st, 'loHands') then
            G.minute.hands = G.minute.hands + 1
            return 'hands'
        end
        -- (to upBy only, as without round 25: r25Hands keeps us under loEng for good, and an upgrade that asks no loan was refused with
        -- it, 108 s in one game on SCMP_013)
        if (st.tick < N25(st, 'loBy') or (st.tick < K.upBy and n < N25(st, 'loEng'))) and not Gate25(st) then
            G.minute.army = G.minute.army + 1
            return 'army'
        end
    elseif st.tick < K.upBy and n < K.upEng then
        G.minute.hands = G.minute.hands + 1
        return 'hands'
    end
    return nil
end

-- MayStart by the shares as they are. On a refusal the job comes third
function MayStart0(st, A, cls, upId, br, fromId, u, hqStep)
    local G = State(st)
    local b = G.b
    if not b then return false, 'no books yet' end
    local M = G.minute
    local Pa = Parity(st)
    if cls == 'up' and Pa and Pa.Hold(st) then return false, 'army' end
    if cls == 'up' and st.L.r27Spread and import('/moho64ui/reforged/eco/post.lua').HoldUp(st) then return false, 'spread' end   -- (round 27)
    if cls == 'up' and st.isle and st.isle.air and import('/moho64ui/reforged/isle.lua').EnergyBound(st) then return false, 'energy' end   -- (round 22)
    local no = cls == 'up' and HandsFirst(st, G)
    if no then return false, no end
    local job = JobOf(upId, br, fromId, u)
    -- (energy first: the store and the net to its end)
    local ticks = math.floor(math.max(600, math.min(4500, job.ticks * K.late)))
    -- the most the commitments may ask: the income but the army's share, the reclaim ahead at its trust
    local most = Most(st, G, job.ticks)
    local begun = 0
    -- (a factory step that waits for its share goes before the next extractor)
    if cls == 'up' and G.techWait and st.tick - G.techWait.tick <= 100 then begun = G.techWait.m end
    if cls == 'tech' then
        G.techWait = { tick = st.tick, m = job.m }
        -- [r25] (LoanTurn waits for the first tier-2 land factory alone: no other step can take the loan)
        G.techWait.first = (st.L.r25Tech and hqStep and FirstLand2(st, A, upId)) and true or false
    end
    for _, j in ipairs(G.begun) do begun = begun + j.m end
    -- (the first tier-2 and tier-3 land factory open the next tier for everything: the store may carry them (hqStore of the cost
    -- lies there over the buffer), or they are a small part of the income. The forecast below still says whether they hold.
    -- Lab game Tn2: refused from 9:00 to 14:00 for their share, 4,100 mass lying in the store, 3,150 asked)
    local hq = cls == 'tech' and hqStep
    local light = hq and (b.m - G.buf >= K.hqStore * job.cost or job.m <= K.hqPart * b.prod)
    if b.commit + begun + job.m > most and not light then
        M.noShare = M.noShare + 1
        if cls == 'tech' then G.techWhy = string.format('%s share: commitments %.0f + %.0f of %.0f', upId, b.commit, job.m, most) end
        return false, 'share', job
    end
    return Weigh(st, G, cls, upId, job, ticks, light)
end

-- the job against the forecast to its end: the energy, the mass alone, the mass with the reclaim (floor, floorM: Foretell's)
function Weigh(st, G, cls, upId, job, ticks, light, floor, floorM)
    local b, M = G.b, G.minute
    local f0, n = Foretell(G, job, 0, ticks, floor, floorM)
    local dryE = f0.stallE or 0
    local lowE = f0.lowE < K.lowE * b.ce and f0.e < b.e
    if light and job.e <= K.hqPart * b.pe and (dryE > 20 or lowE) then
        -- (what the others will be short of anyway is not laid to it)
        local fe = Foretell(G, nil, 0, ticks, floor, floorM)
        dryE, lowE = dryE - (fe.stallE or 0) - 60, false
    end
    if dryE > 20 or lowE then
        M.noEnergy = M.noEnergy + 1
        if cls == 'tech' then G.techWhy = string.format('%s energy: dry %d, lowest %.0f of %.0f', upId, f0.stallE or 0, f0.lowE or 0, b.ce) end
        G.energyHeld = math.max(G.energyHeld or 0, job.e)
        return false, 'energy'
    end
    local fin0 = f0.finish[n]
    local base = 0
    if cls == 'tech' and job.m < 0.12 * b.prod then
        local fb = Foretell(G, nil, 0, ticks, floor, floorM)
        base = fb.stallM or 0
    end
    if Holds(f0, n, job, base) then
        M.sure = M.sure + 1
        return true, fin0, job, 'sure', 0
    end
    local f1 = Foretell(G, job, G.trust, ticks, floor, floorM)
    if not Holds(f1, n, job) then
        M.noMass = M.noMass + 1
        if cls == 'tech' then G.techWhy = string.format('%s mass: ends %d of %d, dry %d and %d with the reclaim, base %d', upId, f1.finish[n], job.ticks, f0.stallM or 0, f1.stallM or 0, base) end
        return false, 'mass', job
    end
    -- (the share of the expected reclaim it takes: four halvings)
    local lo, hi = 0, G.trust
    for i = 1, 4 do
        local mid = (lo + hi) / 2
        if Holds(Foretell(G, job, mid, ticks, floor, floorM), n, job) then hi = mid else lo = mid end
    end
    M.bet = M.bet + 1
    return true, f1.finish[n], job, 'bet', hi
end

-- [r25] our tier-2 and tier-3 extractors, and those going up
function Mexes25(st)
    local U = st.eco.upgrades or {}
    return (U.ourT2 or 0) + (U.ourT3 or 0), U.running or 0
end

function TechWaits(st, G)
    return G.techWait ~= nil and st.tick - G.techWait.tick <= N25(st, 'teFresh')
end

-- ... and it is the one the extractors' loan waits for (r25Tech)
function FirstWaits(st, G)
    return TechWaits(st, G) and G.techWait.first
end

-- [r25] is the step for the first tier-2 land factory (none stands, none goes up)?
function FirstLand2(st, A, upId)
    if A.Fact(upId).tech ~= 2 or not EntityCategoryContains(categories.LAND, upId) then return false end
    for _, f in ipairs(st.factories or {}) do
        if not Gone(f) and Is(categories.LAND, f) and ((A.Fact(f:GetUnitId()).tech or 1) >= 2 or f:IsUnitState('Upgrading')) then return false end
    end
    return true
end

-- [r25] the units' share lent to this one job, at the price of Floor25: what the units need while it runs. Nothing else that can
-- wait is asked for (floorM out of reach): it is in the floor, and the valve holds it
function Loan25(st, G, cls, upId, job)
    local b = G.b
    local secs = job.ticks / 10
    local floor, E = Floor25(st, secs)
    local span = math.min(job.ticks, K.buckets * K.bucketT)
    local rec = math.min(1, ShareAt(G, 0.5)) * Sum(G.exp, span, true) / (span / 10)
    local begun = 0
    for _, j in ipairs(G.begun) do begun = begun + j.m end
    -- (a factory step that waits goes first, but not before the first extractors: two, one with r25Tech, where the wait for the
    -- first tier-2 land factory is LoanTurn's and is over when it comes here)
    if cls == 'up' and TechWaits(st, G) then
        local up, running = Mexes25(st)
        if up + running >= (st.L.r25Tech and 1 or 2) and not (FirstWaits(st, G) and up >= 1) then begun = begun + G.techWait.m end
    end
    local room = b.prod + rec - floor + math.max(0, b.m - G.buf) / secs
    if b.commit + begun + job.m > room then
        G.minute.loan = G.minute.loan + 1
        if cls == 'tech' then G.techWhy = string.format('%s loan: commitments %.0f + %.0f of %.0f, the units %.1f', upId, b.commit + begun, job.m, room, floor) end
        return false, 'loan'
    end
    local ok, pred, j, how, need = Weigh(st, G, cls, upId, job, math.floor(math.max(600, math.min(4500, job.ticks * K.late))), false, floor, 1e9)
    if ok then job.loan, job.loanE, job.loanFloor = true, E, floor end
    return ok, pred, j, how, need
end

-- [r25] an extractor's turn for a loan? With r25Tech the first tier-2 land factory that waits comes first once a tier-2 extractor
-- stands, for teWait at most; then one extractor, and the wait begins anew (Started)
function LoanTurn(st, G)
    if st.tick - (G.techOk or -9999) < 45 then return false end   -- (one granted to a factory that still finishes a unit: eco/factories.lua kPlanTicks)
    if not st.L.r25Tech or not FirstWaits(st, G) or Mexes25(st) < 1 then return true end
    G.techSince = G.techSince or st.tick
    return st.tick - G.techSince >= N25(st, 'teWait')
end

-- may the job begin now? true, the predicted ticks, the job, 'sure' or 'bet' and the share of the reclaim it needs; or
-- false and why
function MayStart(st, A, cls, upId, br, fromId, u, hqStep)
    local G = State(st)
    local M = G.minute
    if st.L.r29Hands and import('/moho64ui/reforged/eco/hands.lua').Hold(st, cls, Threat(st)) then   -- (round 29)
        if cls == 'tech' then G.techWhy = upId .. ' waits: engineers first' end
        return false, 'engineers first'
    end
    if cls == 'up' and G.loan and G.b and G.b.prod < N25(st, 'loOne') then   -- [r25]
        M.busy = M.busy + 1
        return false, 'loan'
    end
    -- (nor while one is paused: it is in no commitments then, the share looked free, and five were begun and paused at 1% in ten
    -- seconds on SCMP_016, to go on all at once with an empty store)
    -- (G.letGo: one went on in this second, and the books do not have it back yet)
    if (G.wait25[1] or G.letGo) and (cls == 'up' or cls == 'tech') then
        -- (a factory's step the same: it began in the units' pause and then ran beside the upgrade)
        if cls == 'up' then M.busy = M.busy + 1 else G.techWhy = upId .. ' waits: an upgrade is paused' end
        return false, 'one waits'
    end
    local ok, pred, job, how, need = MayStart0(st, A, cls, upId, br, fromId, u, hqStep)
    if ok then return ok, pred, job, how, need end
    -- [r25] refused for the units' share: on loan, one at a time
    if not job or G.loan or G.wait25[1] or not (st.L.r25Loan or st.L.r25Tech) then return false, pred end
    local up = cls == 'up' and st.L.r25Loan and st.tick >= (G.loanNext or 0)
    local tech = cls == 'tech' and st.L.r25Tech and hqStep and st.tick >= (G.techNext or 0) and Mexes25(st) >= 1 and FirstLand2(st, A, upId)
    if not (up or tech) or not Gate25(st) then return false, pred end
    -- (counted once, by the last answer)
    if pred == 'share' then M.noShare = M.noShare - 1 else M.noMass = M.noMass - 1 end
    if up and not LoanTurn(st, G) then
        M.busy = M.busy + 1
        return false, 'tech first'
    end
    ok, pred, job, how, need = Loan25(st, G, cls, upId, job)
    if ok then
        if tech then G.techOk = st.tick end
        return ok, pred, job, how, need
    end
    if up then G.loanNext = st.tick + N25(st, 'loRetry') else G.techNext = st.tick + N25(st, 'loRetry') end
    return false, pred
end

-- what a commander's upgrade adds: its own numbers less those of the one it takes the place of (the Aeon and Seraphim second
-- resource upgrade says 36 and 3,400 in all, and adds 18 and 1,700)
function EnhYield(bp, name)
    local E = bp.Enhancements or {}
    local e = E[name] or {}
    local p = e.Prerequisite and E[e.Prerequisite] or {}
    return (e.ProductionPerSecondMass or 0) - ((e.ProductionPerSecondMass or 0) > 0 and p.ProductionPerSecondMass or 0),
        (e.ProductionPerSecondEnergy or 0) - ((e.ProductionPerSecondEnergy or 0) > 0 and p.ProductionPerSecondEnergy or 0),
        (e.MaintenanceConsumptionPerSecondEnergy or 0) - ((e.MaintenanceConsumptionPerSecondEnergy or 0) > 0 and p.MaintenanceConsumptionPerSecondEnergy or 0)
end

-- may the commander (or a support commander) begin an upgrade? What it asks at its build rate, to its end: no bets on it
function MayWork(st, u, name)
    if not On(st) then return true end
    local G = State(st)
    local b = G.b
    local bp = u:GetBlueprint()
    local e = bp and bp.Enhancements and bp.Enhancements[name]
    if not b or not e then return true end
    local br = (u.GetBuildRate and u:GetBuildRate()) or 10
    local t = math.max(1, e.BuildTime or 1)
    local ym, ye, yu = EnhYield(bp, name)
    local job = { m = (e.BuildCostMass or 0) * br / t, e = (e.BuildCostEnergy or 0) * br / t, dF = br / t / 10, left = 1, at = 0, again = 0,
        ym = ym, ye = ye, yu = yu, ycm = 0, yce = 0, ticks = t / br * 10 }
    if b.commit + job.m > Most(st, G, job.ticks) then return false end
    local ticks = math.floor(math.max(600, math.min(4500, job.ticks * K.late)))
    local f, n = Foretell(G, job, 0, ticks)
    if (f.stallE or 0) > 20 or f.lowE < 0.08 * b.ce or not Holds(f, n, job) then return false end
    table.insert(G.begun, job)
    return true
end

function Started(st, cls, u, job, pred, how, need, what)
    local G = State(st)
    if cls == 'tech' then G.techWait = nil end
    G.techSince = nil   -- [r25] (a factory's step or an extractor went: the wait of LoanTurn begins anew)
    if job.loan then Lend(st, G, cls, u, job, what) end
    table.insert(G.begun, job)
    G.b.n[cls] = (G.b.n[cls] or 0) + 1
    local p = u:GetPosition()
    table.insert(G.bets, { u = u, cls = cls, start = st.tick, pred = pred, how = how, need = need or 0, what = what, x = p[1], z = p[3], tech = 0, dry = 0, held = 0, secs = 0,
        odds = (need or 0) > 0 and OddsOf(G, need) or 1, ticks = job.ticks, cost = job.cost, exp = Sum(G.exp, job.ticks, true), trust = G.trust, taken = G.taken or 0, flex = G.flexSum or 0, m = G.b.m })
end

-- does what went up at this place stand (its old unit is gone)?
local function Stands(st, A, cls, x, z)
    local cat = (cls == 'up') and categories.MASSEXTRACTION or categories.FACTORY
    for _, v in (st.brain:GetUnitsAroundPoint(cat * categories.STRUCTURE, A.Ground(x, z), 2, 'Ally') or {}) do
        if not Gone(v) and v:GetFractionComplete() >= 1 then return true end
    end
    return false
end

-- [r25] the loan begins (the line and EndLoan's say whether their army was foretold right)
function Lend(st, G, cls, u, job, what)
    local S, p = st.r15m or {}, u:GetPosition()
    G.techOk = nil
    G.loan = { u = u, ticks = job.ticks, start = st.tick, cls = cls, x = p[1], z = p[3], E = job.loanE or 0 }
    G.minute.loans = G.minute.loans + 1
    LOG(string.format('LOAN army %d %s begun: %s; their army then %.0f, known %.0f, ours %.0f; the units keep %.1f of %.1f made, store %.0f, careful %.2f',
        st.index, Clock(st.tick), what or cls, job.loanE or 0, S.known or 0, S.ours or 0, job.loanFloor or 0, G.b.prod, G.b.m, G.wary or 0))
end

function EndLoan(st, A, G)
    local o = G.loan
    if not o then return end
    local how
    if Gone(o.u) then
        how = Stands(st, A, o.cls, o.x, o.z) and 'done' or 'lost'
    elseif not o.u:IsUnitState('Upgrading') and st.tick - o.start > N25(st, 'loGrace') then
        how = 'stopped'
    else
        return
    end
    G.loan = nil
    if st.L.r25Pause and not o.wary and (o.dry or 0) > K.dryTol then
        G.wary = math.min(N25(st, 'waMost'), G.wary + N25(st, 'waStep'))
    elseif how == 'done' and not o.paused then
        G.wary = math.max(0, G.wary - N25(st, 'waStep'))
    end
    local S = st.r15m or {}
    LOG(string.format('LOAN army %d %s %s after %d s, dry %d s%s: our land army %.0f, theirs foretold %.0f, known %.0f', st.index, Clock(st.tick), how,
        math.floor((st.tick - o.start) / 10), o.dry or 0, o.paused and ' (paused in it)' or '', S.ours or 0, o.E, S.known or 0))
end

-- [r25] (r25Pause) an upgrade is paused, never cancelled: all of them when their army is at home and ours too small for it, the
-- loan alone when the store runs out and the units go short. One a second goes on again, the oldest first
local function PauseUp(st, G, u, why)
    if Gone(u) or not u:IsUnitState('Upgrading') or u:IsPaused() or u.ReforgedShed or u.EcoPaused then return end
    if (u:GetWorkProgress() or 0) >= N25(st, 'paDone') or st.tick < (u.R25Rest or 0) then return end
    u:SetPaused(true)
    u.EcoPaused = true
    table.insert(G.wait25, { u = u, tick = st.tick, why = why })
    G.minute.paused = G.minute.paused + 1
    if G.loan and G.loan.u == u then
        G.loan.paused = true
        if why == 'mass' then
            G.loan.wary = true   -- (one that only ran dry: EndLoan)
            G.wary = math.min(N25(st, 'waMost'), G.wary + N25(st, 'waStep'))
        end
    end
    LOG(string.format('LOAN army %d %s paused for the %s: %s at %.0f%%', st.index, Clock(st.tick), why, u:GetUnitId(), 100 * (u:GetWorkProgress() or 0)))
end

function Pause25(st, G)
    local on = st.L.r25Pause and On25(st)
    if not on and not G.wait25[1] then return end
    local b, S = G.b, st.r15m or {}
    local R = st.eco.live and st.eco.live.r16 or {}
    local near, ours, known = R.near25 or 0, S.ours or 0, S.known or 0
    local keep, let = {}, false
    for _, w in ipairs(G.wait25) do
        local u, age = w.u, st.tick - w.tick
        if Gone(u) or not u:IsPaused() then
            -- (gone, or let go by another: ai.lua's Shed lets go of what it marked itself)
            if not Gone(u) then u.EcoPaused = nil end
        else
            local go = not on
            if w.why == 'army' then
                go = go or near < N25(st, 'paNearOn') * ours or ours >= N25(st, 'paKnownOn') * known or (age >= N25(st, 'paMost') and Threat(st) < 1)
            else
                go = go or b.m >= G.buf + N25(st, 'paBufOn') or age >= N25(st, 'paMassMost')
            end
            if go and not let then
                let = true
                G.letGo = true
                u.EcoPaused = nil
                u.R25Rest = st.tick + N25(st, 'paRest')
                if not u.ReforgedShed then u:SetPaused(false) end
                LOG(string.format('LOAN army %d %s on again after %d s: %s', st.index, Clock(st.tick), math.floor(age / 10), u:GetUnitId()))
            else
                table.insert(keep, w)
            end
        end
    end
    G.wait25 = keep
    if not on then return end
    local army = near > N25(st, 'paNear') * ours and ours < N25(st, 'paKnown') * known
    G.armyLooks = army and G.armyLooks + 1 or 0
    -- (what the units are paid, not what they ask: with an empty store that is less)
    local paid = math.min(1, (st.brain:GetEconomyUsage('MASS') or 0) / math.max(0.1, st.brain:GetEconomyRequested('MASS') or 0.1))
    -- (or the store dry at all: since the valve keeps the units' least, they seldom fall under that part, and a loan ran on dry for 54 s)
    local mass = G.loan and b.m < N25(st, 'paBuf') * G.buf and (G.dry or b.ask.units * paid < N25(st, 'paUnits') * (G.floorU or 0))
    G.massLooks = mass and G.massLooks + 1 or 0
    if G.armyLooks >= N25(st, 'paLooks') then
        for _, u in ipairs(st.mexes or {}) do PauseUp(st, G, u, 'army') end
        if G.loan and G.loan.cls == 'tech' then PauseUp(st, G, G.loan.u, 'army') end
    elseif G.massLooks >= N25(st, 'paMassLooks') then
        PauseUp(st, G, G.loan.u, 'mass')
    end
end

-- every start to its end
local function Follow(st, A, G)
    local brain = st.brain
    local ask = brain:GetEconomyRequested('MASS') or 0
    local use = brain:GetEconomyUsage('MASS') or 0
    local dry = (st.massRatio or 0) < 0.005 and ask > 0.1 and use < 0.96 * ask
    local M = G.minute
    M.secs = M.secs + 1
    if dry then M.dry = M.dry + 1 G.n.dryS = G.n.dryS + 1 end
    G.dry = dry
    local keep = {}
    for _, r in ipairs(G.bets) do
        local u = r.u
        local over, how = false, ''
        if Gone(u) then
            over = true
            how = Stands(st, A, r.cls, r.x, r.z) and 'done' or 'lost'
        elseif not u:IsUnitState('Upgrading') and st.tick - r.start > 50 then
            over, how = true, 'stopped'
        end
        if not over then
            r.secs = r.secs + 1
            -- (the judge: the store as it would stand without what was reclaimed since the start, had all that can wait waited)
            r.low = math.min(r.low or 0, (G.b and G.b.m or 0) - ((G.taken or 0) - r.taken) + (G.flexSum or 0) - r.flex)
            if dry then r.dry = r.dry + 1 end
            if G.heldN > 0 then r.held = r.held + 1 end
            table.insert(keep, r)
        else
            local N = G.n
            local right = r.dry <= K.dryTol
            if how == 'done' then
                if r.how == 'bet' then
                    N.bet = N.bet + 1
                    if right then N.right = N.right + 1 else N.wrong = N.wrong + 1 end
                else
                    N.sure = N.sure + 1
                    if not right then N.sureDry = N.sureDry + 1 end
                end
            else
                N.lost = N.lost + 1
            end
            if st.L.r18Look then LOG(string.format('BET army %d %s %s %s begun %s need %.2f of %.0f trust %.2f odds %.2f store %.0f cost %.0f; took %d s (foretold %.0f, alone %.0f), dry %d s, units held %d s, reclaimed %.0f, without it %.0f: %s %s',
                st.index, r.how, r.cls, r.what or '-', Clock(r.start), r.need, r.exp, r.trust, r.odds, r.m, r.cost, math.floor((st.tick - r.start) / 10), (r.pred or 0) / 10, r.ticks / 10,
                r.dry, r.held, (G.taken or 0) - r.taken, r.low or 0, how, (how == 'done') and (right and 'RIGHT' or 'WRONG') or '-')) end
        end
    end
    G.bets = keep
end

-- ---------------------------------------------------------------------------------------------------------------
-- what the commitments under way still need out of the store: their asks to their ends against what is made and the
-- reclaim that can be counted on; the deepest point of the next two minutes
local function Reserve(st, G)
    local b = G.b
    local secs = K.bucketT / 10
    local cum, low = 0, 0
    local jobs = {}
    for _, j in ipairs(b.jobs) do
        if not j.flex then table.insert(jobs, { m = j.m, secs = (j.dF > 0) and j.left / j.dF / 10 or 60, again = (j.again or 0) > 0, y = j.ym or 0 }) end
    end
    for _, j in ipairs(G.begun) do table.insert(jobs, { m = j.m, secs = j.left / j.dF / 10, again = false, y = j.ym or 0 }) end
    for i = 1, 12 do
        local t0 = (i - 1) * secs
        local net = (b.prod - (G.floorU or 0)) * secs + G.exp[i] * G.trust * secs
        for _, j in ipairs(jobs) do
            if j.again then
                net = net - j.m * secs
            else
                local on = math.max(0, math.min(secs, j.secs - t0))
                net = net - j.m * on + math.max(0, j.y) * (secs - on)
            end
        end
        cum = cum + net
        if cum < low then low = cum end
    end
    return -low
end

-- the valve: what can wait is held while the commitments and the buffer need the mass

local function Let(G, u)
    local id = u:GetEntityId()
    if not G.held[id] then return end
    G.held[id] = nil
    if Gone(u) then return end
    u.EcoPaused = nil
    if u:IsPaused() and not u.ReforgedShed then u:SetPaused(false) end
end

local function Valve(st, A, G)
    local b = G.b
    local ids = {}
    for id, h in G.held do table.insert(ids, id) end
    table.sort(ids)
    -- (what is held asks nothing now: its draw as it was when it stopped)
    local list = {}
    for _, w in ipairs(b.waits) do table.insert(list, w) end
    local keepHeld = {}
    for _, id in ipairs(ids) do
        local h = G.held[id]
        local u = h.u
        if Gone(u) or not u:IsPaused() then
            G.held[id] = nil
            if not Gone(u) then u.EcoPaused = nil end
        else
            local f = u:GetFocusUnit()
            if Gone(f) or f:GetFractionComplete() >= 1 or tostring(f:GetEntityId()) ~= h.target then
                Let(G, u)
            else
                table.insert(list, { rank = h.rank, m = h.m, e = h.e, kind = h.kind, builders = { u }, id = tonumber(h.target) or 0, held = true, left = 1 - f:GetFractionComplete() })
            end
        end
    end
    -- the room: the income now (the reclaim as it comes in, a little under), less the commitments, and the store over the buffer
    local begun = 0
    for _, j in ipairs(G.begun) do begun = begun + j.m end
    local soon = (G.exp[1] or 0)
    local rec = math.min(soon, G.rate) * 0.8 + math.max(0, soon - G.rate) * 0.3
    local share = 1
    if (st.energyRatio or 1) < 0.02 then share = 0.7 end
    G.need = Reserve(st, G)
    local hard = b.ask.up + b.ask.tech + b.ask.mex + b.ask.other + begun
    if (st.energyRatio or 1) < 0.35 then hard = hard + b.ask.power end
    local flow = b.pm + b.pmu * share + rec - hard
    local roomLate = flow + (b.m - 0.35 * G.buf) / K.tau
    local room = flow + (b.m - math.min(0.9 * b.cm, G.buf + G.need)) / K.tau
    -- (enemies at home: the units keep their share whatever the upgrades ask)
    local floor = G.floorU or 0
    -- ([r25] but a loan: what it leaves them is worked out from that enemy)
    local lent = Lent(st)
    if Threat(st) > 0.5 and not lent then floor = math.max(floor, ArmyShare(st) * b.prod * 0.9) end
    if room < floor then room = floor end
    table.sort(list, function(x, y)
        if x.rank ~= y.rank then return x.rank > y.rank end
        if x.left ~= y.left then return x.left < y.left end
        return x.id < y.id
    end)
    local sum, heldN, heldM = 0, 0, 0
    -- [r25] (beside a loan the units have their least before the room is asked: they stand last in it, and engineers, power and
    -- defences took all of it. SCMP_013 3101: nothing for them in 327 of 678 s, once for 96 s)
    local least, unitsOn = lent and N25(st, 'loLeast') * b.prod or 0, 0
    local heldU, heldO = 0, 0
    for _, w in ipairs(list) do
        sum = sum + w.m
        -- (a hold ends with a little more room than it began with, so nothing flickers)
        local r = kLate[w.kind] and math.max(room, roomLate) or room
        local fits = sum <= r * (w.held and 0.92 or 1.08) + (w.held and 0 or 0.5)
        if w.kind == 'units' then
            fits = fits or unitsOn < least
            if fits then unitsOn = unitsOn + w.m end
        end
        if fits then
            if w.held then for _, u in ipairs(w.builders) do Let(G, u) end end
        else
            heldN, heldM = heldN + 1, heldM + w.m
            if w.kind == 'units' then heldU = 1 else heldO = 1 end
            if not w.held then
                local per = 1 / math.max(1, table.getn(w.builders))
                for _, u in ipairs(w.builders) do
                    if not Gone(u) and not u:IsPaused() and not u.EcoPaused then
                        u:SetPaused(true)
                        u.EcoPaused = true
                        G.held[u:GetEntityId()] = { u = u, rank = w.rank, m = w.m * per, e = w.e * per, kind = w.kind, target = tostring(u:GetFocusUnit() and u:GetFocusUnit():GetEntityId() or 0), tick = st.tick }
                    end
                end
            end
        end
    end
    G.heldN, G.heldM, G.room = heldN, heldM, room
    if heldN > 0 then G.minute.held = G.minute.held + 1 end
    G.minute.heldU = (G.minute.heldU or 0) + heldU
    G.minute.heldO = (G.minute.heldO or 0) + heldO
end

-- the units' account: their share of the income comes in, what they draw goes out; a unit is begun while it is not in debt,
-- or while the store stands well over the buffer with nothing better to do
local function Account(st, G, dt)
    local b = G.b
    local inc = b.prod + math.min(G.rate, G.naive or 0) * 0.5
    local share = ArmyShare(st)
    local cap = share * inc * 20 + 60
    G.unitCap = cap
    G.unitBal = math.max(-cap, math.min(cap, G.unitBal + (share * inc - b.ask.units - (b.supp or 0)) * dt))
end

-- the units are owed: their account holds more than 25 s of their share, and no factory makes any: a factory's turn is theirs
-- before the next engineer
function UnitTurn(st)
    local G = State(st)
    local b = G.b
    local Pa = Parity(st)
    if not b or (st.tick < K.armyFrom - Close(st) * (K.armyFrom - K.closeFrom) and not (Pa and Pa.Behind(st) > 0.1)) then return false end
    return b.ask.units < (G.floorU or 0) and G.unitBal > 0
end

-- (round 50, r50Hands) the engineers a small map gets whatever the armies say: r50_base at 2:00 and r50_per more a minute, to r50_max.
-- 0 elsewhere. Measured 2026-12-31 on SCMP_012, 013 and 016 (12 games): M28AI finishes three engineers a minute from 2:00 to 6:00 and we
-- one: 18 against 7 at 6:00, 12 extractors against 7, with 5 to 9 free points in our own cover at 3:00 and the mass store 71% full
function HandsLeast(st)
    if not st.L.r50Hands or not (st.r15m and st.r15m.small) or st.tick < 900 then return 0 end
    return math.min(st.L.r50_max or 18, math.floor((st.L.r50_base or 6) + (st.L.r50_per or 2.5) * math.max(0, st.tick - 1200) / 600))
end

local function FirstBy(st)
    -- (r19Open: with the enemy close by as well, one more every 20 s from 2:00)
    local clock = 0
    if st.L.r19Open then clock = math.min(K.engFirst, K.engOpen + math.max(0, st.tick - K.engFrom) / K.engEvery) end
    if Threat(st) >= 0.6 then return math.max(K.engClose, clock * 0.7) end
    local Pa = Parity(st)
    if Pa and Pa.Behind(st) >= 0.3 then return math.max(K.engClose + 2, clock * 0.8) end
    return math.max(clock, K.engFirst - Close(st) * (K.engFirst - K.engClose))
end

-- the engineers that come before the units
function EngineersFirst(st)
    return math.max(FirstBy(st), HandsLeast(st))
end

-- (round 19, r19Outlet) the units' account stands high: the T2 and T3 factories do not spend their share
function Credit(st)
    local G = State(st)
    return (G.unitCap or 0) > 0 and (G.unitBal or 0) > K.oCredit * G.unitCap
end

-- (round 23, r23Turn) every other turn of a factory is an engineer's while they are far under what is wanted, whatever the units
-- are owed. Measured 2026-12-29 on SCMP_007 with the share at 0.6 (b-tro-007-780-a): the units' account lay at its most from
-- 3:15 to 12:15, four factories could not spend it, every turn was theirs: 17 to 27 engineers with 30 to 110 wanted
function HandsTurn(st, factory, n)
    if Threat(st) >= 0.6 or n >= N(st, 'tuLess') * EngineersWant(st) then return false end
    factory.R23Hands = not factory.R23Hands
    return factory.R23Hands
end

function MayUnit(st)
    if not On(st) then return true end
    local G = State(st)
    local b = G.b
    if not b then return true end
    if G.oExpHold then return false end
    local Cap = CapPart(st)
    if Cap and not Cap.MayUnit(st) then return false end
    if (st.massRatio or 0) >= 0.7 then return true end
    if b.m >= math.max(K.oUnitMass, K.oUnitBufs * G.buf) and Out(st) then return true end
    if G.unitBal > 0 and (b.m > G.buf or b.ask.units < (G.floorU or 0)) then return true end
    if st.L.r61Float and import('/moho64ui/reforged/eco/float.lua').May(st) then return true end   -- (round 61)
    G.minute.unitsHeld = G.minute.unitsHeld + 1
    return false
end

-- ---------------------------------------------------------------------------------------------------------------
-- (round 23, r23Energy) never under a floor by the income: what is asked now says little about a minute from now. Measured
-- 2026-12-29 on SCMP_009: 640 to 720 energy from 9:00 to 12:00 with 83 to 107 mass made, then a store at nothing for minutes with
-- the mass full. M28AI makes about 10.5 for each mass at 8:00; a floor of 12 from 3:00 on cost extractors (65 against 79 at 10:00).
-- Half the reclaim of the last minute only: a field of wrecks ends, the generators stay
function EnergyFloor(st, G, want, coming)
    local b = G.b
    if b.pe >= N(st, 'eFloorFrom') then
        local lo, hi, at, to = N(st, 'eFloor'), N(st, 'eFloorBig'), N(st, 'eFloorAt'), N(st, 'eFloorTo')
        local f = lo + (hi - lo) * math.max(0, math.min(1, (b.prod - at) / math.max(1, to - at)))
        want = math.max(want, f * (b.prod + 0.5 * (G.naive or 0)))
    end
    G.eNeed = want
    local gap = math.max(0, want - b.pe)
    -- (a full store and far more made than asked: what is under way is finished, nothing new is begun. Not before 5:00: at
    -- 2:45 the store was 95% full with 65 asked of 120 made, a minute before four factories asked)
    if st.tick >= N(st, 'eStopTick') and (st.energyRatio or 0) > N(st, 'eStopStore') and b.pe > N(st, 'eStopOver') * b.askE then
        return math.min(gap, coming), 0
    end
    return gap, math.max(0, gap - coming)
end

local K26 = { cUpto = 400, cOver = 1.25 }
local function N26(st, k)
    local v = st.L['r26_' .. k]
    if v == nil then v = K26[k] end
    return v
end

-- energy ahead: what is asked now but for the upgrades, and what the upgrades will ask once the income is spent as it should
-- be; a net kept over it. The generators under way come off.
function EnergyWant(st)
    local G = State(st)
    local b = G.b
    if not b then return 0 end
    local coming = 0
    for _, j in ipairs(b.jobs) do
        if (j.ye or 0) > 0 then coming = coming + j.ye end
    end
    -- (round 26, r26Calm, 2026-12-30: the need follows what is asked at this moment, and one short peak begins a generator that stays. On
    -- small maps against M28AI, 32 games: from 4:00 to 10:00 half as much again made as asked, the store at 94 to 98%, one engineer of
    -- seven always on tier-1 generators, the mass store at 20%. Quiet for half a minute and the store full: none more)
    G.calmE = (G.calmE or b.askE) + (b.askE - (G.calmE or b.askE)) * 0.04
    if st.L.r26Calm and st.r15m and st.r15m.small and st.tick > 1800 and b.pe < N26(st, 'cUpto') and b.n.up + b.n.tech == 0
        and (st.energyRatio or 0) >= 0.9 and (st.massRatio or 1) < 0.6 and G.calmE * N26(st, 'cOver') <= b.pe then
        G.eNeed = G.calmE * N26(st, 'cOver')
        return 0, 0
    end
    -- (round 36, r36Calm; off) while the steps up are held for the hands (hands.lua) the need below still counts the energy of the steps
    -- that income would buy: SCMP_009 at 5:33, 14 of 29 engineers on generators, the store 100 % full from 6:00 to 8:00. The store full
    -- and a quarter more made than asked for half a minute: none more
    if st.L.r36Calm and st.tick > 2700 and st.tick < 4800 and b.n.up + b.n.tech == 0 and (st.energyRatio or 0) >= 0.9
        and G.calmE * N26(st, 'cOver') <= b.pe and import('/moho64ui/reforged/eco/hands.lua').On(st) then
        G.eNeed = G.calmE * N26(st, 'cOver')
        return 0, 0
    end
    local spend = GrowthShare(st) * (b.prod + G.trust * Sum(G.exp, 600, true) / 60)
    local others = b.ask.power + b.ask.mex + b.ask.store + b.ask.eng + b.ask.other
    local ups = math.max(b.ask.up + b.ask.tech, math.max(0, spend - others) * (st.tick > 2400 and 1 or 0.3))
    local upsE = 0
    for _, j in ipairs(b.jobs) do
        if j.kind == 'up' or j.kind == 'tech' then upsE = upsE + j.e end
        -- (round 23, r23Energy: what the generators under way ask ends when they stand. Counted, twelve hands on one asked for the
        -- next: 2,082 made with 627 asked at 14:00 on SCMP_012. Not before there is energy for big ones: at 2:00 it took the small
        -- ones away there, 7 extractors at 5:00 against 10)
        if j.kind == 'power' and st.L.r23Energy and b.pe >= N(st, 'eKeep') then upsE = upsE + j.e end
    end
    -- (our own growth of the last minute goes on)
    local H = G.prodHist or {}
    G.prodHist = H
    table.insert(H, { st.tick, b.prod })
    while H[2] and st.tick - H[1][1] > 600 do table.remove(H, 1) end
    local grow = math.max(K.growMin, math.min(K.growMax, b.prod / math.max(1, H[1][2])))
    G.growth = grow
    local need = (b.askE - upsE) * (1 + (grow - 1) * 0.6) + ups * K.energyPerMass * grow
    if st.L.r26Big then need = need + import('/moho64ui/reforged/eco/reclaim.lua').R26BigIn(st) * K.energyPerMass end   -- [r26]
    if st.isle and st.isle.on then   -- (round 22)
        local I = import('/moho64ui/reforged/isle.lua')
        local least, soon = I.LeastEnergy(st)
        need = math.max(need + soon + I.Unspent(st, b.prod, 0.5 * b.pe), least / K.energyLead)
    end
    if st.L.r23Energy then return EnergyFloor(st, G, need * K.energyLead, coming) end
    G.eNeed = need * K.energyLead
    return math.max(0, need * K.energyLead - b.pe), math.max(0, need * K.energyLead - b.pe - coming)
end

-- ---------------------------------------------------------------------------------------------------------------
-- hands and factories

-- the engineers wanted: they are the growth (extractors, reclaim, power): with the income, while there is work for them
function EngineersWant(st)
    local G = State(st)
    local inc = (G.b and G.b.prod or 5) + (G.naive or 0) * 0.7
    local t = (st.tick or 0) / 600
    local want = 5 + K.engPer * inc
    if Out(st, 'Cap') and CapFill(st) >= K.oCap then want = math.min(want, K.oCapEng) end
    local least = math.min(24, K.engLeast + K.engMin * t)
    if st.L.r27Spread then least = math.max(least, import('/moho64ui/reforged/eco/post.lua').Hands(st)) end   -- (round 27)
    if st.L.r29Hands then least = math.max(least, import('/moho64ui/reforged/eco/hands.lua').Want(st)) end   -- (round 29)
    local Cap = CapPart(st)
    local most = Cap and Cap.Engineers(st)
    if most then want, least = math.min(want, most), math.min(least, most) end
    -- (no more while many of them only look for something to reclaim: 61 were out for it with one at work at 9:04, F5h)
    local all, idle = st.eco.live and st.eco.live.engAll, G.idleRec or 0
    if all and idle > K.engIdle then want = math.min(want, all - idle + K.engIdle) end
    -- [r25] (r25Hands: none beside those without work. The clock's least gave way to nothing: 14 at 8:00 on SCMP_013, 5 to 7 without a job)
    if all and st.L.r25Hands and (G.jobless or 0) > N25(st, 'haMost') and Acts25(st) then
        local top = math.max(N25(st, 'haLeast'), all - G.jobless + N25(st, 'haMost'))
        want, least = math.min(want, top), math.min(least, top)
    end
    return math.min(K.engCap, math.max(least, want, HandsLeast(st)))
end

-- (round 19, r19Outlet) the land factories' steps once the first T2 one stands. Before: the T3 step first, by the only T2
-- factory (no T2 army at 12:00 in five games of five), then one T2 per 30 of income, two at once, none from T2 to T3
-- but the first; ten T1 factories made T1 tanks to 25:00
function OutTech(st, C, inc)
    local G = State(st)
    local up1, up2, airUp = 0, 0, 0
    for i = 1, table.getn(C.upgrading) do
        local r = C.upgrading[i]
        if r.air then airUp = airUp + 1 elseif r.tech == 1 then up1 = up1 + 1 elseif r.tech == 2 then up2 = up2 + 1 end
    end
    local n1, n2, n3 = C.landTier[1] - up1, C.landTier[2] - up2, C.landTier[3]
    local high = n2 + n3 + up1 + up2
    local need = UnitNeed(st)
    local have = (n2 + up1) * K.oDraw[2] + (n3 + up2) * K.oDraw[3]
    local least = inc >= K.oPerFrom and math.floor(inc / K.oPer) or 2
    G.oSay = string.format('need %.0f have %.0f, T1 %d T2 %d T3 %d going up %d and %d', need, have, n1, n2, n3, up1, up2)
    local at = 1
    for i = 1, table.getn(K.oUp) do if inc >= K.oUp[i] then at = at + 1 end end
    if (st.massRatio or 0) >= K.oUpStore then at = at + 1 end
    at = math.min(at, math.max(1, math.floor((C.landTier[1] + C.landTier[2] + n3) / 3)))
    -- (enemies at home: one at a time. None at all when they are stronger there held OzM1 at 6 T1 and 7 T2 from 15:00 to
    -- its end at 31:00)
    if Threat(st) >= 0.6 then at = 1 end
    local keep = (n2 + n3 >= K.oKeep0 and 0) or (n2 + n3 >= K.oKeep1 and 1) or 2
    local may1 = n1 > keep
    if up1 + up2 >= at then return nil end
    if n3 == 0 and up2 == 0 and n2 > 0 and inc >= K.t3At then
        local others = K.oHQ - (inc >= K.oHQInc and 1 or 0)
        if n2 >= others or not may1 then return 'land3' end
    end
    local more = have < need or high < least
    if high < K.oMost and may1 and (more or ((C.idleLand1 or 0) > 0 and G.b.m > 3 * G.buf)) then
        if not (n3 > 0 and n2 > 1 and high >= K.oThird and n3 + up2 < (n2 + up1) / 2) then return 'support' end
    end
    if n3 > 0 and n2 > 0 and have < need then return 'support3' end
    if airUp == 0 and C.airTier[2] + C.airTier[3] == 0 and C.airTier[1] > 0 and inc >= 110 then return 'air2' end
    return nil
end

-- the factories' next step (eco/factories.lua LiveTech: its census C): the first T2 land factory by the income, the T3 one once
-- the income carries it, T2 land factories with the income, a T2 air factory last
function TechWant(st, C)
    local G = State(st)
    local b = G.b
    if not b then return nil end
    local inc = b.prod + (G.naive or 0) * 0.5
    -- (round 22, r22Types: no tier-1 army allowed: the first step at once. With the income in the air isle.lua says the steps, the
    -- first of them by land as well)
    if st.L.r22Types and not (st.isle and st.isle.air) then
        local Ty = import('/moho64ui/reforged/types.lua')
        if Ty.NoT1(st) and C.landTier[2] + C.landTier[3] == 0 then
            return C.upgrading[1] == nil and inc >= Ty.K.t1Inc and C.landTier[1] >= 2 and 'land2' or nil
        end
    end
    local landUp, t3up = 0, false
    for i = 1, table.getn(C.upgrading) do
        local r = C.upgrading[i]
        if not r.air then
            landUp = landUp + 1
            if r.tech == 2 then t3up = true end
        end
    end
    -- (round 22: no land way to any enemy: the air first)
    if st.isle and st.isle.air then
        return import('/moho64ui/reforged/isle.lua').TechWant(st, C, inc, { K = K, UnitNeed = UnitNeed })
    end
    -- (round 57, r57Sky: an air factory to tier 3 against their tier-3 aircraft, before more of the land's)
    if st.L.r57Sky and import('/moho64ui/reforged/eco/sky.lua').On(st) then
        local w = import('/moho64ui/reforged/eco/sky.lua').TechWant(st, C, inc, table.getn(C.upgrading) - landUp)
        if w then return w end
    end
    local t2 = C.landTier[2] + C.landTier[3]
    if t2 > 0 and st.tick >= K.oFrom and Out(st, 'Steps') then return OutTech(st, C, inc) end
    if t2 == 0 then
        local Pa = Parity(st)
        if Pa and Pa.Hold(st) then return nil end
        if landUp == 0 and C.landTier[1] >= 2 and (inc >= K.t2At or st.tick >= K.t2By) then return 'land2' end
        return nil
    end
    if C.landTier[3] == 0 and not t3up and C.landTier[2] > 0 and inc >= K.t3At then return 'land3' end
    if landUp >= 2 then return nil end
    if t2 + landUp < math.min(K.t2Max, math.floor(inc / K.t2Per)) and C.landTier[1] - landUp > 1 then return 'support' end
    if C.airTier[2] + C.airTier[3] == 0 and C.airTier[1] > 0 and inc >= 110 then return 'air2' end
    return nil
end

-- land factories wanted (standing, going up and on their way): the hands to spend the income with
function FactoryWant(st, land, tick)
    local G = State(st)
    local b = G.b
    if not b then return 1 end
    -- (in the opening one factory until the energy is there: a second one asks 2,400 energy of a store the hydro and
    -- the engineers need)
    local open = st.L.r19Open and tick < K.openUntil
    if tick < (open and K.fac2Open or K.fac2At) and (st.massRatio or 0) < 0.6 then return 1 end
    if tick < 2400 and (st.energyIn or 0) < 100 then return 1 end
    local inc = b.prod + (G.naive or 0) * 0.5
    local n
    if open and (st.landT2 or 0) < 1 then
        n = 1 + math.floor(inc / K.facPerOpen + 0.3)
        if (st.energyRatio or 0) > 0.2 then
            if (st.massRatio or 0) > K.idle1 then n = n + 1 end
            if (st.massRatio or 0) > K.idle2 then n = n + 1 end
        end
        if st.L.r42Spend then return import('/moho64ui/reforged/eco/spend.lua').Factories(st, math.min(n, K.facOpenMax)) end   -- (round 42)
        return math.min(n, K.facOpenMax)
    end
    if (st.landT2 or 0) < 1 then
        n = 1 + math.floor(inc / K.facPer + 0.3)
        if (st.massRatio or 0) > 0.6 and tick > 1200 then n = n + 1 end
        if st.L.r62Fac and st.L.r62_facMore and tick >= 1800 and (st.massRatio or 0) >= (st.L.r62_facStore or 0.4) then n = n + st.L.r62_facMore end   -- (round 62)
        n = math.min(n, K.facMax)
        if st.L.r42Spend then n = import('/moho64ui/reforged/eco/spend.lua').Factories(st, n) end   -- (round 42)
    else
        n = math.min(24, 6 + math.floor(inc / K.facPer2))
        if (st.massRatio or 0) > 0.8 then n = n + 1 end
    end
    return n
end

-- (round 19, r19Outlet) an experimental (20,000 to 28,000 mass) begins when the store and the income carry it: begun at
-- 14:00 on 130 to 240 of income they stood unfinished to 40:00
function MayExp(st)
    local G = State(st)
    if not G.b then return false end
    -- (one at a time: eco/board.lua ExpAssist sends the spare hands to it, its builder dead or not)
    if K.oExpOne then
        for _, u in (st.brain:GetListOfUnits(categories.EXPERIMENTAL * categories.MOBILE, false) or {}) do
            if not Gone(u) and u:GetFractionComplete() < 1 then return false end
        end
    end
    -- (round 56, r56Exp: with a large income one has its own share of it, whatever the store)
    if st.L.r56Exp and import('/moho64ui/reforged/eco/exper.lua').May(st, G, Threat(st)) then return true end
    if G.b.prod >= K.oExpInc and ((st.massRatio or 0) >= K.oExpStore or G.b.m >= K.oExpMass) and (st.energyRatio or 0) >= 0.3 then return true end
    G.oExpNo = (G.oExpNo or 0) + 1
    return false
end

-- (round 19, r19Outlet) half a store, or oRichMass in it (a hundred storages hold 60,000)
function Rich(st)
    local b = State(st).b
    -- (at least half of oRichMass: half of the first minutes' store of 650 took hands off the reclaim, 13 made against 21 at
    -- 8:00 on SCMP_013)
    return b and (b.m >= K.oRichMass or ((st.massRatio or 0) >= K.oRich and b.m >= K.oRichMass / 2)) or false
end

-- (round 19, r19Outlet) the T3 engineers wanted while the store is half full
function TopWant(st)
    if st.L.r56Exp then   -- (round 56: hands for the experimental under way, whatever the store)
        local n = import('/moho64ui/reforged/eco/exper.lua').Top(st)
        if n > 0 then return n end
    end
    local G = State(st)
    if not G.b or G.b.prod < K.oExpInc or not Rich(st) then return 0 end
    return math.min(K.oTopMax, math.floor(G.b.prod / K.oTopPer))
end

-- (round 19, r19Outlet) at the unit cap the oldest T1 units make room for the T2 and T3 ones that the full store can pay:
-- T1 engineers without a job over oCapEng first, then the T1 army standing at home. A01 stood at 585 land units from
-- 34:00 to 40:00, 110 engineers and 125 T1 units among its 1,000, the store full and 32 factories idle
local function CapMakeRoom(st, G)
    -- (an experimental's builder at its place, and no room in the cap to begin: 26 factories took every place that came
    -- free, and it stood there from 33:45 to the end (OZprobe). No unit is ordered until it has begun, oExpWait at most)
    G.oExpHold = false
    if K.oExpRoom and Out(st, 'Exp') and CapFill(st) >= 0.98 then
        for _, e in (st.engineers or {}) do
            local j = not Gone(e) and e.ReforgedJob
            if j and j.kind == 'experimental' and j.x and e:IsUnitState('Building') and not e:GetFocusUnit() and st.tick - (e.R19Wait or st.tick) < K.oExpWait then
                e.R19Wait = e.R19Wait or st.tick
                G.oExpHold = true
            end
        end
    end
    if (st.massRatio or 0) < 0.5 or CapFill(st) < K.oCapHard or st.tick - (G.oGoneTick or -9999) < 50 then return end
    G.oGoneTick = st.tick
    local c = categories
    local list, eng = {}, 0
    for _, e in (st.engineers or {}) do
        if not Gone(e) and e:GetFractionComplete() >= 1 then eng = eng + 1 end
    end
    for _, e in (st.engineers or {}) do
        if not Gone(e) and e ~= st.acu and eng > K.oCapEng and Is(c.TECH1, e) and e:IsIdleState() and table.getn(list) < 4 then
            table.insert(list, e)
            eng = eng - 1
        end
    end
    if table.getn(list) < 4 and Threat(st) < 0.3 then
        for _, u in (st.brain:GetListOfUnits(c.MOBILE * c.LAND * c.TECH1 - c.ENGINEER - c.ANTIAIR - c.COMMAND, false) or {}) do
            if table.getn(list) >= 4 then break end
            if not Gone(u) and u:GetFractionComplete() >= 1 and not u:IsUnitState('Attacking') then
                local p = u:GetPosition()
                if VDist2(p[1], p[3], st.x, st.z) < 120 then table.insert(list, u) end
            end
        end
    end
    -- (no T1 left, the cap reached and the store full: the T2 army at home, four at a time (35 T3 factories stood
    -- idle 30 at a time with two); not the anti-air and the shields)
    if table.getn(list) == 0 and CapFill(st) >= 0.98 and (st.massRatio or 0) >= 0.9 and Threat(st) < 0.3 then
        for _, u in (st.brain:GetListOfUnits(c.MOBILE * c.LAND * c.TECH2 - c.ENGINEER - c.ANTIAIR - c.SHIELD - c.COMMAND, false) or {}) do
            if table.getn(list) >= 4 then break end
            if not Gone(u) and u:GetFractionComplete() >= 1 and not u:IsUnitState('Attacking') then
                local p = u:GetPosition()
                if VDist2(p[1], p[3], st.x, st.z) < 120 then table.insert(list, u) end
            end
        end
    end
    for _, u in ipairs(list) do
        -- (what is let go counts as lost in the score; the log says how much of it, so the exchange can be read without it:
        -- 20,700 of 37,000 lost in Ow1)
        G.oGoneM = (G.oGoneM or 0) + (((u:GetBlueprint() or {}).Economy or {}).BuildCostMass or 0)
        G.oGone = (G.oGone or 0) + 1
        if Is(c.TECH2, u) then G.oGone2 = (G.oGone2 or 0) + 1 end
        u:Kill()
    end
end

-- ---------------------------------------------------------------------------------------------------------------

local function Status(st, A, G)
    if st.tick - G.logTick < K.logTicks then return end
    G.logTick = st.tick
    local b, M, N = G.b, G.minute, G.n
    A.Log(st, 'grow', string.format('%s: makes %.1f, reclaim %.1f by %d engineers (%d at work), ahead %.0f in a minute, trust %.2f (fit %.2f); asked: up %.1f tech %.1f power %.1f mex %.1f store %.1f eng %.1f units %.1f fac %.1f def %.1f other %.1f; store %.0f of %.0f (buffer %.0f, bets need %.0f), energy %.0f of %.0f store %.0f%% need %.0f; upgrades %d, steps %d; this minute: sure %d, bets %d, no: share %d mass %d energy %d; dry %d s, held %d s, units waiting %d; in all: sure %d (dry %d), bets %d right %d wrong %d, lost %d, dry %d s; army share %.2f, engineers wanted %.0f; step held: %s; r25: loans %d, no: first %d hands %d army %d loan %d busy %d unsafe %d; paused %d, waiting %d, jobless %.1f',
        Clock(st.tick), b.prod, G.rate, G.engN, G.working or 0, Sum(G.exp, 600, true), G.trust, G.fit, b.ask.up, b.ask.tech, b.ask.power, b.ask.mex, b.ask.store, b.ask.eng, b.ask.units, b.ask.fac, b.ask.def, b.ask.other,
        b.m, b.cm, G.buf, G.need or 0, b.askE, b.pe, 100 * (st.energyRatio or 0), G.eNeed or 0, b.n.up, b.n.tech, M.sure, M.bet, M.noShare, M.noMass, M.noEnergy, M.dry, M.held, M.unitsHeld,
        N.sure, N.sureDry, N.bet, N.right, N.wrong, N.lost, N.dryS, ArmyShare(st), EngineersWant(st), G.techWhy or '-',
        M.loans, M.first, M.hands, M.army, M.loan, M.busy, M.unsafe, M.paused, table.getn(G.wait25), G.jobless or 0))
    if Out(st) then
        A.Log(st, 'grow', string.format('%s: outlet: %s; unit cap %.0f%%, let go %d (T2 %d, mass %.0f); units held %d s, others held %d s, account %.0f of %.0f; experimentals held for the store %d', Clock(st.tick), G.oSay or '-', 100 * CapFill(st), G.oGone or 0, G.oGone2 or 0, G.oGoneM or 0,
            G.minute.heldU or 0, G.minute.heldO or 0, G.unitBal or 0, G.unitCap or 0, G.oExpNo or 0) .. (st.L.r56Exp and import('/moho64ui/reforged/eco/exper.lua').Say(st) or ''))
    end
    G.techWhy = nil
    G.minute = NewMinute()
end

-- (round 23) the first hydro is still to come: one near home, the commander's opening running, under 100 energy made
function HydroWaited(st, untilTick)
    local o = st.eco and st.eco.opening
    return st.tick < untilTick and o ~= nil and o.hydro ~= nil and not o.done and (st.energyIn or 0) < 100
end

-- the opening's energy: until the first hydro (or 100 energy) stands, the engineers on extractors walk to their places but
-- do not build under a third of the store: the hydro takes 800, and dry at 2:00 it took forty seconds longer with the
-- factory standing still beside it
function OpenHold(st, A, G)
    if st.tick > 2700 or G.openFree then return end
    local o = st.eco.opening
    if not o or not o.ready then return end
    local free = (st.energyIn or 0) >= 100 or st.tick > 2600 or not o.hydro
    local hold = not free and (st.energyRatio or 1) < K.openE
    for _, e in (st.engineers or {}) do
        if not Gone(e) and e:GetFractionComplete() >= 1 then
            local k = e.EcoJob and tostring(e.EcoJob.key) or ''
            local mex = string.sub(k, 1, 3) == 'nb:' or string.sub(k, 1, 4) == 'mex:'
            -- (r19Open: and those on factories and the chained points: on 016 two factories begun at 1:35 kept the energy at nothing to 2:45)
            -- (r23Open: the same, to 2:45 only)
            if (st.L.r19Open or (st.L.r23Open and st.tick < N(st, 'opHold'))) and (string.sub(k, 1, 7) == 'factory' or string.sub(k, 1, 4) == 'r16:') then mex = true end
            if e.R18Held and not (hold and mex) then
                e.R18Held = nil
                e:SetPaused(false)
            elseif hold and mex and not e.R18Held and not e:IsPaused() then
                e.R18Held = true
                e:SetPaused(true)
            end
        end
    end
    if free then G.openFree = true end
end

function Step(st, A)
    if st.eco then State(st).K = K end
    if not A or not st.brain or not F() or not (st.L.r18Grow or st.L.r18Look) then return end
    local G = State(st)
    if st.tick - G.tick < 10 then return end
    local dt = math.min(5, (st.tick - G.tick) / 10)
    G.tick = st.tick
    Tune(st)
    if st.L.r19K then import('/moho64ui/reforged/eco/knobs.lua').Apply(st) end
    -- (the small-map rules of round 15 only with the enemy's start close by, and after 6:00 only while his army is about:
    -- measured 2026-12-28 against M28: 321 away 11:41 with them, 7:42 without; 361 away 13:08 with, 16:09 without)
    -- ([r25] by Threat0: the cover, the commander's place and the factory clock do not move with r25Threat)
    if st.L.r18Small then
        st.L.r15Small = Close(st) >= 0.5 and (st.tick < 3600 or Threat0(st) >= 0.3)
        -- (r19Loose, to try: those rules came from games against the Rush AI; only while his army is about)
        if st.L.r19Loose and Threat0(st) < 0.3 then st.L.r15Small = false end
        -- (round 22: those rules are the land army's)
        if st.L.r22Types and st.r22types and (st.r22types.noT1 or (st.r22types.noLand and st.isle and st.isle.on)) then st.L.r15Small = false end
    end
    if st.eco.live then
        local n, n0 = 0, 0
        for _, e in (st.engineers or {}) do
            if not Gone(e) and e:GetFractionComplete() >= 1 then
                n = n + 1
                -- [r25] (without work, or on the small things at home)
                local j = e.EcoJob
                if e ~= st.acu and ((j and j.small) or (not j and e:IsIdleState())) and not e:IsPaused() then n0 = n0 + 1 end
            end
        end
        st.eco.live.engAll = n
        G.jobless = (G.jobless or 0) + (n0 - (G.jobless or 0)) * N25(st, 'haSmooth')
    end
    if st.L.r18Grow then OpenHold(st, A, G) end
    Reclaim(st, A, G)
    G.idleRec = (G.idleRec or 0) + (math.max(0, (G.engN or 0) - (G.working or 0) * 4) - (G.idleRec or 0)) * 0.04
    G.threat = Threat(st)
    Checks(st, A, G)
    -- (only measuring, or while the opening plan runs: no more than that)
    if not st.L.r18Grow or (st.eco.plan and st.eco.plan.active) then return end
    Books(st, A, G)
    -- [r25]
    G.letGo = nil
    if G.b.prod >= N25(st, 'offAt') then G.off25 = true elseif G.b.prod < N25(st, 'onAt') then G.off25 = nil end
    if G.techSince and not FirstWaits(st, G) then G.techSince = nil end
    EndLoan(st, A, G)
    G.floorU, G.floor0 = UnitFloor(st), UnitFloor0(st)
    -- (round 19, r19Outlet: what the support factories' steps draw is taken off the units' firm part. With both in full the
    -- forecast and the valve kept the same share of the income twice, and the extractors' steps waited for it)
    if K.oOneBook and (G.b.supp or 0) > 0 then G.floorU, G.floor0 = math.max(0, G.floorU - G.b.supp), math.max(0, G.floor0 - G.b.supp) end
    Follow(st, A, G)
    if G.dry and Lent(st) then G.loan.dry = (G.loan.dry or 0) + 1 end   -- [r25]
    Account(st, G, dt)
    if st.L.r18Valve ~= false then Valve(st, A, G) end
    Pause25(st, G)
    if st.L.r19First then import('/moho64ui/reforged/eco/first.lua').Step(st, G) end
    G.want, G.wantNet = EnergyWant(st)
    if st.L.r31Early and G.b then   -- (round 31, eco/hands.lua)
        local gap = import('/moho64ui/reforged/eco/hands.lua').EnergyEarly(st) - G.b.pe
        if gap > 0 then
            local coming = 0
            for _, j in ipairs(G.b.jobs) do coming = coming + math.max(0, j.ye or 0) end
            G.want, G.wantNet = math.max(G.want, gap), math.max(G.wantNet or 0, gap - coming)
            G.early31 = (G.early31 or 0) + 1
        end
    end
    if Out(st, 'Cap') then CapMakeRoom(st, G) end
    Status(st, A, G)
    if st.L.r18Look and math.mod(math.floor(st.tick / 10), 15) == 0 and st.tick < 9000 then
        local p, B = st.eco.power, st.eco.board
        local on = {}
        for _, e in (st.engineers or {}) do
            local j = not Gone(e) and e.EcoJob
            local k = j and (string.gsub(tostring(j.key), ':.*', '')) or (Gone(e) and 'gone' or 'none')
            if e.EcoPaused then k = k .. '!' end
            on[k] = (on[k] or 0) + 1
        end
        local s = {}
        for k, v in on do table.insert(s, k .. ' ' .. v) end
        table.sort(s)
        LOG(string.format('GROW army %d %s made %.0f store %.0f e %.0f ask %.0f store %.0f%% need %.0f net %.0f growth %.2f | %s cool %s cap %s | held %d room %.1f hard %.1f floor %.1f | %s', st.index, Clock(st.tick), G.b.prod, G.b.m, G.b.pe, G.b.askE,
            100 * (st.energyRatio or 0), G.eNeed or 0, G.wantNet or 0, G.growth or 0, (p and p.r18Say) or '-', tostring(p and p.cooling), tostring(B and B.e1cPowerCap), G.heldN or 0, G.room or 0, G.b.commit, G.floorU or 0, table.concat(s, ', ')))
        if p then
            local no = {}
            for k, v in (p.r18No or {}) do table.insert(no, k .. ' ' .. v) end
            table.sort(no)
            if no[1] then LOG('GROW power refused ' .. table.concat(no, ', ')) end
            p.r18Say, p.r18No = nil, nil
        end
    end
end
