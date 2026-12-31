-- Reforged AI, round 7: power just ahead of need (eco/power.lua). Ours, written 2026-12-03 night for this project from
-- the plain-words description archive/ai-plans/m28-clean-room-economy.md (feature 4; energy storage from feature 11;
-- hydrocarbon plants). Nothing here comes from another AI's code. The contract every eco module follows:
-- archive/ai-plans/round-7-build-contract.md.
--
-- Update(st, A), every economy step: the stall memory (the gross energy income at each stall), the cool-down after a
-- big generator, the tier to build, and the flags the other modules read:
--   st.eco.power = { low, stalled, want, wantTech, lastStallGross, coolUntil, stallTick, ... }
-- Jobs(st, A, zone, out), for the job board (eco/board.lua), about once a second for each zone:
--   10  power when gross energy is under ~100/s or the net is negative (a hydro in the zone: two engineers; else one on
--       a T1 generator); only the home zone and zones we own that hold a factory
--   15  power when it is flagged low, stalled in the last 10 s, or (T2/T3) under one current-tech generator: 1-4 engineers
--   60  emergency power when energy is the shortage: build power = the mass income in mass/s, at most 300
--   85  the second power builder (about 10 engineers when rich, fewer otherwise); a new generator beside the first only
--       once two of the current tier stand, else it helps the one under way (finish first)
--   15/85  hydrocarbon plants in any zone we hold or expand into (always taken; not late with power fine and 2+ there)
--   110 energy storage: one once we have T2 extractors and 6 minutes have passed, more with the income
--   125 old power: reclaim our T1 generators once a T2 one stands (T1 and T2 once a T3 one stands), one at a time,
--       only while the net can spare each one
-- Generators go beside factories (adjacency): the commander's beside the land factory, an engineer's beside the air
-- factories, radars and missile defences, then the land factories; else in rings round them, then round the zone.
-- Lua 5.0 (the game's): table.getn, no '#', no '%'. Deterministic: lists sorted by entity id, ties by id.

-- ---------------------------------------------------------------------------------------------------------------
-- the numbers (rounded, from the description; the tuning may change them)

local kStallRatio = 0.05         -- an energy stall: the store under 5% with spending above income
local kRecentStall = 100         -- ticks: "stalled in the last 10 s"
local kNetKeep = 0.7             -- the net's smoothing, per step (a step is 10-20 ticks)
local kT1Max = 230               -- gross E/s: T1 generators below this
local kT2Max = 1100              -- T2 up to this, then the best tier
local kNetFrac = { 0.10, 0.15, 0.20 }    -- more power while the net is under this share of gross, by tier
local kNetFloor = { 0, 150, 500 }        -- ... and under this, by tier
local kStallMul = 1.1            -- more power while gross is under 1.1x the last stall's gross
local kStallMulPile = 1.5        -- ... 1.5x when mass piles up
local kMassPile = 0.6            -- "mass piles up": the mass store over this share
local kOneGen = { 0, 600, 2500 } -- one current-tier generator per army (T2, T3), E/s
local kLowStallMul = 1.05        -- low while gross is not 5% over the last stall's
local kLowFull = 0.95            -- low with a negative net under this energy store
local kLowMassShare = 0.4        -- low when the energy store is under the mass store and the mass store over this
local kSmallGross = 230          -- "small incomes": gross under this
local kSmallMul = 2.5            -- at small incomes, low while the energy store is under 2.5x the mass store's share
local kSmallMin = 0.35           -- ... and at least under 35%
local kSmallCap = 0.9            -- ... never asking more than 90% of store
local kCoolShare = 0.15          -- a big generator: it adds 15% of gross or more than the deficit
local kCoolMin, kCoolMax = 6, 30 -- seconds of cool-down after one
local kCoolDiv = 40              -- cool-down seconds = 6 + its output / 40 (T1 6.5, hydro 8.5, T2 18.5, T3 30)
local kBasicGross = 100          -- priority 10 under this gross
local kBP = { 5, 12.5, 30 }      -- an engineer's build power by tier
local kMoreMax = 4               -- priority 15: at most 4 engineers
local kEmergencyCap = 300        -- priority 60: build power = mass income, at most this
local kEmergencyRatio = 0.1      -- ... when the energy store is under this (or a recent stall)
local kEmergencyPerGen = 4       -- ... a generator under way per 4 engineers' worth
local kSecondEngineers = 10      -- priority 85: about 10 engineers of the tier when rich
local kRichMass = 0.5            -- rich: the mass store over half
local kSecondMinShare = 0.2      -- ... scaled down to a fifth (2 engineers) when poor
local kThirdMassIn = 150         -- a third T3 generator at once: mass income over this,
local kThirdBank = 4000          -- ... this much mass stored,
local kThirdStall = 600          -- ... and a stall in the last 60 s
local kStoreTick = 3600          -- energy storage: one from 6:00 with T2 extractors
local kStore2Tick = 6000         -- more from 10:00, by gross:
local kStoreGross = { 800, 2500, 6000 }  -- the 2nd, 3rd, 4th storage at these gross incomes
local kStoreMax = 4
local kStoreMassMin = 0.1        -- no storage with the mass store under 10%
local kOldT2 = 1                 -- T2 generators that let the T1 ones go
local kOldT3 = 1                 -- T3 generators that let the T1 and T2 ones go
local kOldNoStall = 600          -- no old-power reclaim within 60 s of a stall
local kOldMargin = 0.05          -- the net kept over the reclaimed generator's output: 5% of gross ...
local kOldSafety = 1.5           -- ... plus 1.5x its output
local kHydroDanger = 80          -- a hydro is left where more than this (threat map) stands
local kHydroDangerR = 30
local kLateHydros = 2            -- late with power fine: no more hydros in a zone holding this many of ours
local kHydroNear = 150           -- a hydro outside our base zones takes priority 15 only this near our start (else 85)
local kHydroBadWait = 100        -- ticks a hydro is left after it could not be begun
local kHydroEvery = 30           -- ticks between the hydros' checks
local kMainDanger = 300          -- the home zone is the power zone unless this much danger stands in it
local kMaxAnchors = 6            -- buildings tried for adjacency
local kRingsNear = 3             -- rings round the first anchor
local kRingsZone = 10            -- rings round an outer zone's centre
local kRingsHome = 20            -- rings round our start
local kNoPlaceWait = 100         -- ticks a zone and tier wait after no place was found
local kIdleGrace = 10            -- ticks before an engineer's idleness counts (orders take a tick)
local kHoldGen, kHoldHydro, kHoldStore = 400, 600, 400   -- place reservations, ticks
local kHydroKeep = 3             -- other buildings keep this far (plus half their size) off a hydro point

-- round 9, E1b, the early rule's energy floors (st.L.eco_e1b; off by default: archive/ai-plans/round-9-plan.md section
-- 2). Module fields, not locals (Lua 5.0's 32 upvalues a function). With the flag off nothing below is read.
kE1bFloorTicks = { 1200, 2400, 3000, 3600, 4800 }   -- gross energy income at least: nothing to 2:00, then 250 at 4:00,
kE1bFloors = { 0, 250, 450, 700, 1000 }             --     450 at 5:00, 700 at 6:00, 1,000 at 8:00 (straight lines
                                                    --     between, held after)
kE1bLead = 300            -- the floor read this far ahead (ticks): a generator's walk and build
kE1bGenOut = 20           -- a T1 generator's E/s when none of ours stands to say (the gap's sizing only)
kE1bPerGen = 1            -- under the floor: engineers per generator the gap needs, on the floor job (priority 10) ...
kE1bMaxEngineers = 12     -- ... at most this many (each begins its own while fewer than the gap needs are under way)
kE1bFloorPriority = 10
kE1bFloatRatio = 0.5      -- the float rule: the mass store over this while under the floor ...
kE1bFloatMul = 1.5        -- ... this many times the engineers (and the most)
kE1bHydroPriority = 9     -- under the floor a hydro first: in a base zone or this near our start ...
kE1bHydroReach = 200
kE1bHydroEngineers = 4    -- ... with this many engineers

-- round 10, E1c, the reference line (st.L.eco_e1c; off by default: archive/ai-plans/round-10-plan.md, "Eco (E1c)"; the
-- shortfalls are eco/pace.lua's st.eco.e1c). Module fields, not locals. With the flag off nothing below is read.
kE1cGenOut = { 20, 175, 2500 }   -- a generator's E/s by tier when none of ours of the tier stands to say (sizing only)
kE1cPowerPriority = 85    -- the job for energy behind the reference (the board ranks it by how far behind we are) ...
kE1cPowerMaxEngineers = 6 -- ... one engineer per generator the gap needs, at most this many (and at most a third of
                          --     the engineers on power in all: the board's rule)

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local ZonesMod   -- the zones module (nil: not looked for yet; false: not there)

local function On(st)
    return st and st.L and st.L.eco_power ~= false
end

local function Eid(u)
    return tonumber(u:GetEntityId()) or 0
end

local function ByEid(a, b)
    return a.eid < b.eid
end

local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function Log(st, A, text)
    if A and A.Log then
        A.Log(st, 'power', text)
    else
        LOG(string.format('Reforged eco power army %d: %s', st.index or 0, text))
    end
end

local function DangerAt(st, A, x, z, r)
    if A.Danger then return A.Danger(st, x, z, r) or 0 end
    return 0
end

-- the zone record holding (x, z): zones.lua's ZoneAt, or the nearest zone centre; nil without zones
local function ZoneRecAt(st, x, z)
    local zones = st.eco and st.eco.zones
    if not zones or not zones[1] then return nil end
    if ZonesMod == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/zones.lua')
        ZonesMod = (ok and m) or false
    end
    if ZonesMod then
        local fn = rawget(ZonesMod, 'ZoneAt')
        if fn then
            local ok, zr = pcall(fn, st, x, z)
            if ok and type(zr) == 'table' and zr.id then return zr end
        end
    end
    local best, bestD
    for _, zr in ipairs(zones) do
        if zr.x and zr.z then
            local d = VDist2(x, z, zr.x, zr.z)
            if not bestD or d < bestD then best, bestD = zr, d end
        end
    end
    return best
end

-- a structure's zone id, kept by entity id (structures do not move); 0 without zones
local function ZoneIdOf(st, p, eid, x, z)
    local zid = p.zoneOf[eid]
    if zid then return zid end
    local zr = ZoneRecAt(st, x, z)
    if not zr then return 0 end
    p.zoneOf[eid] = zr.id
    p.zoneOfN = (p.zoneOfN or 0) + 1
    return zr.id
end

-- the nearest of some units to an engineer, ties by entity id
local function Closest(A, units, eng)
    local ex, ez = A.PosOf(eng)
    local best, bestD, bestE
    for _, u in ipairs(units) do
        if not A.Gone(u) then
            local x, z = A.PosOf(u)
            local d = A.Dist(ex, ez, x, z)
            local e = Eid(u)
            if not best or d < bestD or (d == bestD and e < bestE) then best, bestD, bestE = u, d, e end
        end
    end
    return best
end

-- is an engineer free for a power job of a tier (no job, idle, or already on power)? Used while stalling.
local function FreeOfTier(st, A, tier)
    -- (round 15, P4, ecoLive with ecoHold: an engineer running from danger or paused is not free: p4hold2 from 13:00 had its T2
    -- builders running from raids at home while the T2 power job waited and the energy went short)
    local live = st.L and st.L.ecoLive and st.L.ecoHold
    for _, e in ipairs(st.engineers or {}) do
        if not A.Gone(e) and e:GetFractionComplete() >= 1 and (A.Fact(e:GetUnitId()).tech or 1) >= tier
            and not (live and ((e.EcoRunUntil and e.EcoRunUntil > (st.tick or 0)) or e:IsPaused())) then
            local j = e.EcoJob
            if not j or e:IsIdleState() or (type(j.key) == 'string' and string.sub(j.key, 1, 6) == 'power:') then return true end
        end
    end
    return false
end

-- (round 10, E1c) the mass brake on (eco/pace.lua: the store at 0% and stalled 10 s): no new generator; counted
local function E1cBrake(st)
    if not (st.L and st.L.eco_e1c) then return false end
    -- (round 18: eco/grow.lua weighs the energy against the mass itself)
    if st.L.r18Grow then return false end
    local E = st.eco and st.eco.e1c
    return (E and E.brake) and true or false
end

local function E1cHeld(st)
    local E = st.eco and st.eco.e1c
    if E and E.cnt then E.cnt.genHeld = E.cnt.genHeld + 1 end
    return false
end

-- the best generator of a tier this engineer can build: the highest at or under the tier (the list is best first)
local function PickId(st, A, eng, tier)
    local list = A.Choices(st, eng, 'power') or {}
    for _, id in ipairs(list) do
        if (A.Fact(id).tech or 1) <= tier then return id end
    end
    return list[table.getn(list)]
end

-- ---------------------------------------------------------------------------------------------------------------
-- where to build

-- free for building, and not on a hydrocarbon point (A.Free keeps only the mass points clear)
-- (round 23, r23Place) a place nobody could come to is left alone for a while. The own generators close places in: on SCMP_007
-- (b-trf-007-880-n) engineers walked round -36, -38 from home for up to 200 s, seven at once, and energy stood at 1,120 from 11:30
-- to 14:45 with 800 to 1,500 missing: each counted as a generator under way, and the tier-2 ones went to help them
function BadPlace(st, p, x, z)
    for _, b in ipairs(p.badPlaces or {}) do
        if b.till > st.tick and math.abs(b.x - x) < 1 and math.abs(b.z - z) < 1 then return true end
    end
    return false
end

function GiveUp(st, A, eng, w)
    local p = st.eco and st.eco.power
    if not p or not w.till or st.tick < w.till or eng:IsUnitState('Building') then return false end
    local keep = {}
    for _, b in ipairs(p.badPlaces or {}) do if b.till > st.tick then table.insert(keep, b) end end
    table.insert(keep, { x = w.x, z = w.z, till = st.tick + Gn(st, 'plBad') })
    p.badPlaces = keep
    IssueClearCommands({ eng })
    return true
end

local function FreeHere(st, A, p, id, x, z, size)
    if p.badPlaces and BadPlace(st, p, x, z) then return false end
    local keep = size / 2 + kHydroKeep
    for _, h in ipairs(p.hydros or {}) do
        if math.abs(x - h.x) < keep and math.abs(z - h.z) < keep then return false end
    end
    return A.Free(st, id, x, z, size)
end

-- a place touching a building (the adjacency bonus), along its four sides
-- (2026-12-04 night, flag adj: by ai.lua's AdjSpots, so the place lies within the side, where the game gives the bonus
-- (the old offsets reached past a factory's corners), and never on a land factory's way out or in front of one
-- (AdjSkip, AdjInExit; generators on every side of land factories blocked the base's lanes and the next factory's
-- way out: 33 engineers at 10:05 against 45))
local function NextTo(st, A, p, id, size, anchor)
    if A.Gone(anchor) then return nil end
    if st.L and st.L.adj and A.AdjSpots and A.AdjSkip and A.AdjInExit then
        local skip = EntityCategoryContains(categories.FACTORY, anchor) and A.AdjSkip(anchor) or {}
        -- ([r17-2b] r17AdjGuard: none of our land units on the place or within a step of it, ai.lua's R17Clear;
        -- buildings packed round an engineer walled it in. Counted: a place refused, the first of a call)
        local clear, counted = st.L.r17AdjGuard and A.R17Clear, false
        for _, q in ipairs(A.AdjSpots(anchor, id, skip)) do
            if FreeHere(st, A, p, id, q.x, q.z, size) and not A.AdjInExit(st, q.x, q.z, size) then
                if (not clear) or clear(st, q.x, q.z, size) then return q.x, q.z end
                if not counted then st.r17GNext = (st.r17GNext or 0) + 1 counted = true end
            end
        end
        return nil
    end
    local ax, az = A.PosOf(anchor)
    local s = A.Fact(anchor:GetUnitId()).size or 2
    local h = (s + size) / 2
    local half = math.floor(s / 2)
    for k = -half, half, math.max(1, size) do
        for _, off in ipairs({ { h, k }, { -h, k }, { k, h }, { k, -h } }) do
            local x, z = ax + off[1], az + off[2]
            if FreeHere(st, A, p, id, x, z, size) then return x, z end
        end
    end
    return nil
end

-- the nearest free place round (cx, cz), ring by ring (a ring is the building's size and a lane)
local function Ring(st, A, p, id, size, cx, cz, first, last)
    local step = size + 2
    cx, cz = math.floor(cx / 2) * 2, math.floor(cz / 2) * 2
    for ring = first, last do
        for dx = -ring, ring do
            for dz = -ring, ring do
                if math.abs(dx) == ring or math.abs(dz) == ring then
                    local x, z = cx + dx * step, cz + dz * step
                    if FreeHere(st, A, p, id, x, z, size) then return x, z end
                end
            end
        end
    end
    return nil
end

-- the buildings a generator should touch in a zone: the commander's go by the land factories (then air); an
-- engineer's by the air factories, radars and missile defences, then the land factories. Oldest first.
local function Anchors(st, A, p, zid, cmd)
    local land, air, other = {}, {}, {}
    for _, f in ipairs(st.factories or {}) do
        if not A.Gone(f) and f:GetFractionComplete() >= 1 and not EntityCategoryContains(categories.NAVAL, f) then
            local x, z = A.PosOf(f)
            local eid = Eid(f)
            if ZoneIdOf(st, p, eid, x, z) == zid then
                if EntityCategoryContains(categories.AIR, f) then
                    table.insert(air, { u = f, eid = eid })
                else
                    table.insert(land, { u = f, eid = eid })
                end
            end
        end
    end
    if not cmd then
        local cats = {}
        if st.cats and st.cats.radar then table.insert(cats, st.cats.radar) end
        if st.cats and st.cats.tmd then table.insert(cats, st.cats.tmd) end
        for _, cat in ipairs(cats) do
            for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
                if not A.Gone(u) and u:GetFractionComplete() >= 1 then
                    local x, z = A.PosOf(u)
                    local eid = Eid(u)
                    if ZoneIdOf(st, p, eid, x, z) == zid then table.insert(other, { u = u, eid = eid }) end
                end
            end
        end
    end
    table.sort(land, ByEid)
    table.sort(air, ByEid)
    table.sort(other, ByEid)
    local order = cmd and { land, air } or { air, other, land }
    local out = {}
    for _, list in ipairs(order) do
        for _, r in ipairs(list) do table.insert(out, r.u) end
    end
    return out
end

-- (P4, 2026-12-05, flag st.L.ecoPowerAway: the generators away from the side the base is attacked from. The late
-- energy stalls of the development line came from shelled generators (p4hold3-4242-A: 63 to 55 at 18:00) with our T2
-- builders running. The direction: from the centre of their armed units the threat map remembers within kAwayR of our
-- start (mass x health, halved each 30 s unseen) to our start; with too little of it, from the nearest enemy start.
-- A unit vector, or nil)
-- (eco/live.lua's InTheirReach, P3's InReach, loaded at the first ask; false: none)
local LiveReachFn = nil
local function LiveReach()
    if LiveReachFn == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/live.lua')
        LiveReachFn = (ok and m and rawget(m, 'InTheirReach')) or false
    end
    return LiveReachFn or nil
end

local function AwayDir(st)
    local hx, hz = st.x or 0, st.z or 0
    local T = st.cmd and st.cmd.T
    local sw, sx, sz = 0, 0, 0
    if T then
        local tick = GetGameTick()
        for _, id in T.order do
            local m = T.mem[id]
            local v = m.land or m.guns
            if v and not m.scout and m.stats and m.stats.dps > 0 then
                local dx, dz = m.x - hx, m.z - hz
                if dx * dx + dz * dz <= 250 * 250 then
                    local w = v * (m.hp or 1)
                    if m.mobile and m.tick < tick then w = w * math.pow(0.5, (tick - m.tick) / 300) end
                    sw, sx, sz = sw + w, sx + w * m.x, sz + w * m.z
                end
            end
        end
    end
    local cx, cz
    if sw >= 100 then
        cx, cz = sx / sw, sz / sw
    else
        local e = st.enemies and st.enemies[1]
        if not e then return nil end
        cx, cz = e.x, e.z
    end
    local dx, dz = hx - cx, hz - cz
    local d = math.sqrt(dx * dx + dz * dz)
    if d < 1 then return nil end
    return dx / d, dz / d
end

-- a place for a generator in a zone: beside an anchor, else rings round the first anchor, else round the zone
local function PlaceGen(st, A, p, eng, id, zone)
    local size = A.Fact(id).size or 2
    local cmd = A.Fact(eng:GetUnitId()).command
    local anchors = Anchors(st, A, p, zone.id, cmd)
    -- (ecoPowerAway: the anchors on the far side of our start first, those well on the near side left out; the rings
    -- round a point 30 behind our start)
    local ax, az = nil, nil
    if st.L.ecoPowerAway and zone.home then ax, az = AwayDir(st) end
    if ax then
        local hx, hz = st.x or 0, st.z or 0
        local keep = {}
        for _, a in ipairs(anchors) do
            if not A.Gone(a) then
                local x, z = A.PosOf(a)
                local pr = (x - hx) * ax + (z - hz) * az
                if pr >= -10 then table.insert(keep, { u = a, pr = pr, eid = Eid(a) }) end
            end
        end
        table.sort(keep, function(a, b)
            if a.pr ~= b.pr then return a.pr > b.pr end
            return a.eid < b.eid
        end)
        anchors = {}
        for _, r in ipairs(keep) do table.insert(anchors, r.u) end
        p.awayN = (p.awayN or 0) + 1
    end
    -- (P4, with ecoLive: no new generator inside their remembered artillery or missile reach outside our cover, P3's
    -- InReach; a place in reach is passed over, and the rings go round a point 30 behind our start, away from the attack)
    local reach = st.L.ecoLive and LiveReach()
    local function Ok(x, z) return not (reach and reach(st, x, z)) end
    for i, a in ipairs(anchors) do
        if i > kMaxAnchors then break end
        local x, z = NextTo(st, A, p, id, size, a)
        if x and Ok(x, z) then return x, z end
    end
    if reach and not ax and zone.home then
        local bx, bz = AwayDir(st)
        if bx then ax, az = bx, bz end
    end
    local x, z
    if anchors[1] and not A.Gone(anchors[1]) then
        local cx, cz = A.PosOf(anchors[1])
        x, z = Ring(st, A, p, id, size, cx, cz, 1, kRingsNear)
        if x and Ok(x, z) then return x, z end
    end
    if zone.home and ax then
        x, z = Ring(st, A, p, id, size, (st.x or 0) + 30 * ax, (st.z or 0) + 30 * az, 1, kRingsHome)
    elseif zone.home then
        x, z = Ring(st, A, p, id, size, st.x, st.z, 1, kRingsHome)
    elseif zone.x and zone.z then
        x, z = Ring(st, A, p, id, size, zone.x, zone.z, 1, kRingsZone)
    end
    return x, z
end

-- ---------------------------------------------------------------------------------------------------------------
-- the jobs' Start and Done

-- the engineer is finished with its power job: the structure stands complete, its target is gone or done, the builder
-- it helps has moved on, or it is idle
local function JobDone(st, A, eng)
    if A.Gone(eng) then return true end
    local w = eng.EcoPower
    if not w then return true end
    local tick = st.tick or GetGameTick()
    if w.mode == 'repair' or w.mode == 'reclaim' then
        if A.Gone(w.target) then return true end
        if w.mode == 'repair' and w.target:GetFractionComplete() >= 1 then return true end
    elseif w.mode == 'assist' then
        local b = w.target
        if A.Gone(b) then return true end
        local bw = b.EcoPower
        if not bw or bw.mode ~= 'build' or bw.key ~= w.key or b.ReforgedJob ~= bw.job then return true end
        if b.EcoJob and b.EcoJob.key ~= bw.key then return true end
        if tick - bw.tick > kIdleGrace and b:IsIdleState() then return true end
    elseif w.mode == 'build' then
        if tick - w.tick > kIdleGrace then
            local there = st.brain:GetUnitsAroundPoint(categories.STRUCTURE, A.Ground(w.x, w.z), 1.5, 'Ally') or {}
            for _, u in there do
                if not A.Gone(u) and u:GetUnitId() == w.id and u:GetFractionComplete() >= 1 then return true end
            end
            if w.till and GiveUp(st, A, eng, w) then return true end
        end
    end
    if tick - w.tick > kIdleGrace and eng:IsIdleState() then return true end
    return false
end

-- help a part-built structure (repair continues its building) or a builder (guard: assist its build)
local function Help(st, A, eng, key, mode, target)
    IssueClearCommands({ eng })
    if mode == 'repair' then
        IssueRepair({ eng }, target)
    else
        IssueGuard({ eng }, target)
    end
    -- (a new job for ai.lua's books: an old reservation of this engineer no longer counts as under way)
    eng.ReforgedJob = { kind = 'help', tick = st.tick }
    eng.EcoPower = { key = key, mode = mode, target = target, tick = st.tick }
    return true
end

-- an engineer of ours ordered to build a generator for one of our jobs and still on it: in a zone (generators), or on
-- one hydro job (hydroKey)
local function IsBuilder(st, e, zid, hydroKey)
    local w = e.EcoPower
    if not w or w.mode ~= 'build' then return false end
    if hydroKey then
        if w.key ~= hydroKey then return false end
    elseif w.hydro or w.store or w.zid ~= zid then
        return false
    end
    if e.ReforgedJob ~= w.job then return false end
    if e.EcoJob and e.EcoJob.key ~= w.key then return false end
    if (st.tick or 0) - w.tick > kIdleGrace and e:IsIdleState() then return false end
    return true
end

local function Builders(st, A, eng, zid, hydroKey)
    local out = {}
    for _, e in ipairs(st.engineers or {}) do
        if e ~= eng and not A.Gone(e) and IsBuilder(st, e, zid, hydroKey) then table.insert(out, e) end
    end
    return out
end

-- a generator job: finish first (help a part-built generator in the zone, or a builder of ours on the way to one) while
-- `cap` or more are under way there; else a new one of the tier, beside a factory
local function R18No(p, why)
    p.r18No = p.r18No or {}
    p.r18No[why] = (p.r18No[why] or 0) + 1
    return false
end

local function StartGen(st, A, eng, job, tier, cap)
    if A.Gone(eng) then return false end
    local p = st.eco and st.eco.power
    if not p then return false end
    local zone = job.zone
    local zid = zone.id
    local zi = p.byZone[zid]
    local parts = {}
    if zi then
        for _, r in ipairs(zi.partial) do
            if not A.Gone(r.u) and r.u:GetFractionComplete() < 1 and not (st.L.r23Place and r.tier < tier) then table.insert(parts, r.u) end
        end
    end
    local builders = Builders(st, A, eng, zid, nil)
    -- (round 23, r23Place: small ones, begun or on the way, take no place of a big one)
    if st.L.r23Place and tier >= 2 then
        local big = {}
        for _, b in ipairs(builders) do if (A.Fact(b.EcoPower.id).tech or 1) >= tier then table.insert(big, b) end end
        builders = big
    end
    local underway = math.max(table.getn(parts), table.getn(builders))
    -- (round 10, E1c: under the mass brake no new generator, only a hand on one under way)
    local brake = E1cBrake(st)
    if underway >= cap or brake then
        local u = Closest(A, parts, eng)
        if u then return Help(st, A, eng, job.key, 'repair', u) end
        local b = Closest(A, builders, eng)
        if b then return Help(st, A, eng, job.key, 'assist', b) end
        if brake then return E1cHeld(st) end
    end
    local npKey = zid .. ':' .. tier
    if (p.noPlace[npKey] or 0) > st.tick then return R18No(p, 'noplace-wait') end
    local id = PickId(st, A, eng, tier)
    if not id then return R18No(p, 'noid') end
    local x, z = PlaceGen(st, A, p, eng, id, zone)
    if not x then
        p.noPlace[npKey] = st.tick + kNoPlaceWait
        p.noPlaceN = (p.noPlaceN or 0) + 1
        return R18No(p, 'noplace')
    end
    if not A.Build(st, eng, 'power', id, x, z, kHoldGen) then return R18No(p, 'build') end
    eng.EcoPower = { key = job.key, mode = 'build', x = x, z = z, id = id, tick = st.tick, zid = zid, job = eng.ReforgedJob }
    if st.L.r23Place then
        local ex, ez = A.PosOf(eng)
        eng.EcoPower.till = st.tick + Gn(st, 'plWait') + 10 * A.Dist(ex, ez, x, z) / Gn(st, 'plSpeed')
    end
    p.started = (p.started or 0) + 1
    return true
end

-- (round 23, r23Energy) hands on a tier-2 or tier-3 generator under way, of any tier: one generator at a time, the one nearest its end
function Gn(st, name) return import('/moho64ui/reforged/eco/grow.lua').N(st, name) end

function BigPart(A, zi)
    local best, bestF
    for _, r in ipairs((zi and zi.partial) or {}) do
        if r.tier >= 2 and not A.Gone(r.u) then
            local f = r.u:GetFractionComplete()
            if f < 1 and (not best or f > bestF) then best, bestF = r.u, f end
        end
    end
    return best
end

function StartHelp(st, A, eng, job)
    local p = st.eco and st.eco.power
    if A.Gone(eng) or not p then return false end
    local u = BigPart(A, p.byZone[job.zone.id])
    if not u then return false end
    return Help(st, A, eng, job.key, 'repair', u)
end

function HelpJob(zone, n, x, z)
    local job = { key = 'power:' .. zone.id .. ':help', priority = 13, zone = zone, bp = n * kBP[1], minTech = 1,
        x = x, z = z, maxEngineers = n, Done = JobDone }
    job.Start = function(st, A, eng) return StartHelp(st, A, eng, job) end
    return job
end

-- the number of generators of the tier to have under way at once: those that are, and what is still missing (small ones under
-- way come on top as the second number where StartGen counts them all, without r23Place)
function GensNow(p, A, zone, tier, net, out)
    local same, small = 0, 0
    local zi = p.byZone[zone.id]
    for _, r in ipairs((zi and zi.partial) or {}) do
        if not A.Gone(r.u) then if r.tier == tier then same = same + 1 else small = small + 1 end end
    end
    return same + math.ceil(math.max(0, net) / out), small
end

-- a hydro job: help our part-built plant there, or the engineer already sent; else begin it
local function StartHydro(st, A, eng, job, h)
    if A.Gone(eng) then return false end
    local p = st.eco and st.eco.power
    if not p then return false end
    if h.unit and not A.Gone(h.unit) and h.unit:GetFractionComplete() < 1 then
        return Help(st, A, eng, job.key, 'repair', h.unit)
    end
    local b = Closest(A, Builders(st, A, eng, nil, job.key), eng)
    if b then return Help(st, A, eng, job.key, 'assist', b) end
    -- (round 10, E1c: under the mass brake no new plant)
    if E1cBrake(st) then return E1cHeld(st) end
    local id = A.Best(st, eng, 'hydro')
    if not id then return false end
    if not A.Free(st, id, h.x, h.z, 1) then
        h.badUntil = st.tick + kHydroBadWait
        return false
    end
    if not A.Build(st, eng, 'power', id, h.x, h.z, kHoldHydro) then return false end
    eng.EcoPower = { key = job.key, mode = 'build', x = h.x, z = h.z, id = id, tick = st.tick, zid = h.zid, hydro = true, job = eng.ReforgedJob }
    p.started = (p.started or 0) + 1
    return true
end

-- energy storage: finish a part-built one first; else beside our biggest generators in the zone, else round the job
local function StartStore(st, A, eng, job)
    if A.Gone(eng) then return false end
    local p = st.eco and st.eco.power
    if not p then return false end
    local u = Closest(A, p.storeParts or {}, eng)
    if u and u:GetFractionComplete() < 1 then return Help(st, A, eng, job.key, 'repair', u) end
    local id = A.Best(st, eng, 'estorage')
    if not id then return false end
    local size = A.Fact(id).size or 2
    local x, z
    local zi = p.byZone[job.zone.id]
    if zi then
        local gens = {}
        for _, r in ipairs(zi.gens) do table.insert(gens, r) end
        table.sort(gens, function(a, b)
            if a.tier ~= b.tier then return a.tier > b.tier end
            return a.eid < b.eid
        end)
        for i, r in ipairs(gens) do
            if i > kMaxAnchors then break end
            x, z = NextTo(st, A, p, id, size, r.u)
            if x then break end
        end
    end
    if not x then x, z = Ring(st, A, p, id, size, job.x, job.z, 1, kRingsZone) end
    if not x then return false end
    if not A.Build(st, eng, 'estorage', id, x, z, kHoldStore) then return false end
    eng.EcoPower = { key = job.key, mode = 'build', x = x, z = z, id = id, tick = st.tick, zid = job.zone.id, store = true, job = eng.ReforgedJob }
    return true
end

-- may this old generator go: power fine, and the net keeps a margin without it
local function OldOk(p, r)
    return (p.netAvg or 0) - kOldMargin * (p.gross or 0) > r.out * kOldSafety
end

-- old power: reclaim the nearest of the lowest-tier old generators in the zone
local function StartOld(st, A, eng, job)
    if A.Gone(eng) then return false end
    local p = st.eco and st.eco.power
    if not p or (p.oldMax or 0) < 1 then return false end
    local zi = p.byZone[job.zone.id]
    if not zi then return false end
    local lowest = 9
    for _, r in ipairs(zi.gens) do
        if r.tier <= p.oldMax and r.tier < lowest and not A.Gone(r.u) and OldOk(p, r) then lowest = r.tier end
    end
    local cands = {}
    for _, r in ipairs(zi.gens) do
        if r.tier == lowest and not A.Gone(r.u) and OldOk(p, r) then table.insert(cands, r.u) end
    end
    local u = Closest(A, cands, eng)
    if not u then return false end
    IssueClearCommands({ eng })
    IssueReclaim({ eng }, u)
    eng.ReforgedJob = { kind = 'help', tick = st.tick }
    eng.EcoPower = { key = job.key, mode = 'reclaim', target = u, tick = st.tick }
    p.reclaimed = (p.reclaimed or 0) + 1
    return true
end

-- the job records (made by functions so each Start keeps its own job)
local function GenJob(zone, kind, pri, tier, minTech, bp, maxEng, cap, x, z)
    local job = { key = 'power:' .. zone.id .. ':' .. kind, priority = pri, zone = zone, bp = bp, minTech = minTech,
        x = x, z = z, maxEngineers = maxEng, Done = JobDone }
    job.Start = function(st, A, eng) return StartGen(st, A, eng, job, tier, cap) end
    return job
end

-- (n: the engineers it takes, 2 when nil)
local function HydroJob(zone, h, pri, n)
    n = n or 2
    local job = { key = 'power:' .. zone.id .. ':hydro:' .. h.key, priority = pri, zone = zone, bp = n * kBP[1], minTech = 1,
        x = h.x, z = h.z, maxEngineers = n, Done = JobDone }
    job.Start = function(st, A, eng) return StartHydro(st, A, eng, job, h) end
    return job
end

local function StoreJob(zone, x, z)
    local job = { key = 'power:' .. zone.id .. ':estore', priority = 110, zone = zone, bp = kBP[1], minTech = 1,
        x = x, z = z, maxEngineers = 1, Done = JobDone }
    job.Start = function(st, A, eng) return StartStore(st, A, eng, job) end
    return job
end

local function OldJob(zone, x, z)
    local job = { key = 'power:' .. zone.id .. ':old', priority = 125, zone = zone, bp = kBP[1], minTech = 1,
        x = x, z = z, maxEngineers = 1, Done = JobDone }
    job.Start = function(st, A, eng) return StartOld(st, A, eng, job) end
    return job
end

-- ---------------------------------------------------------------------------------------------------------------
-- the census of our generators (every step)

local function NewZoneInfo()
    return { c = { 0, 0, 0 }, hydro = 0, gens = {}, partial = {}, factories = 0 }
end

local function Census(st, A, p, tick)
    local byZone = {}
    local count = { 0, 0, 0 }
    local hydros = 0
    local known = {}
    local ourHydros = {}
    local units = {}
    for _, u in (st.brain:GetListOfUnits(p.cat, false) or {}) do
        if not A.Gone(u) then table.insert(units, { u = u, eid = Eid(u) }) end
    end
    table.sort(units, ByEid)
    for _, r in ipairs(units) do
        local u = r.u
        r.x, r.z = A.PosOf(u)
        r.zid = ZoneIdOf(st, p, r.eid, r.x, r.z)
        local zi = byZone[r.zid]
        if not zi then
            zi = NewZoneInfo()
            byZone[r.zid] = zi
        end
        local f = A.Fact(u:GetUnitId())
        r.tier = Clamp(f.tech or 1, 1, 3)
        r.out = f.energy or 0
        r.hydro = EntityCategoryContains(categories.HYDROCARBON, u)
        if r.hydro then table.insert(ourHydros, r) end
        if u:GetFractionComplete() >= 1 then
            known[r.eid] = true
            -- (finished since the last step: a big one, 15% of gross or more than the deficit, cools the wants for
            -- 6 to 30 s by its size, so the store refills before more is begun)
            if p.known and not p.known[r.eid] then
                if r.out >= kCoolShare * (p.prevGross or 0) or ((p.prevDeficit or 0) > 0 and r.out > p.prevDeficit) then
                    local untilTick = tick + math.floor(Clamp(kCoolMin + r.out / kCoolDiv, kCoolMin, kCoolMax) * 10)
                    if untilTick > p.coolUntil then p.coolUntil = untilTick end
                    p.cools = p.cools + 1
                end
            end
            if r.hydro then
                zi.hydro = zi.hydro + 1
                hydros = hydros + 1
            else
                count[r.tier] = count[r.tier] + 1
                zi.c[r.tier] = zi.c[r.tier] + 1
                table.insert(zi.gens, r)
            end
        elseif not r.hydro then
            table.insert(zi.partial, r)
        end
    end
    p.known = known
    -- the factories by zone (a base zone holds one), and each zone's oldest as the place its jobs stand
    for _, f in ipairs(st.factories or {}) do
        if not A.Gone(f) then
            local x, z = A.PosOf(f)
            local eid = Eid(f)
            local zid = ZoneIdOf(st, p, eid, x, z)
            local zi = byZone[zid]
            if not zi then
                zi = NewZoneInfo()
                byZone[zid] = zi
            end
            zi.factories = zi.factories + 1
            if not zi.aeid or eid < zi.aeid then zi.aeid, zi.ax, zi.az = eid, x, z end
        end
    end
    p.byZone, p.count, p.hydroCount, p.ourHydros = byZone, count, hydros, ourHydros
end

-- the map's hydrocarbon points: their zones, and whether each is ours, part-built, taken or free (every 3 s)
local function Hydros(st, A, p, tick)
    if not p.hydros then
        p.hydros = {}
        local spots = A.Spots and A.Spots()
        for i, s in ipairs((spots and spots.hydro) or {}) do
            local x, z = s.x or s[1], s.z or s[2]
            if x and z then table.insert(p.hydros, { key = i, x = x, z = z, state = 'free', badUntil = 0 }) end
        end
    end
    if tick - (p.hydroTick or -9999) < kHydroEvery then return end
    p.hydroTick = tick
    local of = {}
    for _, h in ipairs(p.hydros) do
        if not h.zid then
            local zr = ZoneRecAt(st, h.x, h.z)
            if zr then h.zid = zr.id end
        end
        h.unit = nil
        for _, r in ipairs(p.ourHydros or {}) do
            if math.abs(r.x - h.x) < 3 and math.abs(r.z - h.z) < 3 and not A.Gone(r.u) then
                h.unit = r.u
                break
            end
        end
        if h.unit then
            h.state = (h.unit:GetFractionComplete() >= 1) and 'ours' or 'partial'
        else
            local pos = A.Ground(h.x, h.z)
            if (st.brain:GetNumUnitsAroundPoint(categories.HYDROCARBON, pos, 3, 'Ally') or 0) > 0
                or (st.brain:GetNumUnitsAroundPoint(categories.HYDROCARBON, pos, 3, 'Enemy') or 0) > 0 then
                h.state = 'taken'
            else
                h.state = 'free'
            end
        end
        if h.zid then
            if not of[h.zid] then of[h.zid] = {} end
            table.insert(of[h.zid], h)
        end
    end
    p.hydrosOf = of
end

-- the zone the army-wide power jobs go to: home, unless it is lost or under attack; then the nearest base zone we own
local function MainZone(st, p)
    p.mainZone = nil
    local zones = st.eco.zones
    if not zones or not zones[1] then return end
    local home
    for _, z in ipairs(zones) do
        if z.home then
            home = z
            break
        end
    end
    if not home and st.x and st.z then home = ZoneRecAt(st, st.x, st.z) end
    if home and home.ownership ~= 'theirs' and (home.danger or 0) <= kMainDanger then
        p.mainZone = home.id
        return
    end
    for _, z in ipairs(zones) do
        local zi = p.byZone[z.id]
        if z.ownership == 'ours' and zi and zi.factories > 0 and (z.danger or 0) <= kMainDanger then
            p.mainZone = z.id
            return
        end
    end
    if home and home.ownership ~= 'theirs' then p.mainZone = home.id end
end

-- old power: the tiers that may go, and the first zone (nearest home) holding one that the net can spare
local function OldZone(st, p, tick)
    p.oldZone, p.oldMax = nil, 0
    if p.count[3] >= kOldT3 then
        p.oldMax = 2
    elseif p.count[2] >= kOldT2 then
        p.oldMax = 1
    else
        return
    end
    -- (round 22, r22Cap: at the unit limit the tier-1 ones go while a new one is still wanted, on a full store and a fifth of
    -- the income spare: 29 of them held a ninth of 250 places to 40:00, the new tier-3 one found none, xc4_c250r)
    if st.L.r22Cap and p.want and not p.low and (st.energyRatio or 0) >= 0.9 and (p.netAvg or 0) > 0.2 * (p.gross or 0)
        and import('/moho64ui/reforged/eco/cap.lua').Full(st) then
        p.oldMax = 1
    elseif p.want then
        return
    end
    if p.low or (p.stallTick and tick - p.stallTick <= kOldNoStall) then return end
    local zones = st.eco.zones
    if not zones then return end
    for _, z in ipairs(zones) do
        local zi = p.byZone[z.id]
        if zi and z.ownership ~= 'theirs' then
            for _, r in ipairs(zi.gens) do
                if r.tier <= p.oldMax and OldOk(p, r) then
                    p.oldZone, p.oldX, p.oldZ = z.id, r.x, r.z
                    return
                end
            end
        end
    end
end

-- the tier, "want more power" and "low" (kept apart from Update: Lua 5.0 allows a function 32 upvalues)
local function Flags(st, A, p, tick, gross, er, mr, stalled, recent)
    -- the tier: T1 under ~230 E/s, T2 to ~1100, then the best; never above our best engineer; one lower while
    -- stalling when no engineer of the tier is free
    local avail = Clamp(st.topEngineer or 0, 1, 3)
    local base = 3
    if gross < kT1Max then base = 1 elseif gross < kT2Max then base = 2 end
    if base > avail then base = avail end
    local tech = base
    if recent and tech > 1 and not FreeOfTier(st, A, tech) then tech = tech - 1 end
    -- (round 15 E, P4: with the live calculator after the hand-over, one tier lower whenever no engineer of the tier is
    -- free: p4e1-1-A wanted T3 from 17:00 with 3 T3 builders busy and 8 T2 ones idle)
    if st.L.ecoLive and not (st.eco.plan and st.eco.plan.active) and tech > 1 and not FreeOfTier(st, A, tech) then tech = tech - 1 end
    -- (and tier 1 on an energy store under a quarter: a T2 generator asks 12,000 energy and crawls in a shortage;
    -- p4e2-3-A started 39 generators from 10:00 to 17:00 at 0 to 40% and none of tier 2 was ever finished)
    if st.L.ecoLive and not (st.eco.plan and st.eco.plan.active) and er < 0.25 then tech = 1 end
    -- (round 18: a tier-2 generator is cheaper for its energy in mass (2.4 to 3.75) and in energy (24 to 37): from the first
    -- engineers who can build one, whatever the income)
    if st.L.r18Grow and st.eco.grow and not (st.eco.plan and st.eco.plan.active) then
        local L = st.eco.live
        local n = (L and L.engTier) or { 0, 0, 0 }
        tech = 1
        if n[2] + n[3] >= 2 then tech = 2 end
        if n[3] >= 3 and gross >= kR18T3From then tech = 3 end
        base = tech
    end
    p.baseTech, p.wantTech = base, tech

    -- want more power: a thin net, gross not clearly over the last stall's, (T2/T3) under one generator of the tier
    local pile = mr >= kMassPile
    local want = p.netAvg < math.max(kNetFrac[base] * gross, kNetFloor[base])
    if p.lastStallGross > 0 and gross < p.lastStallGross * (pile and kStallMulPile or kStallMul) then want = true end
    if base >= 2 and gross < kOneGen[base] then want = true end
    -- (the integrator, round 7's first test: mass sat at 100% from 4:00 to 10:00 with power at 140-360 E/s and the want
    -- off, the last stall's gross being 80: mass piling up is power we can afford and are short of. Literal numbers:
    -- one more module-level local would put the step over Lua 5.0's 32 upvalues)
    if pile and (p.netAvg < 0.3 * gross or er < 0.8) then want = true end

    -- low: a negative net under a full store, a stall, energy stored under mass stored (mass over 40%), gross not 5%
    -- over the last stall's, or at small incomes an energy store under 2.5x the mass store's share (at least 35%)
    local low = stalled
    if p.netAvg < 0 and er < kLowFull then low = true end
    if er < mr and mr > kLowMassShare then low = true end
    if p.lastStallGross > 0 and gross < p.lastStallGross * kLowStallMul then low = true end
    if gross < kSmallGross and er < math.min(kSmallCap, math.max(kSmallMin, kSmallMul * mr)) then low = true end

    -- (round 15 E, P4: with the live calculator after the hand-over, energy ahead of the upgrades: the forecast's
    -- shortage over 90 s with everything under way, or the upgrades it refused for energy, want power; within 30 s, low)
    local live = st.L.ecoLive and not (st.eco.plan and st.eco.plan.active) and st.eco.live
    p.liveWant = false
    -- (round 18: the energy the upgrades to come will ask, eco/grow.lua: p.growGap is what is still to be begun)
    p.growGap = nil
    if st.L.r18Grow and st.eco.grow and st.eco.grow.wantNet and not (st.eco.plan and st.eco.plan.active) then
        p.growGap = st.eco.grow.wantNet
        -- (round 23, r23Energy: with engineers who can build a big one the job stays until it stands, what is under way in the
        -- gap: it went as soon as one was begun, and one to three engineers built a tier-2 generator alone for 2 to 4 minutes)
        p.growNet = p.growGap
        if st.L.r23Energy and tech >= 2 and gross >= Gn(st, 'eKeep') then p.growGap = st.eco.grow.want end
        -- (the commander's hydro is on its way in the opening: its 100 count)
        local o = st.eco.opening
        if tick < 2100 and o and not o.done and o.hydro and (p.hydroCount or 0) == 0 then p.growGap = 0 end
        live = nil
        want = p.growGap > 0
    end
    if live and (live.energyWant or 0) > 0 then
        want = true
        if live.energySoon then low = true end
        -- (and the priority-15 generator job while the store is under 90%, or (with ecoHold) at once when the want is over 15% of the
        -- gross: p4hold3-4242-A wanted +573 at 15:07 on a full store, began nothing until the store fell, and from
        -- 16:00 the base was shelled and its builders ran: energy 0% at 19:00 with the mass store at 91%)
        if er < 0.9 or (st.L.ecoHold and (live.energyWant or 0) > 0.15 * gross) then p.liveWant = true end
    end

    -- the cool-down: power is fine while a big generator's output fills the store
    p.cooling = tick < p.coolUntil and not p.growGap
    if p.cooling then low, want = false, false end
    p.low, p.want = low, want
end

-- energy storage: how many stand (and which are part-built), and how many we want: one once we have T2 extractors and
-- 6 minutes have passed, more from 10 minutes by gross (sized for the commander's overcharge)
local function Storage(st, A, p, tick, gross)
    p.t2mex = false
    for _, m in ipairs(st.mexes or {}) do
        if not A.Gone(m) and m:GetFractionComplete() >= 1 and (A.Fact(m:GetUnitId()).tech or 1) >= 2 then
            p.t2mex = true
            break
        end
    end
    p.storeCount, p.storeParts = 0, {}
    if st.cats and st.cats.estorage then
        for _, u in (st.brain:GetListOfUnits(st.cats.estorage, false) or {}) do
            if not A.Gone(u) then
                p.storeCount = p.storeCount + 1
                if u:GetFractionComplete() < 1 then table.insert(p.storeParts, u) end
            end
        end
    end
    local want = 0
    if p.t2mex and tick >= kStoreTick then
        want = 1
        if tick >= kStore2Tick then
            for i, g in ipairs(kStoreGross) do
                if gross >= g then want = 1 + i end
            end
        end
        if want > kStoreMax then want = kStoreMax end
    end
    p.storeWant = want
end

-- a zone's hydro jobs, always taken: priority 10 in a base zone short of power, 15 when power is low or wanted (in a
-- base zone or near home), else 85; none in an outer zone with enemy forces, none late with power fine where 2+ of
-- ours stand. True when a hydro took the priority-10 slot.
local function HydroJobs(st, A, p, zone, zi, tick, home, base, basic, recent, out)
    local unsafe = (not home) and (zone.enemyCombat or zone.ownership == 'contested' or zone.pathable == false)
    if unsafe then return false end
    if (p.gross or 0) >= kT2Max and not p.low and not p.want and zi ~= nil and zi.hydro >= kLateHydros then return false end
    local took = false
    -- (round 9, E1b: under the energy floor)
    local e1b = st.L.eco_e1b and p.e1bUnder
    -- (round 23, r23Open: with a hydro near home none far off in the first minutes: the walk is long and it draws the opening's store)
    local far = st.L.r23Open and st.eco.opening and st.eco.opening.hydro and tick < Gn(st, 'opFarFrom') and Gn(st, 'opFar') or nil
    for _, h in ipairs(p.hydrosOf[zone.id] or {}) do
        if (h.state == 'free' or h.state == 'partial') and h.badUntil <= tick
            and DangerAt(st, A, h.x, h.z, kHydroDangerR) <= kHydroDanger then
            local pri, n = 85, nil
            local d = A.Dist(h.x, h.z, st.x, st.z)
            if far and d > far then
                pri = nil
            elseif basic then
                pri = 10
                took = true
            elseif (p.low or p.want or recent) and (base or d <= kHydroNear) then
                pri = 15
            end
            -- (E1b: a hydro first, ahead of the floor's generators, with more hands)
            if e1b and pri and (base or d <= kE1bHydroReach) then
                if kE1bHydroPriority < pri then pri = kE1bHydroPriority end
                n = kE1bHydroEngineers
            end
            if pri then table.insert(out, HydroJob(zone, h, pri, n)) end
        end
    end
    return took
end

-- the army-wide power jobs, in the main zone: 15, 60, 85 (not while cooling down) and 110
kR18Out = { 20, 500, 2500 }   -- (round 18: a generator's output by tier, how many at once, the engineers on each)
kR18Gens = { 10, 6, 3 }
kR18Eng = { 1, 3, 4 }
kR18T3From = 3000
kR18Ask = 0.4
kR18Draw = { 30, 300, 900 }
local function MainJobs(st, A, p, zone, tick, recent, ax, az, out)
    local tier = p.wantTech or 1
    local bp1 = kBP[tier]
    local gross, net = p.gross or 0, p.netAvg or 0
    local er, mr = st.energyRatio or 1, st.massRatio or 0
    if not p.cooling then
        -- 15: low, a recent stall, or under one generator of the tier: 1 to 4 engineers, one generator at a time
        if p.growGap then
            -- (round 18: as many generators at once as are missing; T1 ones by an engineer each)
            local gap = p.growGap
            -- (a generator asks energy itself while it is built, 30 a second at a T1 engineer's hand, 24 for each of a
            -- tier-2 one's output: 20 engineers on them at 6:00 asked 600 on an income of 220 and stalled everything. What
            -- the builds may ask: a share of the income and of the store)
            local G = st.eco.grow
            -- (mass piling up while the energy is short: generators first, a tier-2 one gives back its 12,000 in 24 s)
            local ask = G.K and G.K.powerAsk or kR18Ask
            if mr > 0.6 and er < 0.6 then ask = math.max(ask, G.K and G.K.powerRich or 0.8) end
            local may = ask * gross + math.max(0, er - 0.15) * ((G.b and G.b.ce) or 4000) / 25
            -- (a tier-3 one asks 57,600 energy: one or two of them on a store that has some, and tier-2 ones beside them)
            if tier >= 3 then
                -- (round 23, r23Energy: those under way, and new ones by what is still missing)
                if st.L.r23Energy then
                    local net = p.growNet or 0
                    local on = GensNow(p, A, zone, 3, 0, kR18Out[3])
                    local new = net > 0 and math.max(on > 0 and 0 or 1, math.floor(net / kR18Out[3])) or 0
                    if er < 0.35 then new = 0 end
                    local g3 = math.min(kR18Gens[3], on + new)
                    if g3 > 0 then table.insert(out, GenJob(zone, 'big', 16, 3, 3, g3 * kR18Eng[3] * kBP[3], g3 * kR18Eng[3], g3, ax, az)) end
                    gap = math.max(0, net - 0.5 * new * kR18Out[3])
                elseif er >= 0.35 and (gap > 0 or not (st.isle and st.isle.on)) then   -- (round 22, isle.lua: with nothing missing none:
                    -- one was always begun, 1,219 at 46:00 grew to 29,187 at 59:00 with 7,700 asked, ten of 3,240 mass each on an income
                    -- of 122, xbc_d1_32_2601. The same on maps with a land way: left)
                    local g3 = math.min(kR18Gens[3], math.max(1, math.floor(gap / kR18Out[3])))
                    table.insert(out, GenJob(zone, 'big', 16, 3, 3, g3 * kR18Eng[3] * kBP[3], g3 * kR18Eng[3], g3, ax, az))
                    gap = gap - 0.5 * g3 * kR18Out[3]
                end
                tier, bp1 = 2, kBP[2]
            end
            local gens, small, big = math.ceil(gap / (kR18Out[tier] or 20)), 0, nil
            if st.L.r23Energy then
                if (p.wantTech or 1) >= 2 then gens, small = GensNow(p, A, zone, 2, p.wantTech >= 3 and gap or p.growNet or 0, kR18Out[2]) end
                if st.L.r23Place then small = 0 end
                big = BigPart(A, p.byZone[zone.id])
                if big then table.insert(out, HelpJob(zone, Gn(st, er < Gn(st, 'eHelpDry') and 'eHelpLow' or 'eHelp'), ax, az)) end
            end
            -- (round 54, r54Full; off) none of the small ones while the store is full and the mass is what is short: on small maps the store
            -- stood at 95 to 100 % from 5:00 on (2026-12-31) and four more were built for 300 mass, five tanks' worth
            if st.L.r54Full and tier == 1 and er >= 0.9 and mr < 0.5 and net >= 0 then gens = 0 end
            if gens > 0 then
                p.r18Say = string.format('gap %.0f may %.0f tier %d', gap, may, tier)
                gens = math.min(gens, kR18Gens[tier] or 1, math.max(1, math.floor(may / (kR18Draw[tier] or 30))))
                local n = gens * (kR18Eng[tier] or 1)
                table.insert(out, GenJob(zone, 'more', (er < 0.5) and 12 or 17, tier, tier, n * bp1, n, gens + small, ax, az))
                -- (and small ones beside them while the store runs dry)
                if tier >= 2 and er < 0.3 then
                    local g1 = math.max(1, math.min(8, math.ceil(p.growGap / 40), math.floor(may / 30)))
                    local job = GenJob(zone, 'small', 13, 1, 1, g1 * kBP[1], g1, g1, ax, az)
                    -- (r23Place: who can build a tier-2 one builds that, whatever job sent him)
                    if st.L.r23Place then
                        job.Start = function(st, A, eng)
                            if not EntityCategoryContains(categories.TECH1, eng) and eng ~= st.acu then return StartGen(st, A, eng, job, 2, gens) end
                            return StartGen(st, A, eng, job, 1, g1)
                        end
                    end
                    table.insert(out, job)
                end
            end
        elseif p.low or recent or p.liveWant or (p.baseTech >= 2 and gross < kOneGen[p.baseTech]) then
            local n = 1
            if p.want then n = n + 1 end
            if recent then n = n + 1 end
            if net < 0 then n = n + 1 end
            if tier >= 2 and n < 2 then n = 2 end
            if n > kMoreMax then n = kMoreMax end
            table.insert(out, GenJob(zone, 'more', 15, tier, tier, n * bp1, n, 1, ax, az))
        end
        -- 60: emergency when energy is the shortage: build power = mass income (at most 300)
        if p.low and (recent or er < kEmergencyRatio) and er <= mr then
            local bp = math.min(kEmergencyCap, math.max(bp1, st.massIn or 0))
            local cap = math.max(1, math.floor(bp / (bp1 * kEmergencyPerGen)))
            table.insert(out, GenJob(zone, 'emergency', 60, tier, tier, bp, nil, cap, ax, az))
        end
        -- 85: the second builder: ~10 engineers when rich, fewer otherwise; a second generator at once only when two
        -- of the tier stand (a third T3 one only when very rich with a recent stall), else it helps the one under way
        if p.want and not p.growGap then
            local f = 1
            if mr < kRichMass then f = math.max(kSecondMinShare, mr / kRichMass) end
            local n = math.max(1, math.floor(kSecondEngineers * f + 0.5))
            local cap = 1
            if (p.count[tier] or 0) >= 2 then
                cap = 2
                if tier >= 3 and (st.massIn or 0) >= kThirdMassIn and st.brain:GetEconomyStored('MASS') >= kThirdBank
                    and p.stallTick and tick - p.stallTick <= kThirdStall then
                    cap = 3
                end
            end
            table.insert(out, GenJob(zone, 'second', 85, tier, tier, n * bp1, n, cap, ax, az))
        end
    end
    -- 110: energy storage
    if p.storeWant > p.storeCount and not p.low and not recent and mr >= kStoreMassMin then
        table.insert(out, StoreJob(zone, ax, az))
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- round 9, E1b: the energy floors (st.L.eco_e1b)

-- the floor at a tick: straight lines between kE1bFloors' points, the first before them, the last after
local function E1bFloorAt(tick)
    local T, F = kE1bFloorTicks, kE1bFloors
    local n = table.getn(T)
    if n < 1 then return 0 end
    if tick <= T[1] then return F[1] end
    for i = 2, n do
        if tick <= T[i] then
            return F[i - 1] + (F[i] - F[i - 1]) * (tick - T[i - 1]) / math.max(1, T[i] - T[i - 1])
        end
    end
    return F[n]
end

-- every step: the floor (read kE1bLead ahead), whether gross is under it, the generators the gap needs (T1 ones, by
-- our own T1 generators' output; generators under way count as needed until they stand, the floor job's cap then has
-- its engineers help them; hydros under way are taken off the gap), the float rule's power (the mass store over half
-- while under it), the energy under way (for the minute line), and the seconds under it
local function E1bUpdate(st, A, p, tick, gross)
    if not st.L.eco_e1b then
        p.e1bUnder, p.e1bFloat, p.e1bGens = false, false, 0
        return
    end
    local floor = E1bFloorAt(tick + kE1bLead)
    p.e1bFloor, p.e1bFloorNow = floor, E1bFloorAt(tick)
    local out, coming, hydroComing = 0, 0, 0
    -- (a max and sums of whole outputs: the zones' order does not matter)
    for _, zi in p.byZone do
        for _, r in ipairs(zi.gens) do
            if r.tier == 1 and r.out > out then out = r.out end
        end
        for _, r in ipairs(zi.partial) do coming = coming + (r.out or 0) end
    end
    for _, r in ipairs(p.ourHydros or {}) do
        if not A.Gone(r.u) and r.u:GetFractionComplete() < 1 then hydroComing = hydroComing + (r.out or 0) end
    end
    if out <= 0 then out = kE1bGenOut end
    p.e1bComing = coming + hydroComing
    local gap = floor - gross
    p.e1bUnder = gap > 0
    p.e1bGens = 0
    if gap - hydroComing > 0 then p.e1bGens = math.ceil((gap - hydroComing) / out) end
    p.e1bFloat = p.e1bUnder and (st.massRatio or 0) > kE1bFloatRatio
    local dt = tick - (p.e1bPrevTick or tick)
    p.e1bPrevTick = tick
    if p.e1bUnder then p.e1bUnderTicks = (p.e1bUnderTicks or 0) + dt end
    if p.e1bFloat then p.e1bFloatTicks = (p.e1bFloatTicks or 0) + dt end
end

-- the floor job, in the main zone, while under the floor: priority 10, one T1 engineer per generator the gap needs
-- (the float rule: 1.5 times), at most kE1bMaxEngineers; each begins a generator beside a factory while fewer than the
-- gap needs are under way in the zone, else helps one (finish first). The best tier each engineer can build, up to
-- the tier power wants; T1 engineers take it. The board's pull-up rule fills it from less urgent jobs (eco/board.lua).
local function E1bJob(p, zone, ax, az, out)
    local gens = p.e1bGens or 0
    if not p.e1bUnder or gens < 1 then return end
    local n, most = gens * kE1bPerGen, kE1bMaxEngineers
    if p.e1bFloat then
        n = math.ceil(n * kE1bFloatMul)
        most = math.ceil(most * kE1bFloatMul)
    end
    n = math.max(1, math.min(most, n))
    table.insert(out, GenJob(zone, 'floor', kE1bFloorPriority, p.wantTech or 1, 1, n * kBP[1], n, gens, ax, az))
end

-- its part of the minute line (the board's pull-ups read as the change since the last line); the seconds start again
local function E1bStatus(st, A, p)
    local n, nFloor, nHydro = 0, 0, 0
    for _, e in ipairs(st.engineers or {}) do
        local j = (not A.Gone(e)) and e.EcoJob
        local key = j and j.key
        if type(key) == 'string' and string.sub(key, 1, 6) == 'power:' then
            n = n + 1
            if string.find(key, ':floor', 1, true) then
                nFloor = nFloor + 1
            elseif string.find(key, ':hydro:', 1, true) then
                nHydro = nHydro + 1
            end
        end
    end
    local B = st.eco and st.eco.board
    local pulls = (B and B.e1bPulls) or 0
    local newPulls = pulls - (p.e1bPullsSeen or 0)
    p.e1bPullsSeen = pulls
    local text = string.format('; e1b: floor %.0f, gross %.0f, engineers on power %d (floor job %d, hydros %d); floor now %.0f, under way %.0f E/s, generators the gap needs %d, under the floor %d s, float power %d s, pulled up for power %d',
        p.e1bFloor or 0, p.gross or 0, n, nFloor, nHydro, p.e1bFloorNow or 0, p.e1bComing or 0, p.e1bGens or 0,
        math.floor((p.e1bUnderTicks or 0) / 10), math.floor((p.e1bFloatTicks or 0) / 10), newPulls)
    p.e1bUnderTicks, p.e1bFloatTicks = 0, 0
    return text
end

-- ---------------------------------------------------------------------------------------------------------------
-- round 10, E1c: energy behind the reference line (st.L.eco_e1c)

-- every step: the generators the gap to the reference (45 s ahead) needs, at the tier power wants (by our own standing
-- generators of that tier, else kE1cGenOut), with the generators and hydros under way taken off the gap
local function E1cUpdate(st, A, p, gross)
    p.e1cGens = 0
    if not st.L.eco_e1c then return end
    -- (round 15 E, P4: with the live calculator after the hand-over, power follows the forecast's need, not M28's line)
    if st.L.ecoLive and not (st.eco.plan and st.eco.plan.active) then return end
    local E = st.eco and st.eco.e1c
    if not (E and E.short and E.ref) or (E.short.energy or 0) <= 0 then return end
    local tier = p.wantTech or 1
    local out, coming = 0, 0
    -- (a max and sums of whole outputs: the zones' order does not matter)
    for _, zi in p.byZone do
        for _, r in ipairs(zi.gens) do
            if r.tier == tier and r.out > out then out = r.out end
        end
        for _, r in ipairs(zi.partial) do coming = coming + (r.out or 0) end
    end
    for _, r in ipairs(p.ourHydros or {}) do
        if not A.Gone(r.u) and r.u:GetFractionComplete() < 1 then coming = coming + (r.out or 0) end
    end
    if out <= 0 then out = kE1cGenOut[tier] or kE1cGenOut[1] end
    p.e1cComing = coming
    local gap = (E.ref.energy or 0) - gross - coming
    if gap > 0 then p.e1cGens = math.ceil(gap / out) end
end

-- the job, in the main zone, while energy is behind: one engineer per generator the gap needs (kE1cPowerMaxEngineers
-- at most), any engineer, the best generator each can build up to the tier power wants; as many begun at once as the
-- gap needs, else a hand on one under way. None under the mass brake. The board ranks it (eco/board.lua).
local function E1cJob(st, p, zone, ax, az, out)
    if not st.L.eco_e1c then return end
    local E = st.eco and st.eco.e1c
    local gens = p.e1cGens or 0
    if not E or not E.cnt or E.brake or gens < 1 then return end
    local n = math.max(1, math.min(kE1cPowerMaxEngineers, gens))
    table.insert(out, GenJob(zone, 'e1c', kE1cPowerPriority, p.wantTech or 1, 1, n * kBP[1], n, gens, ax, az))
    E.cnt.genJobs = E.cnt.genJobs + 1
end

-- ---------------------------------------------------------------------------------------------------------------
-- the module's two calls

function Update(st, A)
    if not On(st) or not st.brain or not A then return end
    st.eco = st.eco or {}
    local p = st.eco.power
    if not p then
        p = { low = false, stalled = false, want = false, wantTech = 1, baseTech = 1, lastStallGross = 0, coolUntil = 0,
            stallTick = nil, cooling = false, zoneOf = {}, zoneOfN = 0, byZone = {}, count = { 0, 0, 0 }, hydrosOf = {},
            noPlace = {}, stalls = 0, cools = 0, minute = 0, storeCount = 0, storeWant = 0, storeParts = {} }
        st.eco.power = p
    end
    if not p.cat then
        local c = st.cats or {}
        if c.power and c.hydro then
            p.cat = c.power + c.hydro
        elseif c.power then
            p.cat = c.power
        else
            p.cat = categories.STRUCTURE * categories.ENERGYPRODUCTION
        end
    end
    local tick = st.tick or GetGameTick()
    local gross = st.energyIn or 0
    local ask = st.energyAsk or 0
    local net = gross - ask
    if p.netAvg then p.netAvg = p.netAvg * kNetKeep + net * (1 - kNetKeep) else p.netAvg = net end
    p.gross, p.net = gross, net
    local er, mr = st.energyRatio or 1, st.massRatio or 0

    -- the stall memory: the gross at each stall (the highest while it lasts)
    local stalled = er < kStallRatio and ask > gross
    if stalled then
        if not p.stalled then
            p.lastStallGross = gross
            p.stalls = p.stalls + 1
        elseif gross > p.lastStallGross then
            p.lastStallGross = gross
        end
        p.stallTick = tick
    end
    p.stalled = stalled
    local recent = p.stallTick ~= nil and tick - p.stallTick <= kRecentStall

    -- (the zone-of cache is rebuilt now and then: entries of dead structures)
    if p.zoneOfN > 1500 then
        p.zoneOf, p.zoneOfN = {}, 0
    end
    Census(st, A, p, tick)
    Hydros(st, A, p, tick)
    Flags(st, A, p, tick, gross, er, mr, stalled, recent)
    Storage(st, A, p, tick, gross)
    MainZone(st, p)
    OldZone(st, p, tick)
    -- (round 9, E1b: the energy floor)
    E1bUpdate(st, A, p, tick, gross)
    -- (round 10, E1c: the generators the reference line's gap needs)
    E1cUpdate(st, A, p, gross)

    p.prevGross, p.prevDeficit = gross, math.max(0, ask - gross)
    p.ready = true

    -- the status line, once a game minute
    local minute = math.floor(tick / 600)
    if minute > p.minute then
        p.minute = minute
        local extra = ''
        if st.L.eco_e1b then extra = E1bStatus(st, A, p) end
        if st.L.eco_e1c then
            extra = extra .. string.format('; e1c: generators the reference gap needs %d, under way %.0f E/s',
                p.e1cGens or 0, p.e1cComing or 0)
        end
        if st.L.ecoPowerAway then
            local ax, az = AwayDir(st)
            extra = extra .. string.format('; away: places sought %d, the attacked side %s', p.awayN or 0,
                ax and string.format('%.2f,%.2f', -ax, -az) or '-')
        end
        Log(st, A, string.format('%d:00 gross %.0f net %.0f (avg %.0f), store %.0f%%; low %s, stalled %s, want %s, tier %d (by income %d); last-stall gross %.0f (%d stalls, %d cool-downs, cool %s); generators %d/%d/%d, hydros %d, storage %d of %d; started %d, old reclaimed %d, no place %d; main zone %s, old zone %s',
            minute, gross, net, p.netAvg, er * 100, tostring(p.low), tostring(stalled), tostring(p.want), p.wantTech, p.baseTech,
            p.lastStallGross, p.stalls, p.cools, tostring(p.cooling), p.count[1], p.count[2], p.count[3], p.hydroCount or 0,
            p.storeCount, p.storeWant, p.started or 0, p.reclaimed or 0, p.noPlaceN or 0, tostring(p.mainZone), tostring(p.oldZone)) .. extra)
    end
end

function Jobs(st, A, zone, out)
    if not On(st) or not A or not zone or not zone.id or not out then return end
    local p = st.eco and st.eco.power
    if not p or not p.ready then return end
    local tick = st.tick or GetGameTick()
    local zid = zone.id
    local zi = p.byZone[zid]
    local gross, net = p.gross or 0, p.netAvg or 0
    local recent = p.stallTick ~= nil and tick - p.stallTick <= kRecentStall
    local home = zone.home and true or false
    local base = home or (zone.ownership == 'ours' and zi ~= nil and zi.factories > 0)
    local basic = base and (gross < kBasicGross or net < 0)
    -- (where the zone's generator jobs stand: its oldest factory, else our start at home, else its centre)
    local ax, az = zone.x, zone.z
    if zi and zi.ax then
        ax, az = zi.ax, zi.az
    elseif home then
        ax, az = st.x, st.z
    end

    local hydroBasic = HydroJobs(st, A, p, zone, zi, tick, home, base, basic, recent, out)
    -- 10: one engineer on a T1 generator when no hydro takes the slot
    -- (round 15 E, P4: with the live calculator after the hand-over, none in the main zone once power is wanted at T2 or
    -- T3: a T1 generator under way there kept the priority-15 job (one at a time) helping it, and no T2/T3 generator
    -- was begun in p4e1-1-A while 5 to 8 T2/T3 builders stood by; energy at 0% at 18:00)
    local liveBig = st.L.ecoLive and not (st.eco.plan and st.eco.plan.active) and (p.wantTech or 1) >= 2 and zid == p.mainZone
        and (st.energyRatio or 0) >= 0.25
    if basic and not hydroBasic and ax and not liveBig and not p.growGap then
        table.insert(out, GenJob(zone, 'basic', 10, 1, 1, kBP[1], 1, 1, ax, az))
    end
    if zid == p.mainZone and ax then
        -- (round 9, E1b: the floor job, priority 10, while gross is under the floor)
        if st.L.eco_e1b then E1bJob(p, zone, ax, az, out) end
        -- (round 10, E1c: energy behind the reference line)
        if st.L.eco_e1c and not p.growGap then E1cJob(st, p, zone, ax, az, out) end
        MainJobs(st, A, p, zone, tick, recent, ax, az, out)
    end
    -- 125: old power
    if zid == p.oldZone and (p.oldMax or 0) > 0 and p.oldX then
        local old = OldJob(zone, p.oldX, p.oldZ)
        -- (round 22, r22Cap: at the unit limit their places are wanted; eco/cap.lua)
        if st.L.r22Cap and import('/moho64ui/reforged/eco/cap.lua').Full(st) then old.priority = 16 end
        table.insert(out, old)
    end
end
