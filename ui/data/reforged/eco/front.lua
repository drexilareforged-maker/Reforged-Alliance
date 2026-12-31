-- Reforged AI: the point behind the army's line (ours, round 20: engineers move in behind the army and make
-- factories, point defence, anti-air and tier-2 artillery; the level flag r20Point).
-- archive/ai-plans/round-20-fortress.md, sections 7, 14 and 15. The army's part is fortress.lua (st.front); this file reads
-- it and writes st.front.stands (a finished gun or artillery of the point stands) and st.frontWorks:
--   { n, artillery (finished at this point), artOn, artDoing, given (tick until which the point is left alone), points, acct, spent }
--
-- What it does: two board jobs, 'front:build' (tier 2) and 'front:help' (tier 1), whose keys do not break while the army
-- goes from one point to the next (an engineer whose job is gone from the list for two looks is set free). A crew waits at
-- the point behind (the first time at home) while the army walks, and goes to P once it stands. What each of them does there is
-- told here, once a second: begin the next building of the plan, help one begun, else reclaim the wrecks round P.
--   plan, rich (income 80, body 3,300): radar, tier-2 gun, missile defence, anti-air, flak, a second gun; two tier-2 artillery
--     when income, body and energy allow it, straight after the first gun while enough of theirs is in reach; a shield
--     (the artillery only with r20Art=true)
--   plan, poor: tier-1 radar, gun, anti-air
--   beside it, by the helpers: the free mass points within 40, and a tier-1 land factory one point behind
-- Its money is an account of its own (12% of what is made since the first bound). Everything here is in id order.

local Dist = VDist2
local floor, max, min, mod, getn, insert, fmt = math.floor, math.max, math.min, math.mod, table.getn, table.insert, string.format

K = {
    income = 80, army = 3300,          -- for the tier-2 plan
    artIncome = 150, artArmy = 3,      -- for artillery: income; the body over the cost of one gun
    artEnergy = 0.5, shieldEnergy = 0.7,
    first = 1100, share = 0.12, shareFull = 0.25, full = 0.8,   -- the account
    targets = 1800, targetR = 115, targetMin = 50,              -- (section 15: the Reforged reach is 50 to 115)
    off = 10, lane = 6, spotGap = 12,  -- a building's place: this near its plan, out of the lane, off the mass points
    mexR = 40, facOut = 60, facNear = 40, facMost = 3, facStay = 900,   -- (facStay: so long at one point, and it gets its factory while the army is there)
    closeR = 170,                      -- their army this near the point keeps the crew from beginning anything
    guard = 6, guardShare = 0.08, guardR = 14, guardLeash = 40,
    runTicks = 600, bar = 900,
    idle = 200, idleMarch = 900, rest = 300,   -- an engineer with nothing to do this long is let go, and none is called for rest
    wrecks = 30, wreckLeast = 20,
    splash = 5, still = 30,
    bigR = 160, bigTicks = 1200, lineOut = 75,   -- their tier-3 mobile artillery: this near, seen in the last 2 min; not when the line is this far ahead
    keep = 2,                          -- of the crew that stay at a finished point (they mend it)
    event = 150,                       -- engineers that run within 15 s run from the same thing
    eyeOut = 15, eyeShort = 20, eyeTicks = 100,   -- the artillery's scout: ahead of the line, short of its target, a new one
    say = 300, late = 900, tries = 3,
}
-- the places, ahead of P (to the enemy) and to the side
local Slots = {
    radar = { 'radar', 1, -8, -9 }, gun1 = { 'gun1', 1, 18, 9 }, aa1 = { 'aa1', 1, 0, -9 },
    gunA = { 'gun2', 2, 20, 9 }, gunB = { 'gun2', 2, 20, -9 }, tmd = { 'tmd', 2, 6, 14 },
    artA = { 'art', 2, -2, 10 }, artB = { 'art', 2, -2, 22 }, flakA = { 'flak', 2, 2, -15 }, flakB = { 'flak', 2, -6, -17 },
    shield = { 'shield', 2, -10, 15 }, fac = { 'fac', 1, -4, -22 },
}

local function Ground(x, z) return { x, GetTerrainHeight(x, z), z } end
local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end
local function Id(u) return tonumber(u:GetEntityId()) or 0 end
local function Pos(u)
    local x, _, z = u:GetPositionXYZ()
    return x, z
end
local function Cost(id) return (((__blueprints[id] or {}).Economy) or {}).BuildCostMass or 0 end
local function Say(st, tick, s) LOG(fmt('Reforged r20 point army %d: %d:%02d %s', st.index, floor(tick / 600), mod(floor(tick / 10), 60), s)) end

-- st.front while the army covers its point and x, z is within r (45) of it; else nil
function Cover(st, x, z, r)
    local F = st.front
    if F and F.cover and F.x and x and Dist(x, z, F.x, F.z) <= (r or 45) then return F end
    return nil
end
-- is it an engineer of a point's crew?
function Crew(e)
    local k = e.EcoJob and e.EcoJob.key
    return type(k) == 'string' and string.sub(k, 1, 6) == 'front:'
end
-- x, z at a point (units made there wait there, not at home)
function Near(st, x, z)
    local F = st.front
    return F and F.x and Dist(x, z, F.x, F.z) <= 60 or false
end

-- ---- what is built ---------------------------------------------------------------------------------------------------
local Cats
local function Cat(kind)
    if not Cats then
        local c = categories
        local s = c.STRUCTURE
        Cats = { radar = s * c.RADAR * c.TECH1, gun1 = s * c.DEFENSE * c.DIRECTFIRE * c.TECH1, gun2 = s * c.DEFENSE * c.DIRECTFIRE * c.TECH2,
            aa1 = s * c.DEFENSE * c.ANTIAIR * c.TECH1, flak = s * c.DEFENSE * c.ANTIAIR * c.TECH2, tmd = s * c.ANTIMISSILE * c.TECH2,
            -- (tier-2 artillery does not carry DEFENSE)
            art = s * c.ARTILLERY * c.TECH2, shield = s * c.SHIELD * c.TECH2, fac = s * c.FACTORY * c.LAND * c.TECH1, mex = s * c.MASSEXTRACTION * c.TECH1 }
    end
    return Cats[kind]
end
-- the cheapest of a kind it can build
local function Pick(W, e, kind)
    local key = e:GetUnitId() .. kind
    local id = W.picks[key]
    if id == nil then
        id = false
        for _, b in EntityCategoryGetUnitList(Cat(kind)) do
            if e:CanBuild(b) and (not id or Cost(b) < Cost(id) or (Cost(b) == Cost(id) and b < id)) then id = b end
        end
        W.picks[key] = id
    end
    return id or nil
end
-- is point q behind the army's (nearer home by 20 at least)? (the numbers grow with every move, back too)
local function Behind(st, F, q) return Dist(q.x, q.z, st.x, st.z) < Dist(F.x, F.z, st.x, st.z) - 20 end
local function Tier(A, e) return A.Fact(e:GetUnitId()).tech or 1 end

local function Refuse(p, why)
    if not p.no[why] then
        p.no[why] = 0
        insert(p.why, why)
        table.sort(p.why)
    end
    p.no[why] = p.no[why] + 1
    p.waits = why
end

-- where a building of the plan goes: near its place, else the other side of the lane
local function PlaceFor(st, A, p, id, ahead, side, again)
    local mass = A.Spots().mass
    -- (an order that came to nothing, our own units on the place: the other side the next time)
    local f = (mod(again or 0, 2) == 1) and -1 or 1
    for _, s in { f, -f } do
        for out = 0, 6, 3 do
            local sd = (side + (side > 0 and out or -out)) * s
            local wx, wz = p.x + p.dx * ahead - p.dz * sd, p.z + p.dz * ahead + p.dx * sd
            local x, z = A.FindPlace(st, id, wx, wz, 0, 3, true)
            if x and Dist(x, z, wx, wz) <= K.off and GetTerrainHeight(x, z) >= GetSurfaceHeight(x, z) - 0.01 then
                local off = math.abs(-(x - p.x) * p.dz + (z - p.z) * p.dx)
                local ok = off >= K.lane
                for _, m in mass do
                    if ok and math.abs(m.x - x) < K.spotGap and math.abs(m.z - z) < K.spotGap and Dist(m.x, m.z, x, z) < K.spotGap then ok = false end
                end
                if ok then return x, z end
            end
        end
    end
    return nil
end

-- ---- the works --------------------------------------------------------------------------------------------------------
-- what stands, what is begun, what is lost; and the spent mass
local function Follow(st, W, tick)
    local spent = W.spentOld
    W.doing = 0
    for _, p in W.points do
        local keep = {}
        p.live, p.art, p.guns = {}, 0, 0
        for _, w in p.works do
            local on = true
            if not w.u then
                for _, u in (st.brain:GetUnitsAroundPoint(categories.STRUCTURE, Ground(w.x, w.z), 2, 'Ally') or {}) do
                    if not Gone(u) and u:GetUnitId() == w.id and u:GetArmy() == st.index then w.u = u u.R20Front = true break end
                end
                -- (an order not begun: its builder dead, at other work or idle, or 90 s gone)
                if not w.u and (Gone(w.eng) or w.eng.ReforgedJob ~= w.job or tick - w.tick > K.late or (tick - w.tick > 30 and w.eng:IsIdleState())) then
                    on = false
                    p.fail[w.slot] = (p.fail[w.slot] or 0) + 1
                    Refuse(p, 'order lost')
                end
            elseif Gone(w.u) then
                on = false
                p.lost = p.lost + w.cost * w.frac
                p.spentGone = p.spentGone + w.cost * w.frac
                if w.kills then p.kills[w.kind] = (p.kills[w.kind] or 0) + w.kills end
                if w.done then p.lostN = p.lostN + 1 end
            end
            local t0 = p.t0 or p.made
            if on then
                w.frac = w.u and w.u:GetFractionComplete() or 0
                if w.frac >= 1 and not w.done then
                    w.done = true
                    p.built = p.built + 1
                    if (w.kind == 'gun1' or w.kind == 'gun2') and not p.firstGun then p.firstGun = tick - t0 end
                    if w.kind == 'art' then p.artT = p.artT or (tick - t0) end
                    Say(st, tick, fmt('point %d: %s %s stands, %d s after the army came', p.n, w.slot, w.id, (tick - t0) / 10))
                end
                if w.done and w.u.GetStat and mod(floor(tick / 10), 5) == 0 then
                    local s = w.u:GetStat('KILLS', 0)
                    w.kills = s and s.Value or 0
                end
                p.live[w.slot] = w
                if w.done then
                    if w.kind == 'art' then p.art = p.art + 1 end
                    if w.kind == 'art' or w.kind == 'gun1' or w.kind == 'gun2' then p.guns = p.guns + 1 end
                else W.doing = W.doing + 1 end
                -- (extractors are the economy's; an order counts whole)
                if w.kind ~= 'mex' then spent = spent + w.cost end
                insert(keep, w)
            end
        end
        p.works = keep
        spent = spent + p.spentGone
    end
    W.spent = spent
end

local function Money(st, W, tick)
    local made = 0
    for _, name in { 'Economy_TotalProduced_Mass', 'Economy_Reclaimed_Mass' } do
        local s = st.brain:GetArmyStat(name, 0)
        made = made + ((s and s.Value) or 0)
    end
    if W.made then W.acct = W.acct + max(0, made - W.made) * ((st.massRatio or 0) > K.full and K.shareFull or K.share) end
    W.made = made
    W.inc = W.inc and (W.inc * 0.95 + (st.massIn or 0) * 0.05) or (st.massIn or 0)
end

-- what a point did since the army took it (up again): the end line has it, and every status line, for the points that still
-- stand when the game ends. Two shares of the time: 'open' = the army stands there and does not cover it, 'march' = it is gone
-- on (the first form counted only the first and called it "without cover 0%"; the check of 2026-12-28)
local function Sum(p, tick)
    local g, a = (p.kills.gun1 or 0) + (p.kills.gun2 or 0), p.kills.art or 0
    local spent = p.spentGone
    for _, w in p.works do
        if w.kind == 'art' then a = a + (w.kills or 0) elseif w.kind == 'gun1' or w.kind == 'gun2' then g = g + (w.kills or 0) end
        if w.kind ~= 'mex' then spent = spent + w.cost * w.frac end
    end
    local no = {}
    for _, k in p.why do insert(no, k .. ' ' .. p.no[k]) end
    return fmt('held %d s, open %d%%, march %d%%, first gun %s, first artillery %s, built %d, lost %d (%.0f mass), spent %.0f, runs %d in %d scares (on the way %d), engineers dead %d, mended %d, wrecks %d, kills by guns %d, by artillery %d; artillery looks %d, target known %d, seen %d, fired %d; refused: %s',
        (tick - (p.t0 or tick)) / 10, 100 * p.bare / max(1, p.looks), 100 * p.march / max(1, p.looks), p.firstGun and fmt('%d s', p.firstGun / 10) or 'never',
        p.artT and fmt('%d s', p.artT / 10) or 'never', p.built, p.lostN, p.lost, spent - p.spent0, p.runs, p.scares, p.away, p.dead, p.mends, p.reclaims, g - p.kills0, a - p.artKills0,
        p.aLooks, p.aKnown, p.aSeen, p.aFired, no[1] and table.concat(no, ', ') or 'none'), spent, g, a
end
-- the counters of a point the army takes (a place it comes back to began with the last visit's: lab game xpD6 told one place four times)
local function Fresh(p, n)
    p.n, p.ended, p.t0, p.given, p.lastRun, p.scare, p.waits, p.artNo = n, nil, nil, nil, nil, nil, nil, nil
    p.firstGun, p.artT = nil, nil
    p.fail, p.no, p.why = {}, {}, {}
    for _, k in { 'built', 'lost', 'lostN', 'runs', 'scares', 'away', 'dead', 'bare', 'march', 'looks', 'aLooks', 'aKnown', 'aSeen', 'aFired', 'reclaims', 'mends', 'spent0', 'kills0', 'artKills0' } do p[k] = 0 end
    local _, spent, g, a = Sum(p, 0)
    p.spent0, p.kills0, p.artKills0 = spent, g, a
    p.visit = (p.visit or 0) + 1
end
local function EndLine(st, p, tick, why)
    if p.ended then return end
    p.ended = true
    local text = Sum(p, tick)
    Say(st, tick, fmt('point %d (place %d, visit %d) ends (%s): %s', p.n, p.place, p.visit, why, text))
end

local Reach = {}
local function ReachOf(id)
    local r = Reach[id]
    if not r then
        r = { K.targetMin, K.targetR }
        for _, wp in (__blueprints[id].Weapon or {}) do
            if (wp.MaxRadius or 0) > 60 and (wp.Damage or 0) > 0 then r = { wp.MinRadius or 0, wp.MaxRadius } break end
        end
        Reach[id] = r
    end
    return r
end

-- ---- what is known of the enemy ----------------------------------------------------------------------------------------
-- mass of what stands still within reach of the artillery, from where it stands or would stand (section 15: 50 to 115; the
-- first form counted to 128 from P), and of what moves there and was seen in the last minute; aircraft; tier-3 mobile artillery
local function Look(st, W, p, tick)
    if W.lookTick and tick - W.lookTick < 50 then return end
    W.lookTick = tick
    local T = st.cmd and st.cmd.T
    if not T then return end
    local r = W.artId and ReachOf(W.artId) or { K.targetMin, K.targetR }
    local a = p.live.artA
    local ax, az = p.x + p.dx * Slots.artA[3] - p.dz * Slots.artA[4], p.z + p.dz * Slots.artA[3] + p.dx * Slots.artA[4]
    if a then ax, az = a.x, a.z end
    local stand, near, air, big, gunship = 0, 0, st.enemyAir and true or false, false, false
    local close = 0
    for _, id in T.order do
        local m = T.mem[id]
        if m.air then
            air = true
            if m.uid and EntityCategoryContains(categories.GROUNDATTACK, m.uid) then gunship = true end
        elseif m.x and not m.naval then
            local d = Dist(m.x, m.z, ax, az)
            if m.mobile and d <= K.closeR and tick - m.tick <= 600 then close = close + (m.land or 0) * (m.hp or 1) end
            if d <= r[2] and d >= max(r[1], K.targetMin) then
                if not m.mobile or ((m.land or 0) > 0 and tick - (m.moved or tick) >= 50) then stand = stand + Cost(m.uid) * (m.hp or 1)
                elseif tick - m.tick <= 600 then near = near + (m.land or 0) * (m.hp or 1) end
            end
            if m.mobile and d <= K.bigR and tick - m.tick <= K.bigTicks and m.stats and m.stats.range >= 85 and m.uid and EntityCategoryContains(categories.TECH3 * categories.INDIRECTFIRE, m.uid) then big = true end
        end
    end
    W.stand, W.near, W.air, W.big, W.gunship, W.close = stand, near, air, big, gunship, close
end

-- the plan in its order: slot names
local function Plan(st, W, F, p, t2crew, tick)
    local out = {}
    if not p.rich and W.inc >= K.income and F.mass >= K.army then p.rich = true end
    if not p.rich then return { 'radar', 'gun1', 'aa1' } end
    insert(out, 'radar')
    -- (no tier-2 engineer came in half a minute: a tier-1 gun meanwhile)
    if t2crew == 0 and tick - p.t0 > 300 and not p.live.gunA then insert(out, 'gun1') end
    if W.air then insert(out, 'aa1') end
    insert(out, 'gunA')
    -- (two are always meant: one does not break a tier-2 shield)
    if not W.artOn and W.artCost and W.inc >= K.artIncome and F.mass >= K.artArmy * W.artCost and (st.energyRatio or 0) >= K.artEnergy then
        W.artOn = p.n
        if st.L.r20Art then Say(st, tick, fmt('artillery from point %d on: income %.0f, body %.0f, standing targets in reach %.0f', p.n, W.inc, F.mass, W.stand or 0)) end
    end
    -- (r20Art=true: with artillery. Without it by itself: section 15 keeps it only if games with it beat those without. Ten pairs: better in
    -- 2, worse in 5, the same in 3 where none was built; 1.33 against 1.35 in all; the 16 pieces killed 1,074 of mass and cost 1,500 to 2,100 each)
    -- (what keeps it out is told: in lab game xpD6 it was left out for their launchers with 17,900 of targets in reach, and no line said so)
    local no
    if not st.L.r20Art then no = 'switched off'
    elseif not W.artOn then no = not W.artCost and 'no tier-2 engineer yet' or W.inc < K.artIncome and 'income' or F.mass < K.artArmy * W.artCost and 'body' or 'energy'
    elseif W.body < K.artArmy * W.artCost * 0.6 then no = 'body'
    elseif W.big and Dist(p.x, p.z, F.lx, F.lz) < K.lineOut then no = 'their tier-3 artillery' end
    if no ~= p.artNo then
        p.artNo = no
        if W.artOn and st.L.r20Art then Say(st, tick, fmt('point %d: artillery %s, %.0f standing in reach', p.n, no and 'held back: ' .. no or 'in the plan', W.stand or 0)) end
    end
    if no and st.L.r20Art and not p.live.artA then
        local k = 'artillery: ' .. no
        if not p.no[k] then p.no[k] = 0 insert(p.why, k) table.sort(p.why) end
        p.no[k] = p.no[k] + 1
    end
    -- (much in reach: the pair straight after the first gun. Pit 1: missile defences only delay the launchers that see it, so it does not
    -- wait for them. Else after the other works, section 7; the first form left it out below 1,800 and built none in 18 games)
    W.aim = (W.stand or 0) + (W.near or 0) >= K.targets
    if not no and W.aim then insert(out, 'artA') insert(out, 'artB') end
    insert(out, 'tmd')
    if not W.air then insert(out, 'aa1') end
    insert(out, 'flakA')
    if W.gunship then insert(out, 'flakB') end
    insert(out, 'gunB')
    if (st.energyRatio or 0) >= K.shieldEnergy and p.guns > 0 then insert(out, 'shield') end
    -- (last: what waits for money holds up what comes after it)
    if not no and not W.aim then insert(out, 'artA') insert(out, 'artB') end
    return out
end

-- ---- the crew ---------------------------------------------------------------------------------------------------------
local function Safety() return import('/moho64ui/reforged/eco/safety.lua') end

local function Begin(st, A, W, p, e, slot, x, z, kind, id, tick)
    if not A.Build(st, e, 'front', id, x, z, 600) then return false end
    local w = { slot = slot, kind = kind, id = id, x = x, z = z, cost = Cost(id), tick = tick, eng = e, job = e.ReforgedJob, frac = 0 }
    insert(p.works, w)
    p.live[slot] = w
    W.doing = W.doing + 1
    W.spent = W.spent + (kind ~= 'mex' and w.cost or 0)
    e.R20Work = w
    return true
end

-- a slot of the plan by this engineer; true when ordered
local function Try(st, A, W, F, p, e, slot, tick)
    local s = Slots[slot]
    if (p.fail[slot] or 0) >= K.tries then return false end
    local id = Pick(W, e, s[1])
    if not id then return false end
    local art = s[1] == 'art'
    -- (fortress.lua: nothing of theirs near for 15 s)
    if art and F.taken == false then Refuse(p, 'not calm') return false end
    if (st.energyRatio or 0) < (art and K.artEnergy or 0.1) and Cost(id) > 300 then Refuse(p, 'energy') return false, true end
    -- (once artillery is allowed the account may go into debt by a pair; for the artillery itself only when it has targets. In lab
    -- game xpcC1 the first point cost 6,390 by 18:50 beside a body of 7,500, with nothing in reach all game)
    if W.acct + (W.artOn and (W.aim or not art) and 2 * W.artCost or 0) - W.spent < Cost(id) * 0.99 then Refuse(p, 'money') return false, true end
    -- (their army near the point, seen in the last minute; all of it wherever it was kept a crew of seven waiting beside a body of
    -- 7,100 with nothing of theirs in reach, lab game FB009-4701s1)
    if (W.close or 0) > (W.ours or F.mass) then Refuse(p, 'their army') return false, true end
    if not Safety().MayGo(st, A, e, p.x, p.z) then Refuse(p, 'danger') return false, true end
    local x, z = PlaceFor(st, A, p, id, s[3], s[4], p.fail[slot])
    if not x then
        p.fail[slot] = (p.fail[slot] or 0) + 1
        Refuse(p, 'no place')
        return false
    end
    if not Safety().MayGo(st, A, e, x, z) then Refuse(p, 'danger') return false, true end
    return Begin(st, A, W, p, e, slot, x, z, s[1], id, tick)
end

-- a free mass point near the point
local function TryMex(st, A, W, p, e, tick)
    local id = Pick(W, e, 'mex')
    if not id then return false end
    local ex, ez = Pos(e)
    local best, bd
    for _, m in A.Spots().mass do
        local slot = 'mex' .. floor(m.x) .. ':' .. floor(m.z)
        if Dist(m.x, m.z, p.x, p.z) <= K.mexR and not p.live[slot] and (p.fail[slot] or 0) < K.tries then
            local d = Dist(m.x, m.z, ex, ez)
            if (not bd or d < bd) and st.brain:CanBuildStructureAt(id, Ground(m.x, m.z)) then best, bd = { m.x, m.z, slot }, d end
        end
    end
    if not best then return false end
    for _, r in st.reserved do
        if (r.untilTick or 0) > tick and math.abs(r.x - best[1]) < 2 and math.abs(r.z - best[2]) < 2 then return false end
    end
    if not Safety().MayGo(st, A, e, best[1], best[2]) then return false end
    return Begin(st, A, W, p, e, best[3], best[1], best[2], 'mex', id, tick)
end

-- a tier-1 land factory at a point behind the newest, or at the newest where the army has stood for K.facStay with two guns up (it
-- stayed at its first line for up to 15 minutes, and none of these points got one: lab round V59); 60 or more from home, three at most
local function FacPoint(st, W, F, tick)
    local n = 0
    for _, q in W.points do if q.live and q.live.fac then n = n + 1 end end
    if n >= K.facMost then return nil end
    for _, q in W.points do
        local ripe = Behind(st, F, q) and q.guns > 0
            or q == W.point and q.t0 and F.state == 'stand' and F.cover and q.guns >= 2 and tick - q.t0 >= K.facStay
        if ripe and not q.live.fac and (q.fail.fac or 0) < K.tries and Dist(q.x, q.z, st.x, st.z) >= K.facOut then
            local near = false
            for _, f in (st.factories or {}) do
                if not Gone(f) then
                    local x, z = Pos(f)
                    if Dist(x, z, q.x, q.z) < K.facNear then near = true end
                end
            end
            if not near then return q end
        end
    end
    return nil
end
local function TryFactory(st, A, W, F, e, tick)
    if W.facTick and tick - W.facTick < 300 then return false end
    local q = FacPoint(st, W, F, tick)
    if not q then return false end
    local id = Pick(W, e, 'fac')
    W.facTick = tick
    if not id or W.acct + (W.artOn and 2 * W.artCost or 0) - W.spent < Cost(id) then return false end
    local x, z = PlaceFor(st, A, q, id, Slots.fac[3], Slots.fac[4])
    if not x then
        q.fail.fac = (q.fail.fac or 0) + 1
        return false
    end
    return Safety().MayGo(st, A, e, x, z) and Begin(st, A, W, q, e, 'fac', x, z, 'fac', id, tick) or false
end

-- the works under way at p it could help: the furthest in the plan's order
local function Help(st, A, W, p, e, tick)
    local ex, ez = Pos(e)
    local best
    for _, w in p.works do
        if not w.done and w.kind ~= 'mex' and (not best or w.cost > best.cost) and not (w.eng == e) then best = w end
    end
    if not best then return false end
    if Dist(ex, ez, best.x, best.z) > 30 and not Safety().MayGo(st, A, e, best.x, best.z) then Refuse(p, 'danger') return false end
    IssueClearCommands({ e })
    if best.u then IssueRepair({ e }, best.u) elseif not Gone(best.eng) then IssueGuard({ e }, best.eng) else return false end
    e.R20Work = best
    e.R20Begun = best.u and true or false
    e.ReforgedJob = { kind = 'front', id = best.id, x = best.x, z = best.z, tick = st.tick, front = true }
    return true
end

-- the wrecks round the point, while the store has room
local function Wrecks(st, A, p, e, tick)
    if (st.massRatio or 1) >= 0.8 or (e.R20Wreck and tick - e.R20Wreck < 50) then return false end
    e.R20Wreck = tick
    local ex, ez = Pos(e)
    if Dist(ex, ez, p.x, p.z) > 45 then ex, ez = p.x, p.z end
    local list = {}
    for _, r in (GetReclaimablesInRect(Rect(ex - K.wrecks, ez - K.wrecks, ex + K.wrecks, ez + K.wrecks)) or {}) do
        if IsProp(r) and not r:BeenDestroyed() then
            local m = A.PropMass(r)
            if m >= K.wreckLeast then
                local q = r:GetPosition()
                insert(list, { r = r, v = m / (10 + Dist(q[1], q[3], ex, ez)), id = tonumber(r:GetEntityId()) or 0, k = tostring(r:GetEntityId()) })
            end
        end
    end
    if not list[1] then return false end
    table.sort(list, function(a, b)
        if a.v ~= b.v then return a.v > b.v end
        return a.k < b.k
    end)
    IssueClearCommands({ e })
    for i = 1, min(4, getn(list)) do IssueReclaim({ e }, list[i].r) end
    e.R20Work = nil
    p.reclaims = p.reclaims + 1
    return true
end

-- a finished work of the point that is hurt
local function Mend(p, e, tick)
    for _, w in p.works do
        if w.done and not Gone(w.u) and w.kind ~= 'mex' and w.u:GetHealth() < 0.9 * w.u:GetMaxHealth() then
            IssueClearCommands({ e })
            IssueRepair({ e }, w.u)
            e.R20Work, e.R20Wreck = nil, tick
            p.mends = p.mends + 1
            return true
        end
    end
    return false
end

-- one engineer of the crew: what now? (called for those with nothing to do)
local function Task(st, A, W, F, p, e, plan, t1n, tick)
    local tier = Tier(A, e)
    local open = p.t0 and F.cover and F.state == 'stand' and not (p.given and p.given > tick)
    if open then
        if W.doing < (W.crewN >= 6 and 3 or 2) then
            local held = false
            for pass = 1, 2 do
                if held then break end
                for _, slot in plan do
                    -- (first a tier-2 engineer leaves the tier-1 buildings to the helpers, when there are any)
                    if not p.live[slot] and not (pass == 1 and tier >= 2 and t1n > 0 and Slots[slot][2] == 1) then
                        local ok, stop = Try(st, A, W, F, p, e, slot, tick)
                        if ok then return true end
                        if stop then held = true break end
                    end
                end
            end
        end
        if tier == 1 and p.built > 0 and TryMex(st, A, W, p, e, tick) then return true end
        if (tier == 1 or t1n == 0) and TryFactory(st, A, W, F, e, tick) then return true end
        if Help(st, A, W, p, e, tick) then return true end
        if Mend(p, e, tick) then return true end
        if Wrecks(st, A, p, e, tick) then return true end
    elseif F.state == 'bound' then
        -- (waiting at the point behind: its factory)
        if TryFactory(st, A, W, F, e, tick) then return true end
    elseif p.t0 and (F.cover or F.state == 'march') and not (p.given and p.given > tick) then
        if Help(st, A, W, p, e, tick) or Mend(p, e, tick) or (F.state == 'march' and TryFactory(st, A, W, F, e, tick)) then return true end
    end
    return false
end

-- where the crew waits while the army walks: the place behind where it stood last (bounds follow each other in half a minute, and from
-- home the crew came to none of them in time), else home's side to the enemy
local function WaitPlace(st, W, F)
    local best, bd
    for _, q in W.points do
        if (q.guns > 0 or q.stood) and Behind(st, F, q) then
            local d = Dist(q.x, q.z, F.x, F.z)
            if not bd or d < bd then best, bd = q, d end
        end
    end
    if best then return best.x, best.z end
    return st.x + F.dx * 12, st.z + F.dz * 12
end

local function CrewStep(st, A, W, F, p, tick)
    -- (who was of the crew at the last look and is not any more: dead, or ran)
    for _, e in W.crew do
        if Gone(e) then p.dead = p.dead + 1
        elseif not Crew(e) and e.EcoRunTick and e.EcoRunTick ~= e.R20Ran and tick - e.EcoRunTick <= 40 then
            e.R20Ran = e.EcoRunTick
            local x, z = Pos(e)
            -- (of those at the point: on the way they run from raiders, which says nothing of the point; lab game xpT7)
            if Dist(x, z, p.x, p.z) > 45 then p.away = p.away + 1
            else
                p.runs = p.runs + 1
                -- (who runs within 15 s of the last runs from the same thing: ten of the 22 bars of the panels were two engineers in one scare)
                if not p.lastRun or tick - p.lastRun > K.event then
                    p.scares = p.scares + 1
                    if p.scare and tick - p.scare < K.runTicks and not (p.given and p.given > tick) then
                        p.given = tick + K.bar
                        Say(st, tick, fmt('point %d left alone for %d s: the engineers ran twice in %d s', p.n, K.bar / 10, (tick - p.scare) / 10))
                    end
                    p.scare = tick
                end
                p.lastRun = tick
            end
        end
    end
    local crew = {}
    for _, e in (st.engineers or {}) do
        if not Gone(e) and Crew(e) then insert(crew, e) end
    end
    table.sort(crew, function(a, b) return Id(a) < Id(b) end)
    W.crew, W.crewN = crew, getn(crew)
    local t1n, t2n = 0, 0
    for _, e in crew do
        if Tier(A, e) >= 2 then
            t2n = t2n + 1
            if not W.artCost then
                local id = Pick(W, e, 'art')
                W.artCost, W.artId = id and Cost(id) or nil, id
            end
        else t1n = t1n + 1 end
    end
    W.t2n, W.t1n = t2n, t1n
    local plan = p.t0 and Plan(st, W, F, p, t2n, tick) or {}
    p.plan = plan
    local wx, wz = WaitPlace(st, W, F)
    for _, e in crew do
        local w = e.R20Work
        if w and (w.done or (w.u and Gone(w.u)) or (w.eng ~= e and w.u and not e.R20Begun)) then
            -- (its building stands, or the one it waits for is begun: the next look at it gives it work)
            e.R20Work = nil
            w = nil
            IssueClearCommands({ e })
        end
        if not e:IsPaused() and not (e.EcoRunUntil and e.EcoRunUntil > tick) and (e:IsIdleState() or not (w or e.R20Wreck or e.R20Wait)) then
            if Task(st, A, W, F, p, e, plan, t1n, tick) then e.R20Wait, e.R20Idle = nil, nil
            else
                local x, z = Pos(e)
                local tx, tz = wx, wz
                -- (on the march they stay at the point the army left, for the next stop)
                if p.t0 and (F.cover or F.state == 'march' and p.guns > 0) and F.state ~= 'bound' and not (p.given and p.given > tick) then tx, tz = p.x, p.z end
                e.R20Work, e.R20Wait = nil, true
                -- (each by itself: one that reclaimed kept a crew of eight for two minutes at a finished point, lab game xpD7)
                e.R20Idle = F.state ~= 'bound' and (e.R20Idle or tick) or nil
                if Dist(x, z, tx, tz) > 14 and Safety().MayGo(st, A, e, tx, tz) then
                    IssueClearCommands({ e })
                    IssueMove({ e }, Ground(tx + mod(Id(e), 7) - 3, tz + mod(Id(e), 5) - 2))
                end
            end
        elseif w then e.R20Idle = nil end
        -- (the board lets go who stands idle 2 s; here he waits for the next building)
        if e.EcoJob then e.EcoJob.idleSince = nil end
    end
    -- (two stay at what stands, tier 2 first)
    W.stay = {}
    local n = 0
    for _, t in { 2, 1 } do
        for _, e in crew do
            if n < K.keep and (Tier(A, e) >= 2) == (t == 2) then n = n + 1 W.stay[Id(e)] = true end
        end
    end
    -- (is anything of the plan left to build or to end?)
    W.work = not p.t0 or W.doing > 0
    for _, slot in plan do if not p.live[slot] and (p.fail[slot] or 0) < K.tries then W.work = true end end
    if not W.work and FacPoint(st, W, F, tick) == p then W.work = true end
end

-- ---- the guard, the factories' rally, the artillery ---------------------------------------------------------------------
local function LetGuard(W)
    for _, u in W.guard do if not Gone(u) and u.R20Away == 'guard' then u.R20Away = nil end end
    W.guard = {}
end
-- the small guard stays with the engineers when the army strikes: a ring round P, the fastest of the body and one anti-air
local function Guard(st, W, F, p, tick)
    if W.guardTick and tick - W.guardTick < 20 then return end
    W.guardTick = tick
    local C = st.cmd
    if not (C and p.t0 and F.state ~= 'drop') then return end
    local keep, aa, mass = {}, false, 0
    for _, u in W.guard do
        if not Gone(u) then
            insert(keep, u)
            mass = mass + Cost(u:GetUnitId())
            if EntityCategoryContains(st.cats.mobileAA, u) then aa = true end
        end
    end
    W.guard = keep
    if getn(keep) < K.guard and F.state == 'stand' and F.cover and (not W.pickTick or tick - W.pickTick >= 100) then
        W.pickTick = tick
        local cand = {}
        for _, u in (C.body or {}) do
            if not Gone(u) and not u.R20Away and not u.R19Front and not u.R15Duel then
                local id = u:GetUnitId()
                local bp = __blueprints[id]
                local x, z = Pos(u)
                if Dist(x, z, p.x, p.z) < 90 and Cost(id) < 400 and EntityCategoryContains(categories.DIRECTFIRE, u) and not EntityCategoryContains(categories.SCOUT, u) then
                    insert(cand, { u = u, v = (bp.Physics or {}).MaxSpeed or 0, id = Id(u), c = Cost(id) })
                end
            end
        end
        table.sort(cand, function(a, b)
            if a.v ~= b.v then return a.v > b.v end
            return a.id < b.id
        end)
        local function Take(u, c)
            u.R20Away = 'guard'
            mass = mass + c
            insert(W.guard, u)
        end
        if not aa then
            local best
            for _, u in (st.brain:GetListOfUnits(st.cats.mobileAA, false) or {}) do
                if not Gone(u) and u:GetFractionComplete() == 1 and not u.R20Away and not u.ReforgedGuard and not u.R15Duel and Cost(u:GetUnitId()) < 400 and (not best or Id(u) < Id(best)) then best = u end
            end
            if best and Cost(best:GetUnitId()) <= K.guardShare * F.mass then Take(best, Cost(best:GetUnitId())) end
        end
        for _, c in cand do
            if getn(W.guard) >= K.guard or mass + c.c > K.guardShare * F.mass then break end
            Take(c.u, c.c)
        end
    end
    if not W.guard[1] then return end
    local foe
    for _, f in (st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(p.x, p.z), K.guardLeash, 'Enemy') or {}) do
        if not Gone(f) and (not foe or Id(f) < Id(foe)) then foe = f end
    end
    for i, u in W.guard do
        local x, z = Pos(u)
        if foe then
            if not u.R20Hunt or tick - u.R20Hunt >= 40 then
                u.R20Hunt = tick
                local fx, fz = Pos(foe)
                IssueClearCommands({ u })
                IssueAggressiveMove({ u }, Ground(fx, fz))
            end
        else
            local a = i * 6.2832 / K.guard
            local tx, tz = p.x + math.cos(a) * K.guardR, p.z + math.sin(a) * K.guardR
            if Dist(x, z, tx, tz) > 8 and (u:IsIdleState() or u.R20Hunt) then
                u.R20Hunt = nil
                IssueClearCommands({ u })
                IssueAggressiveMove({ u }, Ground(tx, tz))
            end
        end
    end
end

-- what the factories of the points make gathers at the last line the army stood on (not at the one it is still walking to:
-- single tanks would be there before it); and what they made, for the log
local function Rally(st, W, F, tick)
    if not F or F.state == 'drop' then W.rally = nil
    elseif F.lx and F.state == 'stand' and F.cover then W.rally = { F.lx, F.lz } end
    local x, z = st.rx, st.rz
    if W.rally then x, z = W.rally[1], W.rally[2] end
    for _, p in W.points do
        local w = p.live and p.live.fac
        if w and w.done and not Gone(w.u) then
            if w.rx ~= x or w.rz ~= z then
                w.rx, w.rz = x, z
                w.u.ReforgedRally = true
                IssueClearFactoryCommands({ w.u })
                IssueFactoryRallyPoint({ w.u }, Ground(x, z))
            end
            local u = w.u:IsUnitState('Building') and w.u:GetFocusUnit()
            if u and not Gone(u) and u ~= w.last then
                w.last = u
                insert(W.made1, u)
                W.madeN = W.madeN + 1
            end
        end
    end
    local keep = {}
    for _, u in W.made1 do
        if not Gone(u) then
            if u.R20Body then W.joined = W.joined + 1 else insert(keep, u) end
        end
    end
    W.made1 = keep
end

-- the artillery's targets every 3 s: the most mass that stands still within the splash (section 15: groups of tanks and
-- launchers, then point defences, then the rest), seen in this second: an order fires at what nobody sees any more
local function Fire(st, W, tick)
    if W.fireTick and tick - W.fireTick < 30 then return end
    W.fireTick = tick
    local T = st.cmd and st.cmd.T
    if not T then return end
    local list
    W.eyeAt = nil
    for _, p in W.points do
        for _, w in p.works do
            if w.kind == 'art' and w.done and not Gone(w.u) then
                if not list then
                    list = {}
                    for _, id in T.order do
                        local m = T.mem[id]
                        -- (seen: at the memory's last look, every 10 or 20 ticks; "in the last 10 ticks" missed half of them)
                        local seen = m.tick >= T.tick and tick - T.tick <= 40
                        if m.uid and m.x and not m.air and not m.naval and (seen or not m.mobile or tick - m.tick <= 600) and not Gone(m.unit) and (not m.mobile or tick - (m.moved or tick) >= K.still) then
                            insert(list, { u = m.unit, x = m.x, z = m.z, id = tonumber(id) or 0, seen = seen,
                                v = Cost(m.uid) * (m.mobile and 1 or (m.guns and 0.6 or 0.3)) })
                        end
                    end
                end
                local r = ReachOf(w.id)
                local best, bv, dark
                local known, seen = false, false
                for _, t in list do
                    local d = Dist(t.x, t.z, w.x, w.z)
                    if d >= r[1] and d <= r[2] then
                        known = true
                        if t.seen then
                            seen = true
                            if not t.s then
                                t.s = 0
                                for _, o in list do if o.seen and math.abs(o.x - t.x) <= K.splash and math.abs(o.z - t.z) <= K.splash then t.s = t.s + o.v end end
                                -- (not on our own)
                                if (st.brain:GetNumUnitsAroundPoint(categories.MOBILE * categories.LAND, Ground(t.x, t.z), 8, 'Ally') or 0) > 1 then t.s = 0 end
                            end
                            local v = t.s * ((w.at == t.u) and 1.3 or 1)
                            if v > 0 and (not bv or v > bv or (v == bv and t.id < best.id)) then best, bv = t, v end
                        elseif not dark or t.v > dark.v or (t.v == dark.v and t.id < dark.id) then dark = t end
                    end
                end
                p.aLooks = p.aLooks + 1
                if known then p.aKnown = p.aKnown + 1 end
                if seen then p.aSeen = p.aSeen + 1 end
                if best then
                    p.aFired = p.aFired + 1
                    if w.at ~= best.u then
                        w.at = best.u
                        IssueClearCommands({ w.u })
                        IssueAttack({ w.u }, best.u)
                    end
                else
                    -- (nothing it may shoot at: the scout looks at what is known in reach)
                    if dark and (not W.eyeAt or dark.v > W.eyeAt.v) then W.eyeAt = dark end
                    if w.at then
                        w.at = nil
                        IssueClearCommands({ w.u })
                    end
                end
                W.hasArt = tick
            end
        end
    end
end
-- the artillery's eyes: one land scout ahead of the line, or 20 short of what is known in reach and not seen (section 15: an order
-- fires at what nobody sees; the 18 pieces of the first test games had targets at 0 to 3 looks). With r20Scout the waves do it
local function LetEye(W)
    local u = W.eye
    if u and not Gone(u) then u.R20Away, u.R15MScout = nil, nil end
    W.eye = nil
end
local function Eyes(st, W, F, tick)
    if W.eyeTick and tick - W.eyeTick < 20 then return end
    W.eyeTick = tick
    if st.L.r20Scout or not F or not F.lx or F.state == 'drop' or not W.hasArt or tick - W.hasArt > 60 then LetEye(W) return end
    if Gone(W.eye) then
        W.eye = nil
        if W.eyePick and tick - W.eyePick < K.eyeTicks then return end
        W.eyePick = tick
        local best, bd
        for _, u in (st.brain:GetListOfUnits(st.cats.landScout, false) or {}) do
            if not Gone(u) and u:GetFractionComplete() == 1 and not u.R15MScout and not u.R15Duel and not u.R20Away then
                local x, z = Pos(u)
                local d = Dist(x, z, F.x, F.z)
                if not bd or d < bd or (d == bd and Id(u) < Id(best)) then best, bd = u, d end
            end
        end
        if not best then return end
        -- (both marks: neither ai.lua's posts nor the army take it)
        best.R20Away, best.R15MScout, best.R20Eye = 'eyes', true, nil
        W.eye = best
    end
    local u = W.eye
    local tx, tz = F.lx + F.dx * K.eyeOut, F.lz + F.dz * K.eyeOut
    local t = W.eyeAt
    if t then
        local d = max(1, Dist(t.x, t.z, F.lx, F.lz))
        local f = max(0, d - K.eyeShort) / d
        tx, tz = F.lx + (t.x - F.lx) * f, F.lz + (t.z - F.lz) * f
    end
    local g = u.R20Eye
    if not g or Dist(g[1], g[2], tx, tz) > 6 or (u:IsIdleState() and Dist(g[1], g[2], Pos(u)) > 6) then
        u.R20Eye = { tx, tz }
        IssueClearCommands({ u })
        IssueMove({ u }, Ground(tx, tz))
    end
end
-- (for the army: is any artillery of ours up?)
function Target(st)
    local W = st.frontWorks
    if not W then return nil end
    for _, p in W.points do
        for _, w in p.works do if w.at and not Gone(w.at) then return w.at end end
    end
    return nil
end

-- ---- once a second ------------------------------------------------------------------------------------------------------
local function NewPoint(W, F, tick)
    W.places = (W.places or 0) + 1
    local p = { place = W.places, x = F.x, z = F.z, lx = F.lx, lz = F.lz, dx = F.dx, dz = F.dz, works = {}, live = {}, kills = {},
        spentGone = 0, art = 0, guns = 0, made = tick }
    Fresh(p, F.n)
    insert(W.points, p)
    -- (eight at most; what was spent at one left out stays in the account)
    while getn(W.points) > 8 do
        local q = table.remove(W.points, 1)
        W.spentOld = W.spentOld + q.spentGone
        for _, w in q.works do if w.kind ~= 'mex' then W.spentOld = W.spentOld + w.cost end end
    end
    return p
end

-- the crew goes to (x, z), but for who has a building four fifths done
local function Leave(st, W, x, z)
    for _, e in W.crew do
        if not Gone(e) and Crew(e) then
            local f = e:GetFocusUnit()
            local frac = f and not Gone(f) and f.GetFractionComplete and f:GetFractionComplete() or 0
            e.R20Stay = frac >= 0.8 and frac < 1 or nil
            if not e.R20Stay then
                IssueClearCommands({ e })
                IssueMove({ e }, Ground(x + mod(Id(e), 9) - 4, z + mod(Id(e), 7) - 3))
                e.R20Work = nil
            end
        end
    end
end

-- (the army's word; while a campaign is on its way and st.front is nil, the last point's: its crew ends its works there and
-- waits for the next stop, or it would come from home each time)
local function Word(st, W)
    local F = st.front
    if F then W.last = F return F end
    local push = st.cmd and st.cmd.push
    if W.last and push and push.on and W.point and not W.point.ended then
        W.last.state, W.last.cover = 'march', false
        return W.last
    end
    return nil
end

local function Step(st, A, tick)
    local F, W = st.front, st.frontWorks
    if not W then
        if not F then return end
        W = { points = {}, crew = {}, crewN = 0, guard = {}, picks = {}, acct = K.first, spent = 0, doing = 0, n = 0, artillery = 0, spentOld = 0, made1 = {}, madeN = 0, joined = 0, stay = {} }
        st.frontWorks = W
    end
    F = Word(st, W)
    W.F = F
    Money(st, W, tick)
    Follow(st, W, tick)
    local p = W.point
    if F and F.x and F.state ~= 'drop' and (not p or p.ended or p.n ~= F.n or Dist(p.x, p.z, F.x, F.z) > 12) then
        p = nil
        -- (back at a point that stood before: the same works)
        for _, q in W.points do if not p and Dist(q.x, q.z, F.x, F.z) <= 12 then p = q Fresh(p, F.n) end end
        local old = W.point
        p = p or NewPoint(W, F, tick)
        W.point = p
        if old and old ~= p and not old.ended then
            if old.t0 then EndLine(st, old, tick, Behind(st, F, old) and 'the army went on' or 'given up') end
            old.ended = true
            -- (a step back: they leave, but from a building four fifths done)
            if not Behind(st, F, old) then Leave(st, W, F.x, F.z) end
        end
    end
    W.n = p and p.n or 0
    if p and (not F or F.state == 'drop') and not p.ended then
        -- (given up: the engineers leave, but from a building four fifths done)
        Leave(st, W, st.x, st.z)
        for _, q in W.points do q.stood = nil end
        for _, e in W.crew do if not Gone(e) and Crew(e) and not e.R20Stay then e.EcoJob = nil end end
        W.crew, W.crewN = {}, 0
        LetGuard(W)
        if p.t0 then EndLine(st, p, tick, F and 'given up' or 'no front') else p.ended = true end
    end
    Fire(st, W, tick)
    Eyes(st, W, F, tick)
    Rally(st, W, F, tick)
    if not F or F.state == 'drop' or not p then W.artillery = 0 return end
    if not p.t0 and F.state == 'stand' then p.t0, p.stood = tick, true end
    if p.t0 then
        p.looks = p.looks + 1
        if F.state ~= 'stand' then p.march = p.march + 1 elseif not F.cover then p.bare = p.bare + 1 end
    end
    local push = st.cmd and st.cmd.push
    W.known = push and push.know and push.know.seen or F.theirs
    -- (ours: the body and those on their way to it; the body alone was 2,500 of 6,900 at 15:00 and nothing was begun, lab game xpT1)
    local ours = F.mass or 0
    for _, u in ((st.cmd and st.cmd.waiting) or {}) do if not Gone(u) then ours = ours + Cost(u:GetUnitId()) * u:GetHealth() / max(1, u:GetMaxHealth()) end end
    W.ours = ours
    -- (the body, slow to fall: it reads 28,800 and 700 a few seconds apart when a new wave takes over, lab game xpcT6)
    W.body = max(F.mass or 0, (W.body or 0) * 0.985)
    Look(st, W, p, tick)
    CrewStep(st, A, W, F, p, tick)
    Guard(st, W, F, p, tick)
    F.stands = p.guns > 0
    W.artillery, W.given = p.art, p.given and p.given > tick and p.given or nil
    -- (ready: the army need not wait for the works, but for artillery under way that has something to shoot at. In the first form
    -- it stood up to 150 s at every line. The forecast for the next bound is near even, and their army grows meanwhile: in lab game
    -- xpcB1 it stood at the first line from 14:43 to 23:42, without the works it went on at 14:58. Nine games with the wait and with
    -- hold alone: 1.30 against 1.23, with other seeds 0.99 against 1.21. So the works go up where the army has to stay anyway, and
    -- where a campaign stops. r20Wait: the first form)
    W.artDoing = W.aim and (p.live.artA and not p.live.artA.done or p.live.artB and not p.live.artB.done) and true or false
    local ready = not W.artDoing
    if st.L.r20Wait then
        ready = p.t0 and true or false
        for _, slot in (p.plan or {}) do
            local w = p.live[slot]
            if not (w and w.done) and (p.fail[slot] or 0) < K.tries and slot ~= 'shield' and (W.aim or Slots[slot][1] ~= 'art') then ready = false break end
        end
    end
    W.ready = ready
    if p.t0 and tick - (W.said or 0) >= K.say then
        W.said = tick
        local parts = {}
        for _, w in p.works do if w.kind ~= 'mex' then insert(parts, w.slot .. (w.done and '' or fmt(' %d%%', w.frac * 100))) end end
        local text = Sum(p, tick)
        Say(st, tick, fmt('point %d (place %d, visit %d) at %.0f,%.0f (%.0f out), %s%s: %s; crew %d+%d, guard %d%s, spent %.0f of %.0f, income %.0f, body %.0f, standing in reach %.0f, waits: %s; its factories made %d, %d joined | so far: %s',
            p.n, p.place, p.visit, p.x, p.z, Dist(p.x, p.z, st.x, st.z), F.state, F.cover and '' or ' without cover', parts[1] and table.concat(parts, ', ') or 'nothing yet', W.t2n or 0, W.t1n or 0, getn(W.guard),
            W.eye and ' and a scout' or '', W.spent, W.acct, W.inc, F.mass or 0, W.stand or 0, p.waits or '-', W.madeN, W.joined, text))
        p.waits = nil
    end
end

-- the board's provider (eco/board.lua): the crew's two jobs, listed under the home zone
function Jobs(st, A, zone, out)
    if not (st.L and st.L.r20Point and zone and zone.home) then return end
    local tick = st.tick
    if st.frontStep ~= tick then
        st.frontStep = tick
        Step(st, A, tick)
    end
    local W = st.frontWorks
    local F, p = W and W.F, W and W.point
    if not (F and p) or p.ended or F.state == 'drop' then return end
    -- (called when the army is near its line; then the keys stay)
    local C = st.cmd
    if F.state == 'bound' and W.crewN == 0 and C and C.body and not Gone(C.body[1]) then
        local x, z = Pos(C.body[1])
        if Dist(x, z, F.lx, F.lz) > 60 then return end
    end
    local x, z = WaitPlace(st, W, F)
    local barred = p.given and p.given > tick
    if F.state ~= 'bound' and F.cover and not barred then x, z = p.x, p.z end
    local rich = p.rich or (W.inc >= K.income and F.mass >= K.army)
    -- (no new hands: the point left alone (its crew waits behind it), the army on the march, nothing left to build, or one let go
    -- just now for want of work)
    local closed = barred or F.state == 'march' or not W.work or (W.letGo and tick - W.letGo < K.rest) or false
    local idle = F.state == 'march' and K.idleMarch or K.idle
    -- (who is let go is not counted, or the job takes him back in the same look)
    local function Due(e) return not barred and e.R20Idle and tick - e.R20Idle >= idle and not W.stay[Id(e)] end
    for _, e in W.crew do if not Gone(e) and Due(e) then W.letGo, closed = tick, true end end
    local function Job(key, prio, tech, n, bp)
        local have = 0
        for _, e in W.crew do if not Gone(e) and e.EcoJob and e.EcoJob.key == key and not Due(e) then have = have + 1 end end
        if n < 1 and have < 1 then return end
        if closed then n = min(n, have) end
        insert(out, { key = key, priority = prio, zone = zone, bp = bp * max(1, n), minTech = tech, x = x, z = z, maxEngineers = n,
            Start = function(st2, A2, e)
                e.R20Work, e.R20Wreck, e.R20Wait, e.R20Idle = nil, nil, nil, nil
                -- (the crew's own look gives it its work, a second later; the way there begins now)
                IssueMove({ e }, Ground(x + mod(Id(e), 7) - 3, z + mod(Id(e), 5) - 2))
                e.ReforgedJob = { kind = 'front', id = e:GetUnitId(), x = x, z = z, tick = st2.tick, front = true }
                return true
            end,
            Done = function(st2, A2, e)
                if A2.Gone(e) then return true end
                return Due(e) and true or false
            end })
    end
    if rich then
        Job('front:build', 13, 2, W.artOn and 4 or 2, 12.5)
        -- (with the store full more hands: at 15:00 one tier-2 engineer was there and the store full, lab game xpT1)
        Job('front:help', 14, 1, (st.massRatio or 0) > K.full and 8 or 4, 5)
    else
        Job('front:build', 13, 1, 2, 5)
        Job('front:help', 14, 1, 0, 5)
    end
end

-- (for the pits: lab/pits/xp4.lua)
Kit = { Fire = Fire, Slots = Slots, Cat = Cat, Place = PlaceFor }
