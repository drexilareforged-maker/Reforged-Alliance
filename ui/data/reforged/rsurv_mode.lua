-- Reforged Survival, the mode's rules (ours, 2026-12-20; builder rsurv1, stage 2). The simulation's half; the dome (its look, its limit,
-- its closing kill) is /moho64ui/reforged/rsurv_sim.lua, the waves are survival_sim.lua's (the wave army, squads, units: this mode is
-- played on that machinery, started by its Begin when the lobby's option ReforgedRSurvival is 'on'), the interface's half is
-- /moho64ui/reforged/rsurv.lua (the panel, the wave card, the arrows, the Recall button, the result).
--
-- The lobby's options (Reforged games only):
--   ReforgedRSurvival       'off' (default) | 'on'
--   ReforgedRSurvivalMode   'ranked' (default: the fixed curve, strategic missiles banned) | 'easy' | 'hard' (Practice: the waves follow how the
--                           player is doing; missiles allowed)
--   ReforgedRSurvivalSeed   'off' (default) | a number (a week's seed: the same waves every time it is played)
--   ReforgedRSurvivalTable  '1' | '2': the wave table (2026-12-30). 2: the clock that never waits, rsurv_waves.lua: every new game. 1: the rules
--                           below and the Balance table here, as they were to ui-109. A Ranked game that does not say is on table 1: it comes from a
--                           launcher that knows no tables, and a week begun on table 1 is ended on it. Everything else that does not say is on 2.
--
-- The player is alone in the middle of the map under the peacetime dome with four extractors. Rounds, one after another:
--   BUILD    the dome is up (nothing out of it, nothing in it). 4:00 in round 1, 1:15 after, 2:00 before a boss round. The wave card
--            says what is coming. Then the dome goes down;
--   WAVE     the whole wave appears at once at the edge of the dark (RS_SPAWN_1..8 of the map, else eight places on a ring), arrows
--            tell from where for 5 seconds. It ends when every enemy is dead, or when the wave's TIMER runs out (surv-timer, 2026-12-21:
--            Balance.Timer, shown on the panel; the last ones are lit and charge the dome for the last minute and a half). The timer is
--            what keeps a round from being held open by one enemy left alive;
--   CLOSING  15 seconds after the last kill (or after the timer's end) the dome comes back: at its NEW size (the smallest that adds at least one mass point and, where
--            the map lets it, at most four), the edge pulses red, the Recall button sends the units outside home; at 0 everything of the
--            player's still outside the new dome is destroyed (extractors built on the next ring survive); after a timer's end every
--            enemy unit still alive, anywhere, is destroyed as well. Then the next round.
-- Loss: the commander dies. Result: rounds survived, then time, then score (the mass of the waves destroyed).
-- After the last mass point no growth adds one: the dome stays at its last size (inside the spawn ring with a margin), and the wave
-- card says so; the game goes on for ever.
--
-- Determinism: only the simulation's own Random (or, with a seed, the generator below), the tick and arithmetic.

local Rs = import('/moho64ui/reforged/rsurv_sim.lua')
local Entity = import('/lua/sim/Entity.lua').Entity
local Units = import('/moho64ui/reforged/survival_units.lua')

Tuning = {
    FirstBuild = 240,   -- seconds of build in round 1
    Build = 75,         -- seconds of build after
    BossBuild = 120,    -- seconds of build before a boss round
    Closing = 15,       -- seconds from the last kill to the dome closing
    Straggle = nil,     -- (a test's) seconds after the wave came when the last units are lit and charge; else Balance.Timer.lead before the timer's end
    -- [surv-timer] the old removal (Remove, 600 s) is gone: the wave's timer (Balance.Timer) ends every round, and the lighting-up of the last
    -- units is folded into it (Balance.Timer.lead seconds before the end)
    Unarmed = 30,       -- seconds after the last armed enemy of the wave is dead: the wave's unarmed units (scouts) are removed and do not hold the round
    Stand = { again = 20, gone = 45, last = 6, share = 0.08,   -- [rsstand] the round's last enemies that stand still: see StandStill
        harmless = { again = 40, gone = 60 } },   -- (TODO 270) ... that have a target but hurt nothing: longer, a siege gun has 20 s between two shots
    Arrow = 5,          -- seconds the arrows show
    Start = 40,         -- the first dome's radius (at most; just short of the next mass point)
    Pad = 6,            -- a dome grown to a mass point is this much wider than the point's distance
    Fit = 3,            -- a mass point is inside when its distance plus this is within the radius (the extractor's own size)
    Margin = 40,        -- the dome never grows wider than the nearest spawn place's distance less this
    Budget = 480,       -- mass of round 1 at normal difficulty
}

-- ======================================================================================================================================
-- THE BALANCE TABLE (rsbal1, 2026-12-20; players found the mode far too easy). Everything that sets how hard a round is
-- lives here, so it can be retuned fast after the next player feedback. Time is the mode's own clock in minutes since the game started
-- (the NOMINAL minute a round's wave is planned to come: the build phases of the mode and Balance.Wave seconds a round for the wave and
-- the closing; so the waves are the same for everyone, and a Ranked week's seed means the same waves). Ranked is a fixed curve (nothing
-- here reads the player); Practice (Easy, Hard) also reads the player's economy (Mode.econ).
-- ======================================================================================================================================
Balance = {
    -- the share of the squads of tier 1, 2, 3 at a minute (between two rows linear); a Mode's `time` stretches the minutes (Easy 1.5: the
    -- same ramp a half slower)
    Tiers = {
        { 0,    1.00, 0.00, 0.00 },
        { 4,    1.00, 0.00, 0.00 },
        { 6.5,  0.55, 0.45, 0.00 },     -- tier 2 comes into the waves at about 5-6 minutes
        { 8,    0.25, 0.65, 0.10 },
        { 10,   0.05, 0.70, 0.25 },     -- mostly tier 2, some tier 3 at about 10
        { 12,   0.00, 0.55, 0.45 },
        { 15,   0.00, 0.25, 0.75 },     -- tier 3 the main body at about 15
        { 20,   0.00, 0.10, 0.90 },
        { 100,  0.00, 0.05, 0.95 },
    },
    -- the share of a wave's LAND budget kept for experimentals (by minute): the first ones at about 15, several by 20-25
    Ex = { { 0, 0 }, { 13, 0 }, { 15, 0.08 }, { 18, 0.25 }, { 22, 0.45 }, { 28, 0.60 }, { 100, 0.60 } },
    -- the mass of a wave: Budget * mode.budget * exp(Rate * (minute / mode.time - 4)) from minute 4 on (round 1's is Budget * mode.budget)
    Budget = 1800,
    Rate = 0.16,
    -- air: the share of the budget that flies, from round `from` (a step more each round, up to `max`); gunships and escorts come with
    -- the higher tiers
    Air = { from = 2, first = 0.14, step = 0.035, max = 0.40 },
    -- seconds a round's wave and closing are reckoned to take when the minutes of later rounds are planned
    Wave = 100,
    FirstBuild = 240,
    -- the modifiers (Armoured, Fast, Double swarm, Air only, Night) from this round on
    ModFrom = 8,
    -- the size of a boss's escort squads against the old mode's (1): the boss itself is an experimental of the faction's pool
    BossEscort = 0.35,
    -- the share of a boss round's budget that the ordinary squads get (the boss and its escorts come on top)
    BossBase = 0.3,
    Spawn = { GapSec = 24, GapMin = 50, GapMax = 150, AirSec = 22, AirMin = 100, AirMax = 330 },   -- where a wave appears: units beyond the dome's edge = the squad's fastest unit's speed x seconds (ground), clamped; aircraft further out
    -- one squad is at most this part of the share kept for a kind (bigger budgets make bigger squads, not endless squads)
    Squads = 9,
    -- what the player's mass income per second is taken to be at a minute: 6 + 0.25 m^2 (Practice's budget follows how far the player is above or below)
    Income = { 6, 0.25 },
    -- THE WAVE'S TIMER (surv-timer, 2026-12-21; player feedback: a wave never ended while one enemy lived, so a player could leave a
    -- slow unit alone and build up in peace). From the moment a wave appears the panel counts down "THE DOME CLOSES IN m:ss". The wave
    -- has  min(max, first + perRound * (round - 1))  seconds, + boss for a boss round, + modExtra[modifier] for a modifier that makes the
    -- wave tougher to clear, times the mode's `timer` factor (Modes below), rounded to 5 s. Every enemy dead before that ends the round
    -- at once, as before. At the end the 15-second closing step runs, then the dome closes: the player's units outside it are destroyed
    -- AND every enemy unit still alive anywhere is destroyed. The numbers are from the clearing times of the self-playing runs (the strong
    -- reference defender of rsbal1, Ranked and Hard games, seconds from the wave's appearing to its last kill, runs the defender could not
    -- finish left out): round 1 median 64, p90 158, longest 196; round 2 130 / 192 / 226; rounds 3-4 152 / 209 / 251; round 5 (boss) 183 / 242 /
    -- 310; rounds 6-9 205 / 316 / 598; rounds 11-14 174 / 218 / 269; rounds 15 on 194 / 474 / 545. The table gives every wave about the 90th
    -- percentile of what that defender needed or more (a real player is quicker than a bot that hunts).
    Timer = {
        first = 200,       -- seconds the first wave has
        perRound = 14,     -- more for every round after the first
        max = 420,         -- the most an ordinary round has (reached in round 17)
        boss = 120,        -- more for a boss round
        modExtra = { armoured = 60, double = 60 },   -- more for a wave with half as much health again, or nearly twice the units
        lead = 90,         -- the last enemies are lit and charge the dome this many seconds before the timer's end (not in a shorter round than 2 x lead)
    },
    -- [surv47] (2026-12-26, a player's long test, TODO 47) the pause before a wave gets shorter: from round `from` on this many seconds
    -- less every round, never under `least` (x the mode's `timer`). The first boss came in round 5 of Ranked and Hard and ended five of
    -- six of our reference games; now in round 7 (Modes, `boss`).
    Shorter = { from = 5, step = 6, least = 30 },
    -- the share of the "air raid" modifier's wave that flies (it was all of it: "air comes without ground")
    AirRaid = 0.7,
    Modes = {
        hard   = { bossHp = 0.9, time = 1.00, budget = 1.00, build = 60, bossExtra = 30, boss = 7, places = 2, timer = 1.00, econ = { k = 1.20, lo = 0.90, hi = 2.50 }, adaptMin = 1.0 },
        ranked = { bossHp = 0.8, time = 1.06, budget = 0.90, build = 75, bossExtra = 30, boss = 7, places = 1, timer = 1.00 },
        easy   = { bossHp = 0.6, time = 1.40, budget = 0.80, build = 90, bossExtra = 30, boss = 8, places = 0, timer = 1.50, econ = { k = 1.00, lo = 0.70, hi = 1.40 } },
    },
}

State = nil     -- the game's state (nil when the mode is not in play)
Log = {}

local function Note(text)
    table.insert(Log, text)
    if table.getn(Log) > 300 then table.remove(Log, 1) end
    LOG("Reforged Survival: " .. text)
end

-- ---- the generator of a seeded game ----------------------------------------------------------------------------------------

local seedState = nil
-- the engine's Random is a global the other files look up when they call it: swapped for the planning of a seeded game
local function SetRandom(f) getfenv(0).Random = f end
local function SeededRandom(lo, hi)
    seedState = math.mod(seedState * 16807, 2147483647)
    if not lo then return seedState / 2147483647 end
    if not hi then hi = lo; lo = 1 end
    return lo + math.mod(math.floor(seedState / 7), hi - lo + 1)
end

-- ---- the wave table --------------------------------------------------------------------------------------------------------

-- boss rounds: the first at Mode.boss (7 in Hard and Ranked, 8 in Easy), then every fifth; one more boss each time (up to 5)
local State0
-- the wave table a game is played on (the option's text at the top of this file)
function TableOf(o, mode)
    local t = tonumber(o.ReforgedRSurvivalTable)
    if t == 1 or t == 2 then return t end
    return mode == 'ranked' and 1 or 2
end

function ModeCfg(S) return Balance.Modes[S.rsMode] or Balance.Modes.ranked end

local function Bosses(w)
    local S = State0
    local cfg = ModeCfg(S or { rsMode = 'ranked' })
    if w < cfg.boss or math.mod(w - cfg.boss, 5) ~= 0 then return 0 end
    return math.min(5, 1 + math.floor((w - cfg.boss) / 5))
end

local function BossKind(w, i)
    if i == 1 then return 'land' end
    if i == 2 then return 'air' end
    return nil
end

local Mods = { 'armoured', 'fast', 'double', 'air', 'night' }

-- the modifier of round w ('' none): from round 20, one of five, in an order fixed by the seed (the same for everyone without one)
local function ModOf(S, w)
    if w < Balance.ModFrom then return '' end
    local pick = math.mod(math.floor((S.seedBase or 0) / 3) + w * 7 + math.floor(w / 5) * 3, 5) + 1
    return Mods[pick]
end

local Scouts = { 'uel0101', 'ual0101', 'url0101', 'xsl0101' }
local AirScouts = { 'uea0101', 'uaa0101', 'ura0101', 'xsa0101' }

-- the squads the table adds: round 3 brings scouts (the first thing that lights the dark), round 6 on a few fast raiders more
local function Extra(S, w)
    local list = {}
    if w == 3 then
        local Units = import('/moho64ui/reforged/survival_units.lua')
        local f = Units.RandomFaction('land', 'core', 1) or 1
        if Units.KnownId(Scouts[f]) then
            table.insert(list, { kind = 'land', faction = f, tier = 1, members = { { id = Scouts[f], count = 4, role = 'scout', tier = 1 } } })
        end
        if Units.KnownId(AirScouts[f]) then
            table.insert(list, { kind = 'air', faction = f, tier = 1, members = { { id = AirScouts[f], count = 2, role = 'scout', tier = 1 } } })
        end
    end
    return list
end

-- seconds of build before round w's wave. `planned`: without the later rounds' shortening ([surv47]: the waves' sizes stay on the
-- old clock, so a shorter pause makes the later rounds harder, not the waves smaller)
function BuildOf(S, w, planned)
    local cfg = ModeCfg(S)
    if w == 1 then return Tuning.FirstBuild end
    if S.rsTimesGiven then return Bosses(w) > 0 and Tuning.BossBuild or Tuning.Build end
    local sh = Balance.Shorter   -- [surv47]
    local b = cfg.build
    if w >= sh.from and not planned then b = math.min(b, math.max(sh.least * (cfg.timer or 1), b - sh.step * (w - sh.from + 1))) end
    return b + (Bosses(w) > 0 and cfg.bossExtra or 0)
end

-- [surv-timer] seconds a round's wave has before the dome closes on it (Balance.Timer); the same for everyone in Ranked
function TimerOf(S, w)
    if S.rsTimerGiven then return S.rsTimerGiven end   -- (a test's)
    local t = Balance.Timer
    local sec = math.min(t.max, t.first + t.perRound * (w - 1))
    if Bosses(w) > 0 then sec = sec + t.boss end
    sec = sec + (t.modExtra[ModOf(S, w)] or 0)
    return math.floor(sec * (ModeCfg(S).timer or 1) / 5 + 0.5) * 5
end

-- the minute round w's wave is planned to come (the mode's own clock)
function MinuteOf(S, w)
    S.rsT = S.rsT or { [1] = Tuning.FirstBuild }
    local k = table.getn(S.rsT)
    while k < w do
        k = k + 1
        S.rsT[k] = S.rsT[k - 1] + Balance.Wave + BuildOf(S, k, true)
    end
    return S.rsT[w] / 60
end

function Interp(rows, x, col)
    local n = table.getn(rows)
    if x <= rows[1][1] then return rows[1][col] end
    for i = 2, n do
        if x <= rows[i][1] then
            local a, b = rows[i - 1], rows[i]
            return a[col] + (b[col] - a[col]) * (x - a[1]) / (b[1] - a[1])
        end
    end
    return rows[n][col]
end

function TierWeightsOf(S, w)
    local m = MinuteOf(S, w) / ModeCfg(S).time
    return { Interp(Balance.Tiers, m, 2), Interp(Balance.Tiers, m, 3), Interp(Balance.Tiers, m, 4) }
end

-- the player's mass income per second against what this minute expects (Practice): from the stat of mass produced, between two plans
function EconFactor(S, w)
    local cfg = ModeCfg(S)
    if not cfg.econ then return 1 end
    local produced = 0
    for _, b in S.players do
        local ok, st = pcall(function() return b:GetArmyStat('Economy_TotalProduced_Mass', 0) end)
        if ok and st and st.Value then produced = produced + st.Value end
    end
    local now = GetGameTick()
    local f = 1
    if S.rsEconAt and now > S.rsEconAt then
        local perSec = (produced - S.rsEconMass) / ((now - S.rsEconAt) / 10)
        local m = MinuteOf(S, w) / cfg.time
        local expected = Balance.Income[1] + Balance.Income[2] * m * m
        S.rsIncome = perSec
        f = math.max(cfg.econ.lo, math.min(cfg.econ.hi, perSec / expected)) * cfg.econ.k
    end
    S.rsEconAt, S.rsEconMass = now, produced
    S.rsEcon = f
    return f
end

local function BudgetOf(S, w)
    local cfg = ModeCfg(S)
    local m = MinuteOf(S, w) / cfg.time
    local g = math.exp(Balance.Rate * math.max(0, m - 4))
    local mul = S.rsBudgetMul or 1
    local econ = S.rsEconW and S.rsEconW[w] or 1
    return Balance.Budget * cfg.budget * g * mul * econ
end

-- ---- the map: mass points, rings, the dome's sizes ---------------------------------------------------------------------------

local function MassPoints(cx, cz)
    local pts = {}
    local ok, marks = pcall(function() return import('/lua/sim/ScenarioUtilities.lua').GetMarkers() end)
    if ok and type(marks) == 'table' then
        for name, mk in marks do
            if type(mk) == 'table' and mk.type == 'Mass' and type(mk.position) == 'table' then
                local dx, dz = mk.position[1] - cx, mk.position[3] - cz
                table.insert(pts, { x = mk.position[1], z = mk.position[3], d = math.sqrt(dx * dx + dz * dz), name = name })
            end
        end
    end
    table.sort(pts, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.name < b.name
    end)
    return pts
end

local function Inside(S, p, R)
    return p.d + Tuning.Fit <= R
end

local function CountInside(S, R)
    local n = 0
    for _, p in S.points do if Inside(S, p, R) then n = n + 1 end end
    return n
end

-- the first dome: just short of the fifth point, 40 at most, wide enough for the four nearest
local function StartRadius(S)
    local pts = S.points
    local fourth = pts[4] and pts[4].d + Tuning.Fit or 0
    local R = Tuning.Start
    if pts[5] then R = math.min(R, pts[5].d - Tuning.Fit) end
    if R < fourth then R = fourth end
    if R < 20 then R = 20 end
    return R
end

-- the radius the dome grows to from R: the smallest that adds a mass point (the next one outside, and with it the ones at that distance,
-- 2 to 4 on the map made for the mode); nil when there is none (no more mass points, or the spawn ring is too near)
local function NextRadius(S, R)
    local first
    for _, p in S.points do
        if not Inside(S, p, R) then first = p; break end
    end
    local want
    if first then
        want = first.d + Tuning.Pad
        -- (never so wide that the point after it, at another distance, comes in too, where the gap lets it)
        for _, p in S.points do
            if p.d > first.d + 0.5 then
                local room = p.d - Tuning.Fit - 0.5
                if room >= first.d + Tuning.Fit and want > room then want = room end
                break
            end
        end
    elseif table.getn(S.points) == 0 then
        want = R + 25   -- (a map with no mass points: 25 wider each round)
    else
        return nil
    end
    if S.maxRadius and want > S.maxRadius then return nil end
    return want
end

-- ---- what the player may not build -------------------------------------------------------------------------------------------

local Banned = {
    -- map revealers and the big weapons of the plan
    'uab3104', 'xab3301', 'xeb2402', 'ueb2401', 'urb2302', 'xab2307', 'xsb2401', 'xab1401',
    -- mass fabricators (tech 2 and 3 of every faction)
    'ueb1104', 'uab1104', 'urb1104', 'xsb1104', 'ueb1303', 'uab1303', 'urb1303', 'xsb1303',
}
-- [surv47] (TODO 105) a support commander's resource upgrade makes as much as a fabricator, under the dome and for ever: forbidden like
-- them (the commander's own stays). The ready-made ones with it are refused as units; the upgrade itself is taken out of the units'
-- blueprints for this game, here and in the interface (rsurv.lua calls this too).
local BannedPresets = { 'uel0301_rf_eco', 'ual0301_rf_eco', 'url0301_rf_eco' }
function NoResourceUpgrade()
    local n = 0
    for _, base in { 'uel0301', 'ual0301', 'url0301', 'xsl0301' } do
        for id, bp in __blueprints do
            if type(id) == 'string' and string.sub(id, 1, 7) == base and type(bp) == 'table' and type(bp.Enhancements) == 'table' and bp.Enhancements.ResourceAllocation then
                bp.Enhancements.ResourceAllocation = nil
                n = n + 1
            end
        end
    end
    return n
end
local BannedRanked = { 'ueb2305', 'uab2305', 'urb2305', 'xsb2305' }   -- strategic missile launchers (Ranked)

local function Restrict(S)
    local cat = nil
    local function Add(c) if c then if cat then cat = cat + c else cat = c end end end
    Add(categories.RADAR); Add(categories.SONAR); Add(categories.OMNI); Add(categories.NAVAL)
    -- [survban] (2026-12-24, TODO 39) a blueprint's own category is its id in small letters: asked for in capitals none was
    -- found, and nothing of the two lists was ever refused (a player built the Novax centre, whose satellite the sonar's
    -- category does refuse)
    local function One(id)
        local c = categories[id]
        if c then Add(c) else Note("no such building to refuse: " .. id) end
    end
    for _, id in Banned do One(id) end
    for _, id in BannedPresets do if __blueprints[id] then One(id) end end
    Note(string.format("the resource upgrade is taken from %d support commanders", NoResourceUpgrade()))
    if S.rsMode == 'ranked' then for _, id in BannedRanked do One(id) end end
    if not cat then return end
    for _, b in S.players do
        local ok, why = pcall(function() AddBuildRestriction(b:GetArmyIndex(), cat) end)
        if not ok then Note("could not restrict what " .. tostring(b.Name) .. " may build: " .. tostring(why)) end
    end
end

-- ---- the four extractors -----------------------------------------------------------------------------------------------------

local Extractor = { 'ueb1103', 'uab1103', 'urb1103', 'xsb1103' }

local function StartExtractors(S)
    local brain = S.players[1]
    local f = 1
    pcall(function() f = brain:GetFactionIndex() end)
    local id = Extractor[f] or Extractor[1]
    local made = 0
    for i = 1, math.min(4, table.getn(S.points)) do
        local p = S.points[i]
        local px, pz = math.floor(p.x) + 0.5, math.floor(p.z) + 0.5   -- [rsbal1] (the cell's centre: a float marker would put the extractor off the grid)
        local ok, u = pcall(CreateUnitHPR, id, brain.Name, px, GetTerrainHeight(px, pz), pz, 0, 0, 0)
        if ok and u then made = made + 1 else Note("could not make an extractor at " .. tostring(p.name) .. ": " .. tostring(u)) end
    end
    S.faction = f
    return made
end

-- ---- where the wave comes from (rsbal1, 2026-12-20) --------------------------------------------------------------------------------------
-- The wave appears a short way beyond the dome's CURRENT edge (so it moves out as the dome grows), in the directions of the map's own
-- spawn places (RS_SPAWN_1..8 as seen from the dome's middle). The gap depends on how fast the fastest unit of the squad is (about
-- Tuning.GapSec seconds of walking, 50 to 110 units); aircraft come from further out (they are quick). A ground squad's place is snapped
-- to open ground a walking unit can reach the players from: along the same angle (nearer, further), then a few degrees to either side;
-- the map's own place is the last resort. The place is clamped to the playable area.

Tuning.GapSec = Balance.Spawn.GapSec   -- seconds a ground squad's fastest unit needs for the gap (the numbers are in the Balance table)
Tuning.GapMin = Balance.Spawn.GapMin
Tuning.GapMax = Balance.Spawn.GapMax
Tuning.AirSec = Balance.Spawn.AirSec
Tuning.AirMin = Balance.Spawn.AirMin
Tuning.AirMax = Balance.Spawn.AirMax

function SpecSpeed(spec)
    local lo
    local function One(id)
        local bp = __blueprints[id]
        local v = bp and bp.Physics and bp.Physics.MaxSpeed
        if bp and bp.Air and bp.Air.MaxAirspeed and bp.Air.MaxAirspeed > 0 then v = bp.Air.MaxAirspeed end   -- (aircraft: their own number)
        if v and v > 0 and (not lo or v > lo) then lo = v end
    end
    if spec.ex then One(spec.ex) end
    for _, m in spec.members do One(m.id) end
    return lo or 3
end

function InRect(S, x, z)
    local r = S.rect
    return x > r[1] + 8 and x < r[3] - 8 and z > r[2] + 8 and z < r[4] - 8
end

function PlaceFor(S, g, air, gap)
    local cx, cz, R = Rs.Dome.x, Rs.Dome.z, Rs.Dome.radius
    local vx, vz = g.x - cx, g.z - cz
    local len = math.sqrt(vx * vx + vz * vz)
    if len < 1 then vx, vz, len = 0, -1, 1 end
    local ux, uz = vx / len, vz / len
    local function At(a, r)
        local c, sn = math.cos(a), math.sin(a)
        return cx + (ux * c - uz * sn) * r, cz + (ux * sn + uz * c) * r
    end
    if air then
        local r = R + gap
        while r >= R + 30 do
            local x, z = At(0, r)
            if InRect(S, x, z) then return x, z, r - R, 0 end
            r = r - 10
        end
        return g.x, g.z, len - R, 0
    end
    local want = R + gap
    local probes = 0
    for _, a in { 0, 0.1, -0.1, 0.2, -0.2, 0.35, -0.35 } do
        for _, o in { 0, 5, -5, 10, -10, 15, -15, 22, -22, 30, -30, 40, 55, 70 } do
            local r = want + o
            if r >= R + 25 and probes < 14 then
                local x, z = At(a, r)
                if InRect(S, x, z) and S.goodGround(x, z) then
                    probes = probes + 1
                    if S.canReach(x, z) ~= false then return x, z, r - R, a end
                end
            end
        end
    end
    return g.x, g.z, len - R, 0, true
end

-- S.rsGate(g, spec): the place of squad `spec` (g: the map's own place the squad was given); one place per direction, kind and gap each wave
function GateFor(S, g, spec)
    if spec.kind == 'navy' or g.layer == 'water' and spec.kind ~= 'air' then return g end
    local air = spec.kind == 'air'
    local v = SpecSpeed(spec)
    local gap
    if air then gap = math.max(Tuning.AirMin, math.min(Tuning.AirMax, math.floor(v * Tuning.AirSec / 10 + 0.5) * 10))
    else gap = math.max(Tuning.GapMin, math.min(Tuning.GapMax, math.floor(v * Tuning.GapSec / 10 + 0.5) * 10)) end
    local key = tostring(g.marker) .. (air and 'a' or 'l') .. gap
    S.rsGates = S.rsGates or {}
    local d = S.rsGates[key]
    if d then return d end
    local x, z, off, ang, fell = PlaceFor(S, g, air, gap)
    local cx, cz = Rs.Dome.x, Rs.Dome.z
    local ix, iz = cx - x, cz - z
    local l = math.sqrt(ix * ix + iz * iz)
    if l < 1 then ix, iz, l = 0, 1, 1 end
    d = { x = x, z = z, ix = ix / l, iz = iz / l, dir = g.dir, away = g.away, used = 0, layer = g.layer, marker = g.marker, src = g.src, out = true }
    S.rsGates[key] = d
    Note(string.format("spawn place %s (%s, %s): %.0f beyond the dome edge (asked %d, speed %.1f), angle shift %.2f%s, at (%.0f, %.0f)", tostring(g.marker), tostring(g.dir), air and "air" or "land", off or 0, gap, v, ang or 0, fell and ", the map's own place (no open ground found near)" or "", x, z))
    return d
end

-- the wave army sees the whole map (it always knows where the player's units and buildings are); only the wave armies: the player sees nothing more
function WaveVision(S)
    S.rsVision = {}
    local r = S.rect
    local w, h = r[3] - r[1], r[4] - r[2]
    local rad = math.ceil(math.sqrt(w * w + h * h) / 2) + 20
    for _, a in S.armies do
        local ok, why = pcall(function()
            local e = Entity({ Owner = nil })
            e:SetPosition({ S.center[1], GetTerrainHeight(S.center[1], S.center[2]), S.center[2] }, true)
            e:InitIntel(a:GetArmyIndex(), 'Vision', rad)
            e:EnableIntel('Vision')
            table.insert(S.rsVision, e)
        end)
        if not ok then Note("could not give the wave army its view of the map: " .. tostring(why)) end
    end
    Note(string.format("the wave army (%d armies) sees the whole map (vision radius %d)", table.getn(S.armies), rad))
end

-- ---- publishing --------------------------------------------------------------------------------------------------------------

-- The wave comes from several places round the ring: squads are split (a squad's units by halves) until there are `want` of them
-- (3 in round 1, one more every second round, 8 at most).
local function SplitSquads(plan, want)
    local function Size(sp)
        local n = sp.ex and 1 or 0
        for _, m in sp.members do n = n + m.count end
        return n
    end
    local guard = 0
    while table.getn(plan.squads) < want and guard < 40 do
        guard = guard + 1
        local best, bn = nil, 1
        for i, sp in plan.squads do
            local n = Size(sp)
            if not sp.ex and n > bn then best, bn = i, n end
        end
        if not best then break end
        local sp = plan.squads[best]
        local a, b = {}, {}
        for _, m in sp.members do
            local first = math.ceil(m.count / 2)
            local second = m.count - first
            table.insert(a, { id = m.id, count = first, role = m.role, tier = m.tier, air = m.air })
            if second > 0 then table.insert(b, { id = m.id, count = second, role = m.role, tier = m.tier, air = m.air }) end
        end
        if not b[1] then break end
        sp.members = a
        table.insert(plan.squads, { kind = sp.kind, faction = sp.faction, tier = sp.tier, members = b })
    end
end

local function CardOf(S, plan, w, addPoints)
    local c = { w = w, land = 0, air = 0, navy = 0, units = 0, tier = 1, boss = plan.bosses or 0, mod = S.rsModKey or '', add = addPoints or 0, has = {} }
    local function Count(spec)
        local n = spec.ex and 1 or 0
        for _, m in spec.members do
            n = n + m.count
            c.has[m.role or 'core'] = true
            if m.tier and m.tier > c.tier then c.tier = m.tier end
        end
        if spec.ex then c.has.ex = true end
        c.units = c.units + n
        c[spec.kind] = (c[spec.kind] or 0) + n
        if spec.tier and spec.tier > c.tier then c.tier = spec.tier end
    end
    for _, sp in plan.squads do Count(sp) end
    for _, sp in plan.bossSquads or {} do Count(sp) end
    c.grow = S.nextRadius and true or false
    c.timer = S.rsTimerOf and S.rsTimerOf(w) or 0   -- [surv-timer] (seconds the wave has once it is down)
    return c
end

local function Publish(S)
    Sync.ReforgedRS = Sync.ReforgedRS or {}
    local left = 0
    if S.phaseEnd then left = math.max(0, math.ceil((S.phaseEnd - GetGameTick()) / 10)) end
    local alive = S.waveUnits + table.getn(S.pending)
    -- (a second Publish in the same tick keeps the first one's events: the sync is overwritten, not added to)
    local tick = GetGameTick()
    local events = S.rsEvents
    if S.pubTick == tick and S.rsOut then
        for _, e in events do table.insert(S.rsOut, e) end
        events = S.rsOut
    end
    S.rsOut = events
    S.pubTick = tick
    Sync.ReforgedRS.round = {
        r = S.rsRound, ph = S.phase, t = left, alive = alive, spawned = S.roundUnits or 0, survived = S.rsCleared, score = math.floor(S.rsScore),
        rad = Rs.Dome.radius, nxt = S.nextRadius or 0, grow = S.nextRadius and true or false, mod = S.rsModKey or '', boss = S.rsBossNow and true or false,
        card = S.card, straggle = S.straggling and true or false, e = events, mode = S.rsMode, seed = S.rsSeed,
        mx = CountInside(S, Rs.Dome.radius), mt = table.getn(S.points), night = S.night and true or false,
        at = S.phaseEnd and math.floor(S.phaseEnd / 10) or nil,   -- [rsdark1] (the game clock's second the phase ends: the first wave's arrival)
        auto = ScenarioInfo.Options.ReforgedRSurvivalAuto == 'on' and true or false,   -- [rsdark1] (the mode came on by itself: the map is made for it)
        sec = math.floor((GetGameTick() - (S.startTick or GetGameTick())) / 10),   -- (the run's seconds so far: the interface's line when a game ends some other way)
        tl = S.phase == 'wave' and S.waveTimer or nil,   -- [surv-timer] (seconds of the whole wave timer, in the wave phase)
        tb = S.rsTable, st = S.rsSites and S.rsSites() or nil, ps = S.rsPause,   -- (table 2: the enemy's sites, the pause before the next wave)
    }
    S.rsEvents = {}
    if S.rsResult then Sync.ReforgedRS.result = S.rsResult end
end

local function Event(S, e)
    table.insert(S.rsEvents, e)
end

-- ---- the player's units outside --------------------------------------------------------------------------------------------

-- Recall (the interface's button, a callback of this package): every unit of the player's that moves, outside the dome, goes home
function Recall()
    local S = State
    if not S or S.phase ~= 'closing' then return 0 end
    local n = 0
    local x, z = Rs.Dome.x, Rs.Dome.z
    for _, b in S.players do
        for _, u in b:GetListOfUnits(categories.MOBILE, false) or {} do
            if u and not u:BeenDestroyed() and not u.Dead then
                local p = u:GetPosition()
                local dx, dz = p[1] - x, p[3] - z
                if math.sqrt(dx * dx + dz * dz) > Rs.Dome.radius - 4 then
                    IssueClearCommands({ u })
                    local d = math.sqrt(dx * dx + dz * dz)
                    local tx, tz = x + dx / d * 12, z + dz / d * 12   -- (a place just inside the middle of the dome, on the way)
                    IssueMove({ u }, { tx, GetTerrainHeight(tx, tz), tz })
                    n = n + 1
                end
            end
        end
    end
    S.recalled = (S.recalled or 0) + n
    Note(string.format("recall at tick %d: %d units sent home", GetGameTick(), n))
    return n
end

-- ---- stragglers --------------------------------------------------------------------------------------------------------------

-- (a unit of the wave that has no weapon, a scout: the player may not be able to hit it, so it must not hold the round)
-- [rsstand] (TODO 153: and one that can only hit aircraft, a fighter or a flak: five fighters circling at the dome's edge held a round for minutes)
local function IsUnarmed(u)
    local v = u.rsUnarmed
    if v == nil then
        local c = Units.Caps(u:GetUnitId())
        if c.aa and not c.torpedo and next(c.ground) == nil then u.rsUnarmed = true; return true end
    end
    if v == nil then
        v = true
        local bp = u:GetBlueprint()
        if bp and bp.Weapon then
            for _, w in bp.Weapon do
                if w.WeaponCategory ~= 'Death' and w.Label ~= 'DeathWeapon' then v = false; break end
            end
        end
        u.rsUnarmed = v
    end
    return v
end

-- the wave's units of this round still alive: armed, unarmed
local function CountWave(S, w)   -- (w nil: of every wave)
    local armed, unarmed = 0, 0
    for _, u in S.units do
        if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave and u.ReforgedWave == (w or u.ReforgedWave) then
            if IsUnarmed(u) then unarmed = unarmed + 1 else armed = armed + 1 end
        end
    end
    return armed, unarmed
end

-- [rsstand] (TODO 153, 2026-12-27) The last enemies of a round (at most Tuning.Stand.last of them, or that share of the wave) that stand still and shoot
-- at nothing: after Stand.again seconds one gets an order of its own (attack-move to the nearest thing of the player's), after Stand.gone seconds it is
-- taken away and its mass goes into the next wave, so the round ends and the player gains nothing by leaving it there. Before, two units stuck side by
-- side took each other for their squad (survival_squads.lua Stuck), and the round went on to its timer's end.
-- (TODO 270, 2026-12-29) One that has a target in range but hurts nothing of the player's (every shot ends in a hill, or it runs after something
-- it never hits) counts as standing still too, wherever it walks meanwhile: after Stand.harmless.again seconds without harm it is sent closer, after
-- Stand.harmless.gone it goes into the next wave. What does harm (u.rsHarm, set by the hooks reforged-hook/rsurv; a shield hit is harm) stays.
local function ShootsAt(u, p)
    for i = 1, u:GetWeaponCount() do
        local wep = u:GetWeapon(i)
        if wep and wep:WeaponHasTarget() then
            local t = wep:GetCurrentTargetPos()
            local bp = wep:GetBlueprint()
            local r = (bp.MaxRadius or 0) + 6
            if t and bp.WeaponCategory ~= 'Death' and (t[1] - p[1]) * (t[1] - p[1]) + (t[3] - p[3]) * (t[3] - p[3]) <= r * r then return true end
        end
    end
    return false
end

local function StandStill(S, w, armed, made)
    local T = Tuning.Stand
    if armed > math.max(T.last, (made or 0) * T.share) then return end
    local now = GetGameTick()
    for _, u in S.units do
        if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave and u.ReforgedWave == (w or u.ReforgedWave) and not IsUnarmed(u) then
            local p = u:GetPosition()
            local moved = not u.rsSx or (p[1] - u.rsSx) * (p[1] - u.rsSx) + (p[3] - u.rsSz) * (p[3] - u.rsSz) > 64
            -- (one on a ledge with no way in walks up and down it: that is no moving either)
            local cut = false
            if moved and not EntityCategoryContains(categories.AIR + categories.NAVAL, u) then
                local ok, can = pcall(function() return u:CanPathTo({ Rs.Dome.x, GetTerrainHeight(Rs.Dome.x, Rs.Dome.z), Rs.Dome.z }) end)
                cut = u.rsSx and ok and can == false
            end
            local aims = ShootsAt(u, p)
            local H = (aims or u.rsAsked == 'closer') and T.harmless or T
            if not u.rsSx or (moved and not cut and not aims and u.rsAsked ~= 'closer') or u:IsStunned() then
                u.rsSx, u.rsSz, u.rsStill, u.rsAsked = p[1], p[3], now, nil
            elseif u.rsHarm and u.rsHarm > u.rsStill then
                u.rsSx, u.rsSz, u.rsStill, u.rsAsked = p[1], p[3], u.rsHarm, nil
            elseif now - u.rsStill >= H.gone * 10 then
                S.refund = S.refund + Units.Cost(u:GetUnitId())
                S.rsStood = (S.rsStood or 0) + 1
                Note(string.format("round %d: a unit that %s for %d seconds was taken into the next wave (%s at (%d, %d), tick %d)",
                    u.ReforgedWave, aims and "had a target but did no harm" or "stood still with nothing to shoot at", H.gone, tostring(u:GetUnitId()), p[1], p[3], now))
                u:Destroy()
            elseif not u.rsAsked and now - u.rsStill >= H.again * 10 then
                u.rsAsked = aims and 'closer' or true
                local best, bd
                for _, t in S.targets or {} do
                    if t.pos and (t.point or (t.u and not t.u.Dead and not t.u:BeenDestroyed())) then
                        local d = (t.pos[1] - p[1]) * (t.pos[1] - p[1]) + (t.pos[3] - p[3]) * (t.pos[3] - p[3])
                        if not bd or d < bd then best, bd = t.pos, d end
                    end
                end
                best = best or { Rs.Dome.x, GetTerrainHeight(Rs.Dome.x, Rs.Dome.z), Rs.Dome.z }
                IssueClearCommands({ u })
                if aims then IssueMove({ u }, best) else IssueAggressiveMove({ u }, best) end   -- (TODO 270: an attack-move stops at once with a target in range)
            end
        end
    end
end

local function Straggle(S)
    S.straggling = true
    local cx, cz = Rs.Dome.x, Rs.Dome.z
    S.lit = S.lit or {}
    local n = 0
    for _, u in S.units do
        if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave == S.rsRound then
            local p = u:GetPosition()
            local e = Entity({ Owner = nil })
            e:SetPosition(p, true)
            for _, b in S.players do
                e:InitIntel(b:GetArmyIndex(), 'Vision', 14)
                e:EnableIntel('Vision')
            end
            table.insert(S.lit, { e = e, u = u })
            n = n + 1
        end
    end
    -- (every squad charges the middle)
    for _, sq in S.squads do
        sq.fixed = { pos = { cx, GetTerrainHeight(cx, cz), cz }, layer = 'Land', key = 'rscharge', point = true }
        sq.target = sq.fixed
        sq.reorder = true
    end
    Event(S, { k = 'straggle', n = n })
    Note(string.format("round %d: %d stragglers lit, the squads charge the dome (tick %d, %d seconds before the timer's end)", S.rsRound, n, GetGameTick(), S.waveTimer and math.max(0, math.floor(S.waveTimer - (GetGameTick() - S.waveTick) / 10)) or 0))
end

local function FollowLit(S)
    if not S.lit then return end
    local keep = {}
    for _, l in S.lit do
        if l.u and not l.u.Dead and not l.u:BeenDestroyed() then
            l.e:SetPosition(l.u:GetPosition(), true)
            table.insert(keep, l)
        else
            if l.e and not l.e:BeenDestroyed() then l.e:Destroy() end
        end
    end
    S.lit = keep
end

local function ClearLit(S)
    for _, l in S.lit or {} do
        if l.e and not l.e:BeenDestroyed() then l.e:Destroy() end
    end
    S.lit = {}
end

-- [surv-timer] the timer ran out and the dome has closed: every enemy unit still alive, wherever it stands, is destroyed (Kill: it
-- dies as a unit does; Destroy of a shooting unit logged script errors in an earlier stage). The units of the wave armies are taken
-- by their army, not only by the mode's own list. In batches a beat apart, so that a boss round's two hundred units do not all
-- die in one tick. Returns how many.
function PurgeEnemies(S)
    local doomed, seen = {}, {}
    local function Add(u)
        if u and not seen[u] and not u.Dead and not u:BeenDestroyed() then seen[u] = true; table.insert(doomed, u) end
    end
    for _, u in S.units do Add(u) end
    for _, a in S.armies do
        local ok, list = pcall(function() return a:GetListOfUnits(categories.ALLUNITS, false) end)
        if ok and list then for _, u in list do Add(u) end end
    end
    S.pending = {}   -- (nothing is left to come either)
    local n = 0
    for i, u in doomed do
        if not u.Dead and not u:BeenDestroyed() then
            local ok = pcall(function() u:Kill() end)
            if ok then n = n + 1 end
        end
        if math.mod(i, 40) == 0 then WaitTicks(1) end
    end
    return n
end

-- ---- modifiers ---------------------------------------------------------------------------------------------------------------

local function OnUnit(S, unit, id, wave, role)
    if S.rsOnUnit then return S.rsOnUnit(unit, wave) end   -- (table 2)
    local m = S.rsModKey
    if m == 'armoured' then
        local hp = unit:GetBlueprint().Defense and unit:GetBlueprint().Defense.MaxHealth
        if hp and hp > 0 then unit:SetMaxHealth(hp * 1.5); unit:SetHealth(unit, hp * 1.5) end
    elseif m == 'fast' then
        pcall(function() unit:SetSpeedMult(1.35) end)
    end
end

-- ---- the round loop ----------------------------------------------------------------------------------------------------------

local function Wait(S, ticks)
    local to = GetGameTick() + ticks
    while GetGameTick() < to and not S.ended and not IsGameOver() do
        WaitTicks(5)
        Publish(S)
    end
end

local function Phase(S, name, seconds)
    S.phase = name
    S.phaseEnd = seconds and (GetGameTick() + seconds * 10) or nil
    Publish(S)
end

function Main(S, Api)
    WaitTicks(6)
    State = S
    State0 = S
    S.rsMode = (ScenarioInfo.Options.ReforgedRSurvivalMode == 'easy' or ScenarioInfo.Options.ReforgedRSurvivalMode == 'hard') and ScenarioInfo.Options.ReforgedRSurvivalMode or 'ranked'
    S.adaptive = S.rsMode ~= 'ranked'
    S.rsTable = TableOf(ScenarioInfo.Options, S.rsMode)
    -- (a test's: the times in seconds, 'first,build,boss,closing')
    local tt = ScenarioInfo.Options.ReforgedRSurvivalTimes
    if type(tt) == 'string' then
        local i, j, a1, a2, a3, a4 = string.find(tt, '^(%d+),(%d+),(%d+),(%d+)$')
        if i then Tuning.FirstBuild, Tuning.Build, Tuning.BossBuild, Tuning.Closing = tonumber(a1), tonumber(a2), tonumber(a3), tonumber(a4); S.rsTimesGiven = true end
    end
    -- (a test's: seconds after the wave when the stragglers are lit, and the wave's timer in seconds for every round, 'straggle,timer')
    local st = ScenarioInfo.Options.ReforgedRSurvivalStraggle
    if type(st) == 'string' then
        local i, j, a1, a2 = string.find(st, '^(%d+),(%d+)$')
        if i then Tuning.Straggle, S.rsTimerGiven = tonumber(a1), tonumber(a2) end
    end
    S.rsEvents, S.phase, S.rsRound, S.rsCleared, S.rsScore, S.roundUnits = {}, 'build', 0, 0, 0, 0
    -- the seed
    S.rsSeed = ''
    local seed = tonumber(ScenarioInfo.Options.ReforgedRSurvivalSeed)
    if seed and seed > 0 then
        S.rsSeed = tostring(math.floor(seed))
        S.seedBase = math.floor(seed)
        seedState = math.mod(math.floor(seed) * 48271 + 12345, 2147483647)
        if seedState <= 0 then seedState = 12345 end
    end
    -- the wave table on the survival machinery (the unlocks are the rounds the Balance table's minutes fall in)
    local cfg = ModeCfg(S)
    local function RoundAt(minute)
        for k = 1, 80 do
            if MinuteOf(S, k) / cfg.time >= minute then return k end
        end
        return 80
    end
    S.unl = { t1 = 1, t2 = RoundAt(6.5), t3 = RoundAt(8), ex = RoundAt(13), dropT1 = RoundAt(12), dropT2 = RoundAt(20), artyFrom = RoundAt(5) }
    S.airFrom = Balance.Air.from
    S.adaptMin = cfg.adaptMin
    S.rsTierWeights = function(w) return TierWeightsOf(S, w) end
    S.rsAirShare = function(w)
        local a = Balance.Air
        if S.rsModKey == 'air' then return Balance.AirRaid end   -- [surv47]
        if w < a.from then return 0 end
        return math.min(a.max, a.first + a.step * (w - a.from))
    end
    S.rsExShare = function(w) return Interp(Balance.Ex, MinuteOf(S, w) / cfg.time, 2) end
    S.rsSquadScale = function(mass, ref) return mass / (Balance.Squads * ref) end
    S.rsEconW = {}
    S.rsBossEscort = Balance.BossEscort
    S.rsBossBase = Balance.BossBase
    S.diff = { budget = S.diff.budget, tiers = S.diff.tiers, nests = S.diff.nests, boss = cfg.bossHp or S.diff.boss }   -- [rsbal1] (a boss's health factor, per mode)
    Note(string.format("balance (%s): minutes of the rounds %s; unlocks tier 2 round %d, tier 3 round %d, experimentals round %d, first boss round %d",
        S.rsMode, string.format("1:%.1f 2:%.1f 3:%.1f 5:%.1f 8:%.1f 10:%.1f", MinuteOf(S, 1), MinuteOf(S, 2), MinuteOf(S, 3), MinuteOf(S, 5), MinuteOf(S, 8), MinuteOf(S, 10)), S.unl.t2, S.unl.t3, S.unl.ex, cfg.boss))
    S.rsBudget = function(w) return BudgetOf(S, w) end
    S.rsTimerOf = function(w) return TimerOf(S, w) end   -- [surv-timer]
    S.rsBoss = Bosses
    S.rsBossKind = BossKind
    S.rsExtra = function(w) return Extra(S, w) end
    -- the map
    local cx, cz = S.playerCentre[1], S.playerCentre[2]
    S.points = MassPoints(cx, cz)
    local nearest
    for _, g in S.gates do
        local d = math.sqrt((g.x - cx) * (g.x - cx) + (g.z - cz) * (g.z - cz))
        if not nearest or d < nearest then nearest = d end
    end
    if nearest then S.maxRadius = nearest - Tuning.Margin end
    local R0 = StartRadius(S)
    if S.maxRadius and R0 > S.maxRadius then R0 = math.max(15, S.maxRadius) end
    local armies = {}
    for _, b in S.players do table.insert(armies, b:GetArmyIndex()) end
    local made = StartExtractors(S)
    Rs.Create(cx, cz, R0, armies, S.faction or 1)
    S.rsGate = function(g, spec) return GateFor(S, g, spec) end   -- [rsbal1]
    WaveVision(S)
    Restrict(S)
    ForkThread(function()
        while not S.ended and not IsGameOver() do
            WaitTicks(1)
            Rs.Tick()
        end
    end)
    ForkThread(function()
        while not S.ended and not IsGameOver() do
            WaitTicks(5)
            FollowLit(S)
        end
    end)
    -- (the player leaves: the order that ends the game lets the scripts' threads run one more beat, so this one looks every beat)
    ForkThread(function()
        while not S.ended do
            WaitTicks(1)
            if IsGameOver() and not S.ended then
                Quit(S)
                return
            end
        end
    end)
    Note(string.format("on: mode %s%s, table %d, %d mass points in the map (%d inside the first dome), first dome radius %.1f at (%.1f, %.1f), %d extractors made, spawn places %d (%s), nearest %.0f away, the dome grows no wider than %s",
        S.rsMode, S.rsSeed ~= '' and (", seed " .. S.rsSeed) or "", S.rsTable, table.getn(S.points), CountInside(S, R0), R0, cx, cz, made, table.getn(S.gates), S.markerGates and "from the map" or "computed", nearest or 0, S.maxRadius and string.format("%.0f", S.maxRadius) or "(no limit)"))
    local Survival = import('/moho64ui/reforged/survival_sim.lua')
    Survival.Tuning.OnUnit = function(unit, id, wave, role) OnUnit(S, unit, id, wave, role) end
    Publish(S)
    local startAt = tonumber(ScenarioInfo.Options.ReforgedRSurvivalStartRound)   -- (a test's: begin at this round)
    if S.rsTable == 2 then
        S.rsCfg, S.rsFirst = cfg, Tuning.FirstBuild
        import('/moho64ui/reforged/rsurv_waves.lua').Play(S, Api, { Publish = Publish, Phase = Phase, Note = Note, NextRadius = NextRadius, CountInside = CountInside,
            CardOf = CardOf, CountWave = CountWave, StandStill = StandStill, IsUnarmed = IsUnarmed }, startAt and startAt > 1 and math.floor(startAt) or nil)
        if IsGameOver() and not S.ended then Quit(S) end
        Publish(S)
        return
    end

    local w = 0
    while not S.ended and not IsGameOver() do
        w = w + 1
        S.rsRound = w
        if w == 1 and startAt and startAt > 1 then w = math.floor(startAt); S.rsRound = w end
        S.nextRadius = NextRadius(S, Rs.Dome.radius)
        local add = S.nextRadius and (CountInside(S, S.nextRadius) - CountInside(S, Rs.Dome.radius)) or 0
        S.rsModKey = ModOf(S, w)
        S.rsBudgetMul = S.rsModKey == 'double' and 1.8 or 1
        S.night = S.rsModKey == 'night'
        S.rsBossNow = Bosses(w) > 0
        -- the plan (what the card shows is what comes)
        local was = Random
        if seedState then SetRandom(SeededRandom) end
        S.rsEconW[w] = EconFactor(S, w)
        local ok, plan = pcall(Api.PlanWave, S, w)
        if seedState then SetRandom(was) end
        if not ok then
            Note("round " .. w .. ": the plan failed: " .. tostring(plan))
            plan = { squads = {}, bossSquads = {}, nest = {}, budget = 0, boss = false, bosses = 0, w = w }
        end
        SplitSquads(plan, math.min(8, 3 + math.floor(w / 2) + ModeCfg(S).places))
        S.card = CardOf(S, plan, w, add)
        -- BUILD
        Rs.Up()
        Rs.SetNext(0)
        local build = BuildOf(S, w)
        Event(S, { k = 'round', r = w, boss = S.rsBossNow, mod = S.rsModKey })
        Phase(S, 'build', build)
        Note(string.format("round %d: minute %.1f, build %ds; budget %d (economy factor %.2f, income %.1f/s); wave of %d units (land %d, air %d), tier %d%s%s; dome %.1f -> %s (+%d mass points)",
            w, MinuteOf(S, w), build, plan.budget or 0, S.rsEconW[w] or 1, S.rsIncome or 0, S.card.units, S.card.land, S.card.air, S.card.tier, S.rsBossNow and (", " .. Bosses(w) .. " boss") or "", S.rsModKey ~= '' and (", modifier " .. S.rsModKey) or "",
            Rs.Dome.radius, S.nextRadius and string.format("%.1f", S.nextRadius) or "no growth", add))
        Wait(S, build * 10)
        if S.ended or IsGameOver() then break end
        -- WAVE
        Rs.Down()
        Rs.SetNext(S.nextRadius or 0)
        S.straggling = false
        local rec = { w = w, tick = GetGameTick(), lost0 = Api.PlayerStat(S, 'Units_MassValue_Lost'), budget = 0, units = 0 }
        S.events = {}
        if seedState then SetRandom(SeededRandom) end
        S.rsGates = {}
        local ok2, units, budget = pcall(Api.SpawnWave, S, w, plan)
        if seedState then SetRandom(was) end
        if not ok2 then Note("round " .. w .. ": the wave could not be made: " .. tostring(units)); units = 0; budget = 0 end
        local dirs = {}
        for _, e in S.events do if e.k == 'wave' then dirs = e.dirs or {} end end
        S.events = {}
        rec.units, rec.budget = units or 0, budget or 0
        if rec.units > 0 then table.insert(S.recs, rec) end
        S.roundUnits = rec.units
        local spawnTick = GetGameTick()
        -- [surv-timer] the wave's timer: the dome closes on it this many seconds after it came, whatever is still alive
        local timer = TimerOf(S, w)
        S.waveTick, S.waveTimer = spawnTick, timer
        local lightAt = Tuning.Straggle or (timer - math.min(Balance.Timer.lead, timer / 2))   -- (seconds after the wave: the last enemies are lit and charge)
        Event(S, { k = 'arrows', dirs = dirs, t = Tuning.Arrow, boss = S.rsBossNow, units = rec.units })
        Phase(S, 'wave', timer)
        Note(string.format("round %d: the wave is down at tick %d: %d units from %s; the dome closes on it in %d seconds", w, spawnTick, rec.units, table.concat(dirs, ","), timer))
        local stragglers, timedOut = false, false
        local unarmedAt, beat = nil, 0
        while not S.ended and not IsGameOver() do
            WaitTicks(5)
            beat = beat + 1
            Publish(S)
            local since = (GetGameTick() - spawnTick) / 10
            if GetGameTick() - spawnTick >= 20 and S.waveUnits == 0 and not S.pending[1] then break end
            -- (every armed enemy is dead: the wave's unarmed units get Tuning.Unarmed seconds, then they are removed and the round ends)
            if not S.pending[1] and GetGameTick() - spawnTick >= 20 and math.mod(beat, 2) == 0 then
                local armed, unarmed = CountWave(S, w)
                if armed > 0 and math.mod(beat, 10) == 0 then StandStill(S, w, armed, rec.units) end   -- [rsstand] (every 5 seconds)
                if armed == 0 and unarmed > 0 then
                    unarmedAt = unarmedAt or GetGameTick()
                    if (GetGameTick() - unarmedAt) / 10 >= Tuning.Unarmed then
                        local n = 0
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave == w and IsUnarmed(u) then u:Kill(); n = n + 1 end
                        end
                        Note(string.format("round %d: %d units that cannot hurt the base (scouts, fighters, flak) left %d seconds after the last armed enemy fell and were removed", w, n, Tuning.Unarmed))
                        break
                    end
                else
                    unarmedAt = nil
                end
            end
            if not stragglers and since >= lightAt then stragglers = true; Straggle(S) end
            -- [surv-timer] the timer is out: the closing step begins (what is still alive goes when the dome has closed)
            if since >= timer then timedOut = true; break end
        end
        if S.ended or IsGameOver() then break end
        local leftAlive = 0
        if timedOut then
            local armed, unarmed = CountWave(S, w)
            leftAlive = armed + unarmed
            -- (a round the timer ended is not a slow clearing: Practice's adaptive difficulty does not read it)
            for i = table.getn(S.recs), 1, -1 do if S.recs[i].w == w then table.remove(S.recs, i) end end
            Event(S, { k = 'timeout', r = w, n = leftAlive })
        else
            ClearLit(S)
        end
        S.straggling = false
        S.rsCleared = w
        -- (the score is the mass of the wave destroyed: after a timer's end the share of its units that fell before it)
        local share = 1
        if timedOut and (rec.units or 0) > 0 then share = math.max(0, math.min(1, (rec.units - leftAlive) / rec.units)) end
        S.rsScore = S.rsScore + (budget or 0) * share
        S.survived = w
        if timedOut then
            Note(string.format("round %d: the timer ran out at tick %d (%d seconds after the wave), %d of %d enemies still alive, score %.0f", w, GetGameTick(), math.floor((GetGameTick() - spawnTick) / 10), leftAlive, rec.units or 0, math.floor(S.rsScore)))
        else
            Note(string.format("round %d cleared at tick %d (%d seconds after the wave, of %d), score %.0f", w, GetGameTick(), math.floor((GetGameTick() - spawnTick) / 10), timer, math.floor(S.rsScore)))
        end
        -- CLOSING (the dome grows now: the red edge is the new one)
        if S.nextRadius then Rs.SetRadius(S.nextRadius) end
        Rs.SetNext(0)
        Rs.SetClosing(true)
        Event(S, { k = 'closing', r = w })
        Phase(S, 'closing', Tuning.Closing)
        Wait(S, Tuning.Closing * 10)
        if S.ended or IsGameOver() then break end
        Rs.SetClosing(false)
        local killed, kept = Rs.Close()
        -- [surv-timer] after a timer's end every enemy unit still alive, anywhere, is destroyed with the dome's closing
        local purged = 0
        if timedOut then
            purged = PurgeEnemies(S)
            ClearLit(S)
        end
        Note(string.format("round %d: the dome closed at radius %.1f: %d units outside destroyed, %d kept, %d enemy units destroyed", w, Rs.Dome.radius, killed or 0, kept or 0, purged))
        Event(S, { k = 'closed', r = w, killed = killed or 0, purged = purged })
    end
    if IsGameOver() and not S.ended then Quit(S) end   -- (the player left: the order ends the game, one beat more runs)
    Publish(S)
end

-- The game ended (survival_sim.lua's Finish): the result, as the interface keeps it.
function Ended(S, seconds)
    S.rsResult = {
        rounds = S.rsCleared, round = S.rsRound, seconds = seconds, score = math.floor(S.rsScore), mode = S.rsMode, seed = S.rsSeed, tb = S.rsTable,
        radius = Rs.Dome.radius, recalled = S.recalled or 0, killed = S.killed, ended = 'dead',
    }
    S.phase = 'over'
    Note(string.format("ended: %d rounds survived (died in round %d), %d seconds, score %.0f, mode %s", S.rsCleared, S.rsRound, seconds, math.floor(S.rsScore), S.rsMode))
    ForkThread(function()
        for i = 1, 40 do
            Publish(S)
            WaitTicks(5)
        end
    end)
end

-- The player leaves the game (Exit to menu, Quit: SessionEndGame, the order the game takes before it closes) while the run goes on:
-- the same result as a death's, with the rounds cleared so far, the time and the score, and ended = 'quit' (leaving ranks as dying does).
function Quit(S)
    if S.ended then return end
    S.ended = true
    S.quit = true
    local seconds = math.floor((GetGameTick() - S.startTick) / 10)
    S.rsResult = {
        rounds = S.rsCleared, round = S.rsRound, seconds = seconds, score = math.floor(S.rsScore), mode = S.rsMode, seed = S.rsSeed, tb = S.rsTable,
        radius = Rs.Dome.radius, recalled = S.recalled or 0, killed = S.killed, ended = 'quit',
    }
    S.phase = 'over'
    Note(string.format("ended: the player left the game in round %d: %d rounds cleared, %d seconds, score %.0f, mode %s", S.rsRound, S.rsCleared, seconds, math.floor(S.rsScore), S.rsMode))
    Publish(S)
end
