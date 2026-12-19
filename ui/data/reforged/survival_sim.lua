-- Reforged's Survival mode, the simulation's half (ours, 2026-12-19). The interface's half is
-- /moho64ui/reforged/survival.lua; the lobby's options are in our hook of /lua/ui/lobby/lobbyOptions.lua. Reforged
-- games only: the hooks that call this file are in data/fixes-stock/reforged-hook/survival and are never read in a
-- Vanilla game.
--
-- What it is. The players (every human, and the AIs on a human's team) defend against waves of enemy units that come
-- from the map's edges and march on their buildings. The lobby options (all keys start with ReforgedSurvival):
--   ReforgedSurvival            'off' (default) | 'on'
--   ReforgedSurvivalDifficulty  'easy' | 'normal' (default) | 'hard' | 'brutal'
--   ReforgedSurvivalFirstWave   seconds before the first wave (default 180)
--   ReforgedSurvivalInterval    seconds between waves (default 90)
--   ReforgedSurvivalWaves       a number (default 20) | 'endless'
--   ReforgedSurvivalSide        'all' (every edge, default) | 'far' (the side farthest from the players) | 'random'
--   ReforgedSurvivalNests       'on' (default) | 'off'
--
-- The wave army. The lobby's enemy slots ARE the wave army: every AI slot that is not on a human's team (a different
-- team, or no team) is made a "survival army". Its brain gets no AI and no commander and no base: units are made
-- for it by this file alone, and nothing else gives it orders. Humans are all made allies of each other, and so are
-- the AIs on their teams; the survival armies are allies of each other and enemies of everyone else. A game with
-- Survival on but no such slot (or no human) plays as an ordinary skirmish and says so.
--
-- Waves. A countdown, then a wave every Interval seconds. A wave has a budget of mass that grows with its number
-- (1 + 0.2 (n-1) + 0.01 (n-1)^2), the difficulty, and the number of players (a human counts 1, an allied AI a half);
-- the budget is spent on land units and, from wave 3, on aircraft, in tiers that unlock over time (tech 2, tech 3,
-- experimentals; later on harder difficulties). The last wave of a finite game and every 10th wave is a boss wave:
-- experimentals (one, more from wave 20 on) with an escort. Units of a random faction each. Nests (optional): forts
-- at some of the entry points; each living one adds units to every wave at its own place, and the waves are weaker
-- for every nest destroyed. Spawn points are computed from the map's playable area when the game begins, away from
-- the players' start positions, on land the units can walk from (checked with a probe). At most Cap (500) wave units
-- live at once; units a wave cannot fit are not made. The wave army attack-moves to the players' nearest building.
--
-- Win: the last wave of a finite game is destroyed. Lose: every player army is defeated (its commander dies; the
-- game's Victory option decides what defeat is). The score: waves survived.
--
-- Determinism: only the simulation's own Random (synced), the tick, and arithmetic. No clock, no math.random, nothing
-- of this client. Lists are arrays walked in order. The interface hears of it through Sync.ReforgedSurvival.

local DEFAULT_CAP = 500

-- (for the tests: the numbers a test may change)
Tuning = {
    BaseBudget = 700,    -- mass of wave 1 at normal difficulty with one player
    BudgetMul = 1,
    Cap = DEFAULT_CAP,   -- the most wave units alive at once
    PerTick = 12,        -- units made a tick
    SweepTicks = 50,     -- ticks between orders for idle units
}

Difficulties = {
    easy   = { budget = 0.6, tiers = 1.5,  nests = 1, boss = 0.5 },
    normal = { budget = 1.0, tiers = 1.0,  nests = 2, boss = 1.0 },
    hard   = { budget = 1.5, tiers = 0.75, nests = 3, boss = 1.4 },
    brutal = { budget = 2.2, tiers = 0.55, nests = 4, boss = 2.0 },
}

-- The units, by kind, tier and faction (1 UEF, 2 Aeon, 3 Cybran, 4 Seraphim). Ids a game does not have are left
-- out when the mode begins.
local Pools = {
    land = {
        t1 = { { 'uel0201', 'uel0106', 'uel0103' }, { 'ual0201', 'ual0106', 'ual0103' }, { 'url0107', 'url0106', 'url0103' }, { 'xsl0201', 'xsl0103' } },
        t2 = { { 'uel0202', 'uel0203', 'uel0111' }, { 'ual0202', 'ual0111' }, { 'url0202', 'url0203', 'url0111' }, { 'xsl0202', 'xsl0203', 'xsl0111' } },
        t3 = { { 'uel0303', 'uel0304', 'xel0305' }, { 'ual0303', 'ual0304', 'xal0305' }, { 'url0303', 'url0304', 'xrl0305' }, { 'xsl0303', 'xsl0304', 'xsl0305' } },
        ex = { { 'uel0401' }, { 'ual0401' }, { 'url0402', 'xrl0403' }, { 'xsl0401' } },
    },
    air = {
        t1 = { { 'uea0103' }, { 'uaa0103' }, { 'ura0103' }, { 'xsa0103' } },
        t2 = { { 'uea0203' }, { 'uaa0203' }, { 'ura0203' }, { 'xsa0203' } },
        t3 = { { 'uea0305', 'uea0304' }, { 'xaa0306', 'uaa0304' }, { 'xra0305', 'ura0304' }, { 'xsa0304', 'xsa0303' } },
        ex = { {}, { 'uaa0310' }, {}, { 'xsa0402' } },
    },
}
-- The nest: its core and its guards, by faction (a tech 2 and a tech 1 point defense).
local NestUnits = {
    { core = 'ueb2301', guard = 'ueb2101' }, { core = 'uab2301', guard = 'uab2101' },
    { core = 'urb2301', guard = 'urb2101' }, { core = 'xsb2301', guard = 'xsb2101' },
}
local Tiers = { 't1', 't2', 't3', 'ex' }

-- for the tests: what happened, in order
State = nil      -- the running game's state, nil when Survival is not in play
Log = {}
local Roles = nil
local Costs = {}

local function Note(text)
    table.insert(Log, text)
    if table.getn(Log) > 400 then table.remove(Log, 1) end
    LOG("Reforged survival: " .. text)
end

-- ---- who is who -----------------------------------------------------------------------------------------------------

local function Number(v, default, lo, hi)
    local n = tonumber(v)
    if not n then return default end
    if lo and n < lo then n = lo end
    if hi and n > hi then n = hi end
    return n
end

-- whether this game asked for Survival at all (a Reforged skirmish)
function Asked()
    local o = ScenarioInfo and ScenarioInfo.Options
    if type(o) ~= 'table' or o.ReforgedSurvival ~= 'on' or o.ReforgedMode == 'vanilla' then return false end
    if ScenarioInfo.campaignInfo or ScenarioInfo.type == 'campaign' then return false end
    return true
end

-- Roles[armyName] = 'player' | 'survival' | 'civilian'; Roles.humans, Roles.survival (count)
local function RolesOf()
    if Roles then return Roles end
    local setup = ScenarioInfo.ArmySetup or {}
    local teams = {}
    for _, a in setup do
        if a.Human and not a.Civilian and (a.Team or 1) > 1 then teams[a.Team] = true end
    end
    local r = { humans = 0, survival = 0, players = 0 }
    for name, a in setup do
        if a.Civilian then
            r[name] = 'civilian'
        elseif a.Human then
            r[name] = 'player'
            r.humans = r.humans + 1
            r.players = r.players + 1
        elseif (a.Team or 1) > 1 and teams[a.Team] then
            r[name] = 'player'
            r.players = r.players + 1
        else
            r[name] = 'survival'
            r.survival = r.survival + 1
        end
    end
    Roles = r
    return r
end

-- Survival is in play: asked for, with a human and an enemy slot
function Active()
    if not Asked() then return false end
    local r = RolesOf()
    return r.humans > 0 and r.survival > 0
end

function IsSurvivalArmy(name)
    return Active() and RolesOf()[name] == 'survival'
end

-- the brain of a survival army: the game's shared set-up and the economy's state, no AI, no plan
function CreateBrain(self, planName)
    local AIBrain = import('/lua/aibrain.lua').AIBrain
    AIBrain.OnCreateHuman(self, planName)
    self.BrainType = 'AI'
    self.ReforgedSurvival = true
end

-- ---- the map ---------------------------------------------------------------------------------------------------------

local function PlayableRect()
    local md = ScenarioInfo.MapData
    local r = md and md.PlayableRect
    if type(r) == 'table' and r[3] and r[4] then return r[1], r[2], r[3], r[4] end
    local w, h = GetMapSize()
    return 0, 0, w, h
end

-- dry land the units can stand on: not under water, not steep
local function Land(x, z)
    local h = GetTerrainHeight(x, z)
    if GetSurfaceHeight(x, z) > h + 0.25 then return false end
    local dx = GetTerrainHeight(x + 3, z) - GetTerrainHeight(x - 3, z)
    local dz = GetTerrainHeight(x, z + 3) - GetTerrainHeight(x, z - 3)
    return dx < 3 and dx > -3 and dz < 3 and dz > -3
end

local function GoodGround(x, z)
    if not Land(x, z) then return false end
    local r = 8
    return Land(x + r, z) and Land(x - r, z) and Land(x, z + r) and Land(x, z - r)
end

-- the compass word of a step (north is up the screen: a smaller z)
local function Compass(dx, dz)
    local ax, az = math.abs(dx), math.abs(dz)
    local ns = dz < 0 and 'n' or 's'
    local ew = dx > 0 and 'e' or 'w'
    if ax < 0.4142 * az then return ns end
    if az < 0.4142 * ax then return ew end
    return ns .. ew
end

local function Dist2(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return dx * dx + dz * dz
end

-- the places along the playable area's edge, clockwise from the top left: { x, z } every `step` units, `m` inside
local function EdgePoints(x0, z0, x1, z1, m, step)
    local list = {}
    local x, z = x0 + m, z0 + m
    while x < x1 - m do table.insert(list, { x = x, z = z0 + m }); x = x + step end
    z = z0 + m
    while z < z1 - m do table.insert(list, { x = x1 - m, z = z }); z = z + step end
    x = x1 - m
    while x > x0 + m do table.insert(list, { x = x, z = z1 - m }); x = x - step end
    z = z1 - m
    while z > z0 + m do table.insert(list, { x = x0 + m, z = z }); z = z - step end
    return list
end

-- the entry points ("gates") and where they are; S.gates, S.gateSet = the ones in use by the Side option
local function MakeGates(S)
    local x0, z0, x1, z1 = PlayableRect()
    local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    S.rect = { x0, z0, x1, z1 }
    S.center = { cx, cz }
    local starts = {}
    for _, brain in S.players do
        local sx, sz = brain:GetArmyStartPos()
        if sx then table.insert(starts, { sx, sz }) end
    end
    local sumx, sumz = 0, 0
    for _, s in starts do sumx = sumx + s[1]; sumz = sumz + s[2] end
    local nStarts = table.getn(starts)
    local px, pz = cx, cz
    if nStarts > 0 then px, pz = sumx / nStarts, sumz / nStarts end
    S.playerCentre = { px, pz }
    local width, height = x1 - x0, z1 - z0
    local small = math.min(width, height)

    local all = EdgePoints(x0, z0, x1, z1, 14, 20)
    local good = {}
    for i, p in all do
        if GoodGround(p.x, p.z) then table.insert(good, { x = p.x, z = p.z, index = i }) end
    end
    -- away from the players' starts: a third of the short side (80 at least), less until some place is left
    local safe = math.max(80, small * 0.3)
    local far = {}
    while true do
        far = {}
        for _, p in good do
            local ok = true
            for _, s in starts do
                if Dist2(p.x, p.z, s[1], s[2]) < safe * safe then ok = false; break end
            end
            if ok then table.insert(far, p) end
        end
        if table.getn(far) >= 2 or safe < 20 then break end
        safe = safe * 0.8
    end
    if not far[1] then far = good end
    S.safeDistance = safe
    S.edgeCandidates = table.getn(all)
    S.edgeGood = table.getn(good)
    if not far[1] then
        -- no dry land on the edge at all: the corners, for the aircraft (the land units are left out)
        S.airOnly = true
        far = {}
        for i, p in all do
            if math.mod(i, math.max(1, math.floor(table.getn(all) / 8))) == 0 then table.insert(far, { x = p.x, z = p.z, index = i }) end
        end
        if not far[1] then far = { { x = cx, z = cz, index = 1 } } end
    end

    -- probe: a gate must be somewhere a walking unit can reach the players from (up to 24 places, evenly spread)
    if not S.airOnly and starts[1] then
        local step = math.max(1, math.floor(table.getn(far) / 24))
        local probed, passed = {}, {}
        local army = S.armies[1]
        local ok = pcall(function()
            for i = 1, table.getn(far), step do
                local p = far[i]
                -- (the player's start nearest to the place)
                local best, bd = starts[1], nil
                for _, s in starts do
                    local d = Dist2(p.x, p.z, s[1], s[2])
                    if not bd or d < bd then best, bd = s, d end
                end
                local probe = CreateUnitHPR('uel0106', army.Name, p.x, GetTerrainHeight(p.x, p.z), p.z, 0, 0, 0)
                local reach = probe:CanPathTo({ best[1], GetTerrainHeight(best[1], best[2]), best[2] })
                probe:Destroy()
                table.insert(probed, p)
                if reach then table.insert(passed, p) end
            end
        end)
        if ok and passed[1] then
            far = passed
            S.probe = string.format("%d of %d places reach a player start", table.getn(passed), table.getn(probed))
        elseif ok then
            S.probe = string.format("none of %d places was shown to reach a player start: all kept", table.getn(probed))
        else
            S.probe = "no probe"
        end
    end

    -- gates by the Side option
    local n = table.getn(far)
    local perimeter = 2 * (width + height)
    local count = math.min(8, math.max(2, math.floor(perimeter / 600)))
    local function Evenly(k)
        local chosen, seen = {}, {}
        for i = 1, k do
            local pick = far[math.floor((i - 1) * n / k) + 1]
            if pick and not seen[pick] then seen[pick] = true; table.insert(chosen, pick) end
        end
        return chosen
    end
    local set = {}
    if S.side == 'far' then
        -- the farthest place from the players' middle, then up to two more among the farthest third, spread apart
        local ranked = {}
        for _, p in far do table.insert(ranked, p) end
        table.sort(ranked, function(a, b)
            local da, db = Dist2(a.x, a.z, px, pz), Dist2(b.x, b.z, px, pz)
            if da ~= db then return da > db end
            return a.index < b.index
        end)
        local top = math.max(1, math.floor(table.getn(ranked) / 3))
        local gap = perimeter / 6
        for i = 1, top do
            local p = ranked[i]
            local ok = true
            for _, q in set do
                if Dist2(p.x, p.z, q.x, q.z) < gap * gap then ok = false; break end
            end
            if ok then table.insert(set, p) end
            if table.getn(set) >= 3 then break end
        end
        if not set[1] then set = { ranked[1] } end
    else
        set = Evenly(count)
    end
    S.gates = {}
    for i, p in set do
        local vx, vz = cx - p.x, cz - p.z
        local len = math.sqrt(vx * vx + vz * vz)
        if len < 1 then vx, vz, len = 0, 1, 1 end
        table.insert(S.gates, {
            x = p.x, z = p.z, ix = vx / len, iz = vz / len, dir = Compass(p.x - cx, p.z - cz),
            away = Dist2(p.x, p.z, px, pz), used = 0,
        })
    end
end

-- ---- units -----------------------------------------------------------------------------------------------------------

local function Known(id)
    if Costs[id] ~= nil then return Costs[id] > 0 end
    local ok, bp = pcall(GetUnitBlueprintByName, id)
    local c = ok and bp and bp.Economy and bp.Economy.BuildCostMass
    Costs[id] = (c and c > 0) and c or 0
    return Costs[id] > 0
end

local function Cost(id)
    Known(id)
    return Costs[id] > 0 and Costs[id] or 100
end

-- Pools without the ids this game lacks
local function FilterPools()
    local made = {}
    for kind, tiers in Pools do
        made[kind] = {}
        for tier, factions in tiers do
            made[kind][tier] = {}
            for f = 1, 4 do
                made[kind][tier][f] = {}
                for _, id in factions[f] do
                    if Known(id) then table.insert(made[kind][tier][f], id) end
                end
            end
        end
    end
    return made
end

-- a random unit id of this kind and tier, of a faction that has one; nil when none
local function PickUnit(S, kind, tier)
    local pool = S.pool[kind][tier]
    local factions = {}
    for f = 1, 4 do
        if pool[f][1] then table.insert(factions, f) end
    end
    if not factions[1] then return nil end
    local f = factions[Random(1, table.getn(factions))]
    local list = pool[f]
    return list[Random(1, table.getn(list))], f
end

local function HasTier(S, kind, tier)
    local pool = S.pool[kind][tier]
    return pool[1][1] or pool[2][1] or pool[3][1] or pool[4][1]
end

local function IsAirId(S, id)
    for _, t in Tiers do
        for f = 1, 4 do
            for _, x in S.pool.air[t][f] do
                if x == id then return true end
            end
        end
    end
    return false
end

-- the waves at which the tiers unlock
local function Unlocks(S)
    local f = S.diff.tiers
    local t2 = math.max(2, math.floor(4 * f + 0.5))
    local t3 = math.max(t2 + 3, math.floor(10 * f + 0.5))
    local ex = math.max(t3 + 5, math.floor(20 * f + 0.5))
    return { t1 = 1, t2 = t2, t3 = t3, ex = ex }
end

local function Weights(S, w)
    local u = Unlocks(S)
    return {
        t1 = math.max(1, 8 - w * 0.6),
        t2 = w >= u.t2 and math.min(6, (w - u.t2 + 1) * 1.2) or 0,
        t3 = w >= u.t3 and math.min(8, (w - u.t3 + 1) * 1.0) or 0,
        ex = w >= u.ex and math.min(2.5, (w - u.ex + 1) * 0.5) or 0,
    }
end

-- the budget of wave w (before nests)
local function WaveBudget(S, w)
    local g = 1 + 0.2 * (w - 1) + 0.01 * (w - 1) * (w - 1)
    return Tuning.BaseBudget * g * S.diff.budget * S.playerMul * Tuning.BudgetMul
end

local function IsBoss(S, w)
    if S.total > 0 and w == S.total then return true end
    return w >= 10 and math.mod(w, 10) == 0
end

-- Spends `budget` on `kind` ('land' | 'air') for wave w: a list of { id, count, tier } (higher tiers first)
local function Compose(S, kind, w, budget)
    local out = {}
    if budget <= 0 then return out end
    local weights = Weights(S, w)
    local sum = 0
    for _, t in Tiers do
        if HasTier(S, kind, t) then sum = sum + weights[t] else weights[t] = 0 end
    end
    if sum <= 0 then return out end
    for i = table.getn(Tiers), 1, -1 do
        local t = Tiers[i]
        if weights[t] > 0 then
            local share = budget * weights[t] / sum
            local key = kind .. t
            local have = share + (S.carry[key] or 0)
            local kinds = have > 4000 and 2 or 1
            local spent = 0
            for k = 1, kinds do
                local id = PickUnit(S, kind, t)
                if id then
                    local c = Cost(id)
                    local n = math.floor((have / kinds) / c)
                    if n > 0 then
                        table.insert(out, { id = id, count = n, tier = t })
                        spent = spent + n * c
                    end
                end
            end
            S.carry[key] = math.min(have - spent, 30000)
        end
    end
    return out
end

-- the whole of a wave: { groups = { { id, count, tier, boss, where } }, boss = bool, budget }
local function PlanWave(S, w)
    local plan = { groups = {}, boss = IsBoss(S, w), w = w }
    local budget = WaveBudget(S, w) + S.held
    S.held = 0
    plan.budget = budget
    local escort = plan.boss and 0.6 or 1
    local living = 0
    for _, n in S.nests do if n.alive then living = living + 1 end end
    local base = budget * escort
    local bonus = 0
    if S.nestsOn then
        base = base * 0.8
        bonus = budget * escort * 0.12   -- each living nest adds this, at its own place
    end
    local airShare = 0
    if S.airOnly then airShare = 1 elseif w >= 3 then airShare = math.min(0.3, 0.04 * (w - 2)) end
    plan.land = Compose(S, 'land', w, base * (1 - airShare))
    plan.air = Compose(S, 'air', w, base * airShare)
    plan.nest = {}
    for i, n in S.nests do
        if n.alive then
            plan.nest[i] = {
                land = Compose(S, 'land', w, bonus * (1 - airShare)),
                air = Compose(S, 'air', w, bonus * airShare),
            }
        end
    end
    plan.bosses = {}
    if plan.boss then
        local count = math.min(4, 1 + math.floor((w - 1) / 10))
        for i = 1, count do
            local kind = 'land'
            if HasTier(S, 'air', 'ex') then
                if Random(1, 4) == 1 then kind = 'air' end
            end
            if S.airOnly then kind = 'air' end
            local id = PickUnit(S, kind, 'ex')
            if not id then id = PickUnit(S, 'land', 'ex') end
            if id then table.insert(plan.bosses, id) end
        end
    end
    return plan
end

-- ---- making units ----------------------------------------------------------------------------------------------------

local function Alive(u)
    return u and not u.Dead and not u:BeenDestroyed()
end

local function Clamp(S, x, z)
    local r = S.rect
    if x < r[1] + 6 then x = r[1] + 6 elseif x > r[3] - 6 then x = r[3] - 6 end
    if z < r[2] + 6 then z = r[2] + 6 elseif z > r[4] - 6 then z = r[4] - 6 end
    return x, z
end

-- a place for the next unit at `g` (a gate or a nest: x, z, ix, iz, used)
local function Slot(S, g, air)
    local k = g.used
    g.used = k + 1
    local cols, spacing = 14, 4
    local col = math.mod(k, cols) - (cols - 1) / 2
    local row = math.floor(k / cols)
    local depth = row * spacing + 4
    local x = g.x + g.ix * depth - g.iz * col * spacing
    local z = g.z + g.iz * depth + g.ix * col * spacing
    x, z = Clamp(S, x, z)
    if not air and not Land(x, z) then x, z = g.x, g.z end
    return x, z
end

local function NearestTarget(S, x, z)
    local best, bd = nil, nil
    for _, t in S.targets do
        local d = Dist2(x, z, t[1], t[3])
        if not bd or d < bd then best, bd = t, d end
    end
    return best
end

-- where the players' buildings are: their structures; else any unit; else their start positions
local function RefreshTargets(S)
    local list = {}
    for _, brain in S.players do
        if not brain:IsDefeated() then
            for _, u in brain:GetListOfUnits(categories.STRUCTURE - categories.WALL, false) or {} do
                if table.getn(list) >= 600 then break end
                if Alive(u) then table.insert(list, u:GetPosition()) end
            end
        end
    end
    if not list[1] then
        for _, brain in S.players do
            if not brain:IsDefeated() then
                for _, u in brain:GetListOfUnits(categories.ALLUNITS - categories.WALL, false) or {} do
                    if table.getn(list) >= 200 then break end
                    if Alive(u) then table.insert(list, u:GetPosition()) end
                end
            end
        end
    end
    if not list[1] then
        for _, brain in S.players do
            local sx, sz = brain:GetArmyStartPos()
            if sx then table.insert(list, { sx, GetTerrainHeight(sx, sz), sz }) end
        end
    end
    S.targets = list
    S.targetsAt = GetGameTick()
end

local function Orders(S, units)
    if not units[1] then return end
    if not S.targets[1] or GetGameTick() - S.targetsAt > 50 then RefreshTargets(S) end
    local p = units[1]:GetPosition()
    local t = NearestTarget(S, p[1], p[3])
    if t then IssueAggressiveMove(units, t) end
end

-- queues the units of one batch: `list` = { { id, count } }, at `g`; `bossHP` = a multiplier for each (nil: none)
local function Queue(S, list, g, group)
    for _, item in list do
        for i = 1, item.count do
            table.insert(S.pending, { id = item.id, g = g, group = group, boss = item.boss })
            group.left = group.left + 1
        end
    end
end

local function NextArmy(S)
    S.nextArmy = S.nextArmy + 1
    if S.nextArmy > table.getn(S.armies) then S.nextArmy = 1 end
    return S.armies[S.nextArmy]
end

-- makes up to Tuning.PerTick pending units while there is room under the cap
local function MakePending(S)
    local made = 0
    while S.pending[1] and made < Tuning.PerTick and S.alive < Tuning.Cap do
        local job = table.remove(S.pending, 1)
        local air = job.group.air
        local x, z = Slot(S, job.g, air)
        local army = NextArmy(S)
        local y = GetTerrainHeight(x, z)
        if air then y = y + 6 end
        local yaw = 0
        local ok, unit = pcall(CreateUnitHPR, job.id, army.Name, x, y, z, 0, yaw, 0)
        if ok and unit then
            unit.ReforgedWave = job.group.wave
            if job.boss then
                local hp = unit:GetBlueprint().Defense and unit:GetBlueprint().Defense.MaxHealth
                if hp and hp > 0 then
                    local mul = S.diff.boss * math.min(1, 0.4 + 0.06 * job.group.wave)
                    unit:SetMaxHealth(hp * mul)
                    unit:SetHealth(unit, hp * mul)
                end
                unit.ReforgedBoss = true
                S.bosses = S.bosses + 1
            end
            table.insert(S.units, unit)
            table.insert(job.group.units, unit)
            S.alive = S.alive + 1
            S.spawned = S.spawned + 1
        else
            WARN("Reforged survival: could not make " .. tostring(job.id) .. ": " .. tostring(unit))
        end
        job.group.left = job.group.left - 1
        made = made + 1
        if job.group.left == 0 then
            Orders(S, job.group.units)
            job.group.done = true
        end
    end
    return made
end

local function Event(S, e)
    table.insert(S.events, e)
end

-- spreads `count` of a plan item over the gates
local function Share(gates, count, shift)
    local out = {}
    local g = table.getn(gates)
    for i = 1, g do
        local n = math.floor(count / g)
        if math.mod(i - 1 + shift, g) < math.mod(count, g) then n = n + 1 end
        out[i] = n
    end
    return out
end

local function SpawnWave(S, w)
    local plan = PlanWave(S, w)
    local alive, queued = S.alive, table.getn(S.pending)
    if alive + queued >= Tuning.Cap then
        S.held = math.min(S.held + plan.budget, plan.budget * 3)
        Note(string.format("wave %d held at tick %d: %d wave units alive, %d waiting, the cap is %d", w, GetGameTick(), alive, queued, Tuning.Cap))
        Event(S, { k = 'held', w = w, alive = alive, cap = Tuning.Cap })
        S.wave = w
        return
    end
    local gates = S.gates
    local use = gates
    if S.side == 'random' then use = { gates[Random(1, table.getn(gates))] } end
    for _, g in gates do g.used = 0 end
    for _, n in S.nests do n.used = 0 end
    local landN, airN, bossN = 0, 0, 0
    local dirs, seen = {}, {}
    local function Add(g)
        if not seen[g.dir] then seen[g.dir] = true; table.insert(dirs, g.dir) end
    end
    local shift = w
    -- the bosses first (they take room first), each at a gate in turn
    for i, id in plan.bosses do
        local g = use[math.mod(i - 1 + w, table.getn(use)) + 1]
        local group = { wave = w, units = {}, left = 0, air = IsAirId(S, id) }
        Queue(S, { { id = id, count = 1, boss = true } }, g, group)
        bossN = bossN + 1
        Add(g)
    end
    local function Items(kind, items, targets, air)
        for _, item in items do
            local split = Share(targets, item.count, shift)
            for i, g in targets do
                if split[i] > 0 then
                    local group = { wave = w, units = {}, left = 0, air = air }
                    Queue(S, { { id = item.id, count = split[i] } }, g, group)
                    if air then airN = airN + split[i] else landN = landN + split[i] end
                    Add(g)
                end
            end
        end
    end
    Items('land', plan.land, use, false)
    Items('air', plan.air, use, true)
    for i, n in S.nests do
        local p = plan.nest[i]
        if p then
            Items('land', p.land, { n }, false)
            Items('air', p.air, { n }, true)
        end
    end
    -- (what does not fit under the cap is left out, the last queued first)
    local over = alive + table.getn(S.pending) - Tuning.Cap
    if over > 0 then
        for i = 1, over do table.remove(S.pending) end
    end
    S.wave = w
    S.lastSpawnTick = GetGameTick()
    local total = landN + airN + bossN
    Note(string.format("wave %d%s at tick %d: %d units (land %d, air %d, boss %d%s), budget %d, from %s; %d alive before",
        w, plan.boss and " (boss)" or "", GetGameTick(), total - math.max(0, over), landN, airN, bossN,
        over > 0 and (", " .. over .. " left out for the cap") or "", plan.budget, table.concat(dirs, ","), alive))
    S.survived = w - 1
    Event(S, { k = 'wave', w = w, units = total, boss = plan.boss, air = airN > 0, dirs = dirs, bosses = bossN })
end

-- ---- nests -----------------------------------------------------------------------------------------------------------

local function MakeNests(S)
    S.nests = {}
    if not S.nestsOn then return end
    local want = math.min(S.diff.nests, table.getn(S.gates))
    -- the gates farthest from the players first
    local order = {}
    for i, g in S.gates do table.insert(order, { i = i, g = g }) end
    table.sort(order, function(a, b)
        if a.g.away ~= b.g.away then return a.g.away > b.g.away end
        return a.i < b.i
    end)
    for k = 1, want do
        local g = order[k].g
        local f = Random(1, 4)
        local def = NestUnits[f]
        local nx, nz = Clamp(S, g.x + g.ix * 26, g.z + g.iz * 26)
        local nest = { x = nx, z = nz, ix = g.ix, iz = g.iz, dir = g.dir, units = {}, alive = false, used = 0 }
        local army = S.armies[1]
        local function Put(id, x, z, hp)
            if not Known(id) then return nil end
            x, z = Clamp(S, x, z)
            local ok, u = pcall(CreateUnitHPR, id, army.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            if not ok or not u then return nil end
            if hp then
                local base = u:GetBlueprint().Defense and u:GetBlueprint().Defense.MaxHealth
                if base and base > 0 then u:SetMaxHealth(base * hp); u:SetHealth(u, base * hp) end
            end
            u.ReforgedNest = true
            table.insert(nest.units, u)
            return u
        end
        nest.core = Put(def.core, nx, nz, 6)
        if nest.core then
            nest.alive = true
            -- (guards: four light and two heavier, round the core)
            local lx, lz = -nest.iz, nest.ix
            Put(def.guard, nx + lx * 9, nz + lz * 9)
            Put(def.guard, nx - lx * 9, nz - lz * 9)
            Put(def.guard, nx + nest.ix * 9, nz + nest.iz * 9)
            Put(def.guard, nx - nest.ix * 9, nz - nest.iz * 9)
            Put(def.core, nx + lx * 16, nz + lz * 16)
            Put(def.core, nx - lx * 16, nz - lz * 16)
            table.insert(S.nests, nest)
        end
    end
    S.nestsTotal = table.getn(S.nests)
end

local function CheckNests(S)
    local living = 0
    for i, n in S.nests do
        if n.alive and not Alive(n.core) then
            n.alive = false
            S.nestsDestroyed = S.nestsDestroyed + 1
            Note(string.format("a nest at the %s edge was destroyed at tick %d (%d of %d destroyed)", n.dir, GetGameTick(), S.nestsDestroyed, S.nestsTotal))
            Event(S, { k = 'nest', dir = n.dir, destroyed = S.nestsDestroyed, total = S.nestsTotal })
        end
        if n.alive then living = living + 1 end
    end
    S.nestsAlive = living
end

-- ---- the manager -----------------------------------------------------------------------------------------------------

local function Prune(S)
    local keep, alive = {}, 0
    for _, u in S.units do
        if Alive(u) then
            table.insert(keep, u)
            alive = alive + 1
        else
            S.killed = S.killed + 1
        end
    end
    S.units = keep
    S.alive = alive
end

local function Sweep(S)
    RefreshTargets(S)
    local idle = {}
    for _, u in S.units do
        if Alive(u) and u:IsIdleState() then table.insert(idle, u) end
    end
    -- (in groups by the nearest target, so that one order is given to many)
    local byTarget = {}
    local order = {}
    for _, u in idle do
        local p = u:GetPosition()
        local t = NearestTarget(S, p[1], p[3])
        if t then
            local key = math.floor(t[1]) * 10000 + math.floor(t[3])
            if not byTarget[key] then byTarget[key] = { target = t, units = {} }; table.insert(order, key) end
            table.insert(byTarget[key].units, u)
        end
    end
    for _, key in order do
        IssueAggressiveMove(byTarget[key].units, byTarget[key].target)
    end
end

local function Publish(S)
    local seconds = 0
    if S.nextTick then seconds = math.max(0, math.ceil((S.nextTick - GetGameTick()) / 10)) end
    local state = 'wait'
    if S.ended then state = 'end' elseif S.allSpawned then state = 'final' elseif S.wave > 0 then state = 'run' end
    -- the beat's events; a second Publish in the same tick keeps the first one's (the sync is overwritten, not added to)
    local tick = GetGameTick()
    local events = S.events
    if S.pubTick == tick and S.out then
        for _, e in events do table.insert(S.out, e) end
        events = S.out
    end
    S.out = events
    S.pubTick = tick
    S.events = {}
    local t = {
        s = state, w = S.wave, n = S.total, next = S.nextWave, t = seconds, alive = S.alive, cap = Tuning.Cap,
        nests = S.nestsAlive, nestsTotal = S.nestsTotal, boss = S.nextBoss and true or false, d = S.difficulty,
        survived = S.survived, e = events,
    }
    Sync.ReforgedSurvival = t
end

local function Manage(S)
    local sweep = 0
    while not S.ended and not IsGameOver() do
        WaitTicks(5)
        Prune(S)
        local made = MakePending(S)
        CheckNests(S)
        sweep = sweep + 1
        if sweep >= Tuning.SweepTicks / 5 then
            sweep = 0
            Sweep(S)
        end
        -- a wave is cleared when nothing of it is alive or waiting
        if S.wave > 0 and S.alive == 0 and not S.pending[1] and S.survived < S.wave then
            S.survived = S.wave
        end
        if math.mod(GetGameTick(), 10) < 5 or S.events[1] then Publish(S) end
    end
end

local function Main(S)
    WaitTicks(6)
    Note(string.format("on: %s, %s waves, first at %ds, then every %ds, %s, nests %s; %d players (%d humans), %d survival armies, %d gates, %d nests; playable %d x %d",
        S.difficulty, S.total > 0 and tostring(S.total) or "endless", S.first, S.interval, S.side, S.nestsOn and "on" or "off", S.playerCount,
        S.humans, table.getn(S.armies), table.getn(S.gates), S.nestsTotal, S.rect[3] - S.rect[1], S.rect[4] - S.rect[2]))
    Event(S, { k = 'start', n = S.total, first = S.first, interval = S.interval, d = S.difficulty, nests = S.nestsTotal, side = S.side })
    local w = 0
    S.nextTick = GetGameTick() + S.first * 10
    while not IsGameOver() do
        w = w + 1
        S.nextWave = w
        S.nextBoss = IsBoss(S, w)
        while GetGameTick() < S.nextTick and not IsGameOver() do WaitTicks(5) end
        if IsGameOver() then return end
        SpawnWave(S, w)
        if S.total > 0 and w >= S.total then break end
        S.nextTick = GetGameTick() + S.interval * 10
    end
    S.allSpawned = true
    S.nextBoss = false
    S.nextTick = nil
    Event(S, { k = 'final' })
    -- the last wave: wait until nothing of it is left
    while not IsGameOver() do
        WaitTicks(10)
        if S.alive == 0 and not S.pending[1] then
            S.survived = S.total
            S.won = true
            Note(string.format("the last wave is destroyed at tick %d", GetGameTick()))
            return
        end
    end
end

-- ---- starting --------------------------------------------------------------------------------------------------------

-- Called after the game's own BeginSession (our hook of /lua/simInit.lua)
function Begin()
    if not Asked() then return end
    if not Active() then
        local r = RolesOf()
        Note(string.format("asked for, but not in play: %d humans, %d enemy slots", r.humans, r.survival))
        Sync.ReforgedSurvival = { s = 'none', humans = r.humans, slots = r.survival }
        return
    end
    local o = ScenarioInfo.Options
    local diffKey = Difficulties[o.ReforgedSurvivalDifficulty] and o.ReforgedSurvivalDifficulty or 'normal'
    local S = {
        difficulty = diffKey, diff = Difficulties[diffKey],
        first = Number(o.ReforgedSurvivalFirstWave, 180, 1, 7200),
        interval = Number(o.ReforgedSurvivalInterval, 90, 5, 7200),
        total = 20,
        side = (o.ReforgedSurvivalSide == 'far' or o.ReforgedSurvivalSide == 'random') and o.ReforgedSurvivalSide or 'all',
        nestsOn = o.ReforgedSurvivalNests ~= 'off',
        players = {}, armies = {}, units = {}, pending = {}, events = {}, targets = {}, carry = {}, nests = {},
        alive = 0, wave = 0, nextWave = 1, spawned = 0, killed = 0, bosses = 0, held = 0, survived = 0, nextArmy = 0,
        nestsDestroyed = 0, nestsTotal = 0, nestsAlive = 0, targetsAt = -1000, startTick = GetGameTick(),
    }
    if o.ReforgedSurvivalWaves == 'endless' then S.total = 0
    else S.total = math.floor(Number(o.ReforgedSurvivalWaves, 20, 1, 1000)) end
    local roles = RolesOf()
    for i = 1, table.getn(ArmyBrains) do
        local brain = ArmyBrains[i]
        local role = roles[brain.Name]
        if role == 'player' then table.insert(S.players, brain)
        elseif role == 'survival' then table.insert(S.armies, brain) end
    end
    S.humans = roles.humans
    local ais = roles.players - roles.humans
    S.playerCount = roles.players
    S.playerMul = 0.4 + 0.6 * math.max(1, roles.humans + 0.5 * ais)
    -- the sides: players allied among themselves, the survival armies too, the two sides enemies
    for _, a in S.players do
        for _, b in S.players do
            if a ~= b then SetAlliance(a:GetArmyIndex(), b:GetArmyIndex(), 'Ally') end
        end
    end
    for _, a in S.armies do
        SetIgnoreArmyUnitCap(a:GetArmyIndex(), true)
        for _, b in S.armies do
            if a ~= b then SetAlliance(a:GetArmyIndex(), b:GetArmyIndex(), 'Ally') end
        end
        for _, p in S.players do
            SetAlliance(a:GetArmyIndex(), p:GetArmyIndex(), 'Enemy')
            SetAlliance(p:GetArmyIndex(), a:GetArmyIndex(), 'Enemy')
        end
        a.ReforgedSurvival = true
    end
    S.pool = FilterPools()
    State = S
    MakeGates(S)
    MakeNests(S)
    S.nestsAlive = S.nestsTotal
    Note(string.format("gates: %d of %d edge places on dry land, %d far enough from the starts (%d units), %s%s",
        S.edgeGood, S.edgeCandidates, table.getn(S.gates), math.floor(S.safeDistance), S.probe or "no probe", S.airOnly and "; AIRCRAFT ONLY" or ""))
    ForkThread(function() Main(S) end)
    ForkThread(function() Manage(S) end)
end

-- ---- the end ---------------------------------------------------------------------------------------------------------

local function Finish(S, win)
    if S.ended then return end
    S.ended = true
    local seconds = math.floor((GetGameTick() - S.startTick) / 10)
    if win then S.survived = S.total end
    Note(string.format("ended: %s at tick %d, waves survived %d of %s, %d wave units made, %d destroyed, nests destroyed %d of %d, boss units %d",
        win and "victory" or "defeat", GetGameTick(), S.survived, S.total > 0 and tostring(S.total) or "endless", S.spawned, S.killed,
        S.nestsDestroyed, S.nestsTotal, S.bosses))
    Event(S, { k = 'end', win = win, survived = S.survived, n = S.total, killed = S.killed, nestsDestroyed = S.nestsDestroyed,
        nestsTotal = S.nestsTotal, seconds = seconds })
    Publish(S)
end

-- The game's CheckVictory while Survival is in play (our hook of /lua/victory.lua): a player army is defeated by the
-- game's Victory option as always (a commander dead, for the default and for Decapitation); the game ends when every
-- player army is defeated, or when the last wave is destroyed.
function CheckVictory(scenarioInfo)
    local V = import('/lua/victory.lua')
    local victory = scenarioInfo.Options.Victory
    local check = nil
    if victory == 'demoralization' or victory == 'decapitation' then
        check = categories.COMMAND
    elseif victory == 'domination' then
        check = categories.STRUCTURE + categories.ENGINEER - categories.WALL
    elseif victory == 'eradication' then
        check = categories.ALLUNITS - categories.WALL
    else
        return   -- (no victory conditions: the waves play on)
    end
    local roles = RolesOf()
    while true do
        local alive = 0
        for i = 1, table.getn(ArmyBrains) do
            local brain = ArmyBrains[i]
            if roles[brain.Name] == 'player' and not brain:IsDefeated() then
                if brain:GetCurrentUnits(check) == 0 then
                    brain:OnDefeat()
                    V.CallEndGame(false, true)
                else
                    alive = alive + 1
                end
            end
        end
        local S = State
        if alive == 0 then
            if S then Finish(S, false) end
            V.CallEndGame(true, true)
            return
        end
        if S and S.won then
            for i = 1, table.getn(ArmyBrains) do
                local brain = ArmyBrains[i]
                if roles[brain.Name] == 'player' and not brain:IsDefeated() then brain:OnVictory() end
            end
            Finish(S, true)
            V.CallEndGame(true, true)
            return
        end
        WaitSeconds(1)
    end
end
