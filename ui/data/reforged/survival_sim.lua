-- Reforged's Survival mode, the simulation's half (ours, 2026-12-19; second round 2026-12-19/20). The interface's half is
-- /moho64ui/reforged/survival.lua; the lobby's options are in our hook of /lua/ui/lobby/lobbyOptions.lua. Reforged
-- games only: the hooks that call this file are in data/fixes-stock/reforged-hook/survival and are never read in a
-- Vanilla game.
--
-- Parts: survival_units.lua (unit ids by role, tier, faction; squads from a budget; what weapons can hit),
-- survival_squads.lua (what a squad does: targets, formation, tactics, stuck units), survival_pockets.lua (the enemy's
-- sites: artillery, missiles, a game-ender), this file (the map, the waves, the economy, adaptive difficulty, the end).
--
-- What it is. The players (every human, and the AIs on a human's team) defend against waves of enemy units that come
-- from the map's edges (or from the map's own gate markers) and march on their buildings. The lobby options (all keys
-- start with ReforgedSurvival):
--   ReforgedSurvival            'off' (default) | 'on'
--   ReforgedSurvivalDifficulty  'easy' | 'normal' (default) | 'hard' | 'brutal'
--   ReforgedSurvivalFirstWave   seconds before the first wave (default 180)
--   ReforgedSurvivalInterval    seconds between waves (default 90)
--   ReforgedSurvivalWaves       a number (default 20) | 'endless'
--   ReforgedSurvivalSide        'all' (every gate, default) | 'far' (the gates farthest from the players) | 'random'
--   ReforgedSurvivalNests       'on' (default) | 'off'
--   ReforgedSurvivalAdaptive    'on' (default) | 'off': the waves' size follows how the players are doing
--   ReforgedSurvivalSurprises   'off' (default) | 'some' | 'many': survival_surprises.lua
--
-- The wave army. The lobby's enemy slots ARE the wave army: every AI slot that is not on a human's team (a different
-- team, or no team) is made a "survival army". Its brain gets no AI and no commander and no base: units are made
-- for it by this file alone, and nothing else gives it orders. Its economy is kept full (large storage, topped up)
-- so that shields, stealth and upkeep work. Humans are all made allies of each other, and so are the AIs on their
-- teams; the survival armies are allies of each other and enemies of everyone else. A game with Survival on but no
-- such slot (or no human) plays as an ordinary skirmish and says so.
--
-- Waves. A countdown, then a wave every Interval seconds. A wave has a budget of mass that grows with its number
-- (1 + 0.2 (n-1) + 0.01 (n-1)^2), the difficulty, the number of players (a human counts 1, an allied AI a half) and the
-- adaptive factor; the budget is spent on SQUADS: land squads (a core of tanks or bots with mobile AA, artillery behind,
-- later shields, stealth, long-range artillery, heavy assault), air groups (bombers or gunships with fighters),
-- naval squads when the water reaches the players, experimentals with escorts. Tiers unlock over time (tech 2, tech 3,
-- experimentals; earlier on harder difficulties), and the tier before the last stops coming a few waves later (the
-- tech floor). The last wave of a finite game and every 10th wave is a boss wave: experimentals with escorts.
-- From a set wave on the enemy also sets up sites ("pockets") the players must clear. Nests (optional) add units.
-- Spawn points ("gates") come from the map's SURVIVAL_GATE_<n> markers, else are computed from the playable area when
-- the game begins, away from the players' start positions; land gates on land a walking unit can leave by, water
-- gates on water that reaches the players. At most Cap (500) wave units live at once.
--
-- Win: the last wave of a finite game is destroyed. Lose: every player army is defeated (its commander dies; the
-- game's Victory option decides what defeat is). The score: waves survived.
--
-- Determinism: only the simulation's own Random (synced), the tick, and arithmetic. No clock, no math.random, nothing
-- of this client. Lists are arrays walked in order. The interface hears of it through Sync.ReforgedSurvival.

local Units = import('/moho64ui/reforged/survival_units.lua')
local Squads = import('/moho64ui/reforged/survival_squads.lua')
local Pockets = import('/moho64ui/reforged/survival_pockets.lua')
local Surprises = import('/moho64ui/reforged/survival_surprises.lua')

local DEFAULT_CAP = 500

-- (for the tests: the numbers a test may change)
Tuning = {
    BaseBudget = 700,    -- mass of wave 1 at normal difficulty with one player
    BudgetMul = 1,
    Cap = DEFAULT_CAP,   -- the most wave units alive at once
    PerTick = 12,        -- units made a beat of the manager (every 5 ticks)
    StepTicks = 20,      -- ticks between the squads' turns
    ClockAdd = 0,        -- (for the tests: seconds the surprises' clock is ahead)
    StartWave = nil,     -- (for the tests: the number of the first wave)
    OnUnit = nil,        -- (for the tests: called with each wave unit as it is made)
}

Difficulties = {
    easy   = { budget = 0.6, tiers = 1.5,  nests = 1, boss = 0.5 },
    normal = { budget = 1.0, tiers = 1.0,  nests = 2, boss = 1.0 },
    hard   = { budget = 1.5, tiers = 0.75, nests = 3, boss = 1.4 },
    brutal = { budget = 2.2, tiers = 0.55, nests = 4, boss = 2.0 },
}

-- The nest: its core and its guards, by faction (a tech 2 and a tech 1 point defense).
local NestUnits = {
    { core = 'ueb2301', guard = 'ueb2101' }, { core = 'uab2301', guard = 'uab2101' },
    { core = 'urb2301', guard = 'urb2101' }, { core = 'xsb2301', guard = 'xsb2101' },
}

-- A hook for later special units: BossHooks.OnMade(S, unit, id, wave) runs for every boss unit made (nothing by default).
BossHooks = { OnMade = nil }

-- for the tests: what happened, in order
State = nil      -- the running game's state, nil when Survival is not in play
Log = {}
local Roles = nil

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

-- [rsdark1] (ours, 2026-12-20) A map made for Reforged Survival (its folder is reforged_survival_...) plays the mode whichever way the
-- game was started: the Reforged Survival tab sets the lobby's options itself, but the Skirmish page of the launcher, the game's own
-- lobby (its option defaults to Off) or a lobby online do not, and the map has no dome-less way to play (it is made for the mode: an
-- ordinary game on it is dark for a player who does not know why, and the waves never come). So the option is switched on here, once,
-- before anything reads it, for a Reforged game only (a Vanilla game plays the map as a plain map). A game that came without a Practice
-- level is Practice, easy (Ranked is only ever asked for on purpose, by the tab). ReforgedRSurvivalAuto 'on' marks it: the interface says so.
local autoChecked = false
function AutoOn()
    if autoChecked then return end
    local o = ScenarioInfo and ScenarioInfo.Options
    if type(o) ~= 'table' then return end
    autoChecked = true
    if o.ReforgedMode == 'vanilla' or o.ReforgedRSurvival == 'on' then return end
    if ScenarioInfo.campaignInfo or ScenarioInfo.type == 'campaign' then return end
    local file = string.lower(tostring(o.ScenarioFile or ScenarioInfo.map or ScenarioInfo.file or ''))
    if not string.find(file, '/maps/reforged_survival_', 1, true) then return end
    -- (a single-player mode: a game with two or more human players is left a plain game, as it was)
    local humans = 0
    for _, a in (ScenarioInfo.ArmySetup or {}) do
        if a.Human and not a.Civilian then humans = humans + 1 end
    end
    if humans > 1 then
        LOG("Reforged Survival: the map " .. file .. " is made for the mode, but " .. humans .. " humans play: left as a plain game")
        return
    end
    local was = tostring(o.ReforgedRSurvival)
    o.ReforgedRSurvival = 'on'
    o.ReforgedRSurvivalAuto = 'on'
    if o.ReforgedRSurvivalMode ~= 'hard' then o.ReforgedRSurvivalMode = 'easy' end
    LOG("Reforged Survival: the map " .. file .. " is made for the mode: switched on (the option was " .. was .. "), Practice " .. o.ReforgedRSurvivalMode)
end

-- whether this game asked for Survival at all (a Reforged skirmish)
function Asked()
    AutoOn()
    local o = ScenarioInfo and ScenarioInfo.Options
    if type(o) ~= 'table' or (o.ReforgedSurvival ~= 'on' and o.ReforgedRSurvival ~= 'on') or o.ReforgedMode == 'vanilla' then return false end
    if ScenarioInfo.campaignInfo or ScenarioInfo.type == 'campaign' then return false end
    return true
end

-- [rsurv1] Reforged Survival (the lobby's option ReforgedRSurvival, /moho64ui/reforged/rsurv_mode.lua) is played on this file's
-- machinery: the wave army, the squads, the units. Off: nothing here changes.
function RsOn()
    local o = ScenarioInfo and ScenarioInfo.Options
    return type(o) == 'table' and o.ReforgedRSurvival == 'on' and Asked()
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

-- [rsstand] (TODO 153) open ground a unit can walk off again: dry and not steep (a walker's limit is a slope of 0.75)
local function Flat(x, z)
    if not Land(x, z) then return false end
    local h = GetTerrainHeight(x, z)
    for _, d in { 1.5, 3 } do
        local most = 0.6 * d
        if math.abs(GetTerrainHeight(x + d, z) - h) > most or math.abs(GetTerrainHeight(x - d, z) - h) > most
            or math.abs(GetTerrainHeight(x, z + d) - h) > most or math.abs(GetTerrainHeight(x, z - d) - h) > most then return false end
    end
    return true
end

-- water a ship can float in: at least 5 deep
local function Wet(x, z)
    return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) >= 5
end

local function GoodWater(x, z)
    local r = 10
    return Wet(x, z) and Wet(x + r, z) and Wet(x - r, z) and Wet(x, z + r) and Wet(x, z - r)
end

-- the compass word of a step (north is up the screen: a smaller z)
function Compass(dx, dz)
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

-- the map's markers: SURVIVAL_GATE_<n>, SURVIVAL_POCKET_<n>, SURVIVAL_EXTRA_MEX_<base>_<k>
local function Markers()
    local ok, m = pcall(function() return import('/lua/sim/ScenarioUtilities.lua').GetMarkers() end)
    local out = {}
    if ok and type(m) == 'table' then for name, mk in m do out[name] = mk end end
    -- (a test's own markers, in a game option: 'NAME=x,z;NAME=x,z')
    local spec = ScenarioInfo.Options and ScenarioInfo.Options.ReforgedSurvivalTestMarkers
    if type(spec) == 'string' then
        for name, x, z in string.gfind(spec, '([%w_]+)=([%d%.%-]+),([%d%.%-]+)') do
            out[name] = { position = { tonumber(x), GetTerrainHeight(tonumber(x), tonumber(z)), tonumber(z) } }
        end
    end
    return out
end

local function NumberedMarkers(prefix)
    local list = {}
    for name, mk in Markers() do
        local a, b, n = string.find(name, '^' .. prefix .. '(%d+)$')
        if a and type(mk) == 'table' and type(mk.position) == 'table' then
            table.insert(list, { n = tonumber(n), x = mk.position[1], z = mk.position[3], name = name })
        end
    end
    table.sort(list, function(a, b) return a.n < b.n end)
    return list
end

-- The names of the extra mass markers to leave out (the hook of CreateResources reads this), by difficulty: easy all kept,
-- normal the first half of each base's, hard the first one of each base's, brutal none. `markers` is the marker table
-- (a test passes its own), `difficulty` the key.
function ExtraMexToSkip(markers, difficulty)
    local bases = {}
    local order = {}
    for name, mk in markers or {} do
        local a, b, base, k = string.find(name, '^SURVIVAL_EXTRA_MEX_(.+)_(%d+)$')
        if a then
            if not bases[base] then bases[base] = {}; table.insert(order, base) end
            table.insert(bases[base], { k = tonumber(k), name = name })
        end
    end
    table.sort(order)
    local skip = {}
    for _, base in order do
        local list = bases[base]
        table.sort(list, function(x, y) return x.k < y.k end)
        local n = table.getn(list)
        local keep = n
        if difficulty == 'normal' then keep = math.ceil(n / 2)
        elseif difficulty == 'hard' then keep = 1
        elseif difficulty == 'brutal' then keep = 0 end
        for i = keep + 1, n do table.insert(skip, list[i].name) end
    end
    return skip
end

-- called by the hook of CreateResources, while Survival is in play: the markers to leave out of this game
function ExtraMexForThisGame()
    if not Active() then return nil end
    local o = ScenarioInfo.Options
    local key = Difficulties[o.ReforgedSurvivalDifficulty] and o.ReforgedSurvivalDifficulty or 'normal'
    return ExtraMexToSkip(Markers(), key)
end

-- Picks the gates in use from a list `far` of places: by the Side option
local function SelectGates(S, far, perimeter, px, pz)
    local n = table.getn(far)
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
            return (a.index or a.n or 0) < (b.index or b.n or 0)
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
    elseif S.markerGates then
        set = far            -- (the map's own gates are all used)
    else
        set = Evenly(count)
    end
    return set
end

local function MakeGate(S, p, px, pz, layer)
    local cx, cz = S.center[1], S.center[2]
    local vx, vz = cx - p.x, cz - p.z
    if S.markerGates then vx, vz = px - p.x, pz - p.z end
    local len = math.sqrt(vx * vx + vz * vz)
    if len < 1 then vx, vz, len = 0, 1, 1 end
    return {
        x = p.x, z = p.z, ix = vx / len, iz = vz / len, dir = Compass(p.x - cx, p.z - cz),
        away = Dist2(p.x, p.z, px, pz), used = 0, layer = layer, marker = p.name, src = p,
    }
end

-- the water gates' bays: places in the water near the players' bases that a ship from a water gate can reach
local function MakeBays(S, waterPoints)
    S.bays, S.navalOK = {}, false
    if not waterPoints[1] then return end
    local army = S.armies[1]
    local shipId
    for f = 1, 4 do
        if Units.Pools.navy[f].core[1] and Units.Pools.navy[f].core[1][1] then shipId = Units.Pools.navy[f].core[1][1]; break end
    end
    if not shipId then return end
    -- candidate bays: the water round each start, thinned
    local cands = {}
    for _, s in S.starts do
        for _, r in { 70, 110, 160, 230 } do
            for a = 0, 11 do
                local x = s[1] + r * math.cos(a * 0.5236)
                local z = s[2] + r * math.sin(a * 0.5236)
                if x > S.rect[1] + 12 and x < S.rect[3] - 12 and z > S.rect[2] + 12 and z < S.rect[4] - 12 and GoodWater(x, z) then
                    local ok = true
                    for _, c in cands do
                        if Dist2(x, z, c.x, c.z) < 60 * 60 then ok = false; break end
                    end
                    if ok and table.getn(cands) < 14 then table.insert(cands, { x = x, z = z }) end
                end
            end
        end
    end
    -- (and the water on the way from each gate toward the players: a river split by a dam has bays on each half)
    for _, g in waterPoints do
      for _, aim in { S.center, S.playerCentre } do
        local vx, vz = aim[1] - g.x, aim[2] - g.z
        local len = math.sqrt(vx * vx + vz * vz)
        if len > 1 then
            for d = 70, 520, 50 do
                local x, z = g.x + vx / len * d, g.z + vz / len * d
                if x > S.rect[1] + 12 and x < S.rect[3] - 12 and z > S.rect[2] + 12 and z < S.rect[4] - 12 and GoodWater(x, z) then
                    local ok = true
                    for _, c in cands do
                        if Dist2(x, z, c.x, c.z) < 60 * 60 then ok = false; break end
                    end
                    if ok and table.getn(cands) < 30 then table.insert(cands, { x = x, z = z }) end
                end
            end
        end
      end
    end
    if not cands[1] then return end
    for _, c in cands do c.from = {} end
    local reach = {}
    local passedGates = {}
    local ok = pcall(function()
        for _, g in waterPoints do
            local probe = CreateUnitHPR(shipId, army.Name, g.x, GetSurfaceHeight(g.x, g.z), g.z, 0, 0, 0)
            local got = 0
            for i, c in cands do
                if probe:CanPathTo({ c.x, GetSurfaceHeight(c.x, c.z), c.z }) then
                    got = got + 1
                    reach[i] = true
                    c.from[g] = true
                end
            end
            probe:Destroy()
            if got > 0 then
                table.insert(passedGates, g)
            else
                Note(string.format("water gate %s at (%d, %d) left out: a ship from it reaches none of the %d bays", tostring(g.name), g.x, g.z, table.getn(cands)))
            end
        end
    end)
    if not ok then return end
    for i, c in cands do
        if reach[i] then table.insert(S.bays, c) end
    end
    if S.bays[1] and passedGates[1] then
        S.navalOK = true
        S.waterPassed = passedGates
    end
end

-- the entry points ("gates"); S.gates = the land ones in use, S.waterGates = the water ones, S.allGates = every one
-- [rsurv1] eight places on a ring round (px, pz), clockwise from the north, on dry land (the ring is made smaller until a place is dry)
local function RingMarks(x0, z0, x1, z1, px, pz)
    local list = {}
    local ring = math.min(x1 - x0, z1 - z0) * 0.5 - 20
    for i = 1, 8 do
        local a = (i - 1) * 0.785398
        local r = ring
        local x, z = px + math.sin(a) * r, pz - math.cos(a) * r
        local tries = 0
        while not GoodGround(x, z) and tries < 30 do
            r = r - 8
            x, z = px + math.sin(a) * r, pz - math.cos(a) * r
            tries = tries + 1
        end
        if x > x0 + 6 and x < x1 - 6 and z > z0 + 6 and z < z1 - 6 then
            table.insert(list, { n = i, x = x, z = z, name = 'RS_RING_' .. i })
        end
    end
    return list
end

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
    S.starts = starts
    local sumx, sumz = 0, 0
    for _, s in starts do sumx = sumx + s[1]; sumz = sumz + s[2] end
    local nStarts = table.getn(starts)
    local px, pz = cx, cz
    if nStarts > 0 then px, pz = sumx / nStarts, sumz / nStarts end
    S.playerCentre = { px, pz }
    local width, height = x1 - x0, z1 - z0
    local small = math.min(width, height)
    local perimeter = 2 * (width + height)

    -- the map's own gates, when it has them
    local landList, waterList = {}, {}
    local marks = NumberedMarkers(S.rs and 'RS_SPAWN_' or 'SURVIVAL_GATE_')
    if S.rs and not marks[1] then marks = NumberedMarkers('SURVIVAL_GATE_') end
    if S.rs and not marks[1] then marks = RingMarks(x0, z0, x1, z1, px, pz) end   -- [rsurv1] (no markers: eight places on a ring)
    if marks[1] then
        S.markerGates = true
        for _, m in marks do
            if Wet(m.x, m.z) then table.insert(waterList, m) else table.insert(landList, m) end
        end
    end
    S.pocketMarkers = {}
    for _, m in NumberedMarkers('SURVIVAL_POCKET_') do
        table.insert(S.pocketMarkers, { x = m.x, z = m.z, used = false, name = m.name })
    end

    local all = EdgePoints(x0, z0, x1, z1, 14, 20)
    S.edgeCandidates = table.getn(all)
    S.edgeGood = 0
    local far = landList
    if not S.markerGates then
        local good = {}
        for i, p in all do
            if GoodGround(p.x, p.z) then table.insert(good, { x = p.x, z = p.z, index = i }) end
        end
        S.edgeGood = table.getn(good)
        -- away from the players' starts: a third of the short side (80 at least), less until some place is left
        local safe = math.max(80, small * 0.3)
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
        -- water gates: the edge's deep water, evenly
        local wet = {}
        for i, p in all do
            if GoodWater(p.x, p.z) then
                local ok = true
                for _, s in starts do
                    if Dist2(p.x, p.z, s[1], s[2]) < 120 * 120 then ok = false; break end
                end
                if ok then table.insert(wet, { x = p.x, z = p.z, index = i }) end
            end
        end
        local wn = table.getn(wet)
        local k = math.min(4, wn)
        for i = 1, k do table.insert(waterList, wet[math.floor((i - 1) * wn / k) + 1]) end
    else
        S.safeDistance = 0
    end
    if not far[1] then
        -- no dry land on the edge at all: the corners, for the aircraft (the land units are left out)
        S.airOnly = true
        far = {}
        for i, p in all do
            if math.mod(i, math.max(1, math.floor(table.getn(all) / 8))) == 0 then table.insert(far, { x = p.x, z = p.z, index = i }) end
        end
        if not far[1] then far = { { x = cx, z = cz, index = 1 } } end
    end

    -- probe: a land gate must be somewhere a walking unit can reach the players from (up to 24 places, evenly spread)
    if not S.airOnly and starts[1] and table.getn(far) > 0 then
        local step = math.max(1, math.floor(table.getn(far) / 24))
        local probed, passed = {}, {}
        local army = S.armies[1]
        local ok = pcall(function()
            for i = 1, table.getn(far), step do
                local p = far[i]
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
            S.gatesReach = true   -- (every gate in use has a way on foot to a start: CanReach)
            S.probe = string.format("%d of %d places reach a player start", table.getn(passed), table.getn(probed))
        elseif ok then
            S.probe = string.format("none of %d places was shown to reach a player start: all kept", table.getn(probed))
        else
            S.probe = "no probe"
        end
    end

    local set = SelectGates(S, far, perimeter, px, pz)
    S.gates = {}
    for _, p in set do table.insert(S.gates, MakeGate(S, p, px, pz, 'land')) end

    -- water: can ships reach the players?
    S.waterGates = {}
    S.navalOK = false
    S.bays = {}
    if waterList[1] and starts[1] then
        MakeBays(S, waterList)
        if S.navalOK then
            for _, p in S.waterPassed do table.insert(S.waterGates, MakeGate(S, p, px, pz, 'water')) end
        end
    end
    S.allGates = {}
    for _, g in S.gates do table.insert(S.allGates, g) end
    for _, g in S.waterGates do table.insert(S.allGates, g) end
end

-- ---- the plan --------------------------------------------------------------------------------------------------------

local Cost = Units.Cost

-- the budget of wave w (before nests and the adaptive factor)
local function WaveBudget(S, w)
    if S.rsBudget then return S.rsBudget(w) * S.playerMul * Tuning.BudgetMul end   -- [rsurv1]
    local g = 1 + 0.2 * (w - 1) + 0.01 * (w - 1) * (w - 1)
    return Tuning.BaseBudget * g * S.diff.budget * S.playerMul * Tuning.BudgetMul
end

local function IsBoss(S, w)
    if S.rsBoss then return S.rsBoss(w) > 0 end   -- [rsurv1]
    if S.total > 0 and w == S.total then return true end
    return w >= 10 and math.mod(w, 10) == 0
end

-- a weighted pick of a tier among 1..3
local function PickTier(weights)
    local sum = weights[1] + weights[2] + weights[3]
    local r = Random(0, 9999) / 10000 * sum
    for t = 1, 3 do
        if weights[t] > 0 and r < weights[t] then return t end
        r = r - weights[t]
    end
    return 3
end

local SquadMass = { land = { 900, 2600, 6500 }, air = { 900, 2400, 6000 }, navy = { 1400, 3800, 9000 } }

-- spends `mass` on squads of `kind`; returns the specs and what is left over
local function PlanKind(S, kind, w, mass)
    local specs = {}
    if mass <= 0 then return specs, 0 end
    local U = S.unl
    local weights = S.rsTierWeights and S.rsTierWeights(w) or Units.TierWeights(U, w)   -- [rsbal1] (Reforged Survival: the mode's own ramp by minute)
    local scale = 1 + 0.03 * (w - 1)
    if S.rsSquadScale then scale = math.max(scale, S.rsSquadScale(mass, SquadMass[kind][2])) end   -- [rsbal1] (a big budget makes bigger squads, not more than a few)
    local remain = mass
    local guard = 0
    while remain >= 250 and table.getn(specs) < 14 and guard < 40 do
        guard = guard + 1
        local t = PickTier(weights)
        local f
        if kind == 'navy' then
            local list = {}
            for g = 1, 4 do if Units.HasNavy(g, t) then table.insert(list, g) end end
            if not list[1] then t = 1; for g = 1, 4 do if Units.HasNavy(g, t) then table.insert(list, g) end end end
            f = list[1] and list[Random(1, table.getn(list))]
        elseif kind == 'air' then
            local list = {}
            for g = 1, 4 do
                local T = Units.Pools.air[g]
                if T.bomber[1][1] or T.bomber[3][1] or T.gunship[1][1] or T.gunship[2][1] or T.gunship[3][1] then table.insert(list, g) end
            end
            f = list[1] and list[Random(1, table.getn(list))]
        else
            f = Units.RandomFaction('land', 'core', t)
        end
        if not f then break end
        local q = SquadMass[kind][t] * scale
        if remain < q * 1.4 then q = remain end
        local spec
        if kind == 'land' then spec = Units.LandSquad(S, f, t, q, w)
        elseif kind == 'air' then spec = Units.AirSquad(S, f, t, q, w)
        else spec = Units.NavySquad(S, f, t, q, w) end
        if spec then
            table.insert(specs, spec)
            remain = remain - math.max(q * 0.6, math.min(q, Units.SquadMass(spec)))
        else
            remain = remain - q * 0.5
        end
    end
    return specs, math.max(0, remain)
end

local function Pick(list)
    return list[Random(1, table.getn(list))]
end

-- one boss: an experimental with its escort squads (land, air or navy)
local function PlanBoss(S, w, i)
    local kinds = { 'land' }
    if not S.airOnly then
        for f = 1, 4 do if Units.AirEx(f) then table.insert(kinds, 'air'); break end end
    end
    if S.navalOK then
        for f = 1, 4 do
            local T = Units.Pools.navy[f]
            if T.ex and T.ex[1] then table.insert(kinds, 'navy'); break end
        end
    end
    if S.airOnly then
        kinds = { 'air' }
        if S.navalOK then
            for f = 1, 4 do
                local T = Units.Pools.navy[f]
                if T.ex and T.ex[1] then table.insert(kinds, 'navy'); break end
            end
        end
    end
    local kind = kinds[1]
    if table.getn(kinds) > 1 and Random(1, 4) == 1 then kind = kinds[Random(2, table.getn(kinds))] end
    if S.rsBossKind then   -- [rsurv1] (the mode says which: round 15's second boss flies)
        local want = S.rsBossKind(w, i)
        if want then
            for _, k in kinds do if k == want then kind = want end end
        end
    end
    local scale = (1 + 0.03 * (w - 1)) * (S.rsBossEscort or 1)   -- [rsbal1] (the mode may make a boss's escorts smaller or bigger)
    local specs = {}
    if kind == 'land' then
        local fs = {}
        for f = 1, 4 do
            local T = Units.Pools.land[f]
            if T.ex and T.ex[1] then table.insert(fs, f) end
        end
        local f = Pick(fs)
        local exId = Pick(Units.Pools.land[f].ex)
        local escort = math.max(4000, Cost(exId) * 0.3) * (0.7 + 0.3 * math.min(2, S.diff.boss)) * (S.rsBossEscort or 1)
        local sq = Units.ExSquad(S, f, w, escort)
        if sq then sq.ex = exId; table.insert(specs, sq) end
        -- two more escort squads: heavy ones, with AA and shields
        for k = 1, 2 do
            local e = Units.LandSquad(S, f, 3, 5000 * scale, w)
            if e then table.insert(specs, e) end
        end
    elseif kind == 'air' then
        local fs = {}
        for f = 1, 4 do if Units.AirEx(f) then table.insert(fs, f) end end
        local f = Pick(fs)
        local exId = Units.AirEx(f)
        local sq = Units.AirSquad(S, f, 3, math.max(5000, Cost(exId) * 0.25), w) or { kind = 'air', faction = f, tier = 3, members = {} }
        sq.ex = exId
        sq.exRole = 'exair'
        table.insert(specs, sq)
        local e = Units.AirSquad(S, f, 3, 4000 * scale, w)
        if e then table.insert(specs, e) end
    else
        local fs = {}
        for f = 1, 4 do
            local T = Units.Pools.navy[f]
            if T.ex and T.ex[1] then table.insert(fs, f) end
        end
        local f = Pick(fs)
        local sq = Units.NavyExSquad(S, f, w, 6000 * scale)
        if sq then table.insert(specs, sq) end
        local e = Units.NavySquad(S, f, 3, 5000 * scale, w)
        if e then table.insert(specs, e) end
    end
    return specs
end

-- the whole of a wave: { squads = { spec }, nest = { [i] = { spec } }, bossSquads = { spec }, boss = bool, budget }
local function PlanWave(S, w)
    local plan = { squads = {}, boss = IsBoss(S, w), w = w, bosses = 0 }
    local base = WaveBudget(S, w) * S.adapt
    local budget = base + S.held + S.refund
    S.held = 0
    S.refund = 0
    plan.budget = budget
    local escort = plan.boss and (S.rsBossBase or 0.6) or 1   -- [rsbal1] (the mode says how much of a boss round's budget the ordinary squads get)
    local share = budget * escort
    local bonus = 0
    if S.nestsOn then
        share = share * 0.8
        bonus = budget * escort * 0.12   -- each living nest adds this, at its own place
    end
    local airShare, navyShare = 0, 0
    if S.airOnly then
        -- (no way over land: aircraft, and ships where the water reaches the players)
        airShare = 1
        if S.navalOK and w >= 3 then navyShare = math.min(0.6, 0.15 * (w - 2)); airShare = 1 - navyShare end
    else
        local airFrom = S.airFrom or 3   -- [rsurv1]
        if S.rsAirShare then airShare = S.rsAirShare(w)   -- [rsbal1]
        elseif w >= airFrom then airShare = math.min(0.3, 0.04 * (w - airFrom + 1)) end
        if S.navalOK and w >= 3 then navyShare = math.min(0.3, 0.05 * (w - 1)) end
    end
    local landShare = 1 - airShare - navyShare
    -- experimentals: some of the land share is kept for them, from their unlock on
    local exMass = 0
    if S.unl.ex <= w and landShare > 0 and not S.airOnly then
        if S.rsExShare then exMass = share * landShare * S.rsExShare(w)   -- [rsbal1]
        else exMass = share * landShare * math.min(0.3, 0.04 * (w - S.unl.ex + 1)) end
    end
    local landMass = share * landShare - exMass + (S.carry.land or 0)
    if landShare > 0 then
        local specs, left = PlanKind(S, 'land', w, landMass)
        S.carry.land = math.min(left, 4000)
        for _, s in specs do table.insert(plan.squads, s) end
    end
    if exMass > 0 then
        S.carry.ex = (S.carry.ex or 0) + exMass
        local f = Units.RandomFaction('land', 'core', 3)
        if f and Units.Pools.land[f].ex[1] then
            local exId = Pick(Units.Pools.land[f].ex)
            -- ([rsbal1] the mode may buy several experimentals in one wave, up to 5, when its budget lets it)
            local times = S.rsExShare and 5 or 1
            while times > 0 and S.carry.ex >= Cost(exId) * 0.8 do
                times = times - 1
                S.carry.ex = S.carry.ex - Cost(exId)
                local sq = Units.ExSquad(S, f, w, math.max(3500, Cost(exId) * 0.25))
                if sq then sq.ex = exId; table.insert(plan.squads, sq) end
                if times > 0 then
                    if S.rsExShare then   -- [surv47] (Reforged Survival: each from a faction of its own, not all of one)
                        local f2 = Units.RandomFaction('land', 'core', 3)
                        if f2 and Units.Pools.land[f2].ex[1] then f = f2 end
                    end
                    exId = Pick(Units.Pools.land[f].ex)
                end
            end
        end
    end
    if airShare > 0 then
        local a, left2 = PlanKind(S, 'air', w, share * airShare + (S.carry.air or 0))
        S.carry.air = math.min(left2, 3000)
        for _, s in a do table.insert(plan.squads, s) end
    end
    if navyShare > 0 then
        local a, left3 = PlanKind(S, 'navy', w, share * navyShare + (S.carry.navy or 0))
        S.carry.navy = math.min(left3, 6000)
        for _, s in a do table.insert(plan.squads, s) end
    end
    if S.rsExtra then   -- [rsurv1] (squads the wave table adds: scouts, raiders)
        for _, sp in S.rsExtra(w) do table.insert(plan.squads, sp) end
    end
    plan.nest = {}
    for i, n in S.nests do
        if n.alive then
            local p = {}
            local s1 = PlanKind(S, 'land', w, bonus * (S.airOnly and 0 or (1 - airShare)))
            for _, s in s1 do table.insert(p, s) end
            if airShare > 0 then
                local s2 = PlanKind(S, 'air', w, bonus * (S.airOnly and 1 or airShare))
                for _, s in s2 do table.insert(p, s) end
            end
            plan.nest[i] = p
        end
    end
    plan.bossSquads = {}
    if plan.boss then
        local count = S.rsBoss and S.rsBoss(w) or math.min(5, 1 + math.floor((w - 1) / 8))
        plan.bosses = count
        for i = 1, count do
            for _, s in PlanBoss(S, w, i) do
                s.boss = true
                table.insert(plan.bossSquads, s)
            end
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

-- [rsstand] (TODO 153, 2026-12-27) A walking unit's place beside the dome (Reforged Survival): rows of ten away from the dome, as before, but only on
-- open ground: a big wave has ten and more rows, and its outer ones lay on the crater's slope, where a unit stands for ever (the player's report:
-- two of them held a round for minutes). When the next 40 places outward are all steep or wet, the units are put round the squad's own place, which
-- was asked for a way in (rsurv_mode.lua PlaceFor), the nearest open spots first, none nearer to the dome than 12 before it.
local function SlotOut(S, g, size)
    local big = (size or 1) >= 4
    if not g.full then
        for _ = 1, 40 do
            local k = g.used
            g.used = k + 1 + (big and 2 or 0)
            local col = math.mod(k, 10) - 4.5
            local depth = -math.floor(k / 10) * 6
            local x, z = Clamp(S, g.x + g.ix * depth - g.iz * col * 6, g.z + g.iz * depth + g.ix * col * 6)
            if Flat(x, z) then return x, z end
        end
        g.full = true
        S.rsFull = (S.rsFull or 0) + 1
    end
    for _ = 1, 60 do
        local j = (g.round or 0) + 1
        g.round = j + (big and 2 or 0)
        local r, a = 4 * math.sqrt(j), j * 2.39996
        local dx, dz = math.cos(a) * r, math.sin(a) * r
        if dx * g.ix + dz * g.iz < 12 then
            local x, z = Clamp(S, g.x + dx, g.z + dz)
            if Flat(x, z) then return x, z end
        end
    end
    return g.x, g.z
end

-- a place for the next unit at `g` (a gate or a nest: x, z, ix, iz, used)
local function Slot(S, g, mode, size)
    if g.out and mode == 'land' then return SlotOut(S, g, size) end   -- [rsstand]
    local k = g.used
    -- (units made close together push each other about, and one pushed onto a ledge stays there: wider cells, and a big unit
    --  keeps a few cells to itself)
    g.used = k + 1 + ((size or 1) >= 4 and 2 or 0)
    local cols, spacing = 10, 6
    local col = math.mod(k, cols) - (cols - 1) / 2
    local row = math.floor(k / cols)
    local depth = row * spacing + 4
    if g.out then depth = -row * spacing end   -- [rsbal1] (a place beside the dome: the rows stack away from it, never into it; aircraft: SlotOut below has the rest)
    local x = g.x + g.ix * depth - g.iz * col * spacing
    local z = g.z + g.iz * depth + g.ix * col * spacing
    x, z = Clamp(S, x, z)
    if mode == 'land' and not Land(x, z) then x, z = g.x, g.z end
    if mode == 'naval' and not Wet(x, z) then x, z = g.x, g.z end
    return x, z
end

local function Event(S, e)
    table.insert(S.events, e)
end

-- queues the units of one squad at gate g
local function Queue(S, spec, sq, g, boss)
    sq.gate = g
    local function Job(id, role, air)
        table.insert(S.pending, { id = id, g = g, sq = sq, role = role, air = air, boss = boss })
        sq.left = sq.left + 1
    end
    if spec.ex then Job(spec.ex, spec.exRole or 'ex', Units.Motion(spec.ex) == 'air') end
    for _, mem in spec.members do
        local air = Units.Motion(mem.id) == 'air'
        for i = 1, mem.count do Job(mem.id, mem.role, air) end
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
        local sq = job.sq
        local mode = job.air and 'air' or (sq.class == 'navy' and 'naval' or 'land')
        local fp = __blueprints[job.id] and __blueprints[job.id].Footprint
        local x, z = Slot(S, job.g, mode, fp and math.max(fp.SizeX or 1, fp.SizeZ or 1) or 1)
        local army = NextArmy(S)
        local y = GetTerrainHeight(x, z)
        if mode == 'naval' then y = GetSurfaceHeight(x, z) end
        if job.air then y = y + 6 end
        local ok, unit = pcall(CreateUnitHPR, job.id, army.Name, x, y, z, 0, 0, 0)
        if ok and unit then
            -- [rsstand] (open ground, but cut off, as the top of a rim: the unit goes to its squad's own place)
            if job.g.out and mode == 'land' and (x ~= job.g.x or z ~= job.g.z) then
                local px, pz = S.playerCentre[1], S.playerCentre[2]
                local okp, can = pcall(function() return unit:CanPathTo({ px, GetTerrainHeight(px, pz), pz }) end)
                if okp and can == false then
                    x, z = job.g.x, job.g.z
                    Warp(unit, { x, GetTerrainHeight(x, z), z })
                    S.rsCutOff = (S.rsCutOff or 0) + 1
                end
            end
            unit.ReforgedWave = sq.wave
            unit.SvRole = job.role
            unit.SvBorn = GetGameTick()
            unit.SvPx, unit.SvPz = x, z
            unit.SvSpawnX, unit.SvSpawnZ = x, z
            unit.SvLast = GetGameTick()
            if S.surprise then Surprises.LessWreck(unit, sq.wave) end
            if sq.hp and (job.role == 'ex' or job.role == 'exair') then unit.SvHp = sq.hp end   -- (table 2: what this experimental is worth of its round)
            if job.boss and (job.role == 'ex' or job.role == 'exair') then
                -- (the experimental of a boss squad: stronger, and a hook for special abilities later)
                local hp = unit:GetBlueprint().Defense and unit:GetBlueprint().Defense.MaxHealth
                if hp and hp > 0 and not sq.hp then
                    local mul = math.max(0.7, math.min(3.5, S.diff.boss * (0.8 + 0.05 * sq.wave)))
                    unit:SetMaxHealth(hp * mul)
                    unit:SetHealth(unit, hp * mul)
                end
                unit.ReforgedBoss = true
                S.bosses = S.bosses + 1
                if BossHooks.OnMade then pcall(BossHooks.OnMade, S, unit, job.id, sq.wave) end
            end
            table.insert(S.units, unit)
            table.insert(sq.units, unit)
            S.alive = S.alive + 1
            S.waveUnits = S.waveUnits + 1   -- [rsbal1] (counted at once: the panel and the round's end read it before the manager's next count)
            S.spawned = S.spawned + 1
            if Tuning.OnUnit then pcall(Tuning.OnUnit, unit, job.id, sq.wave, job.role) end
        else
            WARN("Reforged survival: could not make " .. tostring(job.id) .. ": " .. tostring(unit))
        end
        sq.left = sq.left - 1
        made = made + 1
    end
    return made
end

local function SpecUnits(spec)
    local n = spec.ex and 1 or 0
    for _, m in spec.members do n = n + m.count end
    return n
end

local function SpawnWave(S, w, planned)
    local plan = planned or PlanWave(S, w)
    local alive, queued = S.alive, table.getn(S.pending)
    if alive + queued >= Tuning.Cap then
        S.held = math.min(S.held + plan.budget, plan.budget * 3)
        Note(string.format("wave %d held at tick %d: %d wave units alive, %d waiting, the cap is %d", w, GetGameTick(), alive, queued, Tuning.Cap))
        Event(S, { k = 'held', w = w, alive = alive, cap = Tuning.Cap })
        S.wave = w
        return
    end
    local use = S.gates
    if S.side == 'random' and S.gates[1] then use = { S.gates[Random(1, table.getn(S.gates))] } end
    for _, g in S.allGates do g.used = 0 end
    for _, n in S.nests do n.used = 0 end
    local dirs, seen = {}, {}
    local function Add(g)
        if not seen[g.dir] then seen[g.dir] = true; table.insert(dirs, g.dir) end
    end
    local rr = { land = 0, air = 0, navy = 0 }
    local function GateFor(kind)
        local list = use
        if kind == 'air' then list = S.allGates elseif kind == 'navy' then list = S.waterGates end
        if not list[1] then list = S.allGates end
        if S.rsPick and S.rsPick(kind, rr[kind] + 1) then   -- (Reforged Survival's table 2 draws the sides a wave comes from)
            rr[kind] = rr[kind] + 1
            return S.rsPick(kind, rr[kind])
        end
        if S.side == 'random' and (kind == 'air' or kind == 'navy') then list = { list[Random(1, table.getn(list))] } end
        rr[kind] = rr[kind] + 1
        return list[math.mod(rr[kind] - 1 + w, table.getn(list)) + 1]
    end
    -- the cap: whole squads that do not fit are left out (the bosses never, the last queued first)
    local room = Tuning.Cap - alive - queued
    local chosen = {}
    local count = { land = 0, air = 0, navy = 0 }
    local left = 0
    local function Take(spec, g)
        local n = SpecUnits(spec)
        if n <= room then
            room = room - n
            table.insert(chosen, { spec = spec, g = g, boss = false })
        else
            left = left + Units.SquadMass(spec)
        end
    end
    -- the bosses first (they take room first)
    local function GateOf(spec)   -- [rsbal1] (Reforged Survival: the place beside the dome's CURRENT edge, in the gate's direction)
        local g = GateFor(spec.kind)
        if S.rsGate then g = S.rsGate(g, spec) end
        return g
    end
    for _, spec in plan.bossSquads do
        room = room - SpecUnits(spec)
        table.insert(chosen, { spec = spec, g = GateOf(spec), boss = true })
    end
    for _, spec in plan.squads do Take(spec, GateOf(spec)) end
    for i, n in S.nests do
        local p = plan.nest[i]
        if p then
            for _, spec in p do Take(spec, n) end
        end
    end
    if left > 0 then S.held = S.held + left end
    local units, bossN = 0, 0
    for _, c in chosen do
        local spec = c.spec
        local sq = Squads.NewSquad(S, spec, w)
        Queue(S, spec, sq, c.g, c.boss)
        units = units + SpecUnits(spec)
        count[spec.kind] = count[spec.kind] + 1
        if c.boss and spec.ex then bossN = bossN + 1 end
        Add(c.g)
    end
    S.wave = w
    S.lastSpawnTick = GetGameTick()
    Note(string.format("wave %d%s at tick %d: %d units in %d squads (land %d, air %d, navy %d, boss units %d), budget %d (adaptive %.2f), from %s; %d alive before%s",
        w, plan.boss and " (boss)" or "", GetGameTick(), units, table.getn(chosen), count.land, count.air, count.navy, bossN, plan.budget, S.adapt,
        table.concat(dirs, ","), alive, left > 0 and (", " .. math.floor(left) .. " mass left out for the cap") or ""))
    S.survived = w - 1
    Event(S, { k = 'wave', w = w, units = units, boss = plan.boss, air = count.air > 0, navy = count.navy > 0, dirs = dirs, bosses = bossN, squads = table.getn(chosen) })
    return units, plan.budget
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
        local nest = { x = nx, z = nz, ix = g.ix, iz = g.iz, dir = g.dir, units = {}, alive = false, used = 0, layer = 'land' }
        local army = S.armies[1]
        local function Put(id, x, z, hp)
            if not Units.KnownId(id) then return nil end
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

-- ---- the wave army's economy -----------------------------------------------------------------------------------------

-- large energy storage, kept full: shields, stealth fields and the upkeep of every wave unit are paid. (The engine's
-- GiveStorage holds one kind at a time, each call replaces the other: energy only. Mass: a stream of mass income on every
-- turn, so a unit with a mass upkeep is paid too.)
local FULL = 5000000
local MASS_PER_TURN = 2000

local function FundSetup(S)
    for _, b in S.armies do
        b:GiveStorage('ENERGY', FULL)
        b:GiveResource('ENERGY', FULL)
    end
end

local function Fund(S)
    for _, b in S.armies do
        local stored = b:GetEconomyStored('ENERGY')
        if stored < FULL * 0.8 then b:GiveResource('ENERGY', FULL - stored) end
        b:GiveResource('MASS', MASS_PER_TURN)
    end
end

-- ---- adaptive difficulty -----------------------------------------------------------------------------------------------

local function PlayerStat(S, name)
    local sum = 0
    for _, b in S.players do
        local st = b:GetArmyStat(name, 0)
        sum = sum + (st and st.Value or 0)
    end
    return sum
end

local function Clamped(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

-- a wave's result: how fast the players cleared it, what they lost, how strong they are. leftFrac: the share of the
-- wave still alive when the next one came (nil when it was cleared in time)
local function Adapt(S, rec, secs, leftFrac)
    local ratio = (secs or S.interval) / math.max(5, S.interval)
    local lost = PlayerStat(S, 'Units_MassValue_Lost') - rec.lost0
    local lossRatio = lost / math.max(1, rec.budget)
    local value = PlayerStat(S, 'Units_MassValue_Built') - PlayerStat(S, 'Units_MassValue_Lost')
    local power = value / math.max(1, rec.budget * 4)
    local s = 0
    if leftFrac and leftFrac > 0.9 and lossRatio < 0.05 then
        s = 0   -- (nothing of it has been fought yet and nothing lost: it is still on its way, a slow walk is not a hard wave)
    elseif leftFrac then
        s = s - (0.4 + 0.8 * leftFrac)
    elseif ratio < 0.3 then s = s + 0.5
    elseif ratio < 0.55 then s = s + 0.25
    elseif ratio >= 0.9 then s = s - 0.3 end
    local onTheWay = leftFrac and leftFrac > 0.9 and lossRatio < 0.05
    if not onTheWay then
        if lossRatio < 0.05 then s = s + 0.3
        elseif lossRatio < 0.2 then s = s + 0.1
        elseif lossRatio < 0.5 then s = s - 0.2
        else s = s - 0.6 end
        if power > 3 then s = s + 0.3 elseif power > 1.5 then s = s + 0.1 elseif power < 0.7 then s = s - 0.3 end
    end
    s = Clamped(s, -1, 1)
    local before = S.adapt
    if S.adaptive then
        S.adapt = Clamped(S.adapt * (1 + 0.15 * s), S.adaptMin or 0.65, 1.6)   -- [rsbal1] (Practice Hard: never below 1)
    end
    S.adaptLog[table.getn(S.adaptLog) + 1] = { w = rec.w, secs = secs, left = leftFrac, loss = lossRatio, power = power, s = s, mul = S.adapt }
    Note(string.format("wave %d result: %s, lost %d mass (%.2f of its budget), strength %.2f: score %.2f, adaptive %.2f -> %.2f%s",
        rec.w, leftFrac and string.format("not cleared in time (%.0f%% left)", leftFrac * 100) or string.format("cleared in %ds (%.2f of the interval)", secs or 0, ratio),
        lost, lossRatio, power, s, before, S.adapt, S.adaptive and "" or " (adaptive off)"))
end

local function AdaptWatch(S)
    local now = GetGameTick()
    for i = table.getn(S.recs), 1, -1 do
        local rec = S.recs[i]
        local left = S.waveCount[rec.w] or 0
        local pending = 0
        for _, j in S.pending do if j.sq.wave == rec.w then pending = pending + 1 end end
        if left + pending == 0 and rec.units > 0 and now - rec.tick >= 20 then   -- (not in the tick it was made: the count of living ones comes a little later)
            Adapt(S, rec, (now - rec.tick) / 10, nil)
            table.remove(S.recs, i)
        elseif S.wave > rec.w and left + pending > 0 and rec.units > 0 and now - rec.tick >= S.interval * 10 then
            Adapt(S, rec, nil, math.min(1, (left + pending) / rec.units))
            table.remove(S.recs, i)
        end
    end
end

-- ---- the manager -----------------------------------------------------------------------------------------------------

local function Prune(S)
    local keep, alive, hidden = {}, 0, 0
    local counts = {}
    local waveAlive = 0
    for _, u in S.units do
        if Alive(u) then
            table.insert(keep, u)
            alive = alive + 1
            if u.SvSurprise then hidden = hidden + 1 end
            local w = u.ReforgedWave
            if w then counts[w] = (counts[w] or 0) + 1; waveAlive = waveAlive + 1 end
        elseif not u.SvSurprise then   -- (not of a wave: 219 destroyed of 218 made)
            S.killed = S.killed + 1
        end
    end
    S.units = keep
    S.alive = alive
    S.hidden = hidden   -- (the living units of the surprises: the panel does not count them, nothing announces them)
    S.waveCount = counts
    S.waveUnits = waveAlive
end

local function Publish(S)
    if S.rs then S.events = {}; return end   -- [rsurv1] (Reforged Survival has its own panel: rsurv_mode.lua)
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
    local pa, pn, pd = Pockets.Info(S)
    local pct
    if S.adaptive then
        local v = (S.adapt - 1) * 100
        if v >= 0 then pct = math.floor(v + 0.5) else pct = -math.floor(-v + 0.5) end
    end
    local t = {
        s = state, w = S.wave, n = S.total, next = S.nextWave, t = seconds, alive = S.alive - (S.hidden or 0), cap = Tuning.Cap,
        nests = S.nestsAlive, nestsTotal = S.nestsTotal, boss = S.nextBoss and true or false, d = S.difficulty,
        survived = S.survived, e = events, a = pct, pa = pa, pn = pn, pd = pd, nk = S.nukeIn,
    }
    Sync.ReforgedSurvival = t
end

local function Manage(S)
    local step = 0
    while not S.ended and not IsGameOver() do
        WaitTicks(5)
        Prune(S)
        MakePending(S)
        Fund(S)
        CheckNests(S)
        Pockets.Tick(S)
        if S.surprise then Surprises.Safely('Tick', S) end
        AdaptWatch(S)
        step = step + 5
        if step >= Tuning.StepTicks then
            step = 0
            if not S.targets[1] or GetGameTick() - S.targetsAt >= 50 then Squads.RefreshTargets(S) end
            Squads.Step(S)
        end
        -- a wave is cleared when nothing of it is alive or waiting
        if S.wave > 0 and S.waveUnits == 0 and not S.pending[1] and S.survived < S.wave then
            S.survived = S.wave
        end
        if math.mod(GetGameTick(), 10) < 5 or S.events[1] then Publish(S) end
    end
end

local function Main(S)
    WaitTicks(6)
    Note(string.format("on: %s, %s waves, first at %ds, then every %ds, %s, nests %s, adaptive %s; %d players (%d humans), %d survival armies, %d gates (%s), %d water gates, %d nests; playable %d x %d",
        S.difficulty, S.total > 0 and tostring(S.total) or "endless", S.first, S.interval, S.side, S.nestsOn and "on" or "off", S.adaptive and "on" or "off", S.playerCount,
        S.humans, table.getn(S.armies), table.getn(S.gates), S.markerGates and "from the map's markers" or "computed", table.getn(S.waterGates), S.nestsTotal, S.rect[3] - S.rect[1], S.rect[4] - S.rect[2]))
    Event(S, { k = 'start', n = S.total, first = S.first, interval = S.interval, d = S.difficulty, nests = S.nestsTotal, side = S.side, adaptive = S.adaptive })
    local w = 0
    S.nextTick = GetGameTick() + S.first * 10
    while not IsGameOver() do
        w = w + 1
        S.nextWave = w
        S.nextBoss = IsBoss(S, w)
        while GetGameTick() < S.nextTick and not IsGameOver() do WaitTicks(5) end
        if IsGameOver() then return end
        if w == 1 then
            local startAt = Tuning.StartWave or tonumber(ScenarioInfo.Options and ScenarioInfo.Options.ReforgedSurvivalStartWave)   -- (a test's: begin at this wave)
            if startAt and startAt > 1 then w = math.floor(startAt); S.nextWave = w end
        end
        local rec = { w = w, tick = GetGameTick(), lost0 = PlayerStat(S, 'Units_MassValue_Lost'), budget = 0, units = 0 }
        local units, budget = SpawnWave(S, w)
        if units then
            rec.units, rec.budget = units, budget
            table.insert(S.recs, rec)
        end
        Pockets.OnWave(S, w)
        if S.surprise then Surprises.Safely('OnWave', S, w) end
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
        if S.waveUnits == 0 and not S.pending[1] then
            S.survived = S.total
            S.won = true
            Note(string.format("the last wave is destroyed at tick %d", GetGameTick()))
            return
        end
    end
end

-- ---- starting --------------------------------------------------------------------------------------------------------

-- a probe unit made at a player start: can a walking unit reach (x, z) from there? nil when it cannot be asked
local function CanReach(S, x, z)
    local best, bd
    for _, s in S.starts do
        local d = Dist2(x, z, s[1], s[2])
        if not bd or d < bd then best, bd = s, d end
    end
    if not best then return nil end
    local ok, r = pcall(function()
        local probe = CreateUnitHPR('uel0106', S.armies[1].Name, best[1], GetTerrainHeight(best[1], best[2]), best[2], 0, 0, 0)
        local reach = probe:CanPathTo({ x, GetTerrainHeight(x, z), z })
        probe:Destroy()
        -- (the players' own walls round the start point close the way to it, and with it every site and landing was refused: a ring of 9 x 9
        -- was enough. The gates had a way to the starts before anything was built, so a way from the place to one of them says the same)
        if not reach and S.gatesReach and GoodGround(x, z) then
            probe = CreateUnitHPR('uel0106', S.armies[1].Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            for i, g in S.gates do
                if i > 4 then break end
                if probe:CanPathTo({ g.x, GetTerrainHeight(g.x, g.z), g.z }) then reach = true; break end
            end
            probe:Destroy()
        end
        return reach and true or false
    end)
    if ok then return r end
    return nil
end

-- [rsurv1] what the mode's own file (rsurv_mode.lua) uses of this one
function Api()
    return { SpawnWave = SpawnWave, PlanWave = PlanWave, PlayerStat = PlayerStat, Adapt = Adapt, IsBoss = IsBoss, Alive = Alive, Note = Note, Event = Event, Clamp = Clamp, Land = Land,
             Ground = function(x, z) return { x, GetTerrainHeight(x, z), z } end }
end

-- (TODO 270) every wave army in one colour, whichever slot its units come from: the first of the enemy slots' lobby colours that no player and
-- no ally has, else the first of the list that is free. Units, icons, minimap and score board take an army's colour from here; an army that has
-- the colour already is left as it is (Reforged Survival's one wave army keeps its own).
local function OneColour(S)
    local setup = ScenarioInfo.ArmySetup or {}
    local function Of(brain) local a = setup[brain.Name] or {}; return tonumber(a.ArmyColor) or tonumber(a.PlayerColor) or 0 end
    local taken, pick = {}, nil
    for _, b in S.players do taken[Of(b)] = true end
    for _, a in S.armies do if not pick and Of(a) > 0 and not taken[Of(a)] then pick = Of(a) end end
    if not pick then
        pick = 1
        while taken[pick] do pick = pick + 1 end
    end
    -- Reforged's own colours (11 to 20) are only in the interface's list, SetArmyColorIndex does not know them here: those go by their value
    local rgb = nil
    local known = table.getn(import('/lua/gameColors.lua').GameColors.PlayerColors)
    if pick > known then
        local hex = import('/moho64ui/reforged/colors.lua').Extra[pick - known]
        if not hex then return end
        rgb = { tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16), tonumber(string.sub(hex, 7, 8), 16) }
    end
    for _, a in S.armies do
        if Of(a) ~= pick then
            if rgb then SetArmyColor(a:GetArmyIndex(), rgb[1], rgb[2], rgb[3])
            else SetArmyColorIndex(a:GetArmyIndex(), pick - 1) end   -- (counted from 0)
        end
    end
    Note(string.format("the wave armies (%d) are shown in colour %d", table.getn(S.armies), pick))
end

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
    if RsOn() then diffKey = (o.ReforgedRSurvivalMode == 'easy' or o.ReforgedRSurvivalMode == 'hard') and o.ReforgedRSurvivalMode or 'normal' end   -- [rsurv1]
    local S = {
        difficulty = diffKey, diff = Difficulties[diffKey],
        first = Number(o.ReforgedSurvivalFirstWave, 180, 1, 7200),
        interval = Number(o.ReforgedSurvivalInterval, 90, 5, 7200),
        total = 20,
        side = (o.ReforgedSurvivalSide == 'far' or o.ReforgedSurvivalSide == 'random') and o.ReforgedSurvivalSide or 'all',
        nestsOn = o.ReforgedSurvivalNests ~= 'off',
        adaptive = o.ReforgedSurvivalAdaptive ~= 'off', adapt = 1, adaptLog = {}, recs = {},
        players = {}, armies = {}, units = {}, pending = {}, events = {}, targets = {}, carry = {}, nests = {}, squads = {}, bad = {},
        alive = 0, wave = 0, nextWave = 1, spawned = 0, killed = 0, bosses = 0, held = 0, refund = 0, survived = 0, nextArmy = 0,
        nestsDestroyed = 0, nestsTotal = 0, nestsAlive = 0, targetsAt = -1000, startTick = GetGameTick(),
        waveCount = {}, waveUnits = 0, squadId = 0, recycled = 0, gaveUp = 0, kites = 0, fallbacks = 0, focus = 0,
        pockets = {}, pocketsMade = {}, pocketCount = 0, pocketsCleared = 0, launches = 0,
        hasRealTargets = false,
    }
    if RsOn() then
        S.rs = true   -- [rsurv1]
        S.nestsOn = false
        S.adaptive = false
        S.total = 0
    elseif o.ReforgedSurvivalWaves == 'endless' then S.total = 0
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
    local okc, whyc = pcall(OneColour, S)
    if not okc then Note("could not give the wave armies one colour: " .. tostring(whyc)) end
    Units.Setup(not S.rs and Surprises.LevelOf() ~= nil)
    S.unl = Units.Unlocks(S.diff)
    -- what the other parts need of this file
    S.note = Note
    S.event = function(e) Event(S, e) end
    S.compass = Compass
    S.clamp = function(x, z) return Clamp(S, x, z) end
    S.goodGround = GoodGround
    S.canReach = function(x, z) return CanReach(S, x, z) end
    S.waveBudget = function(w) return WaveBudget(S, w) end
    S.waveCap = function() return Tuning.Cap end
    S.clockAdd = function() return Tuning.ClockAdd end
    Surprises.Setup(S)
    State = S
    FundSetup(S)
    MakeGates(S)
    MakeNests(S)
    S.nestsAlive = S.nestsTotal
    Squads.RefreshTargets(S)
    Note(string.format("gates: %d of %d edge places on dry land, %d used, far enough from the starts (%d units), %s%s; water: %d gates, %d bays%s; %d pocket markers",
        S.edgeGood, S.edgeCandidates, table.getn(S.gates), math.floor(S.safeDistance or 0), S.probe or "no probe", S.airOnly and "; AIRCRAFT ONLY" or "",
        table.getn(S.waterGates), table.getn(S.bays), S.navalOK and " (navy comes)" or "", table.getn(S.pocketMarkers)))
    if S.rs then
        Tuning.PerTick = 400   -- [rsurv1] (a wave is made at once)
        ForkThread(function() import('/moho64ui/reforged/rsurv_mode.lua').Main(S, Api()) end)   -- (no pcall: it waits)
    else
        ForkThread(function() Main(S) end)
    end
    ForkThread(function() Manage(S) end)
end

-- ---- the end ---------------------------------------------------------------------------------------------------------

local function Finish(S, win)
    if S.ended then return end
    S.ended = true
    local seconds = math.floor((GetGameTick() - S.startTick) / 10)
    if win then S.survived = S.total end
    Note(string.format("ended: %s at tick %d, waves survived %d of %s, %d wave units made, %d destroyed, nests destroyed %d of %d, boss units %d, recycled %d (stuck) + %d (arrived, nothing in reach), targets given up %d, pockets %d cleared of %d, launches %d, artillery step-backs %d, experimental fall-backs %d, focus bursts %d, adaptive %.2f",
        win and "victory" or "defeat", GetGameTick(), S.survived, S.total > 0 and tostring(S.total) or "endless", S.spawned, S.killed,
        S.nestsDestroyed, S.nestsTotal, S.bosses, S.recycled, S.recycledArrived or 0, S.gaveUp, S.pocketsCleared, table.getn(S.pockets), S.launches, S.kites, S.fallbacks, S.focus, S.adapt))
    if S.rs then pcall(function() import('/moho64ui/reforged/rsurv_mode.lua').Ended(S, seconds) end) end   -- [rsurv1]
    Event(S, { k = 'end', win = win, survived = S.survived, n = S.total, killed = S.killed, nestsDestroyed = S.nestsDestroyed,
        nestsTotal = S.nestsTotal, seconds = seconds, pockets = table.getn(S.pockets), pocketsCleared = S.pocketsCleared })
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
    elseif RsOn() then
        check = categories.COMMAND   -- [rsurv1] (Reforged Survival: the commander's death always loses)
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
