-- Reforged AI economy (round 7): keeping engineers alive. Feature 10 of archive/ai-plans/m28-clean-room-economy.md,
-- built to archive/ai-plans/round-7-build-contract.md. Written for this project from that plain description; nothing
-- of it comes from another AI.
--
-- Each economy step every finished engineer of ours looks at the enemy units the brain sees near it. When one that
-- fights stands within its own weapons' reach plus a margin of the engineer, the engineer runs: home, or behind a
-- point defence of ours, or straight away from it. It keeps away from where it ran for 20 to 40 s, and the zone it
-- ran from gets no engineer sent for half a minute. Margins: 35 in outer zones, 10 at home, 16 to 26 in rich reclaim
-- zones where our army is stronger, 5 under our own long-range defences. At home with nowhere else to go (no defence
-- of ours, no other base) it stays: the last base is not left. Engineers that have a building over 90% done, or are
-- building a defence, stay. Weak enemies (engineers, scouts) that come within reach of two or more of our engineers
-- are reclaimed by them together; an enemy engineer building next to one of ours is reclaimed by that one.
--
-- Plays fair: only the units the engine hands our brain (GetUnitsAroundPoint 'Enemy') and the threat map (A.Danger,
-- threat.lua's Along). Cheap: engineers are looked at in squares of 32, one engine call per square with engineers in
-- it; home engineers well inside the base are skipped while nothing of theirs is near the base; nothing is looked at
-- while nothing of theirs is seen anywhere.
--
-- Exports: Step(st, A), Safe(st, A, x, z, isHome), RouteSafe(st, A, x0, z0, x1, z1), MayGo(st, A, eng, x, z).
-- Writes: eng.EcoRunUntil (tick), eng.EcoRunTick, eng.EcoRunX/Z, eng.EcoRunZone (zone id), eng.EcoRunHome,
-- eng.EcoSafetyGang (the enemy entity id a gang reclaims), eng.EcoJob (cleared on a run; set to
-- { key = 'safety:reclaim:<id>', zone, since } while ganging), zone.lastRunTick (outer zones only), st.eco.safety.

-- ---------------------------------------------------------------------------------------------------------------
-- numbers (the description's rounded ones; the tuning may change them)

local kLook = 64                 -- how far round an engineer the seen enemy units are looked at
local kBucket = 32               -- engineers are looked at in squares of this size: one engine call per square
local kBucketReach = 24          -- (a square's centre to its corner, rounded up: added to kLook for the square's call)
local kOuterMargin = 35          -- outside the home zone: run when a fighting unit is within its reach plus this
local kHomeMargin = 10           -- in the home zone
local kRichMarginStrong = 26     -- a rich reclaim zone where our army is the stronger (kRichRatio)
local kRichMarginStrongest = 16  -- ... much the stronger (kRichRatioHigh)
local kDefMargin = 5             -- under a long-range defence of ours
local kFrontMargin = 8           -- (round 20) within eco/front.lua's reach of a point the army covers
local kFrontWay, kFrontZone, kFrontRest = 60, 90, 100
local kRichReclaim = 1000        -- a zone holding this much reclaim mass (zone.reclaimMass, reclaim.lua) is rich
local kRichRatio = 1.5
local kRichRatioHigh = 3
local kRichLook = 80             -- the two armies' strengths are compared this far round the zone's centre
local kLongReach = 40            -- a defence of ours reaching this far or more is a long-range one
local kAlmostDone = 0.9          -- an engineer whose building is this far done stays
local kHomeRadius = 60           -- without zones: this near our start is home
local kBaseCheckRadius = 160     -- one look round the base each step; home engineers within this less kLook are
                                 -- skipped while it finds nothing
local kRunTicksMin = 200         -- a run keeps the engineer off for 20 s ...
local kRunTicksMax = 400         -- ... to 40 s, by the enemy strength it ran from
local kRunStrengthFull = 600     -- (mass x health; this much or more: the longest)
local kRunCommit = 60            -- ticks after a run in which the runner takes no job but a safe one at home
local kRunGain = 10              -- a place to run to is at least this much farther from the enemy than the engineer
local kRunTurn = 5               -- and the way there comes no nearer to it than this less than the engineer is now
local kFleeDist = 50             -- with no such place: this far straight away from the enemy, leaning homeward
local kFleeLean = 0.6
local kBehindDefence = 6         -- runners stand this far behind the defence they run to (on the far side from it)
local kMapEdge = 8
local kOtherBase = 120           -- a factory of ours this far from our start is another base (home engineers' refuge)
local kZoneRest = 300            -- ticks: a zone an engineer ran from gets no engineer sent for this long (30 s)
local kSpotRadius = 60           -- and nothing within this of the place it ran from (with or without zones)
local kRunAvoid = 80             -- an outer runner takes no job within this of where it ran from while its run lasts
local kHomeRunAvoid = 40         -- a home runner: within this
local kBeyondCos = 0.5           -- "beyond": farther from home than the run, within 60 degrees of its direction
local kBeyondSlack = 20
local kBeyondMinDist = 30
local kDangerLimit = 80          -- the threat map's land and gun strength above which a place or a route is unsafe
                                 -- (mass x health: a tank and a half; ai.lua's kDanger)
local kSafeRadius = 50           -- the threat map is read this far round a place in an outer zone
local kSafeRadiusHome = 30       -- and at home
local kRouteStep = 32            -- a route is sampled every this (the threat map's cell)
local kRouteRadius = 30          -- and read this far either side
local kRouteSkip = 24            -- the first stretch of a route (where the engineer stands) is not read for danger
local kGangMin = 2               -- our engineers within reach of a weak enemy before they reclaim it together
local kGangMinBuilding = 1       -- an enemy engineer that is building: one of ours is enough
local kGangMax = 4               -- the most engineers on one weak enemy
local kGangSlack = 8             -- "within reach": the engineer's build distance plus this
local kGangTicks = 200           -- a gang gives up after this
local kGangLeash = 40            -- or when its target is this far from where the gang began
local kWeakMassMax = 600         -- an engineer or scout dearer than this is not weak
local kDefRefresh = 50           -- ticks between looks at our own defences
local kMinute = 600              -- ticks in a game minute (the status line)

local kRouteLayers = { 'land', 'guns' }

-- round 14 addendum (P2; with st.L.eco_r12board, flag off: nothing of it): aircraft that can hit the ground count as
-- threats too (their reach plus kAirPad: they come fast), so our engineers run from an early bomber or gunship; and
-- before kEarlyUntil an armed enemy unit within kEarlyHome of our start is the early threat (s.early: { tick, x, z,
-- unit, air }; commander.lua's EarlyDefend takes the commander onto a land one): its answer, EarlyAnswer, puts up to
-- kEarlyUnits of mobile AA (or, an air factory standing, interceptors) for an aircraft, of tanks for a raider, into
-- our factories' queues (counted by what we own of the kind; a factory given one waits kEarlyEvery). Module fields.
kAirPad = 30
kEarlyUntil = 3600
kEarlyHome = 100
kEarlyUnits = 2
kEarlyEvery = 150

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local FoeFacts = {}       -- blueprint id -> { reach, mass, weak, engineer } (the blueprint's facts: the same for all)
local EngReachCache = {}  -- blueprint id -> build distance
local ZonesM, zonesTried = nil, false
local ThreatM, threatTried = nil, false

local function GoneU(u)
    return (not u) or u.Dead or (u.BeenDestroyed and u:BeenDestroyed()) or false
end

-- [r17-perf] (round 17 fix 7: the engine's VDist2 itself, not a Lua function around it: the same numbers, one call less)
local Dist = VDist2

local function PosOf(u)
    local p = u:GetPosition()
    return p[1], p[3]
end

local function Ground(x, z)
    return { x, GetTerrainHeight(x, z), z }
end

local function Tick(st)
    return st.tick or GetGameTick()
end

-- this module is on: its own flag, or (unset) the new economy's
local function On(st)
    local L = st and st.L
    if not L then return false end
    if L.eco_safety ~= nil then return L.eco_safety and true or false end
    return L.m28eco and true or false
end

local function ZonesMod()
    if not zonesTried then
        zonesTried = true
        local ok, m = pcall(import, '/moho64ui/reforged/eco/zones.lua')
        if ok and m then ZonesM = m end
    end
    return ZonesM
end

local function ThreatMod()
    if not threatTried then
        threatTried = true
        local ok, m = pcall(import, '/moho64ui/reforged/threat.lua')
        if ok and m then ThreatM = m end
    end
    return ThreatM
end

local function HaveZones(st)
    if not (st.eco and st.eco.zones and st.eco.zones[1]) then return false end
    local Z = ZonesMod()
    return (Z and rawget(Z, 'ZoneAt')) and true or false
end

-- the zone holding a place, or nil (no zones yet, or none)
local function ZoneAt(st, x, z)
    if not (st.eco and st.eco.zones and st.eco.zones[1]) then return nil end
    local Z = ZonesMod()
    local f = Z and rawget(Z, 'ZoneAt')
    if not f then return nil end
    local ok, zone = pcall(f, st, x, z)
    if ok and type(zone) == 'table' then return zone end
    return nil
end

local function IsHomeAt(st, zone, x, z)
    if zone then return zone.home and true or false end
    return Dist(x, z, st.x, st.z) <= kHomeRadius
end

-- (round 46, r46Dare; off) small maps: an engineer costs 52 mass, an extractor's 36 are back in 18 s. The caution made for big maps
-- refused 130 to 380 jobs a minute on SCMP_016 (2026-12-31), 18 engineers beside 4 free points with an army level with theirs. With
-- the enemy's start close by (eco/grow.lua Close, half and more) the margins shrink: outer 35 to r46_margin (16), the closed place
-- 60 to 30 and 30 s to 8 s, the danger a way or a place may hold 80 to r46_danger (200)
function Dare46(st)
    if not (st.L and st.L.r46Dare) then return false end
    local s = st.eco and st.eco.dare46
    if s == nil and st.eco then
        local ok, c = pcall(function() return import('/moho64ui/reforged/eco/grow.lua').Close(st) end)
        s = (ok and (c or 0) >= 0.5) and true or false
        st.eco.dare46 = s
    end
    return s or false
end
local function OuterMargin(st) return Dare46(st) and (st.L.r46_margin or 16) or kOuterMargin end
local function ZoneRest(st) return Dare46(st) and 80 or kZoneRest end
local function SpotRadius(st) return Dare46(st) and 30 or kSpotRadius end

local function DangerLimit(st)
    if Dare46(st) then return st.L.r46_danger or 200 end
    if st.L.r49Escort then
        local v = import('/moho64ui/reforged/eco/escort.lua').Limit(st)
        if v and v > kDangerLimit then return v end
    end
    return (st.L and st.L.ecoSafeDanger) or kDangerLimit
end

local function DangerAt(st, A, x, z, r)
    if not (A and A.Danger) then return 0 end
    return A.Danger(st, x, z, r) or 0
end

local function Strength(A, list)
    if A and A.Strength then return A.Strength(list) end
    local s = 0
    for _, u in list do
        if not GoneU(u) then
            local bp = u:GetBlueprint()
            local m = math.max(10, (bp and bp.Economy and bp.Economy.BuildCostMass) or 0)
            s = s + m * (u:GetHealth() / math.max(1, u:GetMaxHealth()))
        end
    end
    return s
end

-- whether a weapon can hit something standing on land
local function HitsLand(w)
    local caps = w.FireTargetLayerCapsTable
    if type(caps) ~= 'table' then return true end
    for _, v in caps do
        if type(v) == 'string' and string.find(v, 'Land', 1, true) then return true end
    end
    return false
end

-- the reach of a blueprint's weapons against our engineers (0: none): not anti-air, not countermeasures, not death
-- weapons, not fired by hand (strategic missiles), not ones an enhancement adds
local function LandReach(bp)
    local r = 0
    for _, w in ((bp and bp.Weapon) or {}) do
        local rc = w.RangeCategory
        local label = string.lower(w.Label or '')
        if (w.Damage or 0) > 0 and not w.ManualFire and not w.EnabledByEnhancement
            and rc ~= 'UWRC_AntiAir' and rc ~= 'UWRC_Countermeasure'
            and string.sub(label, 1, 5) ~= 'death' and w.WeaponCategory ~= 'Death' and HitsLand(w) then
            if (w.MaxRadius or 0) > r then r = w.MaxRadius end
        end
    end
    return r
end

-- what a unit is to an engineer, read once per blueprint
local function FoeFact(u)
    local id = u:GetUnitId()
    local f = FoeFacts[id]
    if f then return f end
    local c = categories
    local bp = u:GetBlueprint()
    local mass = math.max(10, (bp and bp.Economy and bp.Economy.BuildCostMass) or 0)
    local command = EntityCategoryContains(c.COMMAND, u)
    local scu = c.SUBCOMMANDER and EntityCategoryContains(c.SUBCOMMANDER, u)
    local mobile = EntityCategoryContains(c.MOBILE, u)
    local engineer = mobile and EntityCategoryContains(c.ENGINEER, u) and not command and not scu
    local scout = mobile and EntityCategoryContains(c.SCOUT, u)
    if command then mass = 2000 end
    f = { reach = LandReach(bp), mass = mass, engineer = engineer and true or false, air = (mobile and EntityCategoryContains(c.AIR, u)) and true or false,
          weak = ((engineer or scout) and mass <= kWeakMassMax) and true or false }
    FoeFacts[id] = f
    return f
end

-- (round 66, r66Born) a unit still being built moves and shoots at nobody: no reason to run or to keep off a place. Seen 2026-12-31 on
-- SCMP_009 at 7:38: an engineer 92 from home gave an extractor up for a tank at 44, a hundredth of it built
function Unborn66(st, u)
    return st.L and st.L.r66Born and u:GetFractionComplete() < 1 and true or false
end

local function EngReach(eng)
    local id = eng:GetUnitId()
    local r = EngReachCache[id]
    if r then return r end
    local bp = eng:GetBlueprint()
    r = (bp and bp.Economy and bp.Economy.MaxBuildDistance) or 5
    EngReachCache[id] = r
    return r
end

-- the closest the line from (x0, z0) to (x1, z1) comes to (px, pz)
local function SegDist(px, pz, x0, z0, x1, z1)
    local dx, dz = x1 - x0, z1 - z0
    local l2 = dx * dx + dz * dz
    local t = 0
    if l2 > 0 then
        t = ((px - x0) * dx + (pz - z0) * dz) / l2
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
    end
    return Dist(px, pz, x0 + dx * t, z0 + dz * t)
end

-- "beyond" the place an engineer ran from: farther from home than it, and on the same side
local function Beyond(st, rx, rz, x, z)
    local hr = Dist(rx, rz, st.x, st.z)
    if hr < kBeyondMinDist then return false end
    local ht = Dist(x, z, st.x, st.z)
    if ht < hr - kBeyondSlack then return false end
    local cos = ((rx - st.x) * (x - st.x) + (rz - st.z) * (z - st.z)) / (hr * math.max(1, ht))
    return cos > kBeyondCos
end

-- ---------------------------------------------------------------------------------------------------------------
-- state

local function State(st)
    st.eco = st.eco or {}
    local s = st.eco.safety
    if not s then
        local c = categories
        local fight = (st.cats and st.cats.enemyFighting)
            or ((c.MOBILE * (c.LAND + c.NAVAL) - c.ENGINEER) + c.COMMAND + (c.STRUCTURE * c.DEFENSE - c.WALL))
        s = {
            fightCat = fight,
            lookCat = fight + c.MOBILE * c.ENGINEER,   -- (one call finds both what fights and the weak ones)
            defCat = c.STRUCTURE * c.DEFENSE - c.WALL,
            minute = nil,
            runs = 0, homeRuns = 0, held = 0, lastBase = 0, lost = 0, reclaimed = 0, killed = 0, gangsStarted = 0,
            calls = 0, refused = 0, routesBad = 0, errors = 0,
            tracked = {}, trackedIds = {}, defs = {}, defsTick = -100000, gangs = {}, gangById = {}, spots = {},
            cacheTick = -1, safeCache = {}, routeCache = {}, richCache = {},
        }
        -- (round 14 addendum: aircraft too, with the flag)
        if st.L and st.L.eco_r12board then s.lookCat = s.lookCat + c.AIR * c.MOBILE end
        st.eco.safety = s
    end
    local tick = Tick(st)
    if s.cacheTick ~= tick then
        s.cacheTick = tick
        s.safeCache, s.routeCache, s.richCache = {}, {}, {}
    end
    return s
end

local function Fail(st, s, err)
    s.errors = (s.errors or 0) + 1
    if s.errors == 1 then
        LOG(string.format('Reforged eco safety army %d: error (the first; later ones only counted): %s', st.index or 0, tostring(err)))
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the minute's status line, and the engineers lost

local function Minute(st, A, s, tick)
    local m = math.floor(tick / kMinute)
    if not s.minute then s.minute = m return end
    if m <= s.minute then return end
    s.minute = m
    local text = string.format('runs %d (from home %d), held (almost done or a defence) %d, kept in the last base %d, '
        .. 'engineers lost %d, enemies reclaimed %d (gangs %d, their targets killed by others %d), jobs refused %d '
        .. '(unsafe routes %d), engine looks %d, gangs on %d, run places %d, errors %d',
        s.runs, s.homeRuns, s.held, s.lastBase, s.lost, s.reclaimed, s.gangsStarted, s.killed, s.refused, s.routesBad,
        s.calls, table.getn(s.gangs), table.getn(s.spots), s.errors)
    if A and A.Log then A.Log(st, 'safety', text)
    else LOG(string.format('Reforged eco safety army %d: %s', st.index or 0, text)) end
    s.runs, s.homeRuns, s.held, s.lastBase, s.lost, s.reclaimed, s.killed, s.gangsStarted = 0, 0, 0, 0, 0, 0, 0, 0
    s.calls, s.refused, s.routesBad = 0, 0, 0
end

-- every finished engineer is remembered with its id; one that is gone since is counted lost
local function Track(st, s)
    for _, eng in (st.engineers or {}) do
        if not GoneU(eng) and eng:GetFractionComplete() == 1 then
            local id = eng:GetEntityId()
            if not s.trackedIds[id] then
                s.trackedIds[id] = true
                table.insert(s.tracked, { eng = eng, id = id })
            end
        end
    end
    local kept = {}
    for _, t in s.tracked do
        if GoneU(t.eng) then
            s.lost = s.lost + 1
            s.trackedIds[t.id] = nil
        else
            table.insert(kept, t)
        end
    end
    s.tracked = kept
end

local function PruneSpots(s, tick)
    local kept = {}
    for _, sp in s.spots do
        if tick - sp.tick < kZoneRest then table.insert(kept, sp) end
    end
    s.spots = kept
end

-- our finished defences that can hit the ground, in id order: { x, z, reach, id }
local function RefreshDefences(st, s, tick)
    if tick - s.defsTick < kDefRefresh then return end
    s.defsTick = tick
    local list = {}
    for _, u in (st.brain:GetListOfUnits(s.defCat, false) or {}) do
        if not GoneU(u) and u:GetFractionComplete() == 1 then
            local f = FoeFact(u)
            if f.reach > 0 then
                local x, z = PosOf(u)
                table.insert(list, { x = x, z = z, reach = f.reach, id = u:GetEntityId() })
            end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    s.defs = list
end

-- ---------------------------------------------------------------------------------------------------------------
-- running

local function UnderDefence(s, x, z)
    for _, d in s.defs do
        if d.reach >= kLongReach and Dist(x, z, d.x, d.z) <= d.reach then return true end
    end
    return false
end

-- a rich reclaim zone where our army is the stronger: its margin (nil: not one)
local function RichMargin(st, A, s, zone)
    if not zone or zone.home or (zone.reclaimMass or 0) < kRichReclaim or not zone.x then return nil end
    local key = zone.id or 0
    local c = s.richCache[key]
    if c == nil then
        local pos = Ground(zone.x, zone.z)
        local ours = Strength(A, st.brain:GetUnitsAroundPoint(s.fightCat, pos, kRichLook, 'Ally') or {})
        local theirs
        if A and A.EnemyNear then theirs = A.EnemyNear(st, zone.x, zone.z, kRichLook) or 0
        else theirs = Strength(A, st.brain:GetUnitsAroundPoint(s.fightCat, pos, kRichLook, 'Enemy') or {}) end
        s.calls = s.calls + 2
        c = false
        if ours > 0 and ours >= theirs * kRichRatioHigh then c = kRichMarginStrongest
        elseif ours > 0 and ours >= theirs * kRichRatio then c = kRichMarginStrong end
        s.richCache[key] = c
    end
    return c or nil
end

local function Margin(st, A, s, e)
    local m = e.home and kHomeMargin or OuterMargin(st)
    if not e.home then
        local r = RichMargin(st, A, s, e.zone)
        if r and r < m then m = r end
    end
    if kDefMargin < m and UnderDefence(s, e.x, e.z) then m = kDefMargin end
    -- (round 20, r20Point: at a point the army covers)
    if st.front and not e.home and kFrontMargin < m and import('/moho64ui/reforged/eco/front.lua').Cover(st, e.x, e.z) then m = kFrontMargin end
    return m
end

-- an engineer that stays whatever comes: its building of ours over 90% done, or a defence it is building
local function Staying(st, s, eng)
    local f = eng.GetFocusUnit and eng:GetFocusUnit()
    if not f or GoneU(f) or not f.GetFractionComplete or not f.GetArmy then return false end
    if f:GetArmy() ~= st.index then return false end
    local frac = f:GetFractionComplete()
    if frac >= 1 then return false end
    if frac >= kAlmostDone then return true end
    -- (round 20: a point given up is left, but for a building four fifths done)
    if st.front and st.front.state == 'drop' and frac < 0.8 and import('/moho64ui/reforged/eco/front.lua').Crew(eng) then return false end
    return EntityCategoryContains(s.defCat, f) and true or false
end

-- where to run: the nearest of home (outer engineers), a defence of ours (behind it), another base (home engineers)
-- that lies away from the enemy and whose way does not pass it; else straight away from it (outer engineers), or
-- nowhere (home engineers: the last base)
local function RunTarget(st, s, e, foe)
    local fx, fz = foe.x, foe.z
    local dFoe = Dist(e.x, e.z, fx, fz)
    local bx, bz, bd
    local function consider(x, z)
        local d = Dist(e.x, e.z, x, z)
        if d < 8 then return end
        if Dist(x, z, fx, fz) < dFoe + kRunGain then return end
        if SegDist(fx, fz, e.x, e.z, x, z) < dFoe - kRunTurn then return end
        if not bd or d < bd then bx, bz, bd = x, z, d end
    end
    if not e.home then consider(st.x, st.z) end
    for _, d in s.defs do
        local ax, az = d.x - fx, d.z - fz
        local len = math.max(1, math.sqrt(ax * ax + az * az))
        consider(d.x + ax / len * kBehindDefence, d.z + az / len * kBehindDefence)
    end
    if e.home then
        for _, f in (st.factories or {}) do
            if not GoneU(f) and f:GetFractionComplete() == 1 then
                local x, z = PosOf(f)
                if Dist(x, z, st.x, st.z) > kOtherBase then consider(x, z) end
            end
        end
    end
    if bx then return bx, bz end
    if e.home then return nil end
    -- straight away from it, leaning homeward when that still leads away
    local ax, az = e.x - fx, e.z - fz
    local la = math.sqrt(ax * ax + az * az)
    if la < 0.01 then ax, az, la = st.x - e.x, st.z - e.z, Dist(e.x, e.z, st.x, st.z) end
    if la < 0.01 then ax, az, la = 1, 0, 1 end
    ax, az = ax / la, az / la
    local dx, dz = ax, az
    local hx, hz = st.x - e.x, st.z - e.z
    local lh = math.sqrt(hx * hx + hz * hz)
    if lh > 1 then
        local mx, mz = ax + kFleeLean * hx / lh, az + kFleeLean * hz / lh
        local lm = math.sqrt(mx * mx + mz * mz)
        if lm > 0.01 and (mx * ax + mz * az) / lm > 0.3 then dx, dz = mx / lm, mz / lm end
    end
    local w, h = st.mapW or 1024, st.mapH or 1024
    local tx = math.max(kMapEdge, math.min(w - kMapEdge, e.x + dx * kFleeDist))
    local tz = math.max(kMapEdge, math.min(h - kMapEdge, e.z + dz * kFleeDist))
    return tx, tz
end

local function Run(st, s, e, foe, strength, tick)
    local eng = e.eng
    if Staying(st, s, eng) then s.held = s.held + 1 return false end
    local tx, tz = RunTarget(st, s, e, foe)
    if not tx then s.lastBase = s.lastBase + 1 return false end
    IssueClearCommands({ eng })
    IssueMove({ eng }, Ground(tx, tz))
    if st.L.r51Say then import('/moho64ui/reforged/eco/board.lua').Say51(st, eng, 'runs from', (foe.u and not GoneU(foe.u) and foe.u:GetUnitId() or '?') .. string.format(' at %.0f, strength %.0f', Dist(e.x, e.z, foe.x, foe.z), strength or 0)) end
    eng.EcoJob = nil
    eng.ReforgedJob = nil     -- (so ai.lua's Pending and claims no longer count the build it left)
    eng.EcoSafetyGang = nil
    local f = math.min(1, (strength or 0) / kRunStrengthFull)
    local least = st.L.r53Duck and not e.home and (st.L.r53_run or 80) or kRunTicksMin
    eng.EcoRunUntil = tick + math.floor(least + (kRunTicksMax - least) * f)
    eng.EcoRunTick = tick
    eng.EcoRunX, eng.EcoRunZ = e.x, e.z
    eng.EcoRunZone = e.zone and e.zone.id or nil
    eng.EcoRunHome = e.home
    if e.zone and not e.zone.home then e.zone.lastRunTick = tick end
    table.insert(s.spots, { x = e.x, z = e.z, tick = tick, home = e.home })
    s.runs = s.runs + 1
    if e.home then s.homeRuns = s.homeRuns + 1 end
    return true
end

-- (round 53, r53Duck; off) does it come for him? Every unit within its reach plus 35 (a tank at 55) made an engineer drop its job and
-- run for 20 s or more, whichever way the tank went. Measured 2026-12-31 on SCMP_012, 013 and 016, minutes 4 to 6: a quarter of our
-- engineers' time is running, and 10 of 15 reclaim trips a game end so, 8 of them with nothing gathered. Now he runs from what is within
-- its reach plus r53_near (8), or will be within r53_ahead (12) seconds as both move now; and for r53_run (8 s) at least, not 20
local function Comes53(st, e, fl, margin)
    local near, ahead = st.L.r53_near or 8, (st.L.r53_ahead or 12) * 10
    local ex, _, ez = e.eng:GetVelocity()
    for _, f in fl do
        if not f.weak and f.reach > 0 then
            local gx, gz = f.x - e.x, f.z - e.z
            local gap = math.sqrt(gx * gx + gz * gz) - f.reach
            if gap <= near then return true end
            if gap <= margin and f.u and not GoneU(f.u) then
                local fx, _, fz = f.u:GetVelocity()
                local vx, vz = (fx or 0) - (ex or 0), (fz or 0) - (ez or 0)
                local vv = vx * vx + vz * vz
                if vv > 0.0001 then
                    local t = math.max(0, math.min(ahead, -(gx * vx + gz * vz) / vv))
                    local cx, cz = gx + vx * t, gz + vz * t
                    if math.sqrt(cx * cx + cz * cz) - f.reach <= near then return true end
                end
            end
        end
    end
    return false
end

-- one engineer against the enemy units seen round its square (fl): run, or note the weak ones in its reach
local function Check(st, A, s, e, fl, weakMap, weakList, tick)
    local eng = e.eng
    local base = e.home and kHomeMargin or OuterMargin(st)
    local minGap
    for _, f in fl do
        if not f.weak and f.reach > 0 then
            local gap = Dist(e.x, e.z, f.x, f.z) - f.reach
            if not minGap or gap < minGap then minGap = gap end
        end
    end
    if minGap and minGap <= base then
        local margin = Margin(st, A, s, e)
        if minGap <= margin and st.L.r53Duck and not e.home and not Comes53(st, e, fl, margin) then
            s.passed53 = (s.passed53 or 0) + 1
            eng.EcoSafetyGap = minGap
            return
        end
        if minGap <= margin then
            -- a runner still on its way, or on a job that takes it no nearer, is left to it
            if eng.EcoRunUntil and eng.EcoRunUntil > tick and not eng:IsIdleState() then
                local last = eng.EcoSafetyGap
                eng.EcoSafetyGap = minGap
                if not eng.EcoJob then return end
                if last and minGap >= last - 1 then return end
            end
            eng.EcoSafetyGap = minGap
            -- the most pressing one (ties by id), and the strength of all that are near
            local worst, worstGap, strength = nil, nil, 0
            for _, f in fl do
                if not f.weak and f.reach > 0 then
                    local gap = Dist(e.x, e.z, f.x, f.z) - f.reach
                    if gap <= margin + 20 then strength = strength + f.mass * f.hp end
                    if gap <= margin and ((not worstGap) or gap < worstGap or (gap == worstGap and f.id < worst.id)) then
                        worst, worstGap = f, gap
                    end
                end
            end
            -- (round 49, r49Escort: not from what his escort beats)
            if worst and eng.R49Guard and st.L.r49Escort and import('/moho64ui/reforged/eco/escort.lua').Holds(st, eng, strength) then return end
            if worst then Run(st, s, e, worst, strength, tick) end
            return   -- (a threatened engineer reclaims nothing)
        end
    end
    eng.EcoSafetyGap = nil
    -- just ran: it rests
    if eng.EcoRunUntil and eng.EcoRunUntil > tick and tick - (eng.EcoRunTick or 0) < kRunCommit then return end
    local reach = EngReach(eng) + kGangSlack
    for _, f in fl do
        if f.weak then
            local d = Dist(e.x, e.z, f.x, f.z)
            if d <= reach then
                local w = weakMap[f.id]
                if not w then
                    w = { id = f.id, u = f.u, x = f.x, z = f.z, building = f.engineer and f.u:IsUnitState('Building'), engs = {} }
                    weakMap[f.id] = w
                    table.insert(weakList, w)
                end
                table.insert(w.engs, { eng = eng, d = d, id = e.id, zone = e.zone })
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- gangs: our engineers reclaim a weak enemy together

local function GangKey(id)
    return 'safety:reclaim:' .. tostring(id)
end

local function PruneGangs(st, s, tick)
    local kept = {}
    for _, g in s.gangs do
        local key = GangKey(g.id)
        local done = false
        if GoneU(g.u) then
            done = true
            if g.u and g.u.Dead then s.killed = s.killed + 1 else s.reclaimed = s.reclaimed + 1 end
        elseif tick > g.untilTick then
            done = true
        else
            local ux, uz = PosOf(g.u)
            if Dist(ux, uz, g.x, g.z) > kGangLeash then done = true end
        end
        -- its members: on it still, and not taken by the board since
        local members = {}
        for _, eng in g.engs do
            if not GoneU(eng) and eng.EcoSafetyGang == g.id then
                if eng.EcoJob and eng.EcoJob.key == key then table.insert(members, eng)
                else eng.EcoSafetyGang = nil end
            end
        end
        if not done and not members[1] then done = true end
        if done then
            for _, eng in members do
                eng.EcoSafetyGang = nil
                eng.EcoJob = nil
                if not GoneU(g.u) then IssueClearCommands({ eng }) end   -- (it stops chasing)
            end
            s.gangById[g.id] = nil
        else
            g.engs = members
            table.insert(kept, g)
        end
    end
    s.gangs = kept
end

local function Gangs(st, s, weakList, tick)
    table.sort(weakList, function(a, b) return a.id < b.id end)
    for _, w in weakList do
        if not GoneU(w.u) then
            local gang = s.gangById[w.id]
            local have = gang and table.getn(gang.engs) or 0
            local free = {}
            for _, c in w.engs do
                local eng = c.eng
                -- (round 22: nor the builder of a launcher, isle.lua: taken off after 6 s, xb_wL32a)
                if not GoneU(eng) and not eng.EcoSafetyGang and not Staying(st, s, eng)
                    and not (eng.EcoJob and (eng.EcoJob.key == 'isle:nuke' or eng.EcoJob.key == 'isle:antinuke')) then table.insert(free, c) end
            end
            local need = w.building and kGangMinBuilding or kGangMin
            if have < kGangMax and free[1] and have + table.getn(free) >= need then
                table.sort(free, function(a, b)
                    if a.d ~= b.d then return a.d < b.d end
                    return a.id < b.id
                end)
                if not gang then
                    gang = { id = w.id, u = w.u, x = w.x, z = w.z, untilTick = tick + kGangTicks, engs = {} }
                    s.gangById[w.id] = gang
                    table.insert(s.gangs, gang)
                    s.gangsStarted = s.gangsStarted + 1
                end
                for _, c in free do
                    if have >= kGangMax then break end
                    local eng = c.eng
                    IssueClearCommands({ eng })
                    IssueReclaim({ eng }, w.u)
                    eng.EcoSafetyGang = w.id
                    eng.EcoJob = { key = GangKey(w.id), zone = c.zone, since = tick }
                    eng.ReforgedJob = nil
                    table.insert(gang.engs, eng)
                    have = have + 1
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the step

-- (round 14 addendum) the early threat's answer: mobile AA (or interceptors from an air factory) for an aircraft, tanks
-- for a raider, into our factories' queues, up to kEarlyUnits of the kind counting what we own and what was ordered in
-- the last minute; a factory given one waits kEarlyEvery
local function EarlyAnswer(st, A, s, tick, air)
    local brain = st.brain
    local cats = st.cats or {}
    local list = {}
    for _, f in (st.factories or {}) do
        if not GoneU(f) and f:GetFractionComplete() >= 1 and not f:IsUnitState('Upgrading')
            and tick - (f.EcoEarlyTick or -100000) >= kEarlyEvery then
            table.insert(list, f)
        end
    end
    table.sort(list, function(a, b) return a:GetEntityId() < b:GetEntityId() end)
    local fac, id, kind
    if air then
        for _, f in ipairs(list) do
            if not fac and EntityCategoryContains(categories.AIR, f) and cats.fighter then
                local fid = A.Best(st, f, 'fighter')
                if fid then fac, id, kind = f, fid, 'fighter' end
            end
        end
    end
    local want = air and 'mobileAA' or 'tank'
    if not fac then
        for _, f in ipairs(list) do
            if not fac and not EntityCategoryContains(categories.AIR, f) and EntityCategoryContains(categories.LAND, f) and cats[want] then
                local fid = A.Best(st, f, want)
                if fid then fac, id, kind = f, fid, want end
            end
        end
    end
    if not fac then return end
    local keep, pending = {}, 0
    for _, o in ipairs(s.earlyOrders or {}) do
        if tick - o.tick < kMinute then
            table.insert(keep, o)
            if o.kind == kind then pending = pending + 1 end
        end
    end
    s.earlyOrders = keep
    if (brain:GetCurrentUnits(cats[kind]) or 0) + pending >= kEarlyUnits then return end
    IssueBuildFactory({ fac }, id, 1)
    fac.EcoEarlyTick = tick
    table.insert(s.earlyOrders, { tick = tick, kind = kind })
    s.earlyAnswers = (s.earlyAnswers or 0) + 1
    LOG(string.format('Reforged eco safety army %d: %d:%02d an early %s within %d of home: %s ordered from factory %s', st.index or 0,
        math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), air and 'aircraft' or 'raider', kEarlyHome, tostring(id),
        tostring(fac:GetEntityId())))
end

-- (round 14 addendum) before kEarlyUntil, the nearest armed enemy unit within kEarlyHome of our start (one the engine
-- hands our brain): s.early, and its answer
local function EarlyLook(st, A, s, tick)
    local c = categories
    local found = st.brain:GetUnitsAroundPoint(c.MOBILE * (c.LAND + c.AIR) - c.ENGINEER, Ground(st.x, st.z), kEarlyHome, 'Enemy') or {}
    local best, bestD, bestId
    for _, u in found do
        if not GoneU(u) and FoeFact(u).reach > 0 then
            local x, z = PosOf(u)
            local d = Dist(x, z, st.x, st.z)
            local id = u:GetEntityId()
            if not bestD or d < bestD or (d == bestD and id < bestId) then best, bestD, bestId = u, d, id end
        end
    end
    if not best then return end
    local x, z = PosOf(best)
    local air = EntityCategoryContains(c.AIR, best) and true or false
    s.early = { tick = tick, x = x, z = z, unit = best, air = air }
    EarlyAnswer(st, A, s, tick, air)
end

-- (round 62, r62Air; off) nobody runs from an aircraft: it is six times as fast as he is. Measured 2026-12-31, twelve games against M28AI
-- on large maps to 9:00: of 143 walks to an extractor's place broken off by a run 81 were runs from aircraft, 66 of them from tier-1
-- bombers; each cost the walk, 20 s and more, and the zone 30 s; of the walks begun after 5:00 one in five ended with an extractor. A
-- place or a zone is refused for aircraft only when those near it are worth more than r62_mass (400: four such bombers)
function AirLimit(st)
    return st.L and st.L.r62Air and (st.L.r62_mass or 400) or nil
end

local function StepBody(st, A, s, tick)
    Minute(st, A, s, tick)
    -- (round 14 addendum: the early threat at home, with the flag)
    if st.L and st.L.eco_r12board and tick < kEarlyUntil then EarlyLook(st, A, s, tick) end
    Track(st, s)
    PruneGangs(st, s, tick)
    PruneSpots(s, tick)
    RefreshDefences(st, s, tick)
    local brain = st.brain
    -- nothing of theirs seen anywhere: nothing to look at
    local w, h = st.mapW or 1024, st.mapH or 1024
    s.calls = s.calls + 1
    if (brain:GetNumUnitsAroundPoint(s.lookCat, Ground(w / 2, h / 2), math.sqrt(w * w + h * h) / 2 + 16, 'Enemy') or 0) == 0 then return end
    s.calls = s.calls + 1
    local baseQuiet = (brain:GetNumUnitsAroundPoint(s.lookCat, Ground(st.x, st.z), kBaseCheckRadius, 'Enemy') or 0) == 0
    local zonesOn = HaveZones(st)
    -- our engineers by squares (in the order of the list: the engine's, the same in every simulation)
    local buckets, order = {}, {}
    for _, eng in (st.engineers or {}) do
        if not GoneU(eng) and eng:GetFractionComplete() == 1 then
            local ex, ez = PosOf(eng)
            local zone = zonesOn and ZoneAt(st, ex, ez) or nil
            local home = IsHomeAt(st, zone, ex, ez)
            if not (home and baseQuiet and Dist(ex, ez, st.x, st.z) + kLook <= kBaseCheckRadius) then
                local bi, bk = math.floor(ex / kBucket), math.floor(ez / kBucket)
                local key = bi * 10000 + bk
                local b = buckets[key]
                if not b then
                    b = { i = bi, k = bk, list = {} }
                    buckets[key] = b
                    table.insert(order, b)
                end
                table.insert(b.list, { eng = eng, x = ex, z = ez, zone = zone, home = home, id = eng:GetEntityId() })
            end
        end
    end
    local weakMap, weakList = {}, {}
    for _, b in order do
        local cx, cz = (b.i + 0.5) * kBucket, (b.k + 0.5) * kBucket
        local found = brain:GetUnitsAroundPoint(s.lookCat, Ground(cx, cz), kLook + kBucketReach, 'Enemy') or {}
        s.calls = s.calls + 1
        local fl = {}
        for _, u in found do
            if not GoneU(u) and not Unborn66(st, u) then
                local f = FoeFact(u)
                if (f.weak or f.reach > 0) and not (f.air and AirLimit(st)) then
                    local ux, uz = PosOf(u)
                    local reach = f.reach
                    if f.air then reach = reach + kAirPad end
                    table.insert(fl, { u = u, x = ux, z = uz, reach = reach, weak = f.weak, engineer = f.engineer,
                        mass = f.mass, hp = u:GetHealth() / math.max(1, u:GetMaxHealth()), id = u:GetEntityId() })
                end
            end
        end
        if fl[1] then
            for _, e in b.list do
                if not GoneU(e.eng) then Check(st, A, s, e, fl, weakMap, weakList, tick) end
            end
        end
    end
    if weakList[1] then Gangs(st, s, weakList, tick) end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the questions the other modules ask

local function SafeBody(st, A, s, x, z, isHome)
    local key = math.floor(x / 8) * 100000 + math.floor(z / 8) * 2 + (isHome and 1 or 0)
    local c = s.safeCache[key]
    if c ~= nil then return c end
    local margin = isHome and kHomeMargin or OuterMargin(st)
    local ok = true
    -- (round 20, r20Point: a point the army covers: nearer, and against half the army's mass, not kDangerLimit)
    local fort = st.front and not isHome and import('/moho64ui/reforged/eco/front.lua').Cover(st, x, z)
    if fort then margin = math.min(margin, kFrontMargin) end
    local airMost, air = AirLimit(st), 0
    local found = st.brain:GetUnitsAroundPoint(s.fightCat, Ground(x, z), kLook, 'Enemy') or {}
    s.calls = s.calls + 1
    for _, u in found do
        if not GoneU(u) and not Unborn66(st, u) then
            local f = FoeFact(u)
            if f.reach > 0 and not f.weak then
                local ux, uz = PosOf(u)
                if Dist(x, z, ux, uz) <= f.reach + margin then
                    if f.air and airMost then   -- (round 62)
                        air = air + f.mass
                    end
                    if not (f.air and airMost and air <= airMost) then
                        ok = false
                        break
                    end
                end
            end
        end
    end
    if ok and DangerAt(st, A, x, z, isHome and kSafeRadiusHome or kSafeRadius) > (fort and math.max(DangerLimit(st), 0.5 * (fort.mass or 0)) or DangerLimit(st)) then ok = false end
    s.safeCache[key] = ok
    return ok
end

local function RouteBody(st, A, s, x0, z0, x1, z1)
    local key = string.format('%d:%d:%d:%d', math.floor(x0 / 16), math.floor(z0 / 16), math.floor(x1 / 16), math.floor(z1 / 16))
    local c = s.routeCache[key]
    if c ~= nil then return c end
    local d = Dist(x0, z0, x1, z1)
    -- (round 20, r20Point: the last 60 of the way to a point the army covers are the army's, and so are the zones round it)
    local fort = st.front and import('/moho64ui/reforged/eco/front.lua').Cover(st, x1, z1)
    if fort then
        if d <= kFrontWay then s.routeCache[key] = true return true end
        x1, z1 = x1 + (x0 - x1) * kFrontWay / d, z1 + (z0 - z1) * kFrontWay / d
        d = d - kFrontWay
    end
    -- the danger along it, past the first stretch (where the engineer stands)
    local sx, sz = x1, z1
    if d > kRouteSkip then
        local f = kRouteSkip / d
        sx, sz = x0 + (x1 - x0) * f, z0 + (z1 - z0) * f
    end
    local limit = DangerLimit(st)
    local danger = 0
    local T = st.cmd and st.cmd.T
    local Th = T and ThreatMod()
    local along = Th and rawget(Th, 'Along')
    if along then
        local okA, v = pcall(along, T, kRouteLayers, sx, sz, x1, z1, kRouteRadius)
        if okA and type(v) == 'number' then danger = v end
    elseif T then   -- (no map yet: A.Danger is 0 everywhere, nothing to sample)
        local rest = Dist(sx, sz, x1, z1)
        local steps = math.max(1, math.ceil(rest / kRouteStep))
        for i = 0, steps do
            local f = i / steps
            local v = DangerAt(st, A, sx + (x1 - sx) * f, sz + (z1 - sz) * f, kRouteRadius)
            if v > danger then danger = v end
            if danger > limit then break end
        end
    end
    local ok = danger <= limit
    -- and no zone on the way (but the one it starts in) with enemy combat in or next to it
    if ok and HaveZones(st) then
        local startZone = ZoneAt(st, x0, z0)
        local steps = math.max(1, math.ceil(d / kRouteStep))
        local lastId
        for i = 1, steps do
            local f = i / steps
            local zone = ZoneAt(st, x0 + (x1 - x0) * f, z0 + (z1 - z0) * f)
            if zone and zone.id ~= lastId then
                lastId = zone.id
                if zone.enemyCombat and not (startZone and zone.id == startZone.id) and not (fort and zone.x and Dist(zone.x, zone.z, fort.x, fort.z) < kFrontZone) then
                    ok = false
                    break
                end
            end
        end
    end
    if not ok then s.routesBad = s.routesBad + 1 end
    s.routeCache[key] = ok
    return ok
end

local function MayGoBody(st, A, s, eng, x, z)
    local tick = Tick(st)
    local tz = ZoneAt(st, x, z)
    local tHome = IsHomeAt(st, tz, x, z)
    local live = eng and not GoneU(eng)
    local ex, ez
    if live then ex, ez = PosOf(eng) else ex, ez = st.x, st.z end
    -- (round 20, r20Point: to a point the army covers: 10 s after a run, not 30)
    if st.front and not tHome and import('/moho64ui/reforged/eco/front.lua').Cover(st, x, z) then
        if live and eng.EcoRunTick and tick - eng.EcoRunTick < kFrontRest then return false end
        return RouteBody(st, A, s, ex, ez, x, z) and SafeBody(st, A, s, x, z, false)
    end
    -- an engineer that ran does not go back
    if live and eng.EcoRunUntil and eng.EcoRunUntil > tick and eng.EcoRunX then
        if tick - (eng.EcoRunTick or 0) < kRunCommit then
            -- just ran: an outer runner may only take a safe job at home, by a safe way; a home runner nothing
            if eng.EcoRunHome or not tHome then st.eco.why62 = 'just ran' return false end
            if not RouteBody(st, A, s, ex, ez, x, z) then return false end
            return SafeBody(st, A, s, x, z, true)
        end
        if eng.EcoRunHome then
            if Dist(x, z, eng.EcoRunX, eng.EcoRunZ) < kHomeRunAvoid then return false end
        elseif not tHome then
            if tz and eng.EcoRunZone and tz.id == eng.EcoRunZone then st.eco.why62 = 'ran there' return false end
            if Dist(x, z, eng.EcoRunX, eng.EcoRunZ) < kRunAvoid then st.eco.why62 = 'ran near' return false end
            if Beyond(st, eng.EcoRunX, eng.EcoRunZ, x, z) then st.eco.why62 = 'ran before it' return false end
        end
    end
    -- a zone someone ran from lately (the home zone is never closed)
    if not tHome then
        if tz and tz.lastRunTick and tick - tz.lastRunTick < ZoneRest(st) then st.eco.why62 = 'zone rests' return false end
        for _, sp in s.spots do
            if not sp.home and tick - sp.tick < ZoneRest(st) and Dist(x, z, sp.x, sp.z) < SpotRadius(st) then st.eco.why62 = 'spot rests' return false end
        end
    end
    -- the way there and the place
    if tHome and IsHomeAt(st, ZoneAt(st, ex, ez), ex, ez) then return SafeBody(st, A, s, x, z, true) end
    if not RouteBody(st, A, s, ex, ez, x, z) then st.eco.why62 = 'the way' return false end
    st.eco.why62 = 'the place'
    return SafeBody(st, A, s, x, z, tHome)
end

-- ---------------------------------------------------------------------------------------------------------------
-- exports

-- every economy step: engineers in danger run, weak enemies near our engineers are reclaimed, the minute's line
function Step(st, A)
    if not On(st) then return end
    local s = State(st)
    local ok, err = pcall(StepBody, st, A, s, Tick(st))
    if not ok then Fail(st, s, err) end
end

-- whether an engineer may stand at (x, z): no seen enemy that fights within its reach plus the run margin there, and
-- the threat map's land and gun strength round it under kDangerLimit
function Safe(st, A, x, z, isHome)
    if not On(st) or not x or not z then return true end
    local s = State(st)
    local ok, v = pcall(SafeBody, st, A, s, x, z, isHome)
    if not ok then Fail(st, s, v) return true end
    return v
end

-- whether the straight way from (x0, z0) to (x1, z1) is safe: the threat map's land and gun strength along it under
-- kDangerLimit, and no zone on it (but the one it starts in) with enemy combat
function RouteSafe(st, A, x0, z0, x1, z1)
    if not On(st) or not x0 or not z0 or not x1 or not z1 then return true end
    local s = State(st)
    local ok, v = pcall(RouteBody, st, A, s, x0, z0, x1, z1)
    if not ok then Fail(st, s, v) return true end
    return v
end

-- whether an engineer may be sent to (x, z): not back into or beyond the zone it ran from while its run lasts, not to
-- a zone someone ran from in the last 30 s, and only by a safe way to a safe place
function MayGo(st, A, eng, x, z)
    if not On(st) or not x or not z then return true end
    local s = State(st)
    local ok, v = pcall(MayGoBody, st, A, s, eng, x, z)
    if not ok then Fail(st, s, v) return true end
    if not v then s.refused = s.refused + 1 end
    return v
end
