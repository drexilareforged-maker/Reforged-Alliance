-- Reforged AI, the economy (round 7, 2026-12-03 night): the job board.
--
-- Our own code from the plain description (archive/ai-plans/m28-clean-room-economy.md, features 1 and 9) and the
-- round's contract (archive/ai-plans/round-7-build-contract.md, "Jobs"). About once a second the zones we own or are
-- expanding into list their jobs (the providers: expand, power, reclaim, upgrades, factories); the board sorts them
-- (priority, then the zone's distance from home, then the key), frees the engineers whose job is over, and hands the
-- free engineers down the list: each job short of its build power gets the nearest free engineer of its tier or
-- better. What no engineer could take is the zone's `bpWanted`, and EngineersWanted turns it into the engineers the
-- factories should make. Engineers still free at the end get the spare actions, in the description's order: an empty
-- extractor in their zone or next door, a hand on a running upgrade, reclaim (mass under 60%), a hand on any
-- part-built building of ours, a walk to a zone that wants build power, a hand on a busy air factory.
--
-- Exports: Step(st, A), EngineersWanted(st, A), PartBuilt(st, A, zone, cat) (finish-first, for the providers),
-- NoteOrdered(st, tier) (a factory module that ordered an engineer takes it off this tick's count).
-- State: st.eco.board; on each engineer it assigns, eng.EcoJob = { key, zone (id), since (tick), ... }.

-- ---------------------------------------------------------------------------------------------------------------
-- numbers (the tuning may change them)

local kEveryTicks = 9             -- the board runs about once a second (the driver calls every 10 to 20 ticks)
local kIdleTicks = 20             -- an engineer idle this long (no orders) is free again: about 2 s
local kMissingCycles = 2          -- a job's key absent this many cycles in a row: its engineers are free
local kQuickIdleTicks = 25        -- idle at the first look after its start: the order did not take ...
local kCoolTicks = 100            -- ... and that job is left alone this long (10 s), so no engineer loops on it
local kOrphanMaxTicks = 1200      -- an engineer still building for a job that vanished finishes, 2 minutes at most
local kStartTries = 3             -- engineers tried on one job per cycle when its Start says no (the first, two more)
local kMayGoTries = 4             -- engineers refused by safety's route check before a job is left this cycle
local kMaxPerJobPerCycle = 10     -- engineers given to one job in one cycle (when it wants over 2x what one gives)
local kEpsilonBP = 0.5            -- build power short by less than this is no shortage
local kRunMemoryTicks = 300       -- an engineer that ran is not sent back to a zone that saw a run this recently

-- pulling an engineer up from a much less urgent job that has not started building (description 1a)
local kPullMaxPriority = 40       -- jobs this urgent may pull (power, reclaim at a mass stall, the zone's extractors)
local kPullGap = 30               -- from a job at least this much less urgent
local kPullRange = 150            -- from no farther than this
local kMaxPullsPerCycle = 3

-- engineers wanted from the factories
local kTierBP = { 5, 12.5, 30 }   -- build power of an engineer by tier
local kRoundSlack = 0.25          -- unmet build power under a quarter of an engineer asks for none
local kMaxQueued = 6              -- engineers in production at once, at most
local kEngCapBase = 8             -- engineers in all, at most: 8 + 1.5 per mass/s of income (smoothed) ...
local kEngCapPerMass = 1.5
local kEngCapMax = 150            -- ... and never more than this
local kShortMassRatio = 0.10      -- mass storage under this with spending above income: no engineers at all

-- round 8, track E3 (st.L.eco_e3; off unless asked: archive/ai-plans/round-8-plan.md): an engineer cap by game time,
-- kE3Caps[i] at kE3Ticks[i] (45 / 75 / 100 / 120 at 6 / 8 / 10 / 12 minutes), straight lines between, 45 before 6:00
-- and 120 after 12:00; EngineersWanted asks for none at or above it. Module fields, not locals (the upvalue limit).
kE3Ticks = { 3600, 4800, 6000, 7200 }
kE3Caps = { 45, 75, 100, 120 }

-- round 9, E1b, the early rule (st.L.eco_e1b; off by default: archive/ai-plans/round-9-plan.md section 2). Module
-- fields, not locals (the upvalue limit). With the flag off nothing below is read.
kE1bAssistRatio = 0.8       -- with the mass store over this, every engineer at home with nothing to build guards (helps)
kE1bAssistKeep = 0.7        --     the nearest factory, and keeps at it while the store stays over this
kE1bHomeRadius = 120        -- (at home: in the home zone, or this near our start)
kE1bPullRange = 300         -- under the energy floor (eco/power.lua's e1bUnder) a power job pulls engineers up from
kE1bMaxPulls = 8            --     jobs at least kPullGap less urgent from this far, this many a cycle in all, ...
kE1bPullsPerJob = 3         --     ... and up to this many into one job (else one, from 150, three a cycle)

-- round 10, E1c, the reference line (st.L.eco_e1c; off by default: archive/ai-plans/round-10-plan.md, "Eco (E1c)"; the
-- ranks and multipliers are eco/pace.lua's st.eco.e1c). Module fields, not locals. With the flag off nothing below is
-- read. The jobs of factories ('factory:'), extractors ('mex:', 'nb:', 'far:') and energy ('power:', but storage and
-- old power) that are behind take their item's rank priority (pace's kE1cRaisePrio: the most behind first; the
-- job's own priority kept as a thousandth, for the order within an item), their build power times the item's
-- multiplier (1 + 2 x the shortfall; the walks to other zones, 'nb:' and 'far:', take that many more engineers too).
-- Jobs this urgent keep their own priority (power at 10 and 15, hydros under the floor):
kE1cKeepPriority = 15
kE1cPowerShare = 0.334      -- at most this share of our standing engineers (the commander left out) on power jobs
kE1cPowerMin = 1            --     (an EcoJob key starting 'power'), and this many at least

-- round 11, E1d, M28's observed opening (st.L.eco_e1d; eco/script.lua; archive/ai-plans/round-11-plan.md). While the
-- script runs (st.eco.script.active) its builders (eng.EcoScript) are not the board's (nor after it, in its tail, while
-- they walk to their builds), and the other engineers get only the jobs of these kinds, hands on part-built buildings
-- (keys with ':help:') and the spare actions, but an extractor of their own: the script's builds are M28's whole
-- order. Module fields; with the flag off nothing is read.
kE1dBoardKinds = { reclaim = true }
kE1dBoardHelp = true
kE1dSpareMex = false

-- spare actions (feature 9's idle engineers)
local kSparePerCycle = 30         -- engineers given a spare action per cycle, at most (the rest next cycle)
local kSpareRetryTicks = 30       -- an engineer that found nothing to do is asked again after this
local kSpareMaxTicks = 900        -- a spare action is looked at again after this (90 s)
local kMexHoldTicks = 200         -- an extractor's place held this long by its builder
local kUpgradeHelpRange = 150
local kUpgradeHelpers = 3         -- hands on a running upgrade (about three T1 engineers when power is fine) ...
local kUpgradeHelpersRich = 5     -- ... more with the energy store over 90%
local kRichEnergyRatio = 0.9
local kSpareReclaimBelow = 0.6    -- spare engineers reclaim while mass storage is under 60% ...
local kSpareReclaimStop = 0.9     -- ... and stop at 90%
local kSpareReclaimReach = 40     -- the props within this of the engineer
local kSpareReclaimMin = 2        -- mass of a prop worth the trip
local kSpareReclaimItems = 6      -- props queued per engineer
local kNoReclaimTicks = 300       -- a cell where nothing was found is not searched again for 30 s
local kReclaimCell = 32
local kReclaimEnemyRange = 30     -- no reclaim with an enemy fighting unit this near the prop
local kHelpBuildRange = 120       -- a part-built building of ours within this
local kHelpBuildHelpers = 4
local kWalkRange = 500            -- a zone wanting build power within this
local kAirHelpRange = 250
local kAirHelpers = 4

-- zones and logging
local kZonePad = 40               -- a zone's reach: its farthest point from the centre and this
local kZoneMinRadius = 50
local kLogTicks = 600             -- the status line, once a game minute
local kMaxWarnings = 10

local kProviderNames = { 'expand', 'power', 'reclaim', 'upgrades', 'factories', 'defence', 'front' }   -- ('front': round 20, the point behind the army's line, nothing without r20Point; 'defence': round 13 A, P3's eco/defence.lua; lists nothing without r13Def)

-- ---------------------------------------------------------------------------------------------------------------
-- the other modules, loaded on first use (pcall: a missing or broken one is skipped). Not at this file's load: a
-- provider that imports this file for PartBuilt would make the two loads wait on each other.

local Providers                   -- { { name, Jobs }, ... }
local SafetyMayGo, ZonesZoneAt
local RecBig, RecBigWant          -- [r26] (r26Big: the crew for the fields of wrecks)
local RecR12Spare, RecDone        -- (round 12, P2: reclaim.lua's reclaim by value, and its jobs' Done test)

local function LoadModules()
    if Providers then return end
    Providers = {}
    local have, missing = {}, {}
    for i = 1, table.getn(kProviderNames) do
        local name = kProviderNames[i]
        local ok, m = pcall(import, '/moho64ui/reforged/eco/' .. name .. '.lua')
        local jobs = ok and type(m) == 'table' and rawget(m, 'Jobs')
        if type(jobs) == 'function' then
            table.insert(Providers, { name = name, Jobs = jobs })
            table.insert(have, name)
        else
            table.insert(missing, name)
        end
        if name == 'reclaim' and ok and type(m) == 'table' then
            if type(rawget(m, 'R12Spare')) == 'function' then RecR12Spare = rawget(m, 'R12Spare') end
            if type(rawget(m, 'R12Done')) == 'function' then RecDone = rawget(m, 'R12Done') end
            RecBig, RecBigWant = rawget(m, 'R26Big'), rawget(m, 'R26BigWant')
        end
    end
    local ok, m = pcall(import, '/moho64ui/reforged/eco/safety.lua')
    if ok and type(m) == 'table' and type(rawget(m, 'MayGo')) == 'function' then SafetyMayGo = rawget(m, 'MayGo') end
    ok, m = pcall(import, '/moho64ui/reforged/eco/zones.lua')
    if ok and type(m) == 'table' and type(rawget(m, 'ZoneAt')) == 'function' then ZonesZoneAt = rawget(m, 'ZoneAt') end
    LOG(string.format('Reforged eco board: job providers %s; missing %s; route check %s', table.concat(have, ', '),
        missing[1] and table.concat(missing, ', ') or 'none', SafetyMayGo and 'on' or 'off'))
end

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local function On(st)
    local L = st.L or {}
    if L.eco_board == false then return false end
    return (L.m28eco or L.eco_board) and true or false
end

local function BoardState(st)
    st.eco = st.eco or {}
    local b = st.eco.board
    if not b then
        b = { cycle = 0, errors = 0, cool = {}, noReclaim = {}, radius = {}, zoneUnmet = {}, jobs = {},
              stats = { starts = 0, refused = 0, pulls = 0, quick = 0, spare = 0 } }
        st.eco.board = b
    end
    return b
end

local function Fault(st, b, where, why)
    b.errors = (b.errors or 0) + 1
    if b.errors <= kMaxWarnings then
        WARN(string.format('Reforged eco board army %d: %s: %s', st.index or 0, tostring(where), tostring(why)))
    end
end

local function IdOf(u)
    return tostring(u:GetEntityId())
end

local function TierOf(A, u)
    local f = A.Fact(u:GetUnitId())
    local t = (f and f.tech) or 1
    if t < 1 then return 1 elseif t > 3 then return 3 end
    return t
end

local function ClampTier(t)
    t = math.floor(tonumber(t) or 1)
    if t < 1 then return 1 elseif t > 3 then return 3 end
    return t
end

-- (building or helping a building along: such an engineer is not taken off its work)
local function Busy(e)
    return e:IsUnitState('Building') or e:IsUnitState('Repairing')
end

-- idle (no orders) for kIdleTicks, as seen by the board's own looks
local function IdleLong(e, rec, tick)
    if e:IsIdleState() then
        if not rec.idleSince then rec.idleSince = tick end
        return tick - rec.idleSince >= kIdleTicks
    end
    rec.idleSince = nil
    return false
end

local function KindOf(key)
    local i = string.find(key, ':', 1, true)
    if i then return string.sub(key, 1, i - 1) end
    return key
end

-- (round 11, E1d) the script (eco/script.lua) runs now
local function E1dHolds(st)
    local S = st.eco and st.eco.script
    return (S and S.active) and true or false
end

-- (E1d) the script keeps its builders now: while it runs, and after its hand-over while its engineers on their way
-- have not begun their builds (its tail)
local function E1dKeeps(st)
    local S = st.eco and st.eco.script
    return (S and (S.active or S.tail)) and true or false
end

-- (round 12, P2, TEST ONLY: st.L.eco_r12prof) the engine's profile clock into st.eco.prof (eco.lua's timers): the time
-- since t0 added to the named timer, the clock now returned; nil without the flag. No decision reads it
local PClock = rawget(_G, 'GetSystemTimeSecondsOnlyForProfileUse')
local function PT(st, name, t0)
    local P = st.eco and st.eco.prof
    if not (P and PClock and t0 and st.L.eco_r12prof) then return nil end
    local now = PClock()
    P.t[name] = (P.t[name] or 0) + now - t0
    P.n[name] = (P.n[name] or 0) + 1
    return now
end

-- (round 12, P2) the board after the plan's hand-over: st.L.eco_r12board on, the calculator's plan not running
local function R12(st)
    local L = st.L
    if not (L and L.eco_r12board) then return false end
    local P = st.eco and st.eco.plan
    return not (P and P.active)
end

local function PointKey(x, z)
    return string.format('%d:%d', math.floor(x + 0.5), math.floor(z + 0.5))
end

-- an engineer that ran lately is not sent back into a zone that saw a run lately (outside home)
local function RanBlock(f, zone, tick)
    if not f.ran or not zone or zone.home then return false end
    return zone.lastRunTick ~= nil and tick - zone.lastRunTick < kRunMemoryTicks
end

-- safety's route check; only a false from it refuses (a missing module or an error lets the engineer go)
local function MayGoOk(st, A, b, eng, x, z)
    if not SafetyMayGo then return true end
    if st.L and st.L.eco_safety == false then return true end
    local ok, res = pcall(SafetyMayGo, st, A, eng, x, z)
    if not ok then
        Fault(st, b, 'safety.MayGo', res)
        return true
    end
    return res ~= false
end

-- (the engineer's old orders are cleared first: a Start that only adds an order, a guard or a repair, would otherwise
-- wait behind a spare action's queue of props)
local function CallStart(st, A, b, job, eng)
    IssueClearCommands({ eng })
    local ok, res = pcall(job.Start, st, A, eng)
    if not ok then
        Fault(st, b, 'Start ' .. job.key, res)
        return false
    end
    return res and true or false
end

-- the zone a place belongs to: zones.ZoneAt, or the nearest centre
local function ZoneOfPos(st, x, z)
    if ZonesZoneAt then
        local ok, zr = pcall(ZonesZoneAt, st, x, z)
        if ok and type(zr) == 'table' then return zr end
    end
    local zones = st.eco and st.eco.zones
    if type(zones) ~= 'table' then return nil end
    local best, bestD
    for i = 1, table.getn(zones) do
        local zr = zones[i]
        if type(zr) == 'table' and zr.x and zr.z then
            local d = VDist2(x, z, zr.x, zr.z)
            if not bestD or d < bestD then best, bestD = zr, d end
        end
    end
    return best
end

-- (E1b) the assist rule on: the flag, and the mass store over kE1bAssistRatio
local function E1bAssistOn(st)
    return (st.L and st.L.eco_e1b and (st.massRatio or 0) > kE1bAssistRatio) and true or false
end

-- (E1b) a place at home: in the home zone, or within kE1bHomeRadius of our start
local function E1bHome(st, x, z)
    if st.x and st.z and VDist2(x, z, st.x, st.z) <= kE1bHomeRadius then return true end
    local zr = ZoneOfPos(st, x, z)
    return (zr ~= nil and zr.home) and true or false
end

-- how far a zone's buildings may stand from its centre (its farthest point and a margin), kept per zone
local function ZoneRadius(b, zone)
    local key = zone.id or 0
    local r = b.radius[key]
    if r then return r end
    r = 0
    local pts = zone.points or {}
    for i = 1, table.getn(pts) do
        local p = pts[i]
        local px, pz = p.x or p[1], p.z or p[2]
        if px and pz then r = math.max(r, VDist2(zone.x, zone.z, px, pz)) end
    end
    r = math.max(kZoneMinRadius, r + kZonePad)
    b.radius[key] = r
    return r
end

-- our extractors and factories on their way up a tier, this tick, by id
local function Upgrading(st, A, b)
    local tick = st.tick or GetGameTick()
    if b.upTick == tick and b.ups then return b.ups end
    local ups = {}
    local lists = { st.mexes or {}, st.factories or {} }
    for l = 1, 2 do
        local list = lists[l]
        for i = 1, table.getn(list) do
            local u = list[i]
            if not A.Gone(u) and u:IsUnitState('Upgrading') then
                local x, z = A.PosOf(u)
                table.insert(ups, { u = u, x = x, z = z, id = IdOf(u) })
            end
        end
    end
    table.sort(ups, function(a, c) return a.id < c.id end)
    b.ups, b.upTick = ups, tick
    return ups
end

-- (the new unit an upgrade builds stands where the old one is: it is helped through the old one, not repaired)
local function IsUpgradeProduct(ups, x, z)
    for i = 1, table.getn(ups) do
        local u = ups[i]
        if math.abs(u.x - x) < 1.5 and math.abs(u.z - z) < 1.5 then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------------------------------------------
-- finish first: the providers' helper

-- A part-built building (fraction < 1) of ours of category `cat` in the zone, the furthest along first (ties by id),
-- or nil. Upgrades under way are not counted (they are helped by guarding the upgrading unit).
function PartBuilt(st, A, zone, cat)
    if not st or not A or not st.brain or type(zone) ~= 'table' or not zone.x or not zone.z then return nil end
    LoadModules()
    local b = BoardState(st)
    local want = (cat or categories.STRUCTURE) * categories.STRUCTURE
    local found = st.brain:GetUnitsAroundPoint(want, A.Ground(zone.x, zone.z), ZoneRadius(b, zone), 'Ally') or {}
    local ups = Upgrading(st, A, b)
    local best, bestFrac, bestId
    for i = 1, table.getn(found) do
        local u = found[i]
        if not A.Gone(u) and u:GetArmy() == st.index then
            local frac = u:GetFractionComplete()
            if frac < 1 then
                local ux, uz = A.PosOf(u)
                local inZone = true
                if ZonesZoneAt then
                    local zr = ZoneOfPos(st, ux, uz)
                    inZone = (zr == nil) or zr.id == zone.id
                end
                if inZone and not IsUpgradeProduct(ups, ux, uz) then
                    local id = IdOf(u)
                    if not best or frac > bestFrac or (frac == bestFrac and id < bestId) then
                        best, bestFrac, bestId = u, frac, id
                    end
                end
            end
        end
    end
    return best
end

-- ---------------------------------------------------------------------------------------------------------------
-- 1. the jobs of every zone we own or are expanding into, sorted, one per key

-- (round 10, E1c) the reference line's item a job serves, by its key: 'fac', 'mex', 'energy' or nil
local function E1cItem(key)
    if string.sub(key, 1, 8) == 'factory:' then return 'fac' end
    if string.sub(key, 1, 6) == 'power:' then
        if string.find(key, ':estore', 1, true) or string.find(key, ':old', 1, true) then return nil end
        return 'energy'
    end
    local k = KindOf(key)
    if k == 'mex' or k == 'nb' or k == 'far' then return 'mex' end
    return nil
end

-- (E1c) each job's item, and the jobs of the items behind raised: their item's rank priority (the most behind first),
-- the build power times its multiplier (and more engineers on the walks to other zones); urgent jobs (kE1cKeepPriority
-- or lower) keep their own priority
local function E1cRaise(st, all)
    local E = st.eco and st.eco.e1c
    local raise, mul = (E and E.raise) or {}, (E and E.mul) or {}
    for i = 1, table.getn(all) do
        local job = all[i]
        local it = E1cItem(job.key)
        job.e1cItem = it
        job.e1cPower = string.sub(job.key, 1, 5) == 'power'
        local p = it and raise[it]
        -- (round 18: a raise never lowers; generators at 17 fell to the reference's rank behind everything, from 4:20 to
        -- 7:20 none was begun with six engineers free, and the energy ran out)
        if p and job.priority > kE1cKeepPriority and not (st.L.r18Grow and p + job.priority / 1000 > job.priority) then
            local m = mul[it] or 1
            job.priority = p + job.priority / 1000
            job.bp = job.bp * m
            local k = KindOf(job.key)
            -- (round 12, P2: not with its flag: the neighbour job's want is the engineers on it, so the multiplier
            -- ratcheted it up every cycle, 70 to 80 engineers on walks)
            if job.maxEngineers and (k == 'nb' or k == 'far') and not R12(st) then job.maxEngineers = math.ceil(job.maxEngineers * m) end
            job.e1cRaised = true
        end
    end
end

-- (E1c) the engineers on power jobs now and the most there may be (nil, nil without the flag)
local function E1cPower(st, A, b)
    b.e1cPowerOn, b.e1cPowerCap = nil, nil
    if not (st.L and st.L.eco_e1c and st.eco and st.eco.e1c) then return end
    local n, on = 0, 0
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        if not A.Gone(e) and e ~= st.acu and e:GetFractionComplete() >= 1 then
            n = n + 1
            local rec = e.EcoJob
            if rec and not rec.spare and type(rec.key) == 'string' and string.sub(rec.key, 1, 5) == 'power' then on = on + 1 end
        end
    end
    b.e1cPowerOn = on
    b.e1cPowerCap = math.max(kE1cPowerMin, math.floor(n * kE1cPowerShare))
    -- (round 23, r23Hydro: the first hydro's job asks two, and a third of five is one: it stood at 2:43 on SCMP_016)
    if st.L.r23Hydro and st.eco.grow and st.eco.grow.K then
        local Gr = import('/moho64ui/reforged/eco/grow.lua')
        -- (the commander with the hydro's engineer is one of the two: a second one was missing at an extractor on SCMP_012)
        local oj = st.eco.opening and st.eco.opening.job
        if Gr.HydroWaited(st, Gr.N(st, 'hyUntil')) then b.e1cPowerCap = math.max(b.e1cPowerCap, Gr.N(st, 'hyMin') - ((oj and oj.hydro) and 1 or 0)) end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- round 12, P2 (st.L.eco_r12board; archive/ai-plans/round-12-plan.md, P2): the board after the plan's hand-over, and
-- whenever the plan does not run. Module fields, not locals (the upvalue limit). With the flag off nothing below is
-- read and b.r12 is nil.
--   reclaim         by value (eco/reclaim.lua's R12Spare: the best cell near the engineer, no stop at high mass), in
--                   passes between the bands of jobs (R12Assign): after the jobs under kR12ReclaimPrio (urgent power,
--                   extractors) free engineers reclaim until kR12ReclaimShare of our standing engineers (the
--                   commander left out) do (the floor); the jobs to kR12ReclaimExtraPrio next (they leave reclaimers
--                   alone while the floor is not passed); then every free engineer left reclaims; the jobs past it
--                   (helping upgrades, late factories, storage, wrecks) take only what is still free. On a full mass
--                   store: trees for energy while energy is short, else no reclaim past the floor. The factories make
--                   engineers for it (eco/factories.lua) while recWant (some engineer found reclaim this cycle)
--   extractors      every extractor job ('mex:', 'nb:'; eco/expand.lua lists one for each reachable empty point of a
--                   near zone) at kR12MexPrio, after urgent power and ahead of the floor and the reference's items;
--                   at most kR12MexShare of the engineers on them (after an early hand-over with 50 points open they took
--                   every engineer for 12 minutes on a full mass store); with the store over kR12FacFloat the factory jobs
--                   come first (kR12FloatFacPrio)
--   factories       at most kR12FactoryShare of them on factory jobs (keys 'factory:'; the help on part-built ones too)
--   power first     energy short (the stall manager's energy stall, power stalled, the store under kR12EnergyLow
--                   with spending over income, or the mass store full with the energy store under kR12FloatEnergy):
--                   power jobs at kR12PowerPrio at the latest, up to kR12PowerShare on power (in place of E1c's third),
--                   and each power job short of build power pulls engineers off any less urgent job but extractors that is not
--                   building, from up to kR12PowerPullRange, kR12PowerPulls a cycle; those the stall manager paused
--                   too (switched back on for it)
--   the float       the mass store over kR12FloatRatio with energy fine: a free engineer first helps the nearest
--                   factory that is building (within kR12AssistRange, kR12AssistMax a factory), then its extractor,
--                   the reclaim by value, an upgrade, a part-built building, a walk, an air factory. At kR12FullRatio
--                   with the floor met no more spare reclaim
--   the log         a line a minute ('r12'): idle engineers (now, the median and most of the minute's looks), on
--                   reclaim / factories / power against their bounds, the time the mass store stood full, the mass
--                   lost to the full store (the engine's Economy_AccumExcess_Mass), reclaimed, extractors, the walks
--                   to extractors (over kR12WalkLong)
kR12ReclaimShare = 0.2
kR12ReclaimMin = 1
kR12FloorFrom = 5          -- (2026-12-05, P1) no reclaim floor under this many engineers
kR12ReclaimPrio = 20
kR12ReclaimExtraPrio = 92
kR12PassMax = 40
kR12FactoryShare = 0.25
kR12FactoryMin = 2
kR12PowerShare = 0.6
kR12PowerPrio = 15
kR12MexPrio = 18
kR12MexShare = 0.5          -- at most this share of our standing engineers on extractor jobs (kR12MexMin at least)
kR12MexMin = 2
kR18MexShare = 0.65         -- (round 18: with eco/grow.lua)
kR12FacFloat = 0.9          -- the mass store this full: factory jobs (and their help) at kR12FloatFacPrio, before extractors
kR12FloatFacPrio = 16
kR12EnergyLow = 0.3
kR12FloatEnergy = 0.9
kR12PowerPullRange = 400
kR12PowerPulls = 6
kR12FloatRatio = 0.85
kR12AssistRange = 150
kR12AssistMax = 6
-- (round 19, r19Outlet: with the store half full (eco/grow.lua Rich) the spare hands go to an experimental under way, kExpHands of them, within kExpRange)
kExpKeep = 0.2
kExpHands = 24
kExpRange = 250
kR12FullRatio = 0.99
kR12WalkLong = 600
kR12LogTicks = 600

-- (R12) energy short now
local function R12EnergyShort(st)
    local S = st.eco and st.eco.stall
    if S and S.energy then return true end
    local pw = st.eco and st.eco.power
    if pw and pw.stalled then return true end
    -- (the mass store going to waste while the energy store is not well up: the energy is what holds the spending)
    if (st.massRatio or 0) >= kR12FullRatio and (st.energyRatio or 1) < kR12FloatEnergy then return true end
    return (st.energyRatio or 1) < kR12EnergyLow and (st.energyAsk or 0) > (st.energyIn or 0)
end

-- (R12) do our engineers cross water (hover, amphibious)? Looked at once, on the first standing engineer, for
-- eco/expand.lua and Gather (st.eco.r12wet; nil: not known yet). Off with kR12Wet false: the 10 points reached only
-- over water on Seton's added no extractor (47 at 12:00 without, 46 with) and made the sim four times slower (the
-- raiders' CanPathTo searches in ai.lua, 13 ms a call, 44 s from 9:00 to 10:30)
kR12Wet = false
local function R12Wet(st, A)
    if st.eco.r12wet ~= nil then return end
    -- ([r17-2a] r17Wet: on at Advanced and Extreme, ai.lua's R17a4 block)
    if not (kR12Wet or (st.L and st.L.r17Wet)) then
        st.eco.r12wet = false
        return
    end
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        if not A.Gone(e) and e:GetFractionComplete() >= 1 then
            local bp = e:GetBlueprint()
            local mt = bp and bp.Physics and bp.Physics.MotionType
            st.eco.r12wet = (mt == 'RULEUMT_Hover' or mt == 'RULEUMT_Amphibious' or mt == 'RULEUMT_AmphibiousFloating') and true or false
            LOG(string.format('Reforged eco board army %d: r12: our engineers move by %s; points over water %s', st.index or 0,
                tostring(mt), st.eco.r12wet and 'taken' or 'left'))
            return
        end
    end
end

-- (R12) the standing engineers, those on reclaim and on factory jobs now, the bounds, and the energy (each cycle,
-- after the finished jobs were let go)
local function R12Count(st, A, b)
    local n, rec, fac, mex, big = 0, 0, 0, 0, 0
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        if not A.Gone(e) and e ~= st.acu and e:GetFractionComplete() >= 1 then
            n = n + 1
            local j = e.EcoJob
            local key = j and j.key
            if type(key) == 'string' then
                if j.big26 and e.EcoReclaim and e.EcoReclaim.mode == 'big26' then
                    big = big + 1   -- [r26] (the wrecks' crew: no part of the reclaim's share)
                elseif j.small then
                    -- [r25] (on the small things at home: no part of the reclaim's share)
                elseif j.spare == 'reclaim' or string.sub(key, 1, 8) == 'reclaim:' then
                    rec = rec + 1
                elseif string.sub(key, 1, 8) == 'factory:' then
                    fac = fac + 1
                elseif string.sub(key, 1, 4) == 'mex:' or string.sub(key, 1, 3) == 'nb:' then
                    mex = mex + 1
                end
            end
        end
    end
    local R = b.r12
    R.n, R.recOn, R.facOn, R.mexOn, R.bigOn = n, rec, fac, mex, big
    local K = st.L.r18Grow and st.eco.grow and st.eco.grow.K
    R.mexCap = math.max(kR12MexMin, math.ceil(n * ((K and K.mexShare) or kR12MexShare)))
    if st.L.r27Post then R.mexCap = R.mexCap + import('/moho64ui/reforged/eco/post.lua').Room(st) end   -- (round 27)
    if st.L.r27_mexShare then R.mexCap = math.max(R.mexCap, math.ceil(n * st.L.r27_mexShare)) end
    R.recFloor = math.max(kR12ReclaimMin, math.ceil(n * ((K and K.recShare) or kR12ReclaimShare)))
    -- (2026-12-05, P1: no reclaim floor while we have fewer than kR12FloorFrom engineers: at seed 3 the one engineer
    -- left after the early hand-over was held on reclaim for ten minutes)
    if n < ((K and K.recFrom) or kR12FloorFrom) then R.recFloor = 0 end
    -- (round 26, r26Rec, 2026-12-30: a small map. Under eight engineers nobody was sent for the rocks, and the small-map rules allow
    -- eight: 0 to 670 mass gathered by 5:00 to M28AI's 230 to 1,460. A floor only by what lies in the home zone in items of 10 and
    -- more was no better than none: 3 later, 3 earlier of 19)
    if st.L.r26Rec and st.r15m and st.r15m.small and st.tick >= (st.L.r26_recAt or 900) and n >= (st.L.r26_recFrom or 4) then
        R.recFloor = math.max(R.recFloor, math.ceil(n * (st.L.r26_recShare or 0.35)))
    end
    if st.L.r29Hands then R.recFloor = math.max(R.recFloor, import('/moho64ui/reforged/eco/hands.lua').Floor(st, n)) end   -- (round 29)
    R.facCap = math.max(kR12FactoryMin, math.floor(n * kR12FactoryShare))
    -- (round 62, r62Fac; off) more hands at the factories while mass lies unused: 20 to 50 factory jobs a minute turned away by that
    -- share from 4:00 to 7:00 with the store 60 % full (M28AI's 30), 4.8 factories to its 5.8 at 6:00
    if st.L.r62Fac and st.tick >= 1800 and st.tick <= (st.L.r62_facTo or 4800) and (st.massRatio or 0) >= (st.L.r62_facStore or 0.4) and not R.short then
        R.facCap = math.max(R.facCap, math.ceil(n * (st.L.r62_fac or 0.4)))
    end
    -- (power first: more on power than E1c's third)
    if R.short and b.e1cPowerCap then b.e1cPowerCap = math.max(b.e1cPowerCap, math.floor(n * kR12PowerShare)) end
    -- (round 23, r23Hands) the opening's hands to 5:00: at 4:00 2 to 4 of 10 engineers were on extractors and 5 or 6 on
    -- power, the mass store 60 to 95% full. (To 7:00, and without the floor for reclaim: a full store of 2,127 s in 14
    -- games against 1,308, and four tenths of the reclaim.) Over r23Hop alone, the chain in the share: made 1.00 and 1.05 at
    -- 10:00, 0.97 and 0.98 at 15:00 in the quiet place; on SCMP_009 against M28AI 18% more made by 10:00 (three seeds), on
    -- three smaller maps beaten sooner than with the hop alone in 5 of 6
    R.hands = nil
    if st.L.r23Hands then
        local N = import('/moho64ui/reforged/eco/grow.lua').N
        if st.tick < N(st, 'handsUntil') then
            local share = N(st, 'handsPow')
            if (st.energyRatio or 1) < 0.1 then share = N(st, 'handsPowLow') end
            if b.e1cPowerCap then b.e1cPowerCap = math.max(kE1cPowerMin, math.ceil(n * share)) end
            local G = st.eco.grow and st.eco.grow.b
            R.hands = { mex = math.ceil(n * N(st, 'handsMex')),
                power = (st.energyRatio or 1) < kR12EnergyLow or (st.energyIn or 0) < N(st, 'handsE') * (G and G.prod or 0) }
        end
    end
    -- (round 62, r62Power; off) with the energy store over r62_full no more than r62_pow of them on power: 90 % full from 6:00 to 9:00
    -- against M28AI, whose own stood at 49 to 75
    if st.L.r62Power and b.e1cPowerCap and not R.short and st.tick >= (st.L.r62_powAt or 2700) and (st.energyRatio or 0) >= (st.L.r62_full or 0.7) then
        b.e1cPowerCap = math.min(b.e1cPowerCap, math.max(kE1cPowerMin, math.ceil(n * (st.L.r62_pow or 0.12))))
    end
    if st.L.r31Early and import('/moho64ui/reforged/eco/hands.lua').EnergyEarly(st) > (st.energyIn or 0) then   -- (round 31)
        if b.e1cPowerCap then b.e1cPowerCap = math.max(b.e1cPowerCap, math.ceil(n * (st.L.r31_cap or 0.34))) end
    end
end

-- (R12) the jobs marked: factory jobs (the share), reclaim jobs (counted), the zones' value jobs (the floor's
-- priority); energy short (power first): every power job but storage and old power at kR12PowerPrio at the latest
local function R12Mark(all, short, float)
    for i = 1, table.getn(all) do
        local job = all[i]
        local key = job.key
        if string.sub(key, 1, 8) == 'factory:' then
            job.r12fac = true
            -- (a full mass store: factories first, before the extractors)
            if float and job.priority > kR12FloatFacPrio then job.priority = kR12FloatFacPrio + job.priority / 100000 end
        elseif string.sub(key, 1, 8) == 'reclaim:' then
            job.r12rec = true
            if string.sub(key, -4) == ':r12' then
                job.r12floor = true
                job.priority = kR12ReclaimPrio + job.priority / 1000
            elseif string.sub(key, -5) == ':r12x' then
                job.r12extra = true
                job.priority = kR12ReclaimExtraPrio + job.priority / 1000
            end
        elseif short and string.sub(key, 1, 6) == 'power:' and job.priority > kR12PowerPrio
            and not string.find(key, ':estore', 1, true) and not string.find(key, ':old', 1, true) then
            job.priority = kR12PowerPrio + job.priority / 100000
        else
            -- (an extractor job, one engineer a point: after urgent power, ahead of the floor and the reference's items)
            local k = KindOf(key)
            if k == 'mex' or k == 'nb' then
                job.r12mex = true
                if job.priority > kR12MexPrio then job.priority = kR12MexPrio + job.priority / 100000 end
            end
        end
    end
end

-- (R12) may the job take one more engineer by the bounds? (false: it is full for this cycle)
local function R12Room(b, job)
    local R = b.r12
    if not R then return true end
    if job.r12fac and R.facOn >= R.facCap then
        R.facHeld = (R.facHeld or 0) + 1
        return false
    end
    if job.r12floor and R.recOn >= R.recFloor then return false end
    if job.r12mex and R.mexOn >= R.mexCap then
        R.mexHeld = (R.mexHeld or 0) + 1
        return false
    end
    if job.r12extra and R.full and R.recOn >= R.recFloor then return false end
    return true
end

-- (R12) an engineer taken by the job: the counts (old: the key it held before, if any; spare: it reclaimed as its
-- spare action)
local function R12Took(b, job, old, spare)
    local R = b.r12
    if not R then return end
    if spare or (type(old) == 'string' and string.sub(old, 1, 8) == 'reclaim:') then R.recOn = R.recOn - 1 end
    if type(old) == 'string' and string.sub(old, 1, 8) == 'factory:' then R.facOn = R.facOn - 1 end
    if type(old) == 'string' and (string.sub(old, 1, 4) == 'mex:' or string.sub(old, 1, 3) == 'nb:') then R.mexOn = R.mexOn - 1 end
    if job.r12fac then R.facOn = R.facOn + 1 elseif job.r12rec then R.recOn = R.recOn + 1 elseif job.r12mex then R.mexOn = R.mexOn + 1 end
end

-- (round 52, r52Near; off) an engineer with at most so far to go to its extractor's place builds it first, whatever else is asked for
-- (39 of 144 lost walks on small maps: called to a generator, some twice just before they arrived)
local function Near52(st, A, e, key)
    if not st.L.r52Near or not key then return false end
    local k = KindOf(key)
    if k ~= 'r16' and k ~= 'mex' then return false end
    local d = import('/moho64ui/reforged/eco/expand.lua').ToGo(st, A, e)
    return d ~= nil and d <= st.L.r52Near
end

-- (R12, power first) the engineers a power job may pull: on a job but power and extractors, not building (or paused
-- by the stall manager), id order
local function R12PowerCands(st, A, tick)
    local out = {}
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        local rec = (not A.Gone(e)) and e.EcoJob
        local key = rec and rec.key
        -- (r22Mend: the commander's helpers are not the board's to pull, commander.lua Crew lets them go: xar_a, one upgrade of
        -- 74 s, 27 takings for four places)
        if type(key) == 'string' and not rec.acu and not rec.spare and not rec.orphan and (rec.since or 0) < tick and e ~= st.acu
            and e:GetFractionComplete() >= 1 and not (e.EcoRunUntil and e.EcoRunUntil > tick) then
            local k = KindOf(key)
            if k ~= 'power' and k ~= 'mex' and k ~= 'nb' and k ~= 'plan' and k ~= 'post' and not (k == 'front' and st.front and st.front.cover) then
                local paused = e:IsPaused()
                local stallPaused = (paused and e.EcoPaused and not e.ReforgedShed) and true or false
                if ((not paused and not Busy(e)) or stallPaused) and not Near52(st, A, e, key) then
                    local x, z = A.PosOf(e)
                    table.insert(out, { e = e, x = x, z = z, tier = TierOf(A, e), rate = A.BuildRate(e), id = IdOf(e),
                        prio = rec.prio or 999, key = key, paused = stallPaused })
                end
            end
        end
    end
    table.sort(out, function(a, c) return a.id < c.id end)
    return out
end

-- (R12, power first) energy short: each power job short of build power pulls the nearest pullable engineer
local function R12PowerPull(st, A, b, jobs, byKey, tick)
    local R = b.r12
    if not R or not R.short then return end
    local cands
    local pulls = 0
    for ji = 1, table.getn(jobs) do
        if pulls >= kR12PowerPulls then break end
        local job = jobs[ji]
        local key = job.key
        if string.sub(key, 1, 6) == 'power:' and not string.find(key, ':estore', 1, true) and not string.find(key, ':old', 1, true) then
            while pulls < kR12PowerPulls do
                if job.failed or job.cooling or job.full or job.bp - job.cover < kEpsilonBP
                    or (job.maxEngineers and job.count >= job.maxEngineers) then break end
                if b.e1cPowerCap and b.e1cPowerOn and b.e1cPowerOn >= b.e1cPowerCap then break end
                if not cands then cands = R12PowerCands(st, A, tick) end
                local best, bestD
                for i = 1, table.getn(cands) do
                    local c = cands[i]
                    if not c.used and c.prio > job.priority and c.tier >= job.minTech and c.key ~= 'isle:nuke' and c.key ~= 'isle:antinuke' then   -- (round 22: 18 launchers begun and none built, its builder taken off for a generator on the way, xb_hLX5)
                        local d = VDist2(c.x, c.z, job.x, job.z)
                        if d <= kR12PowerPullRange and (not bestD or d < bestD) then best, bestD = c, d end
                    end
                end
                if not best then break end
                best.used = true
                if best.paused then
                    -- (the stall manager's pause lifted: its record drops it at its next look)
                    best.e.EcoPaused = nil
                    best.e:SetPaused(false)
                end
                local old = byKey[best.key]
                if st.L.r51Say then Say51(st, best.e, 'pulled for', key) end
                if CallStart(st, A, b, job, best.e) then
                    if old then
                        old.cover = old.cover - best.rate
                        old.count = old.count - 1
                    end
                    best.e.EcoJob = { key = key, zone = job.zone.id, since = tick, prio = job.priority }
                    job.cover = job.cover + best.rate
                    job.count = job.count + 1
                    pulls = pulls + 1
                    if b.e1cPowerOn then b.e1cPowerOn = b.e1cPowerOn + 1 end
                    if old and old.r12fac then R.facOn = R.facOn - 1 elseif old and old.r12rec then R.recOn = R.recOn - 1 end
                    R.pulls = (R.pulls or 0) + 1
                else
                    best.e.EcoJob = nil
                    break
                end
            end
        end
    end
end

-- (round 19, r19Outlet: a part of it on? eco/grow.lua's word)
local function Outlet(st, part)
    if not (st.L and st.L.r19Outlet) then return nil end
    local G = import('/moho64ui/reforged/eco/grow.lua')
    return G.Out(st, part) and G or nil
end

local function Gather(st, A, b, zones, tick)
    local all = {}
    local L = st.L or {}
    -- (round 12, P2: a zone the dry grid cannot reach is listed when our engineers cross water and the wet grid can)
    local wet = b.r12 and st.eco.r12wet
    for i = 1, table.getn(zones) do
        local zone = zones[i]
        if type(zone) == 'table' then
            zone.bpWanted = 0
            if zone.ownership ~= 'theirs' and (zone.pathable ~= false or (wet and zone.wetPath)) and zone.x and zone.z then
                for p = 1, table.getn(Providers) do
                    local prov = Providers[p]
                    if L['eco_' .. prov.name] ~= false then
                        local out = {}
                        local pt0 = st.L.eco_r12prof and PClock and PClock()
                        local ok, why = pcall(prov.Jobs, st, A, zone, out)
                        if pt0 then PT(st, 'jobs.' .. prov.name, pt0) end
                        if not ok then Fault(st, b, prov.name .. '.Jobs', why) end
                        for j = 1, table.getn(out) do
                            local job = out[j]
                            -- (round 19, r19Outlet: an experimental only when the store and the income carry it)
                            if type(job) == 'table' and job.key == 'def:exp' and Outlet(st, 'Exp') then
                                if Outlet(st, 'Exp').MayExp(st) then job.priority = Outlet(st, 'Exp').K.oExpPrio else job = nil end
                            end
                            if type(job) == 'table' and type(job.key) == 'string' and type(job.Start) == 'function' then
                                if type(job.zone) ~= 'table' or not job.zone.x then job.zone = zone end
                                job.priority = tonumber(job.priority) or 999
                                job.bp = tonumber(job.bp) or kTierBP[1]
                                job.minTech = ClampTier(job.minTech)
                                job.x = tonumber(job.x) or job.zone.x
                                job.z = tonumber(job.z) or job.zone.z
                                if type(job.Done) ~= 'function' then job.Done = nil end
                                job.maxEngineers = tonumber(job.maxEngineers)
                                job.cover, job.count = 0, 0
                                job.failed, job.full = false, false
                                job.cooling = (b.cool[job.key] or 0) > tick
                                table.insert(all, job)
                            end
                        end
                    end
                end
            end
        end
    end
    -- (round 10, E1c: the items behind the reference line first, the most behind first)
    if L.eco_e1c and st.eco.e1c then E1cRaise(st, all) end
    -- (round 12, P2: factory and reclaim jobs marked, the reclaim floor's priority)
    if b.r12 then R12Mark(all, b.r12.short, (st.massRatio or 0) >= kR12FacFloat) end
    -- (round 11, E1d: while the script runs, only reclaim and hands on part-built buildings)
    if E1dHolds(st) then
        local kept = {}
        for i = 1, table.getn(all) do
            local job = all[i]
            if kE1dBoardKinds[KindOf(job.key)] or (kE1dBoardHelp and string.find(job.key, ':help:', 1, true)) then
                table.insert(kept, job)
            end
        end
        all = kept
    end
    table.sort(all, function(a, c)
        if a.priority ~= c.priority then return a.priority < c.priority end
        local da, dc = a.zone.dist or 0, c.zone.dist or 0
        if da ~= dc then return da < dc end
        return a.key < c.key
    end)
    local jobs, byKey = {}, {}
    for i = 1, table.getn(all) do
        local job = all[i]
        if not byKey[job.key] then
            byKey[job.key] = job
            table.insert(jobs, job)
        end
    end
    return jobs, byKey
end

-- ---------------------------------------------------------------------------------------------------------------
-- 2. the engineers: whose job is over, what each job has already, who is free

-- a spare action still worth going on with
-- (round 42, eco/spend.lua, r42Spend; off) the first minutes' mass goes into units: loaded once
local Spend42M = nil
local function Spend42(st)
    if not (st.L and st.L.r42Spend) then return nil end
    if Spend42M == nil then Spend42M = import('/moho64ui/reforged/eco/spend.lua') end
    return Spend42M
end

local function SpareValid(st, A, b, e, rec, tick)
    if tick - (rec.since or 0) > (rec.big26 and 3000 or kSpareMaxTicks) then return false end
    local P42 = Spend42(st)
    if P42 and P42.Hands(st) then
        if rec.spare == 'assist' and not rec.exp then return rec.target ~= nil and not A.Gone(rec.target) and rec.target:IsUnitState('Building') or tick - (rec.since or 0) < 50 end
        if rec.spare == 'reclaim' and tick - (rec.since or 0) >= 50 then
            local x, z = A.PosOf(e)
            if P42.Call(st, x, z) then
                IssueClearCommands({ e })
                return false
            end
        end
    end
    -- (round 12, P2: a reclaimer by value goes on with the next items in its reach when it stands idle, on any store)
    if rec.r12 and b.r12 and rec.spare == 'reclaim' then
        -- (reclaim.lua's own test, as for its jobs: idle with nothing more in reach, or stuck 30 s: free at once)
        if RecDone then
            local t0 = st.L.eco_r12prof and PClock and PClock()
            local ok, done = pcall(RecDone, st, A, e)
            PT(st, 'board.recdone', t0)
            if ok then return not done end
        end
        if not e:IsPaused() and IdleLong(e, rec, tick) then return false end
        return true
    end
    if not e:IsPaused() and IdleLong(e, rec, tick) then return false end
    local kind, t = rec.spare, rec.target
    -- (round 9, E1b: over 80% mass an engineer at home reclaiming or walking off is called back to help a factory)
    if (kind == 'reclaim' or kind == 'walk') and E1bAssistOn(st) then
        local x, z = A.PosOf(e)
        if E1bHome(st, x, z) then
            IssueClearCommands({ e })
            return false
        end
    end
    if kind == 'assist' then
        -- (E1b: a hand on a factory while the mass store stays over kE1bAssistKeep)
        -- (round 19, r19Outlet: a hand on an experimental stays until it stands or the store is low)
        if rec.exp then return t ~= nil and not A.Gone(t) and t:GetFractionComplete() < 1 and (st.L.r56Exp or (st.massRatio or 0) >= kExpKeep or st.brain:GetEconomyStored('MASS') >= 2500) end
        if Outlet(st, 'Exp') and Outlet(st, 'Exp').Rich(st) then return t ~= nil and not A.Gone(t) end
        return t ~= nil and not A.Gone(t) and (st.massRatio or 0) >= kE1bAssistKeep
    elseif kind == 'upgrade' then
        return t ~= nil and not A.Gone(t) and t:IsUnitState('Upgrading')
    elseif kind == 'repair' then
        return t ~= nil and not A.Gone(t) and t:GetFractionComplete() < 1
    elseif kind == 'air' then
        return t ~= nil and not A.Gone(t) and t:IsUnitState('Building')
    elseif kind == 'reclaim' then
        local rc = st.eco.reclaim
        if (st.massRatio or 0) >= kSpareReclaimStop or (rc and rc.stop) then
            IssueClearCommands({ e })
            return false
        end
        return true
    elseif kind == 'walk' then
        local zu = b.zoneUnmet and b.zoneUnmet[rec.zone]
        return zu ~= nil and (zu[1] + zu[2] + zu[3]) > kEpsilonBP
    end
    return true
end

-- (round 51, test only, r51Say) why an engineer lost its extractor job: job, seconds since it took it, how far from home it is
function Say51(st, e, why, more)
    local r = e.EcoJob
    if not st.L.r51Say or not r or not r.key or not (string.find(r.key, '^r16') or string.find(r.key, '^mex') or string.find(r.key, '^nb')) then return end
    local p = e:GetPosition()
    LOG(string.format('LOST51 %d:%02d e%s %s after %d s, %.0f from home, building %s: %s %s', math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), tostring(e:GetEntityId()), r.key,
        (st.tick - (r.since or 0)) / 10, VDist2(p[1], p[3], st.x, st.z), tostring(e:IsUnitState('Building')), why, tostring(more or '')))
end

-- (test only, r51Say) free engineers there are, but none for this job: by the first reason that holds for one of them
function Held62(free, job, tick)
    local ran, tier
    for i = 1, table.getn(free) do
        local f = free[i]
        if not f.used then
            if f.tier < job.minTech then tier = true
            elseif RanBlock(f, job.zone, tick) then ran = true
            elseif job.r12noRec and f.rec then return 'gatherers kept' end
        end
    end
    return ran and 'ran lately' or tier and 'tier' or 'nobody free'
end

-- (test only, r51Say) why extractor jobs find nobody, second by second, a line a minute: with nobody free, each one asked refused
-- (by which of safety.lua's tests), or none could start
function Why62(st)
    local w = st.eco.w62
    if not w or st.tick >= w.till then
        if w then
            local t, g = {}, {}
            for _, k in { 'all used', 'gatherers kept', 'ran lately', 'tier', 'nobody free', 'refused', 'no start' } do table.insert(t, k .. ' ' .. (w[k] or 0)) end
            local ks = {}
            for k in w.gate do table.insert(ks, k) end
            table.sort(ks)
            for _, k in ks do table.insert(g, k .. ' ' .. w.gate[k]) end
            LOG(string.format('WHY62 %d:%02d army %d: extractor jobs that found nobody, by the second: %s; the gate: %s', math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), st.index or 0, table.concat(t, ', '), table.concat(g, ', ')))
        end
        w = { till = st.tick + 300, gate = {} }
        st.eco.w62 = w
    end
    return w
end

-- (test only, r51Say) an engineer takes an extractor job: how far it stands from it, and what it did until then
function Took51(st, f, job, tick)
    if not (string.find(job.key, '^r16') or string.find(job.key, '^mex') or string.find(job.key, '^nb')) then return end
    LOG(string.format('TOOK51 %d:%02d e%s %s way %.0f, from home %.0f, the place %.0f from home%s', math.floor(tick / 600), math.floor(math.mod(tick, 600) / 10),
        tostring(f.e:GetEntityId()), job.key, VDist2(f.x, f.z, job.x, job.z), VDist2(f.x, f.z, st.x, st.z), VDist2(job.x, job.z, st.x, st.z), f.rec and ', gathered' or ''))
end

-- (round 44, r44Stay; off) an engineer gathering, or on the way to it, is not free for every job that comes: on SCMP_012 one reached
-- the rocks at 3:55, took 40 mass in two seconds and was sent to a generator. It stays while it takes something, and r44_walk ticks
-- on the way there; at most r44_most. While energy is short any job may have it, as before
local function Stays44(st, b, e, rec, tick)
    if not st.L.r44Stay or rec.small or (b.r12 and b.r12.short) then return false end
    local t = tick - (rec.since or 0)
    if t > (st.L.r44_most or 900) or e:IsIdleState() then return false end
    return e:IsUnitState('Reclaiming') or t < (st.L.r44_walk or 250)
end

local function Survey(st, A, b, byKey, tick)
    local free = {}
    local list = st.engineers or {}
    local held = E1dKeeps(st)
    for i = 1, table.getn(list) do
        local e = list[i]
        if not A.Gone(e) and e ~= st.acu and e:GetFractionComplete() >= 1 then
            if held and e.EcoScript then
                -- (round 11, E1d: the script's builder, not the board's)
            elseif e.EcoRunUntil and e.EcoRunUntil > tick then
                -- (running: safety.lua has it; its job is no longer counted)
                if st.L.r51Say then Say51(st, e, 'runs', e.EcoRunWhy) end
                e.EcoJob = nil
            elseif e.EcoJob and e.EcoJob.acu and e.EcoJob.untilTick > tick then
                -- (r22Mend: with the commander, commander.lua Crew; its old job counts it no more)
            else
                if e.EcoJob and e.EcoJob.acu then
                    IssueClearCommands({ e })
                    e.EcoJob, e.ReforgedJob = nil, nil
                end
                local rec = e.EcoJob
                local available = true
                if rec and not rec.spare then
                    local job = byKey[rec.key]
                    local release = false
                    if not e:IsPaused() and IdleLong(e, rec, tick) then
                        release = true
                        if job and rec.idleSince - (rec.since or 0) <= kQuickIdleTicks then
                            b.cool[rec.key] = tick + kCoolTicks
                            job.cooling = true
                            b.stats.quick = b.stats.quick + 1
                        end
                    elseif job then
                        rec.missing = 0
                        rec.orphan = nil
                        rec.orphanSince = nil
                        rec.prio = job.priority
                        if job.Done then
                            local ok, done = pcall(job.Done, st, A, e)
                            if not ok then
                                Fault(st, b, 'Done ' .. rec.key, done)
                            elseif done then
                                release = true
                            elseif st.L.r23Hop and e.EcoJob ~= rec then
                                -- (round 23, r23Hop: it went on to the next point: it counts there)
                                job = e.EcoJob and byKey[e.EcoJob.key]
                            end
                        end
                    else
                        rec.missing = (rec.missing or 0) + 1
                        if rec.missing >= kMissingCycles then
                            -- (a job gone from the list while its engineer builds: the building is finished first)
                            if not rec.orphanSince then rec.orphanSince = tick end
                            -- (round 19, r19Outlet: the job that begins an experimental leaves the list the moment it is begun, and
                            -- its builder, still walking to the place, was free two seconds later (Ot1: four begun, four builders at
                            -- other work; A03 began eight, none stood). It stays with it until it stands idle)
                            local expWork = rec.key == 'def:exp' and Outlet(st, 'Exp') and e.ReforgedJob and e.ReforgedJob.kind == 'experimental'
                            if expWork or (Busy(e) and tick - rec.orphanSince < kOrphanMaxTicks) then
                                rec.orphan = true
                            else
                                release = true
                            end
                        end
                    end
                    if release then
                        if st.L.r51Say then Say51(st, e, rec.idleSince and 'idle' or job and 'done' or 'gone from the list', (e.Why51 or '') .. ' ' .. import('/moho64ui/reforged/eco/expand.lua').At51(st, A, e)) e.Why51 = nil end
                        e.EcoJob = nil
                    else
                        available = false
                        if job then
                            job.cover = job.cover + A.BuildRate(e)
                            job.count = job.count + 1
                        end
                    end
                elseif rec then
                    if not SpareValid(st, A, b, e, rec, tick) then
                        e.EcoJob = nil
                    elseif rec.big26 and e.EcoReclaim and e.EcoReclaim.mode == 'big26' then
                        available = false   -- [r26] (on its way to the wrecks or at them)
                    elseif rec.spare == 'reclaim' and Stays44(st, b, e, rec, tick) then
                        available = false
                    elseif rec.spare == 'mex' and Busy(e) then
                        -- (its own extractor under way: finished first; any other spare engineer takes a job if one comes)
                        available = false
                    end
                end
                if available and not e:IsPaused() then
                    local x, z = A.PosOf(e)
                    table.insert(free, { e = e, x = x, z = z, tier = TierOf(A, e), rate = A.BuildRate(e), id = IdOf(e),
                        ran = (e.EcoRunUntil ~= nil and tick - e.EcoRunUntil < kRunMemoryTicks),
                        rec = (e.EcoJob ~= nil and e.EcoJob.spare == 'reclaim' and not e.EcoJob.small) })   -- [r25] (small: free for every job)
                end
            end
        end
    end
    table.sort(free, function(a, c) return a.id < c.id end)
    return free
end

-- ---------------------------------------------------------------------------------------------------------------
-- 3. the free engineers handed down the jobs

-- the nearest free engineer fit for the job (straight distance; the list is in id order, so ties go to the lower id)
local function Nearest(free, job, skip, tick)
    local best, bestD
    for i = 1, table.getn(free) do
        local f = free[i]
        -- (round 12, P2: a job marked r12noRec leaves the reclaimers by value at it)
        if not f.used and not skip[i] and f.tier >= job.minTech and not RanBlock(f, job.zone, tick)
            and not (job.r12noRec and f.rec) then
            local d = VDist2(f.x, f.z, job.x, job.z)
            if not bestD or d < bestD then best, bestD = i, d end
        end
    end
    return best
end

local function Assign(st, A, b, jobs, free, tick)
    local left = table.getn(free)
    if left <= 0 and st.L.r51Say and jobs[1] and jobs[1].r12mex then Why62(st)['all used'] = (Why62(st)['all used'] or 0) + 1 end
    for ji = 1, table.getn(jobs) do
        if left <= 0 then break end
        local job = jobs[ji]
        if not job.cooling then
            local skip = {}
            local tries, refusals, added, firstRate = 0, 0, 0, nil
            while added < kMaxPerJobPerCycle and left > 0 do
                if job.bp - job.cover < kEpsilonBP then break end
                if job.maxEngineers and job.count >= job.maxEngineers then
                    job.full = true
                    break
                end
                -- (one engineer per job per cycle, unless the job wants more than twice what one gives)
                if added >= 1 and job.bp <= 2 * firstRate then break end
                -- (round 10, E1c: at most a third of the engineers on power jobs; the job asks for no more)
                if job.e1cPower and b.e1cPowerCap and b.e1cPowerOn >= b.e1cPowerCap then
                    job.full = true
                    b.e1cPowerHeld = (b.e1cPowerHeld or 0) + 1
                    break
                end
                -- (round 12, P2: factory jobs to their share, the reclaim floor's jobs to the floor)
                if b.r12 and not R12Room(b, job) then
                    job.full = true
                    break
                end
                local i = Nearest(free, job, skip, tick)
                local w62 = st.L.r51Say and job.r12mex and Why62(st)
                if not i then
                    if w62 and added < 1 then
                        local k = refusals > 0 and 'refused' or tries > 0 and 'no start' or Held62(free, job, tick)
                        w62[k] = (w62[k] or 0) + 1
                    end
                    break
                end
                local f = free[i]
                local wasSpareRec = (f.e.EcoJob and f.e.EcoJob.spare == 'reclaim' and not f.e.EcoJob.small) and true or false
                if not MayGoOk(st, A, b, f.e, job.x, job.z) then
                    skip[i] = true
                    refusals = refusals + 1
                    if w62 then w62.gate[st.eco.why62 or '?'] = (w62.gate[st.eco.why62 or '?'] or 0) + 1 end
                    if refusals >= kMayGoTries then break end
                elseif CallStart(st, A, b, job, f.e) then
                    f.used = true
                    left = left - 1
                    f.e.EcoJob = { key = job.key, zone = job.zone.id, since = tick, prio = job.priority }
                    if st.L.r51Say then Took51(st, f, job, tick) end
                    job.cover = job.cover + f.rate
                    job.count = job.count + 1
                    added = added + 1
                    firstRate = firstRate or f.rate
                    b.stats.starts = b.stats.starts + 1
                    if job.e1cPower and b.e1cPowerOn then b.e1cPowerOn = b.e1cPowerOn + 1 end
                    if b.r12 then R12Took(b, job, nil, wasSpareRec) end
                else
                    -- (round 12, P2: a spare reclaimer whose orders were cleared reclaims no more)
                    if b.r12 and wasSpareRec then b.r12.recOn = b.r12.recOn - 1 end
                    -- (its orders were cleared: a spare action it had is over; it stays free for the next job)
                    f.e.EcoJob = nil
                    skip[i] = true
                    tries = tries + 1
                    b.stats.refused = b.stats.refused + 1
                    if tries >= kStartTries then
                        -- (left this cycle, and tried again only after the cool-down)
                        job.failed = true
                        b.cool[job.key] = tick + kCoolTicks
                        break
                    end
                end
            end
        end
    end
end

-- an urgent job no free engineer could take pulls one from a much less urgent job that has not started building
local function PullCandidates(st, A, tick)
    local out = {}
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        local rec = (not A.Gone(e)) and e.EcoJob
        if rec and not rec.acu and not rec.spare and not rec.orphan and (rec.since or 0) < tick and e ~= st.acu
            and e:GetFractionComplete() >= 1 and not e:IsPaused() and not Busy(e)
            and not (e.EcoRunUntil and e.EcoRunUntil > tick) and not Near52(st, A, e, rec.key) then
            local x, z = A.PosOf(e)
            table.insert(out, { e = e, x = x, z = z, tier = TierOf(A, e), rate = A.BuildRate(e), id = IdOf(e),
                prio = rec.prio or 999, key = rec.key,
                ran = (e.EcoRunUntil ~= nil and tick - e.EcoRunUntil < kRunMemoryTicks) })
        end
    end
    table.sort(out, function(a, c) return a.id < c.id end)
    return out
end

-- (round 9, E1b: under the energy floor a power job pulls from farther, several at a time, kE1bMaxPulls a cycle in
-- all; any other job as before: one at a time from kPullRange, kMaxPullsPerCycle a cycle)
local function Pull(st, A, b, jobs, byKey, tick)
    local pulls = 0
    local cands
    local pw = st.eco and st.eco.power
    local e1b = (st.L and st.L.eco_e1b and pw and pw.e1bUnder) and true or false
    local maxPulls = kMaxPullsPerCycle
    if e1b then maxPulls = math.max(kMaxPullsPerCycle, kE1bMaxPulls) end
    for ji = 1, table.getn(jobs) do
        if pulls >= maxPulls then break end
        local job = jobs[ji]
        if job.priority > kPullMaxPriority then break end
        local power = e1b and string.sub(job.key, 1, 6) == 'power:'
        local range, times = kPullRange, 1
        if power then range, times = kE1bPullRange, kE1bPullsPerJob end
        for _ = 1, times do
            if pulls >= maxPulls or (not power and pulls >= kMaxPullsPerCycle) then break end
            if job.failed or job.cooling or job.full or job.bp - job.cover < kEpsilonBP
                or (job.maxEngineers and job.count >= job.maxEngineers) then break end
            -- (round 10, E1c: at most a third of the engineers on power jobs)
            if job.e1cPower and b.e1cPowerCap and b.e1cPowerOn >= b.e1cPowerCap then
                job.full = true
                b.e1cPowerHeld = (b.e1cPowerHeld or 0) + 1
                break
            end
            -- (round 12, P2: the bounds hold for pulls too)
            if b.r12 and not R12Room(b, job) then
                job.full = true
                break
            end
            if not cands then cands = PullCandidates(st, A, tick) end
            local best, bestD
            for i = 1, table.getn(cands) do
                local c = cands[i]
                if not c.used and c.prio >= job.priority + kPullGap and c.tier >= job.minTech and c.key ~= 'isle:nuke' and c.key ~= 'isle:antinuke' and not RanBlock(c, job.zone, tick) then
                    local d = VDist2(c.x, c.z, job.x, job.z)
                    if d <= range and (not bestD or d < bestD) then best, bestD = c, d end
                end
            end
            if not best then break end
            best.used = true
            if MayGoOk(st, A, b, best.e, job.x, job.z) then
                if st.L.r51Say then Say51(st, best.e, 'pulled by', job.key) end
                local started = CallStart(st, A, b, job, best.e)
                local old = byKey[best.key]
                if old then
                    old.cover = old.cover - best.rate
                    old.count = old.count - 1
                end
                if started then
                    best.e.EcoJob = { key = job.key, zone = job.zone.id, since = tick, prio = job.priority }
                    job.cover = job.cover + best.rate
                    job.count = job.count + 1
                    pulls = pulls + 1
                    b.stats.pulls = b.stats.pulls + 1
                    if power then b.e1bPulls = (b.e1bPulls or 0) + 1 end
                    -- (E1c: one more on power, unless it came from a power job)
                    if job.e1cPower and b.e1cPowerOn and string.sub(best.key or '', 1, 5) ~= 'power' then
                        b.e1cPowerOn = b.e1cPowerOn + 1
                    end
                    if b.r12 then R12Took(b, job, best.key, false) end
                else
                    -- (its orders were cleared: free from the next cycle)
                    best.e.EcoJob = nil
                    b.stats.refused = b.stats.refused + 1
                    break
                end
            elseif not power then
                -- (as before: one candidate a job; an E1b power job tries the next nearest)
                break
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- 4. what is left wanting: per zone (zone.bpWanted) and per tier (for EngineersWanted)

local function Unmet(st, A, b, jobs, free)
    local unmet, zoneUnmet, short = { 0, 0, 0 }, {}, 0
    -- (round 10, E1c: the unmet build power of the reference line's items, for the factories' choice)
    local e1cU = nil
    if st.L and st.L.eco_e1c then e1cU = {} end
    for i = 1, table.getn(jobs) do
        local job = jobs[i]
        -- (a job no engineer could start, or one cooling after a failed start, asks for no more engineers)
        if not job.failed and not job.cooling and not job.full then
            local u = job.bp - job.cover
            if job.maxEngineers then u = math.min(u, (job.maxEngineers - job.count) * kTierBP[job.minTech]) end
            if u >= kEpsilonBP then
                short = short + 1
                if e1cU and job.e1cItem then e1cU[job.e1cItem] = (e1cU[job.e1cItem] or 0) + u end
                local t = job.minTech
                unmet[t] = unmet[t] + u
                local z = job.zone
                z.bpWanted = (z.bpWanted or 0) + u
                local zid = z.id or 0
                local zu = zoneUnmet[zid]
                if not zu then
                    zu = { 0, 0, 0 }
                    zoneUnmet[zid] = zu
                end
                zu[t] = zu[t] + u
            end
        end
    end
    -- (free engineers no job took this cycle: the build power we have spare, by tier)
    local left = { 0, 0, 0 }
    for i = 1, table.getn(free) do
        local f = free[i]
        if not f.used then left[f.tier] = left[f.tier] + f.rate end
    end
    b.unmet, b.leftover, b.zoneUnmet, b.short = unmet, left, zoneUnmet, short
    -- (E1c: less the build power still free: what free engineers will take next cycle wants no new engineer)
    if e1cU then
        local spare = left[1] + left[2] + left[3]
        for k, u in e1cU do e1cU[k] = math.max(0, u - spare) end
    end
    b.e1cUnmet = e1cU
    b.wantedTick = nil
end

-- ---------------------------------------------------------------------------------------------------------------
-- 5. spare actions for the engineers still free (feature 9's order)

-- the mass points already taken by spare builders, and the places held by builds (A.Build's reservations)
local function MexClaims(st, A, ctx)
    if ctx.mexClaims then return ctx.mexClaims end
    local claims = {}
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        local rec = (not A.Gone(e)) and e.EcoJob
        if rec and rec.spare == 'mex' and rec.px then claims[PointKey(rec.px, rec.pz)] = true end
    end
    ctx.mexClaims = claims
    return claims
end

local function Reserved(st, x, z, tick)
    local res = st.reserved
    if type(res) ~= 'table' then return false end
    for i = 1, table.getn(res) do
        local r = res[i]
        if r and r.x and (r.untilTick or 0) > tick and math.abs(r.x - x) < 1 and math.abs(r.z - z) < 1 then return true end
    end
    return false
end

-- engineers on each unit, from the spare records and from who guards what (an upgrade's helpers guard it)
local function Helpers(st, A, ctx)
    if ctx.helpers then return ctx.helpers end
    local h = {}
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        if not A.Gone(e) and e:GetFractionComplete() >= 1 then
            local rec = e.EcoJob
            local t = rec and rec.target
            if not t or A.Gone(t) then t = e:GetGuardedUnit() end
            if t and not A.Gone(t) then
                local id = IdOf(t)
                h[id] = (h[id] or 0) + 1
            end
        end
    end
    ctx.helpers = h
    return h
end

local function ZoneOpen(z, f, tick, st)
    if not z or z.ownership == 'theirs' or z.pathable == false then return false end
    if z.home then return true end
    if st and st.front and z.x and import('/moho64ui/reforged/eco/front.lua').Cover(st, z.x, z.z, 60) then return true end   -- (round 20)
    return not z.enemyCombat and not RanBlock(f, z, tick)
end

local function NearestEmpty(st, z, f, claims, tick)
    local best, bestD
    local empty = z.empty or {}
    for i = 1, table.getn(empty) do
        local p = empty[i]
        if type(p) == 'table' and not p.hydro then
            local px, pz = p.x or p[1], p.z or p[2]
            if px and pz then
                local k = PointKey(px, pz)
                if not claims[k] and not Reserved(st, px, pz, tick) then
                    local d = VDist2(f.x, f.z, px, pz)
                    if not bestD or d < bestD then best, bestD = { x = px, z = pz, k = k }, d end
                end
            end
        end
    end
    return best
end

-- (a) an empty extractor in its zone, else in a neighbouring one (nearest first)
local function SpareMex(st, A, b, f, ctx, byId, tick)
    local own = f.zone
    if not own then return false end
    local id = A.Best(st, f.e, 'mex')
    if not id then return false end
    local claims = MexClaims(st, A, ctx)
    local order = { own }
    local nb = own.neighbours or {}
    for i = 1, table.getn(nb) do
        local z = byId[nb[i]]
        if z then table.insert(order, z) end
    end
    for i = 1, table.getn(order) do
        local z = order[i]
        if ZoneOpen(z, f, tick, st) then
            local pt = NearestEmpty(st, z, f, claims, tick)
            if pt then
                if not st.brain:CanBuildStructureAt(id, A.Ground(pt.x, pt.z)) then
                    claims[pt.k] = true
                elseif MayGoOk(st, A, b, f.e, pt.x, pt.z) and A.Build(st, f.e, 'mex', id, pt.x, pt.z, kMexHoldTicks) then
                    claims[pt.k] = true
                    f.e.EcoJob = { key = 'spare:mex:' .. pt.k, zone = z.id, since = tick, spare = 'mex', px = pt.x, pz = pt.z }
                    return true
                end
            end
        end
    end
    return false
end

-- (b) a hand on a running extractor or factory upgrade (when power is not short)
local function SpareUpgrade(st, A, b, f, ctx, tick)
    local pw = st.eco.power
    if pw and (pw.low or pw.stalled) then return false end
    local ups = Upgrading(st, A, b)
    if not ups[1] then return false end
    local helpers = Helpers(st, A, ctx)
    local cap = ((st.energyRatio or 0) > kRichEnergyRatio) and kUpgradeHelpersRich or kUpgradeHelpers
    local best, bestD
    for i = 1, table.getn(ups) do
        local u = ups[i]
        if not A.Gone(u.u) and (helpers[u.id] or 0) < cap then
            local d = VDist2(f.x, f.z, u.x, u.z)
            if d <= kUpgradeHelpRange and (not bestD or d < bestD) then best, bestD = u, d end
        end
    end
    if not best or not MayGoOk(st, A, b, f.e, best.x, best.z) then return false end
    IssueClearCommands({ f.e })
    IssueGuard({ f.e }, best.u)
    helpers[best.id] = (helpers[best.id] or 0) + 1
    f.e.EcoJob = { key = 'spare:upgrade:' .. best.id, zone = f.zone and f.zone.id, since = tick, spare = 'upgrade', target = best.u }
    return true
end

-- (c) reclaim near at hand while mass storage is under 60%
local function SpareReclaim(st, A, b, f, ctx, tick)
    if (st.massRatio or 1) >= kSpareReclaimBelow then return false end
    local rc = st.eco.reclaim
    if rc and rc.stop then return false end
    local cell = math.floor(f.x / kReclaimCell) * 10000 + math.floor(f.z / kReclaimCell)
    if (b.noReclaim[cell] or 0) > tick then return false end
    local getR = rawget(_G, 'GetReclaimablesInRect')
    if not getR then return false end
    local isProp = rawget(_G, 'IsProp')
    local r = kSpareReclaimReach
    local found = getR(f.x - r, f.z - r, f.x + r, f.z + r) or {}
    local cand = {}
    for _, p in found do
        if type(p) == 'table' and not p:BeenDestroyed() and ((isProp and isProp(p)) or ((not isProp) and not p.GetUnitId)) then
            local id = tostring(p.EntityId or p:GetEntityId())
            if not ctx.props[id] then
                local m = A.PropMass(p)
                if m >= kSpareReclaimMin then
                    local pos = p:GetPosition()
                    local d = VDist2(f.x, f.z, pos[1], pos[3])
                    if d <= r then
                        table.insert(cand, { p = p, id = id, x = pos[1], z = pos[3], s = m / (d + 10) })
                    end
                end
            end
        end
    end
    if not cand[1] then
        b.noReclaim[cell] = tick + kNoReclaimTicks
        return false
    end
    table.sort(cand, function(a, c)
        if a.s ~= c.s then return a.s > c.s end
        return a.id < c.id
    end)
    local top = cand[1]
    if import('/moho64ui/reforged/eco/foes.lua').Near(st, A.Ground(top.x, top.z), kReclaimEnemyRange) > 0 then
        b.noReclaim[cell] = tick + kNoReclaimTicks
        return false
    end
    -- (the best few, walked in order of nearness from one to the next)
    local pick = {}
    for i = 1, math.min(kSpareReclaimItems, table.getn(cand)) do table.insert(pick, cand[i]) end
    IssueClearCommands({ f.e })
    local cx, cz = f.x, f.z
    local n = table.getn(pick)
    for _ = 1, n do
        local bi, bd
        for i = 1, n do
            local q = pick[i]
            if not q.done then
                local d = VDist2(cx, cz, q.x, q.z)
                if not bd or d < bd or (d == bd and q.id < pick[bi].id) then bi, bd = i, d end
            end
        end
        local q = pick[bi]
        q.done = true
        ctx.props[q.id] = true
        IssueReclaim({ f.e }, q.p)
        cx, cz = q.x, q.z
    end
    f.e.EcoJob = { key = 'spare:reclaim:' .. top.id, zone = f.zone and f.zone.id, since = tick, spare = 'reclaim' }
    return true
end

-- our part-built buildings this cycle (no walls, no upgrades under way)
local function PartBuiltList(st, A, b, ctx)
    if ctx.partBuilt then return ctx.partBuilt end
    local out = {}
    ctx.partBuilt = out
    local cat = categories.STRUCTURE
    if categories.WALL then cat = cat - categories.WALL end
    local list = st.brain:GetListOfUnits(cat, false) or {}
    local ups = Upgrading(st, A, b)
    for i = 1, table.getn(list) do
        local u = list[i]
        if not A.Gone(u) and u:GetFractionComplete() < 1 then
            local x, z = A.PosOf(u)
            if not IsUpgradeProduct(ups, x, z) then table.insert(out, { u = u, x = x, z = z, id = IdOf(u) }) end
        end
    end
    table.sort(out, function(a, c) return a.id < c.id end)
    return out
end

-- (d) a hand on any part-built building of ours near it
local function SpareRepair(st, A, b, f, ctx, tick)
    local list = PartBuiltList(st, A, b, ctx)
    if not list[1] then return false end
    local helpers = Helpers(st, A, ctx)
    local best, bestD
    for i = 1, table.getn(list) do
        local s = list[i]
        if not A.Gone(s.u) and (helpers[s.id] or 0) < kHelpBuildHelpers then
            local d = VDist2(f.x, f.z, s.x, s.z)
            if d <= kHelpBuildRange and (not bestD or d < bestD) then best, bestD = s, d end
        end
    end
    if not best or not MayGoOk(st, A, b, f.e, best.x, best.z) then return false end
    IssueClearCommands({ f.e })
    IssueRepair({ f.e }, best.u)
    helpers[best.id] = (helpers[best.id] or 0) + 1
    f.e.EcoJob = { key = 'spare:repair:' .. best.id, zone = f.zone and f.zone.id, since = tick, spare = 'repair', target = best.u }
    return true
end

-- (e) a walk to the nearest zone within 500 that wants build power this engineer's tier can give
local function SpareWalk(st, A, b, f, ctx, zones, tick)
    if not ctx.walkBP then
        local w = {}
        local list = st.engineers or {}
        for i = 1, table.getn(list) do
            local e = list[i]
            local rec = (not A.Gone(e)) and e.EcoJob
            if rec and rec.spare == 'walk' and rec.zone then w[rec.zone] = (w[rec.zone] or 0) + A.BuildRate(e) end
        end
        ctx.walkBP = w
    end
    local best, bestD
    for i = 1, table.getn(zones) do
        local z = zones[i]
        if type(z) == 'table' and z ~= f.zone and z.id and ZoneOpen(z, f, tick, st) then
            local zu = b.zoneUnmet[z.id]
            if zu then
                local want = 0
                for t = 1, f.tier do want = want + zu[t] end
                if want - (ctx.walkBP[z.id] or 0) >= kEpsilonBP then
                    local d = VDist2(f.x, f.z, z.x, z.z)
                    if d <= kWalkRange and (not bestD or d < bestD) then best, bestD = z, d end
                end
            end
        end
    end
    if not best or not MayGoOk(st, A, b, f.e, best.x, best.z) then return false end
    IssueClearCommands({ f.e })
    IssueMove({ f.e }, A.Ground(best.x, best.z))
    ctx.walkBP[best.id] = (ctx.walkBP[best.id] or 0) + f.rate
    f.e.EcoJob = { key = 'spare:walk:' .. best.id, zone = best.id, since = tick, spare = 'walk' }
    return true
end

-- (f) a hand on a busy air factory
local function SpareAir(st, A, b, f, ctx, tick)
    local list = st.factories or {}
    local helpers
    local best, bestD, bestId
    for i = 1, table.getn(list) do
        local u = list[i]
        if not A.Gone(u) and u:GetFractionComplete() >= 1 and EntityCategoryContains(categories.AIR, u) and u:IsUnitState('Building') then
            helpers = helpers or Helpers(st, A, ctx)
            local id = IdOf(u)
            if (helpers[id] or 0) < kAirHelpers then
                local ux, uz = A.PosOf(u)
                local d = VDist2(f.x, f.z, ux, uz)
                if d <= kAirHelpRange and (not bestD or d < bestD or (d == bestD and id < bestId)) then best, bestD, bestId = u, d, id end
            end
        end
    end
    if not best then return false end
    local bx, bz = A.PosOf(best)
    if not MayGoOk(st, A, b, f.e, bx, bz) then return false end
    IssueClearCommands({ f.e })
    IssueGuard({ f.e }, best)
    helpers[bestId] = (helpers[bestId] or 0) + 1
    f.e.EcoJob = { key = 'spare:air:' .. bestId, zone = f.zone and f.zone.id, since = tick, spare = 'air', target = best }
    return true
end

-- (round 9, E1b) over 80% mass, an engineer at home with nothing to build guards (helps) the nearest standing factory
-- of ours (ties by id), so that the factories spend the store; kept while the store stays over kE1bAssistKeep
local function SpareAssist(st, A, b, f, ctx, tick)
    if not E1bAssistOn(st) then return false end
    local home = (f.zone and f.zone.home) or (st.x and st.z and VDist2(f.x, f.z, st.x, st.z) <= kE1bHomeRadius)
    if not home then return false end
    local list = ctx.e1bFactories
    if not list then
        list = {}
        local fs = st.factories or {}
        for i = 1, table.getn(fs) do
            local u = fs[i]
            if not A.Gone(u) and u:GetFractionComplete() >= 1 then
                local x, z = A.PosOf(u)
                table.insert(list, { u = u, x = x, z = z, id = IdOf(u) })
            end
        end
        table.sort(list, function(a, c) return a.id < c.id end)
        ctx.e1bFactories = list
    end
    local best, bestD
    for i = 1, table.getn(list) do
        local r = list[i]
        if not A.Gone(r.u) then
            local d = VDist2(f.x, f.z, r.x, r.z)
            if not bestD or d < bestD then best, bestD = r, d end
        end
    end
    if not best then return false end
    IssueClearCommands({ f.e })
    IssueGuard({ f.e }, best.u)
    f.e.EcoJob = { key = 'spare:assist:' .. best.id, zone = f.zone and f.zone.id, since = tick, spare = 'assist', target = best.u }
    b.e1bAssists = (b.e1bAssists or 0) + 1
    return true
end

-- (round 19, r19Outlet) a spare hand on our unfinished experimental with the most built (ties by id)
local function ExpAssist(st, A, b, f, ctx, tick)
    -- (round 56, r56Exp: also without a rich store, as many as its share of the income pays for)
    local X = st.L.r56Exp and import('/moho64ui/reforged/eco/exper.lua') or nil
    if not X and not ctx.outlet.Rich(st) then return false end
    local list = ctx.exps
    if not list then
        list = {}
        for _, u in (st.brain:GetListOfUnits(categories.EXPERIMENTAL * categories.MOBILE, false) or {}) do
            if not A.Gone(u) and u:GetFractionComplete() < 1 then
                local x, z = A.PosOf(u)
                table.insert(list, { u = u, x = x, z = z, id = IdOf(u), part = u:GetFractionComplete() })
            end
        end
        table.sort(list, function(a, c)
            if a.part ~= c.part then return a.part > c.part end
            return a.id < c.id
        end)
        ctx.exps = list
    end
    local helpers = Helpers(st, A, ctx)
    for i = 1, table.getn(list) do
        local r = list[i]
        if (helpers[r.id] or 0) < kExpHands and VDist2(f.x, f.z, r.x, r.z) <= kExpRange and (not X or ctx.outlet.Rich(st) or X.Short(st, r.u) > 0) then
            IssueClearCommands({ f.e })
            IssueRepair({ f.e }, r.u)
            helpers[r.id] = (helpers[r.id] or 0) + 1
            f.e.EcoJob = { key = 'spare:assist:' .. r.id, zone = f.zone and f.zone.id, since = tick, spare = 'assist', target = r.u, exp = true }
            b.r12.assists = (b.r12.assists or 0) + 1
            return true
        end
    end
    return false
end

-- (round 12, P2, the float) the mass store over kR12FloatRatio with energy fine: a hand on the nearest factory of ours
-- that is building, within kR12AssistRange, kR12AssistMax a factory (ties by id)
local function R12Assist(st, A, b, f, ctx, tick)
    local list = ctx.r12Facs
    if not list then
        list = {}
        local fs = st.factories or {}
        for i = 1, table.getn(fs) do
            local u = fs[i]
            if not A.Gone(u) and u:GetFractionComplete() >= 1 and u:IsUnitState('Building') and not u:IsPaused() then
                local x, z = A.PosOf(u)
                table.insert(list, { u = u, x = x, z = z, id = IdOf(u), tier = ctx.outlet and TierOf(A, u) or nil })
            end
        end
        table.sort(list, function(a, c) return a.id < c.id end)
        ctx.r12Facs = list
    end
    if not list[1] then return false end
    local helpers = Helpers(st, A, ctx)
    local best, bestD
    for i = 1, table.getn(list) do
        local r = list[i]
        if not A.Gone(r.u) and (helpers[r.id] or 0) < kR12AssistMax then
            local d = VDist2(f.x, f.z, r.x, r.z)
            -- (round 19, r19Outlet: a T3 factory first, then a T2 one)
            if ctx.outlet then d = d - (r.tier or 1) * 1000 end
            if (ctx.outlet and d + (r.tier or 1) * 1000 or d) <= kR12AssistRange and (not bestD or d < bestD) then best, bestD = r, d end
        end
    end
    if not best then return false end
    IssueClearCommands({ f.e })
    IssueGuard({ f.e }, best.u)
    helpers[best.id] = (helpers[best.id] or 0) + 1
    f.e.EcoJob = { key = 'spare:assist:' .. best.id, zone = f.zone and f.zone.id, since = tick, spare = 'assist', target = best.u }
    b.r12.assists = (b.r12.assists or 0) + 1
    return true
end

-- (round 12, P2) reclaim by value as the spare action (eco/reclaim.lua's R12Spare), on any mass store; at
-- kR12FullRatio with the floor met, none
local function R12Reclaim(st, A, b, f, ctx, tick)
    if not RecR12Spare then return false end
    local R = b.r12
    local mode = nil
    if R.full then
        -- (a full mass store: trees for their energy while energy is short; else none past the floor)
        if R.short then mode = 'energy' elseif R.recOn >= R.recFloor then return false end
    end
    local key = 'spare:reclaim:r12:' .. f.id
    local t0 = st.L.eco_r12prof and PClock and PClock()
    local ok, res, how = pcall(RecR12Spare, st, A, f.e, key, mode)
    PT(st, 'board.r12spare', t0)
    if not ok then
        Fault(st, b, 'reclaim.R12Spare', res)
        return false
    end
    R.passTried = (R.passTried or 0) + 1
    if not res then return false end
    R.passFound = (R.passFound or 0) + 1
    -- [r25] (r25Hands: the small things at home: before the spare actions after this one, and no job is refused such a hand; not counted as reclaim)
    if how == 'small' then
        f.e.EcoJob = { key = key, zone = f.zone and f.zone.id, since = tick, spare = 'reclaim', r12 = true, small = true }
        R.smallN = (R.smallN or 0) + 1
        return true
    end
    f.e.EcoJob = { key = key, zone = f.zone and f.zone.id, since = tick, spare = 'reclaim', r12 = true }
    R.recOn = R.recOn + 1
    R.spareRec = (R.spareRec or 0) + 1
    return true
end

-- (round 12, P2) the spare actions in the round's order: on a floating store with energy fine a hand on a factory
-- first; then an extractor, the reclaim by value, an upgrade, a part-built building, a walk, an air factory
local function R12SpareOne(st, A, b, f, ctx, byId, zones, tick)
    f.zone = ZoneOfPos(st, f.x, f.z)
    local float = (st.massRatio or 0) >= kR12FloatRatio and not b.r12.short
    if ctx.outlet == nil then ctx.outlet = Outlet(st, 'Exp') or false end
    if ctx.outlet then
        if not b.r12.short and ExpAssist(st, A, b, f, ctx, tick) then return true end
        float = ctx.outlet.Rich(st) and not b.r12.short
    end
    local P42 = Spend42(st)
    if P42 and P42.Hands(st) and R12Assist(st, A, b, f, ctx, tick) then
        P42.Sent(st)
        return true
    end
    return (float and R12Assist(st, A, b, f, ctx, tick))
        or SpareMex(st, A, b, f, ctx, byId, tick)
        or R12Reclaim(st, A, b, f, ctx, tick)
        or SpareUpgrade(st, A, b, f, ctx, tick)
        or SpareRepair(st, A, b, f, ctx, tick)
        or SpareWalk(st, A, b, f, ctx, zones, tick)
        or SpareAir(st, A, b, f, ctx, tick)
end

-- (round 12, P2) a pass of the reclaim by value over the free engineers with nothing to do (no job, no spare action),
-- until `cap` are on reclaim (nil: no cap), kR12PassMax tried at most
local function R12Pass(st, A, b, free, tick, cap)
    local R = b.r12
    local tries = 0
    -- (round 19, r19Outlet: with the store half full a hand goes to an experimental, then to a T3 or T2 factory at work, before the
    -- reclaim. This pass left every engineer it found nothing for out of the spare actions: assists 0 all game in A01
    -- and Od1, 52 and 11 idle beside a full store and an experimental with three helpers)
    local G = Outlet(st, 'Exp')
    local ctx = G and G.Rich(st) and not R.short and { props = {}, outlet = G }
    -- (round 56, r56Exp: a tier-2 or tier-3 one looks for the experimental first, whatever the store)
    local ctx56 = st.L.r56Exp and G and not R.short and (ctx or { props = {}, outlet = G })
    local P42 = Spend42(st)
    local ctx42 = P42 and P42.Hands(st) and { props = {} }
    for i = 1, table.getn(free) do
        if cap and R.recOn >= cap then break end
        if tries >= kR12PassMax then break end
        local f = free[i]
        local e = f.e
        if not f.used and not A.Gone(e) and not e.EcoJob and (e.EcoSpareNext or 0) <= tick then
            tries = tries + 1
            f.zone = ZoneOfPos(st, f.x, f.z)
            local ok, done, hand = true, false, false
            if ctx56 and f.tier >= 2 then hand = ExpAssist(st, A, b, f, ctx56, tick) end
            if ctx and not hand then hand = ExpAssist(st, A, b, f, ctx, tick) or R12Assist(st, A, b, f, ctx, tick) end
            if ctx42 and not hand then
                hand = R12Assist(st, A, b, f, ctx42, tick)
                if hand then P42.Sent(st) end
            end
            if hand then f.used = true else ok, done = pcall(R12Reclaim, st, A, b, f, nil, tick) end
            if not ok then
                Fault(st, b, 'r12 reclaim pass', done)
                done = false
            end
            if done then
                f.used = true
                f.rec = not (e.EcoJob and e.EcoJob.small)
                b.stats.spare = b.stats.spare + 1
            elseif not hand then
                e.EcoSpareNext = tick + kSpareRetryTicks
            end
        end
    end
end

-- (round 12, P2) the jobs handed out in three bands, with the reclaim by value between them: the jobs before the
-- floor's priority (urgent power, extractors); the floor (free engineers to reclaim until kR12ReclaimShare do); the jobs
-- to kR12ReclaimExtraPrio (they leave the reclaimers alone while the floor is not passed); every free engineer left to
-- reclaim; then the rest (helping upgrades, late factories, storage, wrecks: never a reclaimer's). The value jobs want
-- more engineers (recWant, for eco/factories.lua) unless every engineer tried this cycle found no reclaim.
local function R26Crew(st, A, b, free, tick)
    local R = b.r12
    local want = (R.bigOn < 99 and RecBigWant(st, R.n) or 0) - (R.bigOn or 0)
    R.bigWant = want + (R.bigOn or 0)
    if want < 1 or R.full or (R.bigNext or 0) > tick then return end
    for i = 1, table.getn(free) do
        local f = free[i]
        local e = f.e
        if not f.used and not f.ran and f.tier < 3 and not A.Gone(e) and not (e.EcoJob and e.EcoJob.spare == 'mex') then
            local key = 'spare:reclaim:big:' .. f.id
            local ok, res = pcall(RecBig, st, A, e, key)
            if not ok then Fault(st, b, 'reclaim.R26Big', res) end
            if not ok or not res then
                R.bigNext = tick + 50   -- (nothing worth the way: asked again in five seconds)
                return
            end
            e.EcoJob = { key = key, zone = f.zone and f.zone.id, since = tick, spare = 'reclaim', r12 = true, big26 = true }
            f.used = true
            R.bigOn = R.bigOn + 1
            want = want - 1
            if want < 1 then return end
        end
    end
end

local function R12Assign(st, A, b, jobs, free, tick)
    local R = b.r12
    if st.L.r26Big and RecBig then R26Crew(st, A, b, free, tick) end
    R.passTried, R.passFound = 0, 0
    -- (round 44, r44Rocks; off) the field of rocks before the extractor chain
    if st.L.r44Rocks then
        local first = {}
        for i = 1, table.getn(jobs) do if jobs[i].first44 then table.insert(first, jobs[i]) end end
        if first[1] then Assign(st, A, b, first, free, tick) end
    end
    local j1, j2, j3 = {}, {}, {}
    local j0 = st.L.r18Grow and {}
    for i = 1, table.getn(jobs) do
        local job = jobs[i]
        if j0 and job.priority < 17.5 then
            table.insert(j0, job)
        elseif job.priority < kR12ReclaimPrio then
            table.insert(j1, job)
        elseif job.priority < kR12ReclaimExtraPrio then
            table.insert(j2, job)
        else
            table.insert(j3, job)
        end
    end
    -- (round 18: reclaim is worth more an engineer than anything else while there is some in reach, 3 mass a second against
    -- an extractor's 2 after a walk: its share is taken before the extractors')
    if j0 then
        -- (round 23, r23Hands: power while it is behind, the extractors to their share, then the factories and the rest)
        if R.hands then
            local pow, mex = {}, {}
            for i = 1, table.getn(jobs) do
                local job = jobs[i]
                job.r23n = job.count
                if job.priority < kR12ReclaimPrio then
                    if job.r12mex or string.sub(job.key, 1, 4) == 'r16:' then table.insert(mex, job)
                    elseif job.e1cPower then table.insert(pow, job) end
                end
            end
            if R.hands.power then Assign(st, A, b, pow, free, tick) end
            local cap = R.mexCap
            R.mexCap = math.min(cap, R.hands.mex)
            -- (the small maps' chain counts in the share here: uncounted it had all 5 engineers of SCMP_016 at 2:30, none
            -- on power or a factory. Outside this pass it stays a kind of its own, as round 16 has it)
            local on = 0
            for i = 1, table.getn(mex) do
                local job = mex[i]
                if not job.r12mex then
                    job.r12mex, job.r23chain = true, true
                    on = on + job.count
                end
            end
            R.mexOn = R.mexOn + on
            Assign(st, A, b, mex, free, tick)
            R.mexCap = cap
            on = 0
            for i = 1, table.getn(mex) do
                local job = mex[i]
                job.full = false
                if job.r23chain then
                    job.r12mex = nil
                    on = on + job.count
                end
            end
            R.mexOn = R.mexOn - on
            -- (what three engineers could not start, or was served just now, is not offered again this cycle; the chain's
            -- points over the share wait behind the factories, with the extractors)
            local n0, n1 = {}, {}
            for i = 1, table.getn(mex) do
                local job = mex[i]
                if job.r23chain and not job.failed and job.count == job.r23n then table.insert(n1, job) end
            end
            for i = 1, table.getn(jobs) do
                local job = jobs[i]
                if job.priority < kR12ReclaimPrio and not job.r23chain and not job.failed and job.count == job.r23n then
                    table.insert(job.priority < 17.5 and n0 or n1, job)
                end
            end
            j0, j1 = n0, n1
        end
        Assign(st, A, b, j0, free, tick)
        -- (round 62, r62First; off) the extractors before the pass below, which takes every free engineer until the gatherers' floor is
        -- full: at 5:00 11 free points in our own cover, 5 of 24 engineers on them, 9 gathering (on the way 336 of 420 looks on
        -- SCMP_009). While the store holds something (r62_store), to r62_mex of the engineers; r35Mex alone came after the pass
        if st.L.r62First and tick <= (st.L.r62_to or 6000) and (st.massRatio or 0) >= (st.L.r62_store or 0.05) then
            local mex = {}
            for i = 1, table.getn(j1) do
                if j1[i].r12mex then j1[i].r12noRec = false table.insert(mex, j1[i]) end
            end
            local cap = R.mexCap
            R.mexCap = math.min(cap, math.max(kR12MexMin, math.ceil(R.n * (st.L.r62_mex or 0.45))))
            Assign(st, A, b, mex, free, tick)
            R.mexCap = cap
            for i = 1, table.getn(mex) do mex[i].full = false end
        end
        R12Pass(st, A, b, free, tick, R.recFloor)
        -- (round 35, r35Mex; off) extractors before the gatherers' floor. Measured 2026-12-30 against M28AI, SCMP_009 at 4:31: 37 free
        -- points in our own half, a job listed for each, 6 of 19 engineers gathering and none of them allowed to an extractor, the
        -- mass store half full. While mass lies unused (r35_store of the store) the gatherers may go to the extractor jobs, up to
        -- those jobs' own share of the engineers
        local keep1 = R.recOn <= R.recFloor
        local first = keep1 and st.L.r35Mex and tick <= (st.L.r35_to or 6000) and (st.massRatio or 0) >= (st.L.r35_store or 0.3)
        -- (round 36, r36Free; off) with the store over r36_store the floor binds for no job of this band: factories waited behind it too,
        -- 6 to 7 of them at 6:00 to 7:00 on SCMP_007 beside a store 60 % full, M28AI's 8 to 11 with the same income
        local all = first and st.L.r36Free and (st.massRatio or 0) >= (st.L.r36_store or 0.45)
        for i = 1, table.getn(j1) do j1[i].r12noRec = keep1 and not (all or (first and j1[i].r12mex)) end
    end
    Assign(st, A, b, j1, free, tick)
    R12Pass(st, A, b, free, tick, R.recFloor)
    local keep = R.recOn <= R.recFloor
    for i = 1, table.getn(j2) do j2[i].r12noRec = keep end
    Assign(st, A, b, j2, free, tick)
    R12Pass(st, A, b, free, tick, nil)
    for i = 1, table.getn(j3) do j3[i].r12noRec = true end
    Assign(st, A, b, j3, free, tick)
    R.recWant = (R.passTried == 0 or R.passFound > 0) and 1 or 0
end

local function SpareOne(st, A, b, f, ctx, byId, zones, tick)
    f.zone = ZoneOfPos(st, f.x, f.z)
    -- (round 11, E1d: no extractor of their own while the script runs, unless kE1dSpareMex)
    local mexOk = kE1dSpareMex or not E1dHolds(st)
    return SpareAssist(st, A, b, f, ctx, tick)
        or (mexOk and SpareMex(st, A, b, f, ctx, byId, tick))
        or SpareUpgrade(st, A, b, f, ctx, tick)
        or SpareReclaim(st, A, b, f, ctx, tick)
        or SpareRepair(st, A, b, f, ctx, tick)
        or SpareWalk(st, A, b, f, ctx, zones, tick)
        or SpareAir(st, A, b, f, ctx, tick)
end

local function SparePhase(st, A, b, free, byId, zones, tick)
    local ctx = { props = {} }
    local given = 0
    for i = 1, table.getn(free) do
        if given >= kSparePerCycle then break end
        local f = free[i]
        local e = f.e
        -- (an engineer on a spare action still worth it keeps it: no new orders each second)
        if not f.used and not A.Gone(e) and not e.EcoJob and (e.EcoSpareNext or 0) <= tick then
            given = given + 1
            -- (round 12, P2: its own order of the spare actions)
            local fn = SpareOne
            if b.r12 then fn = R12SpareOne end
            local ok, done = pcall(fn, st, A, b, f, ctx, byId, zones, tick)
            if not ok then
                Fault(st, b, 'spare action', done)
                done = false
            end
            if done then
                b.stats.spare = b.stats.spare + 1
            else
                e.EcoSpareNext = tick + kSpareRetryTicks
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- 6. the status line, once a game minute

local function Prune(t, tick)
    local dead = {}
    for k, v in t do
        if v <= tick then table.insert(dead, k) end
    end
    for i = 1, table.getn(dead) do t[dead[i]] = nil end
end

local function Status(st, A, b, jobs, zones, tick)
    if tick - (b.lastLog or tick) < kLogTicks then return end
    b.lastLog = tick
    Prune(b.cool, tick)
    Prune(b.noReclaim, tick)
    local kinds, names = {}, {}
    local total = 0
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        if not A.Gone(e) then
            total = total + 1
            local k
            if e:GetFractionComplete() < 1 then k = 'unbuilt'
            elseif e.EcoScript and E1dKeeps(st) then k = 'script'
            elseif e.EcoRunUntil and e.EcoRunUntil > tick then k = 'ran'
            elseif e:IsPaused() then k = 'paused'
            else
                local rec = e.EcoJob
                if not rec then k = e:IsIdleState() and 'idle' or 'none'
                elseif rec.spare then k = 'spare-' .. rec.spare
                elseif rec.orphan then k = 'finishing'
                else k = KindOf(rec.key) end
            end
            if not kinds[k] then
                kinds[k] = 0
                table.insert(names, k)
            end
            kinds[k] = kinds[k] + 1
        end
    end
    table.sort(names)
    local parts = {}
    for i = 1, table.getn(names) do table.insert(parts, names[i] .. ' ' .. kinds[names[i]]) end
    local unmet = b.unmet or { 0, 0, 0 }
    local zparts = {}
    for i = 1, table.getn(zones) do
        local z = zones[i]
        if type(z) == 'table' and (z.bpWanted or 0) >= kEpsilonBP and table.getn(zparts) < 6 then
            table.insert(zparts, string.format('z%s %.0f', tostring(z.id), z.bpWanted))
        end
    end
    local failed = 0
    for i = 1, table.getn(jobs) do
        if jobs[i].failed then failed = failed + 1 end
    end
    local w = EngineersWanted(st, A)
    local s = b.stats
    local text = string.format('%d engineers (%s); %d jobs, %d short, %d refused by all; unmet %.0f bp (T1 %.0f, T2 %.0f, T3 %.0f)%s; want T1 %d T2 %d T3 %d; last minute %d starts, %d refused, %d pulled up, %d quick idles, %d spare actions; %d errors',
        total, parts[1] and table.concat(parts, ', ') or 'none', table.getn(jobs), b.short or 0, failed,
        unmet[1] + unmet[2] + unmet[3], unmet[1], unmet[2], unmet[3],
        zparts[1] and (' [' .. table.concat(zparts, ', ') .. ']') or '',
        w[1] or 0, w[2] or 0, w[3] or 0, s.starts, s.refused, s.pulls, s.quick, s.spare, b.errors or 0)
    -- (round 8, E3: only with the flag on)
    if st.L and st.L.eco_e3 then
        text = text .. string.format('; e3: engineer cap %d, have %d, held %d', b.e3Cap or 0, total, b.e3Held or 0)
        b.e3Held = 0
    end
    -- (round 9, E1b: since the game began; the minute's are on the factories' and power's lines)
    if st.L and st.L.eco_e1b then
        text = text .. string.format('; e1b: assists begun %d (assisting now %d), pulled up for power %d', b.e1bAssists or 0,
            kinds['spare-assist'] or 0, b.e1bPulls or 0)
    end
    -- (round 10, E1c: the power rule now, and since the game began)
    if st.L and st.L.eco_e1c then
        local raised = 0
        for i = 1, table.getn(jobs) do
            if jobs[i].e1cRaised then raised = raised + 1 end
        end
        local eu = b.e1cUnmet or {}
        text = text .. string.format('; e1c: jobs raised %d; on power %d of cap %d, held at the cap %d (since the start); unmet bp fac %.0f mex %.0f energy %.0f',
            raised, b.e1cPowerOn or 0, b.e1cPowerCap or 0, b.e1cPowerHeld or 0, eu.fac or 0, eu.mex or 0, eu.energy or 0)
    end
    if type(A.Log) == 'function' then
        A.Log(st, 'board', text)
    else
        LOG(string.format('Reforged eco board army %d: %s', st.index or 0, text))
    end
    b.stats = { starts = 0, refused = 0, pulls = 0, quick = 0, spare = 0 }
end

-- (round 12, P2) a stat of our own army's (0 when the engine has none)
local function R12Stat(brain, name)
    local ok, s = pcall(brain.GetArmyStat, brain, name, 0)
    if ok and type(s) == 'table' then return tonumber(s.Value) or 0 end
    return 0
end

-- (round 12, P2) each cycle, after the spare actions: the idle engineers (standing finished, not the commander, not
-- paused or running, with no orders), the walks to extractors, the time the mass store stood full and the energy
-- short; once a minute the line
local function R12Status(st, A, b, tick)
    local R = b.r12
    local dt = tick - (R.lastSample or tick)
    R.lastSample = tick
    if (st.massRatio or 0) >= kR12FullRatio then R.fullTicks = R.fullTicks + dt end
    if R.short then R.shortTicks = R.shortTicks + dt end
    if not R.excess0 then R.excess0 = R12Stat(st.brain, 'Economy_AccumExcess_Mass') end
    local idle, walk, long = 0, 0, 0
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        if not A.Gone(e) and e ~= st.acu and e:GetFractionComplete() >= 1 then
            if e:IsIdleState() and not e:IsPaused() and not (e.EcoRunUntil and e.EcoRunUntil > tick) then idle = idle + 1 end
            -- (the reclaimers' time: reclaiming, walking, else)
            if e.EcoReclaim then
                if e:IsUnitState('Reclaiming') then R.rRec = (R.rRec or 0) + 1
                elseif e:IsUnitState('Moving') then
                    R.rMove = (R.rMove or 0) + 1
                    -- (how far a walking reclaimer is from the first item of its queue still there)
                    local lst = e.EcoReclaim.list or {}
                    for k = 1, table.getn(lst) do
                        local p = lst[k].p
                        if p and not p:BeenDestroyed() then
                            local ex, ez = A.PosOf(e)
                            local dd = VDist2(ex, ez, lst[k].x, lst[k].z)
                            R.rDist = (R.rDist or 0) + dd
                            R.rDistN = (R.rDistN or 0) + 1
                            if dd > 40 then R.rFar = (R.rFar or 0) + 1 end
                            break
                        end
                    end
                else R.rElse = (R.rElse or 0) + 1 end
            end
            local w = e.EcoR12Walk
            local j = e.EcoJob
            if w and j and type(j.key) == 'string' then
                local k = KindOf(j.key)
                if (k == 'mex' or k == 'nb') and not Busy(e) then
                    walk = walk + 1
                    if tick - (w.t0 or tick) > kR12WalkLong then long = long + 1 end
                end
            end
        end
    end
    table.insert(R.samples, idle)
    if tick - (R.logTick or tick) < kR12LogTicks then return end
    R.logTick = tick
    local s = R.samples
    table.sort(s)
    local ns = table.getn(s)
    local med, most = 0, 0
    if ns > 0 then med, most = s[math.floor((ns + 1) / 2)], s[ns] end
    local excess = R12Stat(st.brain, 'Economy_AccumExcess_Mass')
    local reclaimed = R12Stat(st.brain, 'Economy_Reclaimed_Mass')
    local mexes = 0
    local ml = st.mexes or {}
    for i = 1, table.getn(ml) do
        local m = ml[i]
        if not A.Gone(m) and m:GetFractionComplete() >= 1 then mexes = mexes + 1 end
    end
    local rc = st.eco.reclaim
    local text = string.format('r12 %d:%02d: %d engineers; idle now %d, the minute median %d, most %d; on reclaim %d (floor %d; reclaim.lua working %d; engineers wanted for it %s), reclaims begun %d (found for %d of %d tried this cycle); factory jobs %d (cap %d, held %d); extractor jobs %d (cap %d, held %d); power %d (cap %d), energy short %d s, power pulls %d; assists %d; mass store full %d s; mass lost to the full store %.0f (since the hand-over %.0f, this minute %.0f); reclaimed %.0f; the reclaimers seen reclaiming %d, walking %d (to their item %.0f on average, %d over 40 away), else %d; extractors %d; extractor walks %d (over %d s %d)',
        math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), R.n or 0, idle, med, most, R.recOn or 0,
        R.recFloor or 0, (rc and rc.working) or 0, ((R.recWant or 0) > 0) and 'yes' or 'no', R.spareRec or 0, R.passFound or 0, R.passTried or 0, R.facOn or 0, R.facCap or 0, R.facHeld or 0, R.mexOn or 0, R.mexCap or 0, R.mexHeld or 0,
        b.e1cPowerOn or 0, b.e1cPowerCap or 0, math.floor(R.shortTicks / 10), R.pulls or 0, R.assists or 0,
        math.floor(R.fullTicks / 10), excess, excess - R.excess0, excess - (R.lastExcess or R.excess0), reclaimed, R.rRec or 0, R.rMove or 0, (R.rDist or 0) / math.max(1, R.rDistN or 0), R.rFar or 0, R.rElse or 0, mexes,
        walk, math.floor(kR12WalkLong / 10), long)
    if R.smallN then text = text .. string.format('; small things begun %d', R.smallN) end   -- [r25]
    R.smallN = nil
    if st.L.r27Post or st.L.r27Spread then text = text .. import('/moho64ui/reforged/eco/post.lua').Status(st) end
    if st.L.r29Hands then text = text .. import('/moho64ui/reforged/eco/hands.lua').Status(st) end
    if st.L.r55Kill then text = text .. import('/moho64ui/reforged/eco/kill.lua').Status(st) end
    if st.L.r30Posts then text = text .. import('/moho64ui/reforged/eco/posts.lua').Status(st) end
    if st.L.r32Hunt then text = text .. import('/moho64ui/reforged/eco/hunt.lua').Status(st) end
    if st.L.r58Answer then text = text .. import('/moho64ui/reforged/eco/answer.lua').Status(st) end
    if st.L.r26Big then text = text .. string.format('; at the wrecks %d of %d wanted (sent %d times, %.0f mass lies there)', R.bigOn or 0, R.bigWant or 0, (rc and rc.big26N) or 0, (rc and rc.big26 and rc.big26.mass) or 0) end   -- [r26]
    LOG(string.format('Reforged eco board army %d: %s', st.index or 0, text))
    R.lastExcess = excess
    R.samples, R.fullTicks, R.shortTicks = {}, 0, 0
    R.pulls, R.assists, R.spareRec, R.facHeld, R.mexHeld = 0, 0, 0, 0, 0
    R.rRec, R.rMove, R.rElse, R.rDist, R.rDistN, R.rFar = 0, 0, 0, 0, 0, 0
end

-- ---------------------------------------------------------------------------------------------------------------
-- the board's step (the driver calls it every economy step; it works about once a second)

function Step(st, A)
    if not st or not A or not st.brain or not On(st) then return end
    local b = BoardState(st)
    local tick = st.tick or GetGameTick()
    if not b.lastLog then b.lastLog = tick end
    if b.lastTick and tick - b.lastTick < kEveryTicks then return end
    local zones = st.eco.zones
    if type(zones) ~= 'table' or not zones[1] then return end
    b.lastTick = tick
    LoadModules()
    b.cycle = b.cycle + 1
    local byId = {}
    for i = 1, table.getn(zones) do
        local z = zones[i]
        if type(z) == 'table' and z.id then byId[z.id] = z end
    end
    -- (round 12, P2: its state while it acts, none else)
    if R12(st) then
        b.r12 = b.r12 or { samples = {}, logTick = tick, lastSample = tick, fullTicks = 0, shortTicks = 0 }
        b.r12.short = R12EnergyShort(st)
        b.r12.full = (st.massRatio or 0) >= kR12FullRatio
        R12Wet(st, A)
    else
        b.r12 = nil
    end
    -- (round 12, P2, TEST ONLY: the parts timed with st.L.eco_r12prof)
    local pt = st.L.eco_r12prof and PClock and PClock()
    local jobs, byKey = Gather(st, A, b, zones, tick)
    pt = PT(st, 'board.gather', pt)
    local free = Survey(st, A, b, byKey, tick)
    pt = PT(st, 'board.survey', pt)
    -- (round 10, E1c: the engineers on power, after the finished jobs were let go)
    E1cPower(st, A, b)
    -- (round 12, P2: the counts and bounds, power first)
    if b.r12 then
        R12Count(st, A, b)
        R12Assign(st, A, b, jobs, free, tick)
    else
        Assign(st, A, b, jobs, free, tick)
    end
    pt = PT(st, 'board.assign', pt)
    Pull(st, A, b, jobs, byKey, tick)
    if b.r12 then R12PowerPull(st, A, b, jobs, byKey, tick) end
    Unmet(st, A, b, jobs, free)
    pt = PT(st, 'board.pull', pt)
    SparePhase(st, A, b, free, byId, zones, tick)
    pt = PT(st, 'board.spare', pt)
    b.jobs = jobs
    Status(st, A, b, jobs, zones, tick)
    if b.r12 then R12Status(st, A, b, tick) end
    PT(st, 'board.status', pt)
end

-- ---------------------------------------------------------------------------------------------------------------
-- the engineers the factories should make now, by tier: { [1] = n, [2] = n, [3] = n }
--
-- The last cycle's unmet build power, less the free engineers no job took (a higher tier's spare covers a lower
-- tier's want), in engineers of the job's own tier (T1 5, T2 12.5, T3 30), less those in production; at most
-- kMaxQueued in production at once and kEngCapBase + kEngCapPerMass per mass/s in all (round 8's E3: and the cap by
-- game time, E3Cap); none while mass is short.
-- The table is the same all this tick: a factory module that orders one should take it off (NoteOrdered, or
-- w[tier] = w[tier] - 1), so the next factory asked in the same tick sees it.

-- (E3) the engineer cap at this tick, or nil (the flag off)
local function E3Cap(st, tick)
    if not (st.L and st.L.eco_e3) then return nil end
    local n = table.getn(kE3Ticks)
    if n < 1 then return nil end
    if tick <= kE3Ticks[1] then return kE3Caps[1] end
    for i = 2, n do
        if tick <= kE3Ticks[i] then
            local t0, t1 = kE3Ticks[i - 1], kE3Ticks[i]
            local c0, c1 = kE3Caps[i - 1], kE3Caps[i]
            return math.floor(c0 + (c1 - c0) * (tick - t0) / math.max(1, t1 - t0))
        end
    end
    return kE3Caps[n]
end

function EngineersWanted(st, A)
    if not st then return { 0, 0, 0 } end
    local b = BoardState(st)
    local tick = st.tick or GetGameTick()
    if b.wanted and b.wantedTick == tick then return b.wanted end
    local w = { 0, 0, 0 }
    b.wanted, b.wantedTick = w, tick
    if not On(st) or not b.unmet or not A then return w end
    if (st.massRatio or 0) < kShortMassRatio and (st.massAsk or 0) > (st.massIn or 0) then return w end
    local inProd, total = { 0, 0, 0 }, 0
    local list = st.engineers or {}
    for i = 1, table.getn(list) do
        local e = list[i]
        if not A.Gone(e) then
            total = total + 1
            if e:GetFractionComplete() < 1 then
                local t = TierOf(A, e)
                inProd[t] = inProd[t] + 1
            end
        end
    end
    local need = { 0, 0, 0 }
    local carry = 0
    -- (a tier no finished factory of ours can make yet is not asked for: it would hold the room the others need)
    local facTech = math.max(1, st.landTech or 0, st.airTech or 0)
    for t = 3, 1, -1 do
        local u = b.unmet[t] or 0
        local avail = ((b.leftover and b.leftover[t]) or 0) + carry
        if avail >= u then
            carry = avail - u
            u = 0
        else
            u = u - avail
            carry = 0
        end
        need[t] = math.max(0, math.ceil(u / kTierBP[t] - kRoundSlack) - inProd[t])
        if t > facTech then need[t] = 0 end
    end
    local income = st.massInAvg or st.massIn or 0
    local cap = math.floor(math.min(kEngCapMax, kEngCapBase + kEngCapPerMass * income))
    -- (E3: the cap by game time, when it is the lower; counted when it holds back engineers the jobs want)
    local e3 = E3Cap(st, tick)
    if e3 then
        b.e3Cap = e3
        if e3 < cap then cap = e3 end
        if total >= e3 and need[1] + need[2] + need[3] > 0 then b.e3Held = (b.e3Held or 0) + 1 end
    end
    local room = math.min(cap - total, kMaxQueued - (inProd[1] + inProd[2] + inProd[3]))
    for t = 3, 1, -1 do
        local n = math.max(0, math.min(need[t], room))
        w[t] = n
        room = room - n
    end
    return w
end

-- (round 17 step 2a, r17EngCap: archive/ai-plans/round-17-2a.md) the engineers in all for eco/factories.lua's Hand,
-- which asks it for every engineer whichever rule hands it (the reference line E1c, r12's reclaim engineers, the
-- board): EngineersWanted's ceiling of 150, and with eco_e3 the cap by game time (45 to 6:00, 120 from 12:00). The
-- reference line's tie at -100% on both engineers and army handed engineers to the unit cap (559 at 27:00, SCMP_009
-- Extreme), past the 120 eco_e3 meant. (Wave 2 held them to the income's cap too, 8 + 1.5 per mass/s: that cut the
-- early reclaim engineers r12 asks for, NO_RECLAIM 9 to 13 at Extreme; the cap by time alone leaves the opening's
-- counts as they were: SCMP_027 Extreme had 29, 53 and 62 at 6, 8 and 10 minutes)
function EngineerCap(st)
    if not st then return nil end
    local cap = kEngCapMax
    local e3 = E3Cap(st, st.tick or GetGameTick())
    if e3 and e3 < cap then cap = e3 end
    return cap
end

-- a factory module ordered an engineer of this tier: one fewer wanted for the rest of this tick
function NoteOrdered(st, tier)
    local b = st and st.eco and st.eco.board
    if not b or not b.wanted or b.wantedTick ~= (st.tick or GetGameTick()) then return end
    local t = ClampTier(tier)
    b.wanted[t] = math.max(0, (b.wanted[t] or 0) - 1)
end
