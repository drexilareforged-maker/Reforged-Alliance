-- Reforged AI, the round-7 economy: reclaim sized by its value (ours, 2026-12-03 night). Written for this project from
-- the plain-words description archive/ai-plans/m28-clean-room-economy.md (feature 5), under the contract
-- archive/ai-plans/round-7-build-contract.md; nothing in it comes from another AI's code.
--
--   the reclaim map  cells kCell wide (about one engineer's reach), each with its total mass, its biggest item, the mass
--                    in items of kLarge and more and of kHuge and more, and its energy (trees); items under kMinItem
--                    mass are left out unless they hold energy. Counted a block at a time (one GetReclaimablesInRect
--                    for kBlock x kBlock cells), nearest our start first, the whole map over the first minute; after
--                    that a slice every step (the map once in kCycleTicks), the blocks round a recent fight every
--                    kFightEvery (its wrecks), and the cells an engineer works whenever it looks at them. Summed per
--                    zone into zone.reclaimMass and zone.reclaimBig.
--   the jobs         20  mass storage under 15% and 1000+ mass of larger items in the zone: one engineer on the items
--                        of 50+, two or three on the rest (more at 3000 and 10000)
--                    70  trees for energy while power is low and the gross under 120 E/s
--                    80  mass low: one engineer per 250 mass up to 8; under 35% storage a tenth of the zone's reclaim
--                        in build power (one T1 engineer per 50 mass) up to 20 (40 for huge fields); under 50% two
--                    120 a wreck of 8000+ mass: one engineer, once no enemy fighting units are near it
--   the choice       the nearest cell, one that holds larger items as if half as far, one already worked by others
--                    as farther when its field is thin; inside, the nearest item above the job's floor, then the next
--                    nearest within kChainStep, kQueue of them queued; when the engineer is idle again, its next items
--                    in reach, up to kChainMax in a row while mass storage is under 70%. Items an engineer was given
--                    and left whole while idle next to them are marked unreachable and skipped.
--   the stop         at 90% mass storage (st.eco.reclaim.stop): no reclaim jobs, every reclaim job Done.
--   the commander    CommanderReclaim: items of 10 to 25 mass and more within its reach, when it has no order but a
--                    move.
--   fair play        cells on our side, or in zones without enemy fighting units, and only where the threat map
--                    (A.Danger) and the units we see (A.EnemyNear) show nobody.

-- ---------------------------------------------------------------------------------------------------------------
-- the numbers (the description's, rounded; the tuning's to change)

-- the map
local kCell = 8                -- a cell's width: about one engineer's reach
local kBlock = 4               -- cells on a side of a counted block (one GetReclaimablesInRect each: 32 x 32)
local kMinItem = 0.8           -- items under this mass are not counted (unless they hold energy)
local kMinEnergyItem = 4       -- an item with this much energy counts for the energy (trees)
local kLarge = 10              -- a "larger" item
local kHuge = 50               -- the items of the rush job's own engineer
local kWreckMass = 8000        -- a big wreck: an engineer of its own
local kBuildTicks = 600        -- the first count of the whole map spread over this (the first minute)
local kCycleTicks = 1200       -- then the whole map counted again once in this
local kPropBudget = 4000       -- props read in a step at most (the count goes slower on a dense map)
local kMaxBlocks = 120         -- blocks counted in a step at most
local kFightR = 60             -- the cells within this of a fight ...
local kFightEvery = 100        -- ... counted again this often ...
local kFightTicks = 1800       -- ... for this long after it ended
local kAssignPerStep = 1500    -- cells given their zone in a step at most

-- the jobs
local kT1BP = 5                -- a T1 engineer's build power
local kPrioRush, kPrioTrees, kPrioMass, kPrioWreck = 20, 70, 80, 120
local kRushRatio = 0.15        -- mass storage under this ...
local kRushMin = 1000          -- ... and this much mass in larger items in the zone: the rush jobs
local kTreeGross = 120         -- trees only while the gross energy is under this
local kTreeEnergyRatio = 0.25  -- energy "low" when stored under this (or power.lua's low flag)
local kTreeZoneMinE = 300      -- a zone with this much energy in trees at least
local kTreeEPerEng = 1500      -- an engineer per this much energy ...
local kTreeMaxEng = 3          -- ... up to this
local kTreeCellMinE = 20       -- a cell worth walking to for its energy
local kTreeStopRatio = 0.9     -- a tree reclaimer stops going on at this energy storage
local kLowRatio = 0.25         -- mass "low": stored under this, ...
local kLowNetRatio = 0.5       -- ... or spending above income with stored under this
local kLowPerEng = 250         -- mass low: an engineer per this much mass ...
local kLowMax = 8              -- ... up to this
local kMidRatio = 0.35         -- under this storage: ...
local kMidPerEng = 50          -- ... an engineer per this much mass (a tenth of the mass in build power) ...
local kMidMax = 20             -- ... up to this ...
local kMidMaxHuge = 40         -- ... or this in a huge field ...
local kHugeField = 4000        -- ... of this much mass
local kTwoRatio = 0.5          -- under this storage: ...
local kTwoMin = 100            -- ... two engineers when the zone holds this much ...
local kOneMin = 30             -- ... one when it holds this much
local kCellMinMass = 2         -- a cell worth walking to for its mass
local kFailHold = 100          -- a job whose Start found nothing is left out this long

-- the choice and the work
local kLargeNear = 0.5         -- a cell with a larger item counted as this much as far
local kThinPerEng = 150        -- a field is thin under this much mass per engineer on it ...
local kCrowdDist = 30          -- ... and each engineer there adds this much distance (and the distance once more)
local kCandidates = 4          -- cells weighed in full (danger, items) for one engineer
local kQueue = 6               -- items queued at once
local kChainMax = 20           -- items in a row before the engineer is handed back
local kChainRatio = 0.7        -- an engineer goes on to the next item only under this mass storage
local kChainStep = 12          -- the next item queued within this of the last
local kContinueR = 12          -- the next item in reach of an idle engineer
local kClaimTicks = 600        -- an item given to an engineer is its own this long ...
local kShareMass = 200         -- ... unless it holds this much mass (then any engineer may take it)
local kGraceTicks = 5          -- an engineer is not judged idle this soon after its orders
local kStuckTicks = 300        -- an engineer with orders that has not moved or reclaimed this long is stuck
local kBadNear = 20            -- an engineer idle within this of an item it was given and left whole: unreachable
local kBadFails = 2            -- left whole this many times anywhere: unreachable
local kBadTicks = 3000         -- an unreachable item skipped this long
local kWholeShare = 0.98       -- an item with this share of its value left was not touched
local kEnergyWeight = 0.1      -- an item's value for that test: its mass and this much of its energy
local kWreckReissue = 5        -- a wreck's reclaim ordered again at most this often
local kCleanTicks = 600        -- the claims and marks cleaned this often
local kLogTicks = 600          -- the status line once a minute

-- safety and fair play
local kDangerR = 30            -- the threat map read this far round a cell
local kDangerMax = 80          -- more than this there (or st.L.engineerDanger): the cell is left
local kEnemyR = 40             -- enemy fighting units seen within this of a cell: the cell is left
local kWreckSafeR = 60         -- a big wreck: no enemy fighting units within this

-- the stop
local kStopOn = 0.90           -- all reclaim stops at this mass storage ...
local kStopOff = 0.85          -- ... and starts again under this

-- the commander
local kAcuReach = 10           -- the items within this of the commander
local kAcuMin = 25             -- its floor ...
local kAcuMinLow = 10          -- ... and under kAcuLowRatio mass storage this one
local kAcuLowRatio = 0.3
local kAcuMassFloor = 3        -- want 'mass' (mass nearly empty): any wreck or rock of this
local kAcuItems = 4            -- items at once
local kAcuEnemyR = 40          -- not with enemy fighting units this near
local kAcuEvery = 10           -- not again within this
local kAcuMaxMoves = 3         -- its queue may hold this many moves at most (they are given back after)

-- spare engineers (the board's idle fall-through)
local kSpareRatio = 0.6        -- idle engineers reclaim under this mass storage
local kSpareRange = 150        -- within this of themselves

-- round 12, P2 (st.L.eco_r12board; archive/ai-plans/round-12-plan.md, P2), acting while the calculator's plan does not
-- run. Module fields, not locals (the upvalue limit). With the flag off nothing below is read.
--   no stop at high mass storage (the 90% stop and the 70% chain limit are not read);
--   the reclaim by value: each zone's job 'reclaim:<zone>:r12' (the board gives it its floor's priority) for one
--   engineer per kR12PerEng mass in the zone, kR12ZoneMax at most, one from kR12ZoneMin; its cells chosen by mass
--   over distance ((distance + kR12DistPad) / the mass in its items of kR12MinItem and more, per engineer on it), in a
--   cell the biggest such item first, then the nearest ones round it (kR12Window cells each way, each within
--   kR12ChainStep of the last), kR12Queue at a time and kR12ChainMax in a row; R12Spare, the board's idle
--   fall-through, the same choice over the cells of every zone not theirs within kR12SpareRange of the engineer;
--   each zone's job twice: ':r12' (the floor's, see eco/board.lua) and ':r12x' (for the engineers past it)
kR12Jobs = false           -- (the zones' value jobs listed: off, the board's own reclaim passes match engineers better)
kR12PerEng = 100
kR12ZoneMax = 10
kR12ZoneMin = 25
kR12DistPad = 5
kR12Queue = 16
kR12ChainMax = 60
kR12ContinueR = 20
kR12SpareRange = 240
kR12NearReach = 90         -- (R12Spare looks this near first)
kR12ZonePad = 40           -- (a zone counts for R12Spare when its centre is within the range, its radius and this)
kR12MinItem = 3            -- (the value mode: items under this left; the cells valued by their items of this and more)
kR12Window = 2             -- (its window round the chosen cell, in cells each way: 5 x 5 cells of 8)
kR12ChainStep = 16         -- (the next item queued within this of the last, the best by its mass over (the way + kR12ChainPad))
kR12ChainPad = 3

-- 2026-12-04 night, reclaim like M28 (P1; the reason given: reclaim is an economy matter, and the reason the other
-- AI's army is better; st.L.reclaim15, on in the development line). Module fields (the upvalue limit).
--   our own dead first: every kRingEvery the wrecks within kRingR of our start (the ring) are listed; the zone's job
--     'reclaim:<zone>:ring' (priority kPrioRing, so it may pull) takes one engineer per kRingPerEng of their mass, up to
--     kRingMaxEng, each on the wreck worth most a second (its mass over the walk) and those round it; a wreck with an
--     enemy fighting unit within kRingEnemyR is left;
--   wrecks on our half under our army's cover: a cell on our side that the threat map or a seen enemy would bar is
--     worked when our land army within kCoverR holds kCoverRatio x the enemy's seen there and none is within
--     kCoverEnemyR;
--   the map by value: a cell scored by the seconds of engineer time a mass, the walk (kEngSpeed) and the work (wrecks
--     at kWreckRate, trees and rocks at kTreeRate, the measured rates of the calculator), its take capped at kTakeCap;
--   fair play: a wreck counts only once we have seen it (one of our units within kSeeR of it when it is counted; the
--     map's own props are known from the start);
--   the commander reclaims as it moves (CommanderReclaim, each step);
--   st.reclaimRate: mass a second reclaimed over the last kRateWindow ticks; st.reclaimAhead: the mass our reclaimers
--     were given and have not yet taken.
kRingR = 150
kRingEvery = 30
kRingMin = 10
kRingEnemyR = 25
kRingPerEng = 150
kRingMaxEng = 8
kPrioRing = 12
kRingQueue = 8
kRingChainR = 40
kRingMinEng = 5
kCoverR = 50
kCoverRatio = 1.5
kCoverEnemyR = 15
kSeeR = 32
kEngSpeed = 1.9
kTreeRate = 1.75
kWreckRate = 20
kTakeCap = 200
kRateWindow = 600
kHopR = 70                 -- an idle reclaimer with nothing in reach goes on to the best cell within this
kContestMin = 600          -- a cell in a contested zone on their side: our land army there at least this much mass

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local function On(st)
    return st and st.L and st.L.eco_reclaim ~= false
end

-- (round 12, P2) the board after the plan's hand-over: the flag on, the plan not running
local function R12(st)
    local L = st and st.L
    if not (L and L.eco_r12board) then return false end
    local P = st.eco and st.eco.plan
    return not (P and P.active)
end

-- (2026-12-04 night) reclaim like M28
local function R15(st)
    return st and st.L and st.L.reclaim15 and true or false
end

-- (2026-12-05, the review: P3's eco/siege.lua InReach) a place within their remembered artillery or missile reach
-- and outside our cover: no reclaimer goes there (our missile losses of 7 to 19k were mostly units outside the
-- umbrella). False without the siege module (r15Siege / r15Spot off: st.r15 nil)
local SiegeMod = nil
local function InReach(st, x, z)
    if SiegeMod == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/siege.lua')
        SiegeMod = (ok and type(m) == 'table' and type(rawget(m, 'InReach')) == 'function') and m or false
    end
    if not SiegeMod or not st.r15 then return false end
    local ok, r = pcall(SiegeMod.InReach, st, x, z)
    if ok and r then
        local R = st.eco and st.eco.reclaim
        if R then R.inReach = (R.inReach or 0) + 1 end
        return true
    end
    return false
end

-- the stop at high mass storage, in force (round 12, P2: never with its flag)
local function Stopped(st, R)
    return R.stop and not R12(st)
end

-- (round 12, P2: the cells' mass in items of kR12MinItem and more, rec.mid, counted once an army with the flag has
-- made its reclaim map; without the flag nothing of it)
local R12Mid = false
-- (reclaim15: the cells' mass in wrecks, rec.wreck, counted once an army with the flag has made its reclaim map)
local R15Wreck = false

local function Say(st, A, text)
    if A and A.Log then
        A.Log(st, 'reclaim', text)
    else
        LOG(string.format('Reforged eco reclaim army %d: %s', st.index or 0, text))
    end
end

local function Clock(tick)
    return string.format('%d:%02d', math.floor(tick / 600), math.mod(math.floor(tick / 10), 60))
end

local IsPropFn   -- (the engine's IsProp, looked up once)
local function IsPropObj(p)
    if IsPropFn == nil then IsPropFn = rawget(_G, 'IsProp') or false end
    if IsPropFn then return IsPropFn(p) end
    return type(p.GetUnitId) ~= 'function'
end

local function PropId(p)
    return p.EntityId or p:GetEntityId()
end

local function EngId(u)
    return u:GetEntityId()
end

-- a prop's mass left (as ai.lua's PropMass, the engine's ReforgedFast.Props: the same arithmetic)
local function PropMass(p)
    local m = p.MaxMassReclaim or p.MassReclaim or 0
    if type(m) ~= 'number' or m <= 0 then return 0 end
    local left = p:GetFractionComplete()
    if type(p.ReclaimLeft) == 'number' then left = math.min(left, p.ReclaimLeft) end
    return m * left
end

-- its energy left (m: its mass left; the same share of its energy is left)
local function PropEnergy(p, m)
    local me = p.MaxEnergyReclaim or p.EnergyReclaim
    if type(me) ~= 'number' or me <= 0 then return 0 end
    local mm = p.MaxMassReclaim or p.MassReclaim
    if type(mm) == 'number' and mm > 0 then return me * m / mm end
    local left = p:GetFractionComplete()
    if type(p.ReclaimLeft) == 'number' then left = math.min(left, p.ReclaimLeft) end
    return me * left
end

-- a reclaimable that counts: its mass, energy and place (nil: not a prop, gone, or too small)
local function ReadProp(p)
    if not p or not IsPropObj(p) or p:BeenDestroyed() then return nil end
    local m = PropMass(p)
    local e = PropEnergy(p, m)
    if m < kMinItem and e < kMinEnergyItem then return nil end
    local x, _, z = p:GetPositionXYZ()
    return m, e, x, z
end

-- (reclaim15) a wreck (a unit's remains or the map's wreckage, not a tree or a rock): its blueprint's name, read once
-- per blueprint
local WreckBp = {}
local function IsWreck(p)
    local ok, bp = pcall(function() return p:GetBlueprint() end)
    local id = ok and type(bp) == 'table' and bp.BlueprintId
    if type(id) ~= 'string' then return false end
    local w = WreckBp[id]
    if w == nil then
        w = string.find(string.lower(id), 'wreck', 1, true) and true or false
        WreckBp[id] = w
    end
    return w
end

-- (reclaim15, fair play) may we count this prop? The map's own props, and its wreckage counted in the first pass, are
-- known from the start; a wreck made since only once seen: one of our units within kSeeR of it when it is counted
local function Known(R, p, x, z)
    if not R.r15 or not IsWreck(p) then return true end
    local id = PropId(p)
    if R.seen[id] then return true end
    if not R.built then
        R.seen[id] = true
        return true
    end
    local n = 0
    if R.brain then n = R.brain:GetNumUnitsAroundPoint(categories.ALLUNITS, Vector(x, GetSurfaceHeight(x, z), z), kSeeR, 'Ally') or 0 end
    if n > 0 then
        R.seen[id] = true
        return true
    end
    return false
end

-- a place nearer our start than any enemy's (the enemies' starts are public)
local function OurSide(st, x, z)
    local home = VDist2(x, z, st.x or x, st.z or z)
    for _, e in (st.enemies or {}) do
        if VDist2(x, z, e.x, e.z) < home then return false end
    end
    return true
end

-- a unit state asked safely (a name the engine does not know raises an error)
local function StateIs(u, s)
    local ok, r = pcall(u.IsUnitState, u, s)
    return ok and r
end

local function DangerMax(st)
    return (st.L and st.L.engineerDanger) or kDangerMax
end

-- ---------------------------------------------------------------------------------------------------------------
-- zones (eco/zones.lua's ZoneAt when there; else the nearest zone centre)

local ZonesMod   -- (nil: not looked up yet; false: not there)
local function ZonesModule()
    if ZonesMod == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/zones.lua')
        ZonesMod = (ok and m) or false
    end
    return ZonesMod
end

local function ZoneOfPoint(st, x, z)
    local zones = st.eco and st.eco.zones
    if type(zones) ~= 'table' or not zones[1] then return nil end
    local Z = ZonesModule()
    if Z and Z.ZoneAt then
        local ok, zr = pcall(Z.ZoneAt, st, x, z)
        if ok and type(zr) == 'table' and zr.id then return zr end
    end
    local best, bestD
    for i = 1, table.getn(zones) do
        local zr = zones[i]
        if zr and zr.id and zr.x and zr.z then
            local d = VDist2(x, z, zr.x, zr.z)
            if not bestD or d < bestD then best, bestD = zr, d end
        end
    end
    return best
end

-- ---------------------------------------------------------------------------------------------------------------
-- the state: st.eco.reclaim

local function State(st)
    st.eco = st.eco or {}
    local R = st.eco.reclaim
    if R and R.cells then return R end
    R = R or {}
    st.eco.reclaim = R
    if st.L and st.L.eco_r12board then R12Mid = true end
    if R15(st) then R15Wreck = true end
    local w, h = st.mapW, st.mapH
    if not w or not h then w, h = GetMapSize() end
    R.ncx = math.floor(w / kCell) + 1
    R.ncz = math.floor(h / kCell) + 1
    R.nbx = math.ceil(R.ncx / kBlock)
    R.nbz = math.ceil(R.ncz / kBlock)
    -- (the blocks in the order they are counted: nearest our start first, ties by index)
    local list = {}
    local hx, hz = st.x or w / 2, st.z or h / 2
    local span = kBlock * kCell
    for bz = 0, R.nbz - 1 do
        for bx = 0, R.nbx - 1 do
            table.insert(list, { b = bz * R.nbx + bx, d = VDist2((bx + 0.5) * span, (bz + 0.5) * span, hx, hz) })
        end
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.b < b.b
    end)
    R.order = {}
    for i = 1, table.getn(list) do R.order[i] = list[i].b end
    R.stop = R.stop or false
    R.cells = {}        -- cell index -> its record (nil: nothing counted there)
    R.zoneOf = {}       -- cell index -> its zone id (false: none; nil: not given yet)
    R.side = {}         -- cell index -> on our side
    R.queued = {}       -- cell index -> waiting for its zone
    R.unzoned, R.unzonedAt = {}, 1
    R.zs = {}           -- zone id -> its sums
    R.byId = {}         -- zone id -> zone record (this step's)
    R.cellEng = {}      -- cell index -> our engineers working it
    R.claim = {}        -- prop id -> { eng = engineer id, untilTick }
    R.bad = {}          -- prop id -> unreachable until this tick
    R.fail = {}         -- prop id -> times left whole (far from the engineer)
    R.cellBad = {}      -- cell index -> nothing usable there until this tick
    R.failUntil = {}    -- job key -> left out until this tick
    R.fightAt = {}      -- index in st.recentFights -> tick its blocks were last counted
    R.scanAt, R.built, R.passes = 1, false, 0
    R.total, R.count, R.badCount, R.working = 0, 0, 0, 0
    -- (reclaim15: the wrecks seen, the ring's wrecks, the reclaimed mass by tick for the rate)
    R.r15, R.brain = R15(st), st.brain
    R.seen = {}         -- prop id -> seen (a wreck)
    R.ring = {}         -- prop id -> { p, id, m0, x, z, t0, zone }
    R.ringIds = {}      -- the ring's wreck ids in the order found (ids ascending within a scan)
    R.ringMade, R.ringTaken, R.ringGone = 0, 0, 0
    R.recHist = {}      -- { tick, reclaimed } every step, the last kRateWindow ticks
    return R
end

-- ---------------------------------------------------------------------------------------------------------------
-- the cells and the zones' sums

local function NewRec(cx, cz)
    return { x = (cx + 0.5) * kCell, z = (cz + 0.5) * kCell, mass = 0, large = 0, huge = 0, energy = 0,
        big = 0, bigX = 0, bigZ = 0, bigP = nil, items = 0 }
end

local function AddItem(rec, m, e, x, z, p)
    rec.items = rec.items + 1
    if m >= kMinItem then
        rec.mass = rec.mass + m
        if m >= kLarge then rec.large = rec.large + m end
        if m >= kHuge then rec.huge = rec.huge + m end
        if m > rec.big then rec.big, rec.bigX, rec.bigZ, rec.bigP = m, x, z, p end
        if R12Mid and m >= kR12MinItem then rec.mid = (rec.mid or 0) + m end
        -- (reclaim15: the mass in wrecks, for the work's rate)
        if R15Wreck and m >= kLarge and IsWreck(p) then rec.wreck = (rec.wreck or 0) + m end
    end
    if e >= kMinEnergyItem then rec.energy = rec.energy + e end
end

-- a prop into the records being made (keyed by cell index)
local function Put(recs, ncx, m, e, px, pz, p)
    local cx, cz = math.floor(px / kCell), math.floor(pz / kCell)
    local idx = cz * ncx + cx
    local rec = recs[idx]
    if not rec then
        rec = NewRec(cx, cz)
        recs[idx] = rec
    end
    AddItem(rec, m, e, px, pz, p)
    return idx
end

local function ZoneSum(R, zid)
    local zs = R.zs[zid]
    if not zs then
        zs = { mass = 0, large = 0, huge = 0, energy = 0, oMass = 0, oLarge = 0, oEnergy = 0, sx = 0, sz = 0, ex = 0,
            ez = 0, big = 0, bigX = 0, bigZ = 0, cells = {}, wrecks = {}, dirty = false }
        R.zs[zid] = zs
    end
    return zs
end

-- a cell's record added to (sign 1) or taken from (sign -1) its zone's sums; side: the cell is on our side
local function Fold(zs, rec, side, sign)
    zs.mass = zs.mass + sign * rec.mass
    zs.large = zs.large + sign * rec.large
    zs.huge = zs.huge + sign * rec.huge
    zs.energy = zs.energy + sign * rec.energy
    zs.sx = zs.sx + sign * rec.mass * rec.x
    zs.sz = zs.sz + sign * rec.mass * rec.z
    zs.ex = zs.ex + sign * rec.energy * rec.x
    zs.ez = zs.ez + sign * rec.energy * rec.z
    if side then
        zs.oMass = zs.oMass + sign * rec.mass
        zs.oLarge = zs.oLarge + sign * rec.large
        zs.oEnergy = zs.oEnergy + sign * rec.energy
    end
end

local function Biggest(zs, rec)
    if rec.big > zs.big then zs.big, zs.bigX, zs.bigZ = rec.big, rec.bigX, rec.bigZ end
end

-- a zone's sums made again from its cells (its biggest item, its wrecks, and the running sums' rounding)
local function Recompute(R, zs)
    zs.mass, zs.large, zs.huge, zs.energy, zs.oMass, zs.oLarge, zs.oEnergy = 0, 0, 0, 0, 0, 0, 0
    zs.sx, zs.sz, zs.ex, zs.ez = 0, 0, 0, 0
    zs.big, zs.bigX, zs.bigZ = 0, 0, 0
    local wrecks = {}
    local cells = zs.cells
    for i = 1, table.getn(cells) do
        local idx = cells[i]
        local rec = R.cells[idx]
        if rec then
            Fold(zs, rec, R.side[idx], 1)
            Biggest(zs, rec)
            if rec.big >= kWreckMass then table.insert(wrecks, idx) end
        end
    end
    zs.wrecks = wrecks
    zs.dirty = false
end

-- a cell's new count (rec nil: nothing there now)
local function SetCell(R, idx, rec)
    local old = R.cells[idx]
    if old == nil and rec == nil then return end
    R.cells[idx] = rec
    if old then R.total, R.count = R.total - old.mass, R.count - 1 end
    if rec then R.total, R.count = R.total + rec.mass, R.count + 1 end
    local zid = R.zoneOf[idx]
    if zid then
        local zs = ZoneSum(R, zid)
        local side = R.side[idx]
        if old then Fold(zs, old, side, -1) end
        if rec then
            Fold(zs, rec, side, 1)
            Biggest(zs, rec)
            if rec.big >= kWreckMass then zs.dirty = true end
        end
        if old and (old.big >= zs.big or old.big >= kWreckMass) then zs.dirty = true end
    elseif zid == nil and rec and not R.queued[idx] then
        R.queued[idx] = true
        table.insert(R.unzoned, idx)
    end
end

-- one block counted afresh; returns the props read
local function ScanBlock(R, b)
    if not b then return 0 end
    local bx = math.mod(b, R.nbx)
    local bz = math.floor(b / R.nbx)
    local cx0, cz0 = bx * kBlock, bz * kBlock
    local cx1 = math.min(R.ncx - 1, cx0 + kBlock - 1)
    local cz1 = math.min(R.ncz - 1, cz0 + kBlock - 1)
    if cx1 < cx0 or cz1 < cz0 then return 0 end
    local x0, z0, x1, z1 = cx0 * kCell, cz0 * kCell, (cx1 + 1) * kCell, (cz1 + 1) * kCell
    local recs, read, ncx = {}, 0, R.ncx
    local fast = rawget(_G, 'ReforgedFast')
    if fast and fast.Props then
        -- (the engine's C++ list: props only, not being destroyed, with their mass and place)
        local found, count = fast.Props(x0, z0, x1, z1, 0)
        if found then
            for j = 1, (count or 0), 4 do
                local p, m, px, pz = found[j], found[j + 1], found[j + 2], found[j + 3]
                read = read + 1
                if px >= x0 and px < x1 and pz >= z0 and pz < z1 then
                    local e = PropEnergy(p, m)
                    if (m >= kMinItem or e >= kMinEnergyItem) and Known(R, p, px, pz) then Put(recs, ncx, m, e, px, pz, p) end
                end
            end
        end
    else
        local found = GetReclaimablesInRect(x0, z0, x1, z1)
        if found then
            for i = 1, table.getn(found) do
                read = read + 1
                local p = found[i]
                local m, e, px, pz = ReadProp(p)
                if m and px >= x0 and px < x1 and pz >= z0 and pz < z1 and Known(R, p, px, pz) then Put(recs, ncx, m, e, px, pz, p) end
            end
        end
    end
    for cz = cz0, cz1 do
        for cx = cx0, cx1 do
            local idx = cz * ncx + cx
            SetCell(R, idx, recs[idx])
        end
    end
    return read
end

-- every block touching a rectangle counted afresh
local function ScanArea(R, x0, z0, x1, z1)
    local span = kBlock * kCell
    local bx0 = math.max(0, math.floor(x0 / span))
    local bz0 = math.max(0, math.floor(z0 / span))
    local bx1 = math.min(R.nbx - 1, math.floor(x1 / span))
    local bz1 = math.min(R.nbz - 1, math.floor(z1 / span))
    local read = 0
    for bz = bz0, bz1 do
        for bx = bx0, bx1 do read = read + ScanBlock(R, bz * R.nbx + bx) end
    end
    return read
end

-- the blocks round the last fights (command.lua's st.recentFights, when the core runs), counted again while their
-- wrecks are fresh
local function FightRefresh(st, R)
    local fights = st.recentFights
    if type(fights) ~= 'table' then return 0 end
    local read = 0
    local nf = table.getn(fights)
    for i = math.max(1, nf - 9), nf do
        local f = fights[i]
        if type(f) == 'table' and f.x and f.z and f.tick and st.tick - f.tick < kFightTicks then
            local last = R.fightAt[i]
            if not last or st.tick - last >= kFightEvery then
                R.fightAt[i] = st.tick
                read = read + ScanArea(R, f.x - kFightR, f.z - kFightR, f.x + kFightR, f.z + kFightR)
            end
        end
    end
    return read
end

-- the cells counted before the zones were made (or new since) given their zone
local function AssignZones(st, R)
    local zones = st.eco.zones
    if not st.eco.zonesReady or type(zones) ~= 'table' or not zones[1] then return end
    local list = R.unzoned
    local total = table.getn(list)
    local i = R.unzonedAt
    local last = math.min(total, i + kAssignPerStep - 1)
    while i <= last do
        local idx = list[i]
        local cx, cz = math.mod(idx, R.ncx), math.floor(idx / R.ncx)
        local x, z = (cx + 0.5) * kCell, (cz + 0.5) * kCell
        local zr = ZoneOfPoint(st, x, z)
        if zr then
            R.zoneOf[idx] = zr.id
            R.side[idx] = OurSide(st, x, z)
            local zs = ZoneSum(R, zr.id)
            table.insert(zs.cells, idx)
            local rec = R.cells[idx]
            if rec then
                Fold(zs, rec, R.side[idx], 1)
                Biggest(zs, rec)
                if rec.big >= kWreckMass then zs.dirty = true end
            end
        else
            R.zoneOf[idx] = false
        end
        R.queued[idx] = nil
        i = i + 1
    end
    R.unzonedAt = i
    if i > total then R.unzoned, R.unzonedAt = {}, 1 end
end

-- the zones' sums written on the zone records (one zone a step summed again in full)
local function ZoneSums(st, R)
    local zones = st.eco.zones
    if type(zones) ~= 'table' then return end
    local byId = {}
    local nz = table.getn(zones)
    for i = 1, nz do
        local zr = zones[i]
        if type(zr) == 'table' and zr.id then byId[zr.id] = zr end
    end
    R.byId = byId
    if nz > 0 then
        R.sumAt = math.mod(R.sumAt or 0, nz) + 1
        local zr = zones[R.sumAt]
        local zs = zr and zr.id and R.zs[zr.id]
        if zs then zs.dirty = true end
    end
    for i = 1, nz do
        local zr = zones[i]
        if type(zr) == 'table' and zr.id then
            local zs = R.zs[zr.id]
            if zs then
                if zs.dirty then Recompute(R, zs) end
                zr.reclaimMass = math.max(0, zs.mass)
                zr.reclaimBig = zs.big
            else
                zr.reclaimMass = 0
                zr.reclaimBig = 0
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- our engineers on reclaim

-- is the engineer still on the reclaim it was given (its board job unchanged, not running)?
local function Valid(st, eng, E)
    if eng.EcoRunUntil and st.tick < eng.EcoRunUntil then return false end
    local J = eng.EcoJob
    if J and J.key then return J.key == E.job end
    return not eng:IsIdleState()
end

-- its claims given back
local function Release(R, eng, E)
    local myId = EngId(eng)
    local list = E.list or {}
    for i = 1, table.getn(list) do
        local id = list[i].id
        local c = R.claim[id]
        if c and c.eng == myId then R.claim[id] = nil end
    end
end

local function Recount(st, A, R)
    local cellEng, working = {}, 0
    local engs = st.engineers or {}
    for i = 1, table.getn(engs) do
        local eng = engs[i]
        if not A.Gone(eng) then
            local E = eng.EcoReclaim
            if E then
                if Valid(st, eng, E) then
                    cellEng[E.cell] = (cellEng[E.cell] or 0) + 1
                    working = working + 1
                    -- (reclaim15: when its first item began to go, for the minute line)
                    if R.r15 and not E.arrived and E.list and E.list[1] then
                        local it = E.list[1]
                        local p = it.p
                        if not p or p:BeenDestroyed() or PropMass(p) + PropEnergy(p, PropMass(p)) * kEnergyWeight < (it.v0 or 0) * kWholeShare then
                            E.arrived = st.tick
                            R.arrN = (R.arrN or 0) + 1
                            R.arrT = (R.arrT or 0) + (st.tick - (E.tick or st.tick))
                        end
                    end
                else
                    Release(R, eng, E)
                    eng.EcoReclaim = nil
                end
            end
        end
    end
    R.cellEng, R.working = cellEng, working
end

-- the claims and marks that ran out dropped (the order of the copies decides nothing)
local function Cleanup(st, R)
    local t = st.tick
    R.cleanTick = t
    local claim = {}
    for id, c in pairs(R.claim) do
        if c.untilTick > t then claim[id] = c end
    end
    R.claim = claim
    local bad, nbad = {}, 0
    for id, u in pairs(R.bad) do
        if u > t then
            bad[id] = u
            nbad = nbad + 1
        end
    end
    R.bad, R.badCount = bad, nbad
    local cellBad = {}
    for idx, u in pairs(R.cellBad) do
        if u > t then cellBad[idx] = u end
    end
    R.cellBad = cellBad
    local failUntil = {}
    for key, u in pairs(R.failUntil) do
        if u > t then failUntil[key] = u end
    end
    R.failUntil = failUntil
    R.fail = {}
end

local function Status(st, A, R)
    local home, homeBig = 0, 0
    local zones = st.eco.zones
    if type(zones) == 'table' then
        for i = 1, table.getn(zones) do
            local zr = zones[i]
            if type(zr) == 'table' and zr.home then home, homeBig = zr.reclaimMass or 0, zr.reclaimBig or 0 end
        end
    end
    local nb = table.getn(R.order)
    local scan = R.built and 'map counted' or string.format('counting the map %d%%', nb > 0 and math.floor(100 * (R.scanAt - 1) / nb) or 100)
    Say(st, A, string.format('%s; %.0f mass known in %d cells, home zone %.0f (biggest item %.0f); %d engineers reclaiming; stop %s; %d items unreachable; mass stored %.0f%%',
        scan, math.max(0, R.total), R.count, home, homeBig, R.working or 0, R.stop and 'yes' or 'no', R.badCount or 0,
        (st.massRatio or 0) * 100))
    if R.r15 then
        local ours = 0
        if type(zones) == 'table' then
            for i = 1, table.getn(zones) do
                local zs = zones[i] and zones[i].id and R.zs[zones[i].id]
                if zs then ours = ours + math.max(0, zs.oMass or 0) end
            end
        end
        Say(st, A, string.format('reclaim15: rate %.1f a second, ahead %.0f, known on our side %.0f; the ring: wrecks made %.0f, taken by us %.0f, gone otherwise %.0f, standing %d; this minute %d orders, way to the first item %.0f, %d hops, %d replaced before reaching it, %d reached after %.0f s; places refused in their artillery or missile reach %d',
            st.reclaimRate or 0, st.reclaimAhead or 0, ours, R.ringMade, R.ringTaken, R.ringGone, table.getn(R.ringIds),
            R.issues or 0, (R.issues or 0) > 0 and R.issueWay / R.issues or 0, R.hops or 0, R.yoyo or 0, R.arrN or 0,
            (R.arrN or 0) > 0 and R.arrT / R.arrN / 10 or 0, R.inReach or 0))
        R.issues, R.issueWay, R.hops, R.yoyo, R.arrN, R.arrT, R.inReach = 0, 0, 0, 0, 0, 0, 0
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- choosing cells and items

-- what a cell holds for a kind of job (0: not worth it)
local function Value(rec, mode)
    if mode == 'energy' then
        if rec.energy >= kTreeCellMinE then return rec.energy end
        return 0
    elseif mode == 'rush' then
        return rec.large
    elseif mode == 'big' then
        return rec.huge
    elseif mode == 'r12' or mode == 'ring' then
        -- (round 12, P2: the items worth the walk)
        return rec.mid or 0
    end
    if rec.mass >= kCellMinMass then return rec.mass end
    return 0
end

-- the floor of an item for a kind of job
local function ItemOk(it, mode)
    if mode == 'energy' then return it.e >= kMinEnergyItem end
    if mode == 'rush' then return it.m >= kLarge end
    if mode == 'big' or mode == 'big26' then return it.m >= kHuge end
    if mode == 'r12' or mode == 'ring' then return it.m >= kR12MinItem end
    return it.m >= kMinItem
end

local function Usable(st, R, it, mode, myId)
    if not ItemOk(it, mode) then return false end
    local b = R.bad[it.id]
    if b and b > st.tick then return false end
    local c = R.claim[it.id]
    if c and c.untilTick > st.tick and c.eng ~= myId and it.m < kShareMass then return false end
    return true
end

-- the best few cells of the given zones' lists for an engineer at (ex, ez): { idx, ... } best first
local function PickCells(st, R, ex, ez, lists, mode, range)
    local best = {}   -- { { idx =, s = }, ... } ascending, kCandidates at most
    -- [r17-perf] (round 17 fix 6: the memory's tables, the tick and the mode read once a call, not once a cell, and Value
    -- written out here; the same numbers in the same order)
    local cellsOf, bad, engOn, tick = R.cells, R.cellBad, R.cellEng, st.tick
    local vm = (mode == 'energy' and 1) or (mode == 'rush' and 2) or (mode == 'big' and 3) or ((mode == 'r12' or mode == 'ring') and 4) or 5
    local r15 = mode == 'r12' and R.r15
    local r12 = mode == 'r12'
    local cap = r12 and st.L.r62Rich and st.L.r62_take or kTakeCap
    for l = 1, table.getn(lists) do
        local cells = lists[l]
        for i = 1, table.getn(cells) do
            local idx = cells[i]
            local rec = cellsOf[idx]
            if rec and not ((bad[idx] or 0) > tick) then
                local v
                if vm == 4 then v = rec.mid or 0
                elseif vm == 1 then if rec.energy >= kTreeCellMinE then v = rec.energy else v = 0 end
                elseif vm == 2 then v = rec.large
                elseif vm == 3 then v = rec.huge
                elseif rec.mass >= kCellMinMass then v = rec.mass
                else v = 0 end
                if v > 0 then
                    local d = VDist2(ex, ez, rec.x, rec.z)
                    if not range or d <= range then
                        local k = engOn[idx] or 0
                        if r15 then
                            -- (reclaim15: the seconds of engineer time a mass: the walk and the work at the measured
                            -- rates (wrecks or trees), the cell's take per engineer on it capped)
                            local take = math.min(cap, v / (1 + k))
                            local rate = kTreeRate
                            if (rec.wreck or 0) >= 0.5 * v then rate = kWreckRate end
                            d = ((d + kCrowdDist * k) / kEngSpeed + take / rate) / math.max(1, take)
                        elseif r12 then
                            -- (round 12, P2: by value, the cell's mass per engineer on it over the way there)
                            d = (d + kR12DistPad + kCrowdDist * k) / math.max(1, v / (1 + k))
                        else
                            if mode ~= 'energy' and rec.big >= kLarge then d = d * kLargeNear end
                            if k > 0 and v < kThinPerEng * (k + 1) then d = d * (1 + k) + kCrowdDist * k end
                        end
                        local nb = table.getn(best)
                        if nb < kCandidates or d < best[nb].s or (d == best[nb].s and idx < best[nb].idx) then
                            local pos = nb + 1
                            while pos > 1 and (d < best[pos - 1].s or (d == best[pos - 1].s and idx < best[pos - 1].idx)) do
                                pos = pos - 1
                            end
                            table.insert(best, pos, { idx = idx, s = d })
                            if table.getn(best) > kCandidates then table.remove(best) end
                        end
                    end
                end
            end
        end
    end
    local out = {}
    for i = 1, table.getn(best) do out[i] = best[i].idx end
    return out
end

-- (reclaim15) our land army's mass and the seen enemy fighting units' mass within kCoverR of (x, z)
local function Cover(st, x, z)
    local c = categories
    local pos = Vector(x, GetSurfaceHeight(x, z), z)
    local ours, theirs = 0, 0
    for _, u in (st.brain:GetUnitsAroundPoint(c.MOBILE * c.LAND - c.ENGINEER, pos, kCoverR, 'Ally') or {}) do
        if not u.Dead and u:GetArmy() == st.index then
            local bp = u:GetBlueprint()
            ours = ours + ((bp and bp.Economy and bp.Economy.BuildCostMass) or 0)
        end
    end
    local fight = (st.cats and st.cats.enemyFighting) or (c.MOBILE * c.LAND - c.ENGINEER)
    for _, u in (st.brain:GetUnitsAroundPoint(fight, pos, kCoverR, 'Enemy') or {}) do
        if not u.Dead then
            local bp = u:GetBlueprint()
            theirs = theirs + ((bp and bp.Economy and bp.Economy.BuildCostMass) or 0)
        end
    end
    return ours, theirs
end

-- (reclaim15) under our army's cover: none of the enemy right at the cell, our land army there at least `least` mass
-- and kCoverRatio x the enemy's seen there
local function Covered(st, A, rec, least)
    if (A.EnemyNear(st, rec.x, rec.z, kCoverEnemyR) or 0) > 0 then return false end
    local ours, theirs = Cover(st, rec.x, rec.z)
    return ours >= least and ours >= kCoverRatio * theirs
end

-- may our engineers work this cell now? (our side or a zone without enemy fighting units; nobody there)
local function CellSafe(st, A, R, idx)
    local rec = R.cells[idx]
    if not rec then return false end
    if InReach(st, rec.x, rec.z) then return false end
    if not R.side[idx] then
        local zr = R.byId[R.zoneOf[idx] or 0]
        if not zr or zr.ownership == 'theirs' then return false end
        if zr.enemyCombat then
            -- (reclaim15: a contested zone's cell only while our army holds it)
            return R.r15 and Covered(st, A, rec, kContestMin) or false
        end
    end
    local barred = A.Danger(st, rec.x, rec.z, kDangerR) > DangerMax(st) or (A.EnemyNear(st, rec.x, rec.z, kEnemyR) or 0) > 0
    if not barred then return true end
    -- (reclaim15: on our side under our army's cover)
    if R.r15 and R.side[idx] then return Covered(st, A, rec, 1) end
    return false
end

-- the props of the cells cx0..cx1 x cz0..cz1 read (and those cells' counts made afresh): their items
local function Window(R, cx0, cz0, cx1, cz1)
    cx0, cz0 = math.max(0, cx0), math.max(0, cz0)
    cx1, cz1 = math.min(R.ncx - 1, cx1), math.min(R.ncz - 1, cz1)
    local items = {}
    if cx1 < cx0 or cz1 < cz0 then return items end
    local x0, z0, x1, z1 = cx0 * kCell, cz0 * kCell, (cx1 + 1) * kCell, (cz1 + 1) * kCell
    local recs, ncx = {}, R.ncx
    local found = GetReclaimablesInRect(x0, z0, x1, z1)
    if found then
        for i = 1, table.getn(found) do
            local p = found[i]
            local m, e, px, pz = ReadProp(p)
            if m and px >= x0 and px < x1 and pz >= z0 and pz < z1 and Known(R, p, px, pz) then
                local idx = Put(recs, ncx, m, e, px, pz, p)
                local id = PropId(p)
                table.insert(items, { p = p, m = m, e = e, x = px, z = pz, idx = idx, id = id, sid = tostring(id) })
            end
        end
    end
    for cz = cz0, cz1 do
        for cx = cx0, cx1 do
            local idx = cz * ncx + cx
            SetCell(R, idx, recs[idx])
        end
    end
    return items
end

-- from the first item, the next nearest usable one within kChainStep (step, when given) of the last, up to limit
local function Chain(items, first, limit, step)
    -- (round 12, P2: a step given is the value mode's: the next item by its mass over the way to it, not the nearest)
    local byValue = step ~= nil
    step = step or kChainStep
    local queue = { first }
    first.used = true
    local lx, lz = first.x, first.z
    while table.getn(queue) < limit do
        local nxt, nd
        for i = 1, table.getn(items) do
            local it = items[i]
            if it.ok and not it.used then
                local d = VDist2(lx, lz, it.x, it.z)
                if byValue then
                    local s = -it.m / (d + kR12ChainPad)
                    if d <= step and (not nd or s < nd or (s == nd and it.sid < nxt.sid)) then nxt, nd = it, s end
                elseif d <= step and (not nd or d < nd or (d == nd and it.sid < nxt.sid)) then
                    nxt, nd = it, d
                end
            end
        end
        if not nxt then break end
        nxt.used = true
        table.insert(queue, nxt)
        lx, lz = nxt.x, nxt.z
    end
    return queue
end

-- the engineer's orders: these items in turn
local function Issue(st, A, R, eng, queue, mode, jobKey, idx, chain)
    local old = eng.EcoReclaim
    if old then Release(R, eng, old) end
    local myId = EngId(eng)
    IssueClearCommands({ eng })
    if st.L.r66Way and queue[1] then Way66(st, eng, queue[1].x, queue[1].z) end   -- (round 66)
    local list = {}
    for i = 1, table.getn(queue) do
        local it = queue[i]
        IssueReclaim({ eng }, it.p)
        R.claim[it.id] = { eng = myId, untilTick = st.tick + kClaimTicks }
        table.insert(list, { p = it.p, id = it.id, v0 = it.m + it.e * kEnergyWeight, x = it.x, z = it.z })
    end
    local ex, ez = A.PosOf(eng)
    -- (reclaim15: the orders given and their way to the first item, and those given before the last one's first item
    -- was reached, for the minute line)
    if R.r15 and queue[1] then
        R.issues = (R.issues or 0) + 1
        R.issueWay = (R.issueWay or 0) + VDist2(ex, ez, queue[1].x, queue[1].z)
        if old and not old.arrived then R.yoyo = (R.yoyo or 0) + 1 end
    end
    eng.EcoReclaim = { job = jobKey, cell = idx, mode = mode, chain = (chain or 0) + table.getn(queue), list = list,
        tick = st.tick, lx = ex, lz = ez, moveTick = st.tick }
    R.cellEng[idx] = (R.cellEng[idx] or 0) + 1
end

-- the engineer set to work the cell idx: its nearest usable item there first, then the next ones round it
local function WorkFrom(st, A, R, eng, idx, mode, jobKey)
    local cx, cz = math.mod(idx, R.ncx), math.floor(idx / R.ncx)
    local big = (mode == 'r12' or mode == 'big26')
    local w = 1
    if big then w = kR12Window end
    local items = Window(R, cx - w, cz - w, cx + w, cz + w)
    local ex, ez = A.PosOf(eng)
    local myId = EngId(eng)
    local first, firstD
    for i = 1, table.getn(items) do
        local it = items[i]
        it.ok = Usable(st, R, it, mode, myId)
        if it.ok and it.idx == idx then
            local d = VDist2(ex, ez, it.x, it.z)
            if big then
                -- (round 12, P2: the cell's biggest item first, ties the nearest)
                if not first or it.m > first.m or (it.m == first.m and (d < firstD or (d == firstD and it.sid < first.sid))) then
                    first, firstD = it, d
                end
            elseif not firstD or d < firstD or (d == firstD and it.sid < first.sid) then
                first, firstD = it, d
            end
        end
    end
    if not first then
        R.cellBad[idx] = st.tick + kFailHold
        return false
    end
    local n = math.min(kQueue, kChainMax)
    if big then n = math.min(kR12Queue, kR12ChainMax) end
    local step = nil
    if big then step = kR12ChainStep end
    Issue(st, A, R, eng, Chain(items, first, n, step), mode, jobKey, idx, 0)
    return true
end

-- the items the idle engineer was given and left whole: out of its reach (stuck: only the first such)
local function MarkLeft(st, R, eng, E, stuck)
    local ex, ez = 0, 0
    local pos = eng:GetPosition()
    if pos then ex, ez = pos[1], pos[3] end
    local list = E.list or {}
    for i = 1, table.getn(list) do
        local it = list[i]
        local p = it.p
        if p and it.v0 and it.v0 > 0 and not p:BeenDestroyed() then
            local m = PropMass(p)
            local v = m + PropEnergy(p, m) * kEnergyWeight
            if v >= it.v0 * kWholeShare then
                local f = (R.fail[it.id] or 0) + 1
                R.fail[it.id] = f
                if stuck or f >= kBadFails or VDist2(ex, ez, it.x, it.z) <= kBadNear then
                    if not R.bad[it.id] or R.bad[it.id] <= st.tick then R.badCount = (R.badCount or 0) + 1 end
                    R.bad[it.id] = st.tick + kBadTicks
                end
                if stuck then break end
            end
        end
    end
    E.list = {}
end

-- may an engineer go on to its next item?
local function ChainAllowed(st, mode)
    if mode == 'energy' then return (st.energyRatio or 1) < kTreeStopRatio end
    -- (round 12, P2: no stop at high mass storage)
    if R12(st) then return true end
    return (st.massRatio or 1) < kChainRatio
end

-- a big wreck's reclaim ordered again (an engineer that went idle with it not yet gone)
local function ContinueWreck(st, A, R, eng, E)
    local p = E.wreck
    if not p or p:BeenDestroyed() or PropMass(p) < 1 then return false end
    local id = PropId(p)
    if (R.bad[id] or 0) > st.tick then return false end
    E.reissue = (E.reissue or 0) + 1
    if E.reissue > kWreckReissue then return false end
    IssueClearCommands({ eng })
    IssueReclaim({ eng }, p)
    local m = PropMass(p)
    local x, _, z = p:GetPositionXYZ()
    E.list = { { p = p, id = id, v0 = m + PropEnergy(p, m) * kEnergyWeight, x = x, z = z } }
    E.tick, E.moveTick = st.tick, st.tick
    return true
end

-- [r26] r26Big (2026-12-30): a crew for the map's fields of wrecks (items of kHuge and more), sent early. By value the nearest
-- things always won: on SCMP_009 the reclaimers picked up trees and stones of 2 to 8 mass at home (360 by 6:00) while the
-- 13,000 mass of wrecks in the middle, two minutes' walk away, went to the enemy. Here a field is worth the mass an engineer can
-- take there over the way and the work.
local kBig = { at = 1200, from = 6, share = 0.34, max = 5, per = 700, way = 330, take = 900, rate = 2, side = 1.2, inMax = 30, secs = 90 }
function N26Big(st, k)
    local v = st.L['r26_big' .. k]
    if v == nil then v = kBig[k] end
    return v
end

-- the cells with such items (every 10 s): { idx, x, z, m = the mass in them there and in the cells round it }, and all their mass
local function BigCells(st, R)
    local B = R.big26
    if B and st.tick - B.tick < 100 then return B end
    B = { tick = st.tick, list = {}, mass = 0 }
    R.big26 = B
    local zones = st.eco.zones or {}
    local side, way = N26Big(st, 'side'), N26Big(st, 'way')
    for i = 1, table.getn(zones) do
        local zn = zones[i]
        local zs = zn and zn.id and R.zs[zn.id]
        if zs and (zs.huge or 0) > 0 and zn.ownership ~= 'theirs' and (zn.pathable ~= false or (st.eco.r12wet and zn.wetPath)) then
            for j = 1, table.getn(zs.cells) do
                local idx = zs.cells[j]
                local rec = R.cells[idx]
                if rec and rec.huge > 0 and not ((R.cellBad[idx] or 0) > st.tick) then
                    local home = VDist2(rec.x, rec.z, st.x or rec.x, st.z or rec.z)
                    local ok = home <= way
                    for _, e in (st.enemies or {}) do
                        if VDist2(rec.x, rec.z, e.x, e.z) * side < home then ok = false end
                    end
                    if ok then
                        local m = 0
                        for dz = -kR12Window, kR12Window do
                            for dx = -kR12Window, kR12Window do
                                local r = R.cells[idx + dz * R.ncx + dx]
                                if r then m = m + r.huge end
                            end
                        end
                        B.mass = B.mass + rec.huge
                        table.insert(B.list, { idx = idx, x = rec.x, z = rec.z, m = m })
                    end
                end
            end
        end
    end
    return B
end

-- how many engineers the wrecks are worth now (n: all we have)
function R26BigWant(st, n)
    local R = st.eco and st.eco.reclaim
    if not (st.L.r26Big and On(st) and R12(st)) or not R or not R.built or st.tick < N26Big(st, 'at') or n < N26Big(st, 'from') then return 0 end
    local B = BigCells(st, R)
    return math.min(N26Big(st, 'max'), math.floor(n * N26Big(st, 'share')), math.floor(B.mass / N26Big(st, 'per') + 0.5))
end

-- the mass a second they will bring (the energy to spend it has to stand when it comes: with 5 engineers 2,100 mass by 5:00 on
-- SCMP_009, 1,250 of it lost to a full store beside an empty energy store)
function R26BigIn(st)
    local R = st.eco and st.eco.reclaim
    local b = st.eco and st.eco.board
    local on = b and b.r12 and math.max(b.r12.bigOn or 0, b.r12.bigWant or 0) or 0
    if not st.L.r26Big or on < 1 or not R or not R.big26 then return 0 end
    return math.min(N26Big(st, 'inMax'), R.big26.mass / N26Big(st, 'secs'))
end

-- the engineer sent to the field that brings it the most mass a second (true: it has orders)
function R26Big(st, A, eng, key)
    local R = st.eco and st.eco.reclaim
    if not R or not R.cells or A.Gone(eng) then return false end
    local B = BigCells(st, R)
    local ex, ez = A.PosOf(eng)
    local take, least = N26Big(st, 'take'), N26Big(st, 'rate')
    local tried = {}
    for try = 1, 3 do
        local best, bestV
        for i = 1, table.getn(B.list) do
            local c = B.list[i]
            if not tried[c.idx] and not ((R.cellBad[c.idx] or 0) > st.tick) and R.cells[c.idx] and R.cells[c.idx].huge > 0 then
                local k = 0
                for dz = -kR12Window, kR12Window do
                    for dx = -kR12Window, kR12Window do k = k + (R.cellEng[c.idx + dz * R.ncx + dx] or 0) end
                end
                local t = math.min(take, c.m / (1 + k))
                local v = t / (VDist2(ex, ez, c.x, c.z) / kEngSpeed + t / kWreckRate + 1)
                if v >= least and (not bestV or v > bestV or (v == bestV and c.idx < best.idx)) then best, bestV = c, v end
            end
        end
        if not best then return false end
        tried[best.idx] = true
        if CellSafe(st, A, R, best.idx) then
            if WorkFrom(st, A, R, eng, best.idx, 'big26', key) then
                eng.EcoReclaim.chain = 0
                R.big26N = (R.big26N or 0) + 1
                return true
            end
        else
            R.cellBad[best.idx] = st.tick + kFailHold
        end
    end
    return false
end

-- (reclaim15) an idle reclaimer with nothing more in reach: the best cell within kHopR of it (the zones round it), its
-- items in the value mode under the same job (true: it has orders again)
local function Hop(st, A, R, eng, E, ex, ez)
    local zones = st.eco.zones
    if type(zones) ~= 'table' then return false end
    local lists = {}
    for i = 1, table.getn(zones) do
        local zn = zones[i]
        local zs = zn and zn.id and R.zs[zn.id]
        if zs and zn.ownership ~= 'theirs' and (zs.mass or 0) > 0 and VDist2(ex, ez, zn.x, zn.z) <= kHopR + (zn.radius or 0) + kR12ZonePad then
            table.insert(lists, zs.cells)
        end
    end
    if not lists[1] then return false end
    local cand = PickCells(st, R, ex, ez, lists, 'r12', kHopR)
    for i = 1, table.getn(cand) do
        local idx = cand[i]
        if CellSafe(st, A, R, idx) then
            local chain = E.chain or 0
            if WorkFrom(st, A, R, eng, idx, 'r12', E.job) then
                eng.EcoReclaim.chain = chain + (eng.EcoReclaim.chain or 0)
                R.hops = (R.hops or 0) + 1
                return true
            end
        else
            R.cellBad[idx] = st.tick + kFailHold
        end
    end
    return false
end

-- the next items in reach of an idle engineer on a reclaim job (true: it has orders again)
local function DoContinue(st, A, eng)
    if not On(st) or A.Gone(eng) then return false end
    local R = st.eco and st.eco.reclaim
    local E = eng.EcoReclaim
    if not R or not R.cells or not E or Stopped(st, R) then return false end
    if E.mode == 'wreck' then return ContinueWreck(st, A, R, eng, E) end
    -- (round 12, P2: the value mode's longer chain, reach and queue; reclaim15: the ring's wrecks go on the same way)
    local big = (E.mode == 'r12' or E.mode == 'ring' or E.mode == 'big26')
    local chainMax, reach, queueN = kChainMax, kContinueR, kQueue
    if big then chainMax, reach, queueN = kR12ChainMax, kR12ContinueR, kR12Queue end
    if (E.chain or 0) >= chainMax or not ChainAllowed(st, E.mode) then return false end
    local ex, ez = A.PosOf(eng)
    local cx, cz = math.floor(ex / kCell), math.floor(ez / kCell)
    local w = 1
    if big then w = math.ceil(reach / kCell) end
    local items = Window(R, cx - w, cz - w, cx + w, cz + w)
    local myId = EngId(eng)
    local first, firstD
    for i = 1, table.getn(items) do
        local it = items[i]
        it.ok = Usable(st, R, it, E.mode, myId)
        if it.ok then
            local d = VDist2(ex, ez, it.x, it.z)
            if d <= reach and (not firstD or d < firstD or (d == firstD and it.sid < first.sid)) then first, firstD = it, d end
        end
    end
    if not first or not CellSafe(st, A, R, first.idx) then
        -- (reclaim15: nothing more in reach: the best cell within kHopR, rather than back to the board and a walk home)
        -- [r26] (r26Big: the next field of wrecks worth the way, else what any reclaimer finds)
        if E.mode == 'big26' and R26Big(st, A, eng, E.job) then return true end
        if R.r15 and big then return Hop(st, A, R, eng, E, ex, ez) end
        return false
    end
    local step = nil
    if big then step = kR12ChainStep end
    local queue = Chain(items, first, math.min(queueN, chainMax - (E.chain or 0)), step)
    Issue(st, A, R, eng, queue, E.mode, E.job, first.idx, E.chain or 0)
    return true
end

-- the job's Done: false while the engineer reclaims (and, idle, while it finds its next item in reach)
local function JobDone(st, A, eng)
    if A.Gone(eng) or not On(st) then return true end
    local R = st.eco and st.eco.reclaim
    local E = eng.EcoReclaim
    if not R or not E or Stopped(st, R) then return true end
    if eng.EcoRunUntil and st.tick < eng.EcoRunUntil then return true end
    if st.tick - (E.tick or 0) < kGraceTicks then return false end
    local ex, ez = A.PosOf(eng)
    if not eng:IsIdleState() then
        if eng:IsUnitState('Reclaiming') or VDist2(ex, ez, E.lx or ex, E.lz or ez) > 1.5 then
            E.lx, E.lz, E.moveTick = ex, ez, st.tick
        elseif st.tick - (E.moveTick or st.tick) > kStuckTicks then
            MarkLeft(st, R, eng, E, true)
            return true
        end
        return false
    end
    MarkLeft(st, R, eng, E, false)
    if DoContinue(st, A, eng) then return false end
    return true
end

-- ---------------------------------------------------------------------------------------------------------------
-- the jobs

local function StartWreck(st, A, R, eng, job)
    local rec = R.cells[job.cell]
    local p = rec and rec.bigP
    if not p or rec.big < kWreckMass or p:BeenDestroyed() then
        local cx, cz = math.mod(job.cell, R.ncx), math.floor(job.cell / R.ncx)
        Window(R, cx, cz, cx, cz)
        return false
    end
    local id = PropId(p)
    if (R.bad[id] or 0) > st.tick then return false end
    local m = PropMass(p)
    local x, _, z = p:GetPositionXYZ()
    if InReach(st, x, z) then return false end
    local it = { p = p, m = m, e = PropEnergy(p, m), x = x, z = z, id = id, sid = tostring(id) }
    Issue(st, A, R, eng, { it }, 'wreck', job.key, job.cell, 0)
    eng.EcoReclaim.wreck = p
    return true
end

-- (reclaim15) an engineer on the ring's job: the ring's wreck in the job's zone worth most a second to it (its mass over
-- the walk and the work), not taken by another, no enemy fighting unit near it; then the items round it
local function StartRing(st, A, R, eng, job)
    local ex, ez = A.PosOf(eng)
    local myId = EngId(eng)
    local best, bs
    for i = 1, table.getn(R.ringIds) do
        local w = R.ring[R.ringIds[i]]
        if w and w.zone == job.zone.id and not w.p:BeenDestroyed() and not ((R.bad[w.id] or 0) > st.tick) then
            local c = R.claim[w.id]
            if not (c and c.untilTick > st.tick and c.eng ~= myId) then
                local m = PropMass(w.p)
                if m >= kRingMin and (A.EnemyNear(st, w.x, w.z, kRingEnemyR) or 0) <= 0 and not InReach(st, w.x, w.z) then
                    local s = (VDist2(ex, ez, w.x, w.z) / kEngSpeed + m / kWreckRate) / m
                    if not bs or s < bs then best, bs = w, s end
                end
            end
        end
    end
    if not best then
        R.failUntil[job.key] = st.tick + kFailHold
        return false
    end
    local cx, cz = math.floor(best.x / kCell), math.floor(best.z / kCell)
    local items = Window(R, cx - kR12Window, cz - kR12Window, cx + kR12Window, cz + kR12Window)
    local first
    for i = 1, table.getn(items) do
        local it = items[i]
        it.ok = Usable(st, R, it, 'ring', myId)
        if it.id == best.id then first = it end
    end
    if not first then
        local m = PropMass(best.p)
        first = { p = best.p, m = m, e = PropEnergy(best.p, m), x = best.x, z = best.z, idx = cz * R.ncx + cx, id = best.id, sid = tostring(best.id) }
    end
    Issue(st, A, R, eng, Chain(items, first, kRingQueue, kR12ChainStep), 'ring', job.key, first.idx, 0)
    return true
end

local function StartJob(st, A, eng, job)
    if not On(st) or A.Gone(eng) then return false end
    if eng:GetFractionComplete() < 1 then return false end
    local R = st.eco and st.eco.reclaim
    if not R or not R.cells or Stopped(st, R) then return false end
    if job.mode == 'wreck' then return StartWreck(st, A, R, eng, job) end
    if job.mode == 'ring' then return StartRing(st, A, R, eng, job) end
    local zs = R.zs[job.zone.id]
    if not zs then return false end
    local ex, ez = A.PosOf(eng)
    local cand = PickCells(st, R, ex, ez, { zs.cells }, job.mode, nil)
    for i = 1, table.getn(cand) do
        local idx = cand[i]
        if CellSafe(st, A, R, idx) then
            if WorkFrom(st, A, R, eng, idx, job.mode, job.key) then return true end
        else
            R.cellBad[idx] = st.tick + kFailHold
        end
    end
    R.failUntil[job.key] = st.tick + kFailHold
    return false
end

local function MakeJob(zone, key, priority, count, x, z, mode)
    local job = { key = key, priority = priority, zone = zone, bp = count * kT1BP, minTech = 1, x = x, z = z,
        maxEngineers = count, mode = mode }
    job.Start = function(st, A, eng) return StartJob(st, A, eng, job) end
    job.Done = function(st, A, eng) return JobDone(st, A, eng) end
    return job
end

-- the rush (mass storage under 15%): engineers on the items of 50+ and on the rest, by the larger items' mass
local function RushCounts(large)
    if large >= 10000 then return 3, 8 end
    if large >= 3000 then return 2, 5 end
    if large >= 2000 then return 1, 3 end
    return 1, 2
end

-- the engineers a zone's reclaim of this mass is worth while mass is short
local function MassEngineers(st, mass)
    local ratio = st.massRatio or 1
    local count = 0
    local low = ratio < kLowRatio or ((st.massAsk or 0) > (st.massIn or 0) and ratio < kLowNetRatio)
    if low then count = math.min(kLowMax, math.floor(mass / kLowPerEng)) end
    if ratio < kMidRatio then
        local cap = kMidMax
        if mass >= kHugeField then cap = kMidMaxHuge end
        count = math.max(count, math.min(cap, math.floor(mass / kMidPerEng)))
    elseif ratio < kTwoRatio then
        if mass >= kTwoMin then count = math.max(count, 2) end
    end
    if count < 1 and mass >= kOneMin and (low or ratio < kTwoRatio) then count = 1 end
    return count
end

local function Held(st, R, key)
    return (R.failUntil[key] or 0) > st.tick
end

-- (reclaim15) the ring: the wrecks within kRingR of our start, every kRingEvery; those gone since counted as taken by
-- us (one of ours had it) or gone otherwise
local function RingScan(st, A, R)
    if st.tick - (R.ringTick or -100000) < kRingEvery or not st.x then return end
    R.ringTick = st.tick
    local keep = {}
    for i = 1, table.getn(R.ringIds) do
        local id = R.ringIds[i]
        local w = R.ring[id]
        if w then
            if w.p:BeenDestroyed() or PropMass(w.p) < 1 then
                local c = R.claim[id]
                if c and c.eng then R.ringTaken = R.ringTaken + w.m0 else R.ringGone = R.ringGone + w.m0 end
                R.ring[id] = nil
            else
                table.insert(keep, id)
            end
        end
    end
    R.ringIds = keep
    local hx, hz = st.x, st.z
    local found = {}
    local fast = rawget(_G, 'ReforgedFast')
    if fast and fast.Props then
        local list, count = fast.Props(hx - kRingR, hz - kRingR, hx + kRingR, hz + kRingR, kRingMin)
        for j = 1, (count or 0), 4 do table.insert(found, { p = list[j], m = list[j + 1], x = list[j + 2], z = list[j + 3] }) end
    else
        local list = GetReclaimablesInRect(hx - kRingR, hz - kRingR, hx + kRingR, hz + kRingR) or {}
        for i = 1, table.getn(list) do
            local m, e, px, pz = ReadProp(list[i])
            if m and m >= kRingMin then table.insert(found, { p = list[i], m = m, x = px, z = pz }) end
        end
    end
    local new = {}
    for i = 1, table.getn(found) do
        local f = found[i]
        if f.p and VDist2(f.x, f.z, hx, hz) <= kRingR and IsWreck(f.p) then
            local id = PropId(f.p)
            if not R.ring[id] then table.insert(new, { id = id, sid = tostring(id), f = f }) end
        end
    end
    table.sort(new, function(a, b) return a.sid < b.sid end)
    for i = 1, table.getn(new) do
        local f = new[i].f
        R.ring[new[i].id] = { p = f.p, id = new[i].id, m0 = f.m, x = f.x, z = f.z, t0 = st.tick }
        R.seen[new[i].id] = true
        table.insert(R.ringIds, new[i].id)
        R.ringMade = R.ringMade + f.m
    end
end

-- (reclaim15) our own dead first: the ring's wrecks in this zone not taken, an engineer per kRingPerEng of them up to
-- kRingMaxEng, the job 'reclaim:<zone>:ring' at kPrioRing
local function RingJob(st, A, R, zone, out)
    -- (2026-12-05: not while we have fewer than kRingMinEng engineers: a lone engineer builds)
    if table.getn(st.engineers or {}) < kRingMinEng then return end
    local mass, sx, sz = 0, 0, 0
    for i = 1, table.getn(R.ringIds) do
        local w = R.ring[R.ringIds[i]]
        if w then
            if w.zone == nil then
                local zr = ZoneOfPoint(st, w.x, w.z)
                w.zone = (zr and zr.id) or false
            end
            local c = R.claim[w.id]
            if w.zone == zone.id and not (c and c.untilTick > st.tick) and not w.p:BeenDestroyed() and not InReach(st, w.x, w.z) then
                local m = PropMass(w.p)
                mass, sx, sz = mass + m, sx + w.x * m, sz + w.z * m
            end
        end
    end
    local key = 'reclaim:' .. tostring(zone.id) .. ':ring'
    -- (round 44, r44Ring; off) the job stays listed while an engineer is on it. A wreck given to an engineer is claimed and no longer
    -- counted above, so the job left the list the moment it was taken, and the board let its engineer go two seconds later on the way
    -- there. Measured 2026-12-31 on SCMP_012, 013 and 016 to 8:00 against M28AI: 395 of 650 job changes after 6 s or less, 128 mass
    -- of 719 taken from the wrecks round home
    if st.L.r44Ring then
        local on, ox, oz = 0, 0, 0
        for _, e in (st.engineers or {}) do
            if not A.Gone(e) and e.EcoJob and e.EcoJob.key == key then
                local x, z = A.PosOf(e)
                on, ox, oz = on + 1, ox + x, oz + z
            end
        end
        local more = 0
        if mass >= kRingMin and not Held(st, R, key) then more = math.max(1, math.ceil(mass / kRingPerEng)) end
        if on + more > 0 then
            local x, z = ox / math.max(1, on), oz / math.max(1, on)
            if more > 0 then x, z = sx / mass, sz / mass end
            table.insert(out, MakeJob(zone, key, kPrioRing, math.max(on, math.min(kRingMaxEng, on + more)), x, z, 'ring'))
        end
        return
    end
    if mass >= kRingMin and not Held(st, R, key) then
        local count = math.min(kRingMaxEng, math.max(1, math.ceil(mass / kRingPerEng)))
        table.insert(out, MakeJob(zone, key, kPrioRing, count, sx / mass, sz / mass, 'ring'))
    end
end

-- (round 44, r44Rocks; off) the best field of rocks on our own side: a standing job for the first engineers. The board's floor for
-- reclaim is 0 under a handful of engineers and the extractor chain took them all, 110 to 165 from home, past a field of 70 rocks of 10
-- mass that begins 67 from the start (SCMP_012; 54 of 40 mass on SCMP_013); one engineer there took 40 mass in two seconds, the whole
-- base makes 13 a second. Blocks of 4 x 4 cells by their mass over the way there and the work; the job is 'reclaim:field44:<block>'
R44F = { from = 700, fromBig = 700, firstBig = 3, least = 100, far = 170, every = 50, prio = 11, rate = 12, cap = 500, keep = 30 }
local function Num44(st, k) return st.L['r44_' .. k] or R44F[k] end

local function Fields44(st, A, R)
    local F = R.f44
    if not F then F = { at = -9999, list = {}, said = {} } R.f44 = F end
    if st.tick - F.at < Num44(st, 'every') then return F end
    F.at = st.tick
    local sum = {}
    local order = {}
    for idx, rec in R.cells do
        if (rec.mid or 0) > 0 and R.side[idx] and not ((R.cellBad[idx] or 0) > st.tick) then
            local cx, cz = math.mod(idx, R.ncx), math.floor(idx / R.ncx)
            local k = math.floor(cz / 4) * 1000 + math.floor(cx / 4)
            local q = sum[k]
            if not q then
                q = { k = k, m = 0, x = 0, z = 0, cells = {} }
                sum[k] = q
                table.insert(order, k)
            end
            q.m, q.x, q.z = q.m + rec.mid, q.x + rec.x * rec.mid, q.z + rec.z * rec.mid
            table.insert(q.cells, idx)
        end
    end
    table.sort(order)
    F.list = {}
    for _, k in order do
        local q = sum[k]
        q.x, q.z = q.x / q.m, q.z / q.m
        local d = VDist2(q.x, q.z, st.x, st.z)
        local on = 0
        local key = 'reclaim:field44:' .. k
        for _, e in (st.engineers or {}) do if not A.Gone(e) and e.EcoJob and e.EcoJob.key == key then on = on + 1 end end
        q.key, q.on = key, on
        if on > 0 and q.m >= Num44(st, 'keep') or (q.m >= Num44(st, 'least') and d <= Num44(st, 'far')) then
            table.sort(q.cells)
            local m = math.min(Num44(st, 'cap'), q.m)
            q.s = m / (d / kEngSpeed + m / Num44(st, 'rate')) + (on > 0 and 100 or 0)
            local zr = ZoneOfPoint(st, q.x, q.z)
            q.zone = zr and zr.id
            if q.zone then table.insert(F.list, q) end
        end
    end
    table.sort(F.list, function(a, c) if a.s ~= c.s then return a.s > c.s end return a.k < c.k end)
    return F
end

local function StartField44(st, A, R, eng, job)
    local ex, ez = A.PosOf(eng)
    local cand = PickCells(st, R, ex, ez, { job.cells }, 'r12', nil)
    for i = 1, table.getn(cand) do
        if CellSafe(st, A, R, cand[i]) then
            if WorkFrom(st, A, R, eng, cand[i], 'r12', job.key) then return true end
        else
            R.cellBad[cand[i]] = st.tick + kFailHold
        end
    end
    R.failUntil[job.key] = st.tick + kFailHold
    return false
end

local function FieldJobs44(st, A, R, zone, out)
    -- (round 47: on maps that are not small the first engineers belong to the extractors. T58, SCMP_001 007 009 015, 12 games: +540 mass
    -- of rocks by 4:00, but 8 extractors for 10 and income 36 for 44 at 6:00. There the rocks wait for fromBig and firstBig engineers)
    local big = not (st.r15m and st.r15m.small)
    if st.tick < (big and Num44(st, 'fromBig') or Num44(st, 'from')) then return end
    local n = table.getn(st.engineers or {})
    local hands = (n >= (big and Num44(st, 'firstBig') or 3) and 1 or 0) + (n >= 8 and 1 or 0) + (n >= 14 and 1 or 0) + (n >= 22 and 1 or 0)
    if big and n < Num44(st, 'firstBig') then hands = 0 end
    if hands < 1 then return end
    local F = Fields44(st, A, R)
    for i = 1, table.getn(F.list) do
        local q = F.list[i]
        if hands <= 0 then break end
        local most = math.min(hands, 1 + math.floor(q.m / 400))
        hands = hands - most
        if q.zone == zone.id and not Held(st, R, q.key) then
            local job = MakeJob(zone, q.key, Num44(st, 'prio'), most, q.x, q.z, 'r12')
            job.cells, job.first44 = q.cells, true
            job.Start = function(st, A, eng) return StartField44(st, A, R, eng, job) end
            table.insert(out, job)
            if not F.said[q.k] then
                F.said[q.k] = true
                Say(st, A, string.format('a field of rocks: %.0f mass in %d cells, %.0f from home, %d to work it', q.m, table.getn(q.cells), VDist2(q.x, q.z, st.x, st.z), most))
            end
        end
    end
end

-- (reclaim15) the reclaimed mass a second over the last kRateWindow ticks (st.reclaimRate), and the mass our
-- reclaimers were given and have not taken (st.reclaimAhead)
local function Rates(st, A, R)
    local now = st.brain:GetArmyStat('Economy_Reclaimed_Mass', 0.0).Value or 0
    local h = R.recHist
    table.insert(h, { st.tick, now })
    while h[2] and st.tick - h[2][1] >= kRateWindow do table.remove(h, 1) end
    local span = st.tick - h[1][1]
    st.reclaimRate = span > 0 and (now - h[1][2]) * 10 / span or 0
    local ahead = 0
    local engs = st.engineers or {}
    for i = 1, table.getn(engs) do
        local eng = engs[i]
        local E = not A.Gone(eng) and eng.EcoReclaim
        if E then
            local list = E.list or {}
            for j = 1, table.getn(list) do
                local p = list[j].p
                if p and not p:BeenDestroyed() then ahead = ahead + PropMass(p) end
            end
        end
    end
    st.reclaimAhead = ahead
end

-- ---------------------------------------------------------------------------------------------------------------
-- exported

-- every economy step: the stop flag, a slice of the map counted, the zones' sums, our reclaiming engineers
function Update(st, A)
    if not On(st) then return end
    local R = State(st)
    -- (reclaim15: the ring's wrecks, the rates, the commander as it moves)
    if R.r15 then
        RingScan(st, A, R)
        Rates(st, A, R)
        if st.tick - (R.acuTry or -100) >= kAcuEvery then
            R.acuTry = st.tick
            CommanderReclaim(st, A)
        end
    end
    local ratio = st.massRatio or 0
    if R.stop then
        if ratio < kStopOff then R.stop = false end
    elseif ratio >= kStopOn then
        R.stop = true
    end
    local dt = st.tick - (R.lastTick or (st.tick - 10))
    if dt < 1 then dt = 1 elseif dt > 60 then dt = 60 end
    R.lastTick = st.tick
    local read = FightRefresh(st, R)
    local nb = table.getn(R.order)
    if nb > 0 then
        local quota = math.ceil(nb * dt / (R.built and kCycleTicks or kBuildTicks))
        if quota > kMaxBlocks then quota = kMaxBlocks end
        local done = 0
        while done < quota and (done == 0 or read < kPropBudget) do
            read = read + ScanBlock(R, R.order[R.scanAt])
            done = done + 1
            R.scanAt = R.scanAt + 1
            if R.scanAt > nb then
                R.scanAt = 1
                R.passes = R.passes + 1
                if not R.built then
                    R.built = true
                    Say(st, A, string.format('the map counted by %s: %.0f mass of reclaim in %d cells of %d', Clock(st.tick),
                        math.max(0, R.total), R.count, kCell))
                end
            end
        end
    end
    AssignZones(st, R)
    ZoneSums(st, R)
    Recount(st, A, R)
    if st.tick - (R.cleanTick or 0) >= kCleanTicks then Cleanup(st, R) end
    if not R.logTick or st.tick - R.logTick >= kLogTicks then
        R.logTick = st.tick
        Status(st, A, R)
    end
end

-- the zone's reclaim jobs (the board's, about once a second for each zone not the enemy's)
function Jobs(st, A, zone, out)
    if not On(st) or type(zone) ~= 'table' or not zone.id or type(out) ~= 'table' then return end
    local R = st.eco and st.eco.reclaim
    if not R or not R.cells or Stopped(st, R) then return end
    -- (reclaim15: our own dead first)
    if R.r15 and R.ringIds[1] then RingJob(st, A, R, zone, out) end
    if st.L.r44Rocks and R.built then FieldJobs44(st, A, R, zone, out) end
    local zs = R.zs[zone.id]
    if not zs then return end
    local zid = tostring(zone.id)
    -- (a zone with enemy fighting units in it: only the cells on our side)
    local guarded = zone.enemyCombat and true or false
    local mass = math.max(0, guarded and zs.oMass or zs.mass)
    local large = math.max(0, guarded and zs.oLarge or zs.large)
    local energy = math.max(0, guarded and zs.oEnergy or zs.energy)
    local mx, mz = zone.x, zone.z
    if zs.mass > 1 then mx, mz = zs.sx / zs.mass, zs.sz / zs.mass end
    local ratio = st.massRatio or 1
    -- 20: the rush, mass storage nearly empty and a field of larger items
    if ratio < kRushRatio and large >= kRushMin then
        local nBig, nRest = RushCounts(large)
        local key = 'reclaim:' .. zid .. ':big'
        if zs.big >= kHuge and nBig > 0 and not Held(st, R, key) then
            table.insert(out, MakeJob(zone, key, kPrioRush, nBig, zs.bigX, zs.bigZ, 'big'))
        end
        key = 'reclaim:' .. zid .. ':rush'
        if not Held(st, R, key) then table.insert(out, MakeJob(zone, key, kPrioRush, nRest, mx, mz, 'rush')) end
    end
    -- 70: trees for energy, early, while power is low
    local power = st.eco.power
    local energyLow = (power and power.low) or (st.energyRatio or 1) < kTreeEnergyRatio
    if energyLow and (st.energyIn or 0) < kTreeGross and energy >= kTreeZoneMinE then
        local key = 'reclaim:' .. zid .. ':trees'
        if not Held(st, R, key) then
            local count = math.max(1, math.min(kTreeMaxEng, math.ceil(energy / kTreeEPerEng)))
            local ex, ez = zone.x, zone.z
            if zs.energy > 1 then ex, ez = zs.ex / zs.energy, zs.ez / zs.energy end
            table.insert(out, MakeJob(zone, key, kPrioTrees, count, ex, ez, 'energy'))
        end
    end
    -- 80: mass is short (round 12, P2: in its place the reclaim by value, on any mass storage; the board ranks it)
    if R12(st) then
        -- (the zones' value jobs only with kR12Jobs: the board's own passes give its free engineers the reclaim by
        -- value nearest them (R12Spare); jobs matched by the zone's centre walked them 90% of the time)
        if kR12Jobs then
            local n = math.min(kR12ZoneMax, math.floor(mass / kR12PerEng))
            if n < 1 and mass >= kR12ZoneMin then n = 1 end
            local key = 'reclaim:' .. zid .. ':r12'
            if n > 0 and not Held(st, R, key) then table.insert(out, MakeJob(zone, key, kPrioMass, n, mx, mz, 'r12')) end
            -- (and the same again for the engineers past the floor: the board ranks it after the builds)
            key = 'reclaim:' .. zid .. ':r12x'
            if n > 0 and not Held(st, R, key) then table.insert(out, MakeJob(zone, key, kPrioMass, n, mx, mz, 'r12')) end
        end
    else
        local count = MassEngineers(st, mass)
        if count > 0 then
            local key = 'reclaim:' .. zid .. ':mass'
            if not Held(st, R, key) then table.insert(out, MakeJob(zone, key, kPrioMass, count, mx, mz, 'mass')) end
        end
    end
    -- 120: the big wrecks, an engineer each, once no enemy fighting units are near
    local wrecks = zs.wrecks
    for i = 1, table.getn(wrecks) do
        local idx = wrecks[i]
        local rec = R.cells[idx]
        local p = rec and rec.bigP
        if p and rec.big >= kWreckMass and not p:BeenDestroyed() and (R.side[idx] or not guarded) then
            local id = PropId(p)
            local key = 'reclaim:' .. zid .. ':wreck:' .. tostring(id)
            if not ((R.bad[id] or 0) > st.tick) and not Held(st, R, key)
                and (A.EnemyNear(st, rec.bigX, rec.bigZ, kWreckSafeR) or 0) <= 0
                and A.Danger(st, rec.bigX, rec.bigZ, kWreckSafeR) <= DangerMax(st) then
                local job = MakeJob(zone, key, kPrioWreck, 1, rec.bigX, rec.bigZ, 'wreck')
                job.cell = idx
                table.insert(out, job)
            end
        end
    end
end

-- an idle engineer on a reclaim job given its next items in reach (the board may call it; JobDone does)
function Continue(st, A, eng)
    return DoContinue(st, A, eng)
end

-- the board's idle fall-through: reclaim in the engineer's zone and the zones next to it while mass storage is under
-- 60% (true: it has orders)
function Spare(st, A, eng)
    if not On(st) or A.Gone(eng) then return false end
    local R = st.eco and st.eco.reclaim
    if not R or not R.cells or R.stop or (st.massRatio or 1) >= kSpareRatio then return false end
    if eng.EcoReclaim and not eng:IsIdleState() then return true end
    local ex, ez = A.PosOf(eng)
    local zr = ZoneOfPoint(st, ex, ez)
    if not zr then return false end
    local lists = {}
    if R.zs[zr.id] then table.insert(lists, R.zs[zr.id].cells) end
    local nbrs = zr.neighbours or {}
    for i = 1, table.getn(nbrs) do
        local zs = R.zs[nbrs[i]]
        if zs then table.insert(lists, zs.cells) end
    end
    if not lists[1] then return false end
    local key = (eng.EcoJob and eng.EcoJob.key) or 'spare'
    local cand = PickCells(st, R, ex, ez, lists, 'mass', kSpareRange)
    for i = 1, table.getn(cand) do
        local idx = cand[i]
        if CellSafe(st, A, R, idx) and WorkFrom(st, A, R, eng, idx, 'mass', key) then return true end
    end
    return false
end

-- (round 12, P2, st.L.eco_r12board) the reclaim jobs' Done test for the board's spare reclaimers by value: false while
-- the engineer reclaims (and, idle, while it finds its next items in reach); true when idle with nothing more, or stuck
function R12Done(st, A, eng)
    return JobDone(st, A, eng)
end

-- (round 12, P2, st.L.eco_r12board) the board's reclaim by value for a free engineer: the best cell (mass per engineer
-- on it over the way there) of every zone not theirs within kR12SpareRange of it, on any mass storage;
-- its items in the value mode (or mode 'energy': trees, nearest first), under the job key `key` (true: it has
-- orders). Nothing without the flag.
function R12Spare(st, A, eng, key, mode)
    mode = mode or 'r12'
    if not On(st) or not R12(st) or A.Gone(eng) then return false end
    local R = st.eco and st.eco.reclaim
    if not R or not R.cells then return false end
    local ex, ez = A.PosOf(eng)
    -- (every zone not theirs that reaches within kR12SpareRange of the engineer, in the zones' order)
    local zones = st.eco.zones
    if type(zones) ~= 'table' then return false end
    -- (round 62, r62Rich; off) what brings the most mass for the time of the way and the work, near or far, at once: with the near things
    -- first an engineer took any stone of 3 mass within 90 before a field of wrecks at 100. Seen against M28AI, mass a minute for each
    -- engineer reclaiming: 75, 61, 26 at 8:00, 10:00, 12:00, M28AI's 158, 109, 77, with 24,000 mass known on our side
    local rich = mode == 'r12' and st.L.r62Rich and R.r15
    local far = rich and (st.L.r62_reach or kR12SpareRange) or kR12SpareRange
    local lists = {}
    for i = 1, table.getn(zones) do
        local zn = zones[i]
        local zs = zn and zn.id and R.zs[zn.id]
        if zs and zn.ownership ~= 'theirs' and (zs.mass or 0) > 0
            and VDist2(ex, ez, zn.x, zn.z) <= far + (zn.radius or 0) + kR12ZonePad then
            table.insert(lists, zs.cells)
        end
    end
    if not lists[1] then return false end
    -- (near first: the cells within kR12NearReach, then the whole range; a long walk is most of a reclaimer's time)
    local reaches = { kR12NearReach, kR12SpareRange }
    if rich then reaches = { far } end
    for r = 1, table.getn(reaches) do
        local cand = PickCells(st, R, ex, ez, lists, mode, reaches[r])
        for i = 1, table.getn(cand) do
            local idx = cand[i]
            if CellSafe(st, A, R, idx) then
                if WorkFrom(st, A, R, eng, idx, mode, key) then return true end
            else
                R.cellBad[idx] = st.tick + kFailHold
            end
        end
    end
    if mode == 'r12' and Small25(st) then return R25Small(st, A, R, eng, key, ex, ez) end
    return false
end

-- [r25] r25Hands: may a hand without a board job, an extractor or a better cell clear the small things? (its number haSmall at 0: no)
function Small25(st)
    if not (st.L.r25Hands and st.L.r18Grow and st.eco.grow) then return false end
    local G = import('/moho64ui/reforged/eco/grow.lua')
    local acts, n = rawget(G, 'Acts25'), rawget(G, 'N25')
    if not (acts and acts(st)) then return false end
    return not (n and n(st, 'haSmall') == 0)
end

-- [r25] ... in the zones that are ours only, within kR12NearReach: what the value mode leaves (cells from 2 mass, items
-- from 0.8, any mode without a name of its own), about 490 mass a side on SCMP_013. True, 'small': it has orders
function R25Small(st, A, R, eng, key, ex, ez)
    local zones, lists = st.eco.zones, {}
    for i = 1, table.getn(zones) do
        local zn = zones[i]
        local zs = zn and zn.id and R.zs[zn.id]
        if zs and (zn.home or zn.ownership == 'ours') and (zs.mass or 0) > 0 then table.insert(lists, zs.cells) end
    end
    if not lists[1] then return false end
    local cand = PickCells(st, R, ex, ez, lists, 'small', kR12NearReach)
    for i = 1, table.getn(cand) do
        local idx = cand[i]
        if CellSafe(st, A, R, idx) then
            if WorkFrom(st, A, R, eng, idx, 'small', key) then return true, 'small' end
        else
            R.cellBad[idx] = st.tick + kFailHold
        end
    end
    return false
end

-- the commander, as it moves: the items in its reach reclaimed when it has no order but a move (true: it was given
-- some). want: nil (items of 25+, 10+ under 30% mass storage), 'mass' (mass nearly empty: any wreck or rock of 3+),
-- 'energy' (energy nearly empty: trees)
function CommanderReclaim(st, A, want)
    if not On(st) then return false end
    local acu = st.acu
    if not acu or A.Gone(acu) then return false end
    local R = State(st)
    if R.stop and want ~= 'energy' then return false end
    if R.acuTick and st.tick - R.acuTick < kAcuEvery then return false end
    if acu:IsUnitState('Building') or acu:IsUnitState('Upgrading') or acu:IsUnitState('Reclaiming')
        or acu:IsUnitState('Repairing') or acu:IsUnitState('Guarding') or StateIs(acu, 'Enhancing')
        or StateIs(acu, 'Attacking') or StateIs(acu, 'Capturing') then
        return false
    end
    -- its orders: none, or moves only (given back after the reclaim)
    local moves = {}
    local ok, q = pcall(acu.GetCommandQueue, acu)
    if not ok or type(q) ~= 'table' then return false end
    for i = 1, table.getn(q) do
        local c = q[i]
        local t = c.commandType
        if (t == 2 or t == 4 or t == 35 or t == 36) and not c.targetId and not c.blueprintId and c.x then
            table.insert(moves, { t = t, x = c.x, y = c.y, z = c.z })
        else
            return false
        end
    end
    if table.getn(moves) > kAcuMaxMoves then return false end
    local x, z = A.PosOf(acu)
    if (A.EnemyNear(st, x, z, kAcuEnemyR) or 0) > 0 or InReach(st, x, z) then return false end
    local floor = kAcuMin
    if want == 'mass' then floor = kAcuMassFloor
    elseif (st.massRatio or 1) < kAcuLowRatio then floor = kAcuMinLow end
    local list = {}
    local found = GetReclaimablesInRect(x - kAcuReach, z - kAcuReach, x + kAcuReach, z + kAcuReach)
    if found then
        for i = 1, table.getn(found) do
            local p = found[i]
            local m, e, px, pz = ReadProp(p)
            if m then
                local d = VDist2(x, z, px, pz)
                local fits
                if want == 'energy' then fits = e >= kMinEnergyItem else fits = m >= floor end
                if fits and d <= kAcuReach then
                    local id = PropId(p)
                    local c = R.claim[id]
                    if not ((R.bad[id] or 0) > st.tick) and not (c and c.untilTick > st.tick and c.eng ~= 'acu' and m < kShareMass) then
                        table.insert(list, { p = p, id = id, sid = tostring(id), d = d })
                    end
                end
            end
        end
    end
    if not list[1] then return false end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.sid < b.sid
    end)
    IssueClearCommands({ acu })
    for i = 1, math.min(kAcuItems, table.getn(list)) do
        IssueReclaim({ acu }, list[i].p)
        R.claim[list[i].id] = { eng = 'acu', untilTick = st.tick + kClaimTicks }
    end
    local aggressive = rawget(_G, 'IssueAggressiveMove')
    for i = 1, table.getn(moves) do
        local mv = moves[i]
        local pos = { mv.x, mv.y or GetTerrainHeight(mv.x, mv.z), mv.z }
        if (mv.t == 35 or mv.t == 36) and aggressive then aggressive({ acu }, pos) else IssueMove({ acu }, pos) end
    end
    R.acuTick = st.tick
    return true
end

-- (round 66, r66Way) what lies beside the way. Measured 2026-12-31 against M28AI: four fifths of our engineers' time is walking; a rock is
-- gone in about a second for some ten mass, and they walked past it. So an engineer with a way of `least` and more to go picks up, in the
-- order of its way, what lies within `side` of the straight line to there and holds `mass` at least, `most` of them (the richest), before
-- the order it goes for. Not before `from`, not with the store over `full`; nothing of another engineer's. The orders are put in front: the
-- caller has cleared the old ones and gives its own after this. True when something was ordered
local K66 = { from = 900, least = 18, far = 170, side = 7, mass = 2.5, most = 14, full = 0.95, step = 28 }
function Way66(st, eng, x, z, fx, fz)   -- (fx, fz: the way begins there, the place of the order before it; nil: where the engineer stands)
    local R = st.eco and st.eco.reclaim and State(st)
    if not R then return false end
    local function N(k) local v = st.L['r66_' .. k] if v == nil then return K66[k] end return v end
    if st.tick < N('from') or (st.massRatio or 0) >= N('full') then return false end
    local ex, _, ez = eng:GetPositionXYZ()
    if fx then ex, ez = fx, fz end
    local dx, dz = x - ex, z - ez
    local d = math.sqrt(dx * dx + dz * dz)
    if d < N('least') then return false end
    dx, dz = dx / d, dz / d
    local side, least, myId = N('side'), N('mass'), EngId(eng)
    local to = math.min(d - 3, N('far'))
    local seen, found = {}, {}
    local a = 2
    while a < to do
        local b = math.min(to, a + K66.step)
        local x0, z0, x1, z1 = ex + dx * a, ez + dz * a, ex + dx * b, ez + dz * b
        local list = GetReclaimablesInRect(math.min(x0, x1) - side, math.min(z0, z1) - side, math.max(x0, x1) + side, math.max(z0, z1) + side)
        for i = 1, table.getn(list or {}) do
            local p = list[i]
            local m, _, px, pz = ReadProp(p)
            if m and m >= least then
                local along, off = (px - ex) * dx + (pz - ez) * dz, math.abs((px - ex) * dz - (pz - ez) * dx)
                if along > 2 and along < to and off <= side then
                    local id = PropId(p)
                    local c, bad = R.claim[id], R.bad[id]
                    if not seen[id] and not (bad and bad > st.tick) and not (c and c.untilTick > st.tick and c.eng ~= myId) and Known(R, p, px, pz) then
                        seen[id] = true
                        table.insert(found, { p = p, m = m, t = along, id = id, sid = tostring(id) })
                    end
                end
            end
        end
        a = b
    end
    if not found[1] then return false end
    local most = N('most')
    if table.getn(found) > most then
        table.sort(found, function(q, w) if q.m ~= w.m then return q.m > w.m end return q.sid < w.sid end)
        while table.getn(found) > most do table.remove(found) end
    end
    table.sort(found, function(q, w) if q.t ~= w.t then return q.t < w.t end return q.sid < w.sid end)
    for i = 1, table.getn(found) do
        local it = found[i]
        IssueReclaim({ eng }, it.p)
        R.claim[it.id] = { eng = myId, untilTick = st.tick + kClaimTicks }
    end
    return true
end
