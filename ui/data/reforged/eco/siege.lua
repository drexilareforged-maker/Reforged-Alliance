-- Reforged AI: the siege answer (ours, round 15 S, P3, 2026-12-04 night; archive/ai-plans/round-15-plan.md "S", C2's
-- archive/ai-plans/round-15-siege-table.md and the decision after it). Written for this project; nothing of it
-- comes from another AI.
--
-- r15Spot (both seats): spotters first. Every armed unit and gun of ours with an enemy land scout within a weapon's
--   reach sets that weapon on the nearest such scout, unless it is on a scout already (every K.spotEvery ticks; C2's
--   arena: UEF point defence 1 to 5 of 5 fights won with it, Aeon's 2:1 launcher group 0 to 5 of 5).
-- r15Siege:
--   the set, sized to K.ratio times the siege seen near home (their mobile land units within K.siegeR of our start
--   seen in the last K.siegeMemory ticks, the largest sum yet), its buildings as board jobs of eco/defence.lua under
--   r13Def's defence share:
--     Aeon   the umbrella (3 tier-2 point defences, 1 shield, 2 missile defences) K.out from home on their approach,
--            and the duel group behind it: launchers and land scouts 2 : 1 (C2's set e, 5 of 5 with spotters first),
--            flak (K.flak) only once their aircraft are seen. The group kites (backs off K.kiteStep from the nearest
--            enemy walker nearer than K.kiteAt of its reach, attack-moves on at K.kiteOn), and fights only what comes
--            within K.duelR of the umbrella; else it stands K.standBack behind it.
--     others (UEF; Cybran and Seraphim play it too, untested: C2's table had UEF and Aeon only) no static set (C2's UEF
--            table: every set holding a known position lost 0 of 10). U5, the one that
--            passed (9 of 10): a raid group of tier-2 tanks (Riptides, K.raidId; with r17Picks the fastest tier-2 tank of
--            the army's own faction: Riptide, Wagner, Yenzyne; K.raidMin to K.raidCap, 1.1 times the
--            siege seen) from the tier-2 factories, and K.pickets land scouts on their approach line; when their body
--            walks within K.raidR of home with its launchers seen, and their commander is not by it, the group hits it
--            and leaves: launchers first, then scouts (spotters first again once the launchers are down), then home;
--            the raid ends after K.raidMax ticks, with the targets gone or the group under K.raidHp of its health, and
--            again once the body re-forms (K.raidRest after). The seat's missile defence stays (r12Tml); the army
--            keeps out of their missile and artillery reach (command.lua R15Hold)
--   the tier-1 army capped at K.t1Cap mass once a tier-2 land factory stands: the tier-1 factories make no army
--   (Land, from ai.lua's Factories); the body's hold points at the cover behind the set once a piece of it stands
--   (command.lua R12Choose reads st.r15.cover)
-- Battle4 gates none of it (the review: until C2's refit passes). Fair: only the units the engine hands the brain (intel)
-- and the threat map's memory. Lists in entity-id order.

local K = { from = 600, spotEvery = 5, spotR = 70, siegeR = 130, siegeMemory = 600, siegeEvery = 10, minSiege = 600,
    ratio = 1.1, pdPer5k = 9, pdMin = 3, minPairs = 6, minLaunchers = 13, minScouts = 6, pdPerTmd = 4, duelMinutes = 4,
    facMassPerMinute = 600, pdPerShield = 6, launchersPerTmd = 4, missileMemory = 900, t1Cap = 3000,
    raidId = 'uel0203', raidMin = 16, raidCap = 40, raidR = 250, raidReady = 0.75, raidMax = 600, raidRest = 300,
    raidHp = 0.4, raidRetarget = 50, raidScouts = 100, raidSeen = 30, bodyR = 45, acuPad = 40, acuMemory = 600, pickets = 2, picketOut = { 100, 160 },
    raidMinutes = 3, signalFrom = 3900, raidOdds = 1.5, bodyMassR = 90, acuNear = 70, raidFar = 130, defendR = 60, defendMex = 30, defendMexFar = 0, umbrellaR = 40,
    raids = false, uefShields = 2, uefTmd = 3, hitEvery = 20, hitMemory = 1200, siteTmdMax = 8, siteShieldMax = 4, reachPad = 10, reachMemory = 900, reachEvery = 20, engMoves = 10,
    defendOdds = 1.2, defendMax = 450, defendNear = 40, out = 25, standBack = 14, setR = 34, kiteAt = 0.9, kiteOn = 0.95,
    kiteStep = 12, duelR = 90, flak = 2, scoutReach = 24, sayEvery = 600, jobPrio = 12, jobN = 3, rest = 300,
    maxAge = 1200, danger = 300, orderAge = 600, builders = 3, helpN = 6, helpPrio = 13, stanceEvery = 30, stanceR = 60,
    stanceSeconds = 60 }
-- (jobPrio, helpPrio: r15s3-777-A listed the set's job at 30 from 17:04 and no tier-2 engineer ever took it: the board's
-- power (15 when short), factory (16), extractor (18) and reclaim (20) jobs and E1c's raised items (21) came first, and
-- the pull takes only from jobs ranked below. A siege at home goes before them)

local kAeon = 2   -- (the brain's faction index: 1 UEF, 2 Aeon, 3 Cybran, 4 Seraphim)
local kTier = { RULEUTL_Basic = 1, RULEUTL_Advanced = 2, RULEUTL_Secret = 3, RULEUTL_Experimental = 4 }

local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end
local function Dist(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return math.sqrt(dx * dx + dz * dz)
end
local function PosOf(u)
    local x, _, z = u:GetPositionXYZ()
    return x, z
end
local function Id(u)
    if u:BeenDestroyed() then return 0 end
    return tonumber(u:GetEntityId()) or 0
end
local function ById(a, b) return Id(a) < Id(b) end
local function Clock(t) return string.format('%d:%02d', math.floor(t / 600), math.mod(math.floor(t / 10), 60)) end
local function On(v) return v == true or v == 1 end
local function Count(t)
    local n = 0
    for _ in (t or {}) do n = n + 1 end
    return n
end

local function State(st)
    local S = st.r15
    if not S then
        S = { n = { spot = 0, scouts = 0, orders = 0, idle = 0, started = 0, refused = 0, kite = 0, attack = 0 },
            peak = 0, siege = 0, errors = 0, said = 0 }
        st.r15 = S
    end
    return S
end

-- the faction's categories for the set
local function Cats(st, S)
    if S.cats then return S.cats end
    local ok, fi = pcall(function() return st.brain:GetFactionIndex() end)
    S.faction = (ok and type(fi) == 'number') and fi or 1
    S.aeon = S.faction == kAeon
    local c = categories
    S.cats = {
        pd = c.STRUCTURE * c.DEFENSE * c.DIRECTFIRE * c.TECH2,
        shield = c.STRUCTURE * c.SHIELD * c.TECH2,
        tmd = c.STRUCTURE * c.ANTIMISSILE * c.TECH2,
        launcher = c.LAND * c.MOBILE * c.TECH2 * c.INDIRECTFIRE - c.ENGINEER,
        scout = c.LAND * c.MOBILE * c.SCOUT,
        flak = c.LAND * c.MOBILE * c.TECH2 * c.ANTIAIR - c.ENGINEER,
        t1army = c.LAND * c.MOBILE * c.TECH1 - c.ENGINEER - c.SCOUT - c.COMMAND,
        t2fac = c.FACTORY * c.LAND * (c.TECH2 + c.TECH3),
        armed = (c.DIRECTFIRE + c.INDIRECTFIRE + c.COMMAND) - c.AIR,
        walker = c.LAND * c.MOBILE - c.SCOUT - c.ENGINEER,
        enemyScout = c.SCOUT * c.LAND * c.MOBILE,
        t2eng = c.ENGINEER * c.MOBILE * (c.TECH2 + c.TECH3) - c.COMMAND - c.SUBCOMMANDER,
        set = c.STRUCTURE * c.TECH2 * ((c.DEFENSE * c.DIRECTFIRE) + c.SHIELD + c.ANTIMISSILE),
        raider = c.LAND * c.MOBILE * c.TECH2 * c.DIRECTFIRE - c.ENGINEER - c.SCOUT,
        watched = c.STRUCTURE * (c.FACTORY + c.ENERGYPRODUCTION + (c.MASSEXTRACTION * (c.TECH2 + c.TECH3))),
    }
    return S.cats
end

-- the ids a builder can make of a category, the best first (tier, then cost, then name)
-- [r17-2a] (ai.lua's r17Picks, the picking by role: `role` 'engineer' the cheapest full engineer of the tier (a field
-- engineer last: UEF's Sparky was the set's "tier-2 engineer" and builds no shield's power); 'fast' the fastest that
-- is not its own bomb, tougher on a tie (the raid unit: UEF Riptide, Cybran Wagner, Seraphim Yenzyne; with the fixed
-- K.raidId every faction but UEF fell to the dearest, Cybran's the Fire Beetle bomb). A's Fact holds the facts)
local function Pick(st, builder, cat, role)
    local F = role and st.L and st.L.r17Picks and (State(st).A or {}).Fact
    if not F then role = nil end
    local list = {}
    for _, id in EntityCategoryGetUnitList(cat) do
        if builder:CanBuild(id) and not (role and F(id).suicide) then table.insert(list, id) end
    end
    table.sort(list, function(a, b)
        local ba, bb = __blueprints[a] or {}, __blueprints[b] or {}
        local ta, tb = kTier[(ba.General or {}).TechLevel or ''] or 0, kTier[(bb.General or {}).TechLevel or ''] or 0
        if ta ~= tb then return ta > tb end
        if role == 'engineer' then
            local fa, fb = F(a), F(b)
            if fa.field ~= fb.field then return fb.field end
            if fa.mass ~= fb.mass then return fa.mass < fb.mass end
            return a < b
        elseif role == 'fast' then
            local fa, fb = F(a), F(b)
            if fa.speed ~= fb.speed then return fa.speed > fb.speed end
            if fa.tough ~= fb.tough then return fa.tough > fb.tough end
            return a < b
        end
        local ma, mb = (ba.Economy or {}).BuildCostMass or 0, (bb.Economy or {}).BuildCostMass or 0
        if ma ~= mb then return ma > mb end
        return a < b
    end)
    return list[1]
end

-- a category's cost for sizing: the cheapest of our faction's
local function Cost(S, key, default)
    S.costs = S.costs or {}
    if S.costs[key] then return S.costs[key] end
    local cat = S.cats[key]
    local fcat = ({ categories.UEF, categories.AEON, categories.CYBRAN, categories.SERAPHIM })[S.faction or 1]
    local best
    if fcat then
        for _, id in EntityCategoryGetUnitList(cat * fcat) do
            local m = ((__blueprints[id] or {}).Economy or {}).BuildCostMass
            if m and m > 0 and ((not best) or m < best) then best = m end
        end
    end
    S.costs[key] = best or default
    return S.costs[key]
end

-- their siege near home: mobile land units (not engineers) within K.siegeR of our start, seen in the last
-- K.siegeMemory ticks, by mass
local function SiegeMass(st, S)
    local T = st.cmd and st.cmd.T
    if not T then return 0 end
    local tick = GetGameTick()
    local sum = 0
    for _, id in T.order do
        local m = T.mem[id]
        if m.mobile and m.uid and m.land and not m.air and not m.naval and tick - m.tick <= K.siegeMemory and Dist(m.x, m.z, st.x, st.z) <= K.siegeR then
            sum = sum + ((m.stats and m.stats.mass) or (((__blueprints[m.uid] or {}).Economy or {}).BuildCostMass) or 0)
        end
    end
    return sum
end

-- (2026-12-05: p3dev1-777-B lost 6.7k of its 13.2k to their tier-3 launchers) their missile launchers remembered (a
-- mobile land unit with an indirect-fire missile weapon, seen in the last K.missileMemory ticks, anywhere): how many
local function IsMissile(S, uid)
    S.missileIds = S.missileIds or {}
    local yes = S.missileIds[uid]
    if yes == nil then
        yes = false
        for _, wp in ((__blueprints[uid] or {}).Weapon or {}) do
            if wp.RangeCategory == 'UWRC_IndirectFire' and (wp.WeaponCategory == 'Missile' or string.find(string.lower(wp.Label or ''), 'missile')) then yes = true end
        end
        S.missileIds[uid] = yes
    end
    return yes
end

local function Launchers(st, S)
    local T = st.cmd and st.cmd.T
    if not T then return 0 end
    local tick = GetGameTick()
    local n = 0
    for _, id in T.order do
        local m = T.mem[id]
        if m.mobile and m.uid and not m.air and tick - m.tick <= K.missileMemory and IsMissile(S, m.uid) then n = n + 1 end
    end
    return n
end

-- their aircraft seen (the army's flag, or the threat map's memory in the last 90 s)
local function AirSeen(st)
    if st.enemyAir then return true end
    local T = st.cmd and st.cmd.T
    if not T then return false end
    local tick = GetGameTick()
    for _, id in T.order do
        local m = T.mem[id]
        if m.air and tick - m.tick <= 900 then return true end
    end
    return false
end

-- (round 19, r19Outlet: a part of it on? eco/grow.lua's word)
local function Outlet(st, part)
    if not (st.L and st.L.r19Outlet) then return nil end
    local G = import('/moho64ui/reforged/eco/grow.lua')
    return G.Out(st, part) and G or nil
end

-- the umbrella's place: K.out from home towards their approach (r13Def's), fixed at the first ask; and the direction
local function Point(st, S)
    if S.p then return S.p end
    local A = S.A
    local tx, tz
    if A and A.R13 and A.R13.ApproachPoint then
        local ok, x, z = pcall(A.R13.ApproachPoint, st)
        if ok and x then tx, tz = x, z end
    end
    if (not tx) or Dist(tx, tz, st.x, st.z) < 5 then
        local best
        for _, e in (st.enemies or {}) do
            local d = Dist(e.x, e.z, st.x, st.z)
            if (not best) or d < best then tx, tz, best = e.x, e.z, d end
        end
    end
    if not tx then return nil end
    local d = math.max(1, Dist(tx, tz, st.x, st.z))
    local dx, dz = (tx - st.x) / d, (tz - st.z) / d
    S.p = { x = st.x + dx * K.out, z = st.z + dz * K.out, dx = dx, dz = dz }
    S.coverAt = { st.x + dx * (K.out - K.standBack), st.z + dz * (K.out - K.standBack) }
    LOG(string.format('Reforged r15 army %d: %s the siege set at %.0f,%.0f (%d out towards %.0f,%.0f), its cover at %.0f,%.0f',
        st.index, Clock(GetGameTick()), S.p.x, S.p.z, K.out, tx, tz, S.coverAt[1], S.coverAt[2]))
    return S.p
end

-- what the set wants now (nil: no siege seen yet and no tier-2 land factory). (r15s4-777-A: from a siege seen, 40 out,
-- the job's place stood in it and the board's safety sent no engineer there all game; so the set comes K.out = 25
-- from home and its least (Aeon the umbrella and 12 launchers : 6 scouts; others K.pdMin guns) from the tier-2 land
-- factory on, before the siege, and grows with it)
local function Want(st, S)
    -- (C2's arena check, 2026-12-05: the Aeon set won 9 of 10 on new seeds and 10 of 10 with our position known to M28;
    -- the UEF guns-only set 0 of 10 with our position known. The review: the UEF set stays until the review's UEF
    -- answer (the panel had the UEF seat later in 4 of 5))
    -- (2026-12-05: the set from the first tier-2 builder, a factory or an engineer, before the siege)
    local hq = (st.brain:GetCurrentUnits(S.cats.t2fac) or 0) > 0 or (st.brain:GetCurrentUnits(S.cats.t2eng) or 0) > 0
    if S.peak < K.minSiege and not hq then
        -- (the tier-2 factories asked of the economy before any: the plan's U5 needs tier-2 land by about 9:00 on the UEF
        -- seat; from K.signalFrom, the least group's)
        if (st.tick or 0) >= K.signalFrom then
            local need = S.aeon and (K.minLaunchers * Cost(S, 'launcher', 240) + K.minScouts * Cost(S, 'scout', 12)) or (K.raidMin * Cost(S, 'raider', 320))
            S.wantT2Fac = math.max(1, math.ceil(need / (K.facMassPerMinute * (S.aeon and K.duelMinutes or K.raidMinutes))))
        end
        return nil
    end
    local w = { pd = 0, shield = 0, tmd = 0, launcher = 0, scout = 0, flak = 0, raider = 0, picket = 0 }
    local target = K.ratio * S.peak
    if S.aeon then
        w.pd, w.shield, w.tmd = 3, 1, 2
        local umbrella = 3 * Cost(S, 'pd', 540) + Cost(S, 'shield', 700) + 2 * Cost(S, 'tmd', 650)
        local unit = 2 * Cost(S, 'launcher', 240) + Cost(S, 'scout', 12)
        local npair = math.max(K.minPairs, math.floor(math.max(0, target - umbrella) / math.max(1, unit)))
        w.launcher, w.scout = math.max(K.minLaunchers, 2 * npair), math.max(K.minScouts, npair)
        if AirSeen(st) then w.flak = K.flak end
        -- (missile defence for every K.launchersPerTmd of their missile launchers remembered)
        w.tmd = math.max(w.tmd, math.ceil(Launchers(st, S) / K.launchersPerTmd))
    else
        -- (U5: the raid group and the pickets; no static set. The earlier guns, shields and missile defence lost every
        -- position M28 knew: r15dev3-4242-A had none standing at 20:00)
        -- (round 16, section 3: the UEF seat's umbrella, shields and missile defence over the base's standing area,
        -- no gun line; the Riptides a home reserve of K.raidMin fighting only inside it; the pickets kept as eyes)
        w.shield = K.uefShields
        w.tmd = math.max(K.uefTmd, math.ceil(Launchers(st, S) / K.launchersPerTmd))
        w.raider = K.raidMin
        -- (round 19, r19Outlet: no raids, no raid group: the 16 Riptides were the first 5,120 mass out of the T2 factories
        -- and stood at home)
        if not K.raids and Outlet(st, 'Raid') then w.raider = 0 end
        w.picket = K.pickets
    end
    -- (the tier-2 land factories the duel group needs to come up within K.duelMinutes, for the economy's calculator to
    -- read (ecoLive, P4's): st.r15.wantT2Fac; nothing is spent here)
    if S.aeon then
        local need = w.launcher * Cost(S, 'launcher', 240) + w.scout * Cost(S, 'scout', 12)
        S.wantT2Fac = math.max(1, math.ceil(need / (K.facMassPerMinute * K.duelMinutes)))
    else
        S.wantT2Fac = math.max(1, math.ceil(w.raider * Cost(S, 'raider', 320) / (K.facMassPerMinute * K.raidMinutes)))
    end
    return w
end

-- the set's buildings of ours by the umbrella (begun or standing) and the builds ordered for it, by kind
local function Have(st, S)
    local p = S.p
    local have, done = {}, 0
    for _, kind in { 'pd', 'shield', 'tmd' } do
        local n = 0
        for _, u in (st.brain:GetUnitsAroundPoint(S.cats[kind], { p.x, 0, p.z }, K.setR, 'Ally') or {}) do
            if not Gone(u) and u:GetArmy() == st.index then
                n = n + 1
                if u:GetFractionComplete() >= 1 then done = done + 1 end
            end
        end
        have[kind] = n
    end
    for _, r in (st.reserved or {}) do
        local j = r.job
        if j and j.r15 and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == j and have[j.r15] then
            -- (an order not begun yet: a begun one stands among the buildings already)
            local begun = false
            for _, u in (st.brain:GetUnitsAroundPoint(categories.STRUCTURE, { r.x, 0, r.z }, 1.5, 'Ally') or {}) do
                if not Gone(u) and u:GetUnitId() == j.id then begun = true end
            end
            if not begun then have[j.r15] = have[j.r15] + 1 end
        end
    end
    return have, done
end

-- the place of the i-th of a kind: point defences in rows of 7 across the approach (6 apart, 4 ahead of the point, a
-- row 6 behind the last), the shield on the line, missile defences 5 behind, 6 to either side
local function Slot(S, kind, i)
    local p = S.p
    local px, pz = -p.dz, p.dx
    local ahead, side = 0, 0
    if kind == 'pd' then
        local row = math.floor((i - 1) / 7)
        local k = math.mod(i - 1, 7)
        side = ((math.mod(k, 2) == 0) and 1 or -1) * math.floor((k + 1) / 2) * 6
        ahead = 4 - 6 * row
    elseif kind == 'shield' then
        side = ((math.mod(i, 2) == 0) and 1 or -1) * math.floor(i / 2) * 10
        ahead = -1
    else
        side = (math.mod(i, 2) == 1) and 6 or -6
        ahead = -5 - 6 * math.floor((i - 1) / 2)
    end
    return p.x + p.dx * ahead + px * side, p.z + p.dz * ahead + pz * side
end

-- a tier-2 engineer's build for the set: the kind furthest behind its want (point defences, missile defences, the
-- shield by that order on a tie); true when one was ordered
-- (2026-12-05, the review: the umbrella over the base's standing structures within their launchers' reach) our
-- factories, generators and tier-2/3 extractors losing health while inside the reach of a launcher of theirs remembered
-- are hits (kept K.hitMemory ticks); each hit not under a missile defence of ours (standing, begun or ordered) within
-- that defence's reach wants one by it, and a factory's or generator's not under a shield wants a shield; factories
-- first, then generators, then extractors; placed through FindPlace (AdjBest puts them by generators)
local kHitRank = { factory = 1, power = 2, mex = 3 }
local function Reaches(S, uid, kind)
    S.reachOf = S.reachOf or {}
    local key = uid .. kind
    local r = S.reachOf[key]
    if r then return r end
    r = 0
    local bp = __blueprints[uid] or {}
    if kind == 'tmd' then
        for _, wp in (bp.Weapon or {}) do
            if wp.RangeCategory == 'UWRC_Countermeasure' and (wp.MaxRadius or 0) > r then r = wp.MaxRadius end
        end
    else
        r = (((bp.Defense or {}).Shield or {}).ShieldSize or 0) / 2
    end
    S.reachOf[key] = r
    return r
end

local function Hits(st, S, tick)
    S.hp = S.hp or {}
    S.hits = S.hits or {}
    local launchers = {}
    local T = st.cmd and st.cmd.T
    if T then
        for _, id in T.order do
            local m = T.mem[id]
            if m.mobile and m.uid and not m.air and tick - m.tick <= K.reachMemory and IsMissile(S, m.uid) then
                table.insert(launchers, { x = m.x, z = m.z, r = ((m.stats and m.stats.range) or 60) + K.reachPad })
            end
        end
    end
    local seen = {}
    for _, u in (st.brain:GetListOfUnits(S.cats.watched, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then
            local id = Id(u)
            seen[id] = true
            local hp = u:GetHealth()
            local old = S.hp[id]
            S.hp[id] = hp
            if old and hp < old - 1 then
                local x, z = PosOf(u)
                for _, l in launchers do
                    if Dist(l.x, l.z, x, z) <= l.r then
                        local kind = (EntityCategoryContains(categories.FACTORY, u) and 'factory') or (EntityCategoryContains(categories.ENERGYPRODUCTION, u) and 'power') or 'mex'
                        S.hits[id] = { tick = tick, x = x, z = z, kind = kind, u = u }
                        break
                    end
                end
            end
        end
    end
    for id in S.hp do
        if not seen[id] then S.hp[id] = nil end
    end
    local keep = {}
    for id, h in S.hits do
        if tick - h.tick <= K.hitMemory and not Gone(h.u) then keep[id] = h end
    end
    S.hits = keep
end

-- a place under a defence of ours of that kind (standing, begun, or ordered and not begun) within its reach
local function Covered(st, S, kind, x, z)
    local cat = S.cats[kind]
    for _, u in (st.brain:GetUnitsAroundPoint(cat, { x, 0, z }, 40, 'Ally') or {}) do
        if not Gone(u) and u:GetArmy() == st.index then
            local ux, uz = PosOf(u)
            if Dist(ux, uz, x, z) <= Reaches(S, u:GetUnitId(), kind) - 2 then return true end
        end
    end
    for _, r in (st.reserved or {}) do
        local j = r.job
        if j and j.r15site == kind and r.eng and not Gone(r.eng) and r.eng.ReforgedJob == j and Dist(r.x, r.z, x, z) <= Reaches(S, j.id, kind) - 2 then return true end
    end
    return false
end

-- the hits' wants, the most urgent first: { kind, x, z }
local function Sites(st, S)
    local list = {}
    for _, h in (S.hits or {}) do table.insert(list, h) end
    table.sort(list, function(a, b)
        if kHitRank[a.kind] ~= kHitRank[b.kind] then return kHitRank[a.kind] < kHitRank[b.kind] end
        return Id(a.u) < Id(b.u)
    end)
    local out = {}
    local nT, nS = 0, 0
    for _, h in list do
        if nT < K.siteTmdMax and not Covered(st, S, 'tmd', h.x, h.z) then
            table.insert(out, { kind = 'tmd', x = h.x, z = h.z })
            nT = nT + 1
        elseif h.kind ~= 'mex' and nS < K.siteShieldMax and not Covered(st, S, 'shield', h.x, h.z) then
            table.insert(out, { kind = 'shield', x = h.x, z = h.z })
            nS = nS + 1
        end
    end
    return out
end

local function StartBuild(st, A, eng)
    local S = State(st)
    -- (the hit structures' cover first)
    local sites = Sites(st, S)
    for _, t in sites do
        local id = Pick(st, eng, S.cats[t.kind])
        if id and A.Danger(st, t.x, t.z, 25) <= K.danger then
            local px, pz = A.FindPlace(st, id, t.x, t.z, 0, 3)
            if px and A.Build(st, eng, 'r13def', id, px, pz, 600) then
                if eng.ReforgedJob then eng.ReforgedJob.r15site = t.kind end
                S.n.sites = (S.n.sites or 0) + 1
                return true
            end
        end
    end
    local w = S.want
    if not (w and S.p) then return false end
    -- (round 20: no new piece at home while a point stands, unless home is attacked)
    if st.front and st.front.stands and not st.front.homeUnder then return false end
    local have = Have(st, S)
    local best, bestShare
    -- (2026-12-05: the protection first on a tie, missile defence, then the shield, then the guns: the UEF guns died as
    -- they came up)
    for _, kind in { 'tmd', 'shield', 'pd' } do
        if w[kind] > 0 and have[kind] < w[kind] then
            local share = have[kind] / w[kind]
            if (not best) or share < bestShare then best, bestShare = kind, share end
        end
    end
    if not best then return false end
    local id = Pick(st, eng, S.cats[best])
    if not id then return false end
    local x, z = Slot(S, best, have[best] + 1)
    if A.Danger(st, x, z, 25) > K.danger then return false end
    local px, pz = A.FindPlace(st, id, x, z, 0, 4)
    if not px then return false end
    if not A.Build(st, eng, 'r13def', id, px, pz, 600) then return false end
    if eng.ReforgedJob then eng.ReforgedJob.r15 = best end
    return true
end

-- (r15s-777-A/B: the set's job had no tier-2 engineer free all game, 58 to 74 tier-1 engineers idle) a tier-1 (or any)
-- engineer helps a set building begun and not finished, the nearest; true when ordered
local function StartHelp(st, A, eng)
    local S = State(st)
    if not S.p then return false end
    local ex, ez = PosOf(eng)
    local best, bd
    for _, u in (st.brain:GetUnitsAroundPoint(S.cats.set, { S.p.x, 0, S.p.z }, K.setR, 'Ally') or {}) do
        if not Gone(u) and u:GetArmy() == st.index and u:GetFractionComplete() < 1 then
            local x, z = PosOf(u)
            local d = Dist(x, z, ex, ez)
            if (not bd) or d < bd or (d == bd and Id(u) < Id(best)) then best, bd = u, d end
        end
    end
    if not best then return false end
    local x, z = PosOf(best)
    if A.Danger(st, x, z, 25) > K.danger then return false end
    IssueRepair({ eng }, best)
    eng.ReforgedJob = { kind = 'r13def', id = best:GetUnitId(), x = x, z = z, tick = st.tick, r15help = true }
    return true
end

-- the board jobs (eco/defence.lua's Jobs, under r13Def's share: room); Done is the defence provider's
function Jobs(st, A, zone, out, Done, room)
    if not (st.L and st.L.r15Siege) then return end
    local S = State(st)
    S.A = A
    Cats(st, S)
    if not (S.want and Point(st, S)) then return end
    -- (the help: any tier, while a set building stands unfinished; it spends nothing new)
    if (S.unfinished or 0) > 0 then
        table.insert(out, {
            key = 'def:siegehelp', priority = K.helpPrio, zone = zone, bp = 5 * K.helpN, minTech = 1, x = S.p.x, z = S.p.z, maxEngineers = K.helpN,
            Start = function(st2, A2, eng)
                local ok, res = pcall(StartHelp, st2, A2, eng)
                if ok and res then
                    S.n.helped = (S.n.helped or 0) + 1
                    return true
                end
                return false
            end,
            Done = Done,
        })
    end
    local key = 'def:siege'
    if not S.short then return end
    local active = S.active and st.tick - S.active < K.maxAge
    local resting = S.empty and st.tick - S.empty < K.rest
    if not (active or (room and not resting)) then return end
    table.insert(out, {
        key = key, priority = K.jobPrio, zone = zone, bp = 5 * K.jobN, minTech = 2, x = S.p.x, z = S.p.z, maxEngineers = K.jobN,
        Start = function(st2, A2, eng)
            local ok, res = pcall(StartBuild, st2, A2, eng)
            if ok and res then
                S.active = st2.tick
                S.n.started = S.n.started + 1
                return true
            end
            if not ok and S.errors < 3 then
                S.errors = S.errors + 1
                WARN('Reforged AI: army ' .. st2.index .. ', r15 siege build: ' .. tostring(res))
            end
            S.empty = st2.tick
            S.n.refused = S.n.refused + 1
            return false
        end,
        Done = Done,
    })
end

-- our tier-1 army's mass (no engineers, scouts or the commander)
local function T1Mass(st, S)
    if S.t1Tick == st.tick then return S.t1 end
    local m = 0
    for _, u in (st.brain:GetListOfUnits(S.cats.t1army, false) or {}) do
        if not Gone(u) then m = m + (((__blueprints[u:GetUnitId()] or {}).Economy or {}).BuildCostMass or 0) * u:GetFractionComplete() end
    end
    S.t1Tick, S.t1 = st.tick, m
    return m
end

-- the duel group by kind: launchers (all of ours), and the scouts and flak made for it; orders not begun yet counted
local function DuelHave(st, S)
    local n = { launcher = 0, scout = 0, flak = 0, eng = 0, raider = 0, picket = 0 }
    if S.aeon then
        for _, u in (st.brain:GetListOfUnits(S.cats.launcher, false) or {}) do
            if not Gone(u) then n.launcher = n.launcher + 1 end
        end
    end
    for _, u in (st.brain:GetListOfUnits(S.cats.scout + S.cats.flak + S.cats.raider, false) or {}) do
        local k = u.R15Duel
        if not Gone(u) and (k == 'scout' or k == 'flak' or k == 'raider' or k == 'picket') then n[k] = n[k] + 1 end
    end
    for _, f in (st.brain:GetListOfUnits(S.cats.t2fac, false) or {}) do
        local o = f.R15Order
        if o and not Gone(f) and st.tick - o.tick < K.orderAge and n[o.kind] then n[o.kind] = n[o.kind] + 1 end
    end
    return n
end

-- (ai.lua's Factories, a land factory's turn, after its engineer rules) true when this rule took the turn: an Aeon
-- tier-2 factory makes what the duel group lacks; a tier-1 factory makes no army once a tier-2 land factory stands and
-- our tier-1 army weighs K.t1Cap
function Land(st, f)
    if not (st.L and st.L.r15Siege) or (st.tick or 0) < K.from then return false end
    local S = State(st)
    if not S.A then return false end
    local C = Cats(st, S)
    local tech = S.A.Fact(f:GetUnitId()).tech or 1
    if tech >= 2 and S.want and not f.R15Order then
        local have = DuelHave(st, S)
        -- (the set's builders: K.builders tier-2 engineers while the set lacks a building)
        local kind
        if S.short and (st.brain:GetCurrentUnits(C.t2eng) or 0) + have.eng < K.builders then
            kind = 'eng'
        else
            -- (the duel group, or the raid group and its pickets: the kind furthest behind its want)
            local bs
            for _, k in (S.aeon and { 'launcher', 'scout', 'flak' } or { 'picket', 'raider' }) do
                if S.want[k] > 0 and have[k] < S.want[k] then
                    local share = have[k] / S.want[k]
                    if (not kind) or share < bs then kind, bs = k, share end
                end
            end
        end
        if kind then
            local id
            -- [r17-2a] (r17Picks: the raider by role, of the army's own faction, and the set's engineer a full one)
            if kind == 'raider' and st.L.r17Picks then id = Pick(st, f, C.raider, 'fast')
            elseif kind == 'raider' and f:CanBuild(K.raidId) then id = K.raidId
            elseif kind == 'picket' then id = Pick(st, f, C.scout)
            else id = Pick(st, f, (kind == 'eng') and C.t2eng or C[kind], (kind == 'eng') and 'engineer' or nil) end
            if id then
                IssueBuildFactory({ f }, id, 1)
                f.R15Order = { id = id, kind = kind, tick = st.tick }
                st.spent[(kind == 'eng') and 'engineers' or 'army'] = (st.spent[(kind == 'eng') and 'engineers' or 'army'] or 0) + (((__blueprints[id] or {}).Economy or {}).BuildCostMass or 0)
                S.n.orders = S.n.orders + 1
                if kind == 'eng' then S.n.builders = (S.n.builders or 0) + 1 end
                return true
            end
        end
    end
    -- (round 19, r19Outlet: with oT1Stop T2+ land factories standing the T1 ones make no tanks: they go up. Anti-air goes on,
    -- also over the cap on the T1 army; tanks while the store is full, the
    -- units' account stands high (Ow6: four T1 ones idle from 14:00 to 28:00 with no step wanted) or the enemy stands at home)
    local G = tech <= 1 and Outlet(st, 'T1')
    if G and (st.brain:GetCurrentUnits(C.t2fac) or 0) > 0 then
        local stop = (st.brain:GetCurrentUnits(C.t2fac) or 0) >= G.K.oT1Stop and (st.massRatio or 0) < 0.7 and not G.Credit(st)
        if G.CapFill(st) >= G.K.oCap or ((stop or T1Mass(st, S) >= K.t1Cap) and G.Threat(st) < 0.6) then
            local aa = categories.LAND * categories.MOBILE * categories.ANTIAIR - categories.ENGINEER
            if AirSeen(st) and G.CapFill(st) < G.K.oCap
                and (st.brain:GetCurrentUnits(aa) or 0) < 0.12 * (st.brain:GetCurrentUnits(C.walker) or 0) then
                local id = Pick(st, f, aa * categories.TECH1)
                if id then
                    IssueBuildFactory({ f }, id, 1)
                    st.spent.army = (st.spent.army or 0) + (((__blueprints[id] or {}).Economy or {}).BuildCostMass or 0)
                    return true
                end
            end
            S.n.idle = S.n.idle + 1
            return true
        end
    end
    if tech <= 1 and (st.brain:GetCurrentUnits(C.t2fac) or 0) > 0 and T1Mass(st, S) >= K.t1Cap then
        S.n.idle = S.n.idle + 1
        return true
    end
    return false
end

-- spotters first (see the head)
local function WeaponReach(S, u, i, w)
    S.reach = S.reach or {}
    local key = u:GetUnitId() .. '#' .. i
    local r = S.reach[key]
    if r ~= nil then return r end
    r = false
    local ok, bp = pcall(function() return w:GetBlueprint() end)
    if ok and bp then
        local caps = (bp.FireTargetLayerCapsTable or {}).Land or ''
        local rc = bp.RangeCategory or ''
        local label = string.lower(bp.Label or '')
        if (bp.Damage or 0) > 0 and (bp.MaxRadius or 0) > 0 and string.find(caps, 'Land') and rc ~= 'UWRC_AntiAir' and rc ~= 'UWRC_Countermeasure'
            and not On(bp.ManualFire) and not On(bp.CountedProjectile) and (bp.EnergyRequired or 0) <= 0 and not On(bp.DummyWeapon)
            and label ~= 'deathweapon' and bp.WeaponCategory ~= 'Death' and bp.WeaponCategory ~= 'Kamikaze' then
            r = { bp.MaxRadius, bp.MinRadius or 0 }
        end
    end
    S.reach[key] = r
    return r
end

local function Spot(st, S)
    local brain = st.brain
    local C = S.cats
    local cx, cz = st.mapW / 2, st.mapH / 2
    local list = {}
    for _, s in (brain:GetUnitsAroundPoint(C.enemyScout, { cx, 0, cz }, math.sqrt(cx * cx + cz * cz) + 10, 'Enemy') or {}) do
        if not Gone(s) then table.insert(list, s) end
    end
    if not list[1] then return end
    table.sort(list, ById)
    local pos, seen, ours = {}, {}, {}
    for i = 1, table.getn(list) do
        local s = list[i]
        local x, z = PosOf(s)
        pos[i] = { x = x, z = z, u = s }
        for _, u in (brain:GetUnitsAroundPoint(C.armed, { x, 0, z }, K.spotR, 'Ally') or {}) do
            if not Gone(u) and u:GetArmy() == st.index then
                local id = Id(u)
                if not seen[id] then
                    seen[id] = true
                    table.insert(ours, u)
                end
            end
        end
    end
    S.n.scouts = math.max(S.n.scouts, table.getn(list))
    table.sort(ours, ById)
    for _, u in ours do
        -- (a raider on its launchers is left on them: launchers first, then scouts)
        if not Gone(u) and u:GetFractionComplete() >= 1 and not u.R15Raiding then
            local ux, uz = PosOf(u)
            local okN, n = pcall(function() return u:GetWeaponCount() end)
            for i = 1, ((okN and n) or 0) do
                local okW, w = pcall(function() return u:GetWeapon(i) end)
                if okW and w then
                    local r = WeaponReach(S, u, i, w)
                    if r then
                        local cur
                        pcall(function() cur = w:GetCurrentTarget() end)
                        local onScout = false
                        if cur and type(cur) == 'table' and cur.GetUnitId then
                            local okS, yes = pcall(function() return (not Gone(cur)) and EntityCategoryContains(categories.SCOUT, cur) end)
                            onScout = okS and yes
                        end
                        if not onScout then
                            local best, bd
                            for j = 1, table.getn(pos) do
                                local p = pos[j]
                                local d = Dist(ux, uz, p.x, p.z)
                                if d <= r[1] and d >= r[2] and ((not bd) or d < bd) and not Gone(p.u) then best, bd = p.u, d end
                            end
                            if best then
                                local okT = pcall(function() w:SetTargetEntity(best) end)
                                if okT then S.n.spot = S.n.spot + 1 end
                            end
                        end
                    end
                end
            end
        end
    end
end

-- the units the duel group's orders went to (a factory's unit, once begun, takes its order's kind)
local function Mark(st, S)
    for _, f in (st.brain:GetListOfUnits(S.cats.t2fac, false) or {}) do
        local o = f.R15Order
        if o and not Gone(f) then
            local okF, u = pcall(function() return f:GetFocusUnit() end)
            if not okF then u = nil end
            if not (u and type(u) == 'table' and u.GetUnitId and not Gone(u)) then u = f.UnitBeingBuilt end
            if u and type(u) == 'table' and u.GetUnitId and not Gone(u) and u ~= f and u:GetUnitId() == o.id then
                if o.kind ~= 'eng' then u.R15Duel = o.kind end
                f.R15Order = nil
            elseif st.tick - o.tick >= K.orderAge then
                f.R15Order = nil
            end
        end
    end
    if S.aeon then
        for _, u in (st.brain:GetListOfUnits(S.cats.launcher, false) or {}) do
            if not Gone(u) and not u.R15Duel then u.R15Duel = 'launcher' end
        end
    end
end

-- a unit's ground reach (its weapons' longest that hits land)
local function Reach(S, u)
    S.ureach = S.ureach or {}
    local id = u:GetUnitId()
    local r = S.ureach[id]
    if r then return r end
    r = 0
    for _, wp in ((u:GetBlueprint() or {}).Weapon or {}) do
        local caps = (wp.FireTargetLayerCapsTable or {}).Land or ''
        if (wp.Damage or 0) > 0 and string.find(caps, 'Land') and wp.RangeCategory ~= 'UWRC_AntiAir' and (wp.MaxRadius or 0) > r then r = wp.MaxRadius end
    end
    S.ureach[id] = r
    return r
end

-- (the review: r14Army's useful part folded in) the duel group's stance, round 14 F1's model
-- (ReforgedFast.Battle4 through shadow.lua) as r14Army chose it: the group against their units within K.stanceR of its
-- target, M28's walkers kiting where they have reach and room (Shadow.MarkKite), ours on attack-move and on kiting, the
-- better margin taken; asked every K.stanceEvery ticks or on a new target; 'kite' without the model or a target. A
-- stance only: Battle4 gates no fight here (the review, until C2's refit passes)
local function ShadowMod(S)
    if S.shadow == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/shadow.lua')
        S.shadow = (ok and m) or false
    end
    return S.shadow or nil
end

local function Stance(st, S, units, target)
    if not target then return 'kite' end
    local tick = GetGameTick()
    local key = Id(target)
    if S.stance and S.stanceKey == key and tick - (S.stanceTick or 0) < K.stanceEvery then return S.stance end
    S.stanceTick, S.stanceKey, S.stance = tick, key, 'kite'
    local fast = rawget(_G, 'ReforgedFast')
    local Sh = ShadowMod(S)
    if not (fast and fast.Battle4 and Sh and Sh.Fight and Sh.SeenAll and Sh.MarkKite) then return S.stance end
    local tx, tz = PosOf(target)
    local foes = {}
    for _, e in (st.brain:GetUnitsAroundPoint(categories.MOBILE - categories.ENGINEER, { tx, 0, tz }, K.stanceR, 'Enemy') or {}) do
        if not Gone(e) then table.insert(foes, e) end
    end
    table.sort(foes, ById)
    local okO, ours = pcall(Sh.SeenAll, units)
    local okT, theirs = pcall(Sh.SeenAll, foes)
    if not (okO and okT and ours[1] and theirs[1]) then return S.stance end
    pcall(Sh.MarkKite, ours, theirs, tx, tz)
    local best
    for _, stance in { 'attack', 'kite' } do
        local ok, lo, lt, mo, mt = pcall(Sh.Fight, ours, theirs, { seconds = K.stanceSeconds, dt = 0.2, stance = { ours = stance } })
        if ok and lo then
            local m = ((mo - lo) - (mt - lt)) / math.max(1, mo + mt)
            if (not best) or m > best then best, S.stance = m, stance end
        end
    end
    S.n['stance_' .. S.stance] = (S.n['stance_' .. S.stance] or 0) + 1
    return S.stance
end

-- the duel group (see the head)
local function Duel(st, S)
    local p = S.p
    if not p then return end
    local brain = st.brain
    local units = {}
    for _, u in (brain:GetListOfUnits(S.cats.launcher + S.cats.scout + S.cats.flak, false) or {}) do
        if not Gone(u) and u.R15Duel and u:GetFractionComplete() >= 1 then table.insert(units, u) end
    end
    if not units[1] then return end
    table.sort(units, ById)
    -- (what to fight: the nearest of their land units within K.duelR of the umbrella)
    local target, td
    for _, e in (brain:GetUnitsAroundPoint(categories.LAND * categories.MOBILE, { p.x, 0, p.z }, K.duelR, 'Enemy') or {}) do
        if not Gone(e) then
            local ex, ez = PosOf(e)
            local d = Dist(ex, ez, p.x, p.z)
            if (not td) or d < td or (d == td and Id(e) < Id(target)) then target, td = e, d end
        end
    end
    local tx, tz
    if target then tx, tz = PosOf(target) end
    local hx, hz = S.coverAt[1], S.coverAt[2]
    local kite = Stance(st, S, units, target) == 'kite'
    for _, u in units do
        local reach = Reach(S, u)
        if u.R15Duel == 'scout' or reach < K.scoutReach then reach = K.scoutReach end
        local ux, uz = PosOf(u)
        local near, nd
        for _, e in (brain:GetUnitsAroundPoint(S.cats.walker, { ux, 0, uz }, reach, 'Enemy') or {}) do
            if not Gone(e) then
                local ex, ez = PosOf(e)
                local d = Dist(ex, ez, ux, uz)
                if (not nd) or d < nd then near, nd = e, d end
            end
        end
        local state = u.R15State
        if state == 'back' then
            if (not kite) or (not near) or nd >= K.kiteOn * reach then state = nil end
        end
        if state ~= 'back' then
            if kite and near and nd < K.kiteAt * reach then
                local nx, nz = PosOf(near)
                local d = math.max(0.1, nd)
                local bx = math.max(4, math.min(st.mapW - 4, ux + (ux - nx) / d * K.kiteStep))
                local bz = math.max(4, math.min(st.mapH - 4, uz + (uz - nz) / d * K.kiteStep))
                IssueClearCommands({ u })
                IssueMove({ u }, { bx, GetTerrainHeight(bx, bz), bz })
                u.R15State = 'back'
                S.n.kite = S.n.kite + 1
            elseif target then
                if state ~= 'on' or u.R15Target ~= Id(target) then
                    IssueClearCommands({ u })
                    IssueAggressiveMove({ u }, { tx, GetTerrainHeight(tx, tz), tz })
                    u.R15State = 'on'
                    u.R15Target = Id(target)
                    S.n.attack = S.n.attack + 1
                end
            elseif state ~= 'home' or Dist(ux, uz, hx, hz) > 25 then
                if Dist(ux, uz, hx, hz) > 10 then
                    IssueClearCommands({ u })
                    IssueMove({ u }, { hx, GetTerrainHeight(hx, hz), hz })
                end
                u.R15State = 'home'
                u.R15Target = nil
            end
        else
            u.R15State = 'back'
        end
    end
end

-- a unit's weapons onto the nearest of a list within reach (the list's units alive; one already on any of them is left
-- there): true when one was set
local function OnFirst(S, u, list)
    if not list[1] then return false end
    local ux, uz = PosOf(u)
    local okN, n = pcall(function() return u:GetWeaponCount() end)
    local set = false
    for i = 1, ((okN and n) or 0) do
        local okW, w = pcall(function() return u:GetWeapon(i) end)
        if okW and w then
            local r = WeaponReach(S, u, i, w)
            if r then
                local cur
                pcall(function() cur = w:GetCurrentTarget() end)
                local on = false
                for j = 1, table.getn(list) do
                    if cur == list[j] then on = true end
                end
                if not on then
                    local best, bd
                    for j = 1, table.getn(list) do
                        local t = list[j]
                        if not Gone(t) then
                            local tx, tz = PosOf(t)
                            local d = Dist(ux, uz, tx, tz)
                            if d <= r[1] and d >= r[2] and ((not bd) or d < bd) then best, bd = t, d end
                        end
                    end
                    if best and pcall(function() w:SetTargetEntity(best) end) then set = true end
                else
                    set = true
                end
            end
        end
    end
    return set
end

-- (U5, the UEF seat) the raid group and its pickets (see the head)
local function Raid(st, S)
    local brain = st.brain
    local tick = GetGameTick()
    local raiders, pickets = {}, {}
    for _, u in (brain:GetListOfUnits(S.cats.raider + S.cats.scout, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then
            if u.R15Duel == 'raider' then table.insert(raiders, u) elseif u.R15Duel == 'picket' then table.insert(pickets, u) end
        end
    end
    table.sort(raiders, ById)
    table.sort(pickets, ById)
    -- (the pickets on their approach line)
    if S.p then
        for i = 1, table.getn(pickets) do
            local u = pickets[i]
            local out = K.picketOut[math.min(i, table.getn(K.picketOut))]
            local px, pz = st.x + S.p.dx * out, st.z + S.p.dz * out
            local ux, uz = PosOf(u)
            if Dist(ux, uz, px, pz) > 12 and (u.R15Tick or -999) + 100 <= tick then
                IssueClearCommands({ u })
                IssueMove({ u }, { px, GetTerrainHeight(px, pz), pz })
                u.R15Tick = tick
            end
        end
    end
    local hx, hz = st.x, st.z
    if S.coverAt then hx, hz = S.coverAt[1], S.coverAt[2] end
    local R = S.raid
    if R then
        local hp, hp0 = 0, 0
        for _, u in raiders do
            if u.R15Raid == R.id then
                hp = hp + u:GetHealth()
                hp0 = hp0 + u:GetMaxHealth()
            end
        end
        local left, launchersLeft = 0, 0
        local Ls, Ss = {}, {}
        local lx, lz = 0, 0
        for _, t in R.targets do
            if not Gone(t.u) then
                left = left + 1
                if t.launcher then
                    launchersLeft = launchersLeft + 1
                    table.insert(Ls, t.u)
                    local x, z = PosOf(t.u)
                    lx, lz = lx + x, lz + z
                else
                    table.insert(Ss, t.u)
                end
            end
        end
        -- (the arena's way, U5: attack-move at the body, each raider's weapons on a launcher in reach first, then a
        -- scout; the move follows the launchers every K.raidRetarget ticks)
        local mine = {}
        for _, u in raiders do
            if u.R15Raid == R.id then
                table.insert(mine, u)
                if not OnFirst(S, u, Ls) then OnFirst(S, u, Ss) end
            end
        end
        if launchersLeft == 0 and not R.lGone then R.lGone = tick end
        if launchersLeft > 0 and mine[1] and tick - (R.moved or 0) >= K.raidRetarget then
            lx, lz = lx / launchersLeft, lz / launchersLeft
            IssueClearCommands(mine)
            IssueAggressiveMove(mine, { lx, GetTerrainHeight(lx, lz), lz })
            R.moved = tick
        end
        local why
        if tick - R.tick >= K.raidMax then why = 'time'
        elseif left == 0 then why = 'targets gone'
        elseif launchersLeft == 0 and tick - (R.lGone or tick) >= K.raidScouts then why = 'launchers gone'
        elseif hp0 > 0 and hp < K.raidHp * R.hp0 then why = 'hurt' end
        if why then
            local mine = {}
            for _, u in raiders do
                if u.R15Raid == R.id then table.insert(mine, u) end
                u.R15Raiding, u.R15Raid = nil, nil
            end
            if mine[1] then
                IssueClearCommands(mine)
                IssueMove(mine, { hx, GetTerrainHeight(hx, hz), hz })
            end
            S.raid = nil
            S.raidRest = tick + K.raidRest
            S.n.raidEnds = (S.n.raidEnds or 0) + 1
            S.n.lKilled = (S.n.lKilled or 0) + (R.nL - launchersLeft)
            LOG(string.format('Reforged r15 army %d: %s raid %d ends (%s): %d of %d raiders back, launchers killed %d of %d, %d of %d targets left', st.index,
                Clock(tick), R.id, why, table.getn(mine), R.n, R.nL - launchersLeft, R.nL, left, table.getn(R.targets)))
        end
        return
    end
    -- (idle: the group gathers at home; not while it defends)
    for _, u in raiders do
        if not u.R15Home and not S.defend then
            IssueClearCommands({ u })
            IssueMove({ u }, { hx, GetTerrainHeight(hx, hz), hz })
            u.R15Home = true
        end
    end
    -- (2026-12-05, the review: a home reserve first. Their land units at our base (K.defendR of home) or by one of
    -- our extractors within K.defendMexFar (K.defendMex of it), seen now: the group attack-moves at the nearest when
    -- it outweighs what stands within K.defendNear of it K.defendOdds times; home again after K.defendMax ticks or
    -- with nothing of theirs left by the place)
    local Dd = S.defend
    if Dd then
        local any = false
        for _, e in (brain:GetUnitsAroundPoint(categories.LAND * categories.MOBILE - categories.ENGINEER, { Dd.x, 0, Dd.z }, K.defendNear, 'Enemy') or {}) do
            if not Gone(e) then
                any = true
                break
            end
        end
        if tick - Dd.tick >= K.defendMax or not any then
            if raiders[1] then
                IssueClearCommands(raiders)
                IssueMove(raiders, { hx, GetTerrainHeight(hx, hz), hz })
            end
            for _, u in raiders do u.R15Home = true end
            S.defend = nil
        end
        return
    end
    if raiders[1] then
        local mexes = {}
        for _, m in (st.mexes or {}) do
            if not Gone(m) then
                local mx, mz = PosOf(m)
                if Dist(mx, mz, st.x, st.z) <= K.defendMexFar then table.insert(mexes, { x = mx, z = mz }) end
            end
        end
        local best, bd
        for _, e in (brain:GetUnitsAroundPoint(categories.LAND * categories.MOBILE - categories.ENGINEER - categories.SCOUT, { st.x, 0, st.z }, K.defendMexFar + K.defendMex, 'Enemy') or {}) do
            if not Gone(e) then
                local ex, ez = PosOf(e)
                local dh = Dist(ex, ez, st.x, st.z)
                -- (round 16: the reserve fights only inside the umbrella: at home or by the set)
                local near = dh <= K.defendR or (S.p and Dist(ex, ez, S.p.x, S.p.z) <= K.umbrellaR)
                if not near then
                    for _, mm in mexes do
                        if Dist(ex, ez, mm.x, mm.z) <= K.defendMex then
                            near = true
                            break
                        end
                    end
                end
                if near and ((not bd) or dh < bd or (dh == bd and Id(e) < Id(best))) then best, bd = e, dh end
            end
        end
        if best then
            local ex, ez = PosOf(best)
            local theirs = 0
            for _, e in (brain:GetUnitsAroundPoint(categories.LAND * categories.MOBILE - categories.ENGINEER, { ex, 0, ez }, K.defendNear, 'Enemy') or {}) do
                if not Gone(e) then theirs = theirs + (((__blueprints[e:GetUnitId()] or {}).Economy or {}).BuildCostMass or 0) end
            end
            local mass = 0
            for _, u in raiders do mass = mass + (((__blueprints[u:GetUnitId()] or {}).Economy or {}).BuildCostMass or 0) * u:GetHealth() / math.max(1, u:GetMaxHealth()) end
            if mass >= K.defendOdds * theirs then
                IssueClearCommands(raiders)
                IssueAggressiveMove(raiders, { ex, GetTerrainHeight(ex, ez), ez })
                for _, u in raiders do u.R15Home = nil end
                S.defend = { tick = tick, x = ex, z = ez }
                S.n.defends = (S.n.defends or 0) + 1
                return
            end
        end
    end
    -- (round 16, section 3: no raid on their main body; the raids killed no launcher in the games)
    if not K.raids then return end
    if S.raidRest and tick < S.raidRest then return end
    -- (never a formed siege: their units near home (S.siege) mean avoid)
    if S.siege >= K.minSiege then return end
    -- (ready at K.raidReady of the least group: p3u5-777-A waited for 75% of a want grown to 40 and first went at 18:47,
    -- into 23 launchers, killing none)
    if table.getn(raiders) < math.max(4, math.floor(K.raidReady * K.raidMin)) then return end
    -- (their body: launchers seen in the last K.raidSeen ticks within K.raidR of home)
    local T = st.cmd and st.cmd.T
    if not T then return end
    local L = {}
    local cx, cz = 0, 0
    for _, id in T.order do
        local m = T.mem[id]
        if m.mobile and m.uid and m.unit and not m.air and not m.naval and tick - m.tick <= K.raidSeen and not Gone(m.unit)
            and Dist(m.x, m.z, st.x, st.z) <= K.raidR and IsMissile(S, m.uid) then
            table.insert(L, m)
            cx, cz = cx + m.x, cz + m.z
        end
    end
    local nL = table.getn(L)
    if nL == 0 then return end
    cx, cz = cx / nL, cz / nL
    -- (2026-12-05: only a body still far out on its approach, not yet in reach of our base)
    if Dist(cx, cz, st.x, st.z) < K.raidFar then return end
    -- (only a body our group outweighs (K.raidOdds; U5 was 5,120 against 5,017): their mobile land units seen within
    -- K.bodyMassR of its launchers)
    local body = 0
    for _, id in T.order do
        local m = T.mem[id]
        if m.mobile and m.land and not m.air and tick - m.tick <= K.raidSeen and Dist(m.x, m.z, cx, cz) <= K.bodyMassR then
            body = body + ((m.stats and m.stats.mass) or 0)
        end
    end
    local ours = 0
    for _, u in raiders do ours = ours + (((__blueprints[u:GetUnitId()] or {}).Economy or {}).BuildCostMass or 0) * u:GetHealth() / math.max(1, u:GetMaxHealth()) end
    if ours < K.raidOdds * body then
        S.n.outweighed = (S.n.outweighed or 0) + 1
        return
    end
    -- (never a body with their commander in it: C2's U5 check (b), his 20 escorts and overcharge wiped the raid out in
    -- 53 s, 0 of 10, exclusion reaches no help. His last seen place within K.acuNear of the body (60 and a few seconds'
    -- walk), seen in the last K.acuMemory ticks: no raid, the body is waited out until it walks away from him. He is
    -- never a target, nor chased)
    for _, id in T.order do
        local m = T.mem[id]
        if m.command and tick - m.tick <= K.acuMemory and Dist(m.x, m.z, cx, cz) <= K.acuNear then
            S.n.acuNear = (S.n.acuNear or 0) + 1
            return
        end
    end
    local scouts = {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.scout and m.mobile and m.unit and tick - m.tick <= K.raidSeen and not Gone(m.unit) and Dist(m.x, m.z, cx, cz) <= K.bodyR then
            table.insert(scouts, m)
        end
    end
    -- (the nearest to our group first)
    local gx, gz = 0, 0
    for _, u in raiders do
        local ux, uz = PosOf(u)
        gx, gz = gx + ux, gz + uz
    end
    gx, gz = gx / table.getn(raiders), gz / table.getn(raiders)
    local function near(a, b)
        local da, db = Dist(a.x, a.z, gx, gz), Dist(b.x, b.z, gx, gz)
        if da ~= db then return da < db end
        return Id(a.unit) < Id(b.unit)
    end
    table.sort(L, near)
    table.sort(scouts, near)
    S.raidN = (S.raidN or 0) + 1
    local R2 = { id = S.raidN, tick = tick, targets = {}, n = table.getn(raiders), hp0 = 0, nL = nL }
    for _, m in L do table.insert(R2.targets, { u = m.unit, launcher = true }) end
    for _, m in scouts do table.insert(R2.targets, { u = m.unit }) end
    IssueClearCommands(raiders)
    IssueAggressiveMove(raiders, { cx, GetTerrainHeight(cx, cz), cz })
    R2.moved = tick
    for _, u in raiders do
        u.R15Raiding, u.R15Raid, u.R15Home = true, R2.id, nil
        R2.hp0 = R2.hp0 + u:GetMaxHealth()
    end
    S.raid = R2
    S.n.raids = (S.n.raids or 0) + 1
    LOG(string.format('Reforged r15 army %d: %s raid %d: %d raiders (%.0f mass) at their body by %.0f,%.0f (%.0f from home, %.0f mass seen): %d launchers, %d scouts', st.index,
        Clock(tick), R2.id, R2.n, ours, cx, cz, Dist(cx, cz, st.x, st.z), body, nL, table.getn(scouts)))
end

-- (round 16, section 3: no unit of ours stands in their missile reach outside our cover) their indirect-fire units of
-- reach 30 and more remembered (K.reachMemory ticks; threat.lua keeps a mobile unit 90 s), as circles of
-- their reach and K.reachPad; the cover: within K.umbrellaR of the set once a missile defence or shield of it stands
local function ReachMap(st, S, tick)
    local T = st.cmd and st.cmd.T
    local out = {}
    if T then
        for _, id in T.order do
            local m = T.mem[id]
            local s = m.stats
            if s and s.dps > 0 and (s.acc or 1) < 1 and (s.range or 0) >= 30 and ((not m.mobile) or tick - m.tick <= K.reachMemory) then
                table.insert(out, { x = m.x, z = m.z, r = s.range + K.reachPad })
            end
        end
    end
    S.reach, S.reachTick = out, tick
end

-- true when (x, z) stands in their remembered missile or artillery reach and outside our cover (for the board's and
-- reclaim's engineer places: import('/moho64ui/reforged/eco/siege.lua').InReach(st, x, z))
function InReach(st, x, z)
    local S = st and st.r15
    if not (S and S.reach) then return false end
    if S.cover and S.p and Dist(x, z, S.p.x, S.p.z) <= K.umbrellaR then return false end
    for _, t in S.reach do
        if Dist(t.x, t.z, x, z) <= t.r then return true end
    end
    return false
end

-- idle engineers standing in reach outside the cover go to the cover (or home), K.engMoves at most a sweep
local function Engineers(st, S)
    local hx, hz = st.x, st.z
    if S.cover then hx, hz = S.cover[1], S.cover[2] end
    local n = 0
    for _, e in (st.engineers or {}) do
        if n >= K.engMoves then break end
        if not Gone(e) and e:IsIdleState() then
            local x, z = PosOf(e)
            -- (round 20: not the crew of a point the army covers)
            if Dist(x, z, hx, hz) > 15 and InReach(st, x, z) and not (st.front and st.front.cover and import('/moho64ui/reforged/eco/front.lua').Crew(e)) then
                IssueClearCommands({ e })
                IssueMove({ e }, { hx, GetTerrainHeight(hx, hz), hz })
                n = n + 1
            end
        end
    end
    S.n.engMoved = (S.n.engMoved or 0) + n
end

-- the minute line
local function Say(st, S)
    local w = S.want or {}
    local have, done = { pd = 0, shield = 0, tmd = 0 }, 0
    if S.p then have, done = Have(st, S) end
    local duel = DuelHave(st, S)
    LOG(string.format('Reforged r15 army %d: %s siege near home %d (largest %d); %s; set wanted pd %d shield %d tmd %d, had %d/%d/%d (%d built); duel wanted %d/%d/%d, had %d/%d/%d; tier-1 army %d (cap %s); last minute: spotter shots set %d (their scouts seen %d), duel orders %d, tier-1 turns idle %d, kites %d, attacks %d, set builds %d (refused %d), helps %d, builders ordered %d; stance asked: attack %d, kite %d; raid group %d/%d, pickets %d, raids %d, ended %d, held off by their commander %d, by its weight %d, launchers killed %d, home defences %d, idle engineers moved out of reach %d; structures hit in launcher reach (2 min) %d, uncovered %d, cover builds %d%s',
        st.index, Clock(st.tick), S.siege, S.peak, (({ 'UEF', 'Aeon', 'Cybran', 'Seraphim' })[S.faction or 1] or '?') .. (st.L.r15Siege and (S.aeon and ': umbrella and duel group' or ': umbrella and reserve') or ': spotters first only'), w.pd or 0, w.shield or 0, w.tmd or 0,
        have.pd or 0, have.shield or 0, have.tmd or 0, done, w.launcher or 0, w.scout or 0, w.flak or 0, duel.launcher, duel.scout, duel.flak,
        T1Mass(st, S), ((st.brain:GetCurrentUnits(S.cats.t2fac) or 0) > 0) and 'on' or 'off', S.n.spot, S.n.scouts, S.n.orders, S.n.idle,
        S.n.kite, S.n.attack, S.n.started, S.n.refused, S.n.helped or 0, S.n.builders or 0, S.n.stance_attack or 0, S.n.stance_kite or 0, duel.raider, w.raider or 0, duel.picket, S.n.raids or 0, S.n.raidEnds or 0, S.n.acuNear or 0, S.n.outweighed or 0, S.n.lKilled or 0, S.n.defends or 0, S.n.engMoved or 0, Count(S.hits), S.siteCount or 0, S.n.sites or 0, S.cover and string.format('; cover at %.0f,%.0f', S.cover[1], S.cover[2]) or ''))
    S.n = { spot = 0, scouts = 0, orders = 0, idle = 0, started = 0, refused = 0, kite = 0, attack = 0 }
end

local function Tick(st, S)
    local tick = GetGameTick()
    if st.L.r15Spot then Spot(st, S) end
    if st.L.r15Siege then
        if (not S.siegeTick) or tick - S.siegeTick >= K.siegeEvery then
            S.siegeTick = tick
            S.siege = SiegeMass(st, S)
            if S.siege > S.peak then S.peak = S.siege end
            S.want = Want(st, S)
            if S.want then Point(st, S) end
            if S.p then
                local have, done = Have(st, S)
                local w = S.want
                S.short = w and (have.pd < w.pd or have.shield < w.shield or have.tmd < w.tmd) or false
                local unf = 0
                for _, u in (st.brain:GetUnitsAroundPoint(S.cats.set, { S.p.x, 0, S.p.z }, K.setR, 'Ally') or {}) do
                    if not Gone(u) and u:GetArmy() == st.index and u:GetFractionComplete() < 1 then unf = unf + 1 end
                end
                S.unfinished = unf
                -- (the cover: a missile defence or a shield of ours finished by the set; r15s3-777-B took a ring gun
                -- for it and stood the body under 29 missile launchers, 22.4k lost to missiles)
                local covered = false
                for _, u in (st.brain:GetUnitsAroundPoint(S.cats.tmd + S.cats.shield, { S.p.x, 0, S.p.z }, K.setR, 'Ally') or {}) do
                    if not Gone(u) and u:GetArmy() == st.index and u:GetFractionComplete() >= 1 then covered = true end
                end
                if covered then S.cover = S.coverAt else S.cover = nil end
            end
        end
        Mark(st, S)
        if S.aeon then Duel(st, S) else Raid(st, S) end
        if (not S.reachTick) or tick - S.reachTick >= K.reachEvery then
            ReachMap(st, S, tick)
            Engineers(st, S)
            Hits(st, S, tick)
            S.siteCount = table.getn(Sites(st, S))
            if S.siteCount > 0 then S.short = true end
        end
    end
    if tick - S.said >= K.sayEvery then
        S.said = tick
        Say(st, S)
    end
end

local function Loop(st)
    local S = State(st)
    while not st.brain:IsDefeated() and not st.stopped do
        local ok, err = pcall(Tick, st, S)
        if not ok then
            S.errors = S.errors + 1
            if S.errors <= 3 then WARN('Reforged AI: army ' .. st.index .. ', r15: ' .. tostring(err)) end
        end
        WaitTicks(K.spotEvery)
    end
end

-- (ai.lua's EcoStep) the economy's handle kept, and the loop (spotters, the siege's count, the duel group) started
function Step(st, A)
    if not (st.L and (st.L.r15Spot or st.L.r15Siege)) then return end
    if (st.tick or 0) < K.from then return end
    local S = State(st)
    S.A = A
    Cats(st, S)
    if not S.thread then S.thread = ForkThread(Loop, st) end
end
