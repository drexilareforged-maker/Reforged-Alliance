-- Reforged's Survival mode, the enemy's sites, "pockets" (ours, 2026-12-19). Used by
-- /moho64ui/reforged/survival_sim.lua. Sim only: the sim's own tick and Random.
--
-- From a set wave on the enemy builds structures the players must go and clear, or suffer: a position of long-range
-- artillery that shells their buildings, a strategic missile launcher (the players are told 60 and 30 seconds before
-- each launch, and the panel counts down; they can build anti-missile defence), later at Brutal a game-ender (a Mavor,
-- a Salvation or a Yolona Oss). A pocket stands in an area away from the players' bases and away from every wave's gate,
-- on ground a land unit can reach; the way to it is through enemy troops: its structures have guards (point defences,
-- AA, shields) and a squad of the enemy's units stands there. On a map with markers SURVIVAL_POCKET_<n> those are the
-- places; otherwise they are chosen from the map's playable area.

local Units = import('/moho64ui/reforged/survival_units.lua')
local Squads = import('/moho64ui/reforged/survival_squads.lua')

local function Alive(u)
    return u and not u.Dead and not u:BeenDestroyed()
end

local function Dist2(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return dx * dx + dz * dz
end

-- Schedule: the wave at which each kind first appears, by difficulty (nil: never), and the waves between the next ones.
-- [fix-surv2] (2026-12-21; players: "the artillery and the missiles come incredibly early", with the default timing 180 s + 90 s a wave
-- the old numbers were artillery at 9 / 12 / 7.5 minutes and the first missile launch at 17 / 23 / 13.5 minutes on hard / normal /
-- brutal.) A site now comes when the tier that can answer it has been unlocked: artillery with tech 3, missiles about when the
-- experimentals come (the missile defence of a player is a tech 3 building), a game-ender after that. The first launch of a missile
-- site is later still (FirstLaunch), and a launch never aims at a commander (PickTargetPos).
local Schedule = {
    easy   = { arty = 14, nuke = 24, again = 16 },
    normal = { arty = 10, nuke = 18, again = 14 },
    hard   = { arty = 8,  nuke = 14, again = 12, doom = 28 },
    brutal = { arty = 6,  nuke = 11, again = 10, doom = 20 },
}
-- seconds between launches (nuke, game-ender missile), shots re-aimed every few seconds (artillery)
local LaunchEvery = { easy = 420, normal = 300, hard = 210, brutal = 150 }
-- the first launch of a site comes this many times the launch interval after the site is built (it was 0.6 times)
local FirstLaunch = 1.5
local Warn = { 60, 30, 10 }
-- no launch aims within this many units of a player's commander (a launch is a threat to build missile defence against, not a way to end
-- the game by chance); see PickTargetPos
local CommanderSafe = 50
local CommanderBlast = 40   -- (the inner blast of a strategic missile is about 30 units wide)

local function Faction(S)
    return Random(1, 4)
end

-- ---- choosing where ------------------------------------------------------------------------------------------------------

local function Candidates(S, minPlayer, minGate, minPocket, small, clear)
    local out = {}
    if S.pocketMarkers and S.pocketMarkers[1] then
        for i, m in S.pocketMarkers do
            if not m.used then table.insert(out, { x = m.x, z = m.z, marker = m }) end
        end
        if out[1] then return out end
    end
    if S.rsMinSite then minPlayer = S.rsMinSite end
    local x0, z0, x1, z1 = S.rect[1], S.rect[2], S.rect[3], S.rect[4]
    local step = math.max(24, math.floor(small / 18))
    local x = x0 + 40
    while x < x1 - 40 do
        local z = z0 + 40
        while z < z1 - 40 do
            if S.goodGround(x, z) then
                local ok = true
                for _, s in S.starts do
                    if Dist2(x, z, s[1], s[2]) < minPlayer * minPlayer then ok = false; break end
                end
                if ok then
                    for _, g in S.allGates do
                        if Dist2(x, z, g.x, g.z) < minGate * minGate then ok = false; break end
                    end
                end
                if ok then
                    for _, p in S.pockets do
                        if p.x and Dist2(x, z, p.x, p.z) < minPocket * minPocket then ok = false; break end
                    end
                end
                if ok and clear then   -- (the surprises' sites and those of the long game: not in the middle of what a player has built out there)
                    for _, t in S.targets do
                        if t.u and not t.walks and Dist2(x, z, t.pos[1], t.pos[3]) < clear * clear then ok = false; break end
                    end
                end
                if ok then table.insert(out, { x = x, z = z }) end
            end
            z = z + step
        end
        x = x + step
    end
    return out
end

local function Nearest(S, x, z)
    local best, bd
    for _, s in S.starts do
        local d = Dist2(x, z, s[1], s[2])
        if not bd or d < bd then best, bd = s, d end
    end
    return best, bd and math.sqrt(bd) or 0
end

local function ChooseSite(S, kind, range, near)
    local width, height = S.rect[3] - S.rect[1], S.rect[4] - S.rect[2]
    local small = math.min(width, height)
    local desired = math.max(160, math.min(420, small * 0.35), S.rsMinSite and S.rsMinSite + 40 or 0)
    for pass = 1, 4 do
        local f = ({ 1, 0.7, 0.45, 0.25 })[pass]
        local list = Candidates(S, math.max(70, small * 0.18 * f), math.max(60, small * 0.16 * f), 90, small, (near or S.atEdge) and 60)
        -- (artillery must be in reach of a base)
        local scored = {}
        for _, c in list do
            local s, d = Nearest(S, c.x, c.z)
            if near then d = math.sqrt(Dist2(c.x, c.z, near[1], near[2])) end   -- (survival_surprises.lua: in reach of this one player's base)
            if kind == 'nuke' or kind == 'doom' or d <= range * 0.9 then
                table.insert(scored, { c = c, score = math.abs(d - desired) })
            end
        end
        if S.atEdge then   -- (AtEdge: the places nearest to the map's edge come first)
            for _, e in scored do
                e.score = math.min(e.c.x - S.rect[1], S.rect[3] - e.c.x, e.c.z - S.rect[2], S.rect[4] - e.c.z)
            end
        end
        table.sort(scored, function(a, b)
            if a.score ~= b.score then return a.score < b.score end
            if a.c.x ~= b.c.x then return a.c.x < b.c.x end
            return a.c.z < b.c.z
        end)
        S.siteTried = string.format('pass %d: %d candidates, %d in reach of a base (range %d)', pass, table.getn(list), table.getn(scored), range)
        local top = math.min(table.getn(scored), 6)
        for tries = 1, top do
            local pick = scored[Random(1, top)].c
            -- (a map's own pocket marker is trusted: the map's maker put it there)
            local reach = pick.marker and true or S.canReach(pick.x, pick.z)
            if reach ~= false then return pick end
        end
        if scored[1] then
            for k = 1, math.min(table.getn(scored), 8) do
                local reach = scored[k].c.marker and true or S.canReach(scored[k].c.x, scored[k].c.z)
                if reach ~= false then return scored[k].c end
            end
        end
    end
    return nil
end

-- a place for a surprise's launcher in reach of one player's base: one a land unit can walk to, else (an island) any dry one
function SiteFor(S, brain, range)
    local x, z = brain:GetArmyStartPos()
    if not x then return nil end
    -- (the map's own pocket markers stay free for the big sites)
    local marks, reach = S.pocketMarkers, S.canReach
    S.pocketMarkers = nil
    local site = ChooseSite(S, 'tml', range, { x, z })
    if not site then
        S.canReach = function() return true end
        site = ChooseSite(S, 'tml', range, { x, z })
    end
    S.pocketMarkers, S.canReach = marks, reach
    return site
end

-- ---- building one --------------------------------------------------------------------------------------------------------------

local function Put(S, army, id, x, z, hp)
    if not Units.KnownId(id) then return nil end
    x, z = S.clamp(x, z)
    local ok, u = pcall(CreateUnitHPR, id, army.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    if not ok or not u then return nil end
    if hp then
        local base = u:GetBlueprint().Defense and u:GetBlueprint().Defense.MaxHealth
        if base and base > 0 then u:SetMaxHealth(base * hp); u:SetHealth(u, base * hp) end
    end
    u.ReforgedPocket = true
    return u
end

local function ArmyOfFaction(S, f)
    for _, a in S.armies do
        if a:GetFactionIndex() == f then return a end
    end
    return S.armies[1]
end

-- the sites' main structure for a kind and a faction
local function SiteId(kind, f)
    local P = Units.Pools.sites[f]
    return P[kind] or Units.Pools.sites[1][kind]
end

-- [fix-surv2] The defence level of a site at wave w: it follows the tiers the waves have unlocked (S.unl), so the guards of a site
-- grow with the game: 1 = the first guards (point defences, anti-air, a shield, a squad), 2 = tactical missile defence and more point
-- defences, 3 = strategic missile defence, a heavy shield, tech 3 anti-air (the tier-3 wave), 4 = a second missile defence, a second
-- heavy shield and an experimental (the experimentals' wave), 5 = a third of each and a second experimental.
local function Level(S, w)
    local U = S.unl
    if w >= U.ex + 6 then return 5 end
    if w >= U.ex then return 4 end
    if w >= U.t3 then return 3 end
    if w >= U.t2 + 1 then return 2 end
    return 1
end

-- missile defence is made with its missiles loaded and on automatic, so it builds the next one by itself (the wave army's economy is full)
local function Arm(u)
    pcall(function() u:GiveNukeSiloAmmo(2) end)
    pcall(function() u:GiveTacticalSiloAmmo(2) end)
    pcall(function() u:SetAutoMode(true) end)
end

local function Ring(S, p, army, id, n, r, a0, hp, arm)
    if not id then return end
    for i = 1, n do
        local a = a0 + (i - 1) * 6.2832 / n
        local u = Put(S, army, id, p.x + r * math.cos(a), p.z + r * math.sin(a), hp)
        if u then
            table.insert(p.all, u)
            if arm then Arm(u) end
        end
    end
end

-- the enemy's land units standing guard (a squad of its own army that holds the site): `mass` is what they may cost
local function Garrison(S, p, mass, w)
    local gf = p.gf
    local t = math.min(3, math.max(1, Units.Stage(S.unl, w)))
    local spec = Units.LandSquad(S, gf, t, mass, w)
    if not spec then return end
    if not p.sq then
        local sq = Squads.NewSquad(S, spec, 0)
        sq.fixed = { pos = { p.x, GetTerrainHeight(p.x, p.z), p.z }, layer = 'Land', key = 'pocket' .. p.index, point = true }
        sq.garrison = true
        p.sq = sq
    end
    local sq = p.sq
    -- (the guard stays small and inside the unit cap: at most 40 (60 for the game-ender), fewer when the cap is near)
    local maxG = math.max(8, math.min(p.kind == 'doom' and 60 or 40, (S.waveCap and S.waveCap() or 500) - S.alive - table.getn(S.pending)))
    local total = 0
    for _, mem in spec.members do total = total + mem.count end
    local keep = total > maxG and (maxG / total) or 1   -- (every kind of the squad keeps its share)
    for _, mem in spec.members do
        for i = 1, math.max(1, math.floor(mem.count * keep + 0.5)) do
            local a = Random(0, 628) / 100
            local r = 34 + Random(0, 18)
            local ux, uz = S.clamp(p.x + r * math.cos(a), p.z + r * math.sin(a))
            local ok, unit = pcall(CreateUnitHPR, mem.id, ArmyOfFaction(S, gf).Name, ux, GetTerrainHeight(ux, uz), uz, 0, a, 0)
            if ok and unit then
                unit.SvRole = mem.role
                unit.SvBorn = GetGameTick()
                unit.SvGarrison = true
                table.insert(sq.units, unit)
                table.insert(S.units, unit)
                S.alive = S.alive + 1
                table.insert(p.all, unit)
            end
        end
    end
end

-- experimentals standing guard (the faction's own: a spider, a megalith, a colossus ...)
local function GarrisonEx(S, p, n)
    local list = Units.Pools.land[p.gf] and Units.Pools.land[p.gf].ex
    if not p.sq or not list or not list[1] then return end
    for i = 1, n do
        local id = list[Random(1, table.getn(list))]
        local a = Random(0, 628) / 100
        local r = 60 + Random(0, 14)
        local ux, uz = S.clamp(p.x + r * math.cos(a), p.z + r * math.sin(a))
        local ok, unit = pcall(CreateUnitHPR, id, ArmyOfFaction(S, p.gf).Name, ux, GetTerrainHeight(ux, uz), uz, 0, a, 0)
        if ok and unit then
            unit.SvRole = 'ex'
            unit.SvBorn = GetGameTick()
            unit.SvGarrison = true
            table.insert(p.sq.units, unit)
            table.insert(S.units, unit)
            S.alive = S.alive + 1
            table.insert(p.all, unit)
        end
    end
end

-- what level `lv` adds to a site (never the same ring spot twice: a radius of its own for each kind of building)
-- (gm: how much of the usual guard squad this level brings: 0 = none; a new site brings the whole squad with its first level)
local function Furnish(S, p, lv, w, gm)
    local army = ArmyOfFaction(S, p.faction)
    local P = Units.Pools.sites[p.faction]
    local kind = p.kind
    local arty = kind == 'arty'
    if lv == 1 then
        local pdN = kind == 'doom' and 8 or (kind == 'nuke' and 6 or 5)
        Ring(S, p, army, P.pd, pdN, 26, 0, 1.5)
        Ring(S, p, army, P.aa, 3, 15, 0.5, 1.5)
        for i = 1, (arty and 1 or 2) do
            local u = Put(S, army, P.shield, p.x + (i - 1.5) * 12, p.z - 12, 1)
            if u then table.insert(p.all, u) end
        end
        if gm > 0 then Garrison(S, p, S.waveBudget(w) * (kind == 'doom' and 0.8 or 0.5) * gm, w) end
    elseif lv == 2 then
        Ring(S, p, army, P.tmd, 2, 21, 1.2, 1.5, true)
        Ring(S, p, army, P.pd, arty and 2 or 3, 29, 0.4, 1.5)
        if gm > 0 then Garrison(S, p, S.waveBudget(w) * 0.2 * gm, w) end
    elseif lv == 3 then
        Ring(S, p, army, P.smd, 1, 36, 2.0, 1.5, true)
        Ring(S, p, army, P.hshield, 1, 44, 3.5, 1)
        Ring(S, p, army, P.sam, 2, 32, 1.0, 1.5)
        Ring(S, p, army, P.pd, 2, 29, 3.4, 1.5)
        if gm > 0 then Garrison(S, p, S.waveBudget(w) * 0.25 * gm, w) end
    elseif lv == 4 then
        Ring(S, p, army, P.smd, arty and 0 or 1, 37, 4.4, 1.5, true)
        Ring(S, p, army, P.hshield, 1, 46, 5.4, 1)
        Ring(S, p, army, P.tmd, 1, 21, 4.0, 1.5, true)
        Ring(S, p, army, P.pd, 2, 30, 5.0, 1.5)
        if gm > 0 then Garrison(S, p, S.waveBudget(w) * 0.25 * gm, w) end
        GarrisonEx(S, p, 1)
    else
        Ring(S, p, army, P.smd, 1, 38, 0.9, 1.5, true)
        Ring(S, p, army, P.hshield, 1, 48, 1.9, 1)
        Ring(S, p, army, P.pd, 2, 31, 2.2, 1.5)
        if gm > 0 then Garrison(S, p, S.waveBudget(w) * 0.25 * gm, w) end
        GarrisonEx(S, p, 1)
    end
end

local function Build(S, kind, w, light)
    local f = Faction(S)
    local id = SiteId(kind, f)
    if not id or not Units.KnownId(id) then return nil end
    local c = Units.Caps(id)
    local range = c.range > 0 and c.range or 400
    local site = ChooseSite(S, kind, range)
    if not site then
        S.note(string.format("no place for a %s pocket at wave %d (%s)", kind, w, tostring(S.siteTried)))
        return nil
    end
    if site.marker then site.marker.used = true end
    local army = ArmyOfFaction(S, f)
    local x, z = site.x, site.z
    local hp = S.diff.boss >= 1.4 and 1.4 or 1
    local gf = f
    if not Units.Pools.land[gf] then gf = 1 end
    local pocket = { kind = kind, x = x, z = z, faction = f, gf = gf, wave = w, state = 'active', guns = {}, all = {}, born = GetGameTick(), nextShot = GetGameTick() + 100,
                     level = 0, index = S.pocketCount }
    local count = 1
    if kind == 'arty' then count = 1 + math.min(2, math.floor(w / 12) + (S.diff.boss >= 1.4 and 1 or 0)) end
    if kind == 'nuke' then count = (S.diff.boss >= 1.4 and w >= 14) and 2 or 1 end
    if light then count = 1 end
    -- (the main structures in a short row)
    for i = 1, count do
        local ox = (i - (count + 1) / 2) * 22
        local u = Put(S, army, id, x + ox, z, hp)
        if u then
            table.insert(pocket.guns, u)
            table.insert(pocket.all, u)
            u.SvPocketKind = kind
        end
    end
    if not pocket.guns[1] then return nil end
    pocket.missile = EntityCategoryContains(categories.NUKE, pocket.guns[1]) and true or false
    -- the guards of every level up to the one this wave has reached
    local lv = Level(S, w)
    if light then lv, pocket.light = math.min(lv, 3), true end   -- (one gun and no experimental: it comes again and again)
    for k = 1, lv do Furnish(S, pocket, k, w, k == 1 and (1 + 0.15 * (lv - 1)) or 0) end
    pocket.level = lv
    S.pocketCount = S.pocketCount + 1
    return pocket
end

-- a site's guards grow as the waves unlock the higher tiers: called each wave for every site still standing
local function Grow(S, p, w)
    local lv = Level(S, w)
    if p.light or lv <= p.level then return end
    for k = p.level + 1, lv do Furnish(S, p, k, w, 1) end
    S.note(string.format("pocket '%s' at (%d, %d) grew to defence level %d at wave %d", p.kind, p.x, p.z, lv, w))
    p.level = lv
end

-- ---- the schedule ---------------------------------------------------------------------------------------------------------------

-- a new site: into the list, told, and its first launch set
local function Stand(S, p, kind, w)
    table.insert(S.pockets, p)
    local dx, dz = p.x - S.center[1], p.z - S.center[2]
    local nearest, dist = Nearest(S, p.x, p.z)
    S.note(string.format("pocket '%s' at wave %d at (%d, %d), %d units from the nearest player start, %s, defence level %d", kind, w, p.x, p.z, dist, S.compass(dx, dz), p.level))
    S.event({ k = 'pocket', type = kind, dir = S.compass(dx, dz), x = p.x, z = p.z, dist = math.floor(dist), w = w })
    if p.missile then
        p.nextLaunch = GetGameTick() + math.floor((LaunchEvery[S.difficulty] or 300) * 10 * (kind == 'doom' and 1.2 or 1) * FirstLaunch)
    end
end

-- a small site near the map's edge (survival_surprises.lua, the long game's pressure); nil when there is no place
function AtEdge(S, kind, w)
    local marks = S.pocketMarkers
    S.pocketMarkers, S.atEdge = nil, true
    local p = Build(S, kind, w, true)
    S.pocketMarkers, S.atEdge = marks, nil
    if p then Stand(S, p, kind, w) end
    return p
end

-- Reforged Survival (rsurv_waves.lua): a small site at least `away` from the player's start; nil when there is no place
function ForDome(S, kind, w, away)
    S.rsMinSite = away
    local p = Build(S, kind, w, true)
    S.rsMinSite = nil
    if p then Stand(S, p, kind, w) end
    return p
end

-- Called as each wave is made: starts the pockets that are due
function OnWave(S, w)
    for _, p in S.pockets do
        if p.state == 'active' then Grow(S, p, w) end
    end
    local sch = Schedule[S.difficulty] or Schedule.normal
    local due = {}
    for _, kind in { 'arty', 'nuke', 'doom' } do
        local first = sch[kind]
        if first and w >= first then
            local k = S.pocketsMade[kind] or 0
            local at = first + k * sch.again
            if kind == 'doom' then at = first + k * 10 * sch.again end
            if (kind ~= 'doom' or k < 1) and w >= at and (S.total == 0 or w < S.total or kind == 'arty') then table.insert(due, kind) end
        end
    end
    for _, kind in due do
        -- (at most three standing at once; the game-ender may be a fourth)
        local standing = 0
        for _, p in S.pockets do if p.state == 'active' and not p.light then standing = standing + 1 end end   -- (the long game's own at the edge take no place)
        if standing < 3 or (kind == 'doom' and standing < 4) then
            S.pocketsMade[kind] = (S.pocketsMade[kind] or 0) + 1
            local p = Build(S, kind, w)
            if p then Stand(S, p, kind, w) end
        end
    end
end

-- ---- every beat ------------------------------------------------------------------------------------------------------------------

-- the distance from (x, z) to the nearest player's commander (nil: none alive)
local function CommanderDistance(S, x, z)
    local best
    for _, brain in S.players do
        for _, c in brain:GetListOfUnits(categories.COMMAND, false) or {} do
            if Alive(c) then
                local q = c:GetPosition()
                local d = math.sqrt(Dist2(x, z, q[1], q[3]))
                if not best or d < best then best = d end
            end
        end
    end
    return best
end

local function TargetCandidates(S, avoidCommanders)
    -- the player structures a shot may aim at (no Random here: it is also asked for the warning)
    local real = {}
    for _, t in S.targets do
        if t.u and Alive(t.u) and not t.walks and (not S.rs or EntityCategoryContains(categories.STRUCTURE, t.u)) then table.insert(real, t) end   -- (S.rs: its targets hold units too)
    end
    if not real[1] then return nil end
    if avoidCommanders then
        -- [fix-surv2] (a missile is a threat to answer with missile defence or a strike, not a roll of the dice on the commander's life:
        -- it aims at a building at least CommanderSafe from every commander; with none, at the one farthest from them, if that is outside
        -- the blast (CommanderBlast); with none, it does not fire this time)
        local cdrs = {}
        for _, brain in S.players do
            for _, c in brain:GetListOfUnits(categories.COMMAND, false) or {} do
                if Alive(c) then table.insert(cdrs, c:GetPosition()) end
            end
        end
        if cdrs[1] then
            local safe, far, farD = {}, nil, -1
            for _, t in real do
                local d2 = nil
                for _, c in cdrs do
                    local q = Dist2(t.pos[1], t.pos[3], c[1], c[3])
                    if not d2 or q < d2 then d2 = q end
                end
                if d2 >= CommanderSafe * CommanderSafe then table.insert(safe, t) end
                if d2 > farD then far, farD = t, d2 end
            end
            if safe[1] then real = safe
            elseif far and farD >= CommanderBlast * CommanderBlast then real = { far }
            else return nil end
        end
    end
    return real
end

local function PickTargetPos(S, avoidCommanders)
    -- a player structure, by chance; the sim's Random
    local real = TargetCandidates(S, avoidCommanders)
    if not real then return nil end
    -- (with the surprises on, every second artillery salvo is for an energy store or a mass fabricator, when there is one)
    if S.surprise and not avoidCommanders and Random(1, 2) == 1 then
        local best = {}
        for _, t in real do
            if t.pull and not t.walks then table.insert(best, t) end
        end
        if best[1] then real = best end
    end
    local t = real[Random(1, table.getn(real))]
    return t.pos
end

local function Living(list)
    local n = 0
    for _, u in list do if Alive(u) then n = n + 1 end end
    return n
end

function Tick(S)
    local now = GetGameTick()
    local nextLaunch
    for _, p in S.pockets do
        if p.state == 'active' then
            local guns = Living(p.guns)
            if guns == 0 then
                p.state = 'cleared'
                S.pocketsCleared = S.pocketsCleared + 1
                S.note(string.format("pocket '%s' cleared at tick %d", p.kind, now))
                S.event({ k = 'pocketDown', type = p.kind })
            elseif not p.missile then
                -- the guns are aimed at the players' buildings and re-aimed now and then
                if now >= p.nextShot then
                    local pos = PickTargetPos(S, S.rs)   -- (Reforged Survival: the guns too keep off the commander)
                    p.nextShot = now + 150 + Random(0, 100)
                    if pos then
                        local live = {}
                        for _, u in p.guns do if Alive(u) then table.insert(live, u) end end
                        IssueClearCommands(live)
                        IssueAttack(live, pos)
                        p.shots = (p.shots or 0) + 1
                    end
                end
            else
                -- a missile launcher: warns, then fires
                if p.nextLaunch then
                    local left = math.ceil((p.nextLaunch - now) / 10)
                    if not nextLaunch or left < nextLaunch then nextLaunch = left end
                    -- (a warning only when the launch has something it may aim at: see TargetCandidates)
                    for _, mark in Warn do
                        if left <= mark and (p.warned or 1000) > mark then
                            p.warned = mark
                            if TargetCandidates(S, true) then S.event({ k = 'nukeWarn', t = mark, type = p.kind }) end
                            break
                        end
                    end
                    if now >= p.nextLaunch then
                        local pos = PickTargetPos(S, true)
                        local fired = 0
                        for _, u in p.guns do
                            if Alive(u) and pos then
                                local ok = pcall(function()
                                    u:GiveNukeSiloAmmo(1)
                                    IssueNuke({ u }, pos)
                                end)
                                if ok then fired = fired + 1 end
                            end
                        end
                        p.warned = nil
                        p.nextLaunch = now + (S.rsLaunchEvery or LaunchEvery[S.difficulty] or 300) * 10
                        if p.kind == 'doom' then p.nextLaunch = now + math.floor((LaunchEvery[S.difficulty] or 300) * 10 * 1.2) end
                        if fired > 0 then
                            p.launches = (p.launches or 0) + 1
                            S.launches = S.launches + 1
                            local dx, dz = pos[1] - S.center[1], pos[3] - S.center[2]
                            S.note(string.format("pocket '%s' launched at (%d, %d) at tick %d, %s from the nearest commander", p.kind, pos[1], pos[3], now, tostring(CommanderDistance(S, pos[1], pos[3]) and math.floor(CommanderDistance(S, pos[1], pos[3])) or 'no commander')))
                            S.event({ k = 'nukeFire', type = p.kind, dir = S.compass(dx, dz), x = pos[1], z = pos[3] })
                        end
                    end
                end
            end
        end
    end
    S.nukeIn = nextLaunch
end

-- what the panel shows: how many sites stand, by kind, and the shortest time to a launch
function Info(S)
    local a, n, d = 0, 0, 0
    for _, p in S.pockets do
        if p.state == 'active' then
            if p.kind == 'arty' then a = a + 1 elseif p.kind == 'nuke' then n = n + 1 else d = d + 1 end
        end
    end
    return a, n, d
end
