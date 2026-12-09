-- Reforged AI, the economy: holding our extractors (P4, 2026-12-05; the review: "income has two halves: P1's
-- reclaim, and holding extractors (ours 27–32 standing at 20:00 against M28's ~60)"). Flag st.L.ecoHold, meant with
-- ecoLive (eco/live.lua calls Step from its own step and Jobs from its job list). Ours, written for this project.
--
-- Every 5 s, one look at the map's mass points:
--   * the points we hold: a finished extractor of ours on the point; a point that stood ours and has none now is lost:
--     when, its tier, and what of the enemy's stood within kSeeR of it then (fair play: the brain's own area search,
--     what our army has intel of), by kind: air (bombers, gunships), naval, indirect (artillery, missile launchers),
--     direct (the rest that fights);
--   * a lost point counts as retaken when an extractor of ours stands on it again (the time it took is logged), as
--     taken by them when one of theirs stands there;
--   * the raids remembered by zone (zones.lua's) for kRaidMemory: the kinds seen at each loss.
-- Jobs (the board's, through live.lua's Jobs):
--   * rebuild (priority kPrioRebuild, just ahead of the board's other extractor jobs): each lost point of ours that is
--     empty and safe now (no enemy that fights within kSafeR, A.Danger under kDanger, its zone not theirs nor in combat),
--     one engineer, the cheapest extractor; at most kRebuildAtOnce listed at a time, the earliest lost first;
--   * guard (priority kPrioGuard): a zone that holds a T2/T3 extractor of ours and was raided in the last kRaidMemory
--     gets one defence fitted to the raid: point defence against land or naval (tier 2 when a T2 builder is free, so
--     it outranges T1 artillery and frigates), anti-air against aircraft, missile defence against missiles seen; one at
--     a time a zone, at most kGuardPerZone a zone, and only while the defence class (live.lua's ledger) draws under
--     kDefShare of the income ahead.
-- A line a minute: points held, lost, retaken (median seconds), still empty (safe / unsafe), taken by them; raids by
-- kind; guard jobs and defences built.
-- Lua 5.0 (the game's): table.getn, math.mod; deterministic (points by key in a sorted list).

K = {
    every = 50,              -- the look every 5 s
    seeR = 60,               -- enemies within this of a lost point: the raid's kinds
    raidMemory = 3000,       -- a zone's raids remembered 5 minutes
    prioRebuild = 17,        -- (the board's extractor jobs are at 18 after the hand-over, eco_r12board)
    rebuildAtOnce = 8,
    safeR = 50,              -- a lost point is safe with no enemy that fights within this ...
    danger = 40,             -- ... and A.Danger there under this ...
    memR = 150,              -- ... and the threat map's memory of their armed units within this ...
    memDanger = 30,          -- ... under this (mass x health, halved each 30 s unseen)
    retryTicks = 450,        -- a rebuild begun and not finished (its engineer gone or off the job): again after this
    prioGuard = 45,
    guardPerZone = 2,        -- defences of ours this job builds in one zone, at most
    guardHold = 600,         -- one guard job a zone each this long (the build's own time)
    defShare = 0.20,         -- guards only while the defence class draws under this share of the income ahead
    guardRings = 3,          -- the defence placed in these rings round the zone's best extractor (A.FindPlace)
    logTicks = 600,
}

local function Gone(u)
    return (not u) or u.Dead or u:BeenDestroyed()
end

local function Clock(t)
    return string.format('%d:%02d', math.floor(t / 600), math.mod(math.floor(t / 10), 60))
end

local function Is(cat, u)
    return cat and EntityCategoryContains(cat, u) and true or false
end

local function Key(x, z)
    return string.format('%d:%d', math.floor(x + 0.5), math.floor(z + 0.5))
end

function State(st)
    st.eco = st.eco or {}
    local H = st.eco.hold
    if not H then
        H = { pts = {}, keys = {}, lastTick = -9999, logTick = 0, raids = {}, guards = {}, built = 0,
              m = { lost = 0, retaken = 0, theirs = 0, waits = {}, kinds = { air = 0, naval = 0, indirect = 0, direct = 0, missile = 0, none = 0 },
                    rebuildJobs = 0, rebuildStarts = 0, guardJobs = 0, guardStarts = 0 } }
        st.eco.hold = H
    end
    return H
end

-- the zone a point belongs to (zones.lua's, by its points), or nil
local function ZoneOfPoint(st, x, z)
    local zones = st.eco and st.eco.zones
    if type(zones) ~= 'table' then return nil end
    for i = 1, table.getn(zones) do
        local zn = zones[i]
        if type(zn) == 'table' then
            for _, p in ipairs(zn.points or {}) do
                local px, pz = p.x or p[1], p.z or p[2]
                if px and pz and math.abs(px - x) < 3 and math.abs(pz - z) < 3 then return zn end
            end
        end
    end
    return nil
end

-- what of the enemy's stands near a place, by kind (what our army has intel of)
local function Kinds(st, A, x, z, r)
    local c = categories
    local out = { air = 0, naval = 0, indirect = 0, direct = 0, missile = 0 }
    for _, u in (st.brain:GetUnitsAroundPoint(c.MOBILE - c.ENGINEER - c.SCOUT, A.Ground(x, z), r, 'Enemy') or {}) do
        if not Gone(u) then
            if Is(c.AIR, u) then
                if Is(c.BOMBER + c.GROUNDATTACK, u) then out.air = out.air + 1 end
            elseif Is(c.NAVAL, u) then
                out.naval = out.naval + 1
            elseif Is(c.INDIRECTFIRE + c.ARTILLERY, u) then
                out.indirect = out.indirect + 1
            elseif Is(c.DIRECTFIRE, u) then
                out.direct = out.direct + 1
            end
        end
    end
    -- (their tactical missile launchers in reach of the point: missiles)
    for _, u in (st.brain:GetUnitsAroundPoint(c.STRUCTURE * c.TACTICALMISSILEPLATFORM, A.Ground(x, z), 260, 'Enemy') or {}) do
        if not Gone(u) then out.missile = out.missile + 1 end
    end
    return out
end

-- our finished extractor on a point (and its tier), theirs, or nothing
local function OnPoint(st, A, x, z)
    local mine, tier, theirs = nil, 0, false
    for _, u in (st.brain:GetUnitsAroundPoint(categories.MASSEXTRACTION * categories.STRUCTURE, A.Ground(x, z), 1.5, 'Ally') or {}) do
        if not Gone(u) and u:GetArmy() == st.index then
            if u:GetFractionComplete() >= 1 then
                mine = u
                tier = A.Fact(u:GetUnitId()).tech or 1
            elseif not mine then
                mine = false   -- (part-built: being taken back)
            end
        end
    end
    if not mine then
        theirs = (st.brain:GetNumUnitsAroundPoint(categories.MASSEXTRACTION * categories.STRUCTURE, A.Ground(x, z), 1.5, 'Enemy') or 0) > 0
    end
    return mine, tier, theirs
end

local function Look(st, A, H)
    local spots = A.Spots and A.Spots()
    local tick = st.tick
    for _, s in ipairs(spots and spots.mass or {}) do
        local x, z = s.x or s[1], s.z or s[2]
        if x and z then
            local k = Key(x, z)
            local p = H.pts[k]
            local mine, tier, theirs = OnPoint(st, A, x, z)
            -- (what became of a rebuild's engineer, for the log: dead, ran, taken off, or on its way)
            if p and p.eng and p.lostAt then
                local e = p.eng
                if Gone(e) then
                    H.m.engDied = (H.m.engDied or 0) + 1
                    p.eng = nil
                elseif e.EcoRunUntil and e.EcoRunUntil > tick then
                    H.m.engRan = (H.m.engRan or 0) + 1
                    p.eng = nil
                elseif not (e.EcoJob and e.EcoJob.key == 'hold:mex:' .. k) then
                    H.m.engOff = (H.m.engOff or 0) + 1
                    p.eng = nil
                end
            end
            if mine then
                if not p then
                    p = { x = x, z = z, key = k }
                    H.pts[k] = p
                    table.insert(H.keys, k)
                end
                if p.lostAt then
                    H.m.retaken = H.m.retaken + 1
                    table.insert(H.m.waits, (tick - p.lostAt) / 10)
                    p.lostAt, p.theirs = nil, nil
                end
                p.held, p.tier = true, tier
            elseif p and p.held then
                -- (it stood ours at the last look: lost now)
                p.held = false
                p.lostAt = tick
                p.lostTier = p.tier
                local kinds = Kinds(st, A, x, z, K.seeR)
                p.kinds = kinds
                H.m.lost = H.m.lost + 1
                local any = false
                for _, kk in ipairs({ 'air', 'naval', 'indirect', 'direct', 'missile' }) do
                    if kinds[kk] > 0 then H.m.kinds[kk] = H.m.kinds[kk] + 1 any = true end
                end
                if not any then H.m.kinds.none = H.m.kinds.none + 1 end
                local zn = p.zone or ZoneOfPoint(st, x, z)
                p.zone = zn
                if zn and zn.id ~= nil then
                    local r = H.raids[zn.id] or { tick = 0, air = 0, naval = 0, indirect = 0, direct = 0, missile = 0 }
                    r.tick = tick
                    for _, kk in ipairs({ 'air', 'naval', 'indirect', 'direct', 'missile' }) do r[kk] = r[kk] + kinds[kk] end
                    H.raids[zn.id] = r
                end
            elseif p and p.lostAt and theirs and not p.theirs then
                p.theirs = true
                H.m.theirs = H.m.theirs + 1
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- jobs

-- (safety.lua's own test of a place, loaded at the first ask)
local SafetyM = nil
local function SafetyMod()
    if SafetyM == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/safety.lua')
        SafetyM = (ok and m) or false
    end
    return SafetyM or nil
end

-- (p4hold2: with the enemy seen within 50 the only test, 16 to 25 rebuilds were begun a minute from 15:00 and 0 to 3
-- finished: the engineers ran from what was near. Now also the threat map's memory of their armed units within memR
-- (halved each 30 s unseen) and safety.lua's own test of the place)
local function Safe(st, A, x, z, zone)
    if zone and (zone.enemyCombat or zone.ownership == 'theirs') then return false end
    if (A.EnemyNear(st, x, z, K.safeR) or 0) > 0 then return false end
    if A.Danger and (A.Danger(st, x, z, K.safeR) or 0) > K.danger then return false end
    if A.R6Danger and (A.R6Danger(st, x, z, K.memR) or 0) > K.memDanger then return false end
    -- (p4hold4: their engineers ran from 6 to 10 a minute on the way: safety.lua's tests of the place and of the
    -- straight way from home too)
    local sm = SafetyMod()
    local sf = sm and rawget(sm, 'Safe')
    if sf then
        local ok, safe = pcall(sf, st, A, x, z, false)
        if ok and safe == false then return false end
    end
    local rs = sm and rawget(sm, 'RouteSafe')
    if rs then
        local ok, safe = pcall(rs, st, A, st.x or 0, st.z or 0, x, z)
        if ok and safe == false then return false end
    end
    return true
end

local function MexId(st, A, eng)
    local list = A.Choices(st, eng, 'mex') or {}
    local best
    for i = 1, table.getn(list) do
        local id = list[i]
        if not best or (A.Fact(id).tech or 1) < (A.Fact(best).tech or 1) then best = id end
    end
    return best
end

local function RebuildJob(zone, p)
    local x, z = p.x, p.z
    return {
        key = 'hold:mex:' .. p.key, priority = K.prioRebuild, zone = zone, bp = 5, minTech = 1, x = x, z = z, maxEngineers = 1,
        Start = function(st, A, eng)
            if A.Gone(eng) then return false end
            local mine, _, theirs = OnPoint(st, A, x, z)
            if mine or theirs then return false end
            local id = MexId(st, A, eng)
            if not id or not st.brain:CanBuildStructureAt(id, A.Ground(x, z)) then return false end
            if not A.Build(st, eng, 'mex', id, x, z, 300) then return false end
            local H = st.eco.hold
            if H then H.m.rebuildStarts = H.m.rebuildStarts + 1 end
            p.by, p.eng = st.tick, eng
            return true
        end,
        Done = function(st, A, eng)
            local mine = OnPoint(st, A, x, z)
            if mine then return true end
            return eng:IsIdleState() and true or false
        end,
    }
end

-- the defence a raid calls for: the blueprint kind and the tier
-- (missiles alone: missile defence; aircraft the most: anti-air; else (land, naval, artillery) a T2 point defence,
-- which outranges T1 artillery and frigates)
local function GuardKind(r)
    local ground = (r.direct or 0) + (r.naval or 0) + (r.indirect or 0)
    if (r.missile or 0) > 0 and ground == 0 and (r.air or 0) == 0 then return 'tmd', 2 end
    if (r.air or 0) > 0 and (r.air or 0) >= ground then return 'antiAir', 2 end
    return 'pointDefence', 2
end

local function GuardJob(st, zone, kind, tier, x, z)
    return {
        key = 'hold:guard:' .. tostring(zone.id), priority = K.prioGuard, zone = zone, bp = 10, minTech = 1, x = x, z = z,
        maxEngineers = 2,
        Start = function(st, A, eng)
            if A.Gone(eng) then return false end
            local list = A.Choices(st, eng, kind) or {}
            local id
            for i = 1, table.getn(list) do
                local t = A.Fact(list[i]).tech or 1
                if t <= tier and (not id or t > (A.Fact(id).tech or 1)) then id = list[i] end
            end
            if not id then return false end
            local px, pz = A.FindPlace(st, id, x, z, 1, K.guardRings)
            if not px then return false end
            local H = st.eco.hold
            if A.Build(st, eng, 'defence', id, px, pz, 300) then
                if H then
                    H.m.guardStarts = H.m.guardStarts + 1
                    H.guards[zone.id] = { tick = st.tick, n = ((H.guards[zone.id] and H.guards[zone.id].n) or 0) + 1 }
                end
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

function Jobs(st, A, zone, out)
    if not (st.L and st.L.ecoHold) or not zone or zone.id == nil then return end
    local H = st.eco and st.eco.hold
    if not H then return end
    -- rebuilds: the zone's lost points, empty and safe now (the earliest lost first, a few at a time over all zones)
    local listed = H.listedTick == st.tick and H.listed or 0
    for _, k in ipairs(H.keys) do
        local p = H.pts[k]
        if p.lostAt and not p.theirs and listed < K.rebuildAtOnce then
            local zn = p.zone or ZoneOfPoint(st, p.x, p.z)
            p.zone = zn
            -- (its engineer still on it: listed on; begun lately and dropped: left for retryTicks)
            local on = p.eng and not A.Gone(p.eng) and p.eng.EcoJob and p.eng.EcoJob.key == 'hold:mex:' .. p.key
            local resting = (not on) and p.by and st.tick - p.by < K.retryTicks
            if zn and zn.id == zone.id and not resting and (on or Safe(st, A, p.x, p.z, zn)) then
                table.insert(out, RebuildJob(zone, p))
                listed = listed + 1
                H.m.rebuildJobs = H.m.rebuildJobs + 1
            end
        end
    end
    H.listed, H.listedTick = listed, st.tick
    -- a guard: a raided zone that holds a T2/T3 extractor of ours
    local r = H.raids[zone.id]
    if r and st.tick - r.tick <= K.raidMemory then
        local g = H.guards[zone.id]
        if (g and g.n >= K.guardPerZone) or (g and st.tick - g.tick < K.guardHold) then return end
        local L = st.eco.live
        if L and L.D and (L.D.def or 0) * (L.eff or 1) >= K.defShare * (L.inc or 0) then return end
        local best, bx, bz
        for _, k in ipairs(H.keys) do
            local p = H.pts[k]
            if p.held and (p.tier or 1) >= 2 and p.zone and p.zone.id == zone.id then best, bx, bz = p, p.x, p.z break end
        end
        if not best then return end
        if not Safe(st, A, bx, bz, zone) then return end
        local kind, tier = GuardKind(r)
        table.insert(out, GuardJob(st, zone, kind, tier, bx, bz))
        H.m.guardJobs = H.m.guardJobs + 1
    end
end

local function Status(st, A, H)
    if st.tick - H.logTick < K.logTicks then return end
    H.logTick = st.tick
    local held, empty, emptySafe, theirs = 0, 0, 0, 0
    for _, k in ipairs(H.keys) do
        local p = H.pts[k]
        if p.held then
            held = held + 1
        elseif p.lostAt then
            if p.theirs then
                theirs = theirs + 1
            else
                empty = empty + 1
                local zn = p.zone or ZoneOfPoint(st, p.x, p.z)
                if Safe(st, A, p.x, p.z, zn) then emptySafe = emptySafe + 1 end
            end
        end
    end
    local M = H.m
    local w = M.waits
    table.sort(w)
    local med = w[1] and w[math.floor((table.getn(w) + 1) / 2)] or 0
    A.Log(st, 'hold', string.format('%s: points held %d (ever %d); this minute lost %d (raids: air %d, naval %d, indirect %d, direct %d, missiles %d, none seen %d), retaken %d (median %.0f s after the loss); lost and empty now %d (safe %d), theirs now %d; rebuild jobs %d, begun %d (their engineers: died %d, ran %d, taken off %d); guard jobs %d, begun %d',
        Clock(st.tick), held, table.getn(H.keys), M.lost, M.kinds.air, M.kinds.naval, M.kinds.indirect, M.kinds.direct,
        M.kinds.missile, M.kinds.none, M.retaken, med, empty, emptySafe, theirs, M.rebuildJobs, M.rebuildStarts, M.engDied or 0,
        M.engRan or 0, M.engOff or 0, M.guardJobs, M.guardStarts))
    H.m = { lost = 0, retaken = 0, theirs = 0, waits = {}, kinds = { air = 0, naval = 0, indirect = 0, direct = 0, missile = 0, none = 0 },
            rebuildJobs = 0, rebuildStarts = 0, guardJobs = 0, guardStarts = 0 }
end

function Step(st, A)
    if not (st and A and st.brain and st.L and st.L.ecoHold) then return end
    local H = State(st)
    if st.tick - H.lastTick < K.every then return end
    H.lastTick = st.tick
    Look(st, A, H)
    Status(st, A, H)
end
