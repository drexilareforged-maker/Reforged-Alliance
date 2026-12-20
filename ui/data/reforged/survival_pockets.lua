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
local Schedule = {
    easy   = { arty = 10, nuke = 18, again = 14 },
    normal = { arty = 7,  nuke = 13, again = 12 },
    hard   = { arty = 5,  nuke = 9,  again = 10, doom = 25 },
    brutal = { arty = 4,  nuke = 7,  again = 8,  doom = 16 },
}
-- seconds between launches (nuke, game-ender missile), shots re-aimed every few seconds (artillery)
local LaunchEvery = { easy = 420, normal = 300, hard = 210, brutal = 150 }
local Warn = { 60, 30, 10 }

local function Faction(S)
    return Random(1, 4)
end

-- ---- choosing where ------------------------------------------------------------------------------------------------------

local function Candidates(S, minPlayer, minGate, minPocket, small)
    local out = {}
    if S.pocketMarkers and S.pocketMarkers[1] then
        for i, m in S.pocketMarkers do
            if not m.used then table.insert(out, { x = m.x, z = m.z, marker = m }) end
        end
        if out[1] then return out end
    end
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

local function ChooseSite(S, kind, range)
    local width, height = S.rect[3] - S.rect[1], S.rect[4] - S.rect[2]
    local small = math.min(width, height)
    local desired = math.max(160, math.min(420, small * 0.35))
    for pass = 1, 4 do
        local f = ({ 1, 0.7, 0.45, 0.25 })[pass]
        local list = Candidates(S, math.max(70, small * 0.18 * f), math.max(60, small * 0.16 * f), 90, small)
        -- (artillery must be in reach of a base)
        local scored = {}
        for _, c in list do
            local s, d = Nearest(S, c.x, c.z)
            if kind == 'nuke' or kind == 'doom' or d <= range * 0.9 then
                table.insert(scored, { c = c, score = math.abs(d - desired) })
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

local function Build(S, kind, w)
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
    local P = Units.Pools.sites[f]
    local x, z = site.x, site.z
    local hp = S.diff.boss >= 1.4 and 1.4 or 1
    local pocket = { kind = kind, x = x, z = z, faction = f, wave = w, state = 'active', guns = {}, all = {}, born = GetGameTick(), nextShot = GetGameTick() + 100 }
    local count = 1
    if kind == 'arty' then count = 1 + math.min(2, math.floor(w / 12) + (S.diff.boss >= 1.4 and 1 or 0)) end
    if kind == 'nuke' then count = (S.diff.boss >= 1.4 and w >= 14) and 2 or 1 end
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
    -- guards: a ring of point defences, AA, shields
    local pdN = kind == 'doom' and 8 or (kind == 'nuke' and 6 or 5)
    local ring = 26
    for i = 1, pdN do
        local a = (i - 1) * 6.2832 / pdN
        local u = Put(S, army, P.pd, x + ring * math.cos(a), z + ring * math.sin(a), 1.5)
        if u then table.insert(pocket.all, u) end
    end
    for i = 1, 3 do
        local a = (i - 0.5) * 6.2832 / 3 + 0.5
        local u = Put(S, army, P.aa, x + 15 * math.cos(a), z + 15 * math.sin(a), 1.5)
        if u then table.insert(pocket.all, u) end
    end
    for i = 1, (kind == 'arty' and 1 or 2) do
        local u = Put(S, army, P.shield, x + (i - 1.5) * 12, z - 12, 1)
        if u then table.insert(pocket.all, u) end
    end
    -- a squad of the enemy's army stands guard (land units)
    local stage = Units.Stage(S.unl, w)
    local t = math.min(3, math.max(1, stage))
    local mass = S.waveBudget(w) * (kind == 'doom' and 0.8 or 0.5)
    local gf = f
    if not Units.Pools.land[gf] then gf = 1 end
    local spec = Units.LandSquad(S, gf, t, mass, w)
    if spec then
        local sq = Squads.NewSquad(S, spec, 0)
        sq.fixed = { pos = { x, GetTerrainHeight(x, z), z }, layer = 'Land', key = 'pocket' .. S.pocketCount, point = true }
        sq.garrison = true
        -- (the guard stays small and inside the unit cap: at most 40 (60 for the game-ender), fewer when the cap is near)
        local maxG = math.max(8, math.min(kind == 'doom' and 60 or 40, (S.waveCap and S.waveCap() or 500) - S.alive - table.getn(S.pending)))
        local total = 0
        for _, mem in spec.members do total = total + mem.count end
        local keep = total > maxG and (maxG / total) or 1   -- (every kind of the squad keeps its share)
        for _, mem in spec.members do
            for i = 1, math.max(1, math.floor(mem.count * keep + 0.5)) do
                local a = Random(0, 628) / 100
                local r = 34 + Random(0, 18)
                local ux, uz = S.clamp(x + r * math.cos(a), z + r * math.sin(a))
                local ok, unit = pcall(CreateUnitHPR, mem.id, ArmyOfFaction(S, gf).Name, ux, GetTerrainHeight(ux, uz), uz, 0, a, 0)
                if ok and unit then
                    unit.SvRole = mem.role
                    unit.SvBorn = GetGameTick()
                    unit.SvGarrison = true
                    table.insert(sq.units, unit)
                    table.insert(S.units, unit)
                    S.alive = S.alive + 1
                    table.insert(pocket.all, unit)
                end
            end
        end
    end
    S.pocketCount = S.pocketCount + 1
    return pocket
end

-- ---- the schedule ---------------------------------------------------------------------------------------------------------------

-- Called as each wave is made: starts the pockets that are due
function OnWave(S, w)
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
        for _, p in S.pockets do if p.state == 'active' then standing = standing + 1 end end
        if standing < 3 or (kind == 'doom' and standing < 4) then
            S.pocketsMade[kind] = (S.pocketsMade[kind] or 0) + 1
            local p = Build(S, kind, w)
            if p then
                table.insert(S.pockets, p)
                local dx, dz = p.x - S.center[1], p.z - S.center[2]
                local nearest, dist = Nearest(S, p.x, p.z)
                S.note(string.format("pocket '%s' at wave %d at (%d, %d), %d units from the nearest player start, %s", kind, w, p.x, p.z, dist, S.compass(dx, dz)))
                S.event({ k = 'pocket', type = kind, dir = S.compass(dx, dz), x = p.x, z = p.z, dist = math.floor(dist), w = w })
                if p.missile then
                    p.nextLaunch = GetGameTick() + math.floor((LaunchEvery[S.difficulty] or 300) * 10 * (kind == 'doom' and 1.2 or 1) * 0.6)
                end
            end
        end
    end
end

-- ---- every beat ------------------------------------------------------------------------------------------------------------------

local function PickTargetPos(S)
    -- a player structure, by chance; the sim's Random
    local real = {}
    for _, t in S.targets do
        if t.u and Alive(t.u) then table.insert(real, t) end
    end
    if not real[1] then return nil end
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
                    local pos = PickTargetPos(S)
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
                    for _, mark in Warn do
                        if left <= mark and (p.warned or 1000) > mark then
                            p.warned = mark
                            S.event({ k = 'nukeWarn', t = mark, type = p.kind })
                            break
                        end
                    end
                    if now >= p.nextLaunch then
                        local pos = PickTargetPos(S)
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
                        p.nextLaunch = now + (LaunchEvery[S.difficulty] or 300) * 10
                        if p.kind == 'doom' then p.nextLaunch = now + math.floor((LaunchEvery[S.difficulty] or 300) * 10 * 1.2) end
                        if fired > 0 then
                            p.launches = (p.launches or 0) + 1
                            S.launches = S.launches + 1
                            local dx, dz = pos[1] - S.center[1], pos[3] - S.center[2]
                            S.note(string.format("pocket '%s' launched at (%d, %d) at tick %d", p.kind, pos[1], pos[3], now))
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
