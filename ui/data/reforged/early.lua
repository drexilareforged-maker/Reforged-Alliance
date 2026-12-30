-- Reforged AI (round 19, 2026-12-28; the level flag r19Early): the commander in the first minutes.
--
-- He is the strongest unit of the first ten minutes: over 10,000 of health and the shots of ten tanks. Against M28 on SCMP_016
-- (lab game W4) its commander came with two to thirteen tanks at 4:12, stood 25 to 70 from our start to 6:33 and shot what came
-- out of our factories one by one, while ours built on 30 away: in the opening he had no orders for a fight at all.
-- So: while something of theirs that fights is near home or near him, the fight of him and the units about him against all of
-- theirs there is foretold; he goes when it pays, at their commander first when that one is hurt more than he; he stays by
-- the units, not past K.leash from home, and leaves when hurt. Else he builds on. Fair: only what our side sees.

local Shadow = import('/moho64ui/reforged/shadow.lua')
local Commander = import('/moho64ui/reforged/commander.lua')

K = {
    from = 1500, until_ = 7200,    -- ticks: 2:30 to 12:00
    home = 75,                     -- theirs this near our start ...
    him = 38,                      -- ... or this near him count
    leash = 85,                    -- he goes no further from the start
    ours = 45,                     -- ours this near him or theirs fight with him
    seconds = 35,
    margin = -0.05,                -- foretold: what they lose less what we lose, of all there (0: even)
    keep = 0.15,                   -- (once in the fight so much worse is still borne)
    hurt = 0.45, gone = 0.62,      -- he leaves under this health, and comes back over this
    acuBonus = 0.15,               -- their commander among them: worth so much more
    reach = 20, memory = 50, every = 10, calm = 40,
    -- the front: with their start this near he goes out with the army once the base stands, and the army holds the middle.
    -- (M28's does; its army of the same mass kept ours at home through the forecast, and it took 16 of the 26 points of 016)
    frontMost = 430, frontFrom = 2400, frontUntil = 6600, frontFacs = 3, frontArmy = 250,
    frontHp = 0.7, frontShare = 0.42, frontMax = 0.5, behind = 8, withR = 70, frontLeash = 0.6,
    stay = 0.3, stayLeast = 40,    -- (r22Stay)
}

local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end
local function Dist(x1, z1, x2, z2) return VDist2(x1, z1, x2, z2) end
local function Ground(x, z) return { x, GetTerrainHeight(x, z), z } end
local function Hp(u) return u:GetHealth() / math.max(1, u:GetMaxHealth()) end

local function EnemyD(st)
    if st.r19EnemyD then return st.r19EnemyD end
    local best
    for _, e in (st.enemies or {}) do
        local d = e.x and Dist(e.x, e.z, st.x, st.z)
        if d and (not best or d < best) then best = d end
    end
    st.r19EnemyD = best or 9999
    return st.r19EnemyD
end

-- (round 22, r22Stay) how far from home he fights where the starts are close: K.stay of the way to the nearest. On SCMP_015 they
-- are 153 apart and his 85 and R15MHome's 100 are more than half of it: in seven early losses he had been 38 to 92 out in six,
-- with 5 and 4 of ours by him and 20 and 16 of theirs in the two farthest (xcc_f12081, xcc_f1207o)
function Stay(st, leash)
    return math.min(leash, math.max(K.stayLeast, K.stay * EnemyD(st)))
end

-- whether he is of the front now (once out he stays so until hurt, or the time is over)
function Front(st)
    local acu = st.acu
    if st.L.r19Front == false or Gone(acu) or st.tick < K.frontFrom or st.tick > K.frontUntil then return false end
    if EnemyD(st) > K.frontMost then return false end
    local S = st.r19acu
    if not S or S.back then return false end
    if S.front then return true end
    if Hp(acu) < K.frontHp or (st.landFactories or 0) < K.frontFacs then return false end
    local C = st.cmd
    local m = 0
    for _, u in (C and C.body or {}) do
        if not Gone(u) then m = m + ((u:GetBlueprint().Economy or {}).BuildCostMass or 0) end
    end
    if m < K.frontArmy then return false end
    S.front = true
    LOG(string.format('Reforged r19 army %d: %d:%02d the commander goes to the front with %.0f mass of army, %d factories', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), m, st.landFactories or 0))
    return true
end

-- (command.lua's gate) our commander when he is with the body: near its middle and well
function With(st, bx, bz)
    local acu = st.acu
    if Gone(acu) or Hp(acu) < K.hurt + 0.05 or (st.r19acu and st.r19acu.back) then return nil end
    local x, _, z = acu:GetPositionXYZ()
    if Dist(x, z, bx, bz) > K.withR then return nil end
    return acu
end

-- (command.lua's guard point) how far out the army holds: a share of the way to their start, and the most
function Shares(st)
    if Front(st) then return K.frontShare, K.frontMax end
    return nil
end

-- his place at the front: a little behind the army's point, or by the army when it is elsewhere
local function GoFront(st, S, acu, ax, az)
    local C = st.cmd
    local r = C and C.r12
    if not r or not r.gx then return false end
    local gx, gz = r.gx, r.gz
    local n, bx, bz = 0, 0, 0
    for _, u in (C.body or {}) do
        if not Gone(u) then
            local x, _, z = u:GetPositionXYZ()
            n, bx, bz = n + 1, bx + x, bz + z
        end
    end
    if n < 3 then return false end
    bx, bz = bx / n, bz / n
    if Dist(bx, bz, gx, gz) > 40 then gx, gz = bx, bz end
    local d = math.max(1, Dist(gx, gz, st.x, st.z))
    local back = math.min(K.behind, d)
    gx, gz = gx + (st.x - gx) / d * back, gz + (st.z - gz) / d * back
    if Dist(ax, az, gx, gz) > 12 and (not S.goTick or st.tick - S.goTick >= 30 or acu:IsIdleState()) then
        S.goTick = st.tick
        acu.ReforgedJob = nil
        IssueClearCommands({ acu })
        IssueMove({ acu }, Ground(gx, gz))
    end
    return true
end

local function Say(st, S, text)
    if S.lines and S.lines >= 60 then return end
    S.lines = (S.lines or 0) + 1
    LOG(string.format('Reforged r19 army %d: %d:%02d the commander %s', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), text))
end

local function Leave(st, S, why)
    if S.on then Say(st, S, 'builds on: ' .. why) end
    S.on = false
    S.target = nil
    if S.front and not S.back and Front(st) and not Gone(st.acu) then
        local ax, _, az = st.acu:GetPositionXYZ()
        return GoFront(st, S, st.acu, ax, az)
    end
    S.front = nil
    return false
end

-- true: he is at it (no other orders for him)
function Acu(st)
    local acu = st.acu
    if Gone(acu) or not st.cmd or st.tick < K.from or st.tick > K.until_ then return false end
    local S = st.r19acu
    if not S then
        S = { on = false, tick = 0, n = 0 }
        st.r19acu = S
    end
    if st.tick - S.tick < K.every then return S.on or S.back or false end
    S.tick = st.tick
    local ax, _, az = acu:GetPositionXYZ()
    local hp = Hp(acu)
    -- what of theirs is about: seen now or a moment ago
    local recs, units = {}, {}
    local near, nd, boss
    local cx, cz = 0, 0
    local now = GetGameTick()
    local T = st.cmd.T
    for _, id in T.order do
        local m = T.mem[id]
        local s = m.stats
        if s and s.dps > 0 and m.uid and (m.land or m.command) and m.mobile and not m.naval and now - m.tick <= K.memory then
            local dh, dc = Dist(m.x, m.z, st.x, st.z), Dist(m.x, m.z, ax, az)
            if dh <= K.home or dc <= K.him then
                table.insert(recs, { uid = m.uid, x = m.x, z = m.z, hp = (s.maxHp or 1) * (m.hp or 1), enh = m.r12enh, kite = (not m.command) or nil })
                cx, cz = cx + m.x, cz + m.z
                if m.unit and not Gone(m.unit) then
                    if m.command then boss = { u = m.unit, d = dc, hp = m.hp or 1, x = m.x, z = m.z } end
                    if (not nd) or dc < nd then near, nd = m.unit, dc end
                end
            end
        end
    end
    local n = table.getn(recs)
    if n > 0 then S.last = st.tick end
    -- hurt: home, away from them, mended
    if S.back or hp < K.hurt then
        if n == 0 or hp > K.gone then
            S.back = nil
            if n == 0 then return Leave(st, S, 'nothing about') end
        else
            if not S.back then Say(st, S, string.format('leaves the fight at %.0f%% of his health', hp * 100)) end
            S.back, S.on = true, false
            if near and nd < 45 and (not S.goTick or st.tick - S.goTick >= 25) then
                S.goTick = st.tick
                local x, _, z = near:GetPositionXYZ()
                -- (between home and the side away from them)
                local dx, dz = ax - x, az - z
                local d = math.max(1, math.sqrt(dx * dx + dz * dz))
                local gx, gz = ax + dx / d * 25, az + dz / d * 25
                if Dist(gx, gz, st.x, st.z) > 45 then gx, gz = st.x + dx / d * 20, st.z + dz / d * 20 end
                gx, gz = math.max(8, math.min(st.mapW - 8, gx)), math.max(8, math.min(st.mapH - 8, gz))
                IssueClearCommands({ acu })
                IssueMove({ acu }, Ground(gx, gz))
            end
            Commander.Fire(st, acu)
            Commander.Mend(st, acu)
            return true
        end
    end
    if n == 0 then
        if S.on and st.tick - (S.last or 0) < K.calm then return true end
        Front(st)
        return Leave(st, S, 'nothing about')
    end
    if not near then return S.on end
    cx, cz = cx / n, cz / n
    -- ours about him or them
    local list = { acu }
    for _, u in (st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then
            local x, _, z = u:GetPositionXYZ()
            if Dist(x, z, ax, az) <= K.ours or Dist(x, z, cx, cz) <= K.ours then table.insert(list, u) end
        end
    end
    local ours = Shadow.Seen(list)
    local ok, lo, lt, mo, mt = pcall(Shadow.GateRecs, ours, recs, { seconds = K.seconds, dt = 0.2 })
    if not ok then
        if not S.warned then S.warned = true WARN('Reforged AI, early: ' .. tostring(lo)) end
        return false
    end
    if not lo then return S.on end
    local v = (lt - lo) / math.max(1, mo + mt) * 2
    if boss then v = v + K.acuBonus * (hp - boss.hp + 0.5) * 2 end
    local need = S.on and (K.margin - K.keep) or K.margin
    if v < need then
        S.no = (S.no or 0) + 1
        if S.on then Say(st, S, string.format('lets it be: %d of theirs, foretold %.2f', n, v)) end
        S.on = false
        -- (at the front: back to the army and home with it)
        if S.front then
            if near and nd < 30 and (not S.goTick or st.tick - S.goTick >= 25) then
                S.goTick = st.tick
                IssueClearCommands({ acu })
                IssueMove({ acu }, Ground(st.x, st.z))
            end
            Commander.Fire(st, acu)
            return true
        end
        return false
    end
    -- whom: their commander when he is the weaker or the only one near, else the nearest
    local target, td = near, nd
    if boss and (boss.hp <= hp + 0.1 or n <= 2) and boss.d <= 45 then target, td = boss.u, boss.d end
    local x, _, z = target:GetPositionXYZ()
    -- (too far out: he does not begin it, and leaves it but for what is in his reach)
    local leash = S.front and math.max(K.leash, K.frontLeash * EnemyD(st)) or K.leash
    if st.L.r22Stay and not S.front then leash = Stay(st, leash) end
    if Dist(x, z, st.x, st.z) > (S.on and leash + 10 or leash) then
        if not S.on then
            if S.front then return GoFront(st, S, acu, ax, az) end
            return false
        end
        if td > K.reach + 5 then return Leave(st, S, 'they are too far out') end
    end
    if not S.on then
        S.on = true
        S.n = S.n + 1
        S.target = nil
        Say(st, S, string.format('joins the fight %.0f from home: %d of theirs%s, %d of ours with him, foretold %.2f (he %.0f%%)', Dist(x, z, st.x, st.z), n,
            boss and string.format(' and their commander at %.0f%%', boss.hp * 100) or '', table.getn(list) - 1, v, hp * 100))
    end
    Commander.Fire(st, acu)
    local tid = target:GetEntityId()
    if S.target ~= tid or (st.tick - (S.goTick or 0) >= 40 and not acu:IsUnitState('Attacking')) then
        S.target, S.goTick = tid, st.tick
        acu.ReforgedJob = nil
        IssueClearCommands({ acu })
        IssueAttack({ acu }, target)
    end
    return true
end
