-- Reforged AI: the land army's command (ours, 2026-12-01; requested: choices scored against a threat map, orders
-- for each unit on its own, and less than about a second between them). Written for this project; nothing of it
-- comes from another AI. Advanced and Extreme (`core`) use it in place of the waves.
--
-- Two loops of their own, faster than the economy's step:
--   Think, every 0.4 s: the threat map (threat.lua) is brought up to date, every possible job of the army is given a
--     score, and the best are handed to squads.
--       defend  a place where the enemy's ground forces stand near something of ours (worth our things there, a good
--               deal more near home)
--       attack  a place of the enemy's economy (engineers, extractors, power, factories)
--       engage  an army of theirs, on their side (worth part of what it cost)
--     A job's odds come from the strength we would send against what the map says stands there, plus, the deeper into
--     their side, the part of their army we have not seen (we assume they have about as much as we do). The score is
--     its worth times its odds, less for distance, less what we stand to lose. A squad is the fewest units nearest the
--     job that give it the odds wanted; a squad keeps its job while it still has the strength for it. What has no job
--     stands at the rally point, by the forward guns.
--   Micro, every 0.2 s, for every squad and the rally group with an enemy in reach: each unit is given its own order.
--       focus   the best target in its reach: worth and danger per health left, the ones already under fire first,
--               none shot at more than it takes to kill it in two seconds
--       kite    a unit that outranges the nearest enemy fighter and is closer than its own reach steps back to it
--       hurt    a unit under a third of its health goes back to the rally point, and comes back when mended
--       break   a squad outweighed where it stands goes back, and that job is left alone for half a minute
-- Every list is an array in id order, so every player's simulation and every replay give the same orders.

local Threat = import('/moho64ui/reforged/threat.lua')
-- (TEST ONLY, log only: the fight simulator's shadow run when ReforgedShadow is set; review 10)
local Shadow = import('/moho64ui/reforged/shadow.lua')
-- (round 19, r19Push: the campaign, how the army goes out to win)
local Campaign = import('/moho64ui/reforged/campaign.lua')
local Early = import('/moho64ui/reforged/early.lua')   -- (round 19, r19Early: the commander in the first fights)

-- the parameters, as the automatic tuning may set them (a level's own field of the same name wins)
Defaults = {
    margin = 1.0,          -- the strength at which a job's odds are even, times the enemy's there
    steep = 3,             -- how sharply the odds turn with the ratio
    minOdds = 0.7,         -- a job is taken at these odds or better
    defendWeight = 3,      -- our things count this many times their cost
    homeValue = 3000,      -- an enemy army within 160 of home is worth this much more to meet
    armyValue = 0.6,       -- an enemy army on their side is worth this share of what it cost
    travel = 400,          -- the distance at which a job's worth halves
    risk = 0.3,            -- what we stand to lose, weighed against the gain
    parity = 0.8,          -- the enemy's army is taken to be at least ours times this
    deepShare = 0.6,       -- the share of their whole army a job at their start must reckon with (none on our side)
    minSquad = 300,        -- the least strength sent anywhere
    keep = 0.8,            -- a squad keeps its job while it has this share of the strength the job wants
    retreatHp = 0.33,      -- a unit under this share of its health goes back
    returnHp = 0.8,        -- and comes back above this
    kiteMargin = 4,        -- a unit keeps its distance from an enemy it outranges by this much
    kiteMarginV2 = 1.5,    -- (command v2: by this much, when no slower)
    kiteAt = 0.8,          -- closer than this share of its reach
    overkill = 2,          -- seconds of fire a target is given at most
    focusBonus = 1.5,      -- a target already under fire counts this much more
    breakRatio = 1.4,      -- a squad outweighed this many times where it stands goes back
    reachSlack = 4,        -- targets this far beyond a unit's reach are still its
    thinkTicks = 4,        -- ticks between two thoughts (0.4 s)
    microTicks = 2,        -- ticks between two rounds of orders to units (0.2 s)
}

local function Param(st, name)
    local v = st.L[name]
    if v == nil then v = Defaults[name] end
    return v
end

local function Id(u)
    -- (round 9: the standing front sorted lists holding units just destroyed: "Game object has been destroyed", the
    -- micro step lost each time; the old paths never ask it of one)
    if u:BeenDestroyed() then return 0 end
    return tonumber(u:GetEntityId()) or 0
end

-- [r17-perf] (round 17 fix 7: the engine's VDist2 itself, not a Lua function around it: the same numbers, one call less)
local Dist = VDist2

local function Ground(x, z)
    return { x, GetTerrainHeight(x, z), z }
end

-- what a unit's weapons do, read once per kind: its reach on the ground, its least reach, its damage a second, and
-- whether it can hit ground targets and aircraft
local Weapons = {}
local function W(u)
    local id = u:GetUnitId()
    local w = Weapons[id]
    if w then return w end
    w = { range = 0, min = 0, dps = 0, ground = false, air = false }
    local bp = u:GetBlueprint() or {}
    for _, wp in (bp.Weapon or {}) do
        local dead = wp.DummyWeapon or wp.Label == 'DeathWeapon' or wp.WeaponCategory == 'Death' or wp.WeaponCategory == 'Kamikaze'
        if not dead then
            local rc = wp.RangeCategory or ''
            local caps = wp.FireTargetLayerCapsTable or {}
            local layers = caps.Land or caps.Water or caps.Seabed or caps.Air or ''
            local toAir = rc == 'UWRC_AntiAir' or (string.find(layers, 'Air') ~= nil and rc ~= 'UWRC_DirectFire' and rc ~= 'UWRC_IndirectFire')
            local toGround = rc == 'UWRC_DirectFire' or rc == 'UWRC_IndirectFire' or rc == 'UWRC_AntiNavy' or
                (rc == 'UWRC_Undefined' and (string.find(layers, 'Land') ~= nil or string.find(layers, 'Water') ~= nil))
            local dps = (wp.Damage or 0) * (wp.MuzzleSalvoSize or 1) * (wp.ProjectilesPerOnFire or 1) * (wp.RateOfFire or 1)
            -- (2026-12-03, bp14: a weapon that comes with an upgrade is left out (the unit may not have it), a shot that
            -- costs energy (the overcharge, 15,000 a shot at 0.2 to 0.3 a second) counts 50 a second, and a stocked
            -- missile (6,000) one in 30 s. The commanders read 7,645 to 37,645 a second and our UEF one a reach of 256 off
            -- its missile upgrade: the predictor had their commander kill anything near it and ours guard all within 256
            -- of it. Their real gun: 100 a second at 22)
            if wp.EnabledByEnhancement then toGround, toAir = false, false end
            if (wp.EnergyRequired or 0) > 0 then dps = math.min(dps, 50) end
            if wp.CountedProjectile then dps = (wp.Damage or 0) / 30 end
            if toGround then
                w.ground = true
                w.range = math.max(w.range, wp.MaxRadius or 0)
                if (wp.MinRadius or 0) > w.min then w.min = wp.MinRadius end
                w.dps = w.dps + dps
            end
            if toAir then w.air = true end
        end
    end
    Weapons[id] = w
    return w
end

local function Mass(u)
    local bp = u:GetBlueprint()
    return (bp and bp.Economy and bp.Economy.BuildCostMass) or 0
end

-- (round 2) what the battle predictor (ReforgedFast.Battle, sim/reforged_ai.cpp) needs of a unit, from its blueprint
-- and its health now: mass, health, damage a second at ground targets, reach, speed, accuracy. Indirect fire hits
-- a moving target less often: its share is the arena's to set (Accuracy below)
-- (fitted 2026-12-02 to the arena's attack-move fights with the predictor's fifth of focus: 0.1 to 0.3 all gave 9 of
-- 12 within 30%; the artillery's shells mostly miss what moves)
Accuracy = { indirect = 0.2, direct = 1.0 }
local Speeds = {}
function UnitStats(u)
    local id = u:GetUnitId()
    local w = W(u)
    local sp = Speeds[id]
    if not sp then
        local bp = u:GetBlueprint() or {}
        local indirect = false
        for _, wp in (bp.Weapon or {}) do
            if wp.RangeCategory == 'UWRC_IndirectFire' then indirect = true end
        end
        sp = { speed = (EntityCategoryContains(categories.STRUCTURE, u) and 0) or ((bp.Physics and bp.Physics.MaxSpeed) or 0), indirect = indirect }
        Speeds[id] = sp
    end
    local m = math.max(10, Mass(u))
    if EntityCategoryContains(categories.COMMAND, u) then m = 2000 end
    return m, u:GetHealth(), w.ground and w.dps or 0, w.range, sp.speed, sp.indirect and Accuracy.indirect or Accuracy.direct
end

local function SpeedOf(u)
    local _, _, _, _, speed = UnitStats(u)
    return speed
end

-- a force for the predictor: the flat list it reads, six numbers a unit
function Force(units)
    local out = {}
    -- [r17-perf] (round 17 fix 4: the six numbers set in place and the size once, as the table.inserts left it)
    local n = 0
    for _, u in units do
        if not u.Dead and not u:BeenDestroyed() then
            local m, hp, dps, range, speed, acc = UnitStats(u)
            out[n + 1], out[n + 2], out[n + 3], out[n + 4], out[n + 5], out[n + 6] = m, hp, dps, range, speed, acc
            n = n + 6
        end
    end
    if n > 0 then table.setn(out, n) end
    return out
end

-- a unit's worth in a fight: its cost times its health left (a commander counts 2,000)
local function Worth(u)
    local m = math.max(10, Mass(u))
    if EntityCategoryContains(categories.COMMAND, u) then m = 2000 end
    return m * u:GetHealth() / math.max(1, u:GetMaxHealth())
end

local function Strength(units)
    local s = 0
    for _, u in units do s = s + Worth(u) end
    return s
end

local function Centre(units)
    local sx, sz, n = 0, 0, 0
    for _, u in units do
        local x, _, z = u:GetPositionXYZ()
        sx, sz, n = sx + x, sz + z, n + 1
    end
    if n == 0 then return nil end
    return sx / n, sz / n
end

local function Alive(units)
    local out = {}
    for _, u in units do
        if u and not u.Dead and not u:BeenDestroyed() then table.insert(out, u) end
    end
    return out
end

local function ById(a, b) return Id(a) < Id(b) end
-- [r17-perf] (round 17 fix 4) SortById(list) with each unit's Id read once, before: the sort makes the same
-- comparisons with the same answers, so the same order (two engine calls a comparison were the cost)
local function SortById(list)
    local n = table.getn(list)
    if n < 2 then return end
    local ids = {}
    for i = 1, n do ids[list[i]] = Id(list[i]) end
    table.sort(list, function(a, b) return ids[a] < ids[b] end)
end

-- ---------------------------------------------------------------------------------------------------------------
-- Round 8, track F, the fight (archive/ai-plans/round-8-plan.md, 2026-12-04). In the real fights our units stood 2.4
-- to 4.5 times their reach from the nearest enemy, M28's 0.6 to 1.2: we brought 3 to 8 times the mass and lost more,
-- only a slice of the army engaging.
--   F0 (the level flag r8Engage; log only, no order and no choice changes): every order given here tags its units with
--     the rule that gave it (u.R8Rule, u.R8Tick). Each second of a fight the FightLog follows, ours in its radius (the
--     body's armed units within reach + 40 of its centre) are counted engaged (an enemy within the unit's own reach, a
--     weapon of it with a target, or a shot of it seen in the last 5 s: its fire clock not yet full again) or not,
--     with the rule behind each one not; one line at the fight's end ("Reforged engage army").
--   F1 (r8Commit): ours in the radius at 1.5 times the mass of their fighters seen there or more all go in on the
--     engine's plain attack-move at their nearest group (the fighters within 30 of the nearest one), given once, and
--     again only when that group moves 30 or units join (an order given again drops the targets); kiting, the shelled
--     retreat and the predictor's withdrawal and refusals leave those units alone; under 25% of its health a unit
--     goes back. The commit holds while the ratio is 1.2 or more and the fight lasts, then its units are handed back
--     to the body's order ("Reforged commit army").
-- Both off: nothing of it runs, no field is set, no order changes. Masses as the fight log counts them (the
-- blueprint's), a commander 2,000 as for the predictor.
local R8 = { sample = 10, fired = 50, slack = 2, ratio = 1.5, keepRatio = 1.2, hurt = 0.25, moved = 30, group = 30,
    grace = 30, idle = 12, idleTicks = 20, said = 30, acu = 2000, calm = 20 }

-- (F0) the rule that gave an order, on its units
local function Tag(st, units, rule)
    if not (st.L.r8Engage or st.L.r8Commit or st.L.r9Front) then return end
    local tick = GetGameTick()
    for _, u in units do
        u.R8Rule = rule
        u.R8Tick = tick
    end
end

local function Tag1(st, u, rule)
    if st.L.r8Engage or st.L.r8Commit or st.L.r9Front then
        u.R8Rule = rule
        u.R8Tick = GetGameTick()
    end
end

local function R8Mass(u)
    if EntityCategoryContains(categories.COMMAND, u) then return R8.acu end
    return Mass(u)
end

-- (F0) a unit's weapons now: one of them has a target; one of them fired within its last reload
local function R8WeaponsRaw(u)
    local has, fired = false, false
    for i = 1, u:GetWeaponCount() do
        local wp = u:GetWeapon(i)
        if wp then
            if wp:WeaponHasTarget() then has = true end
            if wp:GetFireClockPct() < 1 then fired = true end
        end
    end
    return has, fired
end

local function R8Weapons(u)
    local ok, has, fired = pcall(R8WeaponsRaw, u)
    if not ok then return false, false end
    return has, fired
end

-- (F1) the units not on the commit (all of them when there is none)
local function R8Free(C, units)
    local K = C.r8c
    if not K then return units end
    local out = {}
    for _, u in units do
        if not K.member[Id(u)] then table.insert(out, u) end
    end
    return out
end

-- (F0) the rule behind the body's order, from a thought's choice
local function R8Rule(best, options, shelled)
    if shelled then return 'shelled' end
    local k = best.key or ''
    if k == 'shellback' then return 'shellback' end
    if k == 'stand' then return 'v2stand' end
    if string.sub(k, 1, 2) == 'sc' then return 'shellcharge' end
    if best.kind == 'meet' and string.sub(k, 1, 1) == 'k' then return 'keep' end
    if best.kind == 'hold' then
        -- (a hold with a meet or a strike open: the predictor refused them)
        for _, o in options do
            if o.kind ~= 'hold' then return 'predictor-refuse' end
        end
        return 'hold'
    end
    return best.kind
end

-- (F0) a second's sample of the fight the FightLog follows. Log only
local function R8Sample(st, C, F, body, cx, cz, R, reach, tick)
    local S = F.r8
    if not S then
        S = { n = 0, units = 0, mass = 0, share = 0, minShare = 1, stand = 0, standN = 0, rules = {}, names = {}, committed = 0 }
        F.r8 = S
    end
    if S.last and tick - S.last < R8.sample then return end
    S.last = tick
    -- (every enemy that may be within the reach of one of ours in the radius)
    local E = {}
    for _, f in (st.brain:GetUnitsAroundPoint(C.foes, Ground(cx, cz), R + reach + R8.slack, 'Enemy') or {}) do
        if not f.Dead and not f:BeenDestroyed() then
            local x, _, z = f:GetPositionXYZ()
            local fw = W(f)
            table.insert(E, { x = x, z = z, fighter = fw.ground and fw.dps > 0 })
        end
    end
    local n, mass, engaged, stand, standN = 0, 0, 0, 0, 0
    for _, u in body do
        local w = W(u)
        if w.ground and w.range > 0 then
            local ux, _, uz = u:GetPositionXYZ()
            if Dist(ux, uz, cx, cz) <= R then
                local m = R8Mass(u)
                n, mass = n + 1, mass + m
                local nearAny, nearF
                for _, e in E do
                    local d = Dist(ux, uz, e.x, e.z)
                    if (not nearAny) or d < nearAny then nearAny = d end
                    if e.fighter and ((not nearF) or d < nearF) then nearF = d end
                end
                local has, fired = R8Weapons(u)
                if fired then u.R8Fired = tick end
                if (nearAny and nearAny <= w.range + R8.slack) or has or (u.R8Fired and tick - u.R8Fired <= R8.fired) then
                    engaged = engaged + m
                else
                    local r = u.R8Rule or 'untagged'
                    local t = S.rules[r]
                    if not t then
                        t = { n = 0, m = 0 }
                        S.rules[r] = t
                        table.insert(S.names, r)
                    end
                    t.n, t.m = t.n + 1, t.m + m
                end
                if nearF then stand, standN = stand + nearF / w.range, standN + 1 end
            end
        end
    end
    if n == 0 then return end
    S.n = S.n + 1
    S.units, S.mass = S.units + n, S.mass + mass
    local share = engaged / math.max(1, mass)
    S.share = S.share + share
    if share < S.minShare then S.minShare = share end
    if standN > 0 then S.stand, S.standN = S.stand + stand / standN, S.standN + 1 end
    if C.r8c then S.committed = S.committed + 1 end
end

-- (F0) the fight's line: means over its samples (units and mass a sample; by rule, the units and mass not engaged)
local function R8Finish(st, F)
    local S = F.r8
    if not (S and S.n > 0) then return end
    local rules = S.rules
    table.sort(S.names, function(a, b)
        if rules[a].m ~= rules[b].m then return rules[a].m > rules[b].m end
        return a < b
    end)
    local parts = {}
    for _, r in S.names do
        table.insert(parts, string.format('%s %.1f %.0f', r, rules[r].n / S.n, rules[r].m / S.n))
    end
    LOG(string.format('Reforged engage army %d: %d-%d s, in radius %.1f units %.0f mass, engaged share mean %.2f (min %.2f), stand-off mean %.2f, not engaged by rule: %s; samples %d, committed %d',
        st.index, math.floor(F.start / 10), math.floor(F.last / 10), S.units / S.n, S.mass / S.n, S.share / S.n, S.minShare,
        S.standN > 0 and S.stand / S.standN or -1, parts[1] and table.concat(parts, ', ') or '-', S.n, S.committed))
end

-- (F1) a commit line, none within 3 s of the last (those left out are counted on the next)
local function R8Say(st, C, text)
    local tick = GetGameTick()
    if C.r8said and tick - C.r8said < R8.said then
        C.r8quiet = (C.r8quiet or 0) + 1
        return
    end
    C.r8said = tick
    local q = C.r8quiet or 0
    C.r8quiet = 0
    LOG(string.format('Reforged commit army %d: %s%s', st.index, text, q > 0 and string.format(' (%d lines left out before this)', q) or ''))
end

-- (F1) units handed back to the body's order: a hold, those away from its point to it; else its attack-move
local function R8Back(st, C, units)
    if not (units[1] and C.tx) then return end
    if C.mode == 'hold' then
        local go = {}
        for _, u in units do
            local x, _, z = u:GetPositionXYZ()
            if Dist(x, z, C.tx, C.tz) > 30 then table.insert(go, u) end
        end
        if go[1] then
            IssueClearCommands(go)
            IssueMove(go, Ground(C.tx, C.tz))
        end
    else
        IssueClearCommands(units)
        IssueAggressiveMove(units, Ground(C.tx, C.tz))
    end
    for _, u in units do u.ReforgedFocusId = nil end
    Tag(st, units, C.r8rule or 'handback')
end

-- (F1) the commit's end: to a hold at once; to a meet or a strike once the contact is over (in R8Commit)
local function R8End(st, C, why)
    local K = C.r8c
    if not K then return end
    C.r8c = nil
    local tick = GetGameTick()
    local back = Alive(K.units)
    if C.mode == 'hold' then
        R8Back(st, C, back)
    else
        local pend = C.r8back or {}
        for _, u in back do table.insert(pend, u) end
        C.r8back = pend
        Tag(st, back, 'handback')
    end
    R8Say(st, C, string.format('end at %d s after %d s (%s): %d units handed back; joined %d, hurt back %d, aimed again %d',
        math.floor(tick / 10), math.floor((tick - K.start) / 10), why, table.getn(back), K.joined, K.hurt, K.aimed))
end

-- (F1) their nearest group: the centre of their fighters within 30 of the one nearest the place
local function R8Target(x, z, foes)
    local near, nearD, nx, nz
    for _, f in foes do
        if not f.Dead and not f:BeenDestroyed() then
            local fx, _, fz = f:GetPositionXYZ()
            local d = Dist(fx, fz, x, z)
            if (not nearD) or d < nearD or (d == nearD and Id(f) < Id(near)) then near, nearD, nx, nz = f, d, fx, fz end
        end
    end
    if not near then return nil end
    local sx, sz, n = 0, 0, 0
    for _, f in foes do
        if not f.Dead and not f:BeenDestroyed() then
            local fx, _, fz = f:GetPositionXYZ()
            if Dist(fx, fz, nx, nz) <= R8.group then sx, sz, n = sx + fx, sz + fz, n + 1 end
        end
    end
    return sx / math.max(1, n), sz / math.max(1, n)
end

-- (F1) the commit, every round of orders (MicroV2): body and fighters as MicroV2 sees them, R the fight's radius
local function R8Commit(st, C, body, fighters, cx, cz, R, tick)
    local K = C.r8c
    if not K then
        -- (a hand-back to a meet or a strike waits for the contact to end)
        if C.r8back and ((not C.contactTick) or tick - C.contactTick >= R8.calm) then
            local back, had = {}, {}
            for _, u in Alive(C.r8back) do
                if not had[Id(u)] then
                    had[Id(u)] = true
                    table.insert(back, u)
                end
            end
            SortById(back)
            C.r8back = nil
            R8Back(st, C, back)
        end
        if not fighters[1] then return end
    end
    local kx, kz, foes = cx, cz, fighters
    if K then
        -- its units: the hurt go back, the others stay on it
        local keep, hurt = {}, {}
        for _, u in K.units do
            if not u.Dead and not u:BeenDestroyed() then
                if u:GetHealth() / math.max(1, u:GetMaxHealth()) < R8.hurt then
                    table.insert(hurt, u)
                    K.member[Id(u)] = nil
                    K.left[Id(u)] = true
                else
                    table.insert(keep, u)
                end
            end
        end
        K.units = keep
        if hurt[1] then
            IssueClearCommands(hurt)
            IssueMove(hurt, Ground(C.hx or st.rx, C.hz or st.rz))
            for _, u in hurt do u.ReforgedFocusId = nil end
            Tag(st, hurt, 'hurt-back')
            K.hurt = K.hurt + table.getn(hurt)
        end
        if not keep[1] then
            R8End(st, C, 'none left')
            return
        end
        -- (it follows its own fight: their fighters within the radius of its units' centre)
        kx, kz = Centre(keep)
        foes = {}
        for _, f in (st.brain:GetUnitsAroundPoint(C.foes, Ground(kx, kz), R, 'Enemy') or {}) do
            if not f.Dead and not f:BeenDestroyed() and W(f).ground and W(f).dps > 0 then table.insert(foes, f) end
        end
        if not foes[1] then
            if tick - K.seen > R8.grace then R8End(st, C, 'no contact') end
            return
        end
        K.seen = tick
    end
    -- the mass of each side within the radius
    local ours, mine = {}, 0
    for _, u in body do
        if W(u).ground then
            local x, _, z = u:GetPositionXYZ()
            if Dist(x, z, kx, kz) <= R then
                table.insert(ours, u)
                mine = mine + R8Mass(u)
            end
        end
    end
    local theirs = 0
    for _, f in foes do theirs = theirs + R8Mass(f) end
    local ratio = mine / math.max(1, theirs)
    if K then
        if ratio < R8.keepRatio then
            R8End(st, C, string.format('ratio %.2f', ratio))
            return
        end
    elseif ratio < R8.ratio then
        return
    end
    local tx, tz = R8Target(kx, kz, foes)
    if not tx then return end
    local go = {}
    if not K then
        local any = false
        for _, u in ours do
            if u:GetHealth() / math.max(1, u:GetMaxHealth()) >= R8.hurt then
                any = true
                break
            end
        end
        if not any then return end
        K = { start = tick, seen = tick, x = tx, z = tz, units = {}, member = {}, left = {}, joined = 0, hurt = 0, aimed = 0 }
        C.r8c = K
    elseif Dist(tx, tz, K.x, K.z) > R8.moved then
        -- the group moved: its units not shooting are aimed at where it stands now
        K.x, K.z = tx, tz
        K.aimed = K.aimed + 1
        for _, u in K.units do
            if not R8Weapons(u) then
                table.insert(go, u)
                u.R8Again = tick
            end
        end
    else
        -- (one stopped short of the group with nothing to shoot: on to it, once in 2 s at most)
        for _, u in K.units do
            if u:IsIdleState() and ((not u.R8Again) or tick - u.R8Again >= R8.idleTicks) then
                local x, _, z = u:GetPositionXYZ()
                if Dist(x, z, K.x, K.z) > R8.idle and not R8Weapons(u) then
                    table.insert(go, u)
                    u.R8Again = tick
                end
            end
        end
    end
    -- ours new in the radius join (not the hurt, nor those that left it hurt)
    local joined = 0
    for _, u in ours do
        local id = Id(u)
        if not K.member[id] and not K.left[id] and u:GetHealth() / math.max(1, u:GetMaxHealth()) >= R8.hurt then
            K.member[id] = true
            table.insert(K.units, u)
            table.insert(go, u)
            joined = joined + 1
        end
    end
    if joined > 0 then
        SortById(K.units)
        K.joined = K.joined + joined
    end
    if go[1] then
        IssueClearCommands(go)
        IssueAggressiveMove(go, Ground(K.x, K.z))
        for _, u in go do u.ReforgedFocusId = nil end
        Tag(st, go, 'commit')
    end
    if K.start == tick then
        R8Say(st, C, string.format('start at %d s: ours %.0f to their %.0f within %.0f of %.0f,%.0f (%.2f); %d units on to %.0f,%.0f',
            math.floor(tick / 10), mine, theirs, R, kx, kz, ratio, table.getn(K.units), K.x, K.z))
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Round 9, F3, a standing front (archive/ai-plans/round-9-plan.md, section 1, 2026-12-04; the level flag r9Front).
-- F0 found 59% of the army's mass out of its fights by the keep; F1's commit (an attack-move at 1.5 times) raised the
-- engaged share only to 23%: M28 stands at 0.6 to 1.2 times its reach and backs off as we come, the commit ended after
-- about 21 s and its units walked home; it also went in on a lone scout. The front, every 2 s (MicroV2 calls it):
--   Target: their fighters seen now within 160 of the body or of home, grouped (30 apart at most); the main group is
--     the heaviest, kept while no other is 1.3 times its mass; it counts at 300 mass or 10% of our body's. Groups under
--     that are trifles: a detachment of 2 to 4 of our fastest direct-fire units goes at them, never the body.
--   Stand points: each unit a move (not an attack-move: its weapons fire by themselves) to 0.9 of its own reach from
--     the main group's nearest fighter, given again only when that point moved 8 (a unit in its reach is left to
--     shoot; an order given again drops its target); none more than 15 ahead of the front's median along the advance.
--   Stop rule: each step ReforgedFast.Battle3 plays our front against the main group and their seen units within 80 of
--     it (statics among them; shadow.lua's Front): at a margin ((ours left - theirs left) / both at the start) under
--     -0.2 the front stops (no unit's point ahead of where it stands), again forward over -0.15; back to the keep only
--     when, besides, their mass there outweighs ours (and forward again at 1.2 times).
--   No going home: their group lost from sight 4 s, the front lets the body go to the thought (C.tx cleared) with its
--     line where its median stood: a plain hold is held there, not at the keep.
--   Keep guard: the slowest of the body, at most 15% of the army's mass with those waiting at the keep (whose join
--     block is 15% of the army, 300 to 1,000 mass); the thought's meets leave trifles alone.
-- Orders tagged u.R8Rule ('front', 'front-follow' once its advance reached contact, 'front-stop', 'front-back',
-- 'front-hold', 'detach', 'detach-back', 'keep-guard'). Lines 'Reforged front army N:' at most one in 5 s, each with
-- the running count of advances and how many reached contact (half the front's armed mass within its reach).
-- Off: nothing of it runs (C.r9 is never made), every order as before.
local R9 = { step = 20, look = 160, home = 160, link = 30, least = 300, share = 0.1, switch = 1.3, apart = 60,
    stand = 0.9, behind = 6, moved = 8, near = 4, slack = 2, pace = 15, keepNear = 30, holdSpread = 40,
    margin = -0.2, resume = -0.15, backRatio = 1, backExit = 1.2, seconds = 40, simBig = 250, within = 80,
    guard = 0.15, block = 300, detMin = 2, detMax = 4, detMass = 60, detLeave = 4, detLook = 100, detGrace = 60,
    detMoved = 15, detNear = 10, lost = 40, contact = 0.5, long = 60, say = 50 }

-- (F3) a front line, none within 5 s of the last (the events left out are counted on the next); every line ends with
-- the running counts, so the last line of a game holds them all
local function R9Say(st, F, tick, text, event)
    if tick - F.said < R9.say then
        if event then F.quiet = F.quiet + 1 end
        return
    end
    F.said = tick
    local q = F.quiet
    F.quiet = 0
    LOG(string.format('Reforged front army %d: %s; advances %d (contact reached %d, any contact %d; of %d s or more %d, reached %d)%s',
        st.index, text, F.adv, F.reached, F.touched, math.floor(R9.long / 10), F.advLong, F.reachedLong,
        q > 0 and string.format(' (%d lines left out before this)', q) or ''))
end

-- (F3) an advance's end: counted, and its line
local function R9EndAdvance(st, F, tick, why)
    local A = F.cur
    F.cur = nil
    if not A then return end
    F.adv = F.adv + 1
    if A.contact then F.reached = F.reached + 1 end
    if A.any then F.touched = F.touched + 1 end
    if tick - A.start >= R9.long then
        F.advLong = F.advLong + 1
        if A.contact then F.reachedLong = F.reachedLong + 1 end
    end
    R9Say(st, F, tick, string.format('advance %d ended at %d s after %d s (%s): contact reached %s (max share %.2f, first contact %s), target %.0f mass',
        F.adv, math.floor(tick / 10), math.floor((tick - A.start) / 10), why, A.contact and 'yes' or 'no', A.max,
        A.first and string.format('after %d s', math.floor((A.first - A.start) / 10)) or 'none', A.mass), true)
end

-- (F3) the body let go: to the thought's orders, its line where the front's median stood (the keep, from a fall back)
local function R9Release(st, C, F, tick, why, front)
    if F.cur then R9EndAdvance(st, F, tick, why) end
    local lx, lz
    if F.mode == 'back' then
        lx, lz = C.hx or st.rx, C.hz or st.rz
    elseif front and front[1] then
        local xs, zs = {}, {}
        for _, u in front do
            local x, _, z = u:GetPositionXYZ()
            table.insert(xs, x)
            table.insert(zs, z)
        end
        table.sort(xs)
        table.sort(zs)
        local i = math.floor((table.getn(xs) + 1) / 2)
        lx, lz = xs[i], zs[i]
    end
    if lx then F.lineX, F.lineZ = lx, lz end
    F.own, F.mode, F.target, F.members, F.targetKey = false, 'hold', nil, nil, nil
    C.tx = nil
    R9Say(st, F, tick, string.format('released at %d s (%s): holding at %.0f,%.0f, %.0f from home', math.floor(tick / 10), why,
        F.lineX or -1, F.lineZ or -1, F.lineX and Dist(F.lineX, F.lineZ, st.x, st.z) or -1), true)
end

-- (F3) their fighters seen now within R9.look of (bx, bz) or R9.home of home (moving, armed at the ground, not ships or
-- aircraft), in groups of those within R9.link of each other; heaviest first. Masses as the fight log's
local function R9Groups(st, bx, bz)
    if not R9.mobile then R9.mobile = categories.MOBILE - categories.NAVAL - categories.AIR end
    local list, have = {}, {}
    local places = { { bx, bz, R9.look }, { st.x, st.z, R9.home } }
    for _, p in places do
        for _, f in (st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(p[1], p[2]), p[3], 'Enemy') or {}) do
            if not f.Dead and not f:BeenDestroyed() and not have[Id(f)] and EntityCategoryContains(R9.mobile, f) then
                local fw = W(f)
                if fw.ground and fw.dps > 0 then
                    have[Id(f)] = true
                    local x, _, z = f:GetPositionXYZ()
                    table.insert(list, { u = f, id = Id(f), x = x, z = z, m = R8Mass(f) })
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    local n = table.getn(list)
    local taken, groups = {}, {}
    for i = 1, n do
        if not taken[i] then
            taken[i] = true
            local g = { members = {}, mass = 0, sx = 0, sz = 0, w = 0 }
            local stack = { i }
            while stack[1] do
                local a = list[table.remove(stack)]
                table.insert(g.members, a)
                local w = math.max(1, a.m)
                g.mass, g.w = g.mass + a.m, g.w + w
                g.sx, g.sz = g.sx + a.x * w, g.sz + a.z * w
                for j = 1, n do
                    if not taken[j] then
                        local b = list[j]
                        if math.abs(a.x - b.x) <= R9.link and math.abs(a.z - b.z) <= R9.link and Dist(a.x, a.z, b.x, b.z) <= R9.link then
                            taken[j] = true
                            table.insert(stack, j)
                        end
                    end
                end
            end
            table.sort(g.members, function(a, b) return a.id < b.id end)
            g.x, g.z = g.sx / g.w, g.sz / g.w
            g.key = g.members[1].id
            table.insert(groups, g)
        end
    end
    table.sort(groups, function(a, b)
        if a.mass ~= b.mass then return a.mass > b.mass end
        return a.key < b.key
    end)
    return groups
end

-- (F3) the main group: the heaviest, at `least` or more; the one followed so far (most of its last members' mass) is
-- kept unless the heaviest is R9.switch times it. Gives back the group and whether it is the one followed so far
local function R9Pick(F, groups, least)
    local best = groups[1]
    if not (best and best.mass >= least) then return nil, false end
    if F.members then
        local cur, curM
        for _, g in groups do
            local m = 0
            for _, a in g.members do
                if F.members[a.id] then m = m + a.m end
            end
            if m > 0 and ((not curM) or m > curM) then cur, curM = g, m end
        end
        if cur and cur.mass >= least and best.mass <= cur.mass * R9.switch then return cur, true end
    end
    return best, false
end

-- (F3) the keep's guard: the slowest of the body while they fit in R9.guard of the army's mass, those waiting at the
-- keep counted in; over it, the fastest go back to the front. Those away from the keep are sent to it. Gives back
-- its number and mass
local function R9Guard(st, C, F, body, waiting, tick)
    local waitMass, total = 0, 0
    for _, u in waiting do waitMass = waitMass + R8Mass(u) end
    local rows = {}
    for _, u in body do
        local m = R8Mass(u)
        total = total + m
        table.insert(rows, { u = u, id = Id(u), m = m, s = SpeedOf(u) })
    end
    local budget = R9.guard * (total + waitMass) - waitMass
    table.sort(rows, function(a, b)
        if a.s ~= b.s then return a.s < b.s end
        return a.id < b.id
    end)
    local guard, mass = {}, 0
    for _, r in rows do
        if F.guard[r.id] then
            table.insert(guard, r)
            mass = mass + r.m
        end
    end
    while guard[1] and mass > budget do
        local r = table.remove(guard)
        mass = mass - r.m
        r.u.R9P = nil
    end
    local on = {}
    for _, r in guard do on[r.id] = true end
    for _, r in rows do
        if not on[r.id] and not F.det.member[r.id] then
            if mass + r.m > budget then break end
            on[r.id] = true
            mass = mass + r.m
            table.insert(guard, r)
        end
    end
    F.guard = on
    local kx, kz = C.hx or st.rx, C.hz or st.rz
    local go, mark = {}, {}
    for _, r in guard do
        local u = r.u
        local p = u.R9P
        local mine = p and p.rule == 'keep-guard' and u.R8Rule == 'keep-guard' and (u.R8Tick or 0) <= p.tick
        if (not mine) or Dist(p.x, p.z, kx, kz) > R9.moved then
            local x, _, z = u:GetPositionXYZ()
            if Dist(x, z, kx, kz) > R9.keepNear then table.insert(go, u) end
            table.insert(mark, u)
        end
    end
    if go[1] then
        IssueClearCommands(go)
        IssueMove(go, Ground(kx, kz))
        for _, u in go do u.ReforgedFocusId = nil end
    end
    -- (those there already take the guard's rule without an order)
    Tag(st, mark, 'keep-guard')
    for _, u in mark do u.R9P = { x = kx, z = kz, tick = tick, rule = 'keep-guard' } end
    return table.getn(guard), mass
end

-- (F3) the detachment: one of the front's fastest direct-fire units per R9.detMass of the trifles, 2 to 4, never
-- leaving fewer than R9.detLeave on the front; an attack-move at the trifle nearest it, again when that moved
-- R9.detMoved. R9.detGrace after the last trifle it goes back (to the front's orders, or to the line while it holds)
local function R9Detach(st, C, F, rest, trifles, tick)
    local D = F.det
    local inRest = {}
    for _, u in rest do inRest[Id(u)] = true end
    local live = {}
    for _, u in D.units do
        local id = Id(u)
        if inRest[id] and not u.Dead and not u:BeenDestroyed() then table.insert(live, u) else D.member[id] = nil end
    end
    D.units = live
    if trifles[1] then D.seen = tick end
    if not trifles[1] then
        if D.units[1] and tick - (D.seen or 0) >= R9.detGrace then
            local back = D.units
            D.units, D.member, D.tx, D.tz = {}, {}, nil, nil
            for _, u in back do u.R9P = nil end
            if not F.own then
                IssueClearCommands(back)
                IssueMove(back, Ground(F.lineX or C.hx or st.rx, F.lineZ or C.hz or st.rz))
                Tag(st, back, 'detach-back')
            end
        end
        return
    end
    local tm = 0
    for _, g in trifles do tm = tm + g.mass end
    local want = math.max(R9.detMin, math.min(R9.detMax, math.ceil(tm / R9.detMass)))
    local add = want - table.getn(D.units)
    local free = table.getn(rest) - table.getn(D.units)
    if free - add < R9.detLeave then add = free - R9.detLeave end
    if add > 0 then
        local cand = {}
        for _, u in rest do
            local id = Id(u)
            if not D.member[id] then
                local _, _, dps, _, speed, acc = UnitStats(u)
                if dps > 0 and acc >= 1 and speed > 0 then table.insert(cand, { u = u, id = id, s = speed }) end
            end
        end
        table.sort(cand, function(a, b)
            if a.s ~= b.s then return a.s > b.s end
            return a.id < b.id
        end)
        for i = 1, math.min(add, table.getn(cand)) do
            D.member[cand[i].id] = true
            table.insert(D.units, cand[i].u)
        end
        SortById(D.units)
    end
    if not D.units[1] then return end
    local dx, dz = Centre(D.units)
    local tg, tgD
    for _, g in trifles do
        local d = Dist(g.x, g.z, dx, dz)
        if (not tgD) or d < tgD then tg, tgD = g, d end
    end
    local moved = (not D.tx) or Dist(D.tx, D.tz, tg.x, tg.z) > R9.detMoved
    if moved then D.tx, D.tz = tg.x, tg.z end
    local go = {}
    for _, u in D.units do
        local p = u.R9P
        local mine = p and p.rule == 'detach' and u.R8Rule == 'detach' and (u.R8Tick or 0) <= p.tick
        local again = moved or not mine
        if not again and u:IsIdleState() then
            local x, _, z = u:GetPositionXYZ()
            again = Dist(x, z, D.tx, D.tz) > R9.detNear
        end
        if again then table.insert(go, u) end
    end
    if go[1] then
        IssueClearCommands(go)
        IssueAggressiveMove(go, Ground(D.tx, D.tz))
        Tag(st, go, 'detach')
        for _, u in go do
            u.ReforgedFocusId = nil
            u.R9P = { x = D.tx, z = D.tz, tick = tick, rule = 'detach' }
        end
    end
end

-- (F3) the stop rule's simulation: our front against the main group and their seen units (moving land units but
-- engineers, commanders, defences that fire at the ground) within R9.within of any of it, in id order. Gives back the
-- margin ((ours left - theirs left) / both at the start; without the simulator, the masses' own), the ratio of the
-- two sides' mass (health-weighted, as Worth) and the simulation's numbers for the line
local function R9Sim(st, front, main)
    local theirs, have = {}, {}
    local spread = 0
    for _, a in main.members do
        have[a.id] = true
        table.insert(theirs, a.u)
        spread = math.max(spread, Dist(a.x, a.z, main.x, main.z))
    end
    if not R9.simCat then
        local c = categories
        R9.simCat = (c.MOBILE * c.LAND - c.ENGINEER) + c.COMMAND + (c.STRUCTURE * (c.DIRECTFIRE + c.INDIRECTFIRE))
    end
    local extra = {}
    for _, f in (st.brain:GetUnitsAroundPoint(R9.simCat, Ground(main.x, main.z), spread + R9.within, 'Enemy') or {}) do
        if not f.Dead and not f:BeenDestroyed() and not have[Id(f)] then
            local fx, _, fz = f:GetPositionXYZ()
            for _, a in main.members do
                if Dist(fx, fz, a.x, a.z) <= R9.within then
                    have[Id(f)] = true
                    table.insert(extra, f)
                    break
                end
            end
        end
    end
    SortById(extra)
    for _, f in extra do table.insert(theirs, f) end
    local mo, mt = 0, 0
    for _, u in front do mo = mo + Worth(u) end
    for _, f in theirs do mt = mt + Worth(f) end
    local ratio = mo / math.max(1, mt)
    local n = table.getn(front) + table.getn(theirs)
    local ok, lo, lt, so, sth = pcall(Shadow.Front, front, theirs, R8Mass, R9.seconds, n > R9.simBig and 0.2 or 0.1)
    if not ok then
        if not R9.warned then
            R9.warned = true
            WARN('Reforged AI: army ' .. st.index .. ', the front\'s simulation: ' .. tostring(lo))
        end
        lo = nil
    end
    local margin
    if lo then
        margin = ((so - lo) - (sth - lt)) / math.max(1, so + sth)
    else
        margin = (mo - mt) / math.max(1, mo + mt)
    end
    return margin, ratio, { lo = lo or 0, lt = lt or 0, mo = so or mo, mt = sth or mt, n = table.getn(theirs) }
end

-- (F3) the front's orders at a step. 'advance': each unit to its stand point, R9.stand of its own reach from the main
-- group's nearest fighter (the unarmed a little behind the median reach), none more than R9.pace ahead of the front's
-- median along the advance (those ahead wait where they are); 'stop': the same points, none ahead of where the unit
-- stands; 'back': to the keep. A unit on a snipe is left to it. Gives back the stand-off mean (the nearest fighter of
-- the group over the unit's reach), the share of the front's armed mass within its reach, whether any unit is, and
-- the orders given
local function R9Stand(st, C, F, front, g, mode, tick)
    local fx, fz = Centre(front)
    local ax, az = g.x - fx, g.z - fz
    local al = math.sqrt(ax * ax + az * az)
    if al < 1 then ax, az, al = 1, 0, 1 end
    ax, az = ax / al, az / al
    local reaches = {}
    for _, u in front do
        local w = W(u)
        if w.ground and w.range > 0 then table.insert(reaches, w.range) end
    end
    table.sort(reaches)
    local mid = reaches[math.floor((table.getn(reaches) + 1) / 2)] or 20
    local rows, projs = {}, {}
    local armed, inReach, sum, n, any = 0, 0, 0, 0, false
    for _, u in front do
        local ux, _, uz = u:GetPositionXYZ()
        local w = W(u)
        local gun = w.ground and w.range > 0
        local r = gun and w.range or mid
        local near, nd
        for _, a in g.members do
            local d = Dist(ux, uz, a.x, a.z)
            if (not nd) or d < nd then near, nd = a, d end
        end
        local sd = gun and R9.stand * r or (R9.stand * mid + R9.behind)
        local px, pz
        if nd > 0.5 then
            px, pz = near.x + (ux - near.x) / nd * sd, near.z + (uz - near.z) / nd * sd
        else
            px, pz = near.x - ax * sd, near.z - az * sd
        end
        local up = (ux - fx) * ax + (uz - fz) * az
        table.insert(rows, { u = u, x = ux, z = uz, px = px, pz = pz, up = up, d = nd, r = r })
        table.insert(projs, up)
        if gun then
            local m = R8Mass(u)
            armed = armed + m
            if nd <= r + R9.slack then
                inReach = inReach + m
                any = true
            end
            sum, n = sum + nd / r, n + 1
        end
    end
    table.sort(projs)
    local lim = projs[math.floor((table.getn(projs) + 1) / 2)] + R9.pace
    local kx, kz = C.hx or st.rx, C.hz or st.rz
    local rule = 'front'
    if mode == 'stop' then rule = 'front-stop'
    elseif mode == 'back' then rule = 'front-back'
    elseif F.cur and F.cur.contact then rule = 'front-follow' end
    local given = 0
    for _, row in rows do
        local u = row.u
        local sn = u.ReforgedSnipe
        if not (sn and tick - sn.tick < 30 and not sn.u.Dead) then
            local px, pz = row.px, row.pz
            if mode == 'back' then
                px, pz = kx, kz
            else
                local pp = (px - fx) * ax + (pz - fz) * az
                local to = row.up
                if mode ~= 'stop' then to = math.max(lim, row.up) end
                if pp > to then px, pz = px - ax * (pp - to), pz - az * (pp - to) end
            end
            px = math.max(4, math.min(st.mapW - 4, px))
            pz = math.max(4, math.min(st.mapH - 4, pz))
            local p = u.R9P
            local mine = p and u.R8Rule == p.rule and (u.R8Tick or 0) <= p.tick
            local give
            if mode == 'back' then
                give = (not mine) or Dist(p.x, p.z, px, pz) > R9.moved
                if give and Dist(row.x, row.z, kx, kz) <= R9.keepNear then
                    -- (at the keep already: its rule, no order)
                    give = false
                    Tag1(st, u, rule)
                    u.R9P = { x = px, z = pz, tick = tick, rule = rule }
                end
            elseif not mine then
                give = true
            elseif row.d <= row.r + R9.slack then
                -- (in its reach: it shoots)
                give = false
            else
                give = Dist(p.x, p.z, px, pz) > R9.moved or (u:IsIdleState() and Dist(row.x, row.z, px, pz) > R9.near)
            end
            if give then
                IssueClearCommands({ u })
                IssueMove({ u }, Ground(px, pz))
                u.ReforgedFocusId = nil
                Tag1(st, u, rule)
                u.R9P = { x = px, z = pz, tick = tick, rule = rule }
                given = given + 1
            end
        end
    end
    return n > 0 and sum / n or -1, armed > 0 and inReach / armed or 0, any, given
end

-- (F3) the front, every round of orders (MicroV2); its step every R9.step
local function R9Front(st, C, body, tick)
    local F = C.r9
    if not F then
        F = { stepTick = -9999, mode = 'hold', own = false, guard = {}, det = { member = {}, units = {} },
            adv = 0, reached = 0, touched = 0, advLong = 0, reachedLong = 0, said = -9999, quiet = 0, orders = 0 }
        C.r9 = F
    end
    if tick - F.stepTick < R9.step then return end
    F.stepTick = tick
    -- the body's parts: the keep's guard, the detachment, the front
    local guardN, guardMass = R9Guard(st, C, F, body, Alive(C.waiting or {}), tick)
    local rest, bodyMass = {}, 0
    for _, u in body do
        bodyMass = bodyMass + R8Mass(u)
        if not F.guard[Id(u)] then table.insert(rest, u) end
    end
    local bx, bz = Centre(rest[1] and rest or body)
    local groups = R9Groups(st, bx, bz)
    local least = math.min(R9.least, R9.share * bodyMass)
    local main, same = R9Pick(F, groups, least)
    local trifles = {}
    for _, g in groups do
        if g.mass < least and (Dist(g.x, g.z, bx, bz) <= R9.detLook or Dist(g.x, g.z, st.x, st.z) <= R9.home)
            and ((not main) or Dist(g.x, g.z, main.x, main.z) > R9.apart) then
            table.insert(trifles, g)
        end
    end
    R9Detach(st, C, F, rest, trifles, tick)
    local front = {}
    for _, u in rest do
        if not F.det.member[Id(u)] then table.insert(front, u) end
    end
    if not front[1] then
        if F.own then R9Release(st, C, F, tick, 'no front', front) end
        return
    end
    if not main then
        -- (unseen for a step: the orders given stand; longer: contact lost, the front holds)
        if F.own and tick - (F.seen or 0) < R9.lost then return end
        if F.own then R9Release(st, C, F, tick, 'contact lost', front) end
        return
    end
    if not same then F.targetKey = main.key end
    F.members = {}
    for _, a in main.members do F.members[a.id] = true end
    F.seen = tick
    -- the stop rule
    local margin, ratio, sim = R9Sim(st, front, main)
    local mode = F.own and F.mode or 'hold'
    if margin < R9.margin and ratio < R9.backRatio then mode = 'back'
    elseif mode == 'back' and not (margin >= R9.resume and ratio >= R9.backExit) then mode = 'back'
    elseif margin < R9.margin then mode = 'stop'
    elseif mode == 'stop' and margin < R9.resume then mode = 'stop'
    else mode = 'advance' end
    -- (an advance: from the step the front goes forward at a group to the step it stops, falls back, loses it or
    -- turns to another)
    if F.cur and (mode ~= 'advance' or F.cur.key ~= F.targetKey) then
        R9EndAdvance(st, F, tick, (mode == 'advance' and 'new target') or mode)
    end
    if mode == 'advance' and not F.cur then
        F.cur = { start = tick, key = F.targetKey, mass = main.mass, contact = false, any = false, max = 0 }
    end
    F.own, F.mode, F.target = true, mode, main
    local stand, share, any, given = R9Stand(st, C, F, front, main, mode, tick)
    F.orders = F.orders + given
    local A = F.cur
    if A then
        if share > A.max then A.max = share end
        if share >= R9.contact then A.contact = true end
        if any and not A.any then A.any, A.first = true, tick end
    end
    if tick - F.said >= R9.say then
        local word = (mode == 'advance' and 'advancing') or (mode == 'stop' and 'stopped') or 'back'
        R9Say(st, F, tick, string.format('%d s %s, target %.0f mass (%d units) at %.0f,%.0f, %.0f from home; body %.0f mass (%d units: front %d, guard %d of %.0f mass, detachment %d); stand-off mean %.2f, in reach %.2f; Battle3 margin %.2f (ours %.0f lost %.0f, theirs %.0f lost %.0f, %d units), ratio %.2f; orders %d',
            math.floor(tick / 10), word, main.mass, table.getn(main.members), main.x, main.z, Dist(main.x, main.z, st.x, st.z),
            bodyMass, table.getn(body), table.getn(front), guardN, guardMass, table.getn(F.det.units), stand, share,
            margin, sim.mo, sim.lo, sim.mt, sim.lt, sim.n, ratio, F.orders))
        F.orders = 0
    end
end

-- (F3) the units not on the keep's guard or the detachment (all of them when the front is off)
local function R9Free(C, units)
    local F = C.r9
    if not F then return units end
    local out = {}
    for _, u in units do
        local id = Id(u)
        if not F.guard[id] and not F.det.member[id] then table.insert(out, u) end
    end
    return out
end

-- (F3) for the thought's orders: true while the front has the body (no orders from the thought); else, for a plain
-- hold with a line, the hold moved to the line
local function R9Own(C, best)
    local F = C.r9
    if not F then return false, nil end
    if F.own then return true, nil end
    if F.lineX and string.sub(best.key or '', 1, 4) == 'hold' then
        return false, { kind = 'hold', key = best.key, x = F.lineX, z = F.lineZ, score = best.score, win = true,
            lo = best.lo, lt = best.lt, spread = R9.holdSpread }
    end
    return false, nil
end

-- ---------------------------------------------------------------------------------------------------------------
-- Round 10, H1, reach-aware holding (archive/ai-plans/round-10-plan.md, "Fight", 2026-12-04; the level flag r10Hold).
-- Rounds 8 and 9 could not make M28 stand: it holds at 0.6 to 1.2 times its reach and backs off as we come. So what
-- it does to us for nothing is cut instead: no mobile unit of ours stands inside the reach of a seen enemy unit that
-- nothing of ours can hit from where it stands. Every R10.every ticks (1 s), from the command's loop:
--   Dangers: their units on the threat map (buildings as remembered, moving units seen in the last R10.fresh ticks;
--     not aircraft, not a building seen unfinished), with their type's reach by target layer: the least MinRadius to
--     the most MaxRadius of the weapons whose FireTargetLayerCapsTable holds that layer (not death, dummy,
--     countermeasure, counted, manual-fire or upgrade weapons, none reaching over R10.cap), read once per type. Each
--     is put in the cells of R10.cell its reach + R10.margin touches.
--   Covered: one of ours (any armed unit or building, finished) has the enemy within its own reach for the layer the
--     enemy stands on, from where it stands now (the unit in danger itself counts).
--   Each unit of our land army (not scouts nor engineers) and the commander, inside the reach of an uncovered one for
--     its own layer: a move to the nearest place that no uncovered reach + R10.margin holds. The candidates: each such
--     reach's edge straight out from the unit, pushed out of the others (R10.passes at most); the edge of a defence's
--     cover (R10.cover of a point defence's or artillery building's reach, within R10.look), counted at R10.coverPref
--     of its distance; for a land-only unit not on water. None clear: home (unless within R10.home of it already).
--     Not given again within R10.again unless the uncovered enemies reaching it changed or it got out in between.
--     Tagged 'h1-out' (with r8Engage). Units on a snipe or a dive, upgrading, enhancing, carried or teleporting are
--     left alone; Fight and the rally sends leave a unit so moved alone for R10.again.
-- A line a minute 'Reforged hold army N:'. Off: nothing of it runs, no field is set, no order changes.
local R10 = { every = 10, again = 30, margin = 4, fresh = 30, cap = 160, cell = 32, cover = 0.8, coverPref = 0.6,
    passes = 6, look = 160, wet = 0.5, nudge = 0.5, home = 20, say = 600, snipe = 30,
    layers = { 'Land', 'Water', 'Seabed', 'Sub', 'Air' }, ground = { 'Land', 'Water', 'Seabed', 'Sub' },
    reaches = {}, landOnly = {} }

-- (H1) a blueprint's flag: true or 1
local function R10Set(v) return v == true or v == 1 end

-- (H1) a type's weapon reach by target layer, { Land = { least, most }, ... }, or false: none
local function R10ReachOf(id, bp)
    local r = R10.reaches[id]
    if r ~= nil then return r end
    r = false
    for _, wp in ((bp and bp.Weapon) or {}) do
        local cat = wp.WeaponCategory
        local hi = wp.MaxRadius or 0
        local off = R10Set(wp.DummyWeapon) or cat == 'Death' or cat == 'Kamikaze' or wp.Label == 'DeathWeapon'
            or wp.RangeCategory == 'UWRC_Countermeasure' or R10Set(wp.CountedProjectile) or R10Set(wp.ManualFire)
            or wp.EnabledByEnhancement or (type(wp.Damage) == 'number' and wp.Damage <= 0)
        if (not off) and hi > 0 and hi <= R10.cap then
            local text = ''
            for _, s in (wp.FireTargetLayerCapsTable or {}) do
                if type(s) == 'string' then text = text .. '|' .. s end
            end
            local lo = wp.MinRadius or 0
            for _, layer in R10.layers do
                if string.find(text, layer, 1, true) then
                    if not r then r = {} end
                    local e = r[layer]
                    if not e then
                        r[layer] = { lo, hi }
                    else
                        if lo < e[1] then e[1] = lo end
                        if hi > e[2] then e[2] = hi end
                    end
                end
            end
        end
    end
    R10.reaches[id] = r
    return r
end

-- (H1) the most of a reach at things on the ground and in the water (not at aircraft)
local function R10Most(r)
    local most = 0
    for _, layer in R10.ground do
        local e = r[layer]
        if e and e[2] > most then most = e[2] end
    end
    return most
end

-- (H1) the cell of a place; an entry put in every cell a disc's square touches
local function R10Key(x, z)
    return math.floor(x / R10.cell) * 4096 + math.floor(z / R10.cell)
end

local function R10Mark(cells, x, z, r, v)
    local c = R10.cell
    for i = math.floor((x - r) / c), math.floor((x + r) / c) do
        for k = math.floor((z - r) / c), math.floor((z + r) / c) do
            local key = i * 4096 + k
            local list = cells[key]
            if not list then
                list = {}
                cells[key] = list
            end
            table.insert(list, v)
        end
    end
end

-- (H1) what one of theirs on the threat map is to the rule, read once while its unit stands (on the memory's own
-- table, m.r10): its type's reach, whether it flies
local function R10Kind(m)
    local k = m.r10
    if k ~= nil then return k end
    local u = m.unit
    if (not u) or u:BeenDestroyed() then return nil end
    k = { reach = R10ReachOf(m.uid or u:GetUnitId(), u:GetBlueprint()),
        air = (m.mobile and EntityCategoryContains(categories.AIR, u)) and true or false }
    m.r10 = k
    return k
end

-- (H1) their dangers now, in id order: { id, x, z, layer, reach, most }, and the cells each one's reach + R10.margin
-- touches. (Round 11, N1, `ships`: their ships alone, mobile naval units; nil: everything, as H1)
local function R10Dangers(C, tick, ships)
    local T = C.T
    local list = {}
    for _, id in T.order do
        local m = T.mem[id]
        if ((not m.mobile) or tick - m.tick <= R10.fresh) and ((not ships) or (m.naval and m.mobile)) then
            local k = R10Kind(m)
            if k and k.reach and not k.air then
                local most = R10Most(k.reach)
                local u = m.unit
                -- (what it is now only while seen now: else as last seen)
                local live = u and m.tick == T.tick and not u:BeenDestroyed()
                -- (a building seen now unfinished does not fire yet)
                if most > 0 and not (live and u:GetFractionComplete() < 1) then
                    local layer = m.r10layer or 'Land'
                    if live then
                        layer = u:GetCurrentLayer() or layer
                        m.r10layer = layer
                    end
                    table.insert(list, { id = tonumber(m.id) or 0, x = m.x, z = m.z, layer = layer, reach = k.reach, most = most })
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    local cells = {}
    for i = 1, table.getn(list) do
        local e = list[i]
        R10Mark(cells, e.x, e.z, e.most + R10.margin, i)
    end
    return list, cells
end

-- (H1) ours that can shoot, finished, in id order, each in the cells its reach touches; and our defence buildings that
-- reach the ground (point defence, artillery), with that reach
local function R10Ours(st)
    if not R10.all then R10.all, R10.building = categories.ALLUNITS - categories.WALL, categories.STRUCTURE end
    local rows = {}
    for _, v in (st.brain:GetListOfUnits(R10.all, false) or {}) do
        if not v.Dead and not v:BeenDestroyed() and v:GetFractionComplete() >= 1 then
            local r = R10ReachOf(v:GetUnitId(), v:GetBlueprint())
            if r then
                local x, _, z = v:GetPositionXYZ()
                table.insert(rows, { id = Id(v), x = x, z = z, reach = r, building = EntityCategoryContains(R10.building, v) })
            end
        end
    end
    table.sort(rows, function(a, b) return a.id < b.id end)
    local cells, defs = {}, {}
    for i = 1, table.getn(rows) do
        local o = rows[i]
        local most = R10Most(o.reach)
        if most > 0 then
            R10Mark(cells, o.x, o.z, most, i)
            if o.building and o.reach.Land then table.insert(defs, { x = o.x, z = o.z, r = o.reach.Land[2] }) end
        end
    end
    return rows, cells, defs
end

-- (H1) one of ours has this enemy within its own reach for the layer the enemy stands on (worked out once a round)
local function R10Covered(S, e)
    if e.cov ~= nil then return e.cov end
    local cov = false
    local list = S.ocells[R10Key(e.x, e.z)]
    if list then
        for j = 1, table.getn(list) do
            local o = S.ours[list[j]]
            local r = o.reach[e.layer]
            if r then
                local d = Dist(o.x, o.z, e.x, e.z)
                if d <= r[2] and d >= r[1] then
                    cov = true
                    break
                end
            end
        end
    end
    e.cov = cov
    return cov
end

-- (H1) the first uncovered enemy whose reach (+ R10.margin) for the layer holds a place, or nil
local function R10Unsafe(S, x, z, layer)
    local list = S.dcells[R10Key(x, z)]
    if not list then return nil end
    for j = 1, table.getn(list) do
        local e = S.D[list[j]]
        local r = e.reach[layer]
        if r and Dist(x, z, e.x, e.z) <= r[2] + R10.margin and not R10Covered(S, e) then return e end
    end
    return nil
end

local function R10Wet(x, z)
    return GetSurfaceHeight(x, z) > GetTerrainHeight(x, z) + R10.wet
end

-- (H1) a place moved straight out of an enemy's reach for the layer (+ R10.margin), on the map; one standing on it
-- goes towards home
local function R10Out(S, e, x, z, layer)
    local dx, dz = x - e.x, z - e.z
    local d = math.sqrt(dx * dx + dz * dz)
    if d < 0.01 then
        dx, dz = S.hx - e.x, S.hz - e.z
        d = math.sqrt(dx * dx + dz * dz)
        if d < 0.01 then dx, dz, d = 1, 0, 1 end
    end
    local want = e.reach[layer][2] + R10.margin + R10.nudge
    local px, pz = e.x + dx / d * want, e.z + dz / d * want
    return math.max(4, math.min(S.w - 4, px)), math.max(4, math.min(S.h - 4, pz))
end

-- (H1) a place pushed out of each uncovered reach that holds it, R10.passes times at most: the place, and whether it
-- is clear
local function R10Push(S, x, z, layer)
    for i = 1, R10.passes do
        local e = R10Unsafe(S, x, z, layer)
        if not e then return x, z, true end
        x, z = R10Out(S, e, x, z, layer)
    end
    return x, z, R10Unsafe(S, x, z, layer) == nil
end

-- (H1) where a unit in uncovered reach goes: the nearest clear place of the candidates, or nil
local function R10Escape(S, ux, uz, layer, landOnly, hits)
    local bx, bz, bs
    for j = 1, table.getn(hits) do
        local px, pz = R10Out(S, hits[j], ux, uz, layer)
        local qx, qz, clear = R10Push(S, px, pz, layer)
        if clear and not (landOnly and R10Wet(qx, qz)) then
            local s = Dist(ux, uz, qx, qz)
            if (not bs) or s < bs then bx, bz, bs = qx, qz, s end
        end
    end
    -- (the edge of a defence's cover, on the way from the unit to it)
    for j = 1, table.getn(S.defs) do
        local f = S.defs[j]
        local d = Dist(ux, uz, f.x, f.z)
        local rr = f.r * R10.cover
        if d <= R10.look and d > rr then
            local qx, qz = f.x + (ux - f.x) / d * rr, f.z + (uz - f.z) / d * rr
            if not R10Unsafe(S, qx, qz, layer) and not (landOnly and R10Wet(qx, qz)) then
                local s = (d - rr) * R10.coverPref
                if (not bs) or s < bs then bx, bz, bs = qx, qz, s end
            end
        end
    end
    return bx, bz
end

-- (H1) a unit H1 moved within R10.again; the units another rule may order now (not those)
local function R10Busy(u, tick)
    local p = u.R10
    return p ~= nil and tick - p.tick < R10.again
end

local function R10Free(units, tick)
    local out = {}
    for i = 1, table.getn(units) do
        if not R10Busy(units[i], tick) then table.insert(out, units[i]) end
    end
    return out
end

-- (H1) one unit of ours at a round: inside an uncovered reach, the move out
local function R10Unit(st, H, S, u, tick)
    local sn = u.ReforgedSnipe
    if sn and tick - sn.tick < R10.snipe and not sn.u.Dead then return end
    if u:IsUnitState('Upgrading') or u:IsUnitState('Enhancing') or u:IsUnitState('Attached') or u:IsUnitState('Teleporting') then return end
    local layer = u:GetCurrentLayer()
    if (not layer) or layer == 'Air' then return end
    local ux, _, uz = u:GetPositionXYZ()
    local list = S.dcells[R10Key(ux, uz)]
    local hits, key
    for j = 1, table.getn(list or {}) do
        local e = S.D[list[j]]
        local r = e.reach[layer]
        if r then
            local d = Dist(ux, uz, e.x, e.z)
            if d <= r[2] and d >= r[1] and not R10Covered(S, e) then
                if not hits then hits, key = {}, '' end
                table.insert(hits, e)
                key = key .. ' ' .. e.id
            end
        end
    end
    local p = u.R10
    if not hits then
        -- (out of it: in again later is a new danger)
        if p then p.out = true end
        return
    end
    H.inReach = H.inReach + 1
    if p and tick - p.tick < R10.again and p.key == key and not p.out then
        H.waits = H.waits + 1
        return
    end
    local id = u:GetUnitId()
    local landOnly = R10.landOnly[id]
    if landOnly == nil then
        local bp = u:GetBlueprint()
        landOnly = ((bp and bp.Physics and bp.Physics.MotionType) or 'RULEUMT_Land') == 'RULEUMT_Land'
        R10.landOnly[id] = landOnly
    end
    local px, pz = R10Escape(S, ux, uz, layer, landOnly, hits)
    if not px then
        if Dist(ux, uz, S.hx, S.hz) <= R10.home then
            H.stuck = H.stuck + 1
            return
        end
        px, pz = S.hx, S.hz
        H.home = H.home + 1
    end
    IssueClearCommands({ u })
    IssueMove({ u }, Ground(px, pz))
    u.ReforgedFocusId = nil
    u.R10 = { tick = tick, key = key }
    Tag1(st, u, S.tag or 'h1-out')
    H.orders = H.orders + 1
end

-- (H1) the rule, every R10.every ticks (the command's loop calls it with r10Hold); its line a minute
-- (round 11, N1, archive/ai-plans/round-11-plan.md, "Fight": `ships`, the one piece of H1 kept, the loop's call with
-- r11Navy and not r10Hold: the dangers their ships alone (R10Dangers), our land army alone (not the commander, whom the
-- keep and the push seat again at once), the tag 'n1-out', its own state (C.r11hold) and line 'Reforged navy army N:
-- hold ...'. Called without it, as before)
local function R10Hold(st, ships)
    local C = st.cmd
    local tick = GetGameTick()
    local H = C.r10
    if ships then H = C.r11hold end
    if not H then
        H = { tick = -9999, said = tick, rounds = 0, inReach = 0, orders = 0, home = 0, waits = 0, stuck = 0, dangers = 0, units = 0 }
        if ships then C.r11hold = H else C.r10 = H end
    end
    if tick - H.tick < R10.every then return end
    H.tick = tick
    H.rounds = H.rounds + 1
    local S = { hx = st.x, hz = st.z, w = st.mapW, h = st.mapH, tag = ships and 'n1-out' or nil }
    S.D, S.dcells = R10Dangers(C, tick, ships)
    H.dangers = table.getn(S.D)
    if S.D[1] then
        S.ours, S.ocells, S.defs = R10Ours(st)
        -- (our mobile units: the land army but its scouts, and the commander; in id order)
        local units = {}
        for _, u in (st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
            if not u.Dead and not u:BeenDestroyed() and u:GetFractionComplete() >= 1 then table.insert(units, u) end
        end
        local acu = st.acu
        if (not ships) and acu and not acu.Dead and not acu:BeenDestroyed() then table.insert(units, acu) end
        SortById(units)
        H.units = table.getn(units)
        for i = 1, H.units do R10Unit(st, H, S, units[i], tick) end
    end
    if tick - H.said >= R10.say then
        LOG(string.format((ships and 'Reforged navy army %d: hold, %d:%02d, the last minute: %d rounds, land units in the uncovered reach of their ships %d, moved out %d (of them home %d), the same danger within 3 s %d, no way out %d; now %d ships with reach, %d units'
            or 'Reforged hold army %d: %d:%02d, the last minute: %d rounds, units in uncovered reach %d, moved out %d (of them home %d), the same danger within 3 s %d, no way out %d; now %d dangers, %d units'),
            st.index, math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), H.rounds, H.inReach, H.orders, H.home,
            H.waits, H.stuck, H.dangers, H.units))
        H.said, H.rounds, H.inReach, H.orders, H.home, H.waits, H.stuck = tick, 0, 0, 0, 0, 0, 0
    end
end

-- (round 11, N1) the ships' hold, for the loop's guard (which passes st alone)
local function R11Ships(st)
    return R10Hold(st, true)
end

-- ---------------------------------------------------------------------------------------------------------------

function New(st)
    local C = {
        T = Threat.New(st.brain, st.mapW, st.mapH),
        squads = {}, nextId = 1, member = {}, banned = {},
        threatTick = -999, said = -9999,
        counts = { focus = 0, kite = 0, hurt = 0, broke = 0, jobs = 0 },
        foes = (categories.MOBILE * (categories.LAND + categories.NAVAL)) + (categories.STRUCTURE - categories.WALL),
    }
    -- (round 2: an enemy type's stats read when first seen, for the predictor)
    C.T.statsFn = function(u)
        local m, _, dps, range, speed, acc = UnitStats(u)
        return { mass = m, maxHp = math.max(1, u:GetMaxHealth()), dps = dps, range = range, speed = speed, acc = acc }
    end
    -- the rally point: by the forward guns, on the enemy's side of the base
    st.rx = st.x + (st.gx - st.x) * 2.5
    st.rz = st.z + (st.gz - st.z) * 2.5
    st.rx = math.max(12, math.min(st.mapW - 12, st.rx))
    st.rz = math.max(12, math.min(st.mapH - 12, st.rz))
    return C
end

-- our land army that can take a job: finished, fighting, not hurt, in id order
local function Army(st, C)
    local tick = GetGameTick()
    local out = {}
    local hurt = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        -- (round 15 S: the duel group's units (eco/siege.lua, r15Siege) are not the body's)
        if not u.Dead and not u:BeenDestroyed() and u:GetFractionComplete() == 1 and W(u).ground and not EntityCategoryContains(categories.SCOUT, u) and not u.ReforgedGuard and not u.R15Duel and not u.R20Away then   -- (round 20: R20Away 'eyes', 'guard', 'hurt')
            if u.ReforgedHurt then
                -- (mended, or a minute and a half at the rally point: back in the army either way)
                if u:GetHealth() / math.max(1, u:GetMaxHealth()) >= Param(st, 'returnHp') or tick - u.ReforgedHurt > 900 then
                    u.ReforgedHurt = nil
                    u.ReforgedMenders = nil
                end
            end
            if u.ReforgedHurt then table.insert(hurt, u) else table.insert(out, u) end
        end
    end
    -- (bp12: the land scouts that are not pickets and the mobile shields go with the army, as M28's: in the arena its
    -- mix with its scouts traded 1.03 on average, without them 0.54)
    if st.L.bpMix then
        for _, u in (st.brain:GetListOfUnits(categories.LAND * categories.MOBILE * (categories.SCOUT + categories.SHIELD) - categories.ENGINEER - categories.COMMAND, false) or {}) do
            if not u.Dead and not u:BeenDestroyed() and u:GetFractionComplete() == 1 and (u.ReforgedArmyScout or not EntityCategoryContains(categories.SCOUT, u)) and not u.R15Duel and not u.R20Away then
                local dup = false
                if EntityCategoryContains(categories.SHIELD, u) and W(u).ground and not EntityCategoryContains(categories.SCOUT, u) then dup = true end
                if not dup then table.insert(out, u) end
            end
        end
    end
    SortById(out)
    SortById(hurt)
    C.hurt = hurt
    return out
end

-- the hurt at the rally point are mended by engineers near it: two each, six engineers at most, taken off reclaim or
-- nothing (the economy's own loop gives them their work again once the repair is done)
local function Mend(st, C)
    local tick = GetGameTick()
    local busy = 0
    for _, e in st.engineers do
        local job = e.ReforgedJob
        if not e.Dead and job and job.kind == 'repair' and job.mend then busy = busy + 1 end
    end
    for _, u in (C.hurt or {}) do
        if busy >= 6 then return end
        local x, _, z = u:GetPositionXYZ()
        if Dist(x, z, st.rx, st.rz) < 45 and (u.ReforgedMenders or 0) < 2 then
            local best, bestD
            for _, e in st.engineers do
                local job = e.ReforgedJob
                if not e.Dead and not e:BeenDestroyed() and e:GetFractionComplete() == 1 and
                    ((not job) or job.kind == 'reclaim' or job.kind == 'wait' or e:IsIdleState()) then
                    local ex, _, ez = e:GetPositionXYZ()
                    local d = Dist(ex, ez, x, z)
                    if d < 120 and (not bestD or d < bestD or (d == bestD and Id(e) < Id(best))) then best, bestD = e, d end
                end
            end
            if not best then return end
            IssueClearCommands({ best })
            IssueRepair({ best }, u)
            Tag1(st, best, 'mend')
            best.ReforgedJob = { kind = 'repair', tick = tick, mend = true }
            u.ReforgedMenders = (u.ReforgedMenders or 0) + 1
            busy = busy + 1
        end
    end
end

-- what of ours stands where: { {x, z, v}, ... }
local function Assets(st)
    local out = {}
    local function add(list, worth)
        for _, u in (list or {}) do
            if not u.Dead and not u:BeenDestroyed() then
                local x, _, z = u:GetPositionXYZ()
                table.insert(out, { x = x, z = z, v = worth(u) })
            end
        end
    end
    add(st.mexes, function(u) return math.max(100, Mass(u)) end)
    add(st.factories, function(u) return 300 + Mass(u) end)
    add(st.engineers, function(u) return 60 end)
    add(st.brain:GetListOfUnits(categories.STRUCTURE * (categories.ENERGYPRODUCTION + categories.DEFENSE), false), function(u) return Mass(u) end)
    if st.acu and not st.acu.Dead then add({ st.acu }, function() return 3000 end) end
    return out
end

local function Odds(st, S, need)
    if need <= 1 then return 1 end
    if S <= 0 then return 0 end
    return 1 / (1 + math.pow(need * Param(st, 'margin') / S, Param(st, 'steep')))
end

-- the strength a job wants for the odds asked: S with Odds(S, need) = minOdds
local function Wanted(st, need)
    local p = Param(st, 'minOdds')
    local k = math.pow(1 / p - 1, 1 / Param(st, 'steep'))
    return math.max(Param(st, 'minSquad'), need * Param(st, 'margin') / math.max(0.05, k))
end

-- how far into the enemy's side a place lies: 0 on ours, 1 at their start
local function Depth(st, x, z)
    local home = Dist(x, z, st.x, st.z)
    local theirs
    for _, e in st.enemies do
        local d = Dist(x, z, e.x, e.z)
        if not theirs or d < theirs then theirs = d end
    end
    if not theirs then return 0 end
    local f = home / math.max(1, home + theirs)
    return math.max(0, math.min(1, (f - 0.4) / 0.6))
end

-- every job there is now, scored
local function Jobs(st, C, ourTotal)
    local T = C.T
    local jobs = {}
    local assets = Assets(st)
    -- their whole army, as far as we can tell: what the map holds now, the most it ever held, or ours times parity,
    -- whichever is more (an army seen once and then out of sight is still there somewhere: raids of six tanks across
    -- the map, sent while "the unseen army" read 0, all died)
    local seenArmy = 0
    for _, c in Threat.Cells(T, 'land', 0) do seenArmy = seenArmy + c.v end
    C.peakSeen = math.max(C.peakSeen or 0, seenArmy)
    local whole = math.max(seenArmy, C.peakSeen, ourTotal * Param(st, 'parity'))
    local unseen = whole * Param(st, 'deepShare')
    C.unseen = whole
    local defended = {}
    -- defend
    for _, c in Threat.Cells(T, 'land', 30) do
        local ours = 0
        for _, a in assets do
            if Dist(a.x, a.z, c.x, c.z) < 70 then ours = ours + a.v end
        end
        local home = Dist(c.x, c.z, st.x, st.z)
        if ours > 0 or home < 160 then
            defended[c.i] = true
            local need = Threat.Sum(T, { 'land', 'guns' }, c.x, c.z, 48)
            table.insert(jobs, { kind = 'defend', key = 'd' .. c.i, x = c.x, z = c.z, need = need,
                value = ours * Param(st, 'defendWeight') + (home < 160 and Param(st, 'homeValue') or 0) })
        end
    end
    -- attack their economy, and engage their armies on their side
    local function far(kind, c, value)
        local depth = Depth(st, c.x, c.z)
        local need = Threat.Sum(T, { 'land', 'guns' }, c.x, c.z, 60)
            + 0.5 * Threat.Along(T, { 'land', 'guns' }, st.rx, st.rz, c.x, c.z, 40)
            + unseen * depth
        table.insert(jobs, { kind = kind, key = string.sub(kind, 1, 1) .. c.i, x = c.x, z = c.z, need = need, value = value })
    end
    for _, c in Threat.Cells(T, 'eco', 0) do
        if not defended[c.i] then far('attack', c, Threat.Sum(T, 'eco', c.x, c.z, 40)) end
    end
    for _, c in Threat.Cells(T, 'land', 200) do
        if not defended[c.i] then far('engage', c, c.v * Param(st, 'armyValue')) end
    end
    -- the scores, at the strength each would be sent with
    local tick = GetGameTick()
    local kept = {}
    for _, j in jobs do
        if not (C.banned[j.key] and C.banned[j.key] > tick) then
            j.send = Wanted(st, j.need)
            local p = Odds(st, j.send, j.need)
            local d = Dist(st.rx, st.rz, j.x, j.z)
            j.score = j.value * p / (1 + d / Param(st, 'travel')) - (1 - p) * j.send * Param(st, 'risk')
            if j.score > 0 then table.insert(kept, j) end
        end
    end
    -- the best worth per strength sent first
    table.sort(kept, function(a, b)
        local ra, rb = a.score / a.send, b.score / b.send
        if ra ~= rb then return ra > rb end
        return a.key < b.key
    end)
    return kept
end

local function Order(sq, x, z, tick, st)
    sq.tx, sq.tz, sq.issued = x, z, tick
    IssueClearCommands(sq.units)
    IssueAggressiveMove(sq.units, Ground(x, z))
    for _, u in sq.units do u.ReforgedFocusId = nil end
    Tag(st, sq.units, 'job-' .. ((sq.job and sq.job.kind) or 'way'))
end

-- ---------------------------------------------------------------------------------------------------------------
-- Think v2 (round 2, plan step 4, 2026-12-02; the levels with `commandV2`): one army, its fights chosen by
-- the battle predictor (ReforgedFast.Battle, sim/reforged_ai.cpp). The squads of "the fewest units that give the
-- odds" fought in pieces: in the arena twelve tanks under the old command lost 590 mass for 648 killed where plain
-- attack-move lost 377; in the games we traded 0.17 holding half to three quarters of M28's army mass.
--   The enemy's groups: its land units seen in the last 30 s, joined cell to cell (8 neighbours), in index order.
--   Our body: every land unit of the army moves as one. New units wait at the rally point and join in blocks of
--     1,000 mass, or at once when the body is home.
--   The options, each foretold by the predictor at every thought: hold at the strongpoint (the rally point, by the
--     guns: the guns and the commander there count for us), meet a group where it is, strike a cell of their
--     economy (its defenders, their guns there and the part of their army not seen, as far in as it lies).
--     Score: what they lose - 1.2 x what we lose + what is saved or destroyed.
--   Rules: a group within 160 of home is met by everything; elsewhere the body leaves only for a foretold win (it
--     outlasts them) at an exchange of 1.3 or better; it changes its option only for one 20% better.

local Fight   -- (defined below, with the orders to units)

local kV2 = { exchange = 1.3, switch = 1.2, home = 160, block = 1000, lossWeight = 1.2, seconds = 120, near = 60 }

local function Fast() return rawget(_G, 'ReforgedFast') end

-- the enemy's land groups, from the threat map's memory
local function EnemyGroups(st, C)
    local T = C.T
    local tick = GetGameTick()
    local byCell, cells = {}, {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.land and m.stats and m.mobile and not m.naval and tick - m.tick <= 300 then
            local i = Threat.CellIndex(T, m.x, m.z)
            if not byCell[i] then
                byCell[i] = {}
                table.insert(cells, i)
            end
            table.insert(byCell[i], m)
        end
    end
    table.sort(cells)
    local owner, groups = {}, {}
    for _, i in cells do
        if not owner[i] then
            local g = { members = {}, mass = 0, sx = 0, sz = 0 }
            owner[i] = g
            local stack = { i }
            while stack[1] do
                local c = table.remove(stack)
                for _, m in byCell[c] do
                    table.insert(g.members, m)
                    local w = m.stats.mass * (m.hp or 1)
                    g.mass = g.mass + w
                    g.sx, g.sz = g.sx + m.x * w, g.sz + m.z * w
                end
                local k = math.mod(c - 1, T.nz)
                local ci = (c - 1 - k) / T.nz
                for di = -1, 1 do
                    for dk = -1, 1 do
                        local ni, nk = ci + di, k + dk
                        if ni >= 0 and ni < T.nx and nk >= 0 and nk < T.nz then
                            local n = ni * T.nz + nk + 1
                            if byCell[n] and not owner[n] then
                                owner[n] = g
                                table.insert(stack, n)
                            end
                        end
                    end
                end
            end
            -- [r17-perf] (round 17 fix 4: each member's tostring made once, the same comparisons)
            local key = {}
            for _, m in g.members do key[m] = tostring(m.id) end
            table.sort(g.members, function(a, b) return key[a] < key[b] end)
            g.x, g.z = g.sx / math.max(1, g.mass), g.sz / math.max(1, g.mass)
            g.key = 'g' .. tostring(g.members[1] and g.members[1].id or i)
            table.insert(groups, g)
        end
    end
    return groups
end

-- a force for the predictor from remembered enemy units (their stats from first sight, the health last seen)
local function MemForce(list, out)
    out = out or {}
    -- [r17-perf] (round 17 fix 4: in place, the size once, as Force)
    local n0 = table.getn(out)
    local n = n0
    for _, m in list do
        local s = m.stats
        out[n + 1], out[n + 2], out[n + 3], out[n + 4], out[n + 5], out[n + 6] = s.mass, s.maxHp * (m.hp or 1), s.dps, s.range, s.speed, s.acc
        n = n + 6
    end
    if n > n0 then table.setn(out, n) end
    return out
end

-- what of theirs stands near a place: their guns remembered there, and their land units of the last 30 s
local function Defenders(st, C, x, z, r)
    local T = C.T
    local tick = GetGameTick()
    -- (the candidates, in the memory's order, picked once a thought: the scan of every remembered unit for each cell
    -- was 23 s of a 31-minute game, most of the memory being their economy's buildings)
    if C.defTick ~= tick then
        local list = {}
        for _, id in T.order do
            local m = T.mem[id]
            if m.stats and (m.guns or (m.land and m.mobile and tick - m.tick <= 300)) then table.insert(list, m) end
        end
        C.defList, C.defTick = list, tick
    end
    local out = {}
    for _, m in C.defList do
        if Dist(m.x, m.z, x, z) < r then table.insert(out, m) end
    end
    return out
end

-- our statics and the commander near a place, as a force
local function OurStatics(st, x, z, r, out)
    for _, u in (st.brain:GetUnitsAroundPoint(categories.STRUCTURE * categories.DEFENSE * (categories.DIRECTFIRE + categories.INDIRECTFIRE), Ground(x, z), r, 'Ally') or {}) do
        if not u.Dead and u:GetFractionComplete() == 1 and u:GetArmy() == st.brain:GetArmyIndex() then
            local m, hp, dps, range, speed, acc = UnitStats(u)
            table.insert(out, m) table.insert(out, hp) table.insert(out, dps) table.insert(out, range) table.insert(out, 0) table.insert(out, acc)
        end
    end
    if st.acu and not st.acu.Dead and not st.acu:BeenDestroyed() then
        local ax, _, az = st.acu:GetPositionXYZ()
        if Dist(ax, az, x, z) < r then
            local m, hp, dps, range, speed, acc = UnitStats(st.acu)
            table.insert(out, m) table.insert(out, hp) table.insert(out, dps) table.insert(out, range) table.insert(out, speed) table.insert(out, acc)
        end
    end
    return out
end

-- a share of the army not seen, as plain tanks of 54 mass, for a strike deep in
local function Unseen(mass, out)
    -- [r17-perf] (round 17 fix 4: in place, the size once, as Force)
    local n0 = table.getn(out)
    local n = n0
    for i = 1, math.floor(mass / 54) do
        out[n + 1], out[n + 2], out[n + 3], out[n + 4], out[n + 5], out[n + 6] = 54, 300, 10, 20, 3, 1
        n = n + 6
    end
    if n > n0 then table.setn(out, n) end
    return out
end

local function Copy(t)
    local o = {}
    for i, v in t do o[i] = v end
    return o
end

-- (round 45, r45Join; off) the body as one group. Above, a unit joins the moment the middle of the body is within 80 of the gathering
-- point, and then goes to the fight alone; the middle is the mean of all, those on the road too, and the forecast counts them as there.
-- Measured 2026-12-31 on SCMP_012, 013 and 016 against M28AI, 97 fights to 9:00: 1,313 mass of ours foretold lost, 18,986 lost;
-- 59 % of the fighting units lost on SCMP_012 from 5:00 to 8:00 died alone or in pairs among more. Here: the core is where most of the
-- body's mass stands together; who is far behind it goes back to the gathering point; those gathered go out together once they are a
-- share of the body, or join when the body is home
J45 = { most = 90, near = 28, far = 55, home = 45, least = 110, share = 0.3, road = 400 }
local function Num45(st, k) return st.L['r45_' .. k] or J45[k] end

function Join45(st, C, army)
    local tick = GetGameTick()
    local pos, body, waiting = {}, {}, {}
    for i, u in army do
        local x, _, z = u:GetPositionXYZ()
        pos[i] = { x = x, z = z, m = Worth(u), u = u, on = C.inBody[Id(u)] and true or false }
    end
    -- the core: the member with the most mass of the body round it, then the middle of those
    local near, best, bm = Num45(st, 'near'), nil, 0
    for _, p in pos do
        if p.on then
            local m = 0
            for _, q in pos do if q.on and Dist(p.x, p.z, q.x, q.z) <= near then m = m + q.m end end
            if m > bm then best, bm = p, m end
        end
    end
    local cx, cz, cm, all = nil, nil, 0, 0
    if best then
        local x, z = 0, 0
        for _, q in pos do
            if q.on then
                all = all + q.m
                if Dist(best.x, best.z, q.x, q.z) <= near then x, z, cm = x + q.x * q.m, z + q.z * q.m, cm + q.m end
            end
        end
        cx, cz = x / cm, z / cm
    end
    local hx, hz = st.rx, st.rz
    local home = (not cx) or Dist(cx, cz, hx, hz) < Num45(st, 'home')
    local far, coreHome = Num45(st, 'far'), cx and Dist(cx, cz, hx, hz) or 0
    local gathered, wm = {}, 0
    for _, p in pos do
        local id = Id(p.u)
        if p.on then
            local late = (not home) and Dist(p.x, p.z, cx, cz) > far and Dist(p.x, p.z, hx, hz) < coreHome
                and tick - (p.u.Join45 or -9999) > Num45(st, 'road')
            if late then
                C.inBody[id] = nil
                table.insert(waiting, p.u)
                IssueClearCommands({ p.u })
                IssueMove({ p.u }, Ground(hx, hz))
                C.late45 = (C.late45 or 0) + 1
            else
                table.insert(body, p.u)
            end
        elseif home and (not cx or Dist(p.x, p.z, cx, cz) <= far or Dist(p.x, p.z, hx, hz) <= far) then
            C.inBody[id] = true
            p.u.ReforgedJoin = true
            table.insert(body, p.u)
        else
            table.insert(waiting, p.u)
            if Dist(p.x, p.z, hx, hz) <= 30 then
                table.insert(gathered, p.u)
                wm = wm + p.m
            end
        end
    end
    if not home and gathered[1] and wm >= math.max(Num45(st, 'least'), Num45(st, 'share') * all) then
        local go = {}
        for _, u in gathered do
            go[Id(u)] = true
            C.inBody[Id(u)] = true
            u.ReforgedJoin = true
            u.Join45 = tick
            table.insert(body, u)
        end
        local left = {}
        for _, u in waiting do if not go[Id(u)] then table.insert(left, u) end end
        waiting = left
        C.groups45 = (C.groups45 or 0) + 1
        LOG(string.format('Reforged join army %d: %d:%02d %d units go out together (%.0f mass) to the body of %.0f, %.0f away; sent back so far %d',
            st.index, math.floor(tick / 600), math.floor(math.mod(tick, 600) / 10), table.getn(gathered), wm, all, Dist(cx, cz, hx, hz), C.late45 or 0))
    end
    SortById(body)
    -- (those at the core: what the forecast counts)
    local there = {}
    if cx then
        for _, u in body do
            local x, _, z = u:GetPositionXYZ()
            if Dist(x, z, cx, cz) <= far then table.insert(there, u) end
        end
    end
    C.core45 = there[1] and { x = cx, z = cz, units = there } or nil
    local alive = {}
    for _, u in army do alive[Id(u)] = true end
    for id in C.inBody do if not alive[id] then C.inBody[id] = nil end end
    return body, waiting
end

-- the body: the units that move as one; the others wait at the rally point
local function Body(st, C, army)
    if C.push and C.push.on then return Campaign.Split(st, C, army) end   -- (round 19, r19Push)
    if st.front and st.front.own then return import('/moho64ui/reforged/fortress.lua').Split(st, C, army) end   -- (round 20, r20Hold)
    C.inBody = C.inBody or {}
    if st.L.r45Join and table.getn(army) <= J45.most then return Join45(st, C, army) end
    C.core45 = nil
    local body, waiting, waitMass = {}, {}, 0
    for _, u in army do
        if C.inBody[Id(u)] then table.insert(body, u) else
            table.insert(waiting, u)
            waitMass = waitMass + Worth(u)
        end
    end
    local bx, bz = Centre(body)
    local home = (not body[1]) or Dist(bx, bz, st.rx, st.rz) < 80
    local block = kV2.block
    -- (round 9, F3: blocks of 15% of the army, 300 to 1,000 mass: no more than that waits at the keep)
    if st.L.r9Front then
        local bm = 0
        for _, u in body do bm = bm + Worth(u) end
        block = math.max(R9.block, math.min(kV2.block, R9.guard * (bm + waitMass)))
    end
    if home or waitMass >= block then
        for _, u in waiting do
            C.inBody[Id(u)] = true
            table.insert(body, u)
            u.ReforgedJoin = true
        end
        waiting = {}
        SortById(body)
    end
    -- (the units gone from the army are forgotten)
    local alive = {}
    for _, u in army do alive[Id(u)] = true end
    for id in C.inBody do if not alive[id] then C.inBody[id] = nil end end
    return body, waiting
end

-- (round 41, r41Shell; off) is the body shelled by what it cannot hit? The rule above asks whether anything of theirs is within the longest
-- reach in the body: with one missile launcher or tier-3 gun along there always is, and from about 14:00 on it never spoke again
-- (SCMP_009, five games: 0 a minute from 14:00 to 30:00, 20,000 mass standing at one place, 3,500 to 13,000 lost a minute to artillery,
-- launchers and ships). Here each unit that was hurt is asked for itself: is something of theirs within its own reach? Twelve of them
-- at most, spread over the list. Second: the reach half of the body has, for the gun to go for
R41S = { part = 0.015, sample = 12 }
function Shelled41(st, C, body, was, now, before)
    local hurt, ranges = {}, {}
    for _, u in body do
        local id = Id(u)
        local loss = (was[id] or 0) - (now[id] or 0)
        if loss > 0 then table.insert(hurt, { u = u, loss = loss }) end
        table.insert(ranges, W(u).range)
    end
    table.sort(ranges)
    local reach = ranges[math.max(1, math.ceil(table.getn(ranges) / 2))] or 20
    -- (those that died in between: hurt by the same)
    local alive = {}
    for _, u in body do alive[Id(u)] = true end
    local dead = 0
    for id, hp in was do if not alive[id] then dead = dead + hp end end
    local n = table.getn(hurt)
    local step = math.max(1, math.floor(n / R41S.sample))
    local all, free = 0, 0
    for i = 1, n, step do
        local h = hurt[i]
        all = all + h.loss
        local x, _, z = h.u:GetPositionXYZ()
        local seen = false
        for _, f in (st.brain:GetUnitsAroundPoint(C.foes, Ground(x, z), W(h.u).range + 3, 'Enemy') or {}) do
            if not f.Dead and W(f).ground and W(f).dps > 0 then seen = true break end
        end
        if not seen then free = free + h.loss end
    end
    local sum = dead
    for _, h in hurt do sum = sum + h.loss end
    local part = all > 0 and free / all or 0
    if part >= 0.6 and sum / before > (st.L.r41_part or R41S.part) then
        C.counts.shell41 = (C.counts.shell41 or 0) + 1
        if not C.said41 then
            C.said41 = true
            LOG(string.format('Reforged r41 army %d: %d:%02d first shelled: %.0f%% of its health in five seconds, %.0f%% of it from out of reach', st.index,
                math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), 100 * sum / before, 100 * part))
        end
        return true, reach
    end
    return false, reach
end

local function Predict(ours, theirs, advancing, gap, kite)
    local fast = Fast()
    if not (fast and fast.Battle) then return 0, 0, 0, 0 end
    return fast.Battle(ours, theirs, advancing, gap, kV2.seconds, kite)
end

-- ---------------------------------------------------------------------------------------------------------------
-- Round 12, P3 (archive/ai-plans/round-12-plan.md, "P3", 2026-12-04; the level flag r12Army, from 8:00). With the new
-- opening we hold parity at 8:00 and by 11:00 M28 has 2.4 times our army: from 11:00 to 13:00 we lost 9,250, to its
-- commander (44 units), its tier-2 tanks, its tier-1 point defence and tanks; the army walked into its commander and
-- defences. The army's job from 8:00 is our half, not their base:
--   targets   what of theirs we have seen on our half: extractors, factories, power, engineers, small groups (a
--             cluster within 40 of a target counts with it), by worth over distance; the target held is kept unless
--             another scores 1.5 times more
--   the gate  the engine's fight simulator (shadow.lua GateRecs: kinds from the blueprints, their commander with its
--             overcharge and upgrades, point defence standing) foretells ours (moved up to 50 short of the place)
--             against everything of theirs remembered within 60 of it and every commander, gun building and main
--             group whose reach the way there crosses. With one of those in it the margin must be +20% (R12.need),
--             else not below 0. ((ours left - theirs left) / both sides' mass)
--   their main group (their largest seen group, 400 mass or more) coming (within 230 of home, about the half line, or
--             110 of the body): met at +20% or better; under 0 the body falls back on the home hold (30 out from
--             home, where our commander is kept); between, it is left alone
--   no target the guard point: the middle of our engineers working on our half more than 80 from home (3 or more;
--             else 30% of the way to their start; never past 40%), out of every commander's, gun's and main group's
--             reach (stepped back towards the home hold)
--   also      the keep's launcher charge and the shelled charge pass the gate or are dropped; the snipe at their
--             commander (MicroV2) needs the gate's +20%; new units gather at the home hold
-- Everything read is the threat map's memory (fair: what was seen) and our own units; lists in the memory's order.
-- Off (the flag, or before 8:00): nothing of this runs.
R12 = {
    from = 4800, every = 20, seconds = 45, big = 120, closeTo = 50, defR = 60, maxRuns = 3, maxLook = 6,
    need = 0.2, needPlain = 0.0, back = 0.0,
    acuMemory = 300, acuPad = 10, pdPad = 8, pdMaxRange = 100, groupPad = 10, mainMin = 400,
    comeHome = 230, comeBody = 110, homeOut = 30, guardShare = 0.3, guardMax = 0.4, halfPad = 30, engFar = 80,
    engMemory = 100, groupMin = 30, travel = 300, keepBetter = 1.5, said = 600, sayChange = 50, mainJoin = 80,
    raidFar = 150, raidMax = 8, raidMass = 700, raidMinBody = 24, raidEvery = 50, raidSpeed = 2.5,
    lookHome = 120, lookAgain = 1800, lookJoin = 40, lookMax = 6, lookThere = 20, lookTime = 2400, pathShort = 8,
    keepMeet = 0.05, leaveBack = 0.3, backHold = 300, stuck = 600, stuckGain = 30, noPathTicks = 100, noPathMove = 5,
    farGun = 60, farGunValue = 3000,
}
local R12Cats = {}

-- (round 19, r19Early: from 2:30 on. Against M28 on 007, 012 and 016 nearly every land unit lost before 8:00 was alone or with one
-- or two others against three to thirteen, 2026-12-28; from 8:00 these games were lost already)
R12Early = 1500
function R12From(st)
    return st.L.r19Early and R12Early or R12.from
end

-- what a type is to the army: 'mex', 'factory', 'power', 'eng' or false (read off its blueprint once)
local function R12Kind(uid)
    local k = R12Cats[uid]
    if k ~= nil then return k end
    local bp = __blueprints[uid]
    local c = {}
    for _, name in ((bp and bp.Categories) or {}) do c[name] = true end
    k = false
    if c.STRUCTURE and c.MASSEXTRACTION then k = 'mex'
    elseif c.STRUCTURE and c.FACTORY then k = 'factory'
    elseif c.STRUCTURE and c.ENERGYPRODUCTION then k = 'power'
    elseif c.MOBILE and c.ENGINEER and not c.COMMAND then k = 'eng' end
    R12Cats[uid] = k
    return k
end

-- the nearest enemy start, and how far it is
local function R12Start(st)
    local ex, ez, best
    for _, e in st.enemies do
        local d = Dist(e.x, e.z, st.x, st.z)
        if (not best) or d < best then ex, ez, best = e.x, e.z, d end
    end
    if not ex then return st.x + 1, st.z, 1 end
    return ex, ez, math.max(1, best)
end

-- on our half: nearer home than their start by R12.halfPad
local function R12Half(st, x, z)
    local ex, ez = R12Start(st)
    return Dist(x, z, st.x, st.z) + R12.halfPad < Dist(x, z, ex, ez)
end

-- the home hold: R12.homeOut from home towards their start
function R12Home(st)
    local ex, ez, d = R12Start(st)
    return st.x + (ex - st.x) / d * R12.homeOut, st.z + (ez - st.z) / d * R12.homeOut
end

-- a remembered unit as the simulator's record (its health as last seen, its commander's upgrades as last seen)
local function R12Rec(m)
    local s = m.stats
    if not m.r14army and m.unit then
        local ok, a = pcall(m.unit.GetArmy, m.unit)
        if ok then m.r14army = a end
    end
    return { uid = m.uid, x = m.x, z = m.z, hp = ((s and s.maxHp) or 1) * (m.hp or 1), enh = m.r12enh, kite = (m.mobile and not m.command) or nil,
        stance = (not m.mobile and 'hold') or (m.command and 'attack') or 'kite', army = m.r14army }
end

-- their commanders (seen in the last 30 s), gun buildings (reach up to 100; the missile buildings are not a fight's)
-- and main group, from the memory
local function R12Dangers(st, C, groups, tick)
    local T = C.T
    local D = { acu = {}, pd = {} }
    for _, id in T.order do
        local m = T.mem[id]
        local s = m.stats
        if s and s.dps > 0 and m.uid and not m.naval then
            if m.command and tick - m.tick <= R12.acuMemory then
                if m.tick == T.tick and m.unit and not m.unit.Dead and ((not m.r12enhTick) or tick - m.r12enhTick >= 50) then
                    local ok, e = pcall(Shadow.Upgrades, m.unit)
                    if ok then m.r12enh = e end
                    m.r12enhTick = tick
                end
                local reach = s.range
                local enh = ((__blueprints[m.uid] or {}).Enhancements) or {}
                for name in (m.r12enh or {}) do
                    local e = enh[name]
                    if e and (e.NewMaxRadius or 0) > reach then reach = e.NewMaxRadius end
                end
                table.insert(D.acu, { m = m, r = reach + R12.acuPad })
            elseif m.guns and not m.mobile and s.range <= R12.pdMaxRange then
                table.insert(D.pd, { m = m, r = s.range + R12.pdPad })
            end
        end
    end
    -- (their main group: the largest and every group within R12.mainJoin of it, as one; its key 'main', so that the body
    -- does not turn between two halves of one army: game B of the first run met g120 and g101 by turns every 5 s)
    local first
    for _, g in groups do
        if g.mass >= R12.mainMin then
            first = g
            break
        end
    end
    if first then
        local main = { members = {}, mass = 0, key = 'main', parts = {} }
        local sx, sz = 0, 0
        for _, g in groups do
            if g == first or Dist(g.x, g.z, first.x, first.z) <= R12.mainJoin then
                table.insert(main.parts, g)
                for _, m in g.members do table.insert(main.members, m) end
                main.mass = main.mass + g.mass
                sx, sz = sx + g.x * g.mass, sz + g.z * g.mass
            end
        end
        main.x, main.z = sx / math.max(1, main.mass), sz / math.max(1, main.mass)
        D.main = main
        D.mainSet = {}
        for _, m in main.members do D.mainSet[m] = true end
    end
    return D
end

-- the dangers whose reach covers (x, z), added to out (have: those in it already); gives back how many were added
local function R12Reach(D, x, z, out, have)
    local n = 0
    for _, a in D.acu do
        if not have[a.m] and Dist(a.m.x, a.m.z, x, z) <= a.r then
            have[a.m] = true
            table.insert(out, a.m)
            n = n + 1
        end
    end
    for _, p in D.pd do
        if not have[p.m] and Dist(p.m.x, p.m.z, x, z) <= p.r then
            have[p.m] = true
            table.insert(out, p.m)
            n = n + 1
        end
    end
    local g = D.main
    if g and not have[g] then
        for _, m in g.members do
            if Dist(m.x, m.z, x, z) <= (m.stats.range or 0) + R12.groupPad then
                have[g] = true
                for _, mm in g.members do
                    if not have[mm] then
                        have[mm] = true
                        table.insert(out, mm)
                        n = n + 1
                    end
                end
                break
            end
        end
    end
    return n
end

-- (round 13, B, P2: st.L.r13Spend) the body's hold point with no target: the richest unreclaimed field on our side
-- (eco/reclaim.lua's zone sums: the mass of our side's cells, R13Hold.minMass at least, at its mass centre) that is on
-- our half, within R12.guardMax of the way to their start and in nobody's reach (R12Reach: their commanders, guns and
-- main group), so that our reclaimers work under the body; nil: none
-- (C2's mix table: every held body lost to their artillery and missiles, so the body keeps moving: round the field's
-- centre on a ring of R13Hold.orbit, a sixth of the way on every R13Hold.orbitTicks, each place in nobody's reach)
R13Hold = { minMass = 150, orbit = 25, orbitTicks = 150 }
R13Ring = { { 1, 0 }, { 0.5, 0.866 }, { -0.5, 0.866 }, { -1, 0 }, { -0.5, -0.866 }, { 0.5, -0.866 } }
local function R13Field(st, D)
    local R = st.eco and st.eco.reclaim
    local zones = st.eco and st.eco.zones
    if not (R and R.zs and zones) then return nil end
    local _, _, d0 = R12Start(st)
    local most = d0 * R12.guardMax
    local bx, bz, bm
    for i = 1, table.getn(zones) do
        local z = zones[i]
        local zs = z and z.id and R.zs[z.id]
        local m = zs and zs.oMass
        if m and m >= R13Hold.minMass and (zs.mass or 0) > 1 then
            local x, zz = zs.sx / zs.mass, zs.sz / zs.mass
            if Dist(x, zz, st.x, st.z) <= most and R12Half(st, x, zz) and R12Reach(D, x, zz, {}, {}) == 0 then
                if not bm or m > bm then bx, bz, bm = x, zz, m end
            end
        end
    end
    if not bx then return nil end
    local k = math.mod(math.floor((st.tick or 0) / R13Hold.orbitTicks), 6)
    for j = 0, 5 do
        local v = R13Ring[math.mod(k + j, 6) + 1]
        local x, zz = bx + v[1] * R13Hold.orbit, bz + v[2] * R13Hold.orbit
        if R12Reach(D, x, zz, {}, {}) == 0 then return x, zz end
    end
    return bx, bz
end

-- the guard point (see the block's head)
local function R12Guard(st, D, hx, hz)
    local ex, ez, d0 = R12Start(st)
    -- (round 13, B: the richest field the body can cover)
    if st.L.r13Spend then
        local fx, fz = R13Field(st, D)
        if fx then return fx, fz end
    end
    local sx, sz, n = 0, 0, 0
    local far = {}
    for _, e in st.engineers do
        if not e.Dead and not e:BeenDestroyed() then
            local x, _, z = e:GetPositionXYZ()
            if Dist(x, z, st.x, st.z) > R12.engFar and R12Half(st, x, z) and not (st.front and import('/moho64ui/reforged/eco/front.lua').Crew(e)) then
                sx, sz, n = sx + x, sz + z, n + 1
                table.insert(far, { x = x, z = z })
            end
        end
    end
    local gx, gz
    -- (round 19, r19Early: with our commander at the front the army holds the middle)
    local share, mostShare = R12.guardShare, R12.guardMax
    if st.L.r19Early and st.L.r19Front ~= false then
        local a, b = Early.Shares(st)
        if a then share, mostShare = a, b end
    end
    if n >= 3 then
        -- (the far engineer nearest their middle: a place one stands on, not the water between two flanks)
        local mx, mz, bestD = sx / n, sz / n, nil
        for _, p in far do
            local d = Dist(p.x, p.z, mx, mz)
            if (not bestD) or d < bestD then gx, gz, bestD = p.x, p.z, d end
        end
    else
        gx, gz = st.x + (ex - st.x) * share, st.z + (ez - st.z) * share
    end
    local gd = Dist(gx, gz, st.x, st.z)
    local most = d0 * mostShare
    if gd > most then gx, gz = st.x + (gx - st.x) / gd * most, st.z + (gz - st.z) / gd * most end
    for i = 1, 12 do
        if R12Reach(D, gx, gz, {}, {}) == 0 then return gx, gz end
        local dx, dz = hx - gx, hz - gz
        local d = math.sqrt(dx * dx + dz * dz)
        if d < 20 then return hx, hz end
        gx, gz = gx + dx / d * 20, gz + dz / d * 20
    end
    return hx, hz
end

-- the gate for a place (cached for R12.every ticks by key): margin, need; nil when not foretold this thought
-- ---------------------------------------------------------------------------------------------------------------
-- Round 14 F2 (archive/ai-plans/round-14-plan.md, "F2. How the army takes fights", 2026-12-04; the level flag r14Army,
-- on r12Army and r13Def). We build about as much army as M28 holds and lose 7 to 12 mass per mass killed; C2's table:
-- held still, 24 of 24 fights lost, in the open T2 wins, against kiting everything loses. So:
--   avoid      the default: the body stands inside our defence ring (r13Def's ring at 45, posts), at the first point
--              out of the reach (and R14.reachPad) of every armed enemy remembered (units seen in the last 30 s,
--              buildings of reach up to 100): the home hold, else rings of 20, 35, 50 round home; never holding still
--              in reach of what it is not fighting
--   meet       by attack-move, only at +20% on the model with their mobile units kiting (records' stance 'kite'),
--              the current model taken R14.bias too good for us (round 14's review): their main group once inside our
--              ring (R14.ring) or pushing with direct fire (R14.pushDirect of its mass) within R14.push of home; small
--              groups within R14.groupHome; the keep's and the shelled charges, the snipe at their commander
--   detach     structures and engineers by raids only (R12Raid, any distance from the body over R14.raidNear)
--   we do not kite
-- The foretelling takes stances (R14Foretell): ours attack-move, theirs as each record says. C2's engine call with
-- stances (F1, ReforgedFast.Battle4) replaces Battle3 here once handed over; until then Battle3 through shadow.lua.
R14 = { bias = 0.20, need = 0.20, keepNeed = 0.10, ring = 70, push = 100, pushDirect = 0.7, groupHome = 70, raidNear = 40,
    raidHome = 160, reachPad = 10, structRange = 100, memMobile = 300, standR = { 0, 20, 35, 50 }, maxLook = 4,
    backReach = 40, backPad = 15,
    -- (with C2's Battle4, round 14 F1: no bias; their main group met once it comes (R12's comeHome / comeBody), other
    -- groups within groupHome4; our stance the better of attack and kite; the kiting micro)
    comeHome4 = 160, comeBody4 = 110, groupHome4 = 130, kiteAt = 0.9, kiteStep = 8, kiteEvery = 10,
    -- (the third Battle4 pair, r14k: the margin is mostly the mass ratio, a 14k body against a 500-mass group foretold
    -- +0.9 whatever it loses; so a fight passes only when the foretold kills are tradeNear (inside the ring) to
    -- tradeFar (at comeHome4) times the foretold losses. And the gate sees their ships whose reach covers the place
    -- and every mobile unit of theirs remembered (threat.lua keeps them 90 s) within helpR of it, where last seen)
    tradeNear = 1.0, tradeFar = 2.0, helpR = 100, acuGuard = 60,
    -- (r14m: under fire, the body losing over fireShare of its health in fireTicks, for fireHold ticks after: standing
    -- is the worst option (r14l-777-A stood 15:17 to 19:38 under 29 missile launchers and 20 artillery, lost 16.6k for
    -- 794, the main group foretold positive and refused on the trade), so the trade is not asked and fireNeed will do;
    -- r14n: only for places within fireNear of the body (r14n-777-B, under fire, met their main group 130 to 163 out))
    fireShare = 0.015, fireTicks = 50, fireHold = 300, fireNeed = 0.10, fireNear = 60 }

-- (r14m) under fire: see R14's last line. Gives true while under fire
function R14Fire(st, C, S, body, tick)
    local now = {}
    for _, u in body do
        if not u.Dead then now[Id(u)] = u:GetHealth() end
    end
    S.fireSnaps = S.fireSnaps or {}
    table.insert(S.fireSnaps, { tick = tick, hp = now })
    while S.fireSnaps[2] and tick - S.fireSnaps[2].tick >= R14.fireTicks do table.remove(S.fireSnaps, 1) end
    local old = S.fireSnaps[1]
    if old and tick - old.tick >= R14.fireTicks then
        local before, lost = 0, 0
        for id, h in old.hp do
            before = before + h
            lost = lost + math.max(0, h - (now[id] or 0))
        end
        if before > 0 and lost / before > R14.fireShare then
            if not (S.fireUntil and tick < S.fireUntil) then S.n.fire = (S.n.fire or 0) + 1 end
            S.fireUntil = tick + R14.fireHold
            S.fireSnaps = {}
        end
    end
    return (S.fireUntil and tick < S.fireUntil) and true or false
end
-- (the second pair, r14h-777-A: 10.6k lost from 8:00 to 15:00, 6.2k of it army units 60 to 120 from home, killed free
-- by their missile launchers (2.3k) and artillery (2.1k) behind the groups the body went to meet; the gate had only
-- what stood within 60 of the place. Now the gate counts every unit of theirs remembered whose reach of R14.backReach
-- or more covers the place (and R14.backPad), groups are met inside the ring (R14.groupHome) or as a direct-fire push
-- within R14.push)
-- (the first pair, r14g-777-A/B: ThinkV2's own rule, "a group within 160 of home is met by everything", reached here as
-- a forced option and passed the gate about 300 thoughts a minute; the losses stayed (13.0k and 13.9k by 15:00, 60%
-- of them over 120 from home); and the looks and raids lost their detachments 150 to 500 out. Now: that rule is not
-- taken, groups are met within R14.groupHome or as a direct-fire push within R14.push, the keep's and shelled
-- charges within R14.push; no looks, raids within R14.raidHome of home)

-- the margin for ours (records, stance 'attack') against theirs (records, stance per record): nil when not foretold
-- (round 14 F1, C2's model: Shadow.Fight on ReforgedFast.Battle4, 88% on the sign out of sample over 162 arena
-- fights, kiting fights 100%; its walkers marked to kite where they have reach and room (Shadow.MarkKite); ours
-- foretold on attack-move and kiting, the better taken (C2: our bodies lost to M28 kiting 30 of 30, ours kiting won 6
-- of 12). Gives margin, stance; no bias)
function R14Has4()
    local fast = rawget(_G, 'ReforgedFast')
    return fast and fast.Battle4 and Shadow.Fight and Shadow.MarkKite and true or false
end

function R14Foretell(st, recs, recsT, opts, x, z)
    if R14Has4() then
        for _, r in recsT do r.kite, r.hold = nil, nil end
        pcall(Shadow.MarkKite, recs, recsT, x or 0, z or 0)
        local best, bestStance, bestLo, bestLt
        for _, stance in { 'attack', 'kite' } do
            local ok, lo, lt, mo, mt = pcall(Shadow.Fight, recs, recsT, { seconds = opts.seconds, dt = opts.dt, stance = { ours = stance } })
            if ok and lo then
                local m = ((mo - lo) - (mt - lt)) / math.max(1, mo + mt)
                if (not best) or m > best then best, bestStance, bestLo, bestLt = m, stance, lo, lt end
            end
        end
        return best, bestStance, bestLo, bestLt
    end
    -- (Battle3: a kiting record is its kite flag; holding is a building's own standing still; the bias taken off)
    for _, r in recsT do
        if r.stance == 'kite' then r.kite = true elseif r.stance then r.kite = nil end
    end
    local ok, lo, lt, mo, mt = pcall(Shadow.GateRecs, recs, recsT, opts)
    if not ok or not lo then return nil end
    return ((mo - lo) - (mt - lt)) / math.max(1, mo + mt) - R14.bias, 'attack'
end

-- (our kiting, when the gate chose it for the option the body is on: a unit with an enemy fighter nearer than
-- R14.kiteAt of its reach steps R14.kiteStep away from it, then attack-moves on; each unit once in R14.kiteEvery ticks)
function R14Kite(st, C, body, fighters, tick)
    if not fighters[1] then return end
    local pos = {}
    for _, f in fighters do
        if not f.Dead and not f:BeenDestroyed() then
            local fx, _, fz = f:GetPositionXYZ()
            table.insert(pos, { x = fx, z = fz })
        end
    end
    local n = 0
    for _, u in body do
        if (u.R14KiteTick or -9999) + R14.kiteEvery <= tick and not u.Dead then
            local w = W(u)
            if w.ground and w.range > 0 then
                local ux, _, uz = u:GetPositionXYZ()
                local near, nd
                for _, p in pos do
                    local d = Dist(ux, uz, p.x, p.z)
                    if (not nd) or d < nd then near, nd = p, d end
                end
                if near and nd < R14.kiteAt * w.range then
                    local d = math.max(1, nd)
                    local kx = math.max(4, math.min(st.mapW - 4, ux + (ux - near.x) / d * R14.kiteStep))
                    local kz = math.max(4, math.min(st.mapH - 4, uz + (uz - near.z) / d * R14.kiteStep))
                    IssueClearCommands({ u })
                    IssueMove({ u }, Ground(kx, kz))
                    IssueAggressiveMove({ u }, Ground(C.tx or near.x, C.tz or near.z))
                    u.R14KiteTick = tick
                    n = n + 1
                end
            end
        end
    end
    C.counts.kite = (C.counts.kite or 0) + n
end

-- what out-reaches a place: every armed enemy remembered (units seen in the last R14.memMobile ticks, buildings of
-- reach up to R14.structRange), as circles of its reach and R14.reachPad
local function R14Threats(st, C, tick)
    local T = C.T
    local out = {}
    for _, id in T.order do
        local m = T.mem[id]
        local s = m.stats
        if s and s.dps > 0 and ((m.mobile and tick - m.tick <= R14.memMobile) or ((not m.mobile) and s.range <= R14.structRange)) then
            table.insert(out, { x = m.x, z = m.z, r = s.range + R14.reachPad })
        end
    end
    return out
end

-- the stand point (see the block's head): x, z, and whether it is clear
local function R14Stand(st, C, tick)
    local hx, hz = R12Home(st)
    local threats = R14Threats(st, C, tick)
    local a0 = math.atan2(hz - st.z, hx - st.x)
    for _, r in R14.standR do
        for _, k in ((r == 0) and { 0 } or { 0, 1, -1, 2, -2, 3, -3, 4 }) do
            local x, z = hx, hz
            if r > 0 then
                local a = a0 + k * math.pi / 4
                x, z = st.x + math.cos(a) * r, st.z + math.sin(a) * r
            end
            local clear = x > 8 and z > 8 and x < st.mapW - 8 and z < st.mapH - 8
            if clear then
                for _, t in threats do
                    if Dist(t.x, t.z, x, z) <= t.r then
                        clear = false
                        break
                    end
                end
            end
            if clear then return x, z, true end
        end
    end
    return hx, hz, false
end

-- the share of a group's mass that fires direct (a push that cannot out-range us)
local function R14Direct(g)
    local all, direct = 0, 0
    for _, m in g.members do
        local s = m.stats
        if s and s.dps > 0 then
            all = all + (s.mass or 0)
            if (s.acc or 1) >= 1 then direct = direct + (s.mass or 0) end
        end
    end
    return direct / math.max(1, all)
end

local function R12Gate(st, C, S, key, body, bx, bz, x, z, D, tick)
    -- (round 15 M, P2, r15Small, a minimal touch: on a small map, while our land army is short of 1.2 times their army
    -- known (ai.lua R15MStep), no fight further than st.r15m.homeFight from home. r15n SCMP_007 777 met their main at
    -- 53 from home at 11:24 on 804 seen, followed it to 105 and lost 3,623 to 5,504)
    local R15 = st.r15m
    if R15 and R15.small and R15.behind and Dist(x, z, st.x, st.z) > (R15.homeFight or 70) then
        R15.gateRefused = (R15.gateRefused or 0) + 1
        return -1, 0
    end
    local c = S.cache[key]
    if c and tick - c.tick < R12.every then return c.margin, c.need end
    -- (round 17, r17Large: in a large war one foretelling a thought, not R12.maxRuns: each is two Battle4 runs of the
    -- whole body, 60 to 70 ms at 37:00 of 8 x Advanced, and three made one thought 200 ms)
    if S.runs >= ((st.L.r17Large and C.large) and R17L.gates or R12.maxRuns) then return nil end
    S.runs = S.runs + 1
    local T = C.T
    local theirs, have = {}, {}
    -- (r14n: while our commander is hurt or upgrading (S.acuHurt, R14Choose), a place within R14.acuGuard of it on our
    -- half is defended: the gate there as r14j's, without the trade or the remembered help; r14k-777-A's body let 3
    -- artillery kill the upgrading commander at 48 from home. r14l/r14m defended the whole ring so: 777-B passed nearly
    -- every gate from 12:00 to 17:00, lost 14.7k by 15:00, out at 24:28)
    local defend = false
    if st.L.r14Army and S.acuHurt then
        local acu = st.acu
        if acu and not acu.Dead and not acu:BeenDestroyed() then
            local ax, _, az = acu:GetPositionXYZ()
            defend = Dist(ax, az, x, z) <= R14.acuGuard and R12Half(st, ax, az)
        end
    end
    local help = st.L.r14Army and R14Has4() and not defend
    local fire = S.fire and Dist(bx, bz, x, z) <= R14.fireNear
    -- (everything of theirs remembered within R12.defR of the place that fights on the ground)
    for _, id in T.order do
        local m = T.mem[id]
        local s = m.stats
        local take = false
        if s and s.dps > 0 and m.uid and not m.naval and (m.land or m.guns or (st.L.r14Army and m.air and tick - m.tick <= 100 and R14Has4())) and ((not m.mobile) or tick - m.tick <= 300)
            and not (m.guns and not m.mobile and s.range > R12.pdMaxRange)
            and (Dist(m.x, m.z, x, z) <= R12.defR or (st.L.r14Army and m.mobile and s.range >= R14.backReach and Dist(m.x, m.z, x, z) <= s.range + R14.backPad)) then
            take = true
        end
        -- (r14k: their ships in reach of the place, and their mobile units remembered within R14.helpR of it)
        if help and not take and s and s.dps > 0 and m.uid and m.mobile and not m.air then
            local dd = Dist(m.x, m.z, x, z)
            if (m.naval and dd <= s.range + R14.backPad) or ((not m.naval) and m.land and dd <= R14.helpR) then take = true end
        end
        if take then
            have[m] = true
            table.insert(theirs, m)
        end
    end
    -- (and every danger the way there crosses, looked at every 25)
    local d = Dist(bx, bz, x, z)
    local steps = math.max(1, math.ceil(d / 25))
    for i = 1, steps do
        R12Reach(D, bx + (x - bx) * i / steps, bz + (z - bz) * i / steps, theirs, have)
    end
    local need = R12.needPlain
    for _, m in theirs do
        if m.command or (m.guns and not m.mobile) or (D.mainSet and D.mainSet[m]) then
            need = R12.need
            break
        end
    end
    local margin = 1
    if theirs[1] then
        local recs = Shadow.Seen(body)
        -- (round 19, r19Early: our commander with them, as theirs is counted with his: 0 of 60 passed at 5:30 on 016, the armies level)
        local lead = st.L.r19Early and st.L.r19Front ~= false and Early.With(st, bx, bz)
        if lead then
            for _, r in Shadow.Seen({ lead }) do table.insert(recs, r) end
        end
        if d > R12.closeTo then
            local f = (d - R12.closeTo) / d
            local sx, sz = (x - bx) * f, (z - bz) * f
            for _, r in recs do r.x, r.z = r.x + sx, r.z + sz end
        end
        local recsT = {}
        for _, m in theirs do table.insert(recsT, R12Rec(m)) end
        local n = table.getn(recs) + table.getn(recsT)
        local gdt = (n > R12.big) and 0.2 or 0.1
        -- (round 17, r17Large: a large war's foretelling in steps that grow with it, 0.2 s for R17L.gateN records, at
        -- most R17L.gateDt: Battle4's cost grows as the records squared, and one place of two stances took 270 ms of a
        -- thought at 39:00 of 8 x Advanced)
        if st.L.r17Large and C.large and n > R17L.gateN then gdt = math.min(R17L.gateDt, 0.2 * n / R17L.gateN) end
        local ok, lo, lt, mo, mt
        if st.L.r14Army then
            local stance, flo, flt
            lo, stance, flo, flt = R14Foretell(st, recs, recsT, { seconds = R12.seconds, dt = gdt }, x, z)
            ok, lt, mo, mt = true, 0, 0, 0
            S.r14stance = S.r14stance or {}
            S.r14stance[key] = stance
            need = fire and R14.fireNeed or R14.need
            -- (r14k: the trade, foretold kills over foretold losses, tradeNear inside the ring to tradeFar at comeHome4)
            if lo and flo and help and not fire then
                local hd = Dist(x, z, st.x, st.z)
                local f = math.max(0, math.min(1, (hd - R14.ring) / math.max(1, R14.comeHome4 - R14.ring)))
                local want = R14.tradeNear + (R14.tradeFar - R14.tradeNear) * f
                S.r14trade = S.r14trade or {}
                S.r14trade[key] = { flo, flt }
                if flt < want * flo then lo = math.min(lo, 0) end
            end
        else
            ok, lo, lt, mo, mt = pcall(Shadow.GateRecs, recs, recsT, { seconds = R12.seconds, dt = gdt })
        end
        if not ok then
            if not S.warned then
                S.warned = true
                WARN('Reforged AI: army ' .. st.index .. ', the r12 gate: ' .. tostring(lo))
            end
            margin = nil
        elseif st.L.r14Army then
            margin = lo
        elseif lo then
            margin = ((mo - lo) - (mt - lt)) / math.max(1, mo + mt)
        else
            margin = nil
        end
    elseif st.L.r14Army then
        need = fire and R14.fireNeed or R14.need
    end
    S.cache[key] = { tick = tick, margin = margin, need = need, n = table.getn(theirs) }
    S.n.runs = S.n.runs + 1
    if margin and margin >= need then S.n.pass = S.n.pass + 1 else S.n.refuse = S.n.refuse + 1 end
    return margin, need
end

-- the targets on our half (see the block's head)
local function R12Targets(st, C, groups, D, tick)
    local T = C.T
    local out = {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.uid and m.stats and not m.naval then
            local k = R12Kind(m.uid)
            -- (r12Tml: a building of theirs on our half that out-reaches everything of ours, their missile and artillery
            -- buildings above all (5 of our commander's 7 deaths in round 12's panels), a top target, through the gate)
            if st.L.r12Tml and not m.mobile and m.stats.dps > 0 and m.stats.range >= R12.farGun and R12Half(st, m.x, m.z) then
                table.insert(out, { key = 't' .. tostring(m.id), x = m.x, z = m.z, v = R12.farGunValue + (m.stats.mass or 0), kind = 'fargun' })
                k = nil
            end
            if k and (k ~= 'eng' or tick - m.tick <= R12.engMemory) and R12Half(st, m.x, m.z) then
                local mass = m.stats.mass or 0
                local v = (k == 'mex' and 150 + mass) or (k == 'factory' and 300 + mass) or (k == 'eng' and 150) or 0.5 * mass
                table.insert(out, { key = 't' .. tostring(m.id), x = m.x, z = m.z, v = v, kind = k })
            end
        end
    end
    local inMain = {}
    for _, g in ((D.main and D.main.parts) or {}) do inMain[g] = true end
    for _, g in groups do
        if not inMain[g] and g.mass >= R12.groupMin and R12Half(st, g.x, g.z) then
            table.insert(out, { key = 'g' .. g.key, x = g.x, z = g.z, v = g.mass, kind = 'group' })
        end
    end
    for _, a in out do
        local v = a.v
        for _, b in out do
            if b ~= a and Dist(a.x, a.z, b.x, b.z) < 40 then v = v + b.v end
        end
        a.total = v
    end
    return out
end

-- (round 12, r12Army) the raid: one detachment at a time of up to R12.raidMax fast units (R12.raidMass mass at most)
-- from a body of R12.raidMinBody units or more, at an extractor, factory, power or engineer of theirs remembered on our
-- half more than R12.raidFar from the body, through the same gate (the raiders against what stands there and what
-- the way crosses); not while the body falls back or meets their main group. The raiders leave the body's orders
-- (R12Body) until the target is gone, the gate fails (looked at again every R12.raidEvery ticks) or they are dead;
-- then they rejoin it. A place they cannot walk to (they have not moved in their first 10 s) is left (R12Air).
-- (round 12, r12Army) the raid's look: with no target of theirs known far from the body, the mass points of our half
-- (the map's markers) over R12.raidFar from the body and R12.lookHome from home with no extractor of ours on them,
-- none of theirs remembered there and none looked at in the last R12.lookAgain ticks, in clusters of R12.lookJoin: the
-- raid goes to the richest cluster (points over distance from home) to see it; it ends there (the points looked at)
-- or when a target of theirs is known by it
local R12Points
local function R12Look(st, C, S, body, bx, bz, list, D, tick)
    if not R12Points then
        R12Points = {}
        local markers = import('/lua/sim/ScenarioUtilities.lua').GetMarkers() or {}
        local names = {}
        for name, m in markers do
            if type(m) == 'table' and m.position and m.type == 'Mass' then table.insert(names, name) end
        end
        table.sort(names)
        for _, name in names do
            local m = markers[name]
            table.insert(R12Points, { name = name, x = m.position[1], z = m.position[3] })
        end
    end
    S.looked = S.looked or {}
    local T = C.T
    local free = {}
    for _, p in R12Points do
        if R12Half(st, p.x, p.z) and Dist(p.x, p.z, bx, bz) > R12.raidFar and Dist(p.x, p.z, st.x, st.z) > R12.lookHome
            and not (S.looked[p.name] and tick - S.looked[p.name] < R12.lookAgain) then
            local mine = false
            for _, u in (st.brain:GetUnitsAroundPoint(categories.STRUCTURE * categories.MASSEXTRACTION, Ground(p.x, p.z), 3, 'Ally') or {}) do
                if not u.Dead and u:GetArmy() == st.index then mine = true end
            end
            if not mine then table.insert(free, p) end
        end
    end
    if not free[1] then return nil end
    -- (theirs remembered on a point: a target already, or nothing to look for)
    local known = {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.uid and not m.mobile then
            for _, p in free do
                if Dist(m.x, m.z, p.x, p.z) < 3 then known[p.name] = true end
            end
        end
    end
    local best, bestV
    for _, p in free do
        if not known[p.name] then
            local n, sx, sz = 0, 0, 0
            for _, q in free do
                if not known[q.name] and Dist(p.x, p.z, q.x, q.z) <= R12.lookJoin then n, sx, sz = n + 1, sx + q.x, sz + q.z end
            end
            -- (the biggest clusters first: the far five-point clusters by the map's edges are M28's on our half)
            local v = n * n / (1 + Dist(p.x, p.z, st.x, st.z) / R12.travel)
            if (not bestV) or v > bestV then best, bestV = { key = 'x' .. p.name, x = sx / n, z = sz / n, n = n, kind = 'look', total = 100 * n }, v end
        end
    end
    return best
end

local function R12RaidEnd(st, C, S, why, tick)
    local R = S.raid
    if not R then return end
    for _, u in Alive(R.units) do u.ReforgedJoin = true end
    S.n.raidEnd = (S.n.raidEnd or 0) + 1
    LOG(string.format('Reforged r12 army %d: %d:%02d raid at %.0f,%.0f ends (%s), %d of %d left', st.index, math.floor(tick / 600),
        math.mod(math.floor(tick / 10), 60), R.x, R.z, why, table.getn(Alive(R.units)), R.n))
    S.raid = nil
end

-- (the points of a cluster looked at: not looked at again for R12.lookAgain)
local function R12Looked(S, x, z, tick)
    for _, p in (R12Points or {}) do
        if Dist(p.x, p.z, x, z) <= R12.lookJoin then
            -- [r17-tick] (the R12Looked fix, 2026-12-11: a raid can end before the raid's target search has made
            -- S.looked (Extreme on SCMP_027, seed 777: 12 script errors a game, each one the rest of a thought lost);
            -- made here only when it is written, so a game that never met the error makes nothing more)
            if not S.looked then S.looked = {} end
            S.looked[p.name] = tick
        end
    end
end

-- (a place our land army cannot walk to is kept in C.r12.airPts and logged, for an answer from the air. Seed 777: the
-- five-point clusters by the map's edges, 490 from our start and M28's in every game: raiders sent there did not
-- move, and CanPathTo from 8 short of them said no path. Known by the raid's own walk, not CanPathTo: asked of far
-- places every 5 s it stalled the game up to 25 s at a time. Tried and taken out: these places first in the air
-- scouts' round (ai.lua), the bombers behind them: M28's count at 12:00 unchanged (6), and the games ran 7 times
-- slower while the scouts flew over them)
local function R12Air(st, S, x, z, tick)
    S.airPts = S.airPts or {}
    for _, p in S.airPts do
        if Dist(p.x, p.z, x, z) < R12.lookJoin then return end
    end
    table.insert(S.airPts, { x = x, z = z })
    LOG(string.format('Reforged r12 army %d: %d:%02d %.0f,%.0f (%.0f from home) is out of the land army reach: to the air scouts', st.index,
        math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), x, z, Dist(x, z, st.x, st.z)))
end

-- (a raid that has not moved R12.noPathMove in its first R12.noPathTicks has no path: its place to the air; one that
-- comes no R12.stuckGain nearer in R12.stuck ticks ends too)
local function R12Stuck(st, C, S, R, tick)
    local cx, cz = Centre(R.units)
    if not R.moved and tick - R.started >= R12.noPathTicks then
        if Dist(cx, cz, R.sx, R.sz) < R12.noPathMove then
            S.unreach[R.key] = true
            R12Looked(S, R.x, R.z, tick)
            R12Air(st, S, R.x, R.z, tick)
            R12RaidEnd(st, C, S, 'no path', tick)
            return true
        end
        R.moved = true
    end
    local d = Dist(cx, cz, R.x, R.z)
    if (not R.bestD) or d < R.bestD - R12.stuckGain then R.bestD, R.bestTick = d, tick end
    if tick - (R.bestTick or tick) > R12.stuck then
        S.unreach[R.key] = true
        R12Looked(S, R.x, R.z, tick)
        R12Air(st, S, R.x, R.z, tick)
        R12RaidEnd(st, C, S, string.format('stuck %.0f away', d), tick)
        return true
    end
    return false
end

local function R12Raid(st, C, S, body, bx, bz, list, D, tick, why)
    local R = S.raid
    if R then
        R.units = Alive(R.units)
        if not R.units[1] then return R12RaidEnd(st, C, S, 'all dead', tick) end
        if R.look then
            -- (a look: a target of theirs known by the place makes it a raid; there, or after R12.lookTime, it ends)
            local near
            for _, t in list do
                if t.kind ~= 'group' and Dist(t.x, t.z, R.x, R.z) <= R12.lookJoin and ((not near) or t.total > near.total or (t.total == near.total and t.key < near.key)) then near = t end
            end
            if near then
                R.look, R.key, R.x, R.z = nil, near.key, near.x, near.z
                R.gateTick = tick - R12.raidEvery
                R.bestD, R.bestTick = nil, nil
                IssueClearCommands(R.units)
                IssueAggressiveMove(R.units, Ground(R.x, R.z))
                LOG(string.format('Reforged r12 army %d: %d:%02d the look finds %s %s at %.0f,%.0f', st.index, math.floor(tick / 600),
                    math.mod(math.floor(tick / 10), 60), near.kind, near.key, near.x, near.z))
                return
            end
            if R12Stuck(st, C, S, R, tick) then return end
            local cx, cz = Centre(R.units)
            if Dist(cx, cz, R.x, R.z) < R12.lookThere then
                R12Looked(S, R.x, R.z, tick)
                return R12RaidEnd(st, C, S, 'looked, nothing there', tick)
            end
            if tick - R.started > R12.lookTime then
                R12Looked(S, R.x, R.z, tick)
                return R12RaidEnd(st, C, S, 'look timed out', tick)
            end
            if tick - R.gateTick >= R12.raidEvery then
                R.gateTick = tick
                local margin, need = R12Gate(st, C, S, 'look' .. R.key, R.units, cx, cz, R.x, R.z, D, tick)
                if margin and margin < need then
                    R12Looked(S, R.x, R.z, tick)
                    return R12RaidEnd(st, C, S, string.format('look gate %.2f', margin), tick)
                end
                local again = {}
                for _, u in R.units do
                    if u:IsIdleState() then table.insert(again, u) end
                end
                if again[1] then
                    IssueClearCommands(again)
                    IssueAggressiveMove(again, Ground(R.x, R.z))
                end
            end
            return
        end
        local there = false
        for _, t in list do
            if t.key == R.key then there = true end
        end
        if not there then return R12RaidEnd(st, C, S, 'target gone', tick) end
        if R12Stuck(st, C, S, R, tick) then return end
        if tick - R.gateTick >= R12.raidEvery then
            R.gateTick = tick
            local cx, cz = Centre(R.units)
            local margin, need = R12Gate(st, C, S, 'raid' .. R.key, R.units, cx, cz, R.x, R.z, D, tick)
            if margin and margin < need then return R12RaidEnd(st, C, S, string.format('gate %.2f', margin), tick) end
            local again = {}
            for _, u in R.units do
                if u:IsIdleState() then table.insert(again, u) end
            end
            if again[1] then
                IssueClearCommands(again)
                IssueAggressiveMove(again, Ground(R.x, R.z))
            end
        end
        return
    end
    if why == 'meet' or table.getn(body) < R12.raidMinBody then return end
    if S.raidTick and tick - S.raidTick < R12.raidEvery then return end
    S.raidTick = tick
    S.unreach = S.unreach or {}
    local cands = {}
    for _, t in list do
        if t.kind ~= 'group' and not S.unreach[t.key] and Dist(t.x, t.z, bx, bz) > (st.L.r14Army and R14.raidNear or R12.raidFar)
            and not (st.L.r14Army and Dist(t.x, t.z, st.x, st.z) > R14.raidHome)
            and not (C.banned['r12' .. t.key] and C.banned['r12' .. t.key] > tick) then
            t.raidScore = t.total / (1 + Dist(t.x, t.z, st.x, st.z) / R12.travel)
            table.insert(cands, t)
        end
    end
    local t
    if cands[1] then
        table.sort(cands, function(a, b)
            if a.raidScore ~= b.raidScore then return a.raidScore > b.raidScore end
            return a.key < b.key
        end)
        t = cands[1]
    else
        -- (no target of theirs known far from the body: a look at the free points of our half; not with r14Army)
        if st.L.r14Army then return end
        t = R12Look(st, C, S, body, bx, bz, list, D, tick)
        if not t then return end
    end
    local most = (t.kind == 'look') and R12.lookMax or R12.raidMax
    -- the raiders: the fast armed units of the body nearest the target
    local pool = {}
    for _, u in body do
        local w = W(u)
        if w.ground and w.dps > 0 and SpeedOf(u) >= R12.raidSpeed then
            local x, _, z = u:GetPositionXYZ()
            table.insert(pool, { u = u, d = Dist(x, z, t.x, t.z), id = Id(u) })
        end
    end
    table.sort(pool, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local raiders, mass = {}, 0
    for _, p in pool do
        if table.getn(raiders) >= most or mass >= R12.raidMass then break end
        table.insert(raiders, p.u)
        mass = mass + Worth(p.u)
    end
    if table.getn(raiders) < 3 then return end
    local cx, cz = Centre(raiders)
    local margin, need = R12Gate(st, C, S, 'raid' .. t.key, raiders, cx, cz, t.x, t.z, D, tick)
    if not (margin and margin >= need) then return end
    S.raid = { units = raiders, key = t.key, x = t.x, z = t.z, n = table.getn(raiders), gateTick = tick, started = tick, look = (t.kind == 'look') or nil,
        sx = cx, sz = cz }
    S.raidSet = {}
    IssueClearCommands(raiders)
    IssueAggressiveMove(raiders, Ground(t.x, t.z))
    for _, u in raiders do u.ReforgedFocusId = nil end
    S.n.raid = (S.n.raid or 0) + 1
    LOG(string.format('Reforged r12 army %d: %d:%02d raid of %d (%.0f mass) at %s %s at %.0f,%.0f (%.0f from home, %.0f from the body), margin %.2f (need %.2f)',
        st.index, math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), table.getn(raiders), mass, t.kind, t.key, t.x, t.z,
        Dist(t.x, t.z, st.x, st.z), Dist(t.x, t.z, bx, bz), margin, need))
end

-- the body without the raiders (ThinkV2 with r12Army, after Body)
function R12Body(st, C, body)
    local S = C.r12
    local R = S and S.raid
    if not R then return body end
    local set = {}
    for _, u in Alive(R.units) do set[Id(u)] = true end
    local out = {}
    for _, u in body do
        if not set[Id(u)] then table.insert(out, u) end
    end
    return out
end

local function R12Say(st, C, S, best, why, tick, D)
    local n = S.n
    n[why] = (n[why] or 0) + 1
    local clock = string.format('%d:%02d', math.floor(tick / 600), math.mod(math.floor(tick / 10), 60))
    if best.key ~= S.lastKey and ((not S.changed) or tick - S.changed >= R12.sayChange) then
        S.changed = tick
        S.lastKey = best.key
        local c = S.cache[string.sub(best.key, 4)] or S.cache[best.key] or {}
        local tr = S.r14trade and (S.r14trade[string.sub(best.key, 4)] or S.r14trade[best.key])
        LOG(string.format('Reforged r12 army %d: %s %s, %s at %.0f,%.0f (%.0f from home), margin %s (need %s), body %d%s',
            st.index, clock, why, best.key, best.x, best.z, Dist(best.x, best.z, st.x, st.z),
            c.margin and string.format('%.2f', c.margin) or '-', c.need and string.format('%.2f', c.need) or '-', table.getn(C.body or {}),
            tr and string.format(', foretold lost %.0f killed %.0f %s', tr[1], tr[2], (S.r14stance and S.r14stance[string.sub(best.key, 4)]) or '') or ''))
    end
    if tick - S.said >= R12.said then
        S.said = tick
        local main = D.main
        local known, far = {}, 0
        for _, t in (S.lastList or {}) do
            known[t.kind] = (known[t.kind] or 0) + 1
            far = math.max(far, Dist(t.x, t.z, st.x, st.z))
        end
        LOG(string.format('Reforged r12 army %d: %s minute: gate runs %d, passed %d, refused %d; thoughts meet %d, back %d, forced %d, targets mex %d factory %d power %d eng %d group %d, guard %d; raids %d, ended %d; their commanders seen %d, guns %d, main %s; known on our half: mex %d factory %d power %d eng %d group %d, farthest %.0f',
            st.index, clock, n.runs, n.pass, n.refuse, n.meet or 0, n.back or 0, (n.forced or 0) + (n.shellback or 0),
            n.mex or 0, n.factory or 0, n.power or 0, n.eng or 0, n.group or 0, n.guard or 0, n.raid or 0, n.raidEnd or 0, table.getn(D.acu), table.getn(D.pd),
            main and string.format('%.0f mass at %.0f from home (margin %s)', main.mass, Dist(main.x, main.z, st.x, st.z), S.mainMargin and string.format('%.2f', S.mainMargin) or '-') or 'none',
            known.mex or 0, known.factory or 0, known.power or 0, known.eng or 0, known.group or 0, far)
            .. (st.L.r14Army and string.format('; under fire %d', n.fire or 0) or '')
            .. (st.L.r15Siege and string.format('; r15 holds: cover %d, clear %d, home %d, ring %d, most room %d', n.r15cover or 0, n.r15clear or 0, n.r15home or 0, n.r15ring or 0, n['r15most room'] or 0) or ''))
        S.n = { runs = 0, pass = 0, refuse = 0 }
    end
end

-- the body's option from 8:00 (ThinkV2 with r12Army): see the block's head. forced: the keep's or the shelled rule's
-- (round 14 F2) the body's option with r14Army: see the R14 block's head
local function R14Choose(st, C, S, body, bx, bz, groups, tick, forced, D)
    -- (r14m: under fire the gate asks no trade and fireNeed; the cache dropped when that turns)
    local fire = R14Fire(st, C, S, body, tick)
    -- (r14n: our commander hurt in the last fireTicks, for fireHold after, or upgrading: S.acuHurt, see R12Gate's defend)
    local hurt = false
    local acu = st.acu
    if acu and not acu.Dead and not acu:BeenDestroyed() then
        local hp = acu:GetHealth()
        if S.acuHp and hp < S.acuHp[1] - 1 then S.acuHurtUntil = tick + R14.fireHold end
        if (not S.acuHp) or tick - S.acuHp[2] >= R14.fireTicks then S.acuHp = { hp, tick } end
        local ok, busy = pcall(acu.IsUnitState, acu, 'Enhancing')
        hurt = (ok and busy) or (S.acuHurtUntil and tick < S.acuHurtUntil) or false
    end
    if fire ~= (S.fire or false) or hurt ~= (S.acuHurt or false) then S.cache = {} end
    S.fire = fire or nil
    S.acuHurt = hurt or nil
    local sx, sz, clear = R14Stand(st, C, tick)
    S.stand = { sx, sz }
    local best, why
    local main = D.main
    local has4 = R14Has4()
    local stanceKey
    if main then
        local hd = Dist(main.x, main.z, st.x, st.z)
        local near = hd <= R14.ring or (hd <= R14.push and R14Direct(main) >= R14.pushDirect)
        if has4 then near = hd <= R14.comeHome4 or Dist(main.x, main.z, bx, bz) <= R14.comeBody4 end
        if near then
            local margin, need = R12Gate(st, C, S, 'm' .. main.key, body, bx, bz, main.x, main.z, D, tick)
            S.mainMargin = margin
            if margin and margin >= ((S.mode == 'meet') and math.min(R14.keepNeed, need) or need) then
                best, why = { kind = 'meet', key = 'r12mmain', x = main.x, z = main.z }, 'meet'
                stanceKey = 'm' .. main.key
            end
        end
    end
    if (not best) and forced then
        if forced.key == 'shellback' then
            best, why = forced, 'shellback'
        elseif string.sub(forced.key, 1, 1) ~= 'g' and Dist(forced.x, forced.z, st.x, st.z) <= (has4 and R14.comeHome4 or R14.push) then
            local margin, need = R12Gate(st, C, S, 'f' .. forced.key, body, bx, bz, forced.x, forced.z, D, tick)
            if margin and margin >= need then
                best, why = forced, 'forced'
                stanceKey = 'f' .. forced.key
            end
        end
    end
    local list = R12Targets(st, C, groups, D, tick)
    if not best then
        local inMain = {}
        for _, g in ((D.main and D.main.parts) or {}) do inMain[g] = true end
        local cands = {}
        for _, g in groups do
            if not inMain[g] and g.mass >= R12.groupMin then
                local hd = Dist(g.x, g.z, st.x, st.z)
                if (has4 and hd <= R14.groupHome4) or hd <= R14.groupHome or (hd <= R14.push and R14Direct(g) >= R14.pushDirect) then
                    table.insert(cands, { key = 'g' .. g.key, x = g.x, z = g.z, score = g.mass / (1 + Dist(bx, bz, g.x, g.z) / R12.travel) })
                end
            end
        end
        table.sort(cands, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.key < b.key
        end)
        local looked = 0
        for _, t in cands do
            if not (C.banned['r12' .. t.key] and C.banned['r12' .. t.key] > tick) then
                looked = looked + 1
                local margin, need = R12Gate(st, C, S, t.key, body, bx, bz, t.x, t.z, D, tick)
                if margin and margin >= need then
                    best, why = { kind = 'meet', key = 'r12' .. t.key, x = t.x, z = t.z }, 'group'
                    stanceKey = t.key
                    break
                end
                if looked >= R14.maxLook then break end
            end
        end
    end
    if not best then best, why = { kind = 'hold', key = 'r14stand', x = sx, z = sz }, clear and 'stand' or 'stand-in-reach' end
    S.mode = (why == 'meet') and 'meet' or nil
    -- (the stance the gate chose for the option taken: kite runs R14Kite in MicroV2)
    C.r14stance = stanceKey and S.r14stance and S.r14stance[stanceKey] or nil
    if C.r14stance == 'kite' then S.n.kiteOpt = (S.n.kiteOpt or 0) + 1 end
    best.score, best.win, best.exchange, best.lo, best.lt = 0, true, 99, 0, 0
    R12Raid(st, C, S, body, bx, bz, list, D, tick, why)
    S.lastList = list
    R12Say(st, C, S, best, why, tick, D)
    return best
end

-- (round 15 S, r15Siege: no unit stands in their missile reach outside our cover. r15s-777-B: the body held 28 to 40
-- from home and lost 8.2k for 754 to their artillery and 7.6k for 1.9k to 29 missile launchers. The hold point: the
-- cover behind the siege set once a piece of it stands (eco/siege.lua); else the first of the guard point, home, and
-- points R15H.rings round home (from their side round) out of the reach (and R15H.pad) of every indirect-fire unit of
-- theirs remembered (seen in the last R15H.memory ticks; buildings while remembered); else the one with most room.
-- nil: nothing of theirs out-reaches us)
-- (round 16, section 3: memory 900, threat.lua's 90 s: their launchers fire unseen from beyond our sight)
R15H = { pad = 10, memory = 900, minReach = 30, rings = { 20, 35, 50, 70 } }
function R15Hold(st, C, tick, gx, gz)
    local cover = st.r15 and st.r15.cover
    if cover then return cover[1], cover[2], 'cover' end
    local T = C.T
    local th = {}
    for _, id in T.order do
        local m = T.mem[id]
        local s = m.stats
        if s and s.dps > 0 and (s.acc or 1) < 1 and (s.range or 0) >= R15H.minReach and ((not m.mobile) or tick - m.tick <= R15H.memory) then
            table.insert(th, { x = m.x, z = m.z, r = s.range + R15H.pad })
        end
    end
    if not th[1] then return nil end
    local function room(x, z)
        local least
        for _, t in th do
            local v = Dist(t.x, t.z, x, z) - t.r
            if (not least) or v < least then least = v end
        end
        return least
    end
    if room(gx, gz) > 0 then return gx, gz, 'clear' end
    local ex, ez = R12Start(st)
    local a0 = math.atan2(ez - st.z, ex - st.x)
    local bestX, bestZ, bestV = st.x, st.z, room(st.x, st.z)
    if bestV > 0 then return st.x, st.z, 'home' end
    for _, r in R15H.rings do
        for _, k in { 0, 1, -1, 2, -2, 3, -3, 4 } do
            local a = a0 + k * math.pi / 4
            local x, z = st.x + math.cos(a) * r, st.z + math.sin(a) * r
            if x > 8 and z > 8 and x < st.mapW - 8 and z < st.mapH - 8 then
                local v = room(x, z)
                if v > 0 then return x, z, 'ring' end
                if v > bestV then bestX, bestZ, bestV = x, z, v end
            end
        end
    end
    return bestX, bestZ, 'most room'
end

-- ---------------------------------------------------------------------------------------------------------------
-- Round 19, r19Back (archive/ai-plans/round-19-findings.md, "Design: handling", 2026-12-28): after a fight on hold the
-- units that dived or were drawn out come back to the place, once a hold.
-- Killed over lost with it, less without: against ourselves -0.03 (18 games, standard error 0.05: nothing); LOUD on
-- SCMP_009 +0.47 (5 seeds, 4 better, error 0.15), on SCMP_007 -0.10 (2); M28 on SCMP_009 0.07 to 0.12 against 0.06 to
-- 0.09, those games 28 to 31 minutes long (5 seeds)
-- (Tried with it and taken out again: a gate on the exchange, a stand/sortie/step-out choice under fire, places kept
-- 15 s (commit a274a74), and a dive only where the units sent win by the fight simulator: 8 games against ourselves
-- +0.035 killed over lost, standard error 0.12, and 3 of 4 against M28 worse)
R19 = { stray = 40, strayBody = 3.5, strayPad = 15, strayEvery = 30, strayIn = 0.7 }

-- (r19Back) the body on hold and no fighter of theirs by it: who dived, or stood at the place and is now over the
-- circle, goes back to its nearest side, once until it was in again. (A first form sent everyone over 40 out to the
-- option's point every 3 s, in a fight too: 540 orders in a minute for a body of 104, behind a hold point that moved 181
-- from home, DDM1 at 28:00.) The place is C.tx, C.tz, where the body was really sent
function R19Back(st, C, body, tick)
    if C.mode ~= 'hold' or not (C.tx and C.option and C.option.kind == 'hold') then return end
    if (C.contactTick and tick - C.contactTick < 20) or (C.r19BackTick and tick - C.r19BackTick < R19.strayEvery) then return end
    C.r19BackTick = tick
    -- (not the raiders: a raid begun in this same thought is still in the body)
    local units = R9Free(C, R8Free(C, R12Body(st, C, body)))
    local r = math.max(R19.stray, R19.strayBody * math.sqrt(table.getn(units)))
    local sent = 0
    for _, u in units do
        if not u.Dead then
            local x, _, z = u:GetPositionXYZ()
            local d = Dist(x, z, C.tx, C.tz)
            if d <= r then
                u.R19Dived = nil
                u.R19AtX, u.R19AtZ = C.tx, C.tz
            elseif d > r + R19.strayPad and (u.R19Dived or (u.R19AtX == C.tx and u.R19AtZ == C.tz))
                and not ((st.L.r10Hold or st.L.r11Navy) and R10Busy(u, tick)) then
                local busy = false
                for _, f in (st.brain:GetUnitsAroundPoint(C.foes, Ground(x, z), math.max(1, W(u).range), 'Enemy') or {}) do
                    if not f.Dead then busy = true break end
                end
                if not busy then
                    u.R19Dived, u.R19AtX, u.R19AtZ = nil, nil, nil
                    u.ReforgedSnipe, u.ReforgedFocusId = nil, nil
                    local k = r * R19.strayIn / d
                    IssueClearCommands({ u })
                    IssueMove({ u }, Ground(C.tx + (x - C.tx) * k, C.tz + (z - C.tz) * k))
                    sent = sent + 1
                end
            end
        end
    end
    C.r19back = (C.r19back or 0) + sent
end

function R12Choose(st, C, body, bx, bz, groups, tick, forced)
    local S = C.r12
    if not S then
        S = { cache = {}, cacheTick = tick, n = { runs = 0, pass = 0, refuse = 0 }, said = tick }
        C.r12 = S
    end
    if tick - S.cacheTick >= 600 then
        S.cache = {}
        S.cacheTick = tick
    end
    S.runs = 0
    S.mainMargin = nil
    local hx, hz = R12Home(st)
    local D = R12Dangers(st, C, groups, tick)
    -- (round 14 F2, r14Army: avoid by default, meet only what cannot kite, structures by detachments)
    if st.L.r14Army then return R14Choose(st, C, S, body, bx, bz, groups, tick, forced, D) end
    local gx, gz = R12Guard(st, D, hx, hz)
    S.gx, S.gz = gx, gz
    -- (round 19, r19Push: while a campaign is out, the army is its own)
    if st.L.r19Push then
        -- (round 20: it gathers at the line in front of the newest point)
        local mx, mz = gx, gz
        if st.front and st.front.lx and st.front.state ~= 'drop' then mx, mz = st.front.lx, st.front.lz end
        -- (round 20, r20Hold: it counts those who wait at home too, while the body is the fortress's)
        local o = Campaign.Step(st, C, st.L.r20Hold and import('/moho64ui/reforged/fortress.lua').Whole(st, C, body) or body, bx, bz, D.main, mx, mz, tick)
        if o then
            if S.raid then R12RaidEnd(st, C, S, 'campaign', tick) end
            S.lastList = nil
            return o
        end
    end
    -- (round 20, r20Hold: the army goes forward in bounds and stands in front of a point, fortress.lua; before the siege
    -- cover, which would pull it home)
    if st.L.r20Hold then
        local o = import('/moho64ui/reforged/fortress.lua').Step(st, C, body, bx, bz, D, gx, gz, tick)
        if o then
            -- (its raids on our half go on, by the same gate)
            if o.raid then
                R12Raid(st, C, S, o.raid, bx, bz, R12Targets(st, C, groups, D, tick), D, tick, 'fortress')
                o.raid = nil
            end
            S.lastList = nil
            return o
        end
    end
    -- (round 15 S, r15Siege: once a piece of the siege set stands, the body holds at the cover behind it, home and guard
    -- alike: no unit stands in their missile reach outside our cover; eco/siege.lua)
    if st.L.r15Siege then
        local px, pz, why = R15Hold(st, C, tick, gx, gz)
        if px then
            gx, gz, hx, hz = px, pz, px, pz
            S.n['r15' .. why] = (S.n['r15' .. why] or 0) + 1
        end
    end
    local best, why
    local main = D.main
    -- (their main group on our half: met at +20%, and while met down to +5%; else the body falls back and holds at
    -- home at least R12.backHold ticks, leaving for a meet only at +30%. Game B of the second run turned between home,
    -- meet, target, guard and forced every 5 to 10 s, through their Mongooses' and artillery's reach)
    local comes = main and (Dist(main.x, main.z, st.x, st.z) < R12.comeHome or Dist(main.x, main.z, bx, bz) < R12.comeBody)
    local margin
    if comes then
        margin = R12Gate(st, C, S, 'm' .. main.key, body, bx, bz, main.x, main.z, D, tick)
        S.mainMargin = margin
    end
    local holding = S.mode == 'back' and tick - (S.modeTick or 0) < R12.backHold
    if comes and margin and (margin >= ((S.mode == 'back') and R12.leaveBack or R12.need) or (S.mode == 'meet' and margin >= R12.keepMeet)) then
        best, why = { kind = 'meet', key = 'r12mmain', x = main.x, z = main.z }, 'meet'
        if S.mode ~= 'meet' then S.mode, S.modeTick = 'meet', tick end
    elseif comes or holding then
        best, why = { kind = 'hold', key = 'r12home', x = hx, z = hz }, 'back'
        if S.mode ~= 'back' or comes then
            if S.mode ~= 'back' then S.mode = 'back' end
            S.modeTick = (S.mode == 'back' and comes) and tick or S.modeTick
        end
    else
        S.mode = nil
    end
    if why == 'back' and forced and forced.key ~= 'shellback' then
        -- (at home only a charge the gate gives +30%)
        local fm = R12Gate(st, C, S, 'f' .. forced.key, body, bx, bz, forced.x, forced.z, D, tick)
        if fm and fm >= R12.leaveBack then best, why = forced, 'forced' end
    end
    if (not best) and forced then
        if forced.key == 'shellback' then
            best, why = forced, 'shellback'
        else
            local margin, need = R12Gate(st, C, S, 'f' .. forced.key, body, bx, bz, forced.x, forced.z, D, tick)
            if margin and margin >= need then best, why = forced, 'forced' end
        end
    end
    local list = R12Targets(st, C, groups, D, tick)
    if not best then
        for _, t in list do t.score = t.total / (1 + Dist(bx, bz, t.x, t.z) / R12.travel) end
        table.sort(list, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.key < b.key
        end)
        local pick
        local looked = 0
        for _, t in list do
            if not (C.banned['r12' .. t.key] and C.banned['r12' .. t.key] > tick) then
                looked = looked + 1
                local margin, need = R12Gate(st, C, S, t.key, body, bx, bz, t.x, t.z, D, tick)
                if margin and margin >= need then
                    pick = t
                    break
                end
                if looked >= R12.maxLook then break end
            end
        end
        -- (the target held is kept while it is there, still passes and nothing scores keepBetter times more)
        local cur = S.target
        if cur and pick and cur.key ~= pick.key then
            for _, t in list do
                if t.key == cur.key then
                    local c = S.cache[t.key]
                    if c and c.margin and c.margin >= c.need - 0.05 and pick.score < R12.keepBetter * t.score then pick = t end
                    break
                end
            end
        end
        S.target = pick
        if pick then best, why = { kind = 'strike', key = 'r12' .. pick.key, x = pick.x, z = pick.z }, pick.kind end
    end
    if not best then best, why = { kind = 'hold', key = 'r12guard', x = gx, z = gz }, 'guard' end
    -- (round 22, isle.lua: nobody walks over: the army stands by the commander and meets what lands within bodyFar. 49 of it
    -- stood on the shore 170 away, sent at extractors over the water, when four missile launchers and a gunship landed at
    -- home and killed him, SCMP_008, xb_iL08)
    local isle = st.isle and st.isle.air and import('/moho64ui/reforged/isle.lua').K
    if isle then
        if Dist(best.x, best.z, st.x, st.z) > (best.kind == 'hold' and isle.holdAt or isle.bodyFar) then
            local f = isle.holdAt / math.max(1, Dist(gx, gz, st.x, st.z))
            best, why = { kind = 'hold', key = 'r12guard', x = st.x + (gx - st.x) * math.min(1, f), z = st.z + (gz - st.z) * math.min(1, f) }, 'guard'
        end
        S.target = nil
    end
    best.score, best.win, best.exchange, best.lo, best.lt = 0, true, 99, 0, 0
    if not isle then R12Raid(st, C, S, body, bx, bz, list, D, tick, why) end
    S.lastList = list
    R12Say(st, C, S, best, why, tick, D)
    return best
end

-- (round 20: what fortress.lua needs of this file)
Kit = { Worth = Worth, Centre = Centre, Alive = Alive, W = W, Force = Force, SortById = SortById, Dangers = R12Dangers, Reach = R12Reach, Gate = R12Gate,
    Free = R8Free, Free9 = R9Free, Busy = R10Busy, Param = Param }

-- (MicroV2's snipe at their commander with r12Army: the body against it and its escort, +20% or no snipe; 3 s cached)
function R12KillOk(st, C, body, acu, escort, tick)
    local S = C.r12
    if not S then return false end
    if S.killTick and tick - S.killTick < 30 then return S.killOk end
    S.killTick = tick
    local recs = Shadow.Seen(escort)
    local acuId = acu:GetUnitId()
    for _, r in recs do
        if r.uid == acuId then r.enh = Shadow.Upgrades(acu) else r.kite = true end
    end
    local ok, lo, lt, mo, mt = pcall(Shadow.Gate, body, recs, { seconds = R12.seconds, dt = 0.1 })
    local km = ok and lo and ((mo - lo) - (mt - lt)) / math.max(1, mo + mt)
    if km and st.L.r14Army then km = km - R14.bias end
    -- (round 14, C2's model: the body against their commander and escort, the better of our stances, no bias)
    if st.L.r14Army and R14Has4() then
        local ax, _, az = acu:GetPositionXYZ()
        local _, flo, flt
        km, _, flo, flt = R14Foretell(st, Shadow.Seen(body), recs, { seconds = R12.seconds, dt = 0.1 }, ax, az)
        if km and flo and flt < R14.tradeNear * flo then km = math.min(km, 0) end
    end
    S.killOk = km and km >= (st.L.r14Army and R14.need or R12.need) or false
    return S.killOk
end

-- (round 17, archive/ai-plans/round-17-perf.md: the smoothness shifts, each a level switch)
--   r17Large  a large war (R17L.body units in the body, or R17L.mem enemies remembered, at the thought before) takes
--             the threat map every 2 s, not every 1 s, meets the largest R17L.meet groups, not 8, and strikes R17L.strike
--             cells, not 6: the thought grew as the units to the power 1.5 (8 x Advanced, 40:00); and R12Gate foretells
--             R17L.gates places a thought, not R12.maxRuns, in steps of up to R17L.gateDt for more than R17L.gateN records
--   r17Quiet  a thought every 0.8 s while no enemy that fights is remembered within R17L.quiet of the body or home
--             (round-3-plan.md, step 7, planned and never built)
R17L = { body = 150, mem = 800, every = 20, meet = 4, strike = 3, quiet = 250, gates = 1, gateN = 300, gateDt = 0.5 }

function ThinkV2(st)
    local C = st.cmd
    local T = C.T
    local tick = GetGameTick()
    if tick - C.threatTick >= ((st.L.r17Large and C.large) and R17L.every or 10) then
        T.forget = st.L.r22Dead or nil
        Threat.Update(T)
        C.threatTick = tick
        -- (round 19, r19Parity: what they have is counted from the start, not from 8:00)
        if st.L.r19Parity then Campaign.Watch(st, C, tick) end
        if st.L.r22Roster then Campaign.WatchRoster(st, C, tick) end   -- (round 22: the roster too)
    end
    if st.L.r17Quiet then
        local bx, bz = st.x, st.z
        if C.body and C.body[1] then bx, bz = Centre(Alive(C.body)) end
        local quiet = true
        local q2 = R17L.quiet * R17L.quiet
        for _, id in T.order do
            local m = T.mem[id]
            if m and (m.land or m.guns) then
                local dx, dz, hx, hz = m.x - (bx or st.x), m.z - (bz or st.z), m.x - st.x, m.z - st.z
                if dx * dx + dz * dz < q2 or hx * hx + hz * hz < q2 then quiet = false break end
            end
        end
        C.quiet = quiet
    end
    -- (round 12, r12Army: from 8:00 new units gather at the home hold)
    if st.L.r12Army and tick >= R12From(st) then
        st.rx, st.rz = R12Home(st)
        if st.L.r14Army and C.r12 and C.r12.stand then st.rx, st.rz = C.r12.stand[1], C.r12.stand[2] end
        if st.L.r15Siege and st.r15 and st.r15.cover then st.rx, st.rz = st.r15.cover[1], st.r15.cover[2] end
    end
    if st.L.r55Kill then import('/moho64ui/reforged/eco/kill.lua').Step(st, C, tick) end   -- (round 55: all at once at their commander when he is out alone)
    if st.L.r49Escort then import('/moho64ui/reforged/eco/escort.lua').Step(st, C, tick) end   -- (round 49: a light unit with each engineer outside)
    if st.L.r30Posts then import('/moho64ui/reforged/eco/posts.lua').Step(st, C, tick) end   -- (round 30: posts at the outer extractors)
    if st.L.r32Hunt then import('/moho64ui/reforged/eco/hunt.lua').Step(st, C, tick) end   -- (round 32: small groups at their outer engineers)
    if st.L.r58Answer then import('/moho64ui/reforged/eco/answer.lua').Step(st, C, tick) end   -- (round 58: a small group answers a raid on our outer extractors)
    local army = Army(st, C)
    local body, waiting = Body(st, C, army)
    -- (round 12, r12Army: the raiders are not the body's while they raid)
    if st.L.r12Army and tick >= R12From(st) then body = R12Body(st, C, body) end
    C.body, C.waiting = body, waiting
    C.squads = {}
    if st.L.r17Large then C.large = table.getn(body) >= R17L.body or table.getn(T.order) >= R17L.mem end
    if waiting[1] then
        local go = {}
        for _, u in waiting do
            local x, _, z = u:GetPositionXYZ()
            -- (round 10, H1: not one it moved out of an uncovered reach in the last 3 s)
            if Dist(x, z, st.rx, st.rz) > 30 and u:IsIdleState() and not ((st.L.r10Hold or st.L.r11Navy) and R10Busy(u, tick))
                and not (st.front and import('/moho64ui/reforged/eco/front.lua').Near(st, x, z)) then table.insert(go, u) end
        end
        if go[1] then
            IssueClearCommands(go)
            IssueMove(go, Ground(st.rx, st.rz))
            Tag(st, go, 'rally')
        end
    end
    if not body[1] then
        C.option = nil
        Mend(st, C)
        return
    end
    local bx, bz = Centre(body)
    local ours = Force(body)
    if C.core45 then bx, bz, ours = C.core45.x, C.core45.z, Force(C.core45.units) end   -- (round 45: those who are there)
    local ourMass = 0
    for _, u in body do ourMass = ourMass + Worth(u) end
    local groups = EnemyGroups(st, C)
    C.groups = groups
    local options = {}
    -- hold at the strongpoint: the baseline (TEST ONLY: in the arena, where our force was put down)
    local arenaRally = rawget(_G, 'ReforgedArenaRally')
    if arenaRally then st.rx, st.rz = arenaRally[1], arenaRally[2] end
    -- (round 2, the worker's change from the fight log: their ships seen in the last minute, and their reach. From
    -- 12:26 on Seton's Clutch frigates and artillery by the shore shelled the body at the strongpoint: 126 units lost
    -- 3,986 mass and killed 36, the army ahead of M28's 2.5 to 1. The body is held out of a ship's reach, and the
    -- groups it meets are land groups; ours can't reach the water)
    local ships = {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.naval and m.stats and m.stats.dps > 0 and tick - m.tick <= 600 then table.insert(ships, m) end
    end
    C.ships = ships
    local function underShips(x, z)
        for _, m in ships do
            if Dist(m.x, m.z, x, z) < m.stats.range + 12 then return m end
        end
        return nil
    end
    local hx, hz = st.rx, st.rz
    for i = 1, 6 do
        local m = underShips(hx, hz)
        if not m then break end
        -- (a step inland: towards home, then past it, from the ship)
        local dx, dz = hx - m.x, hz - m.z
        local d = math.max(1, math.sqrt(dx * dx + dz * dz))
        local need = m.stats.range + 16 - d
        hx, hz = hx + dx / d * need, hz + dz / d * need
        hx = math.max(12, math.min(st.mapW - 12, hx))
        hz = math.max(12, math.min(st.mapH - 12, hz))
    end
    -- (round 22, isle.lua: no land way to any enemy: it stands at home, by the commander)
    local isle = st.isle and st.isle.air and import('/moho64ui/reforged/isle.lua').K
    if isle and Dist(hx, hz, st.x, st.z) > isle.holdAt then
        local f = isle.holdAt / Dist(hx, hz, st.x, st.z)
        hx, hz = st.x + (hx - st.x) * f, st.z + (hz - st.z) * f
    end
    C.hx, C.hz = hx, hz
    table.insert(options, { kind = 'hold', key = 'hold', x = hx, z = hz, score = 0, win = true })
    -- meet each group where it is (the largest eight)
    table.sort(groups, function(a, b)
        if a.mass ~= b.mass then return a.mass > b.mass end
        return a.key < b.key
    end)
    local forced
    local assets   -- (made once a thought, at the first group)
    for gi, g in groups do
      -- (round 9, F3: trifles are the front's detachment's, never the body's)
      if gi <= ((st.L.r17Large and C.large) and R17L.meet or 8) and not (st.L.r9Front and g.mass < math.min(R9.least, R9.share * ourMass)) then
        local hd = Dist(g.x, g.z, st.x, st.z)
        local theirs = MemForce(g.members)
        -- (ships within their reach of the place fight there too)
        for _, m in ships do
            if Dist(m.x, m.z, g.x, g.z) < m.stats.range + 12 then MemForce({ m }, theirs) end
        end
        local mine = Copy(ours)
        local d = Dist(bx, bz, g.x, g.z)
        local nearHome = hd < kV2.home
        if Dist(g.x, g.z, st.rx, st.rz) < kV2.near + 40 or nearHome then OurStatics(st, g.x, g.z, kV2.near + 20, mine) end
        local lo, lt, leftO, leftT = Predict(mine, theirs, 3, d, 1)
        local saved = 0
        if not assets then assets = Assets(st) end
        for _, a in assets do
            if Dist(a.x, a.z, g.x, g.z) < 80 then saved = saved + a.v end
        end
        local o = { kind = 'meet', key = g.key, x = g.x, z = g.z, lo = lo, lt = lt, win = leftO > leftT,
            score = lt - kV2.lossWeight * lo + 0.5 * saved, g = g }
        o.exchange = lt / math.max(1, lo)
        table.insert(options, o)
        if nearHome and ((not forced) or hd < forced.hd) then
            forced = o
            o.hd = hd
        end
      end
    end
    -- strike a cell of their economy
    local whole = 0
    for _, g in groups do whole = whole + g.mass end
    C.peakSeen = math.max(C.peakSeen or 0, whole)
    local unseen = math.max(whole, C.peakSeen, ourMass * Param(st, 'parity')) * Param(st, 'deepShare')
    C.unseen = unseen
    local ecoCells = Threat.Cells(T, 'eco', 0)
    table.sort(ecoCells, function(a, b)
        if a.v ~= b.v then return a.v > b.v end
        return a.i < b.i
    end)
    for ci, c in ecoCells do
      if ci <= ((st.L.r17Large and C.large) and R17L.strike or 6) then
        local value = Threat.Sum(T, 'eco', c.x, c.z, 40)
        local theirs = MemForce(Defenders(st, C, c.x, c.z, 70))
        Unseen(unseen * Depth(st, c.x, c.z) * 0.5, theirs)
        local d = Dist(bx, bz, c.x, c.z)
        local lo, lt, leftO, leftT = Predict(Copy(ours), theirs, 1, d, 1)
        local win = leftO > leftT
        local o = { kind = 'strike', key = 'e' .. c.i, x = c.x, z = c.z, lo = lo, lt = lt, win = win,
            score = lt + (win and value or 0) - kV2.lossWeight * lo }
        o.exchange = (lt + (win and value or 0)) / math.max(1, lo)
        table.insert(options, o)
      end
    end
    -- (the options left after a foretold loss are barred for half a minute)
    local open = {}
    for _, o in options do
        if not (C.banned[o.key] and C.banned[o.key] > tick) then table.insert(open, o) end
    end
    options = open
    -- (round 5, the economy race: the army fights only within 150 of home; no strikes, no meets beyond)
    -- (round 22: nor where nobody walks over)
    if st.L.econ or isle then
        local far = st.L.econ and 150 or isle.bodyFar
        local kept = {}
        for _, o in options do
            if o.kind == 'hold' or Dist(o.x, o.z, st.x, st.z) <= far then table.insert(kept, o) end
        end
        options = kept
        if forced and Dist(forced.x, forced.z, st.x, st.z) > far then forced = nil end
    end
    -- (round 4, the keep: a missile launcher of theirs remembered within 300 of our commander, a tactical missile
    -- building or a launcher on wheels, is the body's first target; seven of ten games ended by a snipe of it)
    if st.L.keep and st.acu and not st.acu.Dead and not st.acu:BeenDestroyed() then
        local ax, _, az = st.acu:GetPositionXYZ()
        local near, nearD
        for _, id in T.order do
            local m = T.mem[id]
            local s = m.stats
            if s and s.dps > 0 and ((not m.mobile and s.range >= 100) or (m.mobile and s.acc < 1 and s.range >= 50)) and ((not m.mobile) or tick - m.tick <= 600) then
                local d = Dist(m.x, m.z, ax, az)
                if d < 300 and ((not nearD) or d < nearD) then near, nearD = m, d end
            end
        end
        if near then
            forced = { kind = 'meet', key = 'k' .. tostring(near.id), x = near.x, z = near.z, score = 0, win = true, exchange = 99, lo = 0, lt = 0 }
            C.counts.keep = (C.counts.keep or 0) + 1
        end
    end
    -- (bp10, the blueprint's "micromanage the groups: back up when losing a fight" and its counter to their artillery.
    -- bp8's fight log, seed 777 start 1: 87 of ours lost 3,540 mass from 12:00 to 15:06 to 7 tier-1 artillery, 3
    -- frigates and their commander, who lost 108; 75 lost 2,058 to 3 frigates at 18:35, the predictor foretelling 0 to
    -- 194, the shooters unseen. A body shelled (over 3% of its health in 5 s, nothing of theirs within its reach)
    -- charges the nearest remembered land gun that outranges it within 120, out of the ships' reach, when ours outweigh
    -- twice what stands within 40 of it; else it backs 60 towards home and holds there 40 s)
    if st.L.bpShelled and not forced then
        local hpNow, reach = {}, 0
        for _, u in body do
            hpNow[Id(u)] = u:GetHealth()
            reach = math.max(reach, W(u).range)
        end
        C.snapsV2 = C.snapsV2 or {}
        table.insert(C.snapsV2, { tick = tick, hp = hpNow })
        while C.snapsV2[2] and tick - C.snapsV2[2].tick >= 50 do table.remove(C.snapsV2, 1) end
        local old = C.snapsV2[1]
        local shelled = false
        if old and tick - old.tick >= 50 then
            local before, lost = 0, 0
            for id, hp in old.hp do
                before = before + hp
                lost = lost + math.max(0, hp - (hpNow[id] or 0))
            end
            local inReach = false
            for _, f in (st.brain:GetUnitsAroundPoint(C.foes, Ground(bx, bz), reach, 'Enemy') or {}) do
                if not f.Dead and W(f).ground and W(f).dps > 0 then inReach = true break end
            end
            shelled = before > 0 and lost / before > 0.03 and not inReach
            -- (round 41, r41Shell)
            if st.L.r41Shell and before > 0 then shelled, reach = Shelled41(st, C, body, old.hp, hpNow, before) end
        end
        if shelled then
            C.counts.shelled = (C.counts.shelled or 0) + 1
            local tgt, tgtD
            for _, id in T.order do
                local m = T.mem[id]
                local s = m.stats
                if s and s.dps > 0 and s.range > reach and not m.naval and tick - m.tick <= 600 then
                    local d = Dist(m.x, m.z, bx, bz)
                    if d < 120 and not underShips(m.x, m.z) and ((not tgtD) or d < tgtD) then tgt, tgtD = m, d end
                end
            end
            local theirs = 0
            if tgt then
                for _, id in T.order do
                    local m = T.mem[id]
                    if tick - m.tick <= 600 and Dist(m.x, m.z, tgt.x, tgt.z) < 40 then theirs = theirs + (m.land or m.guns or 0) end
                end
            end
            if tgt and ourMass > 2 * theirs then
                C.shellCharge = { x = tgt.x, z = tgt.z, key = 'sc' .. tostring(tgt.id), untilTick = tick + 300 }
                C.shellBack = nil
                C.counts.shellCharges = (C.counts.shellCharges or 0) + 1
            else
                local dx, dz = st.x - bx, st.z - bz
                local d = math.max(1, math.sqrt(dx * dx + dz * dz))
                local back = math.min(60, d)
                C.shellBack = { x = bx + dx / d * back, z = bz + dz / d * back, untilTick = tick + 400 }
                C.shellCharge = nil
                C.counts.shellBacks = (C.counts.shellBacks or 0) + 1
            end
            C.snapsV2 = {}
        end
        if C.shellCharge and tick < C.shellCharge.untilTick then
            forced = { kind = 'meet', key = C.shellCharge.key, x = C.shellCharge.x, z = C.shellCharge.z, score = 0, win = true, exchange = 99, lo = 0, lt = 0 }
        elseif C.shellBack and tick < C.shellBack.untilTick then
            forced = { kind = 'hold', key = 'shellback', x = C.shellBack.x, z = C.shellBack.z, score = 0, win = true }
        end
    end
    -- (round 12, r12Army: from 8:00 the army's job is our half, every advance through the fight simulator's gate)
    if st.L.r12Army and tick >= R12From(st) then forced = R12Choose(st, C, body, bx, bz, groups, tick, forced) end
    -- the choice
    local best
    -- (v2stand: a group coming at us within our reach and 30 of the body is met where the body stands: it holds and
    -- shoots first, rather than walking into them)
    if forced and st.L.v2stand and Dist(forced.x, forced.z, bx, bz) < 60 then
        forced = { kind = 'hold', key = 'stand', x = bx, z = bz, score = 0, win = true }
    end
    if forced then
        best = forced
    else
        for _, o in options do
            local ok = o.kind == 'hold' or (o.win and (o.exchange or 0) >= kV2.exchange and o.score > 0)
            if ok and ((not best) or o.score > best.score or (o.score == best.score and o.key < best.key)) then best = o end
        end
        -- (the option held is kept unless another is a fifth better)
        local cur = C.option
        if cur and best and cur.key ~= best.key then
            for _, o in options do
                if o.key == cur.key then
                    local ok = o.kind == 'hold' or (o.win and (o.exchange or 0) >= kV2.exchange and o.score > 0)
                    if ok and best.score <= o.score * kV2.switch + 1 then best = o end
                end
            end
        end
    end
    C.option = best
    C.options = options
    -- the orders: to the place, again when it moves or units joined
    local again = false
    for _, u in body do
        if u.ReforgedJoin then again = true u.ReforgedJoin = nil end
    end
    -- (not again while the body is in contact on the same option: an order given again drops every unit's target, and
    -- the arena's fights were lost on the re-aiming; the attack-move closes each unit to its own reach by itself)
    local contact = C.contactTick and tick - C.contactTick < 20 and C.option and C.optionKey == best.key
    C.optionKey = best.key
    -- (round 9, F3: no orders while the front has the body; a plain hold is held at the front's line)
    local frontOwn, line = R9Own(C, best)
    if line then best = line end
    if (not frontOwn) and (not best.own) and (not contact) and ((not C.tx) or Dist(C.tx, C.tz, best.x, best.z) > 24 or again or C.mode ~= best.kind) then
        C.tx, C.tz, C.mode = best.x, best.z, best.kind
        -- (round 8, F1: the units on a commit are left to it; none is, the body; round 9: and the keep's guard and the
        -- detachment to the front)
        local orders = R9Free(C, R8Free(C, body))
        if best.kind == 'hold' then
            -- (only the units away from it: a move to the one point bunched those already there, and the arena's
            -- fights were met by a body shuffling into a knot)
            local go = {}
            for _, u in orders do
                local x, _, z = u:GetPositionXYZ()
                if Dist(x, z, best.x, best.z) > (best.spread or 30) then table.insert(go, u) end
            end
            if go[1] then
                IssueClearCommands(go)
                IssueMove(go, Ground(best.x, best.z))
            end
        elseif orders[1] then
            IssueClearCommands(orders)
            IssueAggressiveMove(orders, Ground(best.x, best.z))
        end
        -- (round 8, F0: those near a hold's point are left there by the same rule)
        if st.L.r8Engage or st.L.r8Commit or st.L.r9Front then
            C.r8rule = (line and 'front-hold') or R8Rule(best, options)
            Tag(st, orders, C.r8rule)
        end
        for _, u in orders do u.ReforgedFocusId = nil end
        C.counts.jobs = C.counts.jobs + 1
    end
    -- (round 19, r19Back)
    if st.L.r19Back and tick >= R12.from then R19Back(st, C, body, tick) end
    C.rally = waiting
    Mend(st, C)
end

-- (round 2, plan step 2: a line per fight for review: ours with their fighters within
-- reach + 40 of the body; it ends 10 s after the last contact. The units' masses are read when they join it, their
-- deaths at its end; for the log only, never for a choice)
local function FightLog(st, C, body, fighters, tick)
    local F = C.fight
    if fighters[1] then
        if not F then
            local cx, cz = Centre(body)
            local fx, fz = Centre(fighters)
            local lo, lt = Predict(Force(body), Force(fighters), 3, Dist(cx, cz, fx, fz), 1)
            F = { start = tick, x = cx, z = cz, home = Dist(cx, cz, st.x, st.z), ours = {}, theirs = {}, oursList = {}, theirsList = {}, lo = lo, lt = lt,
                option = C.option and C.option.kind or 'none', flo = C.option and C.option.lo or 0, flt = C.option and C.option.lt or 0 }
            C.fight = F
        end
        F.last = tick
        local function add(list, map, units)
            for _, u in units do
                local id = Id(u)
                if not map[id] then
                    map[id] = true
                    table.insert(list, { u = u, m = Mass(u), bp = u:GetUnitId(), t = tick })
                end
            end
        end
        add(F.oursList, F.ours, body)
        add(F.theirsList, F.theirs, fighters)
        if Shadow.On() then Shadow.Step(st, F, body, fighters, tick, function(u) return W(u).range end) end
    elseif F and tick - F.last > 100 then
        local function sum(list)
            local m, lost, kinds, ids = 0, 0, {}, {}
            for _, r in list do
                m = m + r.m
                if r.u.Dead or r.u:BeenDestroyed() then lost = lost + r.m end
                if not kinds[r.bp] then kinds[r.bp] = 0 table.insert(ids, r.bp) end
                kinds[r.bp] = kinds[r.bp] + 1
            end
            table.sort(ids, function(a, b)
                if kinds[a] ~= kinds[b] then return kinds[a] > kinds[b] end
                return a < b
            end)
            local top = {}
            for i = 1, math.min(3, table.getn(ids)) do table.insert(top, ids[i] .. ' ' .. kinds[ids[i]]) end
            return m, lost, table.concat(top, ', ')
        end
        local om, ol, otop = sum(F.oursList)
        local tm, tl, ttop = sum(F.theirsList)
        LOG(string.format("Reforged fight army %d: %d:%02d to %d:%02d at %.0f,%.0f, %.0f from home: ours %d units %.0f mass (%s), theirs %d units %.0f mass (%s); lost ours %.0f, theirs %.0f; foretold ours %.0f, theirs %.0f; option %s (its foretelling: ours %.0f, theirs %.0f)",
            st.index, math.floor(F.start / 600), math.mod(math.floor(F.start / 10), 60), math.floor(F.last / 600), math.mod(math.floor(F.last / 10), 60),
            F.x, F.z, F.home, table.getn(F.oursList), om, otop, table.getn(F.theirsList), tm, ttop, ol, tl, F.lo, F.lt, F.option, F.flo, F.flt))
        if Shadow.On() then Shadow.Finish(st, F, ol, tl, tick) end
        -- (round 8, F0: the fight's engagement line)
        if F.r8 then R8Finish(st, F) end
        st.recentFights = st.recentFights or {}
        table.insert(st.recentFights, { x = F.x, z = F.z, tick = F.last })
        C.fight = nil
    end
end

-- Micro v2 (round 2, step 5): the body in contact. Outranged: the units that cannot reach charge past the nearest
-- enemy fighter into their own reach. Every second the fight in contact is foretold; a foretold loss more than 120
-- from home takes the whole body back to the strongpoint, and that option is barred for half a minute.
function MicroV2(st)
    local C = st.cmd
    local body = Alive(C.body or {})
    C.body = body
    if not body[1] then
        if C.r8c then R8End(st, C, 'no body') end
        if C.r9 and C.r9.own then R9Release(st, C, C.r9, GetGameTick(), 'no body') end
        return
    end
    local tick = GetGameTick()
    local cx, cz = Centre(body)
    local reach = 0
    for _, u in body do reach = math.max(reach, W(u).range) end
    local foes = st.brain:GetUnitsAroundPoint(C.foes, Ground(cx, cz), reach + 40, 'Enemy') or {}
    local fighters = {}
    for _, f in foes do
        if not f.Dead and not f:BeenDestroyed() and W(f).ground and W(f).dps > 0 then table.insert(fighters, f) end
    end
    FightLog(st, C, body, fighters, tick)
    -- (round 19, r19Push: a campaign gives its own orders, campaign.lua)
    if (C.push and C.push.on) or (st.front and st.front.own) then   -- (round 20: and so does the fortress)
        if fighters[1] then C.contactTick = tick end
        return
    end
    -- (round 8, F1: the commit; F0: the engagement sample, once a second; round 9, F3: the front in its place)
    if st.L.r8Commit and not st.L.r9Front then R8Commit(st, C, body, fighters, cx, cz, reach + 40, tick) end
    if st.L.r9Front then R9Front(st, C, body, tick) end
    if not fighters[1] then return end
    if st.L.r8Engage and C.fight then R8Sample(st, C, C.fight, body, cx, cz, reach + 40, reach, tick) end
    if st.L.commandV3 and st.L.v3snipe ~= false then SnipeV3(st, C, body, foes, tick) end
    -- (round 4, Spearhead, plan step 3: their commander within 220 of home, its death foretold before ours:
    -- every unit of the body within 60 of it shoots it, again every 3 s while it stands)
    -- (bp10, the blueprint: the same for their commander that walks up to our army. bp10's test game, seed 777 start 1:
    -- M28's commander with 3 scouts and 3 artillery killed 1,707 of 60 of ours at 85 from home from 9:05 to 12:23 and
    -- lost 36; the predictor foretold us losing 1. Within 260 of home, and 25 of ours within 60 of it are enough)
    if st.L.spearhead or st.L.bpKill then
        local acu
        for _, f in foes do
            if not f.Dead and not f:BeenDestroyed() and EntityCategoryContains(categories.COMMAND, f) then acu = f break end
        end
        if acu then
            local ax, _, az = acu:GetPositionXYZ()
            if Dist(ax, az, st.x, st.z) < (st.L.bpKill and 260 or 220) and ((not C.killTick) or tick - C.killTick >= 30) then
                local escort = { acu }
                for _, f in fighters do
                    if f ~= acu then
                        local fx, _, fz = f:GetPositionXYZ()
                        if Dist(fx, fz, ax, az) < 40 then table.insert(escort, f) end
                    end
                end
                local theirMass = 0
                for _, f in escort do theirMass = theirMass + Worth(f) end
                local lo, lt, leftO, leftT = Predict(Force(body), Force(escort), 3, Dist(cx, cz, ax, az), 1)
                local close = 0
                if st.L.bpKill then
                    for _, u in body do
                        local x, _, z = u:GetPositionXYZ()
                        if Dist(x, z, ax, az) < 60 then close = close + 1 end
                    end
                end
                local snipe = (lt >= theirMass * 0.9 and leftO > 0) or close >= 25
                -- (round 12, r12Army: from 8:00 only at the gate's +20%, their commander and its escort counted)
                if st.L.r12Army and tick >= R12From(st) then snipe = R12KillOk(st, C, body, acu, escort, tick) end
                if snipe then
                    local near = {}
                    -- (bp14: every unit within 80)
                    local within = st.L.bpSnipe and 80 or 60
                    for _, u in body do
                        local x, _, z = u:GetPositionXYZ()
                        if Dist(x, z, ax, az) < within then table.insert(near, u) end
                    end
                    if near[1] then
                        C.killTick = tick
                        IssueClearCommands(near)
                        IssueAttack(near, acu)
                        -- (round 8, F1: on a commit, on at its group after)
                        local sx, sz = C.tx, C.tz
                        if C.r8c then sx, sz = C.r8c.x, C.r8c.z end
                        -- (round 9, F3: the front gives them their stand points again after)
                        if C.r9 and C.r9.own then sx = nil end
                        if sx then IssueAggressiveMove(near, Ground(sx, sz)) end
                        Tag(st, near, 'snipe')
                        C.counts.snipe = (C.counts.snipe or 0) + 1
                        -- (bp14: the snipe holds for 3 s. Fight below gave each unit with one of its escort in reach that
                        -- one again in the same step; pts-777-A, seed 777 start 1: their commander at 99 to 100% from
                        -- 10:59 to 14:58 with 10 to 21 of ours within 60, its kills 168 to 4,075, while "at their
                        -- commander" fired 2 and 7 times a minute)
                        if st.L.bpSnipe then
                            for _, u in near do
                                u.ReforgedSnipe = { u = acu, tick = tick }
                                u.ReforgedFocusId = Id(acu)
                            end
                        end
                    end
                end
            end
        end
    end
    -- (bp17) the dive, the blueprint's "counter its tier-2 mobile artillery push". The fight log (bp14's panel): the
    -- long fights at 53 to 126 from home lost 4 to 15 times what they killed, their artillery (ual0103, uel0103),
    -- missile launchers (ual0111) and scouts behind a screen of tanks: 130 of ours (10,260 mass) lost 6,686 to 40 of
    -- theirs (5,576), who lost 754 (seed 4242, start 1); from 16:08 to 31:24 305 of ours lost 34,775 to 7,808 (seed
    -- 777, start 1). bp10's shelled charge needs nothing of theirs in our reach, and their screen always is. So: their
    -- guns that outrange our short units by 6, seen within 10 s and 90 of the body, and ours over 1.3 times all of
    -- theirs within 70: each of our outranged units is sent at one of the four nearest (an attack when it was seen in
    -- the last 3 s, else a move to where it stood and on), and Fight leaves it to that for 3 s (bp14's hold); again
    -- every 3 s while it holds
    if st.L.bpDive and ((not C.diveTick) or tick - C.diveTick >= 30) then
        local T = C.T
        local short = 99
        for _, u in body do
            local w = W(u)
            if w.ground and w.dps > 0 and w.range < short then short = w.range end
        end
        local arts, theirs = {}, 0
        for _, id in T.order do
            local m = T.mem[id]
            if tick - m.tick <= 100 and m.mobile and not m.naval and m.unit and not m.unit.Dead then
                local d = Dist(m.x, m.z, cx, cz)
                if d < 70 then theirs = theirs + (m.land or m.guns or 0) * (m.hp or 1) end
                if d < 90 and m.stats and m.stats.dps > 0 and m.stats.range > short + 6 and not m.command then table.insert(arts, { m = m, d = d }) end
            end
        end
        if arts[1] and Strength(body) > 1.3 * theirs then
            table.sort(arts, function(a, b)
                if a.d ~= b.d then return a.d < b.d end
                return a.m.id < b.m.id
            end)
            local n = math.min(4, table.getn(arts))
            local i = 0
            for _, u in body do
                local w = W(u)
                if w.ground and w.dps > 0 and w.range + 6 < arts[1].m.stats.range then
                    i = i + 1
                    local a = arts[math.mod(i - 1, n) + 1].m
                    IssueClearCommands({ u })
                    if tick - a.tick <= 30 then
                        IssueAttack({ u }, a.unit)
                    else
                        IssueMove({ u }, Ground(a.x, a.z))
                    end
                    IssueAggressiveMove({ u }, Ground(a.x, a.z))
                    u.ReforgedSnipe = { u = a.unit, tick = tick }
                    u.ReforgedFocusId = nil
                    if st.L.r19Back then u.R19Dived = true end
                    Tag1(st, u, 'dive')
                end
            end
            if i > 0 then
                C.diveTick = tick
                C.counts.dive = (C.counts.dive or 0) + 1
            end
        end
    end
    -- (round 14, r14Army with C2's model: our kiting where the gate chose it)
    if st.L.r14Army and C.r14stance == 'kite' and C.option and C.option.kind ~= 'hold' then R14Kite(st, C, body, fighters, tick) end
    C.contactTick = tick
    SortById(fighters)
    -- withdrawal, by the predictor, once a second (round 9, F3: not with the front, whose stop rule stands for it)
    if (not C.lastFore or tick - C.lastFore >= 10) and Dist(cx, cz, st.x, st.z) > 120 and not st.L.r9Front then
        C.lastFore = tick
        local fx, fz = Centre(fighters)
        local lo, lt, leftO, leftT = Predict(Force(body), Force(fighters), 3, Dist(cx, cz, fx, fz), 1)
        C.fore = { lo = lo, lt = lt }
        if leftT > leftO and C.option and C.option.kind ~= 'hold' then
            C.banned[C.option.key] = tick + 300
            local hx, hz = C.hx or st.rx, C.hz or st.rz
            C.option = { kind = 'hold', key = 'hold', x = hx, z = hz, score = 0 }
            C.tx, C.tz, C.mode = hx, hz, 'hold'
            -- (round 8, F1: not the units on a commit)
            local back = R8Free(C, body)
            if back[1] then
                IssueClearCommands(back)
                IssueMove(back, Ground(hx, hz))
            end
            if st.L.r8Engage or st.L.r8Commit then
                C.r8rule = 'predictor-withdraw'
                Tag(st, back, C.r8rule)
            end
            C.counts.broke = C.counts.broke + 1
            return
        end
    end
    -- (in contact: each unit its own order, Fight's focus and kiting, without its break-off and the hurt going back,
    -- which the predictor's withdrawal above stands for; the charge, tried in the arena, was worse)
    if st.L.v2micro ~= false and not (C.r9 and C.r9.own) then
        local units = R9Free(C, R8Free(C, body))
        if units[1] then Fight(st, C, { tx = C.tx, tz = C.tz }, units, foes, true) end
    end
    if true then return end
    if C.mode == 'hold' and Dist(cx, cz, st.rx, st.rz) > 40 then return end
    -- outranged: charge
    for _, u in body do
        local w = W(u)
        if w.ground then
            local ux, _, uz = u:GetPositionXYZ()
            local nearest, nearD
            for _, f in fighters do
                local fx, _, fz = f:GetPositionXYZ()
                local d = Dist(ux, uz, fx, fz)
                if not nearD or d < nearD then nearest, nearD = f, d end
            end
            if nearest and W(nearest).range > w.range + 2 and nearD > w.range then
                if not u.ReforgedCharge or tick - u.ReforgedCharge > 20 then
                    u.ReforgedCharge = tick
                    local fx, _, fz = nearest:GetPositionXYZ()
                    local px = fx + (fx - ux) / math.max(1, nearD) * 8
                    local pz = fz + (fz - uz) / math.max(1, nearD) * 8
                    IssueClearCommands({ u })
                    IssueMove({ u }, Ground(math.max(4, math.min(st.mapW - 4, px)), math.max(4, math.min(st.mapH - 4, pz))))
                    IssueAggressiveMove({ u }, Ground(C.tx or fx, C.tz or fz))
                    Tag1(st, u, 'charge')
                    C.counts.kite = C.counts.kite + 1
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Think v3 (round 3, plan step 3, 2026-12-02; the levels with `commandV3`): v2 with the predictor that counts
-- what reaches us (ReforgedFast.Battle2: each of theirs at its own distance; their artillery in full against a body
-- standing still, a fifth against one moving). "Hold" scored 0 in v2 and never went through the predictor: the seven
-- fights that lost over 1,000 were foretold at 0 to 215 and lost 1,807 to 28,307, shelled from beyond our sight.
--   Hold is foretold at four places: the strongpoint, 60 and 120 back towards home, and home.
--   A group more than half artillery by mass may be assaulted: a move to 15 short of it, then attack-move.
--   A body shelled (over 3% of its health in 5 s with nothing of theirs in its reach) never stands: the best winning
--   option, else the safest place.
--   Near home: the best of meet, assault and the safest hold.
--   (the worker's addition from the killer table) Their commander, M28's best killer of ours (4,147 and 5,489 mass by
--   17:00), is shot by every unit of the body within 50 of it: its death ends the game.

local kV3 = { standAcc = 1.0, shelled = 0.03, shellTicks = 50, seconds = 90 }

local function Force2(units)
    local out = {}
    for _, u in units do
        if not u.Dead and not u:BeenDestroyed() then
            local m, hp, dps, range, speed, acc = UnitStats(u)
            table.insert(out, m) table.insert(out, hp) table.insert(out, dps)
            table.insert(out, range) table.insert(out, speed) table.insert(out, acc < 1 and 1 or 0)
        end
    end
    return out
end

-- our statics near a place, and the commander, six a unit (statics speed 0)
local function Statics2(st, x, z, r, out)
    for _, u in (st.brain:GetUnitsAroundPoint(categories.STRUCTURE * categories.DEFENSE * (categories.DIRECTFIRE + categories.INDIRECTFIRE), Ground(x, z), r, 'Ally') or {}) do
        if not u.Dead and u:GetFractionComplete() == 1 and u:GetArmy() == st.brain:GetArmyIndex() then
            local m, hp, dps, range, speed, acc = UnitStats(u)
            table.insert(out, m) table.insert(out, hp) table.insert(out, dps) table.insert(out, range) table.insert(out, 0) table.insert(out, acc < 1 and 1 or 0)
        end
    end
    if st.acu and not st.acu.Dead and not st.acu:BeenDestroyed() then
        local ax, _, az = st.acu:GetPositionXYZ()
        if Dist(ax, az, x, z) < r then
            local m, hp, dps, range, speed, acc = UnitStats(st.acu)
            table.insert(out, m) table.insert(out, hp) table.insert(out, dps) table.insert(out, range) table.insert(out, speed) table.insert(out, 0)
        end
    end
    return out
end

-- one of theirs, seven numbers: its stats from first sight, health last seen, its distance
local function Add7(out, m, d)
    local s = m.stats
    table.insert(out, s.mass) table.insert(out, s.maxHp * (m.hp or 1)) table.insert(out, s.dps)
    table.insert(out, s.range) table.insert(out, s.speed) table.insert(out, s.acc < 1 and 1 or 0) table.insert(out, d)
end

-- their armed units remembered (moving ones seen in the last minute), picked once a thought
local function Armed(C, tick)
    if C.armedTick ~= tick then
        local list = {}
        for _, id in C.T.order do
            local m = C.T.mem[id]
            if m.stats and m.stats.dps > 0 and ((not m.mobile) or tick - m.tick <= 600) then table.insert(list, m) end
        end
        C.armed, C.armedTick = list, tick
    end
    return C.armed
end

-- what of theirs reaches a place (its reach + 12 covers it), with each one's distance from (fx, fz)
local function Reaching(C, tick, x, z, fx, fz, out, have)
    out = out or {}
    have = have or {}
    for _, m in Armed(C, tick) do
        if not have[m.id] and Dist(m.x, m.z, x, z) <= m.stats.range + 12 then
            have[m.id] = true
            Add7(out, m, Dist(m.x, m.z, fx, fz))
        end
    end
    return out, have
end

-- (meet and assault are foretold from the moment of contact: a group 300 off took longer than the 90 s horizon to
-- reach, foretold no fight at all, and looked free; the distances are moved in so the nearest stands at our reach)
local function FromContact(ours, theirs)
    local reach = 0
    for i = 4, table.getn(ours), 6 do reach = math.max(reach, ours[i]) end
    local nearest
    for i = 7, table.getn(theirs), 7 do
        if not nearest or theirs[i] < nearest then nearest = theirs[i] end
    end
    if nearest and nearest > reach then
        local cut = nearest - reach
        for i = 7, table.getn(theirs), 7 do theirs[i] = theirs[i] - cut end
    end
    return theirs
end

local function Predict2(ours, theirs, mode, theirsAdvance)
    local fast = Fast()
    if not (fast and fast.Battle2) then return 0, 0, 0, 0 end
    if mode > 0 then theirs = FromContact(ours, theirs) end
    return fast.Battle2(ours, theirs, mode, theirsAdvance, kV3.seconds, kV3.standAcc)
end

function ThinkV3(st)
    local C = st.cmd
    local T = C.T
    local tick = GetGameTick()
    if tick - C.threatTick >= 10 then
        Threat.Update(T)
        C.threatTick = tick
    end
    local army = Army(st, C)
    local body, waiting = Body(st, C, army)
    C.body, C.waiting = body, waiting
    C.squads = {}
    if waiting[1] then
        local go = {}
        for _, u in waiting do
            local x, _, z = u:GetPositionXYZ()
            -- (round 10, H1: as in v2)
            if Dist(x, z, C.hx or st.rx, C.hz or st.rz) > 30 and u:IsIdleState() and not ((st.L.r10Hold or st.L.r11Navy) and R10Busy(u, tick)) then table.insert(go, u) end
        end
        if go[1] then
            IssueClearCommands(go)
            IssueMove(go, Ground(C.hx or st.rx, C.hz or st.rz))
            Tag(st, go, 'rally')
        end
    end
    if not body[1] then
        C.option = nil
        Mend(st, C)
        return
    end
    local bx, bz = Centre(body)
    local ours = Force2(body)
    local ourMass = 0
    for _, u in body do ourMass = ourMass + Worth(u) end
    -- the shelling: what the body's units lost in the last 5 s, nothing of theirs in its reach
    local hpNow = {}
    local reach = 0
    for _, u in body do
        hpNow[Id(u)] = u:GetHealth()
        reach = math.max(reach, W(u).range)
    end
    C.snaps = C.snaps or {}
    table.insert(C.snaps, { tick = tick, hp = hpNow })
    while C.snaps[2] and tick - C.snaps[2].tick >= kV3.shellTicks do table.remove(C.snaps, 1) end
    local shelled = false
    local old = C.snaps[1]
    if old and tick - old.tick >= kV3.shellTicks then
        local before, lost = 0, 0
        for id, hp in old.hp do
            before = before + hp
            lost = lost + math.max(0, hp - (hpNow[id] or 0))
        end
        local inReach = false
        for _, f in (st.brain:GetUnitsAroundPoint(C.foes, Ground(bx, bz), reach, 'Enemy') or {}) do
            if not f.Dead and W(f).ground and W(f).dps > 0 then inReach = true break end
        end
        shelled = before > 0 and lost / before > kV3.shelled and not inReach
    end
    C.shelled = shelled
    local arenaRally = rawget(_G, 'ReforgedArenaRally')
    if arenaRally then st.rx, st.rz = arenaRally[1], arenaRally[2] end
    -- the places to hold: the strongpoint, 60 and 120 back towards home, home; each foretold standing against what
    -- reaches it
    local holds = {}
    local dx, dz = st.x - st.rx, st.z - st.rz
    local dl = math.max(1, math.sqrt(dx * dx + dz * dz))
    for _, back in (st.L.v3holdsOne and { 0 } or { 0, 60, 120, -1 }) do
        local hx, hz
        if back < 0 or back >= dl then hx, hz = st.x, st.z else hx, hz = st.rx + dx / dl * back, st.rz + dz / dl * back end
        local mine = Statics2(st, hx, hz, 60, Copy(ours))
        local theirs = Reaching(C, tick, hx, hz, hx, hz)
        local lo, lt, leftO, leftT = Predict2(mine, theirs, 0, false)
        table.insert(holds, { kind = 'hold', key = 'hold' .. back, x = hx, z = hz, lo = lo, lt = lt, win = true, score = lt - kV2.lossWeight * lo })
    end
    local safest
    for _, h in holds do
        if (not safest) or h.score > safest.score then safest = h end
    end
    C.hx, C.hz = holds[1].x, holds[1].z
    local options = {}
    for _, h in holds do table.insert(options, h) end
    -- meet and assault each group (the largest eight)
    local groups = EnemyGroups(st, C)
    C.groups = groups
    table.sort(groups, function(a, b)
        if a.mass ~= b.mass then return a.mass > b.mass end
        return a.key < b.key
    end)
    local assets
    local forcedGroup
    for gi, g in groups do
      if gi <= 8 then
        local hd = Dist(g.x, g.z, st.x, st.z)
        local theirs, have = {}, {}
        local indirect, total = 0, 0
        for _, m in g.members do
            have[m.id] = true
            Add7(theirs, m, Dist(m.x, m.z, bx, bz))
            total = total + m.stats.mass
            if m.stats.acc < 1 then indirect = indirect + m.stats.mass end
        end
        Reaching(C, tick, g.x, g.z, bx, bz, theirs, have)
        if not assets then assets = Assets(st) end
        local saved = 0
        for _, a in assets do
            if Dist(a.x, a.z, g.x, g.z) < 80 then saved = saved + a.v end
        end
        local mine = Copy(ours)
        if hd < kV2.home then Statics2(st, g.x, g.z, 80, mine) end
        local lo, lt, leftO, leftT = Predict2(mine, theirs, 1, true)
        local o = { kind = 'meet', key = g.key, x = g.x, z = g.z, lo = lo, lt = lt, win = leftO > leftT, score = lt - kV2.lossWeight * lo + 0.5 * saved, g = g }
        o.exchange = lt / math.max(1, lo)
        table.insert(options, o)
        local best = o
        if indirect > total * 0.5 and st.L.v3assault ~= false then
            local lo2, lt2, leftO2, leftT2 = Predict2(Copy(mine), Copy(theirs), 2, false)
            local a = { kind = 'assault', key = 'a' .. g.key, x = g.x, z = g.z, lo = lo2, lt = lt2, win = leftO2 > leftT2, score = lt2 - kV2.lossWeight * lo2 + 0.5 * saved, g = g }
            a.exchange = lt2 / math.max(1, lo2)
            table.insert(options, a)
            if a.score > best.score then best = a end
        end
        if hd < kV2.home and ((not forcedGroup) or hd < forcedGroup.hd) then
            forcedGroup = { o = best, hd = hd }
        end
      end
    end
    -- strike a cell of their economy (the richest six)
    local whole = 0
    for _, g in groups do whole = whole + g.mass end
    C.peakSeen = math.max(C.peakSeen or 0, whole)
    local unseen = math.max(whole, C.peakSeen, ourMass * Param(st, 'parity')) * Param(st, 'deepShare')
    C.unseen = unseen
    local ecoCells = Threat.Cells(T, 'eco', 0)
    table.sort(ecoCells, function(a, b)
        if a.v ~= b.v then return a.v > b.v end
        return a.i < b.i
    end)
    for ci, c in ecoCells do
      if ci <= 6 then
        local value = Threat.Sum(T, 'eco', c.x, c.z, 40)
        local d = Dist(bx, bz, c.x, c.z)
        local theirs = Reaching(C, tick, c.x, c.z, bx, bz)
        for i = 1, math.floor(unseen * Depth(st, c.x, c.z) * 0.5 / 54) do
            table.insert(theirs, 54) table.insert(theirs, 300) table.insert(theirs, 10) table.insert(theirs, 20) table.insert(theirs, 3) table.insert(theirs, 0) table.insert(theirs, d)
        end
        local lo, lt, leftO, leftT = Predict2(Copy(ours), theirs, 1, true)
        local win = leftO > leftT
        local o = { kind = 'strike', key = 'e' .. c.i, x = c.x, z = c.z, lo = lo, lt = lt, win = win, score = lt + (win and value or 0) - kV2.lossWeight * lo }
        o.exchange = (lt + (win and value or 0)) / math.max(1, lo)
        table.insert(options, o)
      end
    end
    -- (the options left after a foretold loss are barred for half a minute)
    local open = {}
    for _, o in options do
        if not (C.banned[o.key] and C.banned[o.key] > tick) then table.insert(open, o) end
    end
    options = open
    local function good(o) return o.kind == 'hold' or (o.win and (o.exchange or 0) >= kV2.exchange and o.score > 0) end
    -- the choice
    local best
    if forcedGroup then
        -- (near home: the best of meet, assault and the safest hold; the option held kept unless another is a fifth
        -- better: the body was given 41 to 51 orders a minute, back and forth)
        best = forcedGroup.o
        if safest and safest.score > best.score then best = safest end
        local cur = C.option
        if cur and cur.key ~= best.key then
            for _, o in options do
                if o.key == cur.key and best.score <= o.score * kV2.switch + 1 then best = o end
            end
        end
    else
        for _, o in options do
            if good(o) and ((not best) or o.score > best.score or (o.score == best.score and o.key < best.key)) then best = o end
        end
        local cur = C.option
        if cur and best and cur.key ~= best.key then
            for _, o in options do
                if o.key == cur.key and good(o) and best.score <= o.score * kV2.switch + 1 then best = o end
            end
        end
    end
    -- (shelled: never stand; the best winning option, else the safest place away from here)
    local r8shelled = false
    if shelled and st.L.v3shelled ~= false and best and best.kind == 'hold' and Dist(best.x, best.z, bx, bz) < 30 then
        local alt
        for _, o in options do
            if o.kind ~= 'hold' and o.win and ((not alt) or o.score > alt.score) then alt = o end
        end
        if not alt then
            for _, h in holds do
                if Dist(h.x, h.z, bx, bz) >= 30 and ((not alt) or h.score > alt.score) then alt = h end
            end
        end
        if alt then
            best = alt
            r8shelled = true
        end
        C.counts.broke = C.counts.broke + 1
    end
    C.option = best
    C.options = options
    -- the orders
    local again = false
    for _, u in body do
        if u.ReforgedJoin then again = true u.ReforgedJoin = nil end
    end
    local contact = C.contactTick and tick - C.contactTick < 20 and C.optionKey == best.key
    C.optionKey = best.key
    -- (round 9, F3: as in v2)
    local frontOwn, line = R9Own(C, best)
    if line then best = line end
    if (not frontOwn) and (not contact) and ((not C.tx) or Dist(C.tx, C.tz, best.x, best.z) > 24 or again or C.mode ~= best.kind) then
        C.tx, C.tz, C.mode = best.x, best.z, best.kind
        -- (round 8, F1: the units on a commit are left to it; none is, the body)
        local orders = R9Free(C, R8Free(C, body))
        if best.kind == 'hold' then
            local go = {}
            for _, u in orders do
                local x, _, z = u:GetPositionXYZ()
                if Dist(x, z, best.x, best.z) > (best.spread or 30) then table.insert(go, u) end
            end
            if go[1] then
                IssueClearCommands(go)
                IssueMove(go, Ground(best.x, best.z))
            end
        elseif not orders[1] then
            -- (every unit of the body on the commit)
        elseif best.kind == 'assault' then
            -- (in to 15 short of them, then attack-move)
            local ddx, ddz = best.x - bx, best.z - bz
            local dd = math.max(1, math.sqrt(ddx * ddx + ddz * ddz))
            local px, pz = best.x - ddx / dd * 15, best.z - ddz / dd * 15
            IssueClearCommands(orders)
            IssueMove(orders, Ground(px, pz))
            IssueAggressiveMove(orders, Ground(best.x, best.z))
        else
            IssueClearCommands(orders)
            IssueAggressiveMove(orders, Ground(best.x, best.z))
        end
        if st.L.r8Engage or st.L.r8Commit or st.L.r9Front then
            C.r8rule = (line and 'front-hold') or R8Rule(best, options, r8shelled)
            Tag(st, orders, C.r8rule)
        end
        for _, u in orders do u.ReforgedFocusId = nil end
        C.counts.jobs = C.counts.jobs + 1
    end
    C.rally = waiting
    Mend(st, C)
end

-- their commander in reach of the body: every unit of it within 50 shoots it (re-ordered every 2 s while it stands)
function SnipeV3(st, C, body, foes, tick)
    local acu
    for _, f in foes do
        if not f.Dead and not f:BeenDestroyed() and EntityCategoryContains(categories.COMMAND, f) then acu = f break end
    end
    if not acu then return end
    if C.snipeTick and tick - C.snipeTick < 20 and C.snipeId == Id(acu) then return end
    local ax, _, az = acu:GetPositionXYZ()
    local near = {}
    for _, u in body do
        local x, _, z = u:GetPositionXYZ()
        if Dist(x, z, ax, az) < 50 then table.insert(near, u) end
    end
    if not near[1] then return end
    C.snipeTick, C.snipeId = tick, Id(acu)
    IssueClearCommands(near)
    IssueAttack(near, acu)
    -- (round 8, F1: on a commit, on at its group after)
    local sx, sz = C.tx, C.tz
    if C.r8c then sx, sz = C.r8c.x, C.r8c.z end
    -- (round 9, F3: the front gives them their stand points again after)
    if C.r9 and C.r9.own then sx = nil end
    if sx then IssueAggressiveMove(near, Ground(sx, sz)) end
    Tag(st, near, 'snipe')
    C.counts.snipe = (C.counts.snipe or 0) + 1
end

function Think(st)
    if st.L.commandV3 then return ThinkV3(st) end
    if st.L.commandV2 then return ThinkV2(st) end
    local C = st.cmd
    local tick = GetGameTick()
    if tick - C.threatTick >= 10 then
        Threat.Update(C.T)
        C.threatTick = tick
    end
    local army = Army(st, C)
    local free = {}
    for _, u in army do free[Id(u)] = u end
    local ourTotal = Strength(army)
    local jobs = Jobs(st, C, ourTotal)
    local byKey = {}
    for _, j in jobs do byKey[j.key] = j end
    -- the squads that keep their jobs
    local squads = {}
    for _, sq in C.squads do
        local units = {}
        for _, u in sq.units do
            if free[Id(u)] then table.insert(units, u) end
        end
        sq.units = units
        local j = sq.job and byKey[sq.job.key]
        if units[1] and j and Strength(units) >= j.send * Param(st, 'keep') then
            sq.job = j
            j.taken = true
            for _, u in units do free[Id(u)] = nil end
            if (not sq.tx) or Dist(sq.tx, sq.tz, j.x, j.z) > 24 then Order(sq, j.x, j.z, tick, st) end
            table.insert(squads, sq)
        end
    end
    -- the new jobs, best first, each with the fewest free units nearest it that give it the odds
    for _, j in jobs do
        if not j.taken then
            local near = {}
            for _, u in army do
                if free[Id(u)] then
                    local x, _, z = u:GetPositionXYZ()
                    table.insert(near, { u = u, d = Dist(x, z, j.x, j.z), id = Id(u) })
                end
            end
            table.sort(near, function(a, b)
                if a.d ~= b.d then return a.d < b.d end
                return a.id < b.id
            end)
            local picked, s = {}, 0
            for _, n in near do
                if s >= j.send then break end
                table.insert(picked, n.u)
                s = s + Worth(n.u)
            end
            if s >= j.send then
                for _, u in picked do free[Id(u)] = nil end
                SortById(picked)
                local sq = { id = C.nextId, units = picked, job = j }
                C.nextId = C.nextId + 1
                Order(sq, j.x, j.z, tick, st)
                table.insert(squads, sq)
                C.counts.jobs = C.counts.jobs + 1
            end
        end
    end
    C.squads = squads
    -- what has no job: to the rally point
    local rally = {}
    for _, u in army do
        if free[Id(u)] then table.insert(rally, u) end
    end
    C.rally = rally
    local idle = {}
    for _, u in rally do
        local x, _, z = u:GetPositionXYZ()
        if Dist(x, z, st.rx, st.rz) > 30 and (u:IsIdleState() or u.ReforgedSquadWas) and not ((st.L.r10Hold or st.L.r11Navy) and R10Busy(u, tick)) then table.insert(idle, u) end
        u.ReforgedSquadWas = nil
    end
    if idle[1] then
        IssueClearCommands(idle)
        IssueMove(idle, Ground(st.rx, st.rz))
        Tag(st, idle, 'rally')
    end
    for _, sq in squads do
        for _, u in sq.units do u.ReforgedSquadWas = true end
    end
    C.jobs = jobs
    Mend(st, C)
end

-- ---------------------------------------------------------------------------------------------------------------
-- orders to units

Fight = function(st, C, group, units, foes, isRally)
    local tick = GetGameTick()
    local E = {}
    local theirs = 0
    for _, f in foes do
        if not f.Dead and not f:BeenDestroyed() then
            local fx, _, fz = f:GetPositionXYZ()
            local fw = W(f)
            local worth = Worth(f)
            local value = worth
            if EntityCategoryContains(categories.ENGINEER, f) then value = value + 150 end
            table.insert(E, { u = f, id = Id(f), x = fx, z = fz, hp = math.max(1, f:GetHealth()), w = fw, value = value, alloc = 0 })
            if fw.ground and fw.dps > 0 then theirs = theirs + worth end
        end
    end
    if not E[1] then return end
    local ours = Strength(units)
    local cx, cz = Centre(units)
    -- outweighed where it stands, away from home: back to the rally point, and the job left for half a minute
    if not isRally and theirs > ours * Param(st, 'breakRatio') and Dist(cx, cz, st.x, st.z) > 120 then
        if group.job then C.banned[group.job.key] = tick + 300 end
        group.job = nil
        IssueClearCommands(units)
        IssueMove(units, Ground(st.rx, st.rz))
        Tag(st, units, 'break')
        for _, u in units do u.ReforgedFocusId = nil end
        C.counts.broke = C.counts.broke + 1
        group.units = {}
        return
    end
    -- (round 10, H1: a unit it moved out of an uncovered reach is left to that order for 3 s)
    local each = units
    if st.L.r10Hold or st.L.r11Navy then each = R10Free(units, tick) end
    for _, u in each do
        local w = W(u)
        -- (bp14: a unit on the snipe at their commander is left to it for 3 s while it stands)
        local sn = u.ReforgedSnipe
        if sn and (tick - sn.tick >= 30 or sn.u.Dead or sn.u:BeenDestroyed()) then
            u.ReforgedSnipe = nil
            sn = nil
        end
        if w.ground and not sn then
            local ux, _, uz = u:GetPositionXYZ()
            local hpf = u:GetHealth() / math.max(1, u:GetMaxHealth())
            local nearest, nearD
            for _, e in E do
                if e.w.ground and e.w.dps > 0 then
                    local d = Dist(ux, uz, e.x, e.z)
                    if not nearD or d < nearD then nearest, nearD = e, d end
                end
            end
            if (not st.L.commandV2) and hpf < Param(st, 'retreatHp') and nearD and nearD < nearest.w.range + 12 then
                -- hurt: back to the rally point
                u.ReforgedHurt = tick
                u.ReforgedMenders = 0
                u.ReforgedFocusId = nil
                IssueClearCommands({ u })
                IssueMove({ u }, Ground(st.rx, st.rz))
                Tag1(st, u, 'hurt-back')
                C.counts.hurt = C.counts.hurt + 1
            elseif nearest and not (st.L.commandV2 and st.L.v2kite == false) and w.range >= nearest.w.range + (st.L.commandV2 and Param(st, 'kiteMarginV2') or Param(st, 'kiteMargin')) and nearD < w.range * Param(st, 'kiteAt') and nearD > w.min + 2
                and ((not st.L.commandV2) or SpeedOf(u) >= SpeedOf(nearest.u) * 0.95) then
                -- it outranges the nearest enemy fighter and stands closer than its reach: a step back to it
                local back = w.range - nearD + 2
                local bx = ux + (ux - nearest.x) / math.max(1, nearD) * back
                local bz = uz + (uz - nearest.z) / math.max(1, nearD) * back
                bx = math.max(4, math.min(st.mapW - 4, bx))
                bz = math.max(4, math.min(st.mapH - 4, bz))
                u.ReforgedFocusId = nil
                IssueClearCommands({ u })
                IssueMove({ u }, Ground(bx, bz))
                Tag1(st, u, 'kite')
                C.counts.kite = C.counts.kite + 1
            elseif st.L.commandV2 and st.L.v2focus == false then
                -- (v2 without focus: the unit keeps to its attack-move)
            else
                -- the best target in its reach
                local best, bestS
                for _, e in E do
                    local d = Dist(ux, uz, e.x, e.z)
                    if d <= w.range + Param(st, 'reachSlack') and d >= w.min then
                        if e.alloc * Param(st, 'overkill') < e.hp or e.id == u.ReforgedFocusId then
                            local s = (e.value + e.w.dps * 20) / math.max(50, e.hp)
                            if e.alloc > 0 then s = s * Param(st, 'focusBonus') end
                            s = s / (1 + d / 60)
                            if not bestS or s > bestS or (s == bestS and e.id < best.id) then best, bestS = e, s end
                        end
                    end
                end
                if best then
                    best.alloc = best.alloc + w.dps
                    if u.ReforgedFocusId ~= best.id then
                        u.ReforgedFocusId = best.id
                        IssueClearCommands({ u })
                        IssueAttack({ u }, best.u)
                        Tag1(st, u, 'focus')
                        C.counts.focus = C.counts.focus + 1
                    end
                elseif u.ReforgedFocusId then
                    -- nothing in its reach any more: on with the squad's way
                    u.ReforgedFocusId = nil
                    IssueClearCommands({ u })
                    if group.tx then IssueAggressiveMove({ u }, Ground(group.tx, group.tz))
                    else IssueAggressiveMove({ u }, Ground(nearest and nearest.x or ux, nearest and nearest.z or uz)) end
                    Tag1(st, u, 'focus-done')
                end
            end
        end
    end
end

function Micro(st)
    if st.L.commandV2 then return MicroV2(st) end
    local C = st.cmd
    local groups = {}
    for _, sq in C.squads do table.insert(groups, { g = sq, rally = false }) end
    if C.rally and C.rally[1] then table.insert(groups, { g = { units = C.rally }, rally = true }) end
    for _, it in groups do
        local units = Alive(it.g.units)
        it.g.units = units
        if units[1] then
            local reach = 0
            for _, u in units do reach = math.max(reach, W(u).range) end
            local cx, cz = Centre(units)
            local foes = st.brain:GetUnitsAroundPoint(C.foes, Ground(cx, cz), reach + 30, 'Enemy') or {}
            if foes[1] then
                Fight(st, C, it.g, units, foes, it.rally)
            elseif it.g.tx then
                -- nothing in reach: the units that had a target of their own go on with the squad's way
                local again = {}
                for _, u in units do
                    if u.ReforgedFocusId or u:IsIdleState() then
                        u.ReforgedFocusId = nil
                        local x, _, z = u:GetPositionXYZ()
                        if Dist(x, z, it.g.tx, it.g.tz) > 12 then table.insert(again, u) end
                    end
                end
                if again[1] then
                    IssueClearCommands(again)
                    IssueAggressiveMove(again, Ground(it.g.tx, it.g.tz))
                    Tag(st, again, 'job-' .. ((it.g.job and it.g.job.kind) or 'way'))
                end
            end
        end
    end
end

-- a line a minute for the log: the map, the squads and their jobs, the orders given to units
function Say(st)
    local C = st.cmd
    local tick = GetGameTick()
    if tick - C.said < (rawget(_G, 'ReforgedArena') and 50 or 600) then return end
    C.said = tick
    local parts = {}
    for _, sq in C.squads do
        if sq.job then table.insert(parts, string.format("%s %d units at %.0f,%.0f (want %.0f)", sq.job.kind, table.getn(sq.units), sq.job.x, sq.job.z, sq.job.send)) end
    end
    local k = C.counts
    if st.L.commandV2 then
        local o = C.option
        LOG(string.format("Reforged AI: army %d command v2: body %d (%.0f mass), waiting %d; %d enemy groups; option %s at %.0f,%.0f (foretold: we lose %.0f, they %.0f); unseen %.0f; orders this minute: moves %d, charges %d, withdrawals %d",
            st.index, table.getn(C.body or {}), Strength(C.body or {}), table.getn(C.waiting or {}), table.getn(C.groups or {}), o and o.kind or 'none',
            o and o.x or 0, o and o.z or 0, o and o.lo or 0, o and o.lt or 0, C.unseen or 0, k.jobs, k.kite, k.broke)
            .. (st.L.bpShelled and string.format("; shelled %d (charges %d, backs %d); at their commander %d; dives %d", k.shelled or 0, k.shellCharges or 0, k.shellBacks or 0, k.snipe or 0, k.dive or 0) or ''))
        if st.L.r19Back then
            LOG(string.format('Reforged r19 army %d: called back to the hold in the last minute %d; dives %d', st.index, C.r19back or 0, k.dive or 0))
            C.r19back = nil
        end
        C.counts = { focus = 0, kite = 0, hurt = 0, broke = 0, jobs = 0 }
        return
    end
    LOG(string.format("Reforged AI: army %d command: map %d seen, %d remembered, their army taken as %.0f; %d jobs open; squads: %s; rally %d; orders this minute: focus %d, kite %d, hurt %d, broke off %d, new jobs %d",
        st.index, C.T.seen, C.T.remembered, C.unseen or 0, table.getn(C.jobs or {}), parts[1] and table.concat(parts, "; ") or "none",
        table.getn(C.rally or {}), k.focus, k.kite, k.hurt, k.broke, k.jobs))
    C.counts = { focus = 0, kite = 0, hurt = 0, broke = 0, jobs = 0 }
end

function Loop(st)
    local brain = st.brain
    local C = st.cmd
    local n = 0
    local errors = 0
    local function guard(name, fn)
        local ok, err = pcall(fn, st)
        if not ok then
            errors = errors + 1
            if errors <= 12 then WARN("Reforged AI: army " .. st.index .. ", command " .. name .. ": " .. tostring(err)) end
        end
    end
    -- (st.stopped: the army given back to its player, ai.lua's Stop)
    while not brain:IsDefeated() and not st.stopped do
        local think = Param(st, 'thinkTicks')
        local micro = Param(st, 'microTicks')
        -- (round 17, r17Quiet: twice as long between two thoughts while it is quiet, ThinkV2)
        if st.L.r17Quiet and C.quiet then think = think * 2 end
        if math.mod(n * micro, think) < micro then guard('think', Think) end
        guard('micro', Micro)
        -- (round 10, H1: reach-aware holding, its own clock of 1 s; round 11, N1: the same against their ships alone)
        if st.L.r10Hold then guard('hold', R10Hold) elseif st.L.r11Navy then guard('navy hold', R11Ships) end
        guard('say', Say)
        n = n + 1
        -- (round 17, r17Timing: WaitTicks(n) resumes n - 1 ticks later (src/script/threads.cpp, as the original), so
        -- WaitTicks(micro) gave micro every tick and a thought every 2 ticks; micro + 1 waits micro ticks: the clock of
        -- Defaults, micro every 0.2 s and a thought every 0.4 s)
        WaitTicks(st.L.r17Timing and micro + 1 or micro)
    end
end
