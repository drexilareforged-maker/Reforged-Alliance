-- Reforged AI (round 55, 2026-12-31; ours): all at once at their commander when he stands out from his base with few by him (r55Kill).
-- Off by default.
--
-- Why. Against M28AI on SCMP_012, 013 and 016 (24 games, minutes 4 to 8, this PC) his commander killed 37 % of the army we lost. He
-- walks out to 60 to 120 from our start, often with 1 to 4 units by him, and met one to four of ours at a time while ten stood at
-- home; once he was down to 56 % of his health with 23 of ours about and walked off.
--
-- The rule. Known only from the threat map (seen in the last seconds). What all our land fighters within `call` of him could do to him
-- before they are dead, his guard shooting at them, is foretold: their fire times their health, over twice his side's fire, against his
-- health. From `go` on they are taken from whatever they do and gather out of his reach; when `full` of them are there, or he is at
-- our commander, all go in and stay at him while he walks, until he is dead, back at his base or the foretelling has turned (`stay`).
--
-- The same on every machine: arrays in a fixed order (memory in its order, units by id), nothing of the interface is read.

local K = {
    from = 1500,
    base = 60,                  -- he is at least this far from their starts
    call = 130, fresh = 50,     -- who counts; how old a sight of him may be (ticks)
    guard = 34,                 -- who is this near him shoots with him
    near = 48, full = 0.6, wait = 250,
    stand = 40,                 -- the gathering place: this far from him, on our side
    go = 0.7, stay = 0.3,       -- (the foretelling is too dark: our commander and five tanks, foretold 0.6, took him from 98 % to 47 %)
    stall = 80, less = 0.03,    -- his health fell by less than this in that many ticks: he is walking off, let him go
    aim = 0.75,                 -- the share of the fire that lands
    kill = 450,                 -- not when it would take longer (ticks)
    rest = 100,
    lost = 120,                 -- out of sight this long he is still followed, the way he went (ticks)
    past = 8, lead = 45,        -- a drive past him ends this far ahead of him; how far ahead the order goes
    sure = 1.5,                 -- (but not from him who is as good as dead)
    out = 110, low = 0.35,      -- our commander goes no further from our start than this, but after one with so little health left
    duel = 60, duelHp = 0.45,   -- our commander counts, and goes for him, from this near and with this much health
}
local function N(st, k)
    local v = st.L and st.L['r55_' .. k]
    if v == nil then return K[k] end
    return v
end

local function D(x, z, x2, z2) return math.sqrt((x - x2) * (x - x2) + (z - z2) * (z - z2)) end
local function Ok(u) return u and not u.Dead and not u:BeenDestroyed() end
local function Num(u) return tonumber(u:GetEntityId()) or 0 end
local function Go(x, z) return { x, GetTerrainHeight(x, z), z } end
local function Stats(u) return import('/moho64ui/reforged/command.lua').UnitStats(u) end

local function State(st)
    local H = st.r55k
    if not H then
        H = { tick = -1000, units = {}, gathers = 0, strikes = 0, kills = 0, off = 0, lost = 0 }
        st.r55k = H
    end
    return H
end

-- all back to the army, their orders for him taken back (left on, our commander followed him alone to his base and died there, SCMP_016,
-- seed 4427, 7:51)
local function Free(H, st)
    local back = {}
    for _, u in ipairs(H.units) do
        if Ok(u) and u.R20Away == 'kill' then
            u.R20Away, u.ReforgedJoin = nil, true
            table.insert(back, u)
        end
    end
    if back[1] then
        IssueClearCommands(back)
        IssueMove(back, Go(st.rx or st.x, st.rz or st.z))
    end
    if H.acuTick and Ok(st.acu) then
        IssueClearCommands({ st.acu })
        local x, _, z = st.acu:GetPositionXYZ()
        if D(x, z, st.x, st.z) > 40 then IssueMove({ st.acu }, Go(st.x, st.z)) end
    end
    H.acuTick = nil
    H.units, H.state, H.id, H.him, H.now = {}, nil, nil, nil, nil
end

local function Say(st, H, tick, what, f, m)
    LOG(string.format('Reforged kill army %d: %d:%02d %s: he %.0f from our start at %.0f%%, guard %d; ours %d (%d near), foretold %.2f, those near %.2f', st.index,
        math.floor(tick / 600), math.floor(math.mod(tick, 600) / 10), what, D(m.x, m.z, st.x, st.z), 100 * (m.hp or 1), f and f.guard or 0, f and f.n or 0, f and f.nNear or 0,
        f and f.all or 0, f and f.near or 0))
end

local function FromTheirs(st, x, z)
    local bd
    for _, e in ipairs(st.enemies or {}) do
        if e.x then
            local d = D(x, z, e.x, e.z)
            if not bd or d < bd then bd = d end
        end
    end
    return bd or 9999
end

-- their commander that is out: the one we are at, else the nearest to our start
local function Him(st, H, T, tick)
    local best, bd
    for _, id in ipairs(T.order) do
        local m = T.mem[id]
        if m and m.command and not m.lost and m.stats and tick - m.tick <= N(st, 'fresh') and (m.unit == nil or Ok(m.unit)) then
            local far = FromTheirs(st, m.x, m.z)
            if far >= N(st, 'base') * (H.id == id and 0.8 or 1) then
                local d = D(m.x, m.z, st.x, st.z) - (H.id == id and 60 or 0)
                if not bd or d < bd then best, bd = m, d end
            end
        end
    end
    return best
end

-- where he is: as seen, or by the way he went when he is out of sight (the threat map forgets who is not where one of ours looks:
-- SCMP_013, seed 4421, 5:36: he fell from 84 % to 54 % in 11 s, stepped out of sight, and all turned back)
local function Follow(st, H, m, tick)
    local q = H.him
    if m then
        local vx, vz = 0, 0
        if q and q.id == m.id then
            vx, vz = q.vx, q.vz
            if m.tick > q.tick and m.tick - q.tick <= 60 then vx, vz = (m.x - q.x) / (m.tick - q.tick), (m.z - q.z) / (m.tick - q.tick) end
        end
        H.him = { id = m.id, unit = m.unit, stats = m.stats, hp = m.hp, tick = m.tick, x = m.x, z = m.z, vx = vx, vz = vz }
        return m
    end
    if not H.state or not q or tick - q.tick > N(st, 'lost') then return nil end
    local t = tick - q.tick
    local x, z = q.x + q.vx * t, q.z + q.vz * t
    x, z = math.max(4, math.min(st.mapW - 4, x)), math.max(4, math.min(st.mapH - 4, z))
    if FromTheirs(st, x, z) < N(st, 'base') * 0.8 then return nil end
    return { id = q.id, unit = q.unit, stats = q.stats, hp = q.hp, tick = q.tick, x = x, z = z }
end

local function Foretell(st, T, m, tick)
    local fire, guard = m.stats.dps or 0, 0
    for _, id in ipairs(T.order) do
        local f = T.mem[id]
        if f and f ~= m and not f.lost and (f.land or f.guns) and not f.naval and f.stats and (f.stats.dps or 0) > 0 and (f.guns and not f.land or tick - f.tick <= 100) then
            local d = D(f.x, f.z, m.x, m.z)
            if d <= N(st, 'guard') then
                fire = fire + f.stats.dps * (f.stats.acc or 1)
                if f.land and not f.scout then guard = guard + 1 end
            end
        end
    end
    fire = math.max(20, fire)
    local list, all, near = {}, { fire = 0, hp = 0 }, { fire = 0, hp = 0 }
    local n, nNear = 0, 0
    for _, u in ipairs(st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        if Ok(u) and u:GetFractionComplete() == 1 and not EntityCategoryContains(categories.SCOUT, u) and not u.R15Duel and not u.ReforgedGuard and (not u.R20Away or u.R20Away == 'kill') then
            local _, hp, dps, range, speed, acc = Stats(u)
            if dps > 0 then
                local x, _, z = u:GetPositionXYZ()
                local d = D(x, z, m.x, m.z)
                if d <= N(st, 'call') then
                    local hit = dps * math.max(0.5, acc)
                    table.insert(list, { u = u, id = Num(u), d = d, range = range, speed = speed, x = x, z = z })
                    all.fire, all.hp, n = all.fire + hit, all.hp + hp, n + 1
                    if d <= N(st, 'near') then near.fire, near.hp, nNear = near.fire + hit, near.hp + hp, nNear + 1 end
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    -- (our commander counts when he is near him: his fire, and half his health. SCMP_016, seed 4423, 6:29 to 7:26: he fought him alone
    -- from 97 % down to 47 % while ten of ours stood at home)
    local ours = st.acu
    if Ok(ours) then
        local x, _, z = ours:GetPositionXYZ()
        local d = D(x, z, m.x, m.z)
        local _, hp, dps = Stats(ours)
        if d <= N(st, 'duel') and hp >= N(st, 'duelHp') * ours:GetMaxHealth() then
            all.fire, all.hp = all.fire + dps, all.hp + 0.5 * hp
            if d <= 32 then near.fire, near.hp = near.fire + dps, near.hp + 0.5 * hp end
        end
    end
    local his = math.max(100, (m.stats.maxHp or 12000) * (m.hp or 1))
    local function Of(s)
        if s.fire <= 0 then return 0, 9999 end
        return N(st, 'aim') * s.fire * s.hp / (2 * fire) / his, 10 * his / (N(st, 'aim') * s.fire)
    end
    local f = { list = list, n = n, nNear = nNear, guard = guard }
    f.all, f.time = Of(all)
    f.near, f.nearTime = Of(near)
    f.part = n > 0 and nNear / n or 0
    return f
end

function Step(st, C, tick)
    if tick < N(st, 'from') or not C or not C.T then return end
    local H = State(st)
    if tick - H.tick < 10 then return end
    H.tick = tick
    local T = C.T
    local was = H.state and H.him
    local m = Follow(st, H, Him(st, H, T, tick), tick)
    if H.state and was and was.unit and not Ok(was.unit) then
        H.kills = H.kills + 1
        Say(st, H, tick, 'DEAD', nil, was)
        Free(H, st)
        return
    end
    if not m then
        if H.state then
            H.off = H.off + 1
            if was then Say(st, H, tick, 'out of sight or home', nil, was) end
            Free(H, st)
            H.restTill = tick + N(st, 'rest')
        end
        return
    end
    if not H.state and tick < (H.restTill or 0) then return end
    local f = Foretell(st, T, m, tick)
    if H.state then
        local p = H.state == 'strike' and math.max(f.near, f.all) or f.all
        -- (no gain any more: 86 % to 60 % in 15 s, then 60 % to 58 % in 40 s behind him, and nine tanks lost to his guns)
        local stalled = false
        if H.state == 'strike' then
            table.insert(H.hist, { tick, m.hp or 1 })
            while H.hist[2] and tick - H.hist[2][1] >= N(st, 'stall') do table.remove(H.hist, 1) end
            stalled = tick - H.hist[1][1] >= N(st, 'stall') and H.hist[1][2] - (m.hp or 1) < N(st, 'less') and f.all < N(st, 'sure')
        end
        if p < N(st, 'stay') or m.id ~= H.id or stalled then
            H.off = H.off + 1
            Say(st, H, tick, stalled and 'off (no gain)' or 'off', f, m)
            Free(H, st)
            H.restTill = tick + N(st, 'rest')
            return
        end
    else
        if f.all < N(st, 'go') or f.time > N(st, 'kill') then return end
        H.state, H.id, H.since, H.gathers = 'gather', m.id, tick, H.gathers + 1
        H.sentX, H.at = nil, {}
        Say(st, H, tick, 'gather', f, m)
    end
    -- who is with it
    local units, new = {}, {}
    for _, c in ipairs(f.list) do
        table.insert(units, c.u)
        if c.u.R20Away ~= 'kill' then c.u.R20Away = 'kill' H.at[c.id] = nil end
    end
    for _, u in ipairs(H.units) do
        if Ok(u) and u.R20Away == 'kill' then
            local x, _, z = u:GetPositionXYZ()
            if D(x, z, m.x, m.z) > N(st, 'call') then u.R20Away = nil end
        elseif not Ok(u) then H.lost = H.lost + 1 end
    end
    H.units = units
    if not units[1] then Free(H, st) return end
    local ours = st.acu
    local atOurs = false
    if Ok(ours) then
        local x, _, z = ours:GetPositionXYZ()
        atOurs = D(x, z, m.x, m.z) <= 28
    end
    if H.state == 'gather' and (f.part >= N(st, 'full') or atOurs or (tick - H.since >= N(st, 'wait') and f.near >= N(st, 'go') * 0.8)) then
        H.state, H.strikes, H.at, H.hist = 'strike', H.strikes + 1, {}, { { tick, m.hp or 1 } }
        Say(st, H, tick, 'strike', f, m)
    end
    local seen = m.tick == T.tick and Ok(m.unit)
    H.now = { x = m.x, z = m.z, unit = seen and m.unit or nil }
    if H.state == 'strike' then
        if seen ~= H.seen then H.seen, H.at = seen, {} end
        -- Each by an order of its own (one order for all walked them at a formation's pace, 1.0 to 1.8 of 3.0), and as few as can be:
        -- every new order brakes. Measured (eight tanks from 22 behind a commander who walks, 20 s): on a move past him 1,910 (UEF),
        -- 2,097 (Cybran), 2,310 (Aeon) of damage, by an attack order 471, 419, 1,675. So while he walks: past him, shooting, to a place
        -- ahead; who is ahead stands and shoots until he has gone by. While he stands: the attack order
        local q = H.him
        local speed = math.sqrt(q.vx * q.vx + q.vz * q.vz)
        local walks = speed > 0.07
        local ux, uz = q.vx / math.max(0.001, speed), q.vz / math.max(0.001, speed)
        for _, c in ipairs(f.list) do
            local a = H.at[c.id]
            local rx, rz = c.x - m.x, c.z - m.z
            local ahead = rx * ux + rz * uz
            local side = rx * uz - rz * ux
            local drive = (walks or not seen) and (ahead < N(st, 'past') and not (a and not a.x and ahead > -4) or c.d > c.range)
            if drive then
                local lead = N(st, 'lead')
                local off = math.max(5, math.min(11, math.abs(side))) * (side < 0 and -1 or 1)
                if not walks then lead, off = 0, 0 end
                local gx, gz = m.x + ux * lead + uz * off, m.z + uz * lead - ux * off
                gx, gz = math.max(4, math.min(st.mapW - 4, gx)), math.max(4, math.min(st.mapH - 4, gz))
                -- (again when it is there, when he went another way: the place is off the line he walks on, or nearly behind him)
                local again = not a or not a.x or D(c.x, c.z, a.x, a.z) < 6
                if not again and tick - a.t >= 40 then
                    local ax, az = a.x - m.x, a.z - m.z
                    again = ax * ux + az * uz < 12 or math.abs(ax * uz - az * ux) > 18
                end
                if again then
                    IssueClearCommands({ c.u })
                    IssueMove({ c.u }, Go(gx, gz))
                    H.at[c.id] = { t = tick, x = gx, z = gz }
                end
                if seen and c.d <= c.range then
                    for i = 1, c.u:GetWeaponCount() do
                        local w = c.u:GetWeapon(i)
                        if w then pcall(function() w:SetTargetEntity(m.unit) end) end
                    end
                end
            elseif not a or a.x or tick - a.t >= 100 or c.u:IsIdleState() then
                H.at[c.id] = { t = tick }
                IssueClearCommands({ c.u })
                if seen then IssueAttack({ c.u }, m.unit) else IssueMove({ c.u }, Go(m.x, m.z)) end
            end
        end
        return
    end
    -- the gathering place: from him towards the middle of ours
    local sx, sz = 0, 0
    for _, c in ipairs(f.list) do sx, sz = sx + c.x, sz + c.z end
    sx, sz = sx / f.n, sz / f.n
    if D(sx, sz, m.x, m.z) < 12 then sx, sz = st.x, st.z end
    local d = math.max(1, D(sx, sz, m.x, m.z))
    local gx, gz = m.x + (sx - m.x) / d * N(st, 'stand'), m.z + (sz - m.z) / d * N(st, 'stand')
    local moved = not H.sentX or D(gx, gz, H.sentX, H.sentZ) > 10
    if moved then H.sentX, H.sentZ, H.at = gx, gz, {} end
    for _, c in ipairs(f.list) do
        if not H.at[c.id] and D(c.x, c.z, H.sentX, H.sentZ) > 12 then table.insert(new, c.u) end
        H.at[c.id] = { t = tick }
    end
    if new[1] then
        IssueClearCommands(new)
        IssueMove(new, Go(H.sentX, H.sentZ))
    end
end

-- our commander while they strike: at him too, from near and with health enough (ai.lua, EcoStep, before his other rules); true when he is
function Acu(st)
    local H, acu = st.r55k, st.acu
    if not H or H.state ~= 'strike' or not Ok(acu) or acu:IsUnitState('Enhancing') or acu:IsUnitState('Upgrading') then return false end
    local m = H.now
    if not m or acu:GetHealth() < N(st, 'duelHp') * acu:GetMaxHealth() then return false end
    local x, _, z = acu:GetPositionXYZ()
    if D(x, z, m.x, m.z) > N(st, 'duel') or (D(x, z, st.x, st.z) > N(st, 'out') and (H.him.hp or 1) > N(st, 'low')) then return false end
    if st.tick - (H.acuTick or -99) >= 50 then
        H.acuTick = st.tick
        IssueClearCommands({ acu })
        import('/moho64ui/reforged/commander.lua').Fire(st, acu)   -- (his overcharge on the guard first, when the energy is there)
        if Ok(m.unit) then IssueAttack({ acu }, m.unit) else IssueMove({ acu }, Go(m.x, m.z)) end
    end
    return true
end

function Status(st)
    local H = st.r55k
    if not H then return '' end
    return string.format('; kill: gathered %d, struck %d, let go %d, dead %d, ours lost at it %d%s', H.gathers, H.strikes, H.off, H.kills, H.lost, H.state and (' now ' .. H.state) or '')
end
