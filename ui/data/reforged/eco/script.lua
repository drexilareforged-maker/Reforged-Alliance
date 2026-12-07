-- Reforged AI, the economy, round 11's E1d (archive/ai-plans/round-11-plan.md, "Eco: E1d"): M28's observed opening
-- replayed to 5:00, then the E1c tracker. Ours, 2026-12-04. Behind the flag st.L.eco_e1d (off by default; meant with
-- m28eco and eco_e1c on). With the flag off eco/eco.lua does not call this module and st.eco.script is nil.
--
-- The script (eco/opening_script.lua, made by tools/ai_ladder/m28order.py: our own observation of M28 in our test
-- games, medians per seat; fixed numbers) lists, for a start position and a faction, every build M28 began to 5:00:
-- its time, kind, place (its distances from its start and from the enemy's) and builder (commander or engineer), and
-- when its land factories turned from engineers to the army. A seat is ours when our faction is its faction and our
-- start and an enemy's start are within kSeatTol of its two; with no seat nothing changes (the opening as before).
--
-- While it runs (to kEnd, 5:00):
--   * each build is given, at its time less its builder's walk (kLeadMax at most), to the nearest free builder of its
--     kind: the commander's builds wait for the commander (kGrace at most, then the nearest engineer may take one); an
--     engineer's build with no engineer free kGrace after its time goes to the commander when it is within kAcuReach.
--     A due build waits while the mass stalls hard (the store under kStallStore, spending over kStallOver x income)
--     and, but power, while the energy is gone; kLate at most;
--   * places: an extractor or a hydro on the map's point nearest where M28's stood (its two distances fix it up to the
--     mirror across the line between the starts: the point nearest either), else the nearest free point within
--     kMexAlt of that one (a hydro: none); a generator touching a factory of ours within kHostR of its place, else the
--     nearest free place round it; a factory round its place, the first one where the commander stands touching mass
--     points (the opening's placement). Of the two mirror places, the one with more of our buildings near (then more
--     resource points). Builds past kEnd or beyond kMaxReach from our start are left out (M28's far ones came by
--     transport);
--   * a builder it claims is the script's (eng.EcoScript): the board passes it over (and gives the others only
--     reclaim, hands on part-built buildings and spare actions: eco/board.lua, kE1d...). A claim ends when its builder
--     stands idle (its building begun, finished or helped on kRepairs times; or the order refused: that place is
--     left kBadTicks), is lost, runs (safety) or is given other work; a build refused kRetries times is passed over;
--   * the commander with nothing to build helps the nearest part-built building of ours, else a busy factory, within
--     kHelpReach; no new orders to it while an enemy that fights is within reach of its guns (the opening's rule);
--   * WantEngineer: every land factory makes T1 engineers until the script's armyFrom (M28's first land army unit),
--     while we have fewer than kEngOver x M28's engineers kEngLead ahead; then the factories module decides (E1c).
-- At kEnd it hands over: the commander goes to ai.lua's own code (st.eco.opening.done), the E1c rules take over (the
-- board's jobs, the factories' word); the engineers on their way to a build keep it (st.eco.script.tail, kTail at
-- most: the board still passes them over) until they begin it, then a board job 'script:<n>' the board finishes as an
-- orphan. No build is sent whose walk ends later than kArriveBy after kEnd. Five errors: the script stops and the
-- opening module takes the commander from there.
-- State: st.eco.script = { active, tail, done, seat, items, claims, acuClaim, acuHelp, bad, n, late, ... }.
-- Lua 5.0 (the game's): table.getn, math.mod; deterministic (lists in order, ties by entity id); module fields, not
-- locals, for the numbers (the upvalue limit).

-- ---------------------------------------------------------------------------------------------------------------
-- the numbers

kEnd = 3000                 -- the script runs to 5:00 (ticks), then hands over
kSeatTol = 12               -- our start (and an enemy's) within this of the script's
kLeadMax = 200              -- a builder is sent at most this long before its build's time (its walk; was 600) ...
kLeadPad = 20               -- ... and this much before its walk ends
kGrace = 150                -- a build its builder kind has not taken this long after its time: the other kind may
kAcuReach = 80              -- (an engineer's build goes to the commander only within this of it)
kMaxReach = 320             -- builds farther than this from our start are left out
kLate = 300                 -- a due build waits for the mass or the energy this long at most
kStallStore = 0.02          -- the hard mass stall: the store under this share ...
kStallOver = 1.3            -- ... and spending this many times the income
kEnergyGone = 0.05          -- the energy gone: the store under this share, spending over the income
kPowerOneAt = 0.10          -- (integrator) under this energy store share, one power build at a time
kMexMatch = 12              -- M28's point: the map's point nearest its place, within this ...
kMexAlt = 60                -- ... taken by someone else: the nearest free point within this of it
kHostR = 20                 -- a generator touches a factory of ours within this of its place
kNearR = 40                 -- (the mirror choice: our buildings, then resource points, within this)
kRings = 8                  -- (rings tried round a building's place)
kRetries = 3                -- a build refused this often is passed over
kIdleTicks = 6              -- a builder idle this long (after its order is this old) is done with it
kBadTicks = 600             -- a place whose order came to nothing is left this long
kClaimMax = 1800            -- a claim with nothing begun after this long is given up
kRepairs = 2                -- a builder that stopped on its part-built building is sent back to it this often
kHelpReach = 40             -- the commander with nothing to build helps within this ...
kHelpEvery = 50             -- ... and looks again this often
kEngOver = 1.25             -- the factories make engineers while we have fewer than this many times M28's ...
kEngLead = 200              -- ... this far ahead (ticks)
kHandPrio = 50              -- (the board job a builder under way at the hand-over keeps: its priority)
kMaxErrors = 5
kLogUntil = 3000            -- each claim and each build passed over said to this tick
kStatusTicks = 600          -- a status line a minute
kPerStep = 20               -- builds looked at per step, at most
kOnPoint = 2                -- (a building of ours this near a place stands there)
kTail = 600                 -- after the hand-over the builders on their way keep their builds this long at most ...
kArriveBy = 300             -- ... and a builder is sent only when its walk ends this soon after kEnd

kFactions = { 'uef', 'aeon', 'cybran', 'seraphim' }
kPointKinds = { mex = true, hydro = true }
-- A.Build's kind (its reservation and the mass spent by kind); 'opening' when the first is refused
kLabel = { mex = 'mex', hydro = 'power', power = 'power', landFactory = 'factory', airFactory = 'factory',
    navalFactory = 'factory' }
kHold = { mex = 300, hydro = 900, power = 400, landFactory = 900, airFactory = 900, navalFactory = 900 }

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local function Tm(tick)
    return string.format('%d:%02d', math.floor(tick / 600), math.mod(math.floor(tick / 10), 60))
end

local function Say(st, A, text)
    if A and type(A.Log) == 'function' then
        A.Log(st, 'script', text)
    else
        LOG('Reforged eco script army ' .. tostring(st.index) .. ': ' .. text)
    end
end

local function Id(u)
    return tonumber(u:GetEntityId()) or 0
end

local function Key(x, z)
    return string.format('%d:%d', math.floor(x + 0.5), math.floor(z + 0.5))
end

local function Busy(e)
    return e:IsUnitState('Building') or e:IsUnitState('Repairing')
end

-- another eco module (false: not there; looked for once)
local Loaded = {}
local function Mod(name)
    local m = Loaded[name]
    if m == nil then
        local ok, r = pcall(import, '/moho64ui/reforged/eco/' .. name .. '.lua')
        m = (ok and type(r) == 'table') and r or false
        Loaded[name] = m
    end
    return m or nil
end

-- one of the opening's exports (eco/opening.lua, round 11), guarded; nil when it is not there or fails
local function OpeningCall(fname, a, b, c, d, e, g)
    local O = Mod('opening')
    local f = O and rawget(O, fname)
    if type(f) ~= 'function' then return nil end
    local ok, r1, r2, r3 = pcall(f, a, b, c, d, e, g)
    if ok then return r1, r2, r3 end
    return nil
end

-- safety's route check (only a false from it refuses)
local function MayGo(st, A, e, x, z)
    if st.L and st.L.eco_safety == false then return true end
    local M = Mod('safety')
    local f = M and rawget(M, 'MayGo')
    if type(f) ~= 'function' then return true end
    local ok, r = pcall(f, st, A, e, x, z)
    return (not ok) or r ~= false
end

-- ---------------------------------------------------------------------------------------------------------------
-- the seat and the script

local function FactionKey(st)
    local ok, fi = pcall(function() return st.brain:GetFactionIndex() end)
    if ok and type(fi) == 'number' then return kFactions[fi] end
    return nil
end

-- the script's seat for our faction, start and an enemy's start: seat, enemy (or nil, why)
local function FindSeat(st, A)
    local D = Mod('opening_script')
    local seats = D and rawget(D, 'Seats')
    if type(seats) ~= 'table' then return nil, nil, 'no script data (eco/opening_script.lua)' end
    local fk = FactionKey(st)
    for _, s in ipairs(seats) do
        if type(s) == 'table' and s.faction == fk and s.x and s.z and s.ex and s.ez
            and A.Dist(s.x, s.z, st.x, st.z) <= kSeatTol then
            for _, e in ipairs(st.enemies or {}) do
                if A.Dist(s.ex, s.ez, e.x, e.z) <= kSeatTol then return s, e, nil end
            end
        end
    end
    return nil, nil, string.format('no seat for %s at %.0f,%.0f', tostring(fk), st.x or 0, st.z or 0)
end

local function NewState(st, A)
    local S = { active = false, done = false, claims = {}, bad = {}, items = {}, errors = 0, engOrders = 0, engHeld = 0,
        n = { claimed = 0, begun = 0, passed = 0, acu = 0, eng = 0, refused = 0, lost = 0, skipped = 0, there = 0 },
        late = {}, logTick = 0 }
    local seat, enemy, why = FindSeat(st, A)
    -- (the opening module holds the commander from ai.lua's own code while the script runs: without it, no script)
    if st.L and st.L.eco_opening == false then seat, why = nil, 'the opening module is off (eco_opening)' end
    if not seat then
        S.why = why
        return S
    end
    S.seat = seat
    S.sx, S.sz = st.x, st.z
    S.ex, S.ez = enemy.x, enemy.z
    S.D = math.max(1, A.Dist(st.x, st.z, enemy.x, enemy.z))
    -- (no enemy distance in the script: a ring round the start, towards the middle of the map)
    local mx, mz = (st.mapW or 0) / 2 - st.x, (st.mapH or 0) / 2 - st.z
    local len = math.max(1, math.sqrt(mx * mx + mz * mz))
    S.cx, S.cz = mx / len, mz / len
    S.armyFrom = tonumber(seat.armyFrom) or kEnd
    for i, it in ipairs(seat.items or {}) do
        if type(it) == 'table' and type(it.t) == 'number' and type(it.kind) == 'string' then
            local r = { i = i, t = it.t, kind = it.kind, bp = it.bp, d = tonumber(it.d) or 0, de = tonumber(it.de),
                by = (it.by == 'commander') and 'commander' or 'engineer', state = 'wait', tries = 0 }
            if it.t >= kEnd or r.d > kMaxReach or not st.cats[it.kind] then
                r.state = 'skipped'
                S.n.skipped = S.n.skipped + 1
            end
            table.insert(S.items, r)
        end
    end
    table.sort(S.items, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.i < b.i
    end)
    S.active = true
    return S
end

-- M28's engineers begun by a tick (the script's engLine: one count per 30 s, straight lines between)
local function EngLine(seat, tick)
    local line = seat and seat.engLine
    if type(line) ~= 'table' or not line[1] then return nil end
    local n = table.getn(line)
    local i = tick / 300
    if i >= n then return line[n] end
    local lo = math.floor(i)
    local a = (lo >= 1) and line[lo] or 0
    local b = line[lo + 1] or a
    return a + (b - a) * (i - lo)
end

-- ---------------------------------------------------------------------------------------------------------------
-- places

-- the two places at distance d from our start and de from the enemy's (the mirror pair across the line between them)
local function Mirror(st, S, d, de)
    local x1, z1, x2, z2
    if de then
        local D = S.D
        local ux, uz = (S.ex - S.sx) / D, (S.ez - S.sz) / D
        local x = (d * d - de * de + D * D) / (2 * D)
        if x > d then x = d elseif x < -d then x = -d end
        local y = math.sqrt(math.max(0, d * d - x * x))
        x1, z1 = S.sx + x * ux - y * uz, S.sz + x * uz + y * ux
        x2, z2 = S.sx + x * ux + y * uz, S.sz + x * uz - y * ux
    else
        x1, z1 = S.sx + d * S.cx, S.sz + d * S.cz
        x2, z2 = x1, z1
    end
    local w, h = (st.mapW or 4096) - 8, (st.mapH or 4096) - 8
    x1, z1 = math.max(8, math.min(w, x1)), math.max(8, math.min(h, z1))
    x2, z2 = math.max(8, math.min(w, x2)), math.max(8, math.min(h, z2))
    return x1, z1, x2, z2
end

-- our buildings near a place, and the map's resource points near it
local function Around(st, A, x, z)
    local ours = 0
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(categories.STRUCTURE, A.Ground(x, z), kNearR, 'Ally') or {}) do
        if not A.Gone(u) and u:GetArmy() == st.index then ours = ours + 1 end
    end
    local pts = 0
    local spots = A.Spots and A.Spots()
    for _, list in ipairs({ (spots and spots.mass) or {}, (spots and spots.hydro) or {} }) do
        for _, s in ipairs(list) do
            if A.Dist(s.x, s.z, x, z) <= kNearR then pts = pts + 1 end
        end
    end
    return ours, pts
end

-- of the mirror pair, the place with more of our buildings near it, then more resource points (the first on a tie)
local function Pick(st, A, S, d, de)
    local x1, z1, x2, z2 = Mirror(st, S, d, de)
    if A.Dist(x1, z1, x2, z2) < 4 then return x1, z1 end
    local o1, p1 = Around(st, A, x1, z1)
    local o2, p2 = Around(st, A, x2, z2)
    if o2 > o1 or (o2 == o1 and p2 > p1) then return x2, z2 end
    return x1, z1
end

-- our unit of a category standing at a place
local function OursAt(st, A, cat, x, z, r)
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(cat, A.Ground(x, z), r, 'Ally') or {}) do
        if not A.Gone(u) and u:GetArmy() == st.index then return u end
    end
    return nil
end

-- a point to build on: buildable, no builder of ours holding it, not left as refused, safe
local function PointFree(st, A, S, id, x, z)
    if (S.bad[Key(x, z)] or 0) > st.tick then return false end
    if not st.brain:CanBuildStructureAt(id, A.Ground(x, z)) then return false end
    if OpeningCall('ReservedAt', st, A, x, z, 1.5) then return false end
    return OpeningCall('SafeAt', st, A, x, z) ~= false
end

-- the map's point nearest a place, and how far
local function NearestPoint(A, list, x, z)
    local best, bestD
    for _, s in ipairs(list) do
        local d = A.Dist(s.x, s.z, x, z)
        if not bestD or d < bestD then best, bestD = s, d end
    end
    return best, bestD
end

-- an extractor's or a hydro's place: x, z (the point nearest M28's place, or the one nearest its mirror place, when
-- free), 'done' (ours stands on them), or nil (none free now). Taken by someone else (or no point there): an
-- extractor on the nearest free point within kMexAlt; a hydro, none. (A free point first: where a cluster is near
-- symmetric about the line between the starts, its mirror point may have been taken for another build already.)
local function PointPlace(st, A, S, item, id)
    local spots = A.Spots and A.Spots()
    local list = spots and ((item.kind == 'hydro') and spots.hydro or spots.mass)
    if type(list) ~= 'table' or not id then return nil end
    local x1, z1, x2, z2 = Mirror(st, S, item.d, item.de)
    local p1, d1 = NearestPoint(A, list, x1, z1)
    local p2, d2 = NearestPoint(A, list, x2, z2)
    if not p1 then return nil end
    if d2 < d1 then p1, d1, p2, d2 = p2, d2, p1, d1 end
    local cands = {}
    if d1 <= kMexMatch then table.insert(cands, p1) end
    if p2 ~= p1 and d2 <= kMexMatch then table.insert(cands, p2) end
    for _, p in ipairs(cands) do
        if PointFree(st, A, S, id, p.x, p.z) then return p.x, p.z end
    end
    for _, p in ipairs(cands) do
        if OursAt(st, A, st.cats[item.kind], p.x, p.z, kOnPoint) then return 'done' end
    end
    if item.kind == 'hydro' then return nil end
    -- (the nearest free point within kMexAlt of M28's)
    local best = p1
    local alt, altD
    for _, s in ipairs(list) do
        if s ~= best then
            local d = A.Dist(s.x, s.z, best.x, best.z)
            if d <= kMexAlt and (not altD or d < altD) and PointFree(st, A, S, id, s.x, s.z) then
                alt, altD = s, d
            end
        end
    end
    if alt then return alt.x, alt.z end
    return nil
end

-- a building's place round (tx, tz) for this builder: the first land factory where the commander stands, touching
-- mass points; a generator touching a factory of ours within kHostR; else the nearest free place round it
local function BuildPlace(st, A, S, item, id, builder, tx, tz)
    if item.kind == 'landFactory' and builder == st.acu then
        local any = false
        for _, f in ipairs(st.factories or {}) do
            if not A.Gone(f) and EntityCategoryContains(st.cats.landFactory, f) then
                any = true
                break
            end
        end
        if not any then
            local x, z = OpeningCall('FirstFactoryAt', st, A, builder, id)
            if x then return x, z end
        end
    end
    if item.kind == 'power' then
        local hosts = {}
        for _, f in ipairs(st.factories or {}) do
            if not A.Gone(f) and not EntityCategoryContains(categories.NAVAL, f) then
                local fx, fz = A.PosOf(f)
                local d = A.Dist(fx, fz, tx, tz)
                if d <= kHostR then table.insert(hosts, { x = fx, z = fz, d = d, s = A.Fact(f:GetUnitId()).size or 8, id = Id(f) }) end
            end
        end
        table.sort(hosts, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return a.id < b.id
        end)
        for _, h in ipairs(hosts) do
            local x, z = OpeningCall('AdjacentPlace', st, A, id, h.x, h.z, h.s)
            if x and (S.bad[Key(x, z)] or 0) <= st.tick then return x, z end
        end
    end
    local x, z = A.FindPlace(st, id, tx, tz, 0, kRings)
    if x and (S.bad[Key(x, z)] or 0) > st.tick then x, z = A.FindPlace(st, id, tx, tz, 1, kRings + 2) end
    return x, z
end

-- the blueprint for a build: M28's own when this builder can make it, else the cheapest tier-1 of its kind
local function BlueprintFor(st, A, builder, item)
    if type(item.bp) == 'string' and builder:CanBuild(item.bp) then return item.bp end
    local list = A.Choices(st, builder, item.kind) or {}
    local pick
    for _, id in ipairs(list) do
        if A.Fact(id).tech == 1 then pick = id end
    end
    return pick
end

-- ---------------------------------------------------------------------------------------------------------------
-- builders

-- an engineer the script may take: finished, not paused, not running, not the script's yet, not on its own extractor
-- or a board job's building (spare actions and jobs not building yet give way), not reclaiming with safety's gang
local function Takeable(st, e, tick)
    if e == st.acu or e.EcoScript or e:GetFractionComplete() < 1 or e:IsPaused() then return false end
    if e.EcoRunUntil and e.EcoRunUntil > tick then return false end
    local rec = e.EcoJob
    if rec then
        if type(rec.key) == 'string' and string.sub(rec.key, 1, 7) == 'safety:' then return false end
        if rec.orphan then return false end
        if rec.spare then
            if rec.spare == 'mex' and Busy(e) then return false end
        elseif Busy(e) then
            return false
        end
    end
    return true
end

-- the nearest engineer the script may take (ties: the lower entity id); skip: those refused for this build
local function NearestEngineer(st, A, x, z, tick, skip)
    local best, bestD, bestId
    for _, e in ipairs(st.engineers or {}) do
        if not A.Gone(e) and not skip[e] and Takeable(st, e, tick) then
            local ex, ez = A.PosOf(e)
            local d = A.Dist(ex, ez, x, z)
            local id = Id(e)
            if not bestD or d < bestD or (d == bestD and id < bestId) then best, bestD, bestId = e, d, id end
        end
    end
    return best
end

-- the commander, when it is free for a build of the script's
local function AcuFree(st, A, S)
    local acu = st.acu
    if not acu or A.Gone(acu) or S.acuClaim or S.fighting then return nil end
    if acu:GetFractionComplete() < 1 then return nil end
    return acu
end

-- a due build may start: not in a hard mass stall, nor (but power) with the energy gone; kLate at most
local function Affordable(st, item, late)
    if late >= kLate then return true end
    if (st.massRatio or 1) < kStallStore and (st.massAsk or 0) > (st.massIn or 0) * kStallOver then return false end
    if item.kind ~= 'power' and item.kind ~= 'hydro' and (st.energyRatio or 1) < kEnergyGone
        and (st.energyAsk or 0) > (st.energyIn or 0) then
        return false
    end
    -- (the integrator, round 11's first E1d games: three generators and the hydro begun together on +20 energy ran the
    -- store to 0% from 2:00, the energy stall slowed every build, the generators too, and mass fell to +1.8 with four
    -- extractors up: one power build at a time while the energy store is low)
    if (item.kind == 'power' or item.kind == 'hydro') and (st.energyRatio or 1) < kPowerOneAt then
        local n = 0
        for _, r in (st.reserved or {}) do
            if r.kind == 'power' and (r.untilTick or 0) > (st.tick or 0) and r.eng and not r.eng.Dead then n = n + 1 end
        end
        if n >= 1 then return false end
    end
    return true
end

-- ---------------------------------------------------------------------------------------------------------------
-- builds

local function Close(st, A, S, item, state, why)
    item.state = state
    item.claim = nil
    if state == 'done' then
        S.n.begun = S.n.begun + 1
    else
        S.n.passed = S.n.passed + 1
        if (st.tick or 0) < kLogUntil then
            Say(st, A, string.format('%s passed over: %s %s at %d/%s (due %s): %s', Tm(st.tick or 0), item.kind,
                tostring(item.bp), item.d, tostring(item.de), Tm(item.t), tostring(why)))
        end
    end
end

-- a build ordered through A.Build (its place reserved) and the builder claimed
local function Issue(st, A, S, item, builder, isAcu, id, x, z, tick)
    local label = kLabel[item.kind] or 'opening'
    local hold = kHold[item.kind] or 600
    local ok = A.Build(st, builder, label, id, x, z, hold)
    if not ok and label ~= 'opening' then ok = A.Build(st, builder, 'opening', id, x, z, hold) end
    if not ok then return false end
    local c = { item = item, eng = builder, acu = isAcu, id = id, x = x, z = z, tick = tick }
    item.state = 'claimed'
    item.claim = c
    if isAcu then
        S.acuClaim = c
        S.acuHelp = nil
        S.n.acu = S.n.acu + 1
    else
        builder.EcoJob = nil
        builder.EcoScript = c
        table.insert(S.claims, c)
        S.n.eng = S.n.eng + 1
    end
    S.n.claimed = S.n.claimed + 1
    if tick < kLogUntil then
        local bx, bz = A.PosOf(builder)
        Say(st, A, string.format('%s %s %s at %.0f,%.0f (M28 %s at %d/%s, %s; %s, %.0f away): mass +%.1f %.0f%%, energy +%.0f %.0f%%',
            Tm(tick), isAcu and 'the commander builds' or ('engineer ' .. tostring(builder:GetEntityId()) .. ' builds'), id, x, z,
            Tm(item.t), item.d, tostring(item.de), item.by, (tick < item.t) and 'sent ahead' or ('late ' .. math.floor((tick - item.t) / 10) .. ' s'),
            A.Dist(bx, bz, x, z), st.massIn or 0, 100 * (st.massRatio or 0), st.energyIn or 0, 100 * (st.energyRatio or 0)))
    end
    return true
end

-- one build of the script's, due (or due within its builder's walk): its place, its builder, its order.
-- Returns true when the commander took it.
local function TryItem(st, A, S, item, tick, acu)
    local late = tick - item.t
    if not Affordable(st, item, late) then return false end
    local point = kPointKinds[item.kind]
    local tx, tz
    if point then
        local a, b = PointPlace(st, A, S, item, item.bp)
        if a == 'done' then
            S.n.there = S.n.there + 1
            Close(st, A, S, item, 'done', 'ours already there')
            return false
        end
        tx, tz = a, b
    else
        tx, tz = Pick(st, A, S, item.d, item.de)
    end
    if not tx then
        if late >= kLate then Close(st, A, S, item, 'passed', 'no place') end
        return false
    end
    -- the builder: its own kind first, the other once the build is kGrace late
    local skip = {}
    for attempt = 1, 3 do
        local builder, isAcu = nil, false
        if item.by == 'commander' then
            if acu then
                builder, isAcu = acu, true
            elseif late >= kGrace then
                builder = NearestEngineer(st, A, tx, tz, tick, skip)
            end
        else
            builder = NearestEngineer(st, A, tx, tz, tick, skip)
            if not builder and acu and late >= kGrace then
                local ax, az = A.PosOf(acu)
                if A.Dist(ax, az, tx, tz) <= kAcuReach then builder, isAcu = acu, true end
            end
        end
        if not builder then return false end
        -- (sent ahead by its walk, so that it begins about when M28 began)
        local bx, bz = A.PosOf(builder)
        local walk = A.Dist(bx, bz, tx, tz) / A.Speed(builder) * 10
        if tick < item.t - math.min(kLeadMax, walk + kLeadPad) then return false end
        if tick + walk > kEnd + kArriveBy then return false end
        if isAcu or MayGo(st, A, builder, tx, tz) then
            local id = BlueprintFor(st, A, builder, item)
            if not id then return false end
            local x, z = tx, tz
            if point then
                if id ~= item.bp and not st.brain:CanBuildStructureAt(id, A.Ground(x, z)) then return false end
            else
                x, z = BuildPlace(st, A, S, item, id, builder, tx, tz)
                if not x then
                    if late >= kLate then Close(st, A, S, item, 'passed', 'no free place round ' .. string.format('%.0f,%.0f', tx, tz)) end
                    return false
                end
            end
            if Issue(st, A, S, item, builder, isAcu, id, x, z, tick) then return isAcu end
            item.tries = item.tries + 1
            S.n.refused = S.n.refused + 1
            if item.tries >= kRetries then Close(st, A, S, item, 'passed', 'the order refused') end
            return false
        end
        -- (safety will not let this one go there: the next nearest)
        if isAcu then return false end
        skip[builder] = true
    end
    return false
end

-- the builds due (or due within a walk), in order
local function Dispatch(st, A, S, tick)
    local acu = AcuFree(st, A, S)
    local looked = 0
    for _, item in ipairs(S.items) do
        if item.t - kLeadMax > tick then break end
        if item.state == 'wait' then
            looked = looked + 1
            if looked > kPerStep then break end
            if TryItem(st, A, S, item, tick, acu) then acu = nil end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the claims

local function EndClaim(st, A, S, c, why)
    local item = c.item
    c.ended = true
    if c.acu then
        if S.acuClaim == c then S.acuClaim = nil end
    elseif not A.Gone(c.eng) and c.eng.EcoScript == c then
        c.eng.EcoScript = nil
    end
    if why == 'builder lost' then S.n.lost = S.n.lost + 1 end
    if c.begun then
        Close(st, A, S, item, 'done', why)
    else
        item.claim = nil
        item.tries = item.tries + 1
        if item.tries >= kRetries then
            Close(st, A, S, item, 'passed', why)
        else
            item.state = 'wait'
        end
    end
end

local function Watch(st, A, S, c, tick)
    local e = c.eng
    if A.Gone(e) then return EndClaim(st, A, S, c, 'builder lost') end
    if not c.acu then
        if e.EcoRunUntil and e.EcoRunUntil > tick then return EndClaim(st, A, S, c, 'builder ran') end
        if e.EcoJob then return EndClaim(st, A, S, c, 'builder given other work') end
    end
    if not c.begun then
        local cat = st.cats[c.item.kind]
        local u = cat and OursAt(st, A, cat, c.x, c.z, kOnPoint)
        if u then
            c.begun, c.unit = tick, u
            c.item.begun = tick
            table.insert(S.late, tick - c.item.t)
        end
    end
    if tick - c.tick >= kIdleTicks and e:IsIdleState() and not Busy(e) then
        c.idle = c.idle or tick
        if tick - c.idle >= kIdleTicks then
            if c.begun then
                local u = c.unit
                if u and not A.Gone(u) and u:GetFractionComplete() < 1 and (c.repairs or 0) < kRepairs then
                    c.repairs = (c.repairs or 0) + 1
                    c.idle = nil
                    IssueRepair({ e }, u)
                    return
                end
                return EndClaim(st, A, S, c, 'built')
            end
            -- (over with nothing begun: that place is left a while)
            S.bad[Key(c.x, c.z)] = tick + kBadTicks
            S.n.refused = S.n.refused + 1
            return EndClaim(st, A, S, c, 'the order came to nothing')
        end
    else
        c.idle = nil
    end
    if not c.begun and tick - c.tick > kClaimMax and not e:IsUnitState('Building') then
        if not c.acu then IssueClearCommands({ e }) end
        return EndClaim(st, A, S, c, 'nothing begun in ' .. math.floor(kClaimMax / 10) .. ' s')
    end
end

local function WatchAll(st, A, S, tick)
    if S.acuClaim then Watch(st, A, S, S.acuClaim, tick) end
    local keep = {}
    for _, c in ipairs(S.claims) do
        if not c.ended then Watch(st, A, S, c, tick) end
        if not c.ended then table.insert(keep, c) end
    end
    S.claims = keep
end

-- ---------------------------------------------------------------------------------------------------------------
-- the commander between its builds

-- idle with no build of ours: a hand on the nearest part-built building of ours, else on the nearest busy factory
local function AcuHelp(st, A, S, tick)
    local acu = AcuFree(st, A, S)
    if not acu then return end
    local h = S.acuHelp
    if h and tick - h.tick < kHelpEvery then return end
    if h and h.target and not A.Gone(h.target) and not acu:IsIdleState() then
        if h.kind == 'help' and h.target:GetFractionComplete() < 1 then return end
        if h.kind == 'assist' and not h.target:IsIdleState() then return end
    end
    S.acuHelp = nil
    -- (an order not of ours is left alone: a build of the script's due takes it over)
    if not acu:IsIdleState() and not h then return end
    local ax, az = A.PosOf(acu)
    local best, bestD, bestId
    for _, u in ipairs(st.brain:GetUnitsAroundPoint(categories.STRUCTURE, A.Ground(ax, az), kHelpReach, 'Ally') or {}) do
        if not A.Gone(u) and u:GetArmy() == st.index and u:GetFractionComplete() < 1 then
            local ux, uz = A.PosOf(u)
            local d = A.Dist(ax, az, ux, uz)
            local id = Id(u)
            if not bestD or d < bestD or (d == bestD and id < bestId) then best, bestD, bestId = u, d, id end
        end
    end
    local kind = 'help'
    if not best then
        kind = 'assist'
        for _, f in ipairs(st.factories or {}) do
            if not A.Gone(f) and f:GetFractionComplete() >= 1 and not f:IsIdleState()
                and not EntityCategoryContains(categories.NAVAL, f) then
                local fx, fz = A.PosOf(f)
                local d = A.Dist(ax, az, fx, fz)
                local id = Id(f)
                if d <= kHelpReach and (not bestD or d < bestD or (d == bestD and id < bestId)) then best, bestD, bestId = f, d, id end
            end
        end
    end
    if not best then
        if h and not acu:IsIdleState() then IssueClearCommands({ acu }) end
        return
    end
    IssueClearCommands({ acu })
    if kind == 'help' then IssueRepair({ acu }, best) else IssueGuard({ acu }, best) end
    S.acuHelp = { tick = tick, target = best, kind = kind }
end

-- ---------------------------------------------------------------------------------------------------------------
-- the status line and the end

local function Median(list)
    if not list[1] then return 0 end
    local c = {}
    for i = 1, table.getn(list) do c[i] = list[i] end
    table.sort(c)
    return c[math.floor((table.getn(c) + 1) / 2)]
end

local function Counts(S, tick)
    local due, done, out, waiting, passed = 0, 0, 0, 0, 0
    for _, item in ipairs(S.items) do
        if item.state ~= 'skipped' and item.t <= tick then
            due = due + 1
            if item.state == 'done' then done = done + 1
            elseif item.state == 'claimed' then out = out + 1
            elseif item.state == 'passed' then passed = passed + 1
            else waiting = waiting + 1 end
        end
    end
    return due, done, out, waiting, passed
end

local function Status(st, A, S, tick)
    if tick - S.logTick < kStatusTicks then return end
    S.logTick = tick
    local due, done, out, waiting, passed = Counts(S, tick)
    Say(st, A, string.format('%s builds due %d: begun %d, under way %d, waiting %d, passed over %d; builders: the commander %s, engineers %d; factories told engineer %d (held at the cap %d); late median %.0f s; mass +%.1f %.0f%%, energy +%.0f %.0f%%',
        Tm(tick), due, done, out, waiting, passed, S.acuClaim and 'on a build' or (S.acuHelp and ('helping (' .. S.acuHelp.kind .. ')') or 'free'),
        table.getn(S.claims), S.engOrders, S.engHeld, Median(S.late) / 10, st.massIn or 0, 100 * (st.massRatio or 0),
        st.energyIn or 0, 100 * (st.energyRatio or 0)))
end

local function Summary(st, A, S, why, tick)
    local due, done, out, waiting, passed = Counts(S, tick)
    local worst = 0
    for _, v in ipairs(S.late) do
        if v > worst then worst = v end
    end
    Say(st, A, string.format('%s handed over (%s): of %d builds due, begun %d (%d found there already), under way %d, waiting %d, passed over %d; %d left out; claims %d (commander %d, engineers %d), refused %d, builders lost %d; late median %.0f s, worst %.0f s; factories told engineer %d (held at the cap %d); %d engineers, %d errors',
        Tm(tick), why, due, done, S.n.there, out, waiting, passed, S.n.skipped, S.n.claimed, S.n.acu, S.n.eng, S.n.refused,
        S.n.lost, Median(S.late) / 10, worst / 10, S.engOrders, S.engHeld, table.getn(st.engineers or {}), S.errors))
end

-- the builders let go: under way, a board job the board no longer lists (finished first, kept while it builds); with
-- keep false, simply free
local function Release(st, A, S, tick, keep)
    for _, c in ipairs(S.claims) do
        if not c.ended then
            c.ended = true
            local e = c.eng
            if not A.Gone(e) and e.EcoScript == c then
                e.EcoScript = nil
                if keep and not e.EcoJob then e.EcoJob = { key = 'script:' .. tostring(c.item.i), since = tick, prio = kHandPrio } end
            end
        end
    end
    S.claims = {}
    S.acuClaim = nil
    -- (a hand lent by the commander is let go, so that the code after finds it free; a build goes on)
    if S.acuHelp and st.acu and not A.Gone(st.acu) then IssueClearCommands({ st.acu }) end
    S.acuHelp = nil
end

-- the commander handed over, the engineers on their way kept (the tail)
local function HandOver(st, A, S, why, tick)
    S.active = false
    S.done = true
    S.doneTick = tick
    S.tail = table.getn(S.claims) > 0
    S.tailUntil = tick + kTail
    S.acuClaim = nil
    if S.acuHelp and st.acu and not A.Gone(st.acu) then IssueClearCommands({ st.acu }) end
    S.acuHelp = nil
    OpeningCall('HandOver', st, A, 'the script handed over: ' .. why)
    Summary(st, A, S, why, tick)
end

-- after the hand-over: an engineer keeps its build until it begins it (or the claim ends, or kTail is over); then
-- it is the board's (its building under way finished first)
local function Tail(st, A, S, tick)
    local keep = {}
    for _, c in ipairs(S.claims) do
        if not c.ended then Watch(st, A, S, c, tick) end
        if not c.ended then
            if c.begun or tick >= S.tailUntil then
                c.ended = true
                local e = c.eng
                if not A.Gone(e) and e.EcoScript == c then
                    e.EcoScript = nil
                    if not e.EcoJob then e.EcoJob = { key = 'script:' .. tostring(c.item.i), since = tick, prio = kHandPrio } end
                end
                if c.begun then Close(st, A, S, c.item, 'done', 'begun after the hand-over') end
            else
                table.insert(keep, c)
            end
        end
    end
    S.claims = keep
    if not keep[1] then
        S.tail = false
        Say(st, A, string.format('%s the tail is over: builds begun %d, passed over %d', Tm(tick), S.n.begun, S.n.passed))
    end
end

-- (five errors: the script stops; the opening module, its state not done, takes the commander from here)
local function Fail(st, A, S, err)
    S.active = false
    S.done = true
    S.failed = true
    Release(st, A, S, st.tick or 0, false)
    WARN(string.format('Reforged eco script army %d: %d errors, stopped; the opening takes over: %s', st.index or 0, S.errors, tostring(err)))
end

local function Run(st, A, S, tick)
    local acu = st.acu
    if acu and not A.Gone(acu) then
        S.sawAcu = true
    elseif S.sawAcu or tick > 300 then
        return HandOver(st, A, S, 'the commander is gone', tick)
    end
    if tick >= kEnd then return HandOver(st, A, S, '5:00', tick) end
    S.fighting = (acu and not A.Gone(acu) and OpeningCall('EnemyInReach', st, A, acu)) and true or false
    WatchAll(st, A, S, tick)
    Dispatch(st, A, S, tick)
    AcuHelp(st, A, S, tick)
    Status(st, A, S, tick)
end

-- ---------------------------------------------------------------------------------------------------------------
-- the module's calls (eco/eco.lua)

-- every economy step (only with st.L.eco_e1d)
function Step(st, A)
    if not st or not A or not st.brain then return end
    st.eco = st.eco or {}
    if not (st.L and st.L.eco_e1d) then
        st.eco.script = nil
        return
    end
    local tick = st.tick or GetGameTick()
    local S = st.eco.script
    if not S then
        S = NewState(st, A)
        st.eco.script = S
        if S.active then
            OpeningCall('Hold', st)
            local s = S.seat
            local n = table.getn(S.items) - S.n.skipped
            Say(st, A, string.format("%s M28's opening to %s (%s at %.0f,%.0f, enemy at %.0f,%.0f; %s games): %d builds (%d left out: past %s or beyond %d), the land factories on engineers to %s",
                Tm(tick), Tm(kEnd), tostring(s.faction), S.sx, S.sz, S.ex, S.ez, tostring(s.games), n, S.n.skipped, Tm(kEnd),
                kMaxReach, Tm(S.armyFrom)))
        else
            S.done = true
            Say(st, A, 'no script for this seat (' .. tostring(S.why) .. '): the opening as before')
        end
    end
    if S.tail then
        local okT, errT = pcall(Tail, st, A, S, tick)
        if not okT then
            S.errors = S.errors + 1
            if S.errors <= 3 then WARN(string.format('Reforged eco script army %d: error: %s', st.index or 0, tostring(errT))) end
            if S.errors >= kMaxErrors then
                S.tail = false
                Release(st, A, S, tick, false)
            end
        end
        return
    end
    if not S.active then return end
    local ok, err = pcall(Run, st, A, S, tick)
    if not ok then
        S.errors = S.errors + 1
        if S.errors <= 3 then WARN(string.format('Reforged eco script army %d: error: %s', st.index or 0, tostring(err))) end
        if S.errors >= kMaxErrors and S.active then Fail(st, A, S, err) end
    end
end

-- while the script runs: a land factory's engineer (1, a T1 one, its blueprint left on the factory) until M28's army
-- start, while we have fewer than kEngOver x M28's engineers kEngLead ahead; else nil (the factories module decides)
function WantEngineer(st, A, factory)
    local S = st and st.eco and st.eco.script
    if not (S and S.active) or not A or not factory or A.Gone(factory) then return nil end
    local tick = st.tick or 0
    if tick >= S.armyFrom then return nil end
    if not EntityCategoryContains(st.cats.landFactory, factory) or factory:GetFractionComplete() < 1 then return nil end
    if kEngOver then
        local m28 = EngLine(S.seat, tick + kEngLead)
        if m28 and table.getn(st.engineers or {}) >= math.ceil(kEngOver * m28) + 1 then
            S.engHeld = S.engHeld + 1
            return nil
        end
    end
    for _, id in ipairs(A.Choices(st, factory, 'engineer') or {}) do
        if A.Fact(id).tech == 1 then
            factory.EcoEngineerBp = id
            S.engOrders = S.engOrders + 1
            return 1
        end
    end
    return nil
end

-- the script runs now (it has the commander, and the first say on the land factories' engineers)
function Holds(st)
    local S = st and st.eco and st.eco.script
    return (S and S.active) and true or false
end

-- the script keeps its builders now (while it runs, and in the tail after the hand-over)
function Keeps(st)
    local S = st and st.eco and st.eco.script
    return (S and (S.active or S.tail)) and true or false
end
