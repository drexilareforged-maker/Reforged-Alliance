-- Reforged AI economy (round 7): extractor expansion. Feature 3 of archive/ai-plans/m28-clean-room-economy.md (and its
-- "far zones" job), built to archive/ai-plans/round-7-build-contract.md. Written for this project from that plain
-- description; nothing of it comes from another AI.
--
-- Jobs for the board (eco/board.lua), all for engineers of any tier:
--   30  'mex:<zone>:<i>'  point i of a zone we hold (or one where an engineer of ours stands free): one engineer on its
--                         own extractor. About half an engineer per unbuilt point (one per point at home), at least
--                         one; part-built extractors of ours that nobody is building are finished first (IssueRepair).
--   40  'nb:<zone>'       from a zone we hold (or where our engineers are): one engineer (two once our best engineer is
--                         tier 3) to each neighbouring zone with empty points, closest first; never into enemy combat,
--                         danger over kZoneDanger, seen enemy bombers or gunships, a zone an engineer ran from in the
--                         last 30 s, or along a route safety.lua's RouteSafe refuses; nor where someone of ours is already
--                         heading. The engineer builds that zone's points in one walk (part-built ones first), then
--                         reclaims the enemy's buildings there when they are worth under kWeakEnemyMass and nothing of
--                         theirs that fights is near. A zone that holds only such cheap unguarded enemy buildings is a
--                         target too (the engineer razes them; the points come free for the next job).
--                         Chaining: the job's place is the neighbour's centre, so an engineer that has just finished in
--                         an outer zone is the nearest to that zone's own neighbours and takes their jobs: it hops on.
--       'nbw:<zone>'      one or two more to a neighbour holding a huge wreck (zone.reclaimBig >= kWreckBig) while our
--                         mass is low: they reclaim its biggest prop.
--   130 'far:<zone>'      from home: one engineer to a pathable zone on our side within kFarRange that wants build power
--                         (zone.bpWanted > 0) or has empty points, nearest first (at most kFarMax new at a time). It
--                         builds the empty points, or walks there and is free on arrival for that zone's own jobs.
-- Contested zones (enemy combat in them, or the other bars above) give no jobs; our engineers walking into one are
-- stopped. The 40 and 130 jobs carry their SOURCE zone as job.zone (unmet ones say "this zone wants engineers", as the
-- description has it), and the target's centre as x, z.
--
-- Plays fair: enemy units only through the brain (GetUnitsAroundPoint / GetNumUnitsAroundPoint 'Enemy') and the zones'
-- threat numbers. Cheap: the plan is made every kUpdateTicks; Jobs only reads it and the zone's own points.
--
-- Exports: Jobs(st, A, zone, out), Update(st, A).
-- Own state: st.eco.expand (claims on points, who is heading where, the plan). On engineers: eng.EcoExpandSince (tick
-- of its last Start here), eng.EcoExpandMove (the zone id it only walks to), eng.EcoExpandStop (tick it was stopped).

-- ---------------------------------------------------------------------------------------------------------------
-- numbers (the description's rounded ones; the tuning may change them)

local kUpdateTicks = 20         -- the bookkeeping and the plan: every 2 s
local kStatusTicks = 600        -- one status line a minute

local kPrioPoint = 30           -- the priorities of the contract's table
local kPrioNeighbour = 40
local kPrioFar = 130

local kT1BP = 5                 -- build power of a tier-1 engineer ...
local kT3BP = 30                -- ... and of a tier-3 one
local kPerPoint = 0.5           -- engineers per unbuilt point of a zone (at least one)
local kHomePerPoint = 1.0       -- at home: one per point
local kZoneDanger = 80          -- zone.danger over this (A.Danger's mass x health: a tank and a half): no jobs, nobody sent
local kRunBlockTicks = 300      -- an engineer ran from a zone: nobody sent there for 30 s
local kAirPad = 30              -- seen enemy bombers or gunships within the zone's radius and this: nobody sent there
local kArmyPad = 20             -- enemy buildings are razed only with nothing of theirs that fights within radius + this
local kWeakEnemyMass = 240      -- the seen enemy buildings of a zone worth less than this, unguarded: razed
local kWreckBig = 6000          -- a neighbour's huge wreck (zone.reclaimBig) ...
local kWreckMassLow = 0.25      -- ... earns one more engineer (two from twice the size) while our mass store is under this
local kWreckMin = 300           -- (that engineer reclaims the zone's biggest prop of this much or more, else walks there)
local kFarRange = 500           -- far zones: within this of our start
local kFarMax = 3               -- far zones: new ones listed at a time
local kSideRatio = 1.0          -- "our side": no enemy start nearer the zone than ours times this
local kNbQueue = 4              -- the most points one neighbour engineer builds in one walk
local kHoldTicks = 300          -- an extractor's place reserved (A.Build)
local kIdleGrace = 15           -- an engineer idle this long after its orders here is done with the job
local kClaimGrace = 30          -- a fresh claim holds this long before the board has marked the engineer's job
local kClaimMaxTicks = 3000     -- no claim outlives 5 minutes
local kBadTicks = 300           -- a point an engineer could not build on is left for 30 s
local kArrive = 20              -- a walk to a zone ends within this of its centre (or inside its region)
local kZonePad = 15             -- (a zone's radius without zones.lua's: its farthest point plus this ...)
local kZoneMinR = 20            -- (... and at least this)
local kPointR = 2               -- an extractor this near a point stands on it (zones.lua's number)
local kPartNear = 3             -- a part-built extractor of ours is matched to the zone's point this near it
local kStopRepeat = 100         -- an engineer is stopped at most once in this many ticks
local kFarRestTicks = 600       -- a far zone an engineer only walked to: not a target again for want of build power for 60 s
local kWreckRestTicks = 600     -- a wreck zone where no prop worth it was found: no wreck engineers for 60 s
local kMexUseBest = false       -- false: the cheapest extractor (tier 1; upgrades.lua takes it up); true: A.Best's

-- round 12, P2 (st.L.eco_r12board; archive/ai-plans/round-12-plan.md, P2), acting while the calculator's plan
-- (eco/plan.lua) does not run. Module fields, not locals (the upvalue limit). With the flag off nothing below is read.
--   every point: each empty point of a zone not theirs, on our side or within kR12NearRange of our start, gets its own
--     job (one engineer each) for any free engineer, whether or not we hold the zone; the engine's own test of the
--     place (CanBuildStructureAt, which knows an extractor we have not seen) is asked before the job is listed, at
--     most once in kR12CheckTicks a point; no far walks without a point to build ('far' jobs only to build)
--   the reach: a point the dry grid calls unwalkable is taken when engineers of ours cross water (hover, amphibious)
--     and the wet grid reaches it (eco/zones.lua's p.wetPath)
--   our own walk test: an engineer on its way to an extractor that has not come kR12StuckDist nearer in
--     kR12StuckTicks while not at work is stuck: the point is left kR12StuckBadTicks, the engineer is freed
kR12NearRange = 300
kR12CheckTicks = 100
kR12StuckDist = 8
kR12StuckTicks = 300
kR12StuckBadTicks = 3000
kR12StuckLogs = 6           -- stuck walks logged a minute, at most
-- (round 33, r33Walk) a base on a hill has its way out where it is (SCMP_001: 40 s of walking away from most points): an
-- engineer that walks is not stuck, though it comes no nearer. Stuck is one that also stayed within kR33Still for
-- kR33StillTicks, or that came no nearer in kR33Ticks however it walked.
kR33Still = 12
kR33StillTicks = 200        -- (100 stopped 49 more in ten games of SCMP_001: at a ramp's hairpin it walks 10 s and is hardly further)
kR33Ticks = 1500

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local function On(st)
    local L = st and st.L
    if not L or not L.m28eco or L.eco_expand == false then return false end
    return true
end

-- (round 12, P2) the board after the plan's hand-over: the flag on, the plan not running
local function R12(st)
    local L = st and st.L
    if not (L and L.eco_r12board) then return false end
    local P = st.eco and st.eco.plan
    return not (P and P.active)
end

-- (round 12, P2) can our engineers reach the point / zone? The dry grid's word, or the wet grid's when our engineers
-- cross water (st.eco.r12wet, the board's look at an engineer's motion)
local function R12PointOk(st, p)
    if p.pathable ~= false then return true end
    return (p.wetPath and st.eco and st.eco.r12wet) and true or false
end

local function R12ZoneOk(st, zone)
    if zone.pathable ~= false then return true end
    return (zone.wetPath and st.eco and st.eco.r12wet) and true or false
end

-- (round 15 M, P2, r15Small: on a small map extractors only within the commander's cover; ai.lua R15MCovered, left on
-- st.r15m by its R15MSmall. True: the point is out of it)
local function R15Out(st, x, z)
    local S = st.L and st.L.r15Small and st.r15m
    return (S and S.small and S.covered and not S.covered(st, x, z)) and true or false
end

-- (round 16, P2, the plan, flag r16Chain, with r15Small: on maps other than Seton's Clutch a plain chain of the
-- free points inside the army's cover as it grows (ai.lua R15MCovered), nearest our start first, each its own job
-- 'r16:<zone>:<i>' at kR16Prio whatever the zone's owner, kR16Max listed at once; a point is safe when nothing of
-- theirs that fights stands within kR16SafeR (the brain's own search). An engineer done with one is free beside the
-- next: the board's nearest-engineer pick makes the chain. r15o SCMP_007: 8 to 19 extractors to the Rush AI's 40 to 56,
-- the free points of our side in zones listed as theirs or unsafe getting no job)
local kR16Prio = 16             -- (after the board's urgent power (15), before its extractors (18) and reclaim (20))
local kR16Max = 6
local kR16SafeR = 40
local R16Seton = nil
local function R16On(st)
    if not (st.L and st.L.r16Chain and st.L.r15Small and st.r15m and st.r15m.covered) then return false end
    if R16Seton == nil then
        local m = string.upper(tostring((ScenarioInfo and ScenarioInfo.map) or ''))
        R16Seton = string.find(m, 'SCMP_009', 1, true) ~= nil
    end
    return not R16Seton
end

local function R16Safe(st, A, x, z)
    return import('/moho64ui/reforged/eco/foes.lua').Near(st, A.Ground(x, z), kR16SafeR) == 0
end

local function R16Key(key)
    -- (keyed 'r16:', a kind of its own: the board's extractor cap and rank (round 12's) leave it alone, and at kR16Prio
    -- it goes before the other extractors and reclaim. r16a at 29 and r16b as 'mex:r16:' (ranked 18, under the cap) took
    -- no engineer while 14 to 18 points stood free: every engineer was on a job ranked higher)
    return type(key) == 'string' and string.sub(key, 1, 4) == 'r16:'
end

local function State(st)
    st.eco = st.eco or {}
    local s = st.eco.expand
    if not s then
        s = {
            lastTick = nil, statusTick = st.tick or 0, homeId = nil,
            claims = {}, bad = {}, fns = {}, radius = {}, empty = {}, emptyTick = {},
            heading = {}, onKey = {}, present = {}, presentFree = {}, partBuilt = {}, partFrac = {},
            want = {}, air = {}, plan = nil, farOrder = nil, farOrderN = 0, out = 0, farRest = {}, wreckRest = {},
            starts = { mex = 0, finish = 0, nb = 0, raze = 0, wreck = 0, far = 0 }, stops = 0, bads = 0,
        }
        st.eco.expand = s
    end
    return s
end

-- a point's place: { x = , z = } or { x, z }
local function PX(p) return p.x or p[1] end
local function PZ(p) return p.z or p[2] end

local function PKey(x, z)
    return string.format('%d:%d', math.floor(x + 0.5), math.floor(z + 0.5))
end

local function Zones(st)
    local z = st.eco and st.eco.zones
    if type(z) ~= 'table' or not z[1] then return nil end
    return z
end

local function ZoneById(st, id)
    local zones = Zones(st)
    if not zones or not id then return nil end
    local z = zones[id]
    if z and z.id == id then return z end
    for _, zz in ipairs(zones) do
        if zz.id == id then return zz end
    end
    return nil
end

local function HomeZone(st, zones)
    local id = st.eco and st.eco.homeZone
    local z = id and ZoneById(st, id)
    if z then return z end
    for _, zz in ipairs(zones) do
        if zz.home then return zz end
    end
    return zones[1]
end

-- the other modules' functions, looked up when first needed (a missing or broken module: nil, and this one goes on
-- without it)
local ZoneAtFn, ZonesTried = nil, false
local RouteSafeFn, SafetyTried = nil, false

local function ModFn(path, name)
    local ok, m = pcall(import, path)
    if not ok or type(m) ~= 'table' then return nil end
    local f = rawget(m, name)
    if type(f) == 'function' then return f end
    local ok2, g = pcall(function() return m[name] end)
    if ok2 and type(g) == 'function' then return g end
    return nil
end

local function ZoneAtFunction()
    if not ZonesTried then
        ZonesTried = true
        ZoneAtFn = ModFn('/moho64ui/reforged/eco/zones.lua', 'ZoneAt')
    end
    return ZoneAtFn
end

local function RouteSafeFunction()
    if not SafetyTried then
        SafetyTried = true
        RouteSafeFn = ModFn('/moho64ui/reforged/eco/safety.lua', 'RouteSafe')
    end
    return RouteSafeFn
end

-- whether safety.lua lets an engineer walk from (x0, z0) to (x1, z1) (without it: yes)
local function RouteOK(st, A, x0, z0, x1, z1)
    local f = RouteSafeFunction()
    if not f then return true end
    local ok, res = pcall(f, st, A, x0, z0, x1, z1)
    if not ok then return true end
    return res and true or false
end

-- the zone holding a place (zones.lua's ZoneAt; without it the zone with the nearest centre)
local function ZoneOf(st, x, z)
    local f = ZoneAtFunction()
    if f then
        local ok, zone = pcall(f, st, x, z)
        if ok and type(zone) == 'table' then return zone end
    end
    local zones = Zones(st)
    if not zones then return nil end
    local best, bestD
    for _, zone in ipairs(zones) do
        local d = VDist2(x, z, zone.x, zone.z)
        if not bestD or d < bestD then best, bestD = zone, d end
    end
    return best
end

local function Radius(s, zone)
    if type(zone.radius) == 'number' and zone.radius > 0 then return zone.radius end
    local r = s.radius[zone.id]
    if r then return r end
    r = 0
    for _, p in ipairs(zone.points or {}) do
        if type(p) == 'table' then
            local x, z = PX(p), PZ(p)
            if x and z then r = math.max(r, VDist2(zone.x, zone.z, x, z)) end
        end
    end
    r = math.max(kZoneMinR, r + kZonePad)
    s.radius[zone.id] = r
    return r
end

-- the index of the zone's mass point nearest (x, z) within maxD, or nil
local function NearestPoint(zone, x, z, maxD)
    local best, bestD
    for i, p in ipairs(zone.points or {}) do
        if type(p) == 'table' and not p.hydro then
            local px, pz = PX(p), PZ(p)
            if px and pz then
                local d = VDist2(x, z, px, pz)
                if d <= maxD and (not bestD or d < bestD) then best, bestD = i, d end
            end
        end
    end
    return best
end

-- the zone's empty mass points (zones.lua: no extractor of anyone, nothing reserved) as a set of point keys
local function EmptySet(st, s, zone)
    local zid = zone.id
    if s.emptyTick[zid] == st.tick and s.empty[zid] then return s.empty[zid] end
    local set = {}
    for _, p in ipairs(zone.empty or {}) do
        if type(p) == 'table' and not p.hydro then
            local x, z = PX(p), PZ(p)
            if x and z then set[PKey(x, z)] = true end
        end
    end
    s.empty[zid], s.emptyTick[zid] = set, st.tick
    return set
end

-- claims: a point an engineer of ours was sent to build, held while it lives and is on that job
local function ClaimValid(st, A, c)
    if not c or A.Gone(c.eng) then return false end
    local age = st.tick - c.tick
    if age > kClaimMaxTicks then return false end
    if age <= kClaimGrace then return true end
    local j = c.eng.EcoJob
    if j and j.key == c.key then return true end
    return false
end

local function LiveClaim(st, s, A, pk)
    local c = s.claims[pk]
    if not c then return nil end
    if ClaimValid(st, A, c) then return c end
    s.claims[pk] = nil
    return nil
end

local function Claim(st, s, pk, eng, key, x, z)
    s.claims[pk] = { eng = eng, key = key, tick = st.tick, x = x, z = z }
end

-- a zone engineers are kept out of: enemy combat in or next to it, danger, someone ran from it lately
local function Unsafe(st, zone)
    if st.front and zone.x and import('/moho64ui/reforged/eco/front.lua').Cover(st, zone.x, zone.z, 60) then return false end   -- (round 20: the army covers it)
    if zone.enemyCombat then return true end
    if (zone.danger or 0) > kZoneDanger then return true end
    if zone.lastRunTick and st.tick - zone.lastRunTick < kRunBlockTicks then return true end
    return false
end

-- seen enemy bombers or gunships over or near a zone (asked once a plan)
local function AirThreat(st, A, s, zone)
    local c = s.air[zone.id]
    if c and c.tick == s.lastTick then return c.v end
    local cat = st.cats and st.cats.striker
    if not cat then cat = categories.AIR * categories.MOBILE * (categories.BOMBER + categories.GROUNDATTACK) end
    local n = st.brain:GetNumUnitsAroundPoint(cat, A.Ground(zone.x, zone.z), Radius(s, zone) + kAirPad, 'Enemy') or 0
    local v = n > 0
    if v then   -- (round 62, r62Air: aircraft close a zone only when they are many)
        local most = import('/moho64ui/reforged/eco/safety.lua').AirLimit(st)
        if most then
            local mass = 0
            for _, u in (st.brain:GetUnitsAroundPoint(cat, A.Ground(zone.x, zone.z), Radius(s, zone) + kAirPad, 'Enemy') or {}) do
                local bp = u:GetBlueprint()
                mass = mass + ((bp and bp.Economy and bp.Economy.BuildCostMass) or 0)
            end
            v = mass > most
        end
    end
    s.air[zone.id] = { tick = s.lastTick, v = v }
    return v
end

local function TargetSafe(st, A, s, zone)
    if Unsafe(st, zone) or zone.pathable == false then return false end
    return not AirThreat(st, A, s, zone)
end

-- a zone we hold: home, or with extractors or hydrocarbon plants of ours
local function Owned(zone)
    return zone.home or ((zone.ourMex or 0) + (zone.ourHydro or 0)) > 0 or zone.ownership == 'ours'
end

local function OnOurSide(st, zone)
    local d = zone.dist or VDist2(zone.x, zone.z, st.x, st.z)
    for _, e in ipairs(st.enemies or {}) do
        if VDist2(zone.x, zone.z, e.x, e.z) < d * kSideRatio then return false end
    end
    return true
end

local function Working(eng)
    return eng:IsUnitState('Building') or eng:IsUnitState('Repairing') or eng:IsUnitState('Reclaiming')
end

local function Running(st, eng)
    return eng.EcoRunUntil and eng.EcoRunUntil > st.tick
end

-- a finished extractor of anyone on the point
local function MexStands(st, A, x, z)
    local pos = A.Ground(x, z)
    for _, side in ipairs({ 'Ally', 'Enemy' }) do
        for _, u in ipairs(st.brain:GetUnitsAroundPoint(st.cats.mex, pos, kPointR, side) or {}) do
            if not A.Gone(u) and u:GetFractionComplete() >= 1 then return true end
        end
    end
    return false
end

-- (test only, r51Say) what really stands at the point an engineer has claimed, seen or not
function At51(st, A, eng)
    local out = {}
    for _, c in pairs(State(st).claims) do
        if c.eng == eng and c.x then
            local x, z = A.PosOf(eng)
            table.insert(out, string.format('claim at %.0f to go:', VDist2(x, z, c.x, c.z)))
            for _, u in (GetUnitsInRect(c.x - 3, c.z - 3, c.x + 3, c.z + 3) or {}) do
                table.insert(out, string.format('%s of army %d %.0f%%%s', u:GetUnitId(), u:GetArmy(), u:GetFractionComplete() * 100, MexStands(st, A, c.x, c.z) and ' (known)' or ''))
            end
        end
    end
    return table.concat(out, ' ')
end

-- (round 52, r52Near; off) how far an engineer still has to go to the point it has claimed; nil: none claimed, or it is at work
function ToGo(st, A, eng)
    if Working(eng) then return nil end
    local x, z = A.PosOf(eng)
    local best
    for _, c in pairs(State(st).claims) do
        if c.eng == eng and c.x then
            local d = VDist2(x, z, c.x, c.z)
            if not best or d < best then best = d end
        end
    end
    return best
end

-- a finished extractor of ours on the point (then a part-built one there is its upgrade, not ours to finish)
local function WholeOursAt(st, A, x, z)
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(st.cats.mex, A.Ground(x, z), kPointR, 'Ally') or {}) do
        if not A.Gone(u) and u:GetArmy() == st.index and u:GetFractionComplete() >= 1 then return true end
    end
    return false
end

-- our part-built extractor on the point (not an upgrade), or nil
local function OurPart(st, A, x, z)
    local part, partId, whole = nil, nil, false
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(st.cats.mex, A.Ground(x, z), kPointR, 'Ally') or {}) do
        if not A.Gone(u) and u:GetArmy() == st.index then
            if u:GetFractionComplete() < 1 then
                local id = tostring(u:GetEntityId())
                if not partId or id < partId then part, partId = u, id end
            else
                whole = true
            end
        end
    end
    if whole then return nil end
    return part
end

-- the extractor an engineer builds: the cheapest it can (tier 1), or A.Best's with kMexUseBest
local function MexId(st, A, eng)
    if not kMexUseBest and A.Choices then
        local list = A.Choices(st, eng, 'mex')
        if list and list[1] then return list[table.getn(list)] end
    end
    return A.Best(st, eng, 'mex')
end

-- the points an engineer gave up on (idle, the extractor not there): left alone for kBadTicks
local function MarkBadFor(st, s, A, eng)
    for pk, c in pairs(s.claims) do
        if c.eng == eng then
            if c.x and not MexStands(st, A, c.x, c.z) then
                s.bad[pk] = st.tick + kBadTicks
                s.bads = s.bads + 1
            end
            s.claims[pk] = nil
        end
    end
end

-- an engineer of ours walking into a zone we keep out of: stopped (unless it is at work or running)
local function StopWalk(st, s, eng)
    if Running(st, eng) or Working(eng) or eng:IsIdleState() then return end
    if eng.EcoExpandStop and st.tick - eng.EcoExpandStop < kStopRepeat then return end
    IssueClearCommands({ eng })
    eng.EcoExpandStop = st.tick
    s.stops = s.stops + 1
end

-- a zone's points open to job `key` (empty or our part-built ones nobody builds, not bad, unclaimed or claimed by
-- this key, and by `eng` when one is given), each { i, x, z, pk, part = unit or nil }
local function OpenPoints(st, s, A, zone, key, eng)
    local out = {}
    local set = EmptySet(st, s, zone)
    local parts = s.partBuilt[zone.id] or {}
    for i, p in ipairs(zone.points or {}) do
        if type(p) == 'table' and not p.hydro and p.pathable ~= false then
            local x, z = PX(p), PZ(p)
            if x and z and not R15Out(st, x, z) then
                local pk = PKey(x, z)
                local bad = s.bad[pk]
                if not (bad and bad > st.tick) then
                    local c = LiveClaim(st, s, A, pk)
                    if (not c) or (c.key == key and ((not eng) or c.eng == eng)) then
                        local u = parts[i]
                        if u and (A.Gone(u) or u:GetFractionComplete() >= 1) then u = nil end
                        if u then
                            table.insert(out, { i = i, x = x, z = z, pk = pk, part = u })
                        elseif set[pk] then
                            table.insert(out, { i = i, x = x, z = z, pk = pk })
                        end
                    end
                end
            end
        end
    end
    return out
end

-- up to `take` of the points in walking order from (x, z): part-built ones first, then each the nearest to the last
local function Tour(pts, x, z, take)
    local out, left = {}, {}
    for _, p in ipairs(pts) do table.insert(left, p) end
    local cx, cz = x, z
    while table.getn(out) < take and left[1] do
        local bi, bd, bp
        for i, p in ipairs(left) do
            local d = VDist2(cx, cz, p.x, p.z)
            if p.part then d = d - 100000 end
            if not bd or d < bd or (d == bd and p.pk < bp.pk) then bi, bd, bp = i, d, p end
        end
        table.insert(out, bp)
        table.remove(left, bi)
        cx, cz = bp.x, bp.z
    end
    return out
end

-- the seen enemy buildings of a zone when they are cheap (under kWeakEnemyMass in all) and nothing of theirs that
-- fights is near (defences included): the list, by entity id; else nil
local function WeakEnemy(st, A, s, zone)
    local r = Radius(s, zone)
    local pos = A.Ground(zone.x, zone.z)
    if not st.cats.enemyFighting or not st.cats.enemyBuilding then return nil end
    if (st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, pos, r + kArmyPad, 'Enemy') or 0) > 0 then return nil end
    local list, worth = {}, 0
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(st.cats.enemyBuilding, pos, r, 'Enemy') or {}) do
        if not A.Gone(u) then
            if EntityCategoryContains(categories.DEFENSE, u) or EntityCategoryContains(categories.SHIELD, u) then return nil end
            local f = A.Fact(u:GetUnitId())
            worth = worth + ((f and f.mass) or 0)
            if worth >= kWeakEnemyMass then return nil end
            table.insert(list, { u = u, id = tostring(u:GetEntityId()) })
        end
    end
    if not list[1] then return nil end
    table.sort(list, function(a, b) return a.id < b.id end)
    local out = {}
    for _, e in ipairs(list) do table.insert(out, e.u) end
    return out
end

-- ---------------------------------------------------------------------------------------------------------------
-- the jobs' Start and Done

-- 30: one point
local function StartPoint(st, A, eng, zid, i, key)
    if not On(st) or A.Gone(eng) then return false end
    local s = State(st)
    local zone = ZoneById(st, zid)
    local p = zone and zone.points and zone.points[i]
    if type(p) ~= 'table' then return false end
    local x, z = PX(p), PZ(p)
    -- (round 16, r16Chain: a chain point's safety is its own, not its zone's)
    if R16Key(key) then
        if not R16Safe(st, A, x, z) then return false end
    elseif not zone.home and Unsafe(st, zone) then
        return false
    end
    local pk = PKey(x, z)
    local c = LiveClaim(st, s, A, pk)
    if c and c.eng ~= eng then return false end
    local part = OurPart(st, A, x, z)
    if part then
        IssueClearCommands({ eng })
        IssueRepair({ eng }, part)
        s.starts.finish = s.starts.finish + 1
    else
        if MexStands(st, A, x, z) then return false end
        local id = MexId(st, A, eng)
        if not id then return false end
        if not st.brain:CanBuildStructureAt(id, A.Ground(x, z)) then
            s.bad[pk] = st.tick + kBadTicks
            s.bads = s.bads + 1
            return false
        end
        if not A.Build(st, eng, 'mex', id, x, z, kHoldTicks) then return false end
        s.starts.mex = s.starts.mex + 1
    end
    Claim(st, s, pk, eng, key, x, z)
    eng.EcoExpandSince = st.tick
    eng.EcoExpandMove = nil
    return true
end

-- (round 12, P2: our own walk test) an engineer on its way to (x, z) that has come no kR12StuckDist nearer in
-- kR12StuckTicks while not at work is stuck: its point (pk; nil: its claimed points) is left kR12StuckBadTicks, its
-- orders cleared; true when stuck. eng.EcoR12Walk = { pk, t0 (the walk's start), tick (its last progress), d }
local function R12Stuck(st, A, s, eng, x, z, pk)
    if Working(eng) then
        eng.EcoR12Walk = nil
        return false
    end
    local ex, ez = A.PosOf(eng)
    local d = VDist2(ex, ez, x, z)
    local w = eng.EcoR12Walk
    local wk = pk or 'tour'
    if not w or w.pk ~= wk then
        eng.EcoR12Walk = { pk = wk, t0 = st.tick, tick = st.tick, d = d, ax = ex, az = ez, atick = st.tick }
        return false
    end
    -- (paused by the stall manager, or running: no walk to judge)
    if eng:IsPaused() or Running(st, eng) then
        w.tick, w.atick = st.tick, st.tick
        return false
    end
    if VDist2(ex, ez, w.ax, w.az) >= kR33Still then w.ax, w.az, w.atick = ex, ez, st.tick end
    if d <= w.d - kR12StuckDist then
        w.d, w.tick = d, st.tick
        return false
    end
    if st.tick - w.tick < kR12StuckTicks then return false end
    if st.L.r33Walk and st.tick - w.atick < kR33StillTicks and st.tick - w.tick < kR33Ticks then return false end
    s.r12stuck = (s.r12stuck or 0) + 1
    s.r12stuckAll = (s.r12stuckAll or 0) + 1
    local marked = {}
    if pk then
        s.bad[pk] = st.tick + kR12StuckBadTicks
        table.insert(marked, pk)
    end
    for cpk, c in pairs(s.claims) do
        if c.eng == eng then
            s.bad[cpk] = st.tick + kR12StuckBadTicks
            s.claims[cpk] = nil
            if cpk ~= pk then table.insert(marked, cpk) end
        end
    end
    table.sort(marked)
    s.r12logs = s.r12logs or 0
    if s.r12logs < kR12StuckLogs then
        s.r12logs = s.r12logs + 1
        LOG(string.format('Reforged eco expand army %d: r12 stuck walk at %d: engineer %s at %.0f,%.0f, %.0f from %.0f,%.0f, no nearer for %d s (walking %d s); points left: %s',
            st.index or 0, st.tick, tostring(eng:GetEntityId()), ex, ez, d, x, z, math.floor((st.tick - w.tick) / 10),
            math.floor((st.tick - w.t0) / 10), table.concat(marked, ' ')))
    end
    IssueClearCommands({ eng })
    eng.EcoR12Walk = nil
    return true
end

local function DonePoint(st, A, eng, zid, i, key)
    if not On(st) or A.Gone(eng) then return true end
    local zone = ZoneById(st, zid)
    local p = zone and zone.points and zone.points[i]
    if type(p) ~= 'table' then return true end
    local x, z = PX(p), PZ(p)
    if MexStands(st, A, x, z) then
        return not (st.L.r23Hop and (R16Key(key) or not zone.home) and Hop(st, A, State(st), eng, R16Key(key)))
    end
    local s = State(st)
    local unsafe = (not zone.home) and Unsafe(st, zone)
    if R16Key(key) then unsafe = not R16Safe(st, A, x, z) end
    if unsafe and not Working(eng) then
        if st.L.r51Say then
            local w = {}
            for _, u in (st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, A.Ground(x, z), kR16SafeR, 'Enemy') or {}) do table.insert(w, u:GetUnitId()) end
            eng.Why51 = 'enemy at the point: ' .. table.concat(w, ' ') .. string.format(', the point %.0f from home, %.0f to go', VDist2(x, z, st.x, st.z), VDist2(x, z, A.PosOf(eng)))
        end
        StopWalk(st, s, eng)
        return true
    end
    -- (round 12, P2: the walk test)
    if R12(st) and R12Stuck(st, A, s, eng, x, z, PKey(x, z)) then eng.Why51 = 'stuck' return true end
    if st.tick - (eng.EcoExpandSince or 0) >= kIdleGrace and eng:IsIdleState() then
        eng.Why51 = 'idle at the point'
        MarkBadFor(st, s, A, eng)
        return true
    end
    return false
end

-- 'nbw': the zone's biggest prop, or a walk there
local function StartWreck(st, A, s, eng, T)
    local r = Radius(s, T)
    local best, bestM, bestId
    local search = rawget(_G, 'GetReclaimablesInRect')
    local isProp = rawget(_G, 'IsProp')
    if search then
        local ok, found = pcall(search, T.x - r, T.z - r, T.x + r, T.z + r)
        if ok and type(found) == 'table' then
            for _, p in ipairs(found) do
                if p and not p:BeenDestroyed() and ((not isProp) or isProp(p)) then
                    local m = A.PropMass(p) or 0
                    if m >= kWreckMin then
                        local pid = tostring(p.EntityId or p:GetEntityId())
                        if not bestM or m > bestM or (m == bestM and pid < bestId) then best, bestM, bestId = p, m, pid end
                    end
                end
            end
        end
    end
    IssueClearCommands({ eng })
    if best then
        IssueReclaim({ eng }, best)
    else
        -- (the wreck lies outside the zone's reach: one walk there, then no more wreck engineers for a while)
        IssueMove({ eng }, A.Ground(T.x, T.z))
        eng.EcoExpandMove = T.id
        s.wreckRest[T.id] = st.tick + kWreckRestTicks
    end
    eng.EcoExpandSince = st.tick
    s.starts.wreck = s.starts.wreck + 1
    return true
end

-- 40 ('nb', 'nbw') and 130 ('far'): to another zone
local function StartTravel(st, A, eng, kind, tid, key)
    if not On(st) or A.Gone(eng) then return false end
    local s = State(st)
    local T = ZoneById(st, tid)
    if not T or not TargetSafe(st, A, s, T) then return false end
    eng.EcoExpandMove = nil
    if kind == 'nbw' then return StartWreck(st, A, s, eng, T) end
    local weak = nil
    if kind == 'nb' and ((T.enemyMex or 0) > 0 or T.ownership == 'theirs') then weak = WeakEnemy(st, A, s, T) end
    if T.ownership == 'theirs' and not weak then return false end
    local ex, ez = A.PosOf(eng)
    local pts = OpenPoints(st, s, A, T, key, eng)
    local id = MexId(st, A, eng)
    if pts[1] and id then
        -- this engineer's share of the points: all of them, or half with two on the job
        local others = s.onKey[key] or 0
        if eng.EcoJob and eng.EcoJob.key == key then others = others - 1 end
        local slots = math.max(1, (s.want[key] or 1) - others)
        local take = math.min(kNbQueue, math.ceil(table.getn(pts) / slots))
        local go = {}
        for _, q in ipairs(Tour(pts, ex, ez, take)) do
            if q.part or st.brain:CanBuildStructureAt(id, A.Ground(q.x, q.z)) then
                table.insert(go, q)
            else
                s.bad[q.pk] = st.tick + kBadTicks
                s.bads = s.bads + 1
            end
        end
        if go[1] then
            if go[1].part then
                IssueClearCommands({ eng })
                IssueRepair({ eng }, go[1].part)
                s.starts.finish = s.starts.finish + 1
            elseif A.Build(st, eng, 'mex', id, go[1].x, go[1].z, kHoldTicks) then
                s.starts.mex = s.starts.mex + 1
            else
                return false
            end
            for j = 2, table.getn(go) do
                local q = go[j]
                if st.L.r66Way then import('/moho64ui/reforged/eco/reclaim.lua').Way66(st, eng, q.x, q.z, go[j - 1].x, go[j - 1].z) end   -- (round 66)
                if q.part then
                    IssueRepair({ eng }, q.part)
                    s.starts.finish = s.starts.finish + 1
                else
                    IssueBuildMobile({ eng }, A.Ground(q.x, q.z), id, {})
                    s.starts.mex = s.starts.mex + 1
                end
            end
            for _, q in ipairs(go) do Claim(st, s, q.pk, eng, key, q.x, q.z) end
            -- then the enemy's cheap, unguarded buildings there
            for _, u in ipairs(weak or {}) do
                if not A.Gone(u) then IssueReclaim({ eng }, u) end
            end
            eng.EcoExpandSince = st.tick
            s.starts[kind] = s.starts[kind] + 1
            return true
        end
    end
    if weak then
        IssueClearCommands({ eng })
        for _, u in ipairs(weak) do
            if not A.Gone(u) then IssueReclaim({ eng }, u) end
        end
        eng.EcoExpandSince = st.tick
        s.starts.raze = s.starts.raze + 1
        return true
    end
    if kind ~= 'far' then return false end
    -- a far zone wanting build power, no point of it to build: walk there; its own jobs take the engineer on arrival
    IssueClearCommands({ eng })
    IssueMove({ eng }, A.Ground(T.x, T.z))
    eng.EcoExpandMove = tid
    eng.EcoExpandSince = st.tick
    s.starts.far = s.starts.far + 1
    return true
end

local function DoneTravel(st, A, eng, kind, tid, key)
    if not On(st) or A.Gone(eng) then return true end
    local s = State(st)
    local T = ZoneById(st, tid)
    if not T then return true end
    if not TargetSafe(st, A, s, T) and not Working(eng) then
        StopWalk(st, s, eng)
        return true
    end
    -- (round 12, P2: the walk test, toward the zone; its claimed points are left when stuck)
    if R12(st) and kind ~= 'nbw' and R12Stuck(st, A, s, eng, T.x, T.z, nil) then return true end
    if eng.EcoExpandMove == tid then
        local x, z = A.PosOf(eng)
        local at = ZoneOf(st, x, z)
        if A.Dist(x, z, T.x, T.z) <= kArrive or (at and at.id == tid) then
            -- (arrived: free for the zone's own jobs; a far zone it only walked to rests a while)
            if kind == 'far' then s.farRest[tid] = st.tick + kFarRestTicks end
            return true
        end
    end
    if st.tick - (eng.EcoExpandSince or 0) >= kIdleGrace and eng:IsIdleState() then
        if eng.EcoExpandMove ~= tid then MarkBadFor(st, s, A, eng) end
        return true
    end
    return false
end

-- the Start and Done of a key, made once (the board is handed the same functions every second)
local function PointFns(s, zid, i)
    local key = 'mex:' .. zid .. ':' .. i
    local f = s.fns[key]
    if not f then
        f = {
            start = function(st, A, eng) return StartPoint(st, A, eng, zid, i, key) end,
            done = function(st, A, eng) return DonePoint(st, A, eng, zid, i, key) end,
        }
        s.fns[key] = f
    end
    return f, key
end

-- (round 16, r16Chain) a chain point's job functions: the point's own Start and Done, its key 'r16:'
local function R16Fns(s, zid, i)
    local key = 'r16:' .. zid .. ':' .. i
    local f = s.fns[key]
    if not f then
        f = {
            start = function(st, A, eng) return StartPoint(st, A, eng, zid, i, key) end,
            done = function(st, A, eng) return DonePoint(st, A, eng, zid, i, key) end,
        }
        s.fns[key] = f
    end
    return f, key
end

local function TravelFns(s, kind, tid)
    local key = kind .. ':' .. tid
    local f = s.fns[key]
    if not f then
        f = {
            start = function(st, A, eng) return StartTravel(st, A, eng, kind, tid, key) end,
            done = function(st, A, eng) return DoneTravel(st, A, eng, kind, tid, key) end,
        }
        s.fns[key] = f
    end
    return f, key
end

local function Emit(out, key, prio, zone, bp, x, z, maxE, f)
    table.insert(out, { key = key, priority = prio, zone = zone, bp = bp, minTech = 1, x = x, z = z,
        Start = f.start, Done = f.done, maxEngineers = maxE })
end

-- ---------------------------------------------------------------------------------------------------------------
-- 30: a zone's own points

-- (round 12, P2) a zone near enough for every point's own job: on our side, or within kR12NearRange of our start
local function R12Near(st, zone)
    if (zone.dist or VDist2(zone.x, zone.z, st.x, st.z)) <= kR12NearRange then return true end
    local d = zone.dist or VDist2(zone.x, zone.z, st.x, st.z)
    for _, e in ipairs(st.enemies or {}) do
        if VDist2(zone.x, zone.z, e.x, e.z) < d * kSideRatio then return false end
    end
    return true
end

-- (round 12, P2) may an extractor go on the point now, by the engine's own test (it knows an extractor of theirs we
-- have not seen)? Asked at most once in kR12CheckTicks a point; a part-built one of ours is always open (help)
local function R12Buildable(st, A, s, c, pk)
    if c.part then return true end
    s.r12chk = s.r12chk or {}
    local k = s.r12chk[pk]
    if k and st.tick - k.tick < kR12CheckTicks then return k.ok end
    local id = s.r12mexId
    if not id then
        for _, e in ipairs(st.engineers or {}) do
            if not A.Gone(e) and e:GetFractionComplete() >= 1 then
                id = MexId(st, A, e)
                if id then break end
            end
        end
        s.r12mexId = id
    end
    if not id then return true end
    local ok = st.brain:CanBuildStructureAt(id, A.Ground(c.x, c.z)) and true or false
    s.r12chk[pk] = { tick = st.tick, ok = ok }
    if not ok then s.r12blocked = (s.r12blocked or 0) + 1 end
    return ok
end

-- (round 23, r23Hop) the engineer whose extractor stands takes the nearest free point within hopR at once, by the job
-- list's own tests (near, reachable, not theirs, the engine's word on the place) and the board's own gate for every
-- engineer it sends (safety's MayGo: the way, the place itself, the places someone ran from, its own last run); true
-- when it is on its way.
-- Before: it was free, and the board gave the point next to it to another from home (the neighbour point built by the
-- same engineer in 5 of 27 cases, 24 of 43 for the neighbour we were measured against). Outside home, and not while more
-- are on extractors than their share; chain: from point to point of r16Chain's list, on the small maps (the only one
-- that acts on SCMP_012 and 016). Fewer jobs listed a zone (a third, a half), hands kept back for reclaim or for short
-- energy, and a hop at the end of a walk through a neighbour zone were each tried: no gain
function Hop(st, A, s, eng, chain)
    local G = import('/moho64ui/reforged/eco/grow.lua')
    local R = st.eco.board and st.eco.board.r12
    if chain then
        if not R16On(st) then return false end
    elseif not R12(st) or not R or (R.mexOn or 0) > (R.mexCap or 0) then
        return false
    end
    local r = G.N(st, 'hopR')
    local May = import('/moho64ui/reforged/eco/safety.lua').MayGo
    -- (as the board's RanBlock: an engineer that ran lately goes into no zone that saw a run lately)
    local ran = eng.EcoRunUntil and st.tick - eng.EcoRunUntil < 300
    local ex, ez = A.PosOf(eng)
    local c = {}
    for _, zone in ipairs(Zones(st) or {}) do
        if ran and not zone.home and zone.lastRunTick and st.tick - zone.lastRunTick < 300 then
            -- (none)
        elseif chain then
            for i, p in ipairs(zone.points or {}) do
                local x, z = PX(p), PZ(p)
                local d = x and z and not p.hydro and VDist2(ex, ez, x, z)
                if d and d <= r and st.r15m.covered(st, x, z) then
                    local pk = PKey(x, z)
                    if not LiveClaim(st, s, A, pk) and (s.bad[pk] or 0) <= st.tick and not MexStands(st, A, x, z) then
                        table.insert(c, { d = d, zid = zone.id, i = i, x = x, z = z, pk = pk })
                    end
                end
            end
        elseif not zone.home and zone.ownership ~= 'theirs' and VDist2(ex, ez, zone.x, zone.z) <= r + Radius(s, zone)
            and R12Near(st, zone) and R12ZoneOk(st, zone) and not Unsafe(st, zone) then
            for _, q in ipairs(OpenPoints(st, s, A, zone, '', nil)) do
                local d = VDist2(ex, ez, q.x, q.z)
                if d <= r then table.insert(c, { d = d, zid = zone.id, i = q.i, x = q.x, z = q.z, pk = q.pk, part = q.part }) end
            end
        end
    end
    table.sort(c, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.pk < b.pk
    end)
    for j = 1, math.min(G.N(st, 'hopTries'), table.getn(c)) do
        local q = c[j]
        local key = (chain and 'r16:' or 'mex:') .. q.zid .. ':' .. q.i
        if R12Buildable(st, A, s, q, q.pk) and May(st, A, eng, q.x, q.z) and StartPoint(st, A, eng, q.zid, q.i, key) then
            eng.EcoJob = { key = key, zone = q.zid, since = st.tick, prio = eng.EcoJob and eng.EcoJob.prio }
            s.hops = (s.hops or 0) + 1
            return true
        end
    end
    return false
end

-- (closed: a zone we keep out of; only the jobs under way are listed, so the board keeps counting their engineers)
local function PointJobs(st, A, s, zone, out, isHome, closed)
    local zid = zone.id
    local pts = zone.points
    if type(pts) ~= 'table' or not pts[1] then return end
    local set = EmptySet(st, s, zone)
    local parts = s.partBuilt[zid] or {}
    local mine, cands = {}, {}
    local busyEng, nBusyEng, total = {}, 0, 0
    -- (round 12, P2: every reachable point of a near zone its own job, for any free engineer)
    local r12 = R12(st)
    local near = r12 and R12Near(st, zone) and R12ZoneOk(st, zone)
    for i, p in ipairs(pts) do
        -- (a point the zone grid calls unwalkable is skipped, but at home: the grid is coarse, and failures are marked)
        if type(p) == 'table' and not p.hydro and (isHome or p.pathable ~= false or (r12 and R12PointOk(st, p))) then
            local x, z = PX(p), PZ(p)
            if x and z and not R15Out(st, x, z) then
                local pk = PKey(x, z)
                local key = 'mex:' .. zid .. ':' .. i
                local c = LiveClaim(st, s, A, pk)
                if c then
                    total = total + 1
                    if c.key == key then
                        table.insert(mine, { i = i, x = x, z = z })
                    else
                        local eid = tostring(c.eng:GetEntityId())
                        if not busyEng[eid] then
                            busyEng[eid] = true
                            nBusyEng = nBusyEng + 1
                        end
                    end
                else
                    local bad = s.bad[pk]
                    if not (bad and bad > st.tick) then
                        local u = parts[i]
                        if u and (A.Gone(u) or u:GetFractionComplete() >= 1) then u = nil end
                        if u or set[pk] then
                            total = total + 1
                            table.insert(cands, { i = i, x = x, z = z, part = u and true or false, d = VDist2(x, z, st.x, st.z) })
                        end
                    end
                end
            end
        end
    end
    -- the jobs under way stay listed (so the board counts their engineers)
    for _, m in ipairs(mine) do
        local f, key = PointFns(s, zid, m.i)
        Emit(out, key, kPrioPoint, zone, kT1BP, m.x, m.z, 1, f)
    end
    if closed or not cands[1] then return end
    local cap
    if isHome then
        cap = math.ceil(kHomePerPoint * total)
    else
        cap = math.max(1, math.ceil(kPerPoint * total))
    end
    -- (round 12, P2: a near zone, one engineer a point)
    if near then cap = total end
    local slots = cap - table.getn(mine) - nBusyEng
    -- a zone not ours (or not walkable from home): only for the free engineers standing in it
    if not isHome and not near and (not Owned(zone) or zone.pathable == false) then
        slots = math.min(slots, s.presentFree[zid] or 0)
    end
    if slots <= 0 then return end
    table.sort(cands, function(a, b)
        if a.part ~= b.part then return a.part end
        if a.d ~= b.d then return a.d < b.d end
        return a.i < b.i
    end)
    local listed = 0
    for j = 1, table.getn(cands) do
        if listed >= slots then break end
        local c = cands[j]
        local ok = true
        if r12 then
            -- (round 12, P2: the engine's test first; a place it refuses is left as a bad point, no walk)
            local pk = PKey(c.x, c.z)
            if not R12Buildable(st, A, s, c, pk) then
                ok = false
                s.bad[pk] = st.tick + kBadTicks
            end
        end
        if ok then
            local f, key = PointFns(s, zid, c.i)
            Emit(out, key, kPrioPoint, zone, kT1BP, c.x, c.z, 1, f)
            listed = listed + 1
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the bookkeeping (Update)

-- who is where and heading where; engineers walking into a zone we keep out of are stopped
local function Census(st, A, s, home)
    local heading, onKey, present, presentFree = {}, {}, {}, {}
    local out = 0
    for _, e in ipairs(st.engineers or {}) do
        if not A.Gone(e) and e:GetFractionComplete() >= 1 then
            local x, z = A.PosOf(e)
            local at = ZoneOf(st, x, z)
            local running = Running(st, e)
            local j = e.EcoJob
            local key = j and j.key
            if at then
                present[at.id] = (present[at.id] or 0) + 1
                if not running and ((not key) or e:IsIdleState()) then
                    presentFree[at.id] = (presentFree[at.id] or 0) + 1
                end
            end
            if type(key) == 'string' then
                local _, _, kind, n = string.find(key, '^(%a+):(%d+)')
                local tid = n and tonumber(n)
                if tid and (kind == 'mex' or kind == 'nb' or kind == 'nbw' or kind == 'far') then
                    heading[tid] = (heading[tid] or 0) + 1
                    if kind ~= 'mex' then onKey[key] = (onKey[key] or 0) + 1 end
                    if not home or tid ~= home.id then out = out + 1 end
                    local T = ZoneById(st, tid)
                    if T and not T.home and Unsafe(st, T) then StopWalk(st, s, e) end
                end
            end
        end
    end
    s.heading, s.onKey, s.present, s.presentFree, s.out = heading, onKey, present, presentFree, out
end

-- our part-built extractors nobody is building (no progress since the last look), by zone and point
local function Parts(st, A, s)
    local parts, frac = {}, {}
    for _, m in ipairs(st.mexes or {}) do
        if not A.Gone(m) then
            local f = m:GetFractionComplete()
            if f < 1 then
                local eid = m:GetEntityId()
                frac[eid] = f
                local last = s.partFrac[eid]
                if last and f <= last then
                    local x, z = A.PosOf(m)
                    if not WholeOursAt(st, A, x, z) then
                        local zone = ZoneOf(st, x, z)
                        local i = zone and NearestPoint(zone, x, z, kPartNear)
                        if i then
                            parts[zone.id] = parts[zone.id] or {}
                            parts[zone.id][i] = m
                        end
                    end
                end
            end
        end
    end
    s.partBuilt, s.partFrac = parts, frac
end

-- zones by distance from our start (zones.lua gives them so; sorted again in case)
local function FarOrder(s, zones)
    local n = table.getn(zones)
    if s.farOrder and s.farOrderN == n then return s.farOrder end
    local order = {}
    for _, z in ipairs(zones) do table.insert(order, z) end
    table.sort(order, function(a, b)
        local da, db = a.dist or 0, b.dist or 0
        if da ~= db then return da < db end
        return a.id < b.id
    end)
    s.farOrder, s.farOrderN = order, n
    return order
end

-- the 40 and 130 jobs: which neighbour each source zone sends to, and the far zones
local function Plan(st, A, s, zones, home)
    local plan = { bySrc = {}, far = {}, nNb = 0, nW = 0 }
    local targets, want = {}, {}
    local t3 = (st.topEngineer or 1) >= 3
    local nbWant = t3 and 2 or 1
    local nbBP = t3 and kT3BP or kT1BP
    -- each neighbour once, with the nearest source zone (centre to centre; ties by id)
    local cand, order = {}, {}
    for _, S in ipairs(zones) do
        local isSrc = Owned(S) or (s.present[S.id] or 0) > 0
        if isSrc and S.ownership ~= 'theirs' and (S.home or not Unsafe(st, S)) then
            for _, tid in ipairs(S.neighbours or {}) do
                local T = ZoneById(st, tid)
                -- (a zone of ours has its own point jobs; it stays a target only while a job to it is under way)
                if T and T ~= S and not T.home and (not Owned(T) or (s.onKey['nb:' .. tid] or 0) > 0
                    or (s.onKey['nbw:' .. tid] or 0) > 0) then
                    local d = VDist2(S.x, S.z, T.x, T.z)
                    local c = cand[T.id]
                    if not c then
                        cand[T.id] = { T = T, S = S, d = d }
                        table.insert(order, T.id)
                    elseif d < c.d or (d == c.d and S.id < c.S.id) then
                        c.S, c.d = S, d
                    end
                end
            end
        end
    end
    table.sort(order, function(a, b)
        local ca, cb = cand[a], cand[b]
        if ca.d ~= cb.d then return ca.d < cb.d end
        return a < b
    end)
    for _, tid in ipairs(order) do
        local c = cand[tid]
        local T, S = c.T, c.S
        local nbKey, wKey = 'nb:' .. tid, 'nbw:' .. tid
        local onNb, onW = s.onKey[nbKey] or 0, s.onKey[wKey] or 0
        if TargetSafe(st, A, s, T) then
            local routeOk = nil
            local function Route()
                if routeOk == nil then routeOk = RouteOK(st, A, S.x, S.z, T.x, T.z) end
                return routeOk
            end
            -- builders: only into a zone not ours, where nobody of ours is heading or standing free already
            local ownedT = Owned(T)
            local wNb = 0
            local others = (s.heading[tid] or 0) - onNb - onW
            if not ownedT and others <= 0 and (s.presentFree[tid] or 0) <= 0 then
                local weak = nil
                if (T.enemyMex or 0) > 0 or T.ownership == 'theirs' then weak = WeakEnemy(st, A, s, T) end
                local open
                if T.ownership == 'theirs' then
                    open = weak ~= nil
                else
                    open = weak ~= nil or OpenPoints(st, s, A, T, nbKey)[1] ~= nil
                end
                if open and Route() then wNb = nbWant end
            end
            wNb = math.max(wNb, onNb)
            -- a huge wreck there while our mass is low: one or two more
            local wW = 0
            local big = T.reclaimBig or 0
            local rest = s.wreckRest[tid]
            if not ownedT and big >= kWreckBig and (st.massRatio or 1) < kWreckMassLow and not (rest and rest > st.tick)
                and Route() then
                wW = (big >= 2 * kWreckBig) and 2 or 1
            end
            wW = math.max(wW, onW)
            if wNb > 0 or wW > 0 then
                local list = plan.bySrc[S.id]
                if not list then
                    list = {}
                    plan.bySrc[S.id] = list
                end
                if wNb > 0 then
                    table.insert(list, { kind = 'nb', tid = tid, want = wNb, bp = wNb * nbBP })
                    want[nbKey] = wNb
                    plan.nNb = plan.nNb + 1
                end
                if wW > 0 then
                    table.insert(list, { kind = 'nbw', tid = tid, want = wW, bp = wW * kT1BP })
                    want[wKey] = wW
                    plan.nW = plan.nW + 1
                end
                targets[tid] = true
            end
        end
    end
    -- far zones: from home, nearest first (round 12, P2: none; every near point has its own job, and a far walk with
    -- no point to build is what kept 70 to 80 engineers walking)
    if home and not R12(st) then
        local nFar = 0
        for _, T in ipairs(FarOrder(s, zones)) do
            if not T.home then
                local key = 'far:' .. T.id
                local on = s.onKey[key] or 0
                if on > 0 then
                    -- (under way: kept listed while the zone is safe)
                    if TargetSafe(st, A, s, T) then
                        table.insert(plan.far, { tid = T.id, want = on })
                        want[key] = on
                    end
                elseif nFar < kFarMax and not targets[T.id] and T.ownership ~= 'theirs' and T.pathable ~= false
                    and (T.dist or VDist2(T.x, T.z, st.x, st.z)) <= kFarRange and OnOurSide(st, T)
                    and (s.heading[T.id] or 0) <= 0 and (s.presentFree[T.id] or 0) <= 0 and not Unsafe(st, T) then
                    local rest = s.farRest[T.id]
                    local wanted = ((T.bpWanted or 0) > 0 and not (rest and rest > st.tick))
                        or OpenPoints(st, s, A, T, key)[1] ~= nil
                    if wanted and TargetSafe(st, A, s, T) and RouteOK(st, A, home.x, home.z, T.x, T.z) then
                        table.insert(plan.far, { tid = T.id, want = 1 })
                        want[key] = 1
                        nFar = nFar + 1
                    end
                end
            end
        end
    end
    s.want = want
    return plan
end

-- old claims and bad marks forgotten
local function Tidy(st, A, s)
    for pk, c in pairs(s.claims) do
        if not ClaimValid(st, A, c) then s.claims[pk] = nil end
    end
    for pk, t in pairs(s.bad) do
        if t <= st.tick then s.bad[pk] = nil end
    end
    for id, t in pairs(s.farRest) do
        if t <= st.tick then s.farRest[id] = nil end
    end
    for id, t in pairs(s.wreckRest) do
        if t <= st.tick then s.wreckRest[id] = nil end
    end
end

-- the minute's line: zones held, engineers out, empty points on our side, what was begun
local function Status(st, A, s, zones)
    if st.tick - (s.statusTick or 0) < kStatusTicks then return end
    s.statusTick = st.tick
    local held, contested, emptySide, emptyAll = 0, 0, 0, 0
    for _, z in ipairs(zones) do
        if Owned(z) then held = held + 1 end
        if z.enemyCombat and not z.home then contested = contested + 1 end
        local e = 0
        for _, p in ipairs(z.empty or {}) do
            if type(p) == 'table' and not p.hydro then e = e + 1 end
        end
        emptyAll = emptyAll + e
        if z.ownership ~= 'theirs' and OnOurSide(st, z) then emptySide = emptySide + e end
    end
    local plan = s.plan or { nNb = 0, nW = 0, far = {} }
    local n = s.starts
    local text = string.format('zones claimed %d of %d (enemy combat in %d); engineers out %d; empty points on our side %d (all %d); listed: %d neighbour, %d wreck, %d far; begun this minute: %d extractors, %d finished, %d neighbour walks, %d razes, %d wrecks, %d far; stopped %d, points given up %d',
        held, table.getn(zones), contested, s.out or 0, emptySide, emptyAll, plan.nNb or 0, plan.nW or 0,
        table.getn(plan.far or {}), n.mex, n.finish, n.nb, n.raze, n.wreck, n.far, s.stops, s.bads)
    -- (round 12, P2: only with the flag)
    if st.L and st.L.eco_r12board then
        text = text .. string.format('; r12: stuck walks %d (all game %d), places the engine refused %d', s.r12stuck or 0,
            s.r12stuckAll or 0, s.r12blocked or 0)
        s.r12stuck, s.r12logs, s.r12blocked = 0, 0, 0
    end
    -- (round 16, r16Chain)
    if s.r16 then text = text .. string.format('; r16 chain: %d under way, %d free safe points in the cover', s.r16.mine or 0, s.r16.free or 0) end
    if s.hops then text = text .. string.format('; r23: %d went on to the next point (all game)', s.hops) end
    if A and A.Log then
        A.Log(st, 'expand', text)
    else
        LOG(string.format('Reforged eco expand army %d: %s', st.index or 0, text))
    end
    s.starts = { mex = 0, finish = 0, nb = 0, raze = 0, wreck = 0, far = 0 }
    s.stops, s.bads = 0, 0
end

-- (round 16, r16Chain) the chain's jobs, listed with the home zone's: the points under way stay listed; then the free
-- covered points (no finished extractor of anyone's, not claimed by another job, not marked bad, safe), nearest our
-- start first, up to kR16Max; any zone, its owner whoever. Every point is seen once (zones in their order, points in
-- theirs; ties by the point's key)
local function R16Jobs(st, A, s, out)
    local covered = st.r15m.covered
    local mine, cands, nMine = {}, {}, 0
    for _, zone in ipairs(Zones(st) or {}) do
        if type(zone) == 'table' and type(zone.points) == 'table' then
            for i, p in ipairs(zone.points) do
                if type(p) == 'table' and not p.hydro then
                    local x, z = PX(p), PZ(p)
                    if x and z and covered(st, x, z) then
                        local pk = PKey(x, z)
                        local key = 'r16:' .. zone.id .. ':' .. i
                        local c = LiveClaim(st, s, A, pk)
                        if c then
                            if c.key == key then
                                nMine = nMine + 1
                                table.insert(mine, { zone = zone, i = i, x = x, z = z })
                            end
                        else
                            local bad = s.bad[pk]
                            if not (bad and bad > st.tick) and not MexStands(st, A, x, z) and R16Safe(st, A, x, z) then
                                table.insert(cands, { zone = zone, i = i, x = x, z = z, pk = pk, d = VDist2(x, z, st.x, st.z) })
                            end
                        end
                    end
                end
            end
        end
    end
    for _, m in ipairs(mine) do
        local f, key = R16Fns(s, m.zone.id, m.i)
        Emit(out, key, kR16Prio, m.zone, kT1BP, m.x, m.z, 1, f)
    end
    table.sort(cands, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.pk < b.pk
    end)
    local room = kR16Max - nMine
    for j = 1, math.min(room, table.getn(cands)) do
        local c = cands[j]
        local f, key = R16Fns(s, c.zone.id, c.i)
        Emit(out, key, kR16Prio, c.zone, kT1BP, c.x, c.z, 1, f)
    end
    s.r16 = { mine = nMine, free = table.getn(cands) }
end

-- ---------------------------------------------------------------------------------------------------------------
-- exports

-- the board's call, about once a second for each zone not theirs: this zone's point jobs, the neighbour jobs it is the
-- source of, and (home) the far jobs
function Jobs(st, A, zone, out)
    if not On(st) or type(zone) ~= 'table' or type(out) ~= 'table' then return end
    if not Zones(st) or not st.brain then return end
    local s = State(st)
    local isHome = zone.home or (s.homeId ~= nil and zone.id == s.homeId)
    -- (contested, dangerous, or run from lately: no new jobs, and it sends nobody on)
    local closed = (not isHome) and Unsafe(st, zone)
    PointJobs(st, A, s, zone, out, isHome, closed)
    -- (round 16, r16Chain: the chain, with the home zone's jobs)
    if isHome and R16On(st) then R16Jobs(st, A, s, out) end
    local plan = s.plan
    if closed or not plan then return end
    for _, e in ipairs(plan.bySrc[zone.id] or {}) do
        local T = ZoneById(st, e.tid)
        if T and not Unsafe(st, T) then
            local f, key = TravelFns(s, e.kind, e.tid)
            Emit(out, key, kPrioNeighbour, zone, e.bp, T.x, T.z, e.want, f)
        end
    end
    if isHome then
        for _, e in ipairs(plan.far) do
            local T = ZoneById(st, e.tid)
            if T and not Unsafe(st, T) then
                local f, key = TravelFns(s, 'far', e.tid)
                Emit(out, key, kPrioFar, zone, kT1BP * e.want, T.x, T.z, e.want, f)
            end
        end
    end
end

-- every economy step (its own rhythm: every kUpdateTicks): who is heading where, part-built extractors, the plan
function Update(st, A)
    if not On(st) or not st.brain then return end
    local zones = Zones(st)
    if not zones then return end
    local s = State(st)
    if s.lastTick and st.tick - s.lastTick < kUpdateTicks then return end
    s.lastTick = st.tick
    local home = HomeZone(st, zones)
    s.homeId = home and home.id or nil
    Tidy(st, A, s)
    Census(st, A, s, home)
    Parts(st, A, s)
    s.plan = Plan(st, A, s, zones, home)
    Status(st, A, s, zones)
end
