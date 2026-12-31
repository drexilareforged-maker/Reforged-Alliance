-- Reforged's Survival mode, the squads at work (ours, 2026-12-19): what the wave army does after it is made. Used by
-- /moho64ui/reforged/survival_sim.lua. Sim only: the sim's own tick, Random and arithmetic, lists walked in order.
--
-- A squad (S.squads) is { kind = 'land' | 'air' | 'navy', units, target, ... }. Every Tuning.StepTicks the squad:
--   - picks a target by what its weapons can hit (layer), skipping targets given up on;
--   - moves as one group in formation (IssueFormAggressiveMove, the Reforged AttackFormation: tanks in front, artillery
--     behind, shields and AA spread through), the slowest unit setting the pace; air attackers likewise, with their
--     fighters on guard orders; fighters that cover a land squad guard its core;
--   - keeps range (artillery steps back when enemy units close in), pulls a hurt experimental back to its escort,
--     and, when enemies are close, has its front line shoot the same unit;
--   - gives up on a target it stands at without hurting it, and picks another (a structure on the sea floor that bombs
--     cannot reach, a target no path leads to);
--   - re-orders a unit that sits idle or does not move; one that stays stuck is recycled: removed, its mass added to the
--     next wave's budget.

local Units = import('/moho64ui/reforged/survival_units.lua')

local function Alive(u)
    return u and not u.Dead and not u:BeenDestroyed()
end

local function Dist2(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return dx * dx + dz * dz
end

local FORMATION = 'AttackFormation'

local function Ground(x, z)
    return { x, GetTerrainHeight(x, z), z }
end

-- ---- targets -------------------------------------------------------------------------------------------------------------

-- Where the players' things are: S.targets = { { u, pos, layer, key } } of their structures (not walls), their units when
-- they have no structure, and, last, their start positions as bare points. Every 5 seconds.
function RefreshTargets(S)
    local list = {}
    for _, brain in S.players do
        if not brain:IsDefeated() then
            for _, u in brain:GetListOfUnits(categories.STRUCTURE - categories.WALL, false) or {} do
                if table.getn(list) >= 600 then break end
                if Alive(u) then
                    local p = u:GetPosition()
                    table.insert(list, { u = u, pos = p, layer = u:GetCurrentLayer() or 'Land', key = u:GetEntityId() })
                end
            end
        end
    end
    if S.surprise and list[1] then   -- (with the enemy's surprises on it goes for what blows up best and for the builders first: NearestTarget reads `pull`;
                                     --  a player without any building: everything they have, as always, or a hidden engineer would shield the commander)
        for _, t in list do
            if EntityCategoryContains(categories.ENERGYSTORAGE + categories.MASSFABRICATION, t.u) then t.pull = 0.12 end
        end
        for _, brain in S.players do
            if not brain:IsDefeated() then
                for _, u in brain:GetListOfUnits(categories.ENGINEER * categories.MOBILE - categories.COMMAND - categories.SUBCOMMANDER, false) or {} do
                    if table.getn(list) >= 700 then break end
                    if Alive(u) and not u:IsUnitState('Attached') then
                        table.insert(list, { u = u, pos = u:GetPosition(), layer = u:GetCurrentLayer() or 'Land', key = u:GetEntityId(), pull = 0.3, walks = true })
                    end
                end
            end
        end
    end
    if S.rs then   -- [rsbal1] (Reforged Survival: the wave attacks the players' units too, not only their buildings; aircraft are left to the fighters)
        for _, brain in S.players do
            if not brain:IsDefeated() then
                for _, u in brain:GetListOfUnits(categories.MOBILE - categories.AIR - categories.WALL, false) or {} do
                    if table.getn(list) >= 700 then break end
                    if Alive(u) then
                        local p = u:GetPosition()
                        table.insert(list, { u = u, pos = p, layer = u:GetCurrentLayer() or 'Land', key = u:GetEntityId() })
                    end
                end
            end
        end
    end
    if not list[1] then
        for _, brain in S.players do
            if not brain:IsDefeated() then
                for _, u in brain:GetListOfUnits(categories.ALLUNITS - categories.WALL, false) or {} do
                    if table.getn(list) >= 200 then break end
                    if Alive(u) then
                        local p = u:GetPosition()
                        table.insert(list, { u = u, pos = p, layer = u:GetCurrentLayer() or 'Land', key = u:GetEntityId() })
                    end
                end
            end
        end
    end
    S.hasRealTargets = list[1] ~= nil
    for _, brain in S.players do
        local sx, sz = brain:GetArmyStartPos()
        if sx then table.insert(list, { pos = Ground(sx, sz), layer = 'Land', key = 'start' .. brain:GetArmyIndex(), point = true }) end
    end
    S.targets = list
    S.targetsAt = GetGameTick()
end

local function Bad(S, sq, t)
    local until_ = S.bad[sq.class .. t.key]
    return until_ and until_ > GetGameTick()
end

local function GiveUp(S, sq, t, why)
    S.bad[sq.class .. t.key] = GetGameTick() + 3000
    S.gaveUp = S.gaveUp + 1
    S.note(string.format("squad %d (%s) gave up a target (%s) at tick %d", sq.id, sq.class, why, GetGameTick()))
end

-- may this squad aim at this target
local function Fits(sq, t)
    if t.point then return sq.class ~= 'navy' end
    if sq.class == 'land' then return t.layer == 'Land' end
    if sq.class == 'air' then return sq.canHit[t.layer] == true end
    if sq.class == 'navy' then return t.layer ~= 'Land' and sq.canHit[t.layer] == true end
    return false
end

local function NearestTarget(S, sq, cx, cz)
    local best, bd
    for _, t in S.targets do
        if (t.point or Alive(t.u)) and not Bad(S, sq, t) and Fits(sq, t) then
            local d = Dist2(cx, cz, t.pos[1], t.pos[3])
            if t.pull then d = d * t.pull end   -- (an energy store counts as standing at a third of its way, an engineer at half of it)
            if t.point then d = d + 1e9 end    -- (a bare start position only when nothing else fits)
            if not bd or d < bd then best, bd = t, d end
        end
    end
    return best
end

-- the naval squads' places: the water near the players' bases, reachable from the water gates
local function NextBay(S, sq, cx, cz)
    local best, bd, bi
    local src = sq.gate and sq.gate.src
    for pass = 1, 2 do
        for i, b in S.bays do
            -- (a bay this squad's own water gate can reach: a river with a dam has a north and a south half)
            if pass == 2 or not src or not b.from or b.from[src] then
                local d = Dist2(cx, cz, b.x, b.z)
                if sq.seen[i] then d = d + 1e8 end
                if not bd or d < bd then best, bd, bi = b, d, i end
            end
        end
        if best then break end
    end
    if best then
        sq.seen[bi] = true
        local n = 0
        for k, v in sq.seen do n = n + 1 end
        if n >= table.getn(S.bays) then sq.seen = {} end
        return { pos = Ground(best.x, best.z), layer = 'Water', key = 'bay' .. bi, point = true }
    end
    return nil
end

-- ---- the members ---------------------------------------------------------------------------------------------------------

local Attack = { bomber = true, gunship = true, torp = true }

local function Members(S, sq)
    local m = { ground = {}, attack = {}, escort = {}, cover = {}, arty = {}, all = {}, ex = nil }
    local keep = {}
    for _, u in sq.units do
        if Alive(u) then
            table.insert(keep, u)
            table.insert(m.all, u)
            local role = u.SvRole
            if sq.class == 'air' then
                if role == 'fighter' then table.insert(m.escort, u) else table.insert(m.attack, u) end
            elseif role == 'cover' then
                table.insert(m.cover, u)
            else
                table.insert(m.ground, u)
                if role == 'arty' or role == 'lrarty' then table.insert(m.arty, u) end
                if role == 'ex' then m.ex = u end
            end
        end
    end
    sq.units = keep
    return m
end

local function Centroid(list)
    local x, z, n = 0, 0, 0
    for _, u in list do
        local p = u:GetPosition()
        x = x + p[1]; z = z + p[3]; n = n + 1
    end
    if n == 0 then return nil end
    return x / n, z / n
end

-- the unit nearest the middle of a list (the leader fighters guard)
local function Middle(list, cx, cz)
    local best, bd
    for _, u in list do
        local p = u:GetPosition()
        local d = Dist2(p[1], p[3], cx, cz)
        if not bd or d < bd then best, bd = u, d end
    end
    return best
end

-- ---- orders ----------------------------------------------------------------------------------------------------------------

local function Formed(units, at)
    if not units[1] then return end
    if units[2] then
        -- (the formation faces the way it goes, degrees about the up axis, 0 = +z: with a fixed 0 its front line stood on the
        -- wrong side of the artillery on every way but south, and the squad turned away from its target on arriving)
        local cx, cz = Centroid(units)
        IssueFormAggressiveMove(units, at, FORMATION, math.atan2(at[1] - cx, at[3] - cz) * 180 / math.pi)
    else
        IssueAggressiveMove(units, at)
    end
end

-- [rsbal1] Reforged Survival: every fighting unit of the squad gets its own attack order at one of the nearest of the players' units or
-- buildings (spread over the six nearest, so the squad does not queue at one), no formation: the quick ones arrive first. A bare point
-- (the players' start) is attack-moved to. The squad is re-ordered when an assigned target dies (StepSquad) or a unit sits idle.
local function Candidates(S, sq, cx, cz, n)
    local list = {}
    for _, t in S.targets do
        if (t.point or Alive(t.u)) and not Bad(S, sq, t) and Fits(sq, t) then
            local d = Dist2(cx, cz, t.pos[1], t.pos[3])
            if t.point then d = d + 1e9 end
            table.insert(list, { t = t, d = d, k = tostring(t.key) })
        end
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.k < b.k
    end)
    local out = {}
    for i = 1, math.min(n, table.getn(list)) do out[i] = list[i].t end
    return out
end

local NoAttack = { aa = true, shield = true, stealth = true, disrupt = true, cover = true, fighter = true }

local function AttackEach(S, sq, units, cands, fallback)
    if not units[1] then return end
    if not cands[1] then
        IssueAggressiveMove(units, fallback)
        return
    end
    -- (support units that cannot hit a ground target - anti-air, shields, stealth, disruptors - move with the attack, on the nearest target's place)
    local fighters, support = {}, {}
    for _, u in units do
        if NoAttack[u.SvRole] then table.insert(support, u) else table.insert(fighters, u) end
    end
    if support[1] then IssueAggressiveMove(support, cands[1].pos) end
    units = fighters
    if not units[1] then return end
    local groups = {}
    local n = table.getn(cands)
    for i, u in units do
        local k = math.mod(i - 1, n) + 1
        groups[k] = groups[k] or {}
        table.insert(groups[k], u)
    end
    for k = 1, n do
        local list = groups[k]
        if list then
            local t = cands[k]
            if t.point or not Alive(t.u) then IssueAggressiveMove(list, t.pos) else IssueAttack(list, t.u) end
            if not t.point then table.insert(sq.assigned, t) end
        end
    end
end

local function GiveOrders(S, sq, m)
    local t = sq.target
    if not t then return end
    local at = t.pos
    sq.lastOrder = GetGameTick()
    if S.rs then
        sq.assigned = {}
        local cx, cz = sq.cx or at[1], sq.cz or at[3]
        local cands = Candidates(S, sq, cx, cz, 6)
        if sq.fixed then cands = { sq.fixed }   -- (the mode's stragglers rule: every squad charges the dome's middle)
        elseif not cands[1] then cands = { t } end
        if sq.class == 'air' then
            if m.attack[1] then
                IssueClearCommands(m.attack)
                AttackEach(S, sq, m.attack, cands, at)
            end
            if m.escort[1] then
                IssueClearCommands(m.escort)
                IssueAggressiveMove(m.escort, at)
            end
            return
        end
        local go = {}
        for _, u in m.ground do
            if not u.SvKite and not u.SvFall and not u.SvFocus then table.insert(go, u) end
        end
        if go[1] then
            IssueClearCommands(go)
            AttackEach(S, sq, go, cands, at)
        end
        if m.cover[1] then
            local lead = Middle(m.ground, cx, cz)
            IssueClearCommands(m.cover)
            if lead then IssueGuard(m.cover, lead) else IssueAggressiveMove(m.cover, at) end
        end
        return
    end
    if sq.class == 'air' then
        if m.attack[1] then
            IssueClearCommands(m.attack)
            Formed(m.attack, at)
        end
        if m.escort[1] then
            local lead = m.attack[1]
            IssueClearCommands(m.escort)
            if lead then IssueGuard(m.escort, lead) else Formed(m.escort, at) end
        end
        return
    end
    local go = {}
    for _, u in m.ground do
        if not u.SvKite and not u.SvFall and not u.SvFocus then table.insert(go, u) end
    end
    if go[1] then
        IssueClearCommands(go)
        Formed(go, at)
    end
    if m.cover[1] then
        local lead = Middle(m.ground, sq.cx or at[1], sq.cz or at[3])
        IssueClearCommands(m.cover)
        if lead then IssueGuard(m.cover, lead) else IssueAggressiveMove(m.cover, at) end
    end
end

-- ---- tactics -------------------------------------------------------------------------------------------------------------

local function EnemiesAround(S, x, z, r, cat)
    local brain = S.armies[1]
    return brain:GetUnitsAroundPoint(cat or (categories.MOBILE - categories.AIR), Ground(x, z), r, 'Enemy') or {}
end

-- artillery keeps its range: when enemy ground units are close it steps back
local function Kite(S, sq, m, now)
    if not m.arty[1] then return end
    local ax, az = Centroid(m.arty)
    local minRange
    for _, u in m.arty do
        local c = Units.Caps(u:GetUnitId())
        if c.range > 0 and (not minRange or c.range < minRange) then minRange = c.range end
    end
    if not minRange or minRange < 45 then return end
    local danger = math.min(45, minRange * 0.45)
    local near = EnemiesAround(S, ax, az, danger)
    if near[1] then
        -- the nearest enemy, and the way away from it
        local best, bd
        for _, e in near do
            local p = e:GetPosition()
            local d = Dist2(ax, az, p[1], p[3])
            if not bd or d < bd then best, bd = p, d end
        end
        local dx, dz = ax - best[1], az - best[3]
        local len = math.sqrt(dx * dx + dz * dz)
        if len < 1 then dx, dz, len = 0, 1, 1 end
        local bx, bz = ax + dx / len * 28, az + dz / len * 28
        local r = S.rect
        if bx < r[1] + 8 then bx = r[1] + 8 elseif bx > r[3] - 8 then bx = r[3] - 8 end
        if bz < r[2] + 8 then bz = r[2] + 8 elseif bz > r[4] - 8 then bz = r[4] - 8 end
        IssueClearCommands(m.arty)
        IssueMove(m.arty, Ground(bx, bz))
        for _, u in m.arty do u.SvKite = now + 50 end
        S.kites = S.kites + 1
    else
        -- no enemy close: the ones that stepped back rejoin
        local back = false
        for _, u in m.arty do
            if u.SvKite and u.SvKite <= now then u.SvKite = nil; back = true end
        end
        if back then sq.reorder = true end
    end
end

-- a hurt experimental goes back to its escort
local function Fallback(S, sq, m, now)
    local ex = m.ex
    if not ex or ex.SvFall then return end
    local hp, max = ex:GetHealth(), ex:GetMaxHealth()
    if max <= 0 or hp > max * 0.4 then return end
    local escort
    local bestMass = 0
    for _, u in m.ground do
        if u ~= ex and u.SvRole ~= 'arty' and u.SvRole ~= 'lrarty' then
            local c = Units.Cost(u:GetUnitId())
            if c > bestMass then escort, bestMass = u, c end
        end
    end
    if not escort then return end
    ex.SvFall = true
    IssueClearCommands({ ex })
    IssueGuard({ ex }, escort)
    S.fallbacks = S.fallbacks + 1
    S.note(string.format("a hurt experimental (%d of %d) of squad %d falls back to its escort at tick %d", math.floor(hp), math.floor(max), sq.id, now))
end

-- the front line shoots one unit: the weakest enemy ground unit close to the squad, in a short burst
local function Focus(S, sq, m, now, cx, cz)
    if sq.focusUntil and sq.focusUntil > now then return end
    if sq.focusUntil then
        -- (the burst is over: the line goes back to its formation order)
        sq.focusUntil = nil
        for _, u in m.ground do u.SvFocus = nil end
        sq.reorder = true
    end
    if now < (sq.nextFocus or 0) then return end
    sq.nextFocus = now + 60
    local front = {}
    for _, u in m.ground do
        if (u.SvRole == 'core' or u.SvRole == 'heavy' or u.SvRole == 'raider') and not u.SvFall then table.insert(front, u) end
    end
    if table.getn(front) < 3 then return end
    local near = EnemiesAround(S, cx, cz, 26)
    if not near[1] then return end
    local best, bs
    for _, e in near do
        local max = e:GetMaxHealth()
        if max > 0 then
            local p = e:GetPosition()
            local score = e:GetHealth() / max + Dist2(cx, cz, p[1], p[3]) / 4000
            if not bs or score < bs then best, bs = e, score end
        end
    end
    if not best then return end
    IssueClearCommands(front)
    IssueAttack(front, best)
    for _, u in front do u.SvFocus = true end
    sq.focusUntil = now + 45
    S.focus = S.focus + 1
end

-- ---- stuck units -------------------------------------------------------------------------------------------------------------

-- Units that do not move. Rules (2026-12-20, after survmap1's v0002 runs showed slow support units of a squad that had stopped
-- being counted as stuck):
--  - a pocket's guard holds its place on purpose: never;
--  - support units (shield, AA, stealth, disruptor, air cover, fighters) of a squad that still has a fighting unit are never
--    recycled for standing still: they hold the formation; only a unit that cannot walk to its squad is recycled;
--  - any other unit is stuck when it cannot walk to its squad's core (twice in a row), or when the core has moved away
--    from it (20 or more in a check) and it has not followed for three checks (a step toward the core between);
--  - a squad with no fighting unit left (only support) or whose core has arrived at a point target (a bay, the middle) with
--    nothing in reach: after three checks its units are recycled as "arrived" (counted apart, they are not stuck);
--  - air attack units that never left the gate: three checks.
local Support = { aa = true, shield = true, stealth = true, disrupt = true, cover = true, fighter = true }

local function Recycle(S, sq, u, p, why, now)
    if not u.SvSurprise then S.refund = S.refund + Units.Cost(u:GetUnitId()) end   -- (a surprise was never paid out of a wave's budget)
    u:Destroy()
    if why == 'arrived' then
        S.recycledArrived = (S.recycledArrived or 0) + 1
        S.note(string.format("a unit that arrived at %s and found nothing in reach was recycled into the next wave (%s), squad %d (%s, wave %d), at tick %d",
            tostring(sq.target and sq.target.key), tostring(u:GetUnitId()), sq.id, tostring(sq.class), sq.wave or 0, now))
    else
        S.recycled = S.recycled + 1
        S.note(string.format("a unit that did not move (%s) was recycled into the next wave (%s), squad %d (%s, wave %d), role %s, layer %s, at (%d, %d), target %s, %d from the squad's core, at tick %d",
            why, tostring(u:GetUnitId()), sq.id, tostring(sq.class), sq.wave or 0, tostring(u.SvRole), tostring(u:GetCurrentLayer()), p[1], p[3],
            tostring(sq.target and sq.target.key), math.floor(math.sqrt(Dist2(p[1], p[3], sq.ax or p[1], sq.az or p[3]))), now))
    end
end

local function Stuck(S, sq, m, now)
    -- one look per squad every 300 ticks
    if now - (sq.stuckAt or sq.born or now) < 300 then return end
    sq.stuckAt = now
    -- the squad's core: its fighting units on the ground (not support, not artillery left to stand back, not a guard)
    local anchors = {}
    for _, u in m.ground do
        if not Support[u.SvRole] and not u.SvGarrison then table.insert(anchors, u) end
    end
    local nA = table.getn(anchors)
    local ax, az = Centroid(anchors)
    local coreMoved = 0
    if ax and sq.ax then coreMoved = math.sqrt(Dist2(ax, az, sq.ax, sq.az)) end
    sq.ax, sq.az = ax, az
    local tp = sq.target and sq.target.pos
    local coreArrived = ax and tp and sq.target.point and Dist2(ax, az, tp[1], tp[3]) < 70 * 70
    for _, u in m.all do
        local p = u:GetPosition()
        local moved = u.SvPx and Dist2(p[1], p[3], u.SvPx, u.SvPz) or 1e9
        u.SvPx, u.SvPz = p[1], p[3]
        local air = EntityCategoryContains(categories.AIR, u)
        if u.SvGarrison or u.SvFall or moved >= 256 then
            u.SvTry, u.SvLag, u.SvNoPath = 0, 0, 0
        elseif air then
            -- (air: only an attack unit that never left the gate; escorts and cover follow their leader)
            if u.SvRole ~= 'cover' and u.SvRole ~= 'fighter' and u.SvSpawnX and Dist2(p[1], p[3], u.SvSpawnX, u.SvSpawnZ) < 15 * 15 then
                u.SvTry = (u.SvTry or 0) + 1
                if u.SvTry >= 3 then Recycle(S, sq, u, p, "air, never left the gate", now) else sq.reorder = true end
            elseif u.SvRole == 'cover' or u.SvRole == 'fighter' then
                -- (escort or cover with nothing left to guard: three checks, then it goes back into the budget)
                local orphan = (sq.class == 'air' and not m.attack[1]) or (sq.class ~= 'air' and nA == 0)
                if orphan then
                    u.SvTry = (u.SvTry or 0) + 1
                    if u.SvTry >= 3 then Recycle(S, sq, u, p, "its squad has no fighting unit left", now) end
                else
                    u.SvTry = 0
                end
            else
                u.SvTry = 0
            end
        else
            local support = Support[u.SvRole]
            -- is anything in reach? then it is fighting, not stuck
            local fighting = false
            if not support then
                local c = Units.Caps(u:GetUnitId())
                local reach = math.max(45, c.range, c.aaRange)
                fighting = EnemiesAround(S, p[1], p[3], reach, categories.ALLUNITS - categories.WALL)[1] ~= nil
            end
            if fighting then
                u.SvTry, u.SvLag, u.SvNoPath = 0, 0, 0
            else
                -- the others of the core (without this unit)
                local ox, oz
                if nA > 1 or (nA == 1 and anchors[1] ~= u) then
                    local n = nA
                    local sx, sz = ax * nA, az * nA
                    if not support and nA > 1 then sx, sz, n = sx - p[1], sz - p[3], nA - 1 end
                    ox, oz = sx / n, sz / n
                end
                -- can it walk to its squad? (to the nearest fighting unit of it: the core's middle can lie in a river or on a cliff)
                local noPath = false
                if ox then
                    local nx, nz, nd
                    for _, a in anchors do
                        if a ~= u then
                            local q = a:GetPosition()
                            local d = Dist2(p[1], p[3], q[1], q[3])
                            if not nd or d < nd then nx, nz, nd = q[1], q[3], d end
                        end
                    end
                    local okp, can = pcall(function() return u:CanPathTo({ nx, GetTerrainHeight(nx, nz), nz }) end)
                    noPath = okp and can == false
                elseif tp and sq.target.point and not sq.fixed then
                    local okp, can = pcall(function() return u:CanPathTo(tp) end)   -- (alone: can it walk to where it is sent?)
                    noPath = okp and can == false
                end
                if noPath then
                    u.SvNoPath = (u.SvNoPath or 0) + 1
                    if u.SvNoPath >= 2 then Recycle(S, sq, u, p, "cannot walk to its squad", now) end
                else
                    u.SvNoPath = 0
                    if nA == 0 or (coreArrived and not support) then
                        -- (no fighting unit left, or the core got where it was sent and nothing is in reach)
                        u.SvTry = (u.SvTry or 0) + 1
                        if u.SvTry >= 3 then
                            if coreArrived or (tp and sq.target.point and Dist2(p[1], p[3], tp[1], tp[3]) < 70 * 70) then Recycle(S, sq, u, p, 'arrived', now)
                            else Recycle(S, sq, u, p, "its squad has no fighting unit left", now) end
                        end
                    elseif support then
                        u.SvTry = 0   -- (it holds the formation)
                    else
                        -- a fighting unit: left behind by a core that moves away?
                        local lagging = ox and coreMoved >= 20 and Dist2(p[1], p[3], ox, oz) > 40 * 40
                        if lagging then
                            u.SvLag = (u.SvLag or 0) + 1
                            if u.SvLag >= 3 then
                                Recycle(S, sq, u, p, "left behind by its squad", now)
                            else
                                sq.reorder = true   -- (the squad's order again)
                            end
                        else
                            u.SvLag = 0
                        end
                    end
                end
            end
        end
    end
end

-- ---- the squad's turn ------------------------------------------------------------------------------------------------

local function StepSquad(S, sq, now)
    local m = Members(S, sq)
    if not m.all[1] then
        if sq.left > 0 then return true end      -- (not all of it is made yet)
        return false
    end
    if not sq.born then sq.born = now end
    -- where it is
    local cx, cz
    if sq.class == 'air' then cx, cz = Centroid(m.attack[1] and m.attack or m.escort) else cx, cz = Centroid(m.ground[1] and m.ground or m.cover) end
    if not cx then return true end
    sq.cx, sq.cz = cx, cz
    -- (a squad is held at its gate until all of it is made, so that it leaves as one)
    if sq.left > 0 and now - sq.born < 150 then return true end
    -- the target
    if sq.fixed then sq.target = sq.fixed end
    local t = sq.target
    if t and not t.point and not Alive(t.u) then t = nil; sq.target = nil; sq.nearSince = nil end
    if t and t.point and sq.class == 'navy' then
        if Dist2(cx, cz, t.pos[1], t.pos[3]) < 35 * 35 and now - (sq.targetAt or 0) > 100 then t = nil; sq.target = nil end
    end
    if t and Bad(S, sq, t) then t = nil; sq.target = nil end
    -- (an engineer walks: the squad looks again every 10 seconds instead of going where it was)
    local walked, since = nil, nil
    if t and t.walks and now - (sq.targetAt or 0) >= 100 then walked, since = t.key, sq.nearSince; t = nil; sq.target = nil end
    -- (a target is looked at again now and then: something nearer, or something it can hit, may have appeared)
    if t and t.point and not sq.fixed and sq.class ~= 'navy' and S.hasRealTargets and now - (sq.targetAt or 0) >= 100 then t = nil; sq.target = nil end
    if not t then
        if sq.class == 'navy' then
            local best = NearestTarget(S, sq, cx, cz)
            sq.target = best or NextBay(S, sq, cx, cz)
        else
            sq.target = NearestTarget(S, sq, cx, cz)
        end
        t = sq.target
        sq.targetAt = now
        sq.nearSince = t and t.key == walked and since or nil
        sq.reorder = true
        if t and sq.firstTarget == nil then sq.firstTarget = now end
    end
    if not t then
        -- nothing it can hit: the air group waits over the players' middle, and is recycled if that goes on
        sq.noTarget = sq.noTarget or now
        if sq.class == 'air' and now - sq.noTarget > 900 then
            for _, u in m.all do
                S.refund = S.refund + Units.Cost(u:GetUnitId())
                S.recycled = S.recycled + 1
                u:Destroy()
            end
            S.note(string.format("air squad %d had nothing it can hit for 90 seconds: recycled into the next wave", sq.id))
            return false
        end
        if sq.class ~= 'air' or not sq.waited then
            sq.waited = true
            local px, pz = S.playerCentre[1], S.playerCentre[2]
            local at = Ground(px, pz)
            sq.target = { pos = at, layer = 'Land', key = 'centre', point = true }
            t = sq.target
            sq.reorder = true
        end
    else
        sq.noTarget = nil
        sq.waited = nil
    end
    -- arrived and not hurting it: give it up (the layer rule is only a first guess)
    if t and t.u and Alive(t.u) then
        local p = t.pos
        local near = Dist2(cx, cz, p[1], p[3]) < 45 * 45
        if near then
            if not sq.nearSince then
                sq.nearSince = now
                sq.nearHp = t.u:GetHealth()
            else
                local patience = sq.class == 'air' and 600 or 900
                if now - sq.nearSince > patience then
                    if t.u:GetHealth() >= sq.nearHp - 1 then
                        GiveUp(S, sq, t, "arrived and did no damage")
                        sq.target = nil
                        sq.nearSince = nil
                        return true
                    else
                        sq.nearSince = now
                        sq.nearHp = t.u:GetHealth()
                    end
                end
            end
        else
            sq.nearSince = nil
        end
    end
    -- tactics
    if sq.class ~= 'air' and not S.rs then   -- [rsbal1] (the mode's wave never steps back: it attacks)
        Kite(S, sq, m, now)
        Fallback(S, sq, m, now)
        Focus(S, sq, m, now, cx, cz)
    end
    if S.rs and sq.assigned then   -- [rsbal1] (a target of the squad's units died: new orders now)
        for _, at in sq.assigned do
            if at.u and not Alive(at.u) then sq.reorder = true; break end
        end
    end
    -- a unit with nothing to do needs its order
    local idle = false
    for _, u in m.all do
        if not u.SvKite and not u.SvFall and not u.SvFocus and u:IsIdleState() then idle = true; break end
    end
    if sq.class ~= 'air' and m.ex and m.ex.SvFall and m.ex:IsIdleState() then m.ex.SvFall = nil; idle = true end
    if sq.reorder or (idle and now - (sq.lastOrder or -1000) >= 50) then
        sq.reorder = false
        GiveOrders(S, sq, m)
    end
    Stuck(S, sq, m, now)
    return true
end

-- every squad, once; the beat's work is spread: StepTicks apart
function Step(S)
    local now = GetGameTick()
    local keep = {}
    for _, sq in S.squads do
        if StepSquad(S, sq, now) then table.insert(keep, sq) end
    end
    S.squads = keep
end

-- a new squad: members = the units made for it so far (S.pending adds the rest); class land | air | navy
function NewSquad(S, spec, wave)
    S.squadId = S.squadId + 1
    local sq = {
        id = S.squadId, class = spec.kind, wave = wave, units = {}, left = 0, seen = {}, canHit = {},
        faction = spec.faction, tier = spec.tier, hp = spec.hp,
    }
    -- what its attackers can hit
    local ids = {}
    if spec.ex then table.insert(ids, spec.ex) end
    for _, mem in spec.members do
        if spec.kind ~= 'air' or mem.role ~= 'fighter' then table.insert(ids, mem.id) end
    end
    for _, layer in { 'Land', 'Water', 'Seabed', 'Sub' } do
        for _, id in ids do
            if Units.CanHit(id, layer) then sq.canHit[layer] = true; break end
        end
    end
    table.insert(S.squads, sq)
    return sq
end
