-- Reforged AI: the campaign, how the army goes out to win (ours, round 19, 2026-12-28; requested: "Think of unique ways
-- to improve the combat"; the level flag r19Push). Written for this project; nothing of it comes from another AI.
--
-- Why: from 8:00 the army's job was our half (command.lua, r12Army), a rule from a time when M28 had 2.4 times our army.
-- Nothing could order an attack: against LOUD on SCMP_007 117,000 mass of army stood at home at 40:00 against 12,000,
-- and none of 15 test fights was won. Here the army goes out, on what it knows and what the fight simulator foretells:
--   know     what they have: the army seen (threat.lua's memory), the roster (every land unit of theirs once, when first
--            seen, less what we destroyed), and what their extractors seen can have paid for; how long ago their base was
--            looked at. Fair: only what our side saw.
--   muster   the front (the body but a home share, with its anti-air) gathers in front of home.
--   march    by objectives: the nearest building of theirs that is no great detour on the way to their start, then their
--            start; those who run ahead wait for the middle; new units come after in waves, never one by one.
--   each step the simulator plays the front, where it stands, against everything known round the next objective; and
--            before it leaves, against all they are thought to have. Foretold bad: a step back along the way it came, to
--            meet the next wave; bad for long, or the front bled out for less than it killed: home, and the bar for the
--            next campaign goes up (a campaign that traded well lowers it).
--   kill     their commander, seen near the front, is what every unit in reach shoots at: its death ends the game.
-- Everything here is in id order; the same game gives the same orders on every PC.

local Threat = import('/moho64ui/reforged/threat.lua')
local Shadow = import('/moho64ui/reforged/shadow.lua')
local Dist = VDist2

K = {
    from = 4800,        -- ticks: not before 8:00 (command.lua's own strikes are the army's till then)
    think = 10,         -- ticks between two steps
    minMass = 2500,     -- the least front that goes out
    bar = 1.4,          -- our army over what they are thought to have, to go out
    barCap = 1.1,       -- the same once we stand at the unit cap (nothing more to wait for)
    capShare = 0.85,
    barUp = 1.25, barDown = 0.9, barMost = 2.5, barLeast = 1.1,
    hp = 0.75,          -- the front's health to go out
    homeShare = 0.1,    -- stays at home
    modelShare = 0.22,  -- of what their extractors can have made, the most that stands as land army
    rosterOld = 3000,   -- (r22Roster) ticks: with several enemies, one of theirs unseen so long counts half
    freshFor = 1800,    -- ticks: their base looked at this lately counts as known
    seenPad = 1.25,     -- what is seen, times this, once looked at
    survive = 0.35,     -- of our mass foretold to be left, to go out
    goOn = 0.0,         -- in the field: what is left of ours less theirs, over both, to go on
    musterTicks = 450, musterR = 45, musterShare = 0.75,
    coreR = 55,         -- a joiner this near the middle is of the front, more for a large one (4 x the root of its units)
    ahead = 26, aheadBack = 14, holdTicks = 80,   -- (who is this far ahead of the middle waits; 3.2 x the root of the units for a large front:
                        -- 250 units stand 45 deep, and with 26 half of them stood at any time: 230 of the way in ten minutes, game PB7)
    waveLeast = 1500, waveShare = 0.2,
    objR = 90, wayR = 60, memory = 600, detour = 70, startR = 60,
    regroupTicks = 600, regroupBack = 55, regroupMost = 3,
    bled = 0.45, restTicks = 900,
    stuckTicks = 400, stuckGain = 12, banTicks = 1800,
    thin = 170, seconds = 60, dt = 0.2,
    acuNear = 130, acuEvery = 30, acuReach = 90, acuTicks = 100,
    aaKeep = 4, aaBack = 10,
    allyR = 80,         -- an ally's army this near the front's middle fights beside it
    homeThreat = 0.5, homeR = 130,
}

local function Ground(x, z) return { x, GetTerrainHeight(x, z), z } end
local function Id(u)
    if u:BeenDestroyed() then return 0 end
    return tonumber(u:GetEntityId()) or 0
end
local function Ok(u) return u and not u.Dead and not u:BeenDestroyed() end
local Costs = {}
local function Cost(uid)
    local c = Costs[uid]
    if not c then
        c = (((__blueprints[uid] or {}).Economy) or {}).BuildCostMass or 0
        Costs[uid] = c
    end
    return c
end
local function Worth(u) return math.max(10, Cost(u:GetUnitId())) * u:GetHealth() / math.max(1, u:GetMaxHealth()) end
local function Mass(units)
    local s = 0
    for _, u in units do s = s + Worth(u) end
    return s
end
-- the middle of the units, by mass
local function Middle(units)
    local sx, sz, n = 0, 0, 0
    for _, u in units do
        local x, _, z = u:GetPositionXYZ()
        local w = math.max(10, Cost(u:GetUnitId()))
        sx, sz, n = sx + x * w, sz + z * w, n + w
    end
    if n == 0 then return nil end
    return sx / n, sz / n
end
local function Clock(tick) return string.format('%d:%02d', math.floor(tick / 600), math.mod(math.floor(tick / 10), 60)) end

local function New(st, tick)
    return { on = false, mode = 'home', roster = {}, rosterMass = 0, model = 0, tick = tick, bar = nil, ban = {}, trail = {}, looks = {},
        n = { began = 0, home = 0, back = 0, runs = 0 }, said = tick }
end

-- can this unit come to the place, or to one of the places round it? (a place under a building is a no to the engine)
local function Reach(u, x, z, r1, r2)
    if u:CanPathTo(Ground(x, z)) then return true end
    for _, r in { r1, r2 } do
        for i = 0, 7 do
            local a = i * math.pi / 4
            if u:CanPathTo(Ground(x + math.cos(a) * r, z + math.sin(a) * r)) then return true end
        end
    end
    return false
end

-- one of these units that walks on land only, the first of them; nil when none does
local Walks = {}
local function Walker(units)
    for _, u in units do
        if Ok(u) then
            local uid = u:GetUnitId()
            if Walks[uid] == nil then Walks[uid] = (((__blueprints[uid] or {}).Physics or {}).MotionType == 'RULEUMT_Land') end
            if Walks[uid] then return u end
        end
    end
end

-- which enemies the army can walk to (st.landPath is asked of the commander, who walks under water, and of any one enemy:
-- on SCMP_001, 005, 011 and 029 the front stood at the shore to the end of the game and every wave went after it). A yes
-- stays, the ground does not change; a no is asked again every 30 s, a building or a wall may have been in the way
local function Ways(st, P, body, tick)
    if P.wayTick and tick - P.wayTick < 300 then return end
    P.way, P.wayFoot = P.way or {}, P.wayFoot or {}
    local foot, u
    for _, e in st.enemies do
        if not (P.way[e.index] and P.wayFoot[e.index]) then
            -- (an army of hovering units alone: their own way, asked again until one walks among them)
            foot = foot or Walker(body)
            u = foot or body[1]
            if not Ok(u) then return end
            P.wayTick = tick
            local was = P.way[e.index]
            P.way[e.index], P.wayFoot[e.index] = Reach(u, e.x, e.z, 15, 30), foot and true or false
            if was ~= P.way[e.index] then LOG(string.format('Reforged r19 army %d: %s to the start of army %d %s', st.index, Clock(tick), e.index, P.way[e.index] and 'there is a way by land' or 'no way by land')) end
        end
    end
end

-- the nearest enemy the army can walk to, else the nearest (the fourth: whether it can; the fifth: which army)
local function Enemy(st)
    local ex, ez, best, can, who
    local way = (st.cmd and st.cmd.push and st.cmd.push.way) or {}
    for _, e in st.enemies do
        local d = Dist(e.x, e.z, st.x, st.z)
        local w = way[e.index] or false
        if (not best) or (w and not can) or (w == can and d < best) then ex, ez, best, can, who = e.x, e.z, d, w, e.index end
    end
    return ex, ez, best, can, who
end

local function Stat(st, name)
    local s = st.brain:GetArmyStat(name, 0)
    return (s and s.Value) or 0
end
-- (round 22, r22Cap: what our own hand let go at the unit limit is not lost in a fight)
local function Lost(st)
    return Stat(st, 'Units_MassValue_Lost') - (st.L.r22Cap and import('/moho64ui/reforged/eco/cap.lua').LetGoMass(st) or 0)
end

-- what a remembered unit of theirs is to the simulator (as command.lua's R12Rec: their mobile units taken as kiting)
local function Rec(m)
    return { uid = m.uid, x = m.x, z = m.z, hp = ((m.stats and m.stats.maxHp) or 1) * (m.hp or 1), enh = m.r12enh,
        kite = (m.mobile and not m.command) or nil }
end

-- ---- what they have ------------------------------------------------------------------------------------------------
local Yields = {}
local function Yield(uid)
    local y = Yields[uid]
    if y == nil then
        local bp = __blueprints[uid] or {}
        y = (bp.Economy or {}).ProductionPerSecondMass or 0
        Yields[uid] = y
    end
    return y
end

-- is this unit of theirs nearer to (ex, ez) than to another enemy's start? (with allies the others are our allies')
local function His(st, m, ex, ez)
    local d = Dist(m.x, m.z, ex, ez)
    for _, e in st.enemies do if Dist(m.x, m.z, e.x, e.z) < d then return false end end
    return true
end

-- in how many parts their army is taken: the enemies are shared out among us and our living allies, never less than one
-- enemy's part each. (In a four against four on SCMP_009 the team stood at 106,000 mass against 68,000 at 30:00 and each of
-- the four said "short", its own army against all four of theirs; the first went out at 32:39.) Alone against any number: 1
local function Shares(st)
    local us = 1
    for i, b in ipairs(ArmyBrains) do
        if i ~= st.index and IsAlly(st.index, i) and not ArmyIsCivilian(i) and not b:IsDefeated() then us = us + 1 end
    end
    return math.max(1, math.min(us, table.getn(st.enemies)))
end

-- (what a defeated army leaves in our memory is no objective: the front marched half a minute at a dead one's buildings)
local function Fallen(m)
    local b = m.army and ArmyBrains[m.army]
    return b and b:IsDefeated() and true or false
end

-- (r22Dead) what is counted by army; one that is out takes its roster with it, and of what we destroyed (one number for all
-- of them) the part its roster was of all rosters. When an ally has its units (threat.lua) all of it is that ally's, and as
-- much as the roster was is not counted a second time when they come in sight with their new ids (by.twice)
local function Out(st, P, fell)
    local by = P.by
    if not by then
        by = { roster = {}, model = {}, off = 0, twice = 0 }
        P.by = by
    end
    for i = 1, table.getn(ArmyBrains) do
        local heir = fell and fell[i]
        if (by.roster[i] or by.model[i]) and heir then
            local r = by.roster[i] or 0
            by.roster[heir] = (by.roster[heir] or 0) + r
            by.model[heir] = (by.model[heir] or 0) + (by.model[i] or 0)
            by.twice = by.twice + r
            by.roster[i], by.model[i] = nil, nil
        elseif (by.roster[i] or by.model[i]) and heir == false then
            local r = by.roster[i] or 0
            local gone = math.max(0, Stat(st, 'Enemies_MassValue_Destroyed') - by.off)
            by.twice = math.max(0, by.twice - r)
            by.off = by.off + math.min(r, gone * r / math.max(1, P.rosterMass))
            P.rosterMass = math.max(0, P.rosterMass - r)
            P.model = math.max(0, P.model - (by.model[i] or 0))
            by.roster[i], by.model[i] = nil, nil
        end
    end
    return by
end

-- (round 22, r22Roster) the roster kept unit by unit. It was every land unit seen once less ALL the mass we ever destroyed:
-- extractors, engineers, aircraft and buildings came off their army, and what we had destroyed before the counting began at
-- 8:00 as well: "roster 580" with 967 in plain sight. Now of each type as many come off as we saw die or as our side's own
-- count of kills says, and the units of an army that is out of the game. In a war of several sides what one enemy
-- took from another out of our sight stays on the list: a unit not seen for K.rosterOld counts half
local function Roster(st, T, P, tick)
    local R = P.r22
    if not R then
        R = { at = {}, list = {}, n = {}, dead = {}, off = {}, by = {}, fell = {}, types = {}, dust = {}, tick = -99 }
        P.r22 = R
    end
    if tick - R.tick < 10 then return R.mass or 0 end
    R.tick = tick
    -- (with r22Dead: an ally of a fallen army has its units, threat.lua Falls. They stay on the list as that ally's, their old ids
    -- die no death, and each of their new ids that comes in sight takes one of the kind off, or they stood there twice)
    local fell = T.forget and (T.fell or {}) or nil
    if fell then
        for i = 1, table.getn(ArmyBrains) do
            local heir = fell[i]
            if heir and not R.fell[i] then
                R.fell[i] = true
                for _, r in R.list do
                    if r.army == i then r.army, r.passed = heir, true end
                end
                local mine, his = R.by[i], R.by[heir] or {}
                if mine then
                    for _, uid in R.types do
                        if mine[uid] then his[uid] = (his[uid] or 0) + mine[uid] end
                    end
                    R.by[i], R.by[heir] = nil, his
                end
            end
        end
    end
    -- (out, and nobody has its units; not said while the threat map has not yet asked who has them)
    local function Fell(i)
        local b = i and ArmyBrains[i]
        return b and b:IsDefeated() and not (fell and fell[i] == nil) or false
    end
    for _, id in T.order do
        local m = T.mem[id]
        if m.land and m.mobile and not m.naval and not m.command and m.stats and m.stats.dps > 0 then
            -- (the dead stay in R.at till the threat map has forgotten them, up to 90 s: taken off at once they came back onto
            -- the list with the next look, and it stood at twice the truth from 30:00 on, 65,148 for 32,662 at 39:56, xc7_c500a)
            local r = R.at[id]
            if (not r) or (r.u ~= m.unit) then
                if fell then
                    for k, o in ipairs(R.list) do
                        if o.passed and o.uid == m.uid and (o.army == m.army or IsAlly(o.army, m.army)) then
                            table.remove(R.list, k)
                            R.n[m.uid] = R.n[m.uid] - 1
                            break
                        end
                    end
                end
                r = { u = m.unit, uid = m.uid, army = m.army, id = id }
                R.at[id] = r
                table.insert(R.list, r)
                if not R.n[m.uid] then
                    R.n[m.uid], R.dead[m.uid], R.off[m.uid] = 0, 0, 0
                    table.insert(R.types, m.uid)
                end
                R.n[m.uid] = R.n[m.uid] + 1
            end
            r.tick = m.tick
        end
    end
    -- (an army out of the game: its dead come off the count of the dead, its living off the list below)
    for i, b in ipairs(ArmyBrains) do
        if R.by[i] and not R.fell[i] and Fell(i) then
            R.fell[i] = true
            for _, uid in R.types do
                local d = R.by[i][uid] or 0
                R.n[uid], R.dead[uid], R.off[uid] = R.n[uid] - d, R.dead[uid] - d, R.off[uid] + d
            end
        end
    end
    -- (those seen to die, and those of a fallen army; what is left by type, the old ones at half)
    local keep, old = {}, {}
    local wars = table.getn(st.enemies) > 1
    for _, r in R.list do
        local out = Fell(r.army)
        if out or (r.u and r.u.Dead and tick - r.tick <= 30 and not r.passed and not Fallen(r)) then
            table.insert(R.dust, r)
            if out then R.n[r.uid] = R.n[r.uid] - 1 else
                R.dead[r.uid] = R.dead[r.uid] + 1
                local y = R.by[r.army or 0] or {}
                R.by[r.army or 0] = y
                y[r.uid] = (y[r.uid] or 0) + 1
            end
        else
            table.insert(keep, r)
            if wars and tick - r.tick > K.rosterOld then old[r.uid] = (old[r.uid] or 0) + 1 end
        end
    end
    R.list = keep
    -- (the dead the threat map has forgotten)
    local dust = {}
    for _, r in R.dust do
        if T.mem[r.id] then table.insert(dust, r) elseif R.at[r.id] == r then R.at[r.id] = nil end
    end
    R.dust = dust
    local sum = 0
    for _, uid in R.types do
        local kills = 0
        if categories[uid] then
            for i, b in ipairs(ArmyBrains) do
                if i == st.index or IsAlly(st.index, i) then kills = kills + (b:GetBlueprintStat('Enemies_Killed', categories[uid]) or 0) end
            end
        end
        local left = math.max(0, R.n[uid] - math.max(R.dead[uid], kills - R.off[uid]))
        sum = sum + (left - 0.5 * math.min(left, old[uid] or 0)) * math.max(10, Cost(uid))
    end
    R.mass = sum
    return sum
end

function Know(st, C, P, tick)
    local T = C.T
    local dt = tick - (P.knowTick or tick)
    if P.knowTick and dt < 10 then return P.know end
    P.knowTick = tick
    local seen, guns, inc = 0, 0, 0
    -- (r22Dead: the roster and the extractors' mass are kept by army as well, and an army's go with it: on SCMP_009
    -- (yr_n4_09a) the roster stood at 55,681 with one of the four enemies out)
    local by = P.dead and Out(st, P, T.fell)
    for _, id in T.order do
        local m = T.mem[id]
        if by and Fallen(m) then
            -- (nothing of theirs counts)
        elseif m.land and m.mobile and not m.naval and not m.command and m.stats and m.stats.dps > 0 then
            seen = seen + m.land * (m.hp or 1)
            if not P.roster[id] then
                P.roster[id] = true
                local new = m.land
                if by and by.twice > 0 then
                    new = math.max(0, m.land - by.twice)
                    by.twice = by.twice - (m.land - new)
                end
                P.rosterMass = P.rosterMass + new
                if by and m.army then by.roster[m.army] = (by.roster[m.army] or 0) + new end
            end
        end
        if not (by and Fallen(m)) then
            if m.guns and not m.mobile then guns = guns + m.guns end
            if m.uid and not m.mobile and m.eco then
                inc = inc + Yield(m.uid)
                if by and m.army then by.model[m.army] = (by.model[m.army] or 0) + Yield(m.uid) * dt / 10 end
            end
        end
    end
    P.model = P.model + inc * dt / 10
    -- their base looked at: five places, one of ours within 40 of each
    local ex, ez, _, _, goal = Enemy(st)
    if P.dead and P.goal ~= goal then
        -- (another enemy than the one it went to, who is out as a rule: the places round his start that were seen empty, the
        -- looks at his base and a march to his start are nothing to the new one. Army 3 of yr_n4_09a marched from 35:23 to
        -- 39:52 to the empty start of an army that was out)
        -- (between two who live, as the ways by land are found out: each keeps his own)
        if P.goal then
            P.bases = P.bases or {}
            local was = { ban = {}, sweep = P.sweep, looks = P.looks }
            for k = 0, 12 do
                was.ban[k] = P.ban['s' .. k]
                P.ban['s' .. k] = nil
            end
            P.bases[P.goal] = (not ArmyBrains[P.goal]:IsDefeated()) and was or nil
            local B = goal and P.bases[goal]
            P.sweep, P.looks = B and B.sweep, B and B.looks or {}
            for k = 0, 12 do P.ban['s' .. k] = B and B.ban[k] end
            if P.obj and P.obj.place then P.obj = nil end
            LOG(string.format('Reforged r19 army %d: %s from army %d to army %d', st.index, Clock(tick), P.goal, goal or 0))
        end
        P.goal = goal
    end
    local fresh = 0
    if ex then
        for i = 0, 4 do
            local a = i * math.pi / 2
            local x, z = ex, ez
            if i > 0 then x, z = ex + math.cos(a) * 45, ez + math.sin(a) * 45 end
            x, z = math.max(5, math.min(st.mapW - 5, x)), math.max(5, math.min(st.mapH - 5, z))
            if (st.brain:GetNumUnitsAroundPoint(categories.ALLUNITS - categories.STRUCTURE, Ground(x, z), 40, 'Ally') or 0) > 0 then P.looks[i] = tick end
            if P.looks[i] and tick - P.looks[i] <= K.freshFor then fresh = fresh + 1 end
        end
    end
    local roster = math.max(0, P.rosterMass - math.max(0, Stat(st, 'Enemies_MassValue_Destroyed') - (by and by.off or 0)))
    if st.L.r22Roster then roster = Roster(st, T, P, tick) end
    local model = P.model * K.modelShare
    -- (looked at lately: what is seen and the roster; else what their extractors can have paid for as well)
    local e = math.max(seen * K.seenPad, roster)
    if fresh < 3 then e = math.max(e, model) end
    P.shares = Shares(st)
    if P.shares > 1 and ex then
        -- (and never less than what is seen of the one it goes to)
        local his = 0
        for _, id in T.order do
            local m = T.mem[id]
            if m.land and m.mobile and not m.naval and not m.command and m.stats and m.stats.dps > 0 and His(st, m, ex, ez) then his = his + m.land * (m.hp or 1) end
        end
        e = math.max(e / P.shares, his * K.seenPad)
        -- (tried and taken out, 2026-12-29: no less than one enemy of our own income till 15:00, and no less than one enemy's part
        -- of what their extractors can have made. It kept the thin early attacks at home, army 4 of SCMP_022 seed 907 at 9:23, and
        -- the side that had it did worse, killed over lost .73 to 1.29 and .45 to 2.19: xac_l13, xac_l24)
    end
    P.know = { seen = seen, roster = roster, model = model, inc = inc, guns = guns, fresh = fresh, army = math.max(300, e) }
    return P.know
end

-- ---- the simulator --------------------------------------------------------------------------------------------------
-- every k-th unit of both sides when they are many (each kind keeps its share: the lists are by kind, then id)
local function Thin(recs, k)
    if k <= 1 then return recs end
    table.sort(recs, function(a, b)
        if a.uid ~= b.uid then return a.uid < b.uid end
        return (a.n or 0) < (b.n or 0)
    end)
    local out = {}
    local i = math.floor(k / 2)
    for _, r in recs do
        i = i + 1
        if i >= k then
            table.insert(out, r)
            i = 0
        end
    end
    return out
end

-- (with allies) their land army near the front fights the same fight: it counts on our side of the forecast. Three armies of a
-- team stood before one base at 28:22 on SCMP_009, each foretold to lose alone, and all three went back
local kArmy = false
local function WithAllies(st, units, x, z)
    kArmy = kArmy or (categories.MOBILE * categories.LAND - categories.ENGINEER - categories.COMMAND)
    local out
    for _, u in (st.brain:GetUnitsAroundPoint(kArmy, Ground(x, z), K.allyR, 'Ally') or {}) do
        if Ok(u) and u:GetArmy() ~= st.index and u:GetFractionComplete() == 1 then
            if not out then
                out = {}
                for _, o in units do table.insert(out, o) end
            end
            table.insert(out, u)
        end
    end
    return out or units
end

-- ours (units) moved up to `gap` short of (x, z) against their records there: the share of ours left, of theirs left,
-- and (left - left) / both; nil when it could not be played
local function Foretell(P, units, theirs, x, z, gap, ghost)
    local ours = Shadow.Seen(units)
    if not ours[1] then return nil end
    P.n.runs = P.n.runs + 1
    for i, r in ours do r.n = i end
    -- (round 20, r20Hold: a part of them waits at home, the rest stands at the line: played as if they had come together)
    if P.whole then import('/moho64ui/reforged/fortress.lua').Gather(ours) end
    local cx, cz, n = 0, 0, 0
    for _, r in ours do cx, cz, n = cx + r.x, cz + r.z, n + 1 end
    cx, cz = cx / n, cz / n
    local d = math.max(1, Dist(cx, cz, x, z))
    if d > gap then
        local f = (d - gap) / d
        local sx, sz = (x - cx) * f, (z - cz) * f
        for _, r in ours do r.x, r.z = r.x + sx, r.z + sz end
    end
    local recs = {}
    for i, m in theirs do
        local r = Rec(m)
        r.n = i
        table.insert(recs, r)
    end
    -- (what they are thought to have and nobody has seen: more of what was seen, or of our own kinds)
    if ghost and ghost > 0 then
        local pool = {}
        for _, r in recs do if r.kite then table.insert(pool, r) end end
        if not pool[1] then for _, r in ours do table.insert(pool, r) end end
        local pn, i, a = table.getn(pool), 0, 0
        while ghost > 0 and i < 400 do
            local p = pool[math.mod(i, pn) + 1]
            local c = math.max(20, Cost(p.uid))
            a = a + 2.4
            local rr = 6 + math.mod(i, 12)
            local full = ((__blueprints[p.uid] or {}).Defense or {}).MaxHealth or 100
            table.insert(recs, { uid = p.uid, x = x + math.cos(a) * rr, z = z + math.sin(a) * rr, hp = full, kite = true, n = 10000 + i })
            ghost = ghost - c
            i = i + 1
        end
    end
    if not recs[1] then return 1, 0, 1, 0, 0 end
    local k = math.ceil((table.getn(ours) + table.getn(recs)) / K.thin)
    ours, recs = Thin(ours, k), Thin(recs, k)
    if not ours[1] then return nil end
    if not recs[1] then return 1, 0, 1, 0, 0 end
    -- (round 20, r20Fore: by the newer fight model, Battle4)
    local ok, lo, lt, mo, mt = pcall(P.four and import('/moho64ui/reforged/fortress.lua').Fore or Shadow.GateRecs, ours, recs, { seconds = K.seconds, dt = K.dt })
    if not ok then
        if not P.warned then P.warned = true WARN('Reforged AI, the campaign: ' .. tostring(lo)) end
        return nil
    end
    if not lo then return nil end
    return (mo - lo) / math.max(1, mo), (mt - lt) / math.max(1, mt), ((mo - lo) - (mt - lt)) / math.max(1, mo + mt), lo * k, lt * k
end

-- everything of theirs that fights, remembered within r of (x, z) or of the line there from (fx, fz)
local function Around(T, x, z, r, fx, fz, wr, tick)
    local out = {}
    local dx, dz = x - (fx or x), z - (fz or z)
    local len2 = math.max(1, dx * dx + dz * dz)
    for _, id in T.order do
        local m = T.mem[id]
        local s = m.stats
        if s and s.dps > 0 and m.uid and (m.land or m.guns) and not m.naval and ((not m.mobile) or tick - m.tick <= K.memory) and not (m.guns and not m.mobile and s.range > 100) then
            local d = Dist(m.x, m.z, x, z)
            if d > r and fx then
                local f = math.max(0, math.min(1, ((m.x - fx) * dx + (m.z - fz) * dz) / len2))
                if Dist(m.x, m.z, fx + dx * f, fz + dz * f) <= wr then d = 0 end
            end
            if d <= r then table.insert(out, m) end
        end
    end
    return out
end

-- ---- the front ------------------------------------------------------------------------------------------------------
-- the army's split while a campaign runs (command.lua's Body asks it): the front, and those who wait at home
function Split(st, C, army)
    local front, waiting = {}, {}
    for _, u in army do
        if u.R19Front then table.insert(front, u) else table.insert(waiting, u) end
    end
    -- (all dead: the rest is the body again, and Run ends the campaign)
    if not front[1] then return army, {} end
    return front, waiting
end

local function Core(front)
    local core, join = {}, {}
    for _, u in front do
        if u.R19Join then table.insert(join, u) else table.insert(core, u) end
    end
    return core, join
end

local function March(P, units, x, z)
    if units[1] then
        IssueClearCommands(units)
        IssueAggressiveMove(units, Ground(x, z))
        for _, u in units do u.R19Hold = nil end
    end
end

local function Say(st, P, tick, text)
    LOG(string.format('Reforged r19 army %d: %s %s', st.index, Clock(tick), text))
end

local function End(st, C, P, tick, why)
    local lost = Lost(st) - P.lost0
    local killed = Stat(st, 'Enemies_MassValue_Destroyed') - P.killed0
    local good = killed >= lost
    P.bar = math.max(K.barLeast, math.min(K.barMost, (P.bar or K.bar) * (good and K.barDown or K.barUp)))
    Say(st, P, tick, string.format('the campaign ends (%s): out %d s, killed %.0f, lost %.0f; the bar is now %.2f', why, (tick - P.since) / 10, killed, lost, P.bar))
    for _, u in (C.body or {}) do
        if Ok(u) then u.R19Front, u.R19Join, u.R19Hold = nil, nil, nil end
    end
    for _, u in (P.aa or {}) do
        if Ok(u) then
            IssueClearCommands({ u })
            IssueMove({ u }, Ground(st.rx, st.rz))
            u.R19Aa = nil
        end
    end
    P.aa = {}
    P.on, P.mode, P.rest = false, 'home', tick + K.restTicks
    P.n.home = P.n.home + 1
    C.tx = nil   -- (the body's next order is given whatever it was)
end

-- their nearest building that is no great detour on the way to (ex, ez), and what it is worth
local function Building(T, P, cx, cz, ex, ez, d0, tick)
    local best, bestV
    for _, id in T.order do
        local m = T.mem[id]
        if not m.mobile and m.uid and (m.eco or m.guns or m.aa) and not m.naval and not Fallen(m) then
            local key = 'b' .. tostring(id)
            if not (P.ban[key] and P.ban[key] > tick) then
                local d = Dist(cx, cz, m.x, m.z)
                local way = d + Dist(m.x, m.z, ex, ez) - d0
                if way <= K.detour or d0 < 110 and d < 110 then
                    local v = d + 0.8 * way - math.min(40, (m.eco or 0) * 0.02)
                    if (not bestV) or v < bestV then best, bestV = { key = key, x = m.x, z = m.z, id = id }, v end
                end
            end
        end
    end
    return best, bestV
end

-- what is to be attacked next: such a building, else their start
local function Objective(st, C, P, cx, cz, tick)
    local ex, ez = Enemy(st)
    local d0 = Dist(cx, cz, ex, ez)
    local foot = Walker(C.body or {})
    for i = 1, 6 do
        local best, bestV = Building(C.T, P, cx, cz, ex, ez, d0, tick)
        if not best or not (bestV < d0 or d0 < 110) then break end
        if not foot or Reach(foot, best.x, best.z, 8, 16) then return best end
        -- (on another shore: not looked at again for a while)
        P.ban[best.key] = tick + K.banTicks
    end
    -- (none known: their start, then places round it until something is seen)
    local n = P.sweep or 0
    for i = 0, 12 do
        local k = math.mod(n + i, 13)
        local x, z = ex, ez
        if k > 0 then
            local ring = (k <= 6) and 45 or 95
            local a = k * math.pi / 3 + ((k > 6) and 0.5 or 0)
            x, z = ex + math.cos(a) * ring, ez + math.sin(a) * ring
        end
        local key = 's' .. k
        if x > 8 and z > 8 and x < st.mapW - 8 and z < st.mapH - 8 and not (P.ban[key] and P.ban[key] > tick) then
            return { key = key, x = x, z = z, place = true, k = k }
        end
    end
    return { key = 's0', x = ex, z = ez, place = true, k = 0 }
end

-- the anti-air goes with the front, a little behind its middle; a few stay home
local function AntiAir(st, P, cx, cz, x, z, tick)
    if P.aaTick and tick - P.aaTick < 30 then return end
    P.aaTick = tick
    local list = {}
    for _, u in (st.brain:GetListOfUnits(st.cats.mobileAA, false) or {}) do
        if Ok(u) and u:GetFractionComplete() == 1 and not u.R19Front and not u.R15Duel and not u.ReforgedGuard and not u.ReforgedHurt and not u.R20Away then table.insert(list, u) end
    end
    local ids = {}
    for _, u in list do ids[u] = Id(u) end
    table.sort(list, function(a, b) return ids[a] < ids[b] end)
    local out = {}
    local d = math.max(1, Dist(cx, cz, x, z))
    local bx, bz = cx - (x - cx) / d * K.aaBack, cz - (z - cz) / d * K.aaBack
    for i, u in list do
        if i > K.aaKeep then
            u.R19Aa = true
            table.insert(out, u)
            local ux, _, uz = u:GetPositionXYZ()
            local a = i * 2.4
            local r = 3 + math.mod(i, 5) * 3
            local tx, tz = bx + math.cos(a) * r, bz + math.sin(a) * r
            if Dist(ux, uz, tx, tz) > 18 then
                IssueClearCommands({ u })
                IssueMove({ u }, Ground(math.max(4, math.min(st.mapW - 4, tx)), math.max(4, math.min(st.mapH - 4, tz))))
            end
        end
    end
    P.aa = out
end

-- may it begin? (home not under attack, enough of us, healthy, over the bar, the simulator says it wins)
local function May(st, C, P, body, main, tick)
    if tick < K.from or (P.rest and tick < P.rest) then return false, 'rest' end
    local ex, ez, _, can = Enemy(st)
    if not can then return false, 'no way by land' end
    local k = P.know
    local mass = Mass(body) * (1 - K.homeShare)
    if mass < K.minMass then return false, 'small' end
    local full = 0
    for _, u in body do full = full + math.max(10, Cost(u:GetUnitId())) end
    if Mass(body) < K.hp * full then return false, 'hurt' end
    local cap = Stat(st, 'UnitCap_Current') / math.max(1, Stat(st, 'UnitCap_MaxCap'))
    local bar = P.bar or K.bar
    if cap >= K.capShare then bar = math.min(bar, K.barCap) end
    P.capNow = cap
    if mass < bar * k.army then return false, 'short' end
    -- (round 20, r20Scout: the scouts have looked first)
    if st.L.r20Scout and not import('/moho64ui/reforged/scoutwaves.lua').Ready(st, 'campaign', tick) then return false, 'the scouts are looking' end
    if P.simTick and tick - P.simTick < 100 then return false, P.simWhy or 'wait' end
    P.simTick = tick
    -- the whole of it: all their army known at one place half way, and the guns round their start behind it
    local theirs = Around(C.T, ex, ez, 5000, nil, nil, 0, tick)
    local known = 0
    local list = {}
    for _, m in theirs do
        if m.mobile then
            if P.shares <= 1 or His(st, m, ex, ez) then known = known + (m.land or 0) * (m.hp or 1) table.insert(list, m) end
        elseif Dist(m.x, m.z, ex, ez) < 110 then table.insert(list, m) end
    end
    -- (their mobile units are taken to have come together at their start)
    local moved = {}
    for i, m in list do
        if m.mobile then
            local a, r = i * 2.4, 8 + math.mod(i, 14)
            table.insert(moved, { uid = m.uid, x = ex + math.cos(a) * r, z = ez + math.sin(a) * r, stats = m.stats, hp = m.hp, r12enh = m.r12enh, mobile = true, command = m.command })
        else table.insert(moved, m) end
    end
    local left, theirsLeft, margin, lo, lt = Foretell(P, body, moved, ex, ez, 60, k.army - known)
    P.fore = { left = left, theirs = theirsLeft, margin = margin, lo = lo, lt = lt }
    if not left then P.simWhy = 'not played' return false, P.simWhy end
    if left < K.survive or theirsLeft > left then P.simWhy = string.format('foretold %.2f of ours, %.2f of theirs left', left, theirsLeft) return false, P.simWhy end
    P.simWhy = nil
    return true
end

local function Begin(st, C, P, body, gx, gz, tick)
    -- (a home share stays: those nearest home)
    local list = {}
    for _, u in body do
        local x, _, z = u:GetPositionXYZ()
        table.insert(list, { u = u, d = Dist(x, z, st.x, st.z), id = Id(u) })
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local total, home = Mass(body), 0
    local front = {}
    for _, it in list do
        local w = Worth(it.u)
        if home + w <= K.homeShare * total then home = home + w else
            it.u.R19Front = true
            it.u.R19Join, it.u.R19Hold = nil, nil
            table.insert(front, it.u)
        end
    end
    P.on, P.mode, P.since, P.modeTick = true, 'muster', tick, tick
    P.lost0, P.killed0 = Lost(st), Stat(st, 'Enemies_MassValue_Destroyed')
    P.sent, P.regroups, P.trail, P.obj, P.aa = Mass(front), 0, {}, nil, {}
    P.peak = nil
    P.gx, P.gz = gx, gz
    P.n.began = P.n.began + 1
    local k = P.know
    local f = P.fore or {}
    Say(st, P, tick, string.format('a campaign begins: front %d units, %.0f mass; theirs taken as %.0f (seen %.0f, roster %.0f, by their extractors %.0f, base looked at %d of 5), bar %.2f, unit cap %.0f%%; foretold %.2f of ours and %.2f of theirs left; muster at %.0f,%.0f',
        table.getn(front), P.sent, k.army, k.seen, k.roster, k.model, k.fresh, P.bar or K.bar, 100 * (P.capNow or 0), f.left or -1, f.theirs or -1, gx, gz))
    March(P, front, gx, gz)
    return front
end

-- the orders of a running campaign, once a second
local function Run(st, C, P, tick)
    local front = {}
    for _, u in (C.body or {}) do
        if Ok(u) and u.R19Front then table.insert(front, u) end
    end
    local core, join = Core(front)
    if not core[1] then return End(st, C, P, tick, 'no front left') end
    -- (tried and taken out, 2026-12-29: a front led by its main part, with stragglers made followers and a halt for them. It marched
    -- no faster, 42 and 25 a minute with it on SCMP_009, 74 and 51 without, and killed over lost was better on one map of six)
    local cx, cz = Middle(core)
    local coreMass = Mass(core)
    local ex, ez, d0, can = Enemy(st)
    -- (the one it could walk to is out of the game)
    if not can then return End(st, C, P, tick, 'no way by land to who is left') end
    local root = math.sqrt(table.getn(core))
    local coreR, ahead = math.max(K.coreR, 4 * root), math.max(K.ahead, 3.2 * root)
    -- those who came after and are here now
    for _, u in join do
        local x, _, z = u:GetPositionXYZ()
        if Dist(x, z, cx, cz) <= coreR then
            u.R19Join = nil
            if P.obj and P.mode == 'march' then March(P, { u }, P.obj.x, P.obj.z) end
        end
    end
    -- the next wave: those at home, once they are enough
    local wm = Mass(C.waiting or {})
    if wm >= math.max(K.waveLeast, K.waveShare * coreMass) and P.mode ~= 'muster' and not (P.homeUnder) then
        local go = {}
        for _, u in C.waiting do
            if Ok(u) then
                u.R19Front, u.R19Join = true, true
                table.insert(go, u)
                table.insert(C.body, u)
                table.insert(join, u)
            end
        end
        C.waiting = {}
        P.sent = P.sent + wm
        P.waveTick = nil
        Say(st, P, tick, string.format('a wave of %d (%.0f mass) goes after the front at %.0f,%.0f', table.getn(go), wm, cx, cz))
    end
    if join[1] and ((not P.waveTick) or tick - P.waveTick >= 100) then
        P.waveTick = tick
        March(P, join, cx, cz)
    end
    -- home under a heavy attack: back, unless we are nearer to their end than they to ours
    local hm = 0
    for _, m in Around(C.T, st.x, st.z, K.homeR, nil, nil, 0, tick) do if m.mobile then hm = hm + (m.land or 0) * (m.hp or 1) end end
    P.homeUnder = hm > 0.2 * wm + 300
    if hm > K.homeThreat * coreMass and Dist(cx, cz, ex, ez) > 0.35 * d0 then return End(st, C, P, tick, string.format('home attacked by %.0f', hm)) end
    -- bled out for less than it cost them
    local lost = Lost(st) - P.lost0
    local killed = Stat(st, 'Enemies_MassValue_Destroyed') - P.killed0
    -- (with the waves on their way: without them QA1's campaigns ended at 26:44 and 32:29, 60,219 of 133,904 "left" after 23,484
    -- lost, and QA7's at 39:58, 92,316 of 211,159 after 39,003)
    -- (against the most there ever was at once: the waves of ten minutes add up, and QF1's campaign went home at 34:41 with 97,956 at
    -- their door, 118,865 lost for 113,259 killed)
    local alive = coreMass + Mass(join)
    P.peak = math.max(P.peak or 0, alive)
    if alive < K.bled * P.peak and killed < 1.2 * lost then return End(st, C, P, tick, string.format('bled: %.0f of %.0f left', alive, P.peak)) end

    if P.mode == 'muster' then
        local near = {}
        for _, u in core do
            local x, _, z = u:GetPositionXYZ()
            if Dist(x, z, P.gx, P.gz) <= K.musterR then table.insert(near, u) end
        end
        if Mass(near) >= K.musterShare * coreMass or tick - P.modeTick >= K.musterTicks then
            P.mode, P.modeTick = 'march', tick
            P.obj = nil
        else
            AntiAir(st, P, P.gx, P.gz, ex, ez, tick)
            return
        end
    end

    if P.mode == 'back' then
        AntiAir(st, P, P.bx, P.bz, ex, ez, tick)
        if tick - P.modeTick < 100 then return end
        -- (the wave has come, or time is up: what is known round the next objective, played again)
        local o = P.obj or Objective(st, C, P, cx, cz, tick)
        local left, _, margin = Foretell(P, WithAllies(st, core, cx, cz), Around(C.T, o.x, o.z, K.objR, cx, cz, K.wayR, tick), o.x, o.z, 50)
        if left and margin >= 0.15 and left >= K.survive then
            P.mode, P.modeTick, P.obj = 'march', tick, nil
        elseif tick - P.modeTick >= K.regroupTicks then
            return End(st, C, P, tick, 'no way on foretold')
        else return end
    end

    -- (round 20, r20Hold: a front that stops does so on a point; while it stands there the orders are fortress.lua's)
    if st.L.r20Hold and import('/moho64ui/reforged/fortress.lua').Campaign(st, C, P, core, join, cx, cz, ex, ez, tick) then return end

    -- the march
    -- (the trail: where the front stood, every 25)
    local last = P.trail[table.getn(P.trail)]
    if (not last) or Dist(last[1], last[2], cx, cz) > 25 then table.insert(P.trail, { cx, cz }) end
    local o = P.obj
    if o then
        local gone = o.id and (not C.T.mem[o.id] or Fallen(C.T.mem[o.id]))
        local there = o.place and Dist(cx, cz, o.x, o.z) < 25
        if there then
            P.ban[o.key] = tick + K.banTicks
            P.sweep = (o.k or 0) + 1
        end
        if gone or there then o = nil end
    end
    if o and (not P.gainTick or tick - P.gainTick >= K.stuckTicks) then
        local d = Dist(cx, cz, o.x, o.z)
        if P.gainTick and P.gainD and P.gainD - d < K.stuckGain and P.gainKey == o.key and not (C.contactTick and tick - C.contactTick < 100) then
            P.ban[o.key] = tick + K.banTicks
            Say(st, P, tick, string.format('%s at %.0f,%.0f given up: %.0f away and no nearer', o.key, o.x, o.z, d))
            o = nil
        else P.gainTick, P.gainD, P.gainKey = tick, d, o.key end
    end
    local fresh = false
    if not o then
        o = Objective(st, C, P, cx, cz, tick)
        P.gainTick, P.gainD, P.gainKey = tick, Dist(cx, cz, o.x, o.z), o.key
        fresh = true
    end
    -- the step played ahead: every 2 s, or at a new objective
    if fresh or not P.playTick or tick - P.playTick >= 20 then
        P.playTick = tick
        local theirs = Around(C.T, o.x, o.z, K.objR, cx, cz, K.wayR, tick)
        local left, tl, margin, lo, lt = Foretell(P, WithAllies(st, core, cx, cz), theirs, o.x, o.z, 50)
        P.fore = { left = left, theirs = tl, margin = margin, lo = lo, lt = lt }
        if left and (margin < K.goOn or left < 0.2) then
            P.regroups = P.regroups + 1
            if P.regroups > K.regroupMost then return End(st, C, P, tick, string.format('turned back %d times', P.regroups)) end
            -- (back along the way it came)
            local bx, bz = st.rx, st.rz
            -- (round 20: to the newest point that stands)
            local px, pz
            if st.L.r20Hold then px, pz = import('/moho64ui/reforged/fortress.lua').Back(st, cx, cz) end
            if px then bx, bz = px, pz else
                for i = table.getn(P.trail), 1, -1 do
                    local t = P.trail[i]
                    if Dist(t[1], t[2], cx, cz) >= K.regroupBack then bx, bz = t[1], t[2] break end
                end
            end
            P.mode, P.modeTick, P.bx, P.bz, P.obj = 'back', tick, bx, bz, nil
            P.n.back = P.n.back + 1
            Say(st, P, tick, string.format('a step back to %.0f,%.0f from %.0f,%.0f: %d of theirs round %s, foretold %.2f of ours and %.2f of theirs left', bx, bz, cx, cz, table.getn(theirs), o.key, left, tl))
            IssueClearCommands(core)
            IssueMove(core, Ground(bx, bz))
            return
        end
    end
    -- (round 20, r20Shape: the front marches in the engine's formation: 'shape' while it does and has the orders, 'free' at the
    -- moment it is let go, nil when there is none; form.lua)
    local shape
    if st.L.r20Shape then shape = import('/moho64ui/reforged/form.lua').Step(st, P, core, o.x, o.z, fresh, tick) end
    if fresh or shape == 'free' then
        P.obj = o
        if shape ~= 'shape' then March(P, core, o.x, o.z) end
    end
    -- together: who runs ahead of the middle waits for it; who stands idle goes on
    if shape == 'shape' then
        -- (form.lua gives the orders, to those who stand idle too)
    elseif not (C.contactTick and tick - C.contactTick < 20) then
        local dm = Dist(cx, cz, o.x, o.z)
        local hold, go = {}, {}
        for _, u in core do
            local x, _, z = u:GetPositionXYZ()
            local d = Dist(x, z, o.x, o.z)
            if u.R19Hold then
                if d > dm - 0.55 * ahead or tick - u.R19Hold >= K.holdTicks then table.insert(go, u) end
            elseif d < dm - ahead and dm > 60 then
                table.insert(hold, u)
            elseif d > 12 and u:IsIdleState() then
                table.insert(go, u)
            end
        end
        if hold[1] then
            IssueClearCommands(hold)
            for _, u in hold do u.R19Hold = tick end
        end
        March(P, go, o.x, o.z)
    else
        local go = {}
        for _, u in core do
            if u.R19Hold or u:IsIdleState() then table.insert(go, u) end
        end
        March(P, go, o.x, o.z)
    end
    AntiAir(st, P, cx, cz, o.x, o.z, tick)
    -- their commander near the front: everything in reach at it, when the front wins against it and all round it
    if (not P.acuTick) or tick - P.acuTick >= K.acuEvery then
        P.acuTick = tick
        local acu
        for _, id in C.T.order do
            local m = C.T.mem[id]
            if m.command and tick - m.tick <= K.acuTicks and Ok(m.unit) and Dist(m.x, m.z, cx, cz) <= K.acuNear then acu = m break end
        end
        if acu then
            local left = Foretell(P, WithAllies(st, core, cx, cz), Around(C.T, acu.x, acu.z, 45, nil, nil, 0, tick), acu.x, acu.z, 25)
            if left and left >= 0.3 then
                local at = {}
                for _, u in core do
                    local x, _, z = u:GetPositionXYZ()
                    if Dist(x, z, acu.x, acu.z) <= K.acuReach and not (u.R19At == acu.unit and tick - (u.R19AtTick or 0) < 90) then table.insert(at, u) end
                end
                if at[1] then
                    if not P.killSaid or tick - P.killSaid > 300 then
                        P.killSaid = tick
                        Say(st, P, tick, string.format('their commander at %.0f,%.0f (health %.0f%%): %d go for it', acu.x, acu.z, 100 * (acu.hp or 0), table.getn(at)))
                    end
                    IssueClearCommands(at)
                    if tick - acu.tick <= 10 then IssueAttack(at, acu.unit) end
                    IssueAggressiveMove(at, Ground(acu.x, acu.z))
                    IssueAggressiveMove(at, Ground(o.x, o.z))
                    for _, u in at do u.R19At, u.R19AtTick, u.R19Hold = acu.unit, tick, nil end
                end
            end
        end
    end
end

-- (round 20: what fortress.lua, form.lua and scoutwaves.lua need of this file)
Kit = { K = K, Mass = Mass, Worth = Worth, Cost = Cost, Middle = Middle, Rec = Rec, Around = Around, Foretell = Foretell, Core = Core, March = March, AntiAir = AntiAir,
    Enemy = Enemy, Id = Id, Ok = Ok, Stat = Stat, Ground = Ground, Clock = Clock }

-- ---- what command.lua asks --------------------------------------------------------------------------------------------
-- once a thought (R12Choose): nil, no campaign (the body does what it did); else the option, and no orders but ours
-- (r19Parity: called from the start of the game)
function Watch(st, C, tick)
    if not C.push then C.push = New(st, tick) end
    C.push.dead = st.L.r22Dead or nil
    if Enemy(st) then Know(st, C, C.push, tick) end
end

-- (r22Roster: the roster alone from the start of the game)
function WatchRoster(st, C, tick)
    if not C.push then C.push = New(st, tick) end
    Roster(st, C.T, C.push, tick)
end

-- (the Survival modes: the waves come from the map's edges and the wave army has no base. The front marched at its empty
-- start and home stood open: 1,054 lost for 156 killed, then the same again. The army stays at home there, as in ui-105)
local Survival = nil
function NoBase()   -- (isle.lua asks too)
    if Survival == nil then
        local o = (ScenarioInfo or {}).Options or {}
        Survival = (o.ReforgedSurvival == 'on' or o.ReforgedRSurvival == 'on') and import('/moho64ui/reforged/survival_sim.lua').Active() or false
    end
    return Survival
end

function Step(st, C, body, bx, bz, main, gx, gz, tick)
    if NoBase() then return nil end
    local P = C.push
    if not P then
        P = New(st, tick)
        C.push = P
    end
    if not Enemy(st) then return nil end
    Ways(st, P, P.on and C.body or body, tick)
    P.four = st.L.r20Fore and true or nil
    P.dead = st.L.r22Dead or nil
    Know(st, C, P, tick)
    if tick - P.said >= 600 then
        P.said = tick
        local k = P.know
        local f = P.fore or {}
        Say(st, P, tick, string.format('%s; the body %.0f mass; theirs taken as %.0f (seen %.0f, roster %.0f, by their extractors %.0f of +%.0f, base looked at %d of 5), bar %.2f, unit cap %.0f%%; %s; foretold %.2f/%.2f; begun %d, back %d, home %d, runs %d',
            P.on and string.format('out, %s to %s', P.mode, P.obj and string.format('%s %.0f,%.0f from %.0f,%.0f', P.obj.key, P.obj.x, P.obj.z, bx, bz) or '-') or 'home', Mass(body), k.army, k.seen, k.roster, k.model, k.inc, k.fresh, P.bar or K.bar,
            100 * (P.capNow or 0), P.why or '-', f.left or -1, f.theirs or -1, P.n.began, P.n.back, P.n.home, P.n.runs))
    end
    if not P.on then
        local may, why = May(st, C, P, body, main, tick)
        P.why = why
        if not may or st.L.r19Push == 'log' then return nil end
        C.body = Begin(st, C, P, body, gx, gz, tick)
        P.runTick = tick
    elseif tick - (P.runTick or 0) >= K.think then
        P.runTick = tick
        Run(st, C, P, tick)
        if not P.on then return nil end
    end
    local o = P.obj or { x = P.bx or P.gx, z = P.bz or P.gz }
    return { kind = 'strike', key = 'r19push', x = o.x, z = o.z, own = true, score = 0, win = true, exchange = 99,
        lo = (P.fore and P.fore.lo) or 0, lt = (P.fore and P.fore.lt) or 0 }
end
