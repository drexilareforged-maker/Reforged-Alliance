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
--
-- The player is alone in the middle of the map under the peacetime dome with four extractors. Rounds, one after another:
--   BUILD    the dome is up (nothing out of it, nothing in it). 4:00 in round 1, 1:15 after, 2:00 before a boss round. The wave card
--            says what is coming. Then the dome goes down;
--   WAVE     the whole wave appears at once at the edge of the dark (RS_SPAWN_1..8 of the map, else eight places on a ring), arrows
--            tell from where for 5 seconds. It ends when every enemy is dead. Five minutes on, the last ones are lit and charge the
--            dome (a quarter of an hour on, they are removed: the round never stalls);
--   CLOSING  15 seconds after the last kill the dome comes back: at its NEW size (the smallest that adds at least one mass point and, where
--            the map lets it, at most four), the edge pulses red, the Recall button sends the units outside home; at 0 everything of the
--            player's still outside the new dome is destroyed (extractors built on the next ring survive). Then the next round.
-- Loss: the commander dies. Result: rounds survived, then time, then score (the mass of the waves destroyed).
-- After the last mass point no growth adds one: the dome stays at its last size (inside the spawn ring with a margin), and the wave
-- card says so; the game goes on for ever.
--
-- Determinism: only the simulation's own Random (or, with a seed, the generator below), the tick and arithmetic.

local Rs = import('/moho64ui/reforged/rsurv_sim.lua')
local Entity = import('/lua/sim/Entity.lua').Entity

Tuning = {
    FirstBuild = 240,   -- seconds of build in round 1
    Build = 75,         -- seconds of build after
    BossBuild = 120,    -- seconds of build before a boss round
    Closing = 15,       -- seconds from the last kill to the dome closing
    Straggle = 300,     -- seconds after the wave came: the last units are lit and charge
    Remove = 900,       -- seconds after the wave came: the last units are removed (the round must end)
    Unarmed = 30,       -- seconds after the last armed enemy of the wave is dead: the wave's unarmed units (scouts) are removed and do not hold the round
    Arrow = 5,          -- seconds the arrows show
    Start = 40,         -- the first dome's radius (at most; just short of the next mass point)
    Pad = 6,            -- a dome grown to a mass point is this much wider than the point's distance
    Fit = 3,            -- a mass point is inside when its distance plus this is within the radius (the extractor's own size)
    Margin = 40,        -- the dome never grows wider than the nearest spawn place's distance less this
    Budget = 480,       -- mass of round 1 at normal difficulty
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

-- boss rounds: 10 (one), 15 (two, one of them air), then every fifth (three, four, five)
local function Bosses(w)
    if w == 10 then return 1 end
    if w >= 15 and math.mod(w, 5) == 0 then return math.min(5, 2 + math.floor((w - 15) / 5)) end
    return 0
end

local function BossKind(w, i)
    if w == 10 then return 'land' end
    if w == 15 and i == 2 then return 'air' end
    if w == 15 and i == 1 then return 'land' end
    return nil
end

local Mods = { 'armoured', 'fast', 'double', 'air', 'night' }

-- the modifier of round w ('' none): from round 20, one of five, in an order fixed by the seed (the same for everyone without one)
local function ModOf(S, w)
    if w < 20 then return '' end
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

local function BudgetOf(S, w)
    local g = 1 + 0.2 * (w - 1) + 0.012 * (w - 1) * (w - 1)
    local m = S.rsBudgetMul or 1
    return Tuning.Budget * g * S.diff.budget * m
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
local BannedRanked = { 'ueb2305', 'uab2305', 'urb2305', 'xsb2305' }   -- strategic missile launchers (Ranked)

local function Restrict(S)
    local cat = nil
    local function Add(c) if c then if cat then cat = cat + c else cat = c end end end
    Add(categories.RADAR); Add(categories.SONAR); Add(categories.OMNI); Add(categories.NAVAL)
    for _, id in Banned do Add(categories[string.upper(id)]) end
    if S.rsMode == 'ranked' then for _, id in BannedRanked do Add(categories[string.upper(id)]) end end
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
        local ok, u = pcall(CreateUnitHPR, id, brain.Name, p.x, GetTerrainHeight(p.x, p.z), p.z, 0, 0, 0)
        if ok and u then made = made + 1 else Note("could not make an extractor at " .. tostring(p.name) .. ": " .. tostring(u)) end
    end
    S.faction = f
    return made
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
        sec = math.floor((GetGameTick() - (S.startTick or GetGameTick())) / 10),   -- (the run's seconds so far: the interface's line when a game ends some other way)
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
local function IsUnarmed(u)
    local v = u.rsUnarmed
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
local function CountWave(S, w)
    local armed, unarmed = 0, 0
    for _, u in S.units do
        if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave == w then
            if IsUnarmed(u) then unarmed = unarmed + 1 else armed = armed + 1 end
        end
    end
    return armed, unarmed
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
    Note(string.format("round %d: %d stragglers lit, the squads charge the dome (tick %d)", S.rsRound, n, GetGameTick()))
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

-- ---- modifiers ---------------------------------------------------------------------------------------------------------------

local function OnUnit(S, unit, id, wave, role)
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
    S.rsMode = (ScenarioInfo.Options.ReforgedRSurvivalMode == 'easy' or ScenarioInfo.Options.ReforgedRSurvivalMode == 'hard') and ScenarioInfo.Options.ReforgedRSurvivalMode or 'ranked'
    S.adaptive = S.rsMode ~= 'ranked'
    -- (a test's: the times in seconds, 'first,build,boss,closing')
    local tt = ScenarioInfo.Options.ReforgedRSurvivalTimes
    if type(tt) == 'string' then
        local i, j, a1, a2, a3, a4 = string.find(tt, '^(%d+),(%d+),(%d+),(%d+)$')
        if i then Tuning.FirstBuild, Tuning.Build, Tuning.BossBuild, Tuning.Closing = tonumber(a1), tonumber(a2), tonumber(a3), tonumber(a4) end
    end
    -- (a test's: seconds after the wave when the stragglers are lit and when the rest is removed, 'straggle,remove')
    local st = ScenarioInfo.Options.ReforgedRSurvivalStraggle
    if type(st) == 'string' then
        local i, j, a1, a2 = string.find(st, '^(%d+),(%d+)$')
        if i then Tuning.Straggle, Tuning.Remove = tonumber(a1), tonumber(a2) end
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
    -- the wave table on the survival machinery
    S.unl = { t1 = 1, t2 = 5, t3 = 11, ex = 999, dropT1 = 15, dropT2 = 999, artyFrom = 8 }
    S.airFrom = 4
    S.rsBudget = function(w) return BudgetOf(S, w) end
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
    Note(string.format("on: mode %s%s, %d mass points in the map (%d inside the first dome), first dome radius %.1f at (%.1f, %.1f), %d extractors made, spawn places %d (%s), nearest %.0f away, the dome grows no wider than %s",
        S.rsMode, S.rsSeed ~= '' and (", seed " .. S.rsSeed) or "", table.getn(S.points), CountInside(S, R0), R0, cx, cz, made, table.getn(S.gates), S.markerGates and "from the map" or "computed", nearest or 0, S.maxRadius and string.format("%.0f", S.maxRadius) or "(no limit)"))
    local Survival = import('/moho64ui/reforged/survival_sim.lua')
    Survival.Tuning.OnUnit = function(unit, id, wave, role) OnUnit(S, unit, id, wave, role) end
    Publish(S)

    local w = 0
    while not S.ended and not IsGameOver() do
        w = w + 1
        S.rsRound = w
        local startAt = tonumber(ScenarioInfo.Options.ReforgedRSurvivalStartRound)   -- (a test's: begin at this round)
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
        S.airOnly = S.rsModKey == 'air'
        local ok, plan = pcall(Api.PlanWave, S, w)
        S.airOnly = false
        if seedState then SetRandom(was) end
        if not ok then
            Note("round " .. w .. ": the plan failed: " .. tostring(plan))
            plan = { squads = {}, bossSquads = {}, nest = {}, budget = 0, boss = false, bosses = 0, w = w }
        end
        SplitSquads(plan, math.min(8, 3 + math.floor(w / 2)))
        S.card = CardOf(S, plan, w, add)
        -- BUILD
        Rs.Up()
        Rs.SetNext(0)
        local build = w == 1 and Tuning.FirstBuild or (Bosses(w) > 0 and Tuning.BossBuild or Tuning.Build)
        Event(S, { k = 'round', r = w, boss = S.rsBossNow, mod = S.rsModKey })
        Phase(S, 'build', build)
        Note(string.format("round %d: build %ds; wave of %d units (land %d, air %d), tier %d%s%s; dome %.1f -> %s (+%d mass points)",
            w, build, S.card.units, S.card.land, S.card.air, S.card.tier, S.rsBossNow and (", " .. Bosses(w) .. " boss") or "", S.rsModKey ~= '' and (", modifier " .. S.rsModKey) or "",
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
        Event(S, { k = 'arrows', dirs = dirs, t = Tuning.Arrow, boss = S.rsBossNow, units = rec.units })
        Phase(S, 'wave', nil)
        Note(string.format("round %d: the wave is down at tick %d: %d units from %s", w, spawnTick, rec.units, table.concat(dirs, ",")))
        local stragglers, removed = false, false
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
                if armed == 0 and unarmed > 0 then
                    unarmedAt = unarmedAt or GetGameTick()
                    if (GetGameTick() - unarmedAt) / 10 >= Tuning.Unarmed then
                        local n = 0
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave == w and IsUnarmed(u) then u:Kill(); n = n + 1 end
                        end
                        Note(string.format("round %d: %d unarmed units (scouts) left %d seconds after the last armed enemy fell and were removed", w, n, Tuning.Unarmed))
                        break
                    end
                else
                    unarmedAt = nil
                end
            end
            if not stragglers and since >= Tuning.Straggle then stragglers = true; Straggle(S) end
            if not removed and since >= Tuning.Remove then
                removed = true
                local n = 0
                for _, u in S.units do
                    if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave == w then u:Kill(); n = n + 1 end
                end
                Note(string.format("round %d: %d units still alive after %d seconds were removed", w, n, Tuning.Remove))
            end
        end
        if S.ended or IsGameOver() then break end
        ClearLit(S)
        S.straggling = false
        S.rsCleared = w
        S.rsScore = S.rsScore + (budget or 0)
        S.survived = w
        Note(string.format("round %d cleared at tick %d (%d seconds after the wave), score %d", w, GetGameTick(), math.floor((GetGameTick() - spawnTick) / 10), math.floor(S.rsScore)))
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
        Note(string.format("round %d: the dome closed at radius %.1f: %d units outside destroyed, %d kept", w, Rs.Dome.radius, killed or 0, kept or 0))
        Event(S, { k = 'closed', r = w, killed = killed or 0 })
    end
    if IsGameOver() and not S.ended then Quit(S) end   -- (the player left: the order ends the game, one beat more runs)
    Publish(S)
end

-- The game ended (survival_sim.lua's Finish): the result, as the interface keeps it.
function Ended(S, seconds)
    S.rsResult = {
        rounds = S.rsCleared, round = S.rsRound, seconds = seconds, score = math.floor(S.rsScore), mode = S.rsMode, seed = S.rsSeed,
        radius = Rs.Dome.radius, recalled = S.recalled or 0, killed = S.killed, ended = 'dead',
    }
    S.phase = 'over'
    Note(string.format("ended: %d rounds survived (died in round %d), %d seconds, score %d, mode %s", S.rsCleared, S.rsRound, seconds, math.floor(S.rsScore), S.rsMode))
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
        rounds = S.rsCleared, round = S.rsRound, seconds = seconds, score = math.floor(S.rsScore), mode = S.rsMode, seed = S.rsSeed,
        radius = Rs.Dome.radius, recalled = S.recalled or 0, killed = S.killed, ended = 'quit',
    }
    S.phase = 'over'
    Note(string.format("ended: the player left the game in round %d: %d rounds cleared, %d seconds, score %d, mode %s", S.rsRound, S.rsCleared, seconds, math.floor(S.rsScore), S.rsMode))
    Publish(S)
end
