-- Reforged Survival, THE SECOND WAVE TABLE (ours, 2026-12-30, ordered by the owner from a player's list): the clock that never waits, waves
-- nobody can foresee, the enemy's artillery and missiles. Simulation only; used by rsurv_mode.lua (Main) when S.rsTable is 2. Table 1, the mode as
-- it was to ui-109, is still in rsurv_mode.lua: a Ranked week begun on it is ended on it (the option ReforgedRSurvivalTable; see TableOf there).
--
--   THE CLOCK. Wave w+1 comes IntervalOf(w) seconds after wave w, whatever still lives. That is the time a wave is given (Modes.wave) and the
--            pause (PauseOf), which shrinks round by round to nothing; after that the waves follow each other and even the given time gets shorter.
--            Whoever destroys a wave (and every older enemy) early has the rest of its time under the dome; nobody gets time for not killing.
--            A boss gets `bossTime` seconds more, but it holds nothing either.
--   ENEMIES  still alive when the next wave comes stay and fight on; nothing destroys them. The dome cannot come back while one lives or while
--            a site of the enemy's stands. It grows all the same, and the player's BUILDINGS outside its new edge fall when a wave comes.
--   STRENGTH. A round has a budget of mass (Rows), the same in every game of a mode whatever is drawn: Fit makes a wave cost its budget within a few
--            per cent. What does not fit under the most units a wave may have goes into the units' health.
--   THE DRAW. Kinds of wave, factions, experimentals, directions, sites: from a number drawn once by the simulation, or the week's seed.
--            Every round has streams of its own, so nothing a player does changes what a later round brings.
-- Determinism: the simulation's Random once at the start, then the generator below (small whole numbers: the scripts count in 32-bit floats).

local Rs = import('/moho64ui/reforged/rsurv_sim.lua')
local Units = import('/moho64ui/reforged/survival_units.lua')
local Entity = import('/lua/sim/Entity.lua').Entity

Balance = {
    -- mass of a round's wave in Hard (between two rows linear); after the last row `Grow` more every round
    Rows = { { 1, 1800 }, { 2, 2800 }, { 3, 4300 }, { 4, 6000 }, { 5, 8500 }, { 6, 12500 }, { 7, 23000 }, { 8, 40000 }, { 9, 60000 }, { 10, 78000 },
        { 11, 97000 }, { 12, 117000 }, { 13, 138000 }, { 14, 160000 }, { 15, 183000 } },
    Grow = 1.10,
    -- the shares of tier 1, 2, 3
    Tiers = { { 1, 1, 0, 0 }, { 2, 0.8, 0.2, 0 }, { 3, 0.4, 0.6, 0 }, { 4, 0.15, 0.85, 0 }, { 5, 0, 0.85, 0.15 }, { 6, 0, 0.65, 0.35 }, { 8, 0, 0.25, 0.75 }, { 15, 0, 0.1, 0.9 } },
    -- the share of a wave that is experimentals (the bosses' rounds have their own: BossShare)
    Ex = { { 1, 0 }, { 7, 0 }, { 8, 0.35 }, { 12, 0.45 }, { 16, 0.55 }, { 25, 0.65 } },
    ExMass = 30000,        -- one experimental for this much of it
    ExMost = 8,
    BossLeast = 25000,     -- a boss's round is never cheaper than this for each boss: else only the cheapest experimental could come
    BossMore = 1.4,        -- a boss's round has this much of its budget
    BossShare = 0.55,       -- ... and this share of it is the boss (or the bosses)
    Air = { { 1, 0 }, { 2, 0.14 }, { 8, 0.32 }, { 15, 0.38 } },
    MixFrom = 8,           -- from this round on the waves are drawn from Kinds, always with aircraft, always more than one faction
    Units = { 60, 9, 150 },   -- the most units of a wave: 60, 9 more every round, 150 at most
    Alive = 340,           -- the most enemies alive at once: a wave that finds less room comes with fewer, stronger units
    ZeroStep = 5,          -- after the pause is gone: seconds less every round, down to `least`
    Modes = {
        hard   = { mass = 1.0, slow = 1.0,  wave = 130, least = 95,  pause = 60, shrink = 4, zero = 10, bossTime = 45, site = 10, again = 4, launch = { 300, 200 } },
        ranked = { mass = 0.9, slow = 0.97, wave = 140, least = 100, pause = 75, shrink = 4, zero = 12, bossTime = 45, site = 12, again = 5, launch = { 360, 240 } },
        easy   = { mass = 0.7, slow = 0.7,  wave = 170, least = 140, pause = 90, shrink = 5, zero = 18, bossTime = 60, site = 17, again = 7, launch = { 480, 360 } },
    },
}

-- What a wave can be from round MixFrom on: one of each in every eight rounds, in an order drawn anew. price: what the kind is worth against a
-- plain wave of the same mass (half as much health again is worth more than its mass).
local Kinds = {
    { key = '' }, { key = 'armoured', price = 0.75 }, { key = 'fast', price = 0.9 }, { key = 'double', tiers = { 0, 0.5, 0.5 }, units = 1.5, ex = 0.6 },
    { key = 'air', air = 0.6 }, { key = 'night', price = 0.95 }, { key = 'siege', roles = { arty = 2.5, lrarty = 3, shield = 2 }, air = 0.2 }, { key = 'titans', ex = 1.7 },
}

local function Interp(rows, x, col)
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

local function Cfg(S) return Balance.Modes[S.rsMode] or Balance.Modes.ranked end

-- ---- the generator ---------------------------------------------------------------------------------------------------------

-- three small generators added up: every product stays under 2^24, exact in the scripts' numbers
local G = { 1, 1, 1 }
local function Next()
    G[1] = math.mod(171 * G[1], 30269)
    G[2] = math.mod(172 * G[2], 30307)
    G[3] = math.mod(170 * G[3], 30323)
    local u = G[1] / 30269 + G[2] / 30307 + G[3] / 30323
    return u - math.floor(u)
end
local function Draw(lo, hi)
    if not lo then return Next() end
    if not hi then hi = lo; lo = 1 end
    return math.min(hi, lo + math.floor(Next() * (hi - lo + 1)))
end

-- fn() with the generator in place of the engine's Random, on the stream `what` of round w
local Streams = { plan = 1, spawn = 2, site = 3, kinds = 4, boss = 5, ways = 6 }
local function With(S, w, what, fn)
    local k, s = Streams[what], S.seedBase
    G[1] = 1 + math.mod(s + w * 131 + k * 977, 30268)
    G[2] = 1 + math.mod(math.floor(s / 7) + w * 379 + k * 211, 30306)
    G[3] = 1 + math.mod(math.floor(s / 131) + w * 727 + k * 1009, 30322)
    for i = 1, 12 do Next() end
    local env = getfenv(0)
    local was = env.Random
    env.Random = Draw
    local ok, a, b = pcall(fn)
    env.Random = was
    if not ok then
        S.note("round " .. w .. " (" .. what .. "): " .. tostring(a))
        return nil
    end
    return a, b
end

local function Shuffled(list)
    local out = {}
    for i, v in list do out[i] = v end
    for i = table.getn(out), 2, -1 do
        local j = Draw(1, i)
        out[i], out[j] = out[j], out[i]
    end
    return out
end

-- ---- the clock --------------------------------------------------------------------------------------------------------------

local function Boss(S, w) return S.rsBoss(w) end

-- the pause before wave w: whole up to round `shrink`, then evenly less, none from round `zero` on
function PauseOf(S, w)
    local c = Cfg(S)
    if w <= 1 or w >= c.zero then return 0 end
    if w < c.shrink then return c.pause end
    return math.floor(c.pause * (c.zero - w) / (c.zero - c.shrink + 1) / 5 + 0.5) * 5
end

-- seconds from wave w's coming to wave w+1's
function IntervalOf(S, w)
    local c = Cfg(S)
    local t = c.wave
    if w >= c.zero then t = math.max(c.least, t - Balance.ZeroStep * (w - c.zero + 1)) end
    return t + (Boss(S, w) > 0 and c.bossTime or 0) + PauseOf(S, w + 1)
end

-- ---- how strong ---------------------------------------------------------------------------------------------------------------

function MassOf(S, w)
    local c = Cfg(S)
    local e = 1 + (w - 1) * c.slow
    local rows = Balance.Rows
    local last = rows[table.getn(rows)]
    local m = e <= last[1] and Interp(rows, e, 2) or last[2] * math.pow(Balance.Grow, e - last[1])
    return m * c.mass * (Boss(S, w) > 0 and Balance.BossMore or 1)
end

local function SquadCost(sq)
    return Units.SquadMass(sq) + (sq.ex and sq.hp and Units.Cost(sq.ex) * (sq.hp - 1) or 0)
end
local function PlanSize(plan)
    local mass, units = 0, 0
    for _, list in { plan.bossSquads, plan.squads } do
        for _, sq in list do
            mass = mass + SquadCost(sq)
            if sq.ex then units = units + 1 end
            for _, m in sq.members do units = units + m.count end
        end
    end
    return mass, units
end

-- Makes the wave cost what it should with at most `most` units: too many units: every kind of every squad fewer; then fighting units one by one, squad
-- after squad, until the mass is right; what still lacks is health (plan.hp).
local function Fit(plan, mass, most)
    local has, n = PlanSize(plan)
    if n > most then
        for _, list in { plan.bossSquads, plan.squads } do
            for _, sq in list do
                local keep = {}
                for i, m in sq.members do
                    m.count = math.floor(m.count * most / n + 0.5)
                    if i == 1 and not sq.ex then m.count = math.max(1, m.count) end
                    if m.count > 0 then table.insert(keep, m) end
                end
                sq.members = keep
            end
        end
        has, n = PlanSize(plan)
    end
    local cores = {}
    for _, sq in plan.squads do
        for _, m in sq.members do
            if m.role == 'core' or m.role == 'bomber' or m.role == 'gunship' then table.insert(cores, m); break end
        end
    end
    local k = table.getn(cores)
    local still, i = 0, 0
    while k > 0 and still < k do
        i = math.mod(i, k) + 1
        local m = cores[i]
        local c = Units.Cost(m.id)
        if mass - has > c / 2 and n < most then m.count, has, n, still = m.count + 1, has + c, n + 1, 0
        elseif has - mass > c / 2 and m.count > 1 then m.count, has, n, still = m.count - 1, has - c, n - 1, 0
        else still = still + 1 end
    end
    plan.hp = math.max(1, mass / math.max(1, has))
    plan.mass, plan.units = has, n
end

-- ---- what comes --------------------------------------------------------------------------------------------------------------------

function KindOf(S, w)
    if w < Balance.MixFrom then return Kinds[1] end
    local n = table.getn(Kinds)
    local at = w - Balance.MixFrom
    return With(S, math.floor(at / n), 'kinds', function() return Shuffled(Kinds)[math.mod(at, n) + 1] end) or Kinds[1]
end

-- every experimental that walks or flies, of all four factions
local LEAST, EasyLeast = 0.4, 0.3   -- (the least health an experimental comes with, and so the dearest one a budget may bring)
local function Least(S) return S.rsMode == 'easy' and EasyLeast or LEAST end
local function Experimentals(S, mass)
    local list = {}
    for f = 1, 4 do
        if not S.airOnly then for _, id in Units.Pools.land[f].ex do table.insert(list, { id = id, f = f, kind = 'land' }) end end
        for _, id in Units.Pools.air[f].ex or {} do table.insert(list, { id = id, f = f, kind = 'air' }) end
    end
    local can = {}
    for _, x in list do if Units.Cost(x.id) * Least(S) <= mass then table.insert(can, x) end end
    if can[1] then return can end
    table.sort(list, function(a, b)
        local p, q = Units.Cost(a.id), Units.Cost(b.id)
        if p ~= q then return p < q end
        return a.id < b.id
    end)
    return { list[1] }
end

-- an experimental worth `mass` with an escort of its faction: a cheap one gets more health for it, a dear one has less
local function ExSquad(S, x, mass, escort, w)
    local sq = escort >= 1500 and (x.kind == 'air' and Units.AirSquad(S, x.f, 3, escort, w) or x.kind == 'land' and Units.LandSquad(S, x.f, 3, escort, w))
        or { kind = x.kind, faction = x.f, members = {} }
    sq.ex, sq.tier = x.id, 4
    if x.kind == 'air' then sq.exRole = 'exair' end
    sq.hp = math.max(Least(S), math.min(3, mass / Units.Cost(x.id)))
    return sq
end

function Plan(S, w)
    local kind = KindOf(S, w)
    local c = Cfg(S)
    local e = 1 + (w - 1) * c.slow
    local mixed = w >= Balance.MixFrom
    local bosses = Boss(S, w)
    local plan = { squads = {}, bossSquads = {}, nest = {}, boss = bosses > 0, bosses = bosses, w = w, kind = kind.key }
    -- (what harmless last enemies were worth comes along: at most a tenth more)
    local whole = MassOf(S, w) * S.playerMul * S.adapt * (S.rsEconW[w] or 1)
    if bosses > 0 then whole = math.max(whole, (S.rsMode == 'easy' and 20000 or Balance.BossLeast) * bosses) end
    local back = math.min(S.refund, whole * 0.1)
    S.refund = 0
    plan.budget = whole + back
    local want = plan.budget * (kind.price or 1)
    local left = want
    -- the experimentals: the bosses from a bag of their own (none twice before all have come), the others by chance, never two alike before all are in
    if bosses > 0 then
        local nth = math.floor((w - (S.rsFirstBoss or w)) / 5)
        local mass = want * Balance.BossShare / bosses
        for i = 1, bosses do
            local x = With(S, i * 50 + math.floor(nth / 8), 'boss', function()
                local can = Experimentals(S, mass * 0.85)
                return Shuffled(can)[math.mod(nth, table.getn(can)) + 1]
            end)
            table.insert(plan.bossSquads, { x = x, mass = mass })
            left = left - mass
        end
    end
    With(S, w, 'plan', function()
        local list = {}
        for _, b in plan.bossSquads do
            local sq = ExSquad(S, b.x, b.mass * 0.85, b.mass * 0.15, w)
            sq.boss = true
            table.insert(list, sq)
        end
        plan.bossSquads = list
        local ex = bosses > 0 and 0 or math.min(0.9, Interp(Balance.Ex, e, 2) * (kind.ex or 1)) * left
        local count = math.min(Balance.ExMost, math.floor(ex / Balance.ExMass + 0.5))
        if count == 0 and ex >= Balance.ExMass * 0.35 then count = 1 end
        local each = ex / math.max(1, count) * 0.85
        local bag, flying = Shuffled(Experimentals(S, each)), 0
        for i = 1, count do
            local x = table.remove(bag, 1)
            -- (at most a third of them flies: too few guns reach up)
            local tries = 0
            while x and x.kind == 'air' and flying >= math.max(1, count / 3) and bag[1] and tries < 8 do
                table.insert(bag, x)
                x, tries = table.remove(bag, 1), tries + 1
            end
            if not x then break end
            if not bag[1] then bag = Shuffled(Experimentals(S, each)) end
            if x.kind == 'air' then flying = flying + 1 end
            table.insert(plan.squads, ExSquad(S, x, each, ex / count * 0.15, w))
        end
        if count > 0 then left = left - ex end
        -- the ordinary squads: a faction each, one after another from a drawn order
        local squads = math.min(9, 3 + math.floor(w / 2) + (S.rsMode == 'hard' and 1 or 0))
        local air = kind.air or Interp(Balance.Air, e, 2)
        if S.airOnly then air = 1 end
        local airN = air > 0 and math.max(1, math.floor(squads * air + 0.5)) or 0
        local navyN = S.navalOK and w >= 3 and 1 or 0
        local order = Shuffled({ 1, 2, 3, 4 })
        S.rsRoles = kind.roles
        for i = 1, squads do
            local r, t = Draw(), 3
            local t1 = kind.tiers and kind.tiers[1] or Interp(Balance.Tiers, e, 2)
            local t2 = kind.tiers and kind.tiers[2] or Interp(Balance.Tiers, e, 3)
            if r < t1 then t = 1 elseif r < t1 + t2 then t = 2 end
            local f = order[math.mod(i - 1, 4) + 1]
            local sq
            if i <= airN then sq = Units.AirSquad(S, f, t, left * air / airN, w)
            elseif i <= airN + navyN then
                -- (one ship can cost more than the squad's share: then smaller ones, or none)
                local share = left * (1 - air) / (squads - airN)
                for k = t, 1, -1 do
                    sq = Units.NavySquad(S, f, k, share, w)
                    if sq and Units.SquadMass(sq) <= share * 1.3 then break end
                    sq = nil
                end
                if not sq then sq = Units.LandSquad(S, f, t, share, w) end
            else sq = Units.LandSquad(S, f, t, left * (1 - air) / (squads - airN), w) end
            if sq then table.insert(plan.squads, sq) end
        end
        S.rsRoles = nil
        if w == 3 then for _, sp in S.rsExtra(w) do table.insert(plan.squads, sp) end end   -- (scouts)
    end)
    plan.want = want
    local u = Balance.Units
    plan.most = math.floor(math.min(u[3], u[1] + u[2] * (w - 1)) * (kind.units or 1))
    Fit(plan, want, plan.most)
    return plan
end

-- the ways a wave comes: from one side, from two opposite ones, from everywhere; aircraft from anywhere
local function Ways(S, w)
    With(S, w, 'ways', function()
        local n = table.getn(S.gates)
        local start, style = Draw(1, n), w < 4 and 1 or Draw(1, 3)
        local use = {}
        for i = 0, n - 1 do
            if style == 3 or i < math.max(1, math.floor(n * 3 / 8)) or (style == 2 and i >= math.floor(n / 2) and i < math.floor(n * 3 / 4)) then
                table.insert(use, S.gates[math.mod(start - 1 + i, n) + 1])
            end
        end
        use = Shuffled(use)
        local all = Shuffled(S.allGates)
        S.rsPick = function(kind, k)
            if kind == 'navy' then return nil end
            local list = kind == 'air' and all or use
            return list[math.mod(k - 1, table.getn(list)) + 1]
        end
    end)
end

-- every unit of a wave as it is made (survival_sim.lua's OnUnit)
function OnUnit(S, unit, wave)
    local p = S.rsPlans[wave]
    if not p then return end
    local mul = unit.SvHp or p.hp or 1
    if p.kind == 'armoured' then mul = mul * 1.5
    elseif p.kind == 'fast' then pcall(function() unit:SetSpeedMult(1.35) end) end
    local hp = unit:GetBlueprint().Defense and unit:GetBlueprint().Defense.MaxHealth
    if mul ~= 1 and hp and hp > 0 then unit:SetMaxHealth(hp * mul); unit:SetHealth(unit, hp * mul) end
end

-- ---- the enemy's sites --------------------------------------------------------------------------------------------------------------

-- The rounds at which the enemy builds: the first site in one of three rounds, the other kind two or three rounds later, then one every `again`
-- or one round more; no more than two stand at once (three from round 25).
local function SiteDue(S, w)
    local c = Cfg(S)
    if not S.rsSitePlan then
        S.rsSitePlan = With(S, 0, 'site', function()
            local list, at, arty = {}, c.site + Draw(0, 2), Draw(1, 2) == 1
            for i = 1, 60 do
                list[i] = { at = at, kind = arty and 'arty' or 'nuke' }
                at = at + (i == 1 and Draw(2, 3) or c.again + Draw(0, 1))
                arty = not arty
            end
            return list
        end) or {}
        S.rsSiteNext = 1
    end
    local s = S.rsSitePlan[S.rsSiteNext]
    if not s or w < s.at then return nil end
    local standing, same = 0, false
    for _, p in S.pockets do
        if p.state == 'active' then standing = standing + 1; if p.kind == s.kind then same = true end end
    end
    if standing >= (w >= 25 and 3 or 2) or (same and w < 25) then
        S.rsSiteNext = S.rsSiteNext + 1   -- (that one is spared: enough stand)
        return nil
    end
    return s.kind
end

local function Sites(S, w)
    local kind = SiteDue(S, w)
    if not kind then return end
    local Pockets = import('/moho64ui/reforged/survival_pockets.lua')
    local c = Cfg(S)
    local site = With(S, w, 'site', function()
        return Pockets.ForDome(S, kind, w, math.max(Rs.Dome.radius, S.nextRadius or 0) + 60) or Pockets.ForDome(S, kind, w, Rs.Dome.radius + 20)
    end)
    if not site then return end   -- (no place now: asked again when the next wave comes)
    S.rsSiteNext = S.rsSiteNext + 1
    if site.missile then site.nextLaunch = GetGameTick() + c.launch[1] * 10 else site.nextShot = GetGameTick() + 900 end
    -- (nothing may be hidden in the dark that shoots across the map: its place is in sight)
    local e = Entity({ Owner = nil })
    e:SetPosition({ site.x, GetTerrainHeight(site.x, site.z), site.z }, true)
    for _, b in S.players do
        e:InitIntel(b:GetArmyIndex(), 'Vision', 30)
        e:EnableIntel('Vision')
    end
    site.eye = e
end

-- what the panel says of the sites: { kind, side, seconds to the next launch or to the first shell }; one that fell goes dark again
local function SitesNow(S)
    local out, now = {}, GetGameTick()
    for _, p in S.pockets do
        if p.state == 'active' then
            local at = p.missile and p.nextLaunch or (not p.shots and p.nextShot) or nil
            table.insert(out, { k = p.kind, d = S.compass(p.x - Rs.Dome.x, p.z - Rs.Dome.z), t = at and math.max(0, math.ceil((at - now) / 10)) or nil })
        elseif p.eye then
            p.eye:Destroy()
            p.eye = nil
        end
    end
    return out
end

local function Standing(S)
    for _, p in S.pockets do if p.state == 'active' then return true end end
    return false
end

-- ---- the rounds ---------------------------------------------------------------------------------------------------------------------

-- Practice follows the player's mass income, as before, by the minutes of this table's own clock
local function Econ(S, w, minute)
    local c = S.rsCfg.econ
    if not c then return 1 end
    local made = 0
    for _, b in S.players do
        local st = b:GetArmyStat('Economy_TotalProduced_Mass', 0)
        made = made + (st and st.Value or 0)
    end
    local now, f = GetGameTick(), 1
    if S.rsEconAt and now > S.rsEconAt then
        S.rsIncome = (made - S.rsEconMass) / ((now - S.rsEconAt) / 10)
        f = math.max(c.lo, math.min(c.hi, S.rsIncome / (6 + 0.25 * minute * minute)))
    end
    S.rsEconAt, S.rsEconMass = now, made
    return f
end

-- what the squads' own rules read: tier 2 from round 2, tier 3 from round 3, the light units of tiers 1 and 2 gone by rounds 8 and 14
local function Unlocks(S)
    local function R(r) return math.floor(1 + (r - 1) / Cfg(S).slow + 0.5) end
    return { t1 = 1, t2 = R(2), t3 = R(3), ex = R(8), dropT1 = R(8), dropT2 = R(14), artyFrom = 2 }
end

-- the numbers a game starts with
function Begin(S)
    S.rsPlans, S.rsEconW = {}, {}
    if not S.seedBase then S.seedBase = Random(1, 15999999) end
    S.rsFirstBoss = 1
    while Boss(S, S.rsFirstBoss) == 0 do S.rsFirstBoss = S.rsFirstBoss + 1 end
    S.unl = Unlocks(S)
end

-- S: the game's state; Api: survival_sim.lua's; K: rsurv_mode.lua's own tools; first: the round it begins with (a test's, else 1)
function Play(S, Api, K, first)
    local c = Cfg(S)
    Begin(S)
    S.rsBudget = function(w) return MassOf(S, w) end
    S.waveBudget = function(w) return math.min(40000, MassOf(S, w) * 0.2) end   -- (a site's guard)
    S.rsLaunchEvery = c.launch[2]
    S.rsSites = function() return SitesNow(S) end
    S.event = function(e)
        if e.k == 'pocket' then e.t = e.type == 'nuke' and c.launch[1] or 90 end
        table.insert(S.rsEvents, e)
    end
    S.rsOnUnit = function(unit, wave) OnUnit(S, unit, wave) end
    local minutes, line = Tuning_First(S) / 60, {}
    for w = 1, 20 do
        table.insert(line, string.format("%d:%.1f(%d)", w, minutes, PauseOf(S, w)))
        minutes = minutes + IntervalOf(S, w) / 60
    end
    K.Note(string.format("wave table 2, %s: round:minute(pause) %s", S.rsMode, table.concat(line, ' ')))

    local w = first or 1
    local at = GetGameTick() + Tuning_First(S) * 10
    local function Next(w)
        S.nextRadius = K.NextRadius(S, Rs.Dome.radius)
        S.rsEconW[w] = Econ(S, w, at / 600)
        S.rsPlans[w] = Plan(S, w)
        local p = S.rsPlans[w]
        local add = S.nextRadius and K.CountInside(S, S.nextRadius) - K.CountInside(S, Rs.Dome.radius) or 0
        S.rsCardKey = p.kind
        S.card = K.CardOf(S, p, w, add)
        S.card.mod, S.card.timer = p.kind, 0
        S.card.site = w == 1 and c.site or nil
        -- (from the round on where the waves are drawn, only its size and a boss are told before it lands; Easy tells all)
        S.card.dark = w >= Balance.MixFrom and S.rsMode ~= 'easy' or nil
        K.Note(string.format("round %d planned: budget %d (economy %.2f, adaptive %.2f), '%s', %d units of %d mass, health x%.2f%s", w, p.budget, S.rsEconW[w], S.adapt, p.kind, p.units, p.mass, p.hp,
            p.boss and (", " .. p.bosses .. " boss") or ""))
    end
    local function Over() return S.ended or IsGameOver() end
    local function Until(tick) while GetGameTick() < tick and not Over() do WaitTicks(5); K.Publish(S) end end
    local function DomeUp(w)   -- (peace until wave w)
        Rs.Up()
        Rs.SetNext(0)
        S.rsRound = w
        S.rsBossNow = Boss(S, w) > 0
        S.rsModKey, S.night = '', false
        S.rsPause = PauseOf(S, w)
        K.Phase(S, 'build', (at - GetGameTick()) / 10)
    end
    local function Cleared(w, text)
        local rec = S.rsRec
        local alive = S.waveCount[w] or 0
        S.rsCleared, S.survived = w, w
        S.rsScore = S.rsScore + rec.budget * math.max(0, math.min(1, (rec.units - alive) / math.max(1, rec.units)))
        K.Note(string.format("round %d%s, score %.0f", w, text, math.floor(S.rsScore)))
        rec.done = true
    end

    Next(w)
    DomeUp(w)
    Until(at)
    while not Over() do
        -- WAVE w comes
        local plan = S.rsPlans[w]
        Rs.Down()
        S.rsRound, S.rsBossNow, S.rsModKey, S.night = w, plan.boss, plan.kind, plan.kind == 'night'
        S.nextRadius = K.NextRadius(S, Rs.Dome.radius)
        Rs.SetNext(S.nextRadius or 0)
        Rs.SetClosing(false)
        local room = Balance.Alive - S.alive - table.getn(S.pending)
        if plan.units > room then Fit(plan, plan.want, math.max(30, room)); plan.hp = math.min(3, plan.hp) end
        -- (the old ones that still live go for the middle)
        for _, sq in S.squads do
            if (sq.wave or 0) > 0 and not sq.garrison then
                sq.fixed = { pos = Api.Ground(Rs.Dome.x, Rs.Dome.z), layer = 'Land', key = 'rscharge', point = true }
                sq.target, sq.reorder = sq.fixed, true
            end
        end
        Ways(S, w)
        S.events, S.rsGates, S.held = {}, {}, 0
        local rec = { w = w, tick = GetGameTick(), lost0 = Api.PlayerStat(S, 'Units_MassValue_Lost'), budget = 0, units = 0 }
        rec.units = With(S, w, 'spawn', function() return Api.SpawnWave(S, w, plan) end) or 0
        rec.budget = plan.budget
        if rec.units > 0 then table.insert(S.recs, rec) end
        S.rsRec = { w = w, units = rec.units, budget = plan.budget }
        S.roundUnits = rec.units
        local dirs = {}
        for _, e in S.events do if e.k == 'wave' then dirs = e.dirs or {} end end
        S.events = {}
        local came = GetGameTick()
        S.waveTick, S.waveTimer = came, IntervalOf(S, w)
        S.interval = S.waveTimer
        S.rsPause = PauseOf(S, w + 1)
        at = came + S.waveTimer * 10
        table.insert(S.rsEvents, { k = 'arrows', dirs = dirs, t = 5, boss = plan.boss, units = rec.units, mod = plan.kind })
        K.Phase(S, 'wave', S.waveTimer)
        K.Note(string.format("round %d: the wave is down at tick %d: %d units from %s; the next one comes in %d seconds (pause %d)", w, came, rec.units, table.concat(dirs, ","), S.waveTimer, S.rsPause))
        WaitTicks(10)   -- (its units are made with their own round's plan)
        if Over() then break end
        Sites(S, w)
        Next(w + 1)
        S.rsPlans[w - 3] = nil
        local bare, beat, warned, up = nil, 0, false, false
        while GetGameTick() < at and not Over() do
            WaitTicks(5)
            K.Publish(S)
            beat = beat + 1
            local left = (at - GetGameTick()) / 10
            if not S.pending[1] and math.mod(beat, 2) == 0 and not up then
                -- (last enemies that do no harm keep the dome away, no longer the clock: they go into the next wave, scouts and flak left alone die)
                local armed, unarmed = K.CountWave(S)
                if armed > 0 and math.mod(beat, 10) == 0 then K.StandStill(S, nil, armed, rec.units) end
                if armed == 0 and unarmed > 0 then
                    bare = bare or GetGameTick()
                    if GetGameTick() - bare >= 300 then
                        for _, u in S.units do if u.ReforgedWave and Api.Alive(u) and K.IsUnarmed(u) then u:Kill() end end
                    end
                else bare = nil end
            end
            if S.waveUnits == 0 and not S.pending[1] and not up then
                if not S.rsRec.done then
                    Cleared(w, string.format(" cleared at tick %d (%d seconds after the wave, of %d)", GetGameTick(), math.floor((GetGameTick() - came) / 10), S.waveTimer))
                end
                if left >= 40 and not Standing(S) then
                    up = true
                    if S.nextRadius then Rs.SetRadius(S.nextRadius) end
                    Rs.SetNext(0)
                    Rs.SetClosing(true)
                    K.Phase(S, 'closing', 15)
                    Until(GetGameTick() + 150)
                    if Over() then break end
                    local killed, kept = Rs.Close()
                    table.insert(S.rsEvents, { k = 'closed', r = w, killed = killed })
                    K.Note(string.format("round %d: the dome closed at radius %.1f: %d units outside destroyed, %d kept", w, Rs.Dome.radius, killed, kept))
                    S.nextRadius = K.NextRadius(S, Rs.Dome.radius)
                    S.card.add = S.nextRadius and K.CountInside(S, S.nextRadius) - K.CountInside(S, Rs.Dome.radius) or 0
                    DomeUp(w + 1)
                end
            end
            if not up and not warned and left <= 15 then
                warned = true
                Rs.SetClosing(true)
                table.insert(S.rsEvents, { k = 'edge' })
            end
        end
        if Over() then break end
        if not S.rsRec.done then
            Cleared(w, string.format(": the timer ran out at tick %d (%d seconds after the wave), %d of %d enemies still alive", GetGameTick(), S.waveTimer, S.waveCount[w] or 0, rec.units))
        end
        if not up then
            if S.nextRadius then Rs.SetRadius(S.nextRadius) end
            local killed = Rs.CloseBuildings()
            table.insert(S.rsEvents, { k = 'late', n = S.waveUnits, killed = killed, site = Standing(S) and true or false })
            K.Note(string.format("round %d: no dome before the next wave: %d enemies alive, %d buildings outside radius %.1f destroyed", w, S.waveUnits, killed, Rs.Dome.radius))
        end
        w = w + 1
    end
end

-- seconds before the first wave (rsurv_mode.lua Tuning: a test may shorten it)
function Tuning_First(S) return S.rsFirst or 240 end
