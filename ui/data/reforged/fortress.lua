-- Reforged AI: the moving fortress (ours, round 20: the main army is the fortress that
-- protects the engineers who make fortified points; the level flag r20Hold). archive/ai-plans/round-20-fortress.md, sections 6, 14
-- and 15. Nothing of it comes from another AI. The buildings behind the army are eco/front.lua's.
--
-- Why: in base game QA1 the army stood 11 from home from 13:00 to 21:00 (6,900 to 28,400 of mass), then walked 700 to their
-- base and lost its waves there one after the other (28,700 lost in 5 minutes, then home again, all the way).
--   bounds   before a campaign the army goes forward along the way to their start in bounds of K.bound, each foretold first,
--            and stands on a line; P, the works' place, is K.back behind it. A campaign musters at the line, not at home.
--   stand    every 2 s: go at them when that pays (launchers first, then artillery), stand, step out from under shells, or
--            give the line up and go to the one behind (the arena: whoever holds still loses, so in contact it goes at them
--            unless standing is foretold better)
--   campaign it stops when it goes badly, to let its waves come up, and steps back to where it last stood
--
-- Repair at P (design 6.4) was built and taken out: 82 hurt units sent in three games, none came back mended, the most died on the
-- way (xhrA1, xhrA3, xhrBL2); sent only while a mender stood at P, with r20Point, 4 in two games, none mended (xhcJ1, xhcJ8).
--
-- Measured in the lab (2026-12-29, against the base with r19Push and r19Outlet, same seeds, three seed sets of eleven games: nine
-- against ourselves, two against LOUD). Wins 19 against 13: six games won that the base did not win, none the other way. Exchange
-- 1.12, 1.05 and 0.96 (the last on seeds not used before), together 1.04 (0.97 to 1.12, one standard error): not shown. Against
-- ourselves 1.13 (27 pairs), against LOUD 0.71 (6 pairs), where five of the six wins came earlier. M28: all lost, as in the base.
-- Against the base with the campaign's bled repair (r20-merge, add9100, the same seeds): wins 19 against 15 (five only here, one
-- only there), exchange 1.02 (0.95 to 1.09): ourselves 1.09, LOUD 0.74. So: more games won, no better exchange shown.
-- Pit 5 (lab/pits/xh5.lua, ten fights each): 0.64 with the artillery mix against 0.20 on hold, better in 9 of 10.
--
-- st.front (written here only): { n, state = 'bound' | 'stand' | 'march' | 'drop', x, z (the works), lx, lz (the middle of
--   the army's line), dx, dz (towards the enemy), since, own (the body's orders are ours), cover (engineers may work there),
--   taken (and nothing near for K.takenTicks), odds, mass, theirs, stands (a finished building of the point stands),
--   homeUnder }; nil: nothing of this runs.
-- On units: R20Body (of the fortress's body), R20Det (sent at a small group behind).
-- Lists in entity-id order (command.lua's), no clock but the game's tick: every PC gives the same orders.

local Shadow = import('/moho64ui/reforged/shadow.lua')
local Dist = VDist2

K = {
    from = 4800,                             -- 8:00, as the campaign
    every = 20,                              -- ticks between two decisions
    first = 120, firstShare = 0.45, bound = 65, back = 40, endAt = 75,
                                             -- (Reforged tier-2 artillery reaches 115: 75 past the line, the next line is 65 on)
    minMass = 2500, keepMass = 1500, hp = 0.75, homeThreat = 0.5, homeR = 130,
    kill = 1.3, left = 0.5, unseen = 0.5, nearR = 90, judge = 100, core = 0.6,
    farGun = 100, farGunMost = 200, gunPad = 8,
    stay = 150, workStay = 1500, lateBound = 1500,
    coreWait = 900,                          -- (so long at a line, and it no longer waits for most of those on their way: wave after wave set out, and
                                             -- in lab game XG014-4701s2 it stood from 25:00 to 32:00 with 34,000 there and 95 units coming; the forecast is of the core alone)
    sortie = 1.2, sortieOut = 75, commander = 130, commanderLeft = 0.3,
    give = -0.30, giveWork = -0.40,
    lean = 2,                                -- (what is foretold killed, times this, where standing and going are weighed: Stand)
    badTicks = 300, badLost = 0.25,
    fire = 0.015, fireTicks = 50, stepOut = 25, stepTicks = 150,
    bar = 1800, rest = 300, takenTicks = 150, coverPad = 8,
    waveLeast = 1200, waveShare = 0.2, homeShare = 0.1,
    det = 2, detLeast = 60, detMost = 0.3, detOver = 2, detTicks = 900,
    stopAfter = 70, stopMargin = 0.15, stopTrade = 1.2, stopWindow = 1200, stopLost = 0.2, stopMost = 900, stopRest = 900, stopEnd = 110,
    cell = 16, step = 6, wayWork = 250,
    thin = 170, seconds = 45, dt = 0.25,        -- (240 records took up to 35 ms a decision, xhH8)
    grace = 150, graceLost = 0.15, dropTicks = 100, workR = 45, worksShare = 0.5,
}

local function Ok(u) return u and not u.Dead and not u:BeenDestroyed() end
local function Id(u) return tonumber(u:GetEntityId()) or 0 end
local function Ground(x, z) return { x, GetTerrainHeight(x, z), z } end
local function Clock(t) return string.format('%d:%02d', math.floor(t / 600), math.mod(math.floor(t / 10), 60)) end
local function Say(st, tick, text) LOG(string.format('Reforged r20 army %d: %s hold %s', st.index, Clock(tick), text)) end
local Camp                                   -- campaign.lua's Kit and command.lua's, at the first ask (they load this file late)
local Com
local function Kits()
    if not Camp then
        Camp = import('/moho64ui/reforged/campaign.lua').Kit
        Com = import('/moho64ui/reforged/command.lua').Kit
    end
end

local function State(st)
    local H = st.r20hold
    if not H then
        H = { n = { runs = 0, bounds = 0, refused = 0, sortie = 0, give = 0, step = 0, stops = 0, det = 0, home = 0 }, bar = {}, det = {}, aa = {}, next = 0, said = 0,
            led = { n = 0, right = 0, lo = 0, lt = 0, ro = 0, rt = 0 } }
        st.r20hold = H
    end
    return H
end

-- ---- the way ---------------------------------------------------------------------------------------------------------
-- the walk from our start to theirs over cells of 16 (as eco/zones.lua: what a land unit climbs), found once, some cells a
-- thought; a cell by a cliff or the water costs more, so that it keeps to the middle of the passes
local function Cell(W, x, z)
    return math.min(W.nz - 1, math.max(0, math.floor(z / K.cell))) * W.nx + math.min(W.nx - 1, math.max(0, math.floor(x / K.cell))) + 1
end
local function Mid(W, c)
    local i = math.mod(c - 1, W.nx)
    return (i + 0.5) * K.cell, ((c - 1 - i) / W.nx + 0.5) * K.cell
end
local function Height(x, z)
    local h = GetTerrainHeight(x, z)
    return GetSurfaceHeight(x, z) - h <= 0.1 and h or false
end
local function High(W, c)
    local h = W.h[c]
    if h == nil then
        h = Height(Mid(W, c))
        W.h[c] = h
    end
    return h
end
local function Pass(W, a, b)
    local ha, hb = High(W, a), High(W, b)
    if not ha or not hb or math.abs(ha - hb) > K.step then return false end
    if a > b then a, b = b, a end
    local key = a * 2 + ((b - a == 1) and 0 or 1)
    local v = W.pass[key]
    if v == nil then
        local ax, az = Mid(W, a)
        local bx, bz = Mid(W, b)
        local hm = Height((ax + bx) / 2, (az + bz) / 2)
        v = hm and math.abs(ha - hm) <= K.step and math.abs(hb - hm) <= K.step or false
        W.pass[key] = v
    end
    return v
end
local function Steps(W, c)
    local nx = W.nx
    local i = math.mod(c - 1, nx)
    local k = (c - 1 - i) / nx
    local e, w, s, n = i < nx - 1 and Pass(W, c, c + 1), i > 0 and Pass(W, c, c - 1), k < W.nz - 1 and Pass(W, c, c + nx), k > 0 and Pass(W, c, c - nx)
    local out = {}
    if e then table.insert(out, { c + 1, 5 }) end
    if w then table.insert(out, { c - 1, 5 }) end
    if s then table.insert(out, { c + nx, 5 }) end
    if n then table.insert(out, { c - nx, 5 }) end
    if e and s and Pass(W, c + 1, c + nx + 1) then table.insert(out, { c + nx + 1, 7 }) end
    if w and s and Pass(W, c - 1, c + nx - 1) then table.insert(out, { c + nx - 1, 7 }) end
    if e and n and Pass(W, c + 1, c - nx + 1) then table.insert(out, { c - nx + 1, 7 }) end
    if w and n and Pass(W, c - 1, c - nx - 1) then table.insert(out, { c - nx - 1, 7 }) end
    return out, not (e and w and s and n)
end
-- true once the way is known; H.way.no: there is none by land
local function Way(st, H)
    local ex, ez = Camp.Enemy(st)
    if not ex then return false end
    local W = H.way
    if not W or W.ex ~= ex or W.ez ~= ez then
        W = { ex = ex, ez = ez, nx = math.ceil(st.mapW / K.cell), nz = math.ceil(st.mapH / K.cell), h = {}, pass = {}, dist = {}, from = {}, buckets = {}, d = 0, i = 1, most = 0 }
        H.way = W
        -- (a start on the shore: its cell is land)
        for _, p in { { ex, ez }, { st.x, st.z } } do
            local c = Cell(W, p[1], p[2])
            if not High(W, c) then W.h[c] = GetTerrainHeight(p[1], p[2]) end
        end
        local c = Cell(W, ex, ez)
        W.home = Cell(W, st.x, st.z)
        W.dist[c], W.buckets[0] = 0, { c }
    end
    if W.pts then return not W.no end
    local work = 0
    while work < K.wayWork do
        local b = W.buckets[W.d]
        local c = b and b[W.i]
        if not c then
            W.buckets[W.d] = nil
            if W.d >= W.most then
                W.pts, W.no = {}, true
                Say(st, GetGameTick(), 'no way by land to their start')
                return false
            end
            W.d, W.i = W.d + 1, 1
        else
            W.i = W.i + 1
            if W.dist[c] == W.d then
                work = work + 1
                if c == W.home then break end
                local list, edge = Steps(W, c)
                for _, s in list do
                    local d = W.d + s[2] + (edge and 4 or 0)
                    if not W.dist[s[1]] or d < W.dist[s[1]] then
                        W.dist[s[1]], W.from[s[1]] = d, c
                        if not W.buckets[d] then W.buckets[d] = {} end
                        table.insert(W.buckets[d], s[1])
                        if d > W.most then W.most = d end
                    end
                end
            end
        end
    end
    if work >= K.wayWork then return false end
    local raw = { { st.x, st.z } }
    local c = W.from[W.home]
    while c do
        local x, z = Mid(W, c)
        table.insert(raw, { x, z })
        c = W.from[c]
    end
    table.insert(raw, { ex, ez })
    -- (the corners of the cells rounded off, and the length along it)
    local pts, s, n = {}, 0, table.getn(raw)
    for i = 1, n do
        local a, b = raw[math.max(1, i - 1)], raw[math.min(n, i + 1)]
        local x, z = (a[1] + 2 * raw[i][1] + b[1]) / 4, (a[2] + 2 * raw[i][2] + b[2]) / 4
        if i > 1 then s = s + Dist(x, z, pts[i - 1][1], pts[i - 1][2]) end
        pts[i] = { x, z, s }
    end
    W.pts, W.len = pts, s
    W.h, W.pass, W.dist, W.from, W.buckets = nil, nil, nil, nil, nil
    Say(st, GetGameTick(), string.format('the way to their start is %.0f long (%.0f straight)', s, Dist(st.x, st.z, ex, ez)))
    return true
end
-- the place s along the way
local function At(W, s)
    local n = table.getn(W.pts)
    for i = 2, n do
        local a, b = W.pts[i - 1], W.pts[i]
        if b[3] >= s or i == n then
            local f = math.max(0, math.min(1, (s - a[3]) / math.max(0.01, b[3] - a[3])))
            return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f
        end
    end
end
-- how far along the way (x, z) is
local function Along(W, x, z)
    local best, s
    for _, p in W.pts do
        local d = Dist(p[1], p[2], x, z)
        if (not best) or d < best then best, s = d, p[3] end
    end
    return s, best
end
-- the lines of the way: line k (1, 2, ...), or nil past the last
local function Line(W, k)
    if k < 1 then return nil end
    local s = math.min(K.first, K.firstShare * W.len) + (k - 1) * K.bound
    local last = W.len - K.endAt
    if s > last then
        if s - last < 0.7 * K.bound and k > 1 then return last end
        return nil
    end
    return s
end

-- ---- who and what ----------------------------------------------------------------------------------------------------
-- the body's core and those on their way to it: round the median place, which stragglers do not move
local function Core(units)
    local xs, zs = {}, {}
    for _, u in units do
        local x, _, z = u:GetPositionXYZ()
        table.insert(xs, x)
        table.insert(zs, z)
    end
    local n = table.getn(xs)
    if n == 0 then return {}, {} end
    table.sort(xs)
    table.sort(zs)
    local mx, mz = xs[math.floor((n + 1) / 2)], zs[math.floor((n + 1) / 2)]
    local r = math.max(55, 4 * math.sqrt(n))
    local core, join = {}, {}
    for _, u in units do
        local x, _, z = u:GetPositionXYZ()
        table.insert(Dist(x, z, mx, mz) <= r and core or join, u)
    end
    if not core[1] then return units, {} end
    return core, join
end
local function Theirs(list)
    local m = 0
    for _, r in list do m = m + (r.land or r.guns or 0) * (r.hp or 1) end
    return m
end
-- every k-th of a list of records, each kind keeping its share
local function Thin(recs, k)
    if k <= 1 then return recs end
    for i, r in recs do r.n = i end
    table.sort(recs, function(a, b)
        if a.uid ~= b.uid then return a.uid < b.uid end
        return a.n < b.n
    end)
    local out, i = {}, math.floor(k / 2)
    for _, r in recs do
        i = i + 1
        if i >= k then
            table.insert(out, r)
            i = 0
        end
    end
    return out
end
-- a fight by the newer model: ours (units) at theirs (the memory's records) round (x, z).
-- Gives what we lose, what they lose
local function Play(H, units, theirs, x, z)
    if not theirs[1] then return 0, 0 end
    local ours, recs = Shadow.Seen(units), {}
    if not ours[1] then return nil end
    for _, m in theirs do
        local r = Camp.Rec(m)
        r.kite = nil
        table.insert(recs, r)
    end
    pcall(Shadow.MarkKite, ours, recs, x, z)
    local k = math.ceil((table.getn(ours) + table.getn(recs)) / K.thin)
    ours, recs = Thin(ours, k), Thin(recs, k)
    if not ours[1] or not recs[1] then return 0, 0 end
    H.n.runs = H.n.runs + 1
    local ok, lo, lt = pcall(Shadow.Fight, ours, recs, { seconds = K.seconds, dt = K.dt })
    if not ok then
        if not H.warned then H.warned = true WARN('Reforged AI, the fortress: ' .. tostring(lo)) end
        return nil
    end
    if not lo then return nil end
    return lo * k, lt * k
end
-- ours went forward to a place: may they? (everything known round it and on the way, and half of what is thought to be there)
local function Foretold(st, C, H, core, x, z, tick)
    local cx, cz = Camp.Middle(core)
    local theirs = Camp.Around(C.T, x, z, K.nearR, cx, cz, 50, tick)
    local ghost = 0
    local know = C.push and C.push.know
    if know then
        local seen = 0
        for _, id in C.T.order do
            local m = C.T.mem[id]
            if m.land and m.mobile and not m.naval and not m.command then seen = seen + m.land * (m.hp or 1) end
        end
        ghost = K.unseen * math.max(0, know.army - seen)
    end
    H.four = true
    local left, tl, margin, lo, lt = Camp.Foretell(H, core, theirs, x, z, 50, ghost)
    if not left then return false, 0, 0, theirs, ghost end
    return (lt >= K.kill * lo and left >= K.left), lo, lt, theirs, ghost
end
-- their building with a long reach (tier-2 artillery: not in the threat map's guns, which want DEFENSE) that covers (x, z)
local function FarGun(C, x, z)
    for _, id in C.T.order do
        local m = C.T.mem[id]
        local s = m.stats
        if s and not m.mobile and not m.naval and s.dps > 0 and s.range > K.farGun and s.range <= K.farGunMost and Dist(m.x, m.z, x, z) <= s.range + K.gunPad then return m end
    end
    return nil
end

-- ---- orders ----------------------------------------------------------------------------------------------------------
local function Order(units, x, z, move)
    if units[1] then
        IssueClearCommands(units)
        if move then IssueMove(units, Ground(x, z)) else IssueAggressiveMove(units, Ground(x, z)) end
    end
end
-- a unit's own place in the body standing round (x, z): the same as long as it lives; long reach behind
local function Slot(st, F, u, x, z, n)
    local id = Id(u)
    local a = math.mod(id, 997) * 2.4
    local r = (3 + 2.4 * math.sqrt(n)) * math.sqrt(math.mod(id * 0.618, 1))
    local b = Com.W(u).range > 28 and 10 or 0
    return math.max(4, math.min(st.mapW - 4, x + math.cos(a) * r - F.dx * b)), math.max(4, math.min(st.mapH - 4, z + math.sin(a) * r - F.dz * b))
end
-- those who stand idle away from their place go to it (all: also those still under way to somewhere else)
local function Stay(st, H, F, core, x, z, all)
    local n = table.getn(core)
    local loose = 8 + 1.2 * math.sqrt(n)
    for _, u in core do
        if all or u:IsIdleState() then
            local ux, _, uz = u:GetPositionXYZ()
            local tx, tz = Slot(st, F, u, x, z, n)
            if Dist(ux, uz, tx, tz) > loose then
                IssueClearCommands({ u })
                IssueAggressiveMove({ u }, Ground(tx, tz))
            end
        end
    end
end
-- those who come after go to the line, each ordered once a line; who ran on past it (after a launcher that fled: 13 of the 14
-- first losses to launchers in xh1 were 345 to 395 from home, the line at 203) is called back
local function Come(H, F, join, tick)
    local go, back = {}, {}
    local W = H.way
    local dl = Dist(F.lx, F.lz, W.ex, W.ez)
    for _, u in join do
        local x, _, z = u:GetPositionXYZ()
        if Dist(x, z, W.ex, W.ez) < dl - 20 then
            if not u.R20Back or tick - u.R20Back >= 80 then
                u.R20Back = tick
                table.insert(back, u)
            end
        elseif u.R20To ~= F.n or u:IsIdleState() then
            u.R20To = F.n
            table.insert(go, u)
        end
    end
    Order(go, F.lx, F.lz)
    Order(back, F.lx, F.lz, true)
end
-- the body walks to (x, z) together: who runs ahead of the middle waits for it (campaign.lua's rule)
local function Walk(st, H, core, x, z, cx, cz, fresh, contact, tick)
    local shape
    if st.L.r20Shape then shape = import('/moho64ui/reforged/form.lua').Step(st, H, core, x, z, fresh, tick) end
    if shape == 'shape' then return end
    if fresh or shape == 'free' then
        for _, u in core do u.R20Hold = nil end
        return Order(core, x, z)
    end
    local dm = Dist(cx, cz, x, z)
    local ahead = math.max(26, 3.2 * math.sqrt(table.getn(core)))
    local hold, go = {}, {}
    for _, u in core do
        local ux, _, uz = u:GetPositionXYZ()
        local d = Dist(ux, uz, x, z)
        if u.R20Hold then
            if contact or d > dm - 0.55 * ahead or tick - u.R20Hold >= 80 then table.insert(go, u) u.R20Hold = nil end
        elseif not contact and d < dm - ahead and dm > 40 then table.insert(hold, u)
        elseif d > 12 and u:IsIdleState() then table.insert(go, u) end
    end
    if hold[1] then
        IssueClearCommands(hold)
        for _, u in hold do u.R20Hold = tick end
    end
    Order(go, x, z)
end
-- at them: who is outranged by their launchers and artillery runs at those past the screen (command.lua's dive), the rest
-- attack-move
local function Go(st, C, H, core, x, z, arts, tick)
    local moved = not H.gx or Dist(H.gx, H.gz, x, z) > 20
    local dive = arts[1] and (not H.diveTick or tick - H.diveTick >= 30)
    if not moved and not dive then
        local go = {}
        for _, u in core do if u:IsIdleState() then table.insert(go, u) end end
        return Order(go, x, z)
    end
    local go, n = {}, math.min(4, table.getn(arts))
    local i = 0
    for _, u in core do
        local w = Com.W(u)
        if n > 0 and w.ground and w.dps > 0 and w.range + 6 < arts[1].stats.range then
            if dive then
                i = i + 1
                local a = arts[math.mod(i - 1, n) + 1]
                IssueClearCommands({ u })
                if tick - a.tick <= 10 and Ok(a.unit) then IssueAttack({ u }, a.unit) end
                IssueAggressiveMove({ u }, Ground(a.x, a.z))
            end
        elseif moved or u:IsIdleState() then table.insert(go, u) end
    end
    if dive and i > 0 then H.diveTick = tick end
    if moved then H.gx, H.gz = x, z end
    Order(go, x, z)
end

-- ---- the front -------------------------------------------------------------------------------------------------------
local function Place(st, H, k, s, tick, state)
    local W = H.way
    local lx, lz = At(W, s)
    local px, pz = At(W, math.max(10, s - K.back))
    local d = math.max(1, Dist(px, pz, lx, lz))
    H.k, H.s = k, s
    H.go, H.gx, H.shift, H.bad = nil, nil, nil, 0
    H.serial = (H.serial or 0) + 1
    st.front = { n = H.serial, state = state, x = px, z = pz, lx = lx, lz = lz, dx = (lx - px) / d, dz = (lz - pz) / d, since = tick, placed = tick, own = true, cover = false, taken = false,
        odds = 0, mass = 0, theirs = 0, stands = false, homeUnder = false }
    H.fresh = true
    return st.front
end
local function Free(st, H)
    for _, d in H.det do for _, u in d.units do if Ok(u) then u.R20Det = nil end end end
    H.det = {}
    for _, u in H.aa do if Ok(u) then u.R19Aa = nil end end
    H.aa = {}
end
-- the body is command.lua's again
local function Release(st, C, H, tick, why, rest)
    Say(st, tick, string.format('ends (%s) at line %d', why, H.k or 0))
    local ids = {}
    for _, list in { C.body or {}, C.waiting or {} } do
        for _, u in list do
            if Ok(u) then
                if u.R20Body then ids[Id(u)] = true end
                u.R20Body, u.R20Hold, u.R20To = nil, nil, nil
            end
        end
    end
    for _, u in H.aa do
        if Ok(u) then
            IssueClearCommands({ u })
            IssueMove({ u }, Ground(st.rx, st.rz))
        end
    end
    Free(st, H)
    C.inBody, C.tx = ids, nil
    st.front, H.opt, H.led.open = nil, nil, nil
    H.rest = tick + (rest or K.rest)
    H.n.home = H.n.home + 1
    return nil
end

-- the army's split while the fortress owns the body (command.lua Body): the body, and those who wait
function Split(st, C, army)
    local body, waiting = {}, {}
    -- (a detachment is not among the waiting, whom command.lua sends to the rally point)
    for _, u in army do table.insert((u.R20Body or u.R20Det) and body or waiting, u) end
    if not body[1] then return army, {} end
    return body, waiting
end

-- the army the campaign asks about (command.lua, once a thought, before Campaign.Step): while the body is the fortress's, 20 to
-- 30% of the army waits at home for the next wave, and the campaign did not see it: xhBL2 stood at 2,579 with 672 waiting, 'small'
-- (under 2,500 after the home share), from 10:00, and began at 16:15 what the base game began at 9:17 (won at 34 min, not at 19)
function Whole(st, C, body)
    local P = C.push
    local H = st.r20hold
    if not (P and H) then return body end
    P.whole = nil
    if P.on then
        -- (it has begun: those not at the line yet come after as a wave, the front does not wait for them)
        if H.whole then
            H.whole = nil
            local some = false
            for _, u in C.body or {} do if Ok(u) and u.R19Front and u.R20Body and not u.R20Det then some = true break end end
            if some then for _, u in C.body do if Ok(u) and u.R19Front and (u.R20Det or not u.R20Body) then u.R19Join = true end end end
        end
        return body
    end
    H.whole = nil
    if not (st.front and st.front.own and C.waiting and C.waiting[1]) then return body end
    local all = {}
    for _, u in body do table.insert(all, u) end
    for _, u in C.waiting do if Ok(u) then table.insert(all, u) end end
    H.whole, P.whole = true, true
    return all
end
-- (campaign.lua Foretell: records of ours further than 60 from the median place are put round it)
function Gather(recs)
    local xs, zs = {}, {}
    for _, r in recs do
        table.insert(xs, r.x)
        table.insert(zs, r.z)
    end
    table.sort(xs)
    table.sort(zs)
    local m = math.floor((table.getn(xs) + 1) / 2)
    local mx, mz = xs[m], zs[m]
    for i, r in recs do
        if Dist(r.x, r.z, mx, mz) > 60 then
            local a, d = i * 2.4, 6 + math.mod(i, 20)
            r.x, r.z = mx + math.cos(a) * d, mz + math.sin(a) * d
        end
    end
end

-- foretold against real, of the fights of the fortress: the option taken at the first contact, 45 s
local function Ledger(st, C, H, core, near, tick, what, lo, lt)
    local L = H.led
    local O = L.open
    if O then
        for _, m in near do
            if m.unit and not O.has[m.id] then O.has[m.id] = true table.insert(O.theirs, { u = m.unit, m = m.land or m.guns or 0 }) end
        end
        if tick - O.tick < 450 then return end
        local ro, rt = 0, 0
        for _, o in O.ours do if not Ok(o.u) then ro = ro + o.m end end
        for _, o in O.theirs do if not Ok(o.u) then rt = rt + o.m end end
        L.open = nil
        if ro + rt < 100 then return end
        L.n = L.n + 1
        if (rt >= ro) == (K.lean * O.lt >= O.lo) then L.right = L.right + 1 end
        L.lo, L.lt, L.ro, L.rt = L.lo + O.lo, L.lt + O.lt, L.ro + ro, L.rt + rt
        Say(st, tick, string.format('ledger %s: foretold lost %.0f killed %.0f, real %.0f and %.0f; right %d of %d', O.what, O.lo, O.lt, ro, rt, L.right, L.n))
        return
    end
    if not lo or not (C.contactTick and tick - C.contactTick < 20) then return end
    O = { tick = tick, what = what, lo = lo, lt = lt, ours = {}, theirs = {}, has = {} }
    for _, u in core do table.insert(O.ours, { u = u, m = Camp.Cost(u:GetUnitId()) }) end
    for _, m in near do
        if m.unit then O.has[m.id] = true table.insert(O.theirs, { u = m.unit, m = m.land or m.guns or 0 }) end
    end
    L.open = O
end

-- small groups of theirs on our half, behind the line: the nearest of ours, twice their mass, and back after
local function Behind(st, C, H, F, core, mass, tick)
    if H.detTick and tick - H.detTick < 50 then return end
    H.detTick = tick
    local groups = C.groups or {}
    local keep = {}
    for _, d in H.det do
        local units, g = {}, nil
        for _, u in d.units do if Ok(u) then table.insert(units, u) end end
        for _, o in groups do
            if Dist(o.x, o.z, d.x, d.z) < 60 and ((not g) or o.mass > g.mass) then g = o end
        end
        if units[1] and g and tick - d.tick < K.detTicks and Dist(g.x, g.z, F.lx, F.lz) > 60 then
            d.units = units
            if Dist(g.x, g.z, d.x, d.z) > 15 then
                d.x, d.z = g.x, g.z
                Order(units, g.x, g.z)
            else
                local go = {}
                for _, u in units do if u:IsIdleState() then table.insert(go, u) end end
                Order(go, g.x, g.z)
            end
            table.insert(keep, d)
        else
            for _, u in units do u.R20Det, u.R20To = nil, nil end
        end
    end
    H.det = keep
    if table.getn(keep) >= K.det then return end
    local W = H.way
    for _, g in groups do
        local hd = Dist(g.x, g.z, st.x, st.z)
        local on = false
        for _, d in keep do if Dist(d.x, d.z, g.x, g.z) < 60 then on = true end end
        if not on and g.mass >= K.detLeast and g.mass <= K.detMost * mass and hd + 30 < Dist(g.x, g.z, W.ex, W.ez) and Dist(g.x, g.z, F.lx, F.lz) > 80 then
            local pool = {}
            for _, list in { C.waiting or {}, core } do
                for _, u in list do
                    if Ok(u) and not u.R20Det and Com.W(u).ground and Com.W(u).dps > 0 then
                        local x, _, z = u:GetPositionXYZ()
                        table.insert(pool, { u = u, d = Dist(x, z, g.x, g.z), id = Id(u) })
                    end
                end
            end
            table.sort(pool, function(a, b)
                if a.d ~= b.d then return a.d < b.d end
                return a.id < b.id
            end)
            local units, m = {}, 0
            for _, p in pool do
                if m >= K.detOver * g.mass or p.d > 250 then break end
                table.insert(units, p.u)
                m = m + Camp.Worth(p.u)
            end
            if m >= 1.5 * g.mass then
                for _, u in units do u.R20Det = tick end
                table.insert(H.det, { units = units, x = g.x, z = g.z, tick = tick })
                H.n.det = H.n.det + 1
                Order(units, g.x, g.z)
                Say(st, tick, string.format('%d units (%.0f) go at %.0f of theirs behind the line at %.0f,%.0f', table.getn(units), m, g.mass, g.x, g.z))
                return
            end
        end
    end
end

-- 1.5% of the body's health lost in 5 s and nothing of theirs in its reach
local function Shelled(st, C, H, core, near, cx, cz, tick)
    local now = {}
    for _, u in core do table.insert(now, { u = u, hp = u:GetHealth() }) end
    H.snaps = H.snaps or {}
    table.insert(H.snaps, { tick = tick, hp = now })
    while H.snaps[2] and tick - H.snaps[2].tick >= K.fireTicks do table.remove(H.snaps, 1) end
    local old = H.snaps[1]
    if tick - old.tick < K.fireTicks or tick - old.tick > 3 * K.fireTicks then return false end
    local before, lost = 0, 0
    for _, o in old.hp do
        before = before + o.hp
        lost = lost + math.max(0, o.hp - (Ok(o.u) and o.u:GetHealth() or 0))
    end
    if before <= 0 or lost / before < K.fire then return false end
    local reach = 0
    for _, u in core do reach = math.max(reach, Com.W(u).range) end
    for _, m in near do if tick - m.tick <= 20 and Dist(m.x, m.z, cx, cz) <= reach then return false end end
    H.snaps = {}
    return true
end

-- the works at P: the finished defences that shoot or shield (not the artillery: what it hits of a fight is not known), what the
-- unfinished are worth so far, and whether a finished one stands; all tagged by eco/front.lua
local function Works(st, H, F, tick)
    local V = H.works
    if V and V.tick == tick and V.n == F.n then return V end
    V = { tick = tick, n = F.n, guns = {}, open = 0, stands = false }
    H.works = V
    if not st.L.r20Point then return V end
    local list = {}
    for _, u in (st.brain:GetUnitsAroundPoint(categories.STRUCTURE - categories.WALL, Ground(F.x, F.z), K.workR, 'Ally') or {}) do
        if Ok(u) and u.R20Front then table.insert(list, u) end
    end
    table.sort(list, function(a, b) return Id(a) < Id(b) end)
    for _, u in list do
        local f = u:GetFractionComplete()
        if f >= 1 then
            V.stands = true
            if EntityCategoryContains(categories.DEFENSE, u) then table.insert(V.guns, u) end
        else V.open = V.open + f * Camp.Cost(u:GetUnitId()) end
    end
    return V
end

-- what standing here brings: what we lose, what they lose (our finished defences at P fight with us, half of what the unfinished
-- works are worth counts as killed; theirs that can come or reach here), played free, not held: the men at a line attack-move.
-- Measured on 103 stands of 19 games (lab/xhc-fit.py), by the sign of what then really was lost and killed: held it was right in 42
-- (it takes 2 times the shots and 6 times the shells for a unit that does not move), free in 48, free with K.lean in 70, no more than
-- by always saying 'good' (73): it does NOT tell a good stand from a bad one
-- (in the 33 games after: 88 of 136 right, 88 of 136 really good), so a line is given up for it only when it is very
-- bad, or when the body really bleeds (Bleeds)
local function Stand(st, H, F, core, near, cx, cz, tick)
    local come = {}
    for _, m in near do
        if m.mobile or Dist(m.x, m.z, cx, cz) <= m.stats.range + K.coverPad then table.insert(come, m) end
    end
    local V = Works(st, H, F, tick)
    local ours = core
    if V.guns[1] then
        ours = {}
        for _, u in core do table.insert(ours, u) end
        for _, u in V.guns do table.insert(ours, u) end
    end
    local lo, lt = Play(H, ours, come, cx, cz)
    return lo or 0, (lt or 0) + (come[1] and K.worksShare * V.open or 0)
end
-- what the units of X (the body, or a campaign's front) lost: its own dead only (the army's counter holds extractors, engineers,
-- those lost at home and those the AI lets go at the unit cap: at 39:56 of xhH2 3,862 of 24,085 lost were army)
local function Fallen(X, a, b)
    X.fallen = X.fallen or 0
    for _, o in X.units or {} do if not Ok(o.u) then X.fallen = X.fallen + o.m end end
    X.units = {}
    for _, list in { a, b or {} } do for _, u in list do table.insert(X.units, { u = u, m = Camp.Cost(u:GetUnitId()) }) end end
    return X.fallen
end
-- a quarter of its mass lost in the last 30 s, and less killed than that
local function Bleeds(st, X, F, mass, tick)
    local killed = Camp.Stat(st, 'Enemies_MassValue_Destroyed')
    if X.bleedN ~= F.n then X.bleed, X.bleedN = {}, F.n end
    table.insert(X.bleed, { tick = tick, lost = X.fallen, killed = killed })
    while X.bleed[2] and tick - X.bleed[2].tick >= K.badTicks do table.remove(X.bleed, 1) end
    local a = X.bleed[1]
    local lost = X.fallen - a.lost
    F.bleeds = lost >= K.badLost * (mass + lost) and killed - a.killed < lost
end

-- one look at the fight round the body: what it does about them. Gives true when the orders are given here
-- (at: the place it holds; walking: on a bound)
local function Look(st, C, H, F, core, near, cx, cz, mass, walking, tick)
    local theirs = Theirs(near)
    F.theirs = theirs
    local fight, launch, art, boss = {}, nil, nil, nil
    for _, m in near do
        if m.mobile and tick - m.tick <= 100 then
            table.insert(fight, m)
            if m.command then boss = boss or m end
            local s = m.stats
            if s.range >= 30 and (s.acc or 1) < 1 then
                if s.range >= 45 then launch = launch or {} table.insert(launch, m) else art = art or {} table.insert(art, m) end
            end
        end
    end
    -- (their commander near: all in reach at him, the campaign's rule)
    if boss and tick - boss.tick <= 50 and Dist(boss.x, boss.z, cx, cz) <= K.commander then
        local lo, lt = Play(H, core, Camp.Around(C.T, boss.x, boss.z, 45, nil, nil, 0, tick), boss.x, boss.z)
        if lo and mass - lo >= K.commanderLeft * mass and lt >= 1000 then
            if not H.bossTick or tick - H.bossTick >= 90 then
                H.bossTick = tick
                Say(st, tick, string.format('their commander at %.0f,%.0f (%.0f%%): all at him', boss.x, boss.z, 100 * (boss.hp or 1)))
                IssueClearCommands(core)
                if tick - boss.tick <= 10 and Ok(boss.unit) then IssueAttack(core, boss.unit) end
                IssueAggressiveMove(core, Ground(boss.x, boss.z))
            end
            H.go, H.odds, F.odds = {}, 1, 1
            return true
        end
    end
    local shelled = Shelled(st, C, H, core, near, cx, cz, tick)
    if not fight[1] and not shelled then
        F.odds, H.bad = 1, 0
        return false
    end
    -- the target: launchers, artillery, else the nearest; the middle of what stands within 25 of it
    local lx, lz = walking and cx or F.lx, walking and cz or F.lz
    local function pick(list)
        local best, bd
        for _, m in list do
            local d = Dist(m.x, m.z, cx, cz)
            if Dist(m.x, m.z, lx, lz) <= K.sortieOut and ((not bd) or d < bd) then best, bd = m, d end
        end
        return best, bd
    end
    local t, td, what
    if launch then t, td = pick(launch) what = 'launchers' end
    if not t and art then t, td = pick(art) what = 'artillery' end
    if not t then t, td = pick(fight) what = 'them' end
    local contact = C.contactTick and tick - C.contactTick < 20 and td and td < 45
    local total = math.max(1, mass + theirs)
    local go, glo, glt = -1, nil, nil
    local tx, tz
    if t then
        local sx, sz, n = 0, 0, 0
        for _, m in fight do if Dist(m.x, m.z, t.x, t.z) <= 25 then sx, sz, n = sx + m.x, sz + m.z, n + 1 end end
        tx, tz = sx / n, sz / n
        glo, glt = Play(H, core, Camp.Around(C.T, tx, tz, 50, cx, cz, 35, tick), tx, tz)
        if glo then go = (K.lean * glt - glo) / total end
    end
    local stand, slo, slt = 0, 0, 0
    if not walking then
        slo, slt = Stand(st, H, F, core, near, cx, cz, tick)
        stand = (K.lean * slt - slo) / total
    end
    -- (nothing in range to go at: the walk goes on)
    local odds = walking and (glo and go or 0) or math.max(go, stand)
    F.odds = odds
    local text = string.format('%.0f of ours, %.0f of theirs: stand %+.2f, go at %s %+.2f (lose %.0f, kill %.0f)', mass, theirs, stand, what, go, glo or 0, glt or 0)
    local pays = glo and glt >= K.sortie * glo
    if shelled and not pays then pays = glo and glt >= glo end
    if t and glo and (go >= stand or walking) and (pays or (contact and go > K.give)) then
        if not H.go or not H.go.at then
            H.n.sortie = H.n.sortie + 1
            Say(st, tick, text .. ' > go' .. (shelled and ', shelled' or ''))
            H.gx = nil
        end
        H.go = { at = true }
        H.bad = 0
        local arts = {}
        for _, list in { launch or {}, art or {} } do
            for _, m in list do if Dist(m.x, m.z, lx, lz) <= K.sortieOut + 15 and Ok(m.unit) then table.insert(arts, m) end end
            if arts[1] then break end
        end
        table.sort(arts, function(a, b)
            local da, db = Dist(a.x, a.z, cx, cz), Dist(b.x, b.z, cx, cz)
            if da ~= db then return da < db end
            return a.id < b.id
        end)
        Go(st, C, H, core, tx, tz, arts, tick)
        Ledger(st, C, H, core, near, tick, 'go', glo, glt)
        return true
    end
    local worst = F.stands and K.giveWork or K.give
    -- (nor in its first 15 s, unless it really loses: xhH2 gave up at 26:14 what it began at 26:02, and at 29:45 what it began
    -- at 29:43, and line 1 was barred for three minutes each time)
    local new = tick - (F.placed or 0) < K.grace and mass > (1 - K.graceLost) * (F.mass0 or 0)
    F.mass0 = F.mass0 or mass
    if (odds < worst and not new) or (F.bleeds and odds < 0) then
        H.bad = (H.bad or 0) + 1
        if H.bad >= 2 then
            Say(st, tick, text .. (F.bleeds and ' > back, it bleeds' or ' > back'))
            return 'back'
        end
        return walking
    end
    H.bad = 0
    if shelled and not walking then
        -- (out from under it for a while, back and to one side)
        H.n.step = H.n.step + 1
        local side = math.mod(H.n.step, 2) == 0 and 12 or -12
        H.shift = { x = F.lx - F.dx * K.stepOut - F.dz * side, z = F.lz - F.dz * K.stepOut + F.dx * side, till = tick + K.stepTicks }
        Say(st, tick, text .. ' > a step out, shelled')
        Stay(st, H, F, core, H.shift.x, H.shift.z, true)
        return true
    end
    Ledger(st, C, H, core, near, tick, 'stand', slo, slt)
    return false
end

-- may engineers work at P: nothing known has it in its reach, the fight not lost; two bad looks to say no
local function Cover(st, C, H, F, tick)
    local ok = F.state == 'stand' and F.odds > K.give
    if ok then
        for _, id in C.T.order do
            local m = C.T.mem[id]
            local s = m.stats
            if s and s.dps > 0 and (m.land or m.guns) and not m.naval and ((not m.mobile) or tick - m.tick <= 300) and s.range <= K.farGunMost
                and Dist(m.x, m.z, F.x, F.z) <= s.range + K.coverPad then ok = false break end
        end
    end
    if ok then
        H.open = 0
        F.cover = true
        H.calm = H.calm or tick
    else
        H.open = (H.open or 0) + 1
        H.calm = nil
        if H.open >= 2 or F.state ~= 'stand' then F.cover = false end
    end
    F.taken = F.cover and H.calm and tick - H.calm >= K.takenTicks or false
    F.stands = Works(st, H, F, tick).stands
end

local function HomeMass(st, C, tick)
    local hm = 0
    for _, m in Camp.Around(C.T, st.x, st.z, K.homeR, nil, nil, 0, tick) do
        if m.mobile and tick - m.tick <= 300 then hm = hm + (m.land or 0) * (m.hp or 1) end
    end
    return hm
end

-- a point given up: while engineers are still at P the army stands where it is for K.dropTicks more, state 'drop' (eco/front.lua
-- and eco/safety.lua: the crew leaves, but for a work four fifths done). True while it covers them
local function Drop(st, H, F, tick)
    if not st.L.r20Point then return false end
    if F.state == 'drop' and tick >= F.dropTill then return false end
    local some = false
    for _, e in st.engineers do
        if Ok(e) and e ~= st.acu then
            local x, _, z = e:GetPositionXYZ()
            if Dist(x, z, F.x, F.z) <= K.workR then some = true break end
        end
    end
    if some and F.state ~= 'drop' then
        F.state, F.cover, F.taken, F.dropTill = 'drop', false, false, tick + K.dropTicks
        Say(st, tick, string.format('line %d given up, the engineers leave first', H.k or 0))
    end
    return some
end

-- the line behind, or home
local function StepBack(st, C, H, F, core, tick)
    H.n.give = H.n.give + 1
    H.bar[H.k] = tick + K.bar
    local k = H.k - 1
    local cx, cz = Camp.Middle(core)
    while k >= 1 and FarGun(C, At(H.way, Line(H.way, k))) do k = k - 1 end
    if k < 1 then return Release(st, C, H, tick, 'no line behind') end
    F = Place(st, H, k, Line(H.way, k), tick, 'bound')
    H.fresh, H.retreat = false, tick + 150
    Say(st, tick, string.format('back to line %d at %.0f,%.0f from %.0f,%.0f', k, F.lx, F.lz, cx, cz))
    Order(core, F.lx, F.lz, true)
    return F
end

-- have the scouts looked at the line s along the way (r20Scout)?
local function Looked(st, W, s, tick)
    if not st.L.r20Scout then return true end
    local x, z = At(W, s)
    local ok = import('/moho64ui/reforged/scoutwaves.lua').Ready(st, 'bound', tick, x, z)
    return ok
end

-- once a thought (command.lua R12Choose): the option { kind, key, x, z, own = true, ... }, or nil: the army does what it did
local function Think(st, C, H, body, tick)
    local F = st.front
    local W = H.way
    local units = {}
    for _, u in body do if Ok(u) and not u.R20Det then table.insert(units, u) end end
    local core, join = Core(units)
    local mass = core[1] and Camp.Mass(core) or 0
    local all = mass + (join[1] and Camp.Mass(join) or 0)
    local cx, cz = nil, nil
    if core[1] then cx, cz = Camp.Middle(core) end
    local hm = HomeMass(st, C, tick)
    if not (F and F.own) then
        -- (does it begin?)
        st.front = nil
        if tick - H.said >= 600 then
            H.said = tick
            Say(st, tick, string.format('not out: %.0f mass (%.0f together), theirs near home %.0f; %s; refused %d, home %d, runs %d', all, mass, hm, H.why or '-', H.n.refused, H.n.home, H.n.runs))
        end
        if tick < (H.rest or 0) or all < K.minMass then return nil end
        local full = 0
        for _, u in units do full = full + math.max(10, Camp.Cost(u:GetUnitId())) end
        local s = Along(W, cx, cz)
        -- (out already, after a campaign: a hurt body too)
        local out = s > (Line(W, 1) or 0) + 20
        if all < (out and 0.5 or K.hp) * full or hm > K.homeThreat * all then return nil end
        local k = 1
        while Line(W, k + 1) and Line(W, k + 1) <= s + 10 do k = k + 1 end
        if not Line(W, 1) then return nil end
        if H.judged and tick - H.judged < K.judge then return nil end
        H.judged = tick
        local ok, lo, lt, theirs, ghost
        while k >= 1 do
            local x, z = At(W, Line(W, k))
            if not FarGun(C, x, z) and not (H.bar[k] and H.bar[k] > tick) then
                ok, lo, lt, theirs, ghost = Foretold(st, C, H, core, x, z, tick)
                if ok then break end
            end
            k = k - 1
        end
        if not ok then
            H.n.refused = H.n.refused + 1
            H.why = lo and string.format('foretold lost %.0f killed %.0f (%d known, %.0f thought)', lo, lt, table.getn(theirs), ghost) or 'their artillery reaches the line, or it is barred'
            return nil
        end
        -- (and what the first look will say, asked now: xhH2 began at 26:02 and ended at 26:14, began at 29:43 and ended at 29:45)
        local near = Camp.Around(C.T, cx, cz, K.nearR, nil, nil, 0, tick)
        if near[1] then
            local a, b = Play(H, core, near, cx, cz)
            local odds = a and (K.lean * b - a) / math.max(1, mass + Theirs(near)) or 0
            if odds < K.give then
                H.n.refused = H.n.refused + 1
                H.why = string.format('%.0f of theirs near it, foretold %+.2f', Theirs(near), odds)
                return nil
            end
        end
        F = Place(st, H, k, Line(W, k), tick, 'bound')
        H.n.bounds = H.n.bounds + 1
        for _, u in body do u.R20Body = true end
        Say(st, tick, string.format('begins: line %d at %.0f,%.0f (%.0f of %.0f along), %d units, %.0f mass; there %d known, %.0f thought; foretold lost %.0f killed %.0f', k, F.lx, F.lz, H.s, W.len,
            table.getn(units), all, table.getn(theirs), ghost, lo, lt))
    end
    F.mass, F.homeUnder = mass, hm > 500 and hm > 0.05 * mass
    if not core[1] or all < K.keepMass then return Release(st, C, H, tick, 'too few left') end
    if hm > K.homeThreat * all then return Release(st, C, H, tick, string.format('home attacked by %.0f', hm)) end
    -- the next wave
    local wait, wm = C.waiting or {}, 0
    for _, u in wait do if Ok(u) and not u.R20Det then wm = wm + Camp.Worth(u) end end
    if wm - K.homeShare * (all + wm) >= math.max(K.waveLeast, K.waveShare * all) and hm < 0.2 * wm + 300 then
        local keepHome, sent, n = K.homeShare * (all + wm), 0, 0
        for i = table.getn(wait), 1, -1 do
            local u = wait[i]
            if Ok(u) and not u.R20Det then
                local w = Camp.Worth(u)
                if keepHome > 0 then keepHome = keepHome - w else
                    u.R20Body = true
                    sent, n = sent + w, n + 1
                    table.insert(join, u)
                end
            end
        end
        Say(st, tick, string.format('a wave of %d (%.0f) comes to line %d', n, sent, H.k))
    end
    local near = Camp.Around(C.T, cx, cz, K.nearR, nil, nil, 0, tick)
    local contact = C.contactTick and tick - C.contactTick < 20
    local walking = F.state == 'bound'
    local dl = Dist(cx, cz, F.lx, F.lz)
    if walking and dl <= math.max(20, 1.5 * math.sqrt(table.getn(core))) then
        F.state, F.since, walking = 'stand', tick, false
        H.retreat = nil
        Stay(st, H, F, core, F.lx, F.lz, true)
    end
    Fallen(H, core)
    Bleeds(st, H, F, mass, tick)
    local r
    if F.state == 'drop' then r = 'back'
    elseif H.retreat and tick < H.retreat then r = true
    else r = Look(st, C, H, F, core, near, cx, cz, mass, walking, tick) end
    if r == 'back' and Drop(st, H, F, tick) then Stay(st, H, F, core, F.lx, F.lz)
    elseif r == 'back' then
        F = StepBack(st, C, H, F, core, tick)
        if not F then return nil end
    elseif not r then
        if H.go then
            -- (the sortie is over)
            H.go, H.gx = nil, nil
            if walking then Order(core, F.lx, F.lz) else Stay(st, H, F, core, F.lx, F.lz, true) end
        elseif walking then
            Walk(st, H, core, F.lx, F.lz, cx, cz, H.fresh, contact, tick)
            H.fresh = false
            if tick - F.since > K.lateBound then
                -- (it does not get there: the line is where it stands, when that is on the way; else the one before)
                local s, off = Along(W, cx, cz)
                Say(st, tick, string.format('line %d not reached, %.0f away', H.k, dl))
                H.bar[H.k] = tick + K.bar
                if off < 40 and s > 60 and H.k == 1 then F.state, F.since = 'stand', tick
                else
                    F = StepBack(st, C, H, F, core, tick)
                    if not F then return nil end
                end
            end
        else
            local x, z = F.lx, F.lz
            if H.shift then if tick < H.shift.till then x, z = H.shift.x, H.shift.z else H.shift = nil end end
            Stay(st, H, F, core, x, z)
            -- (does it go on?)
            local s2 = Line(W, H.k + 1)
            local works = st.L.r20Point and st.frontWorks
            local stay = (works and not works.ready) and K.workStay or K.stay
            if s2 and not contact and not H.shift and tick - F.since >= stay and (mass >= K.core * all or tick - F.since >= K.coreWait) and mass >= K.minMass and not (H.bar[H.k + 1] and H.bar[H.k + 1] > tick)
                and (not H.judged or tick - H.judged >= K.judge) and Looked(st, W, s2, tick) then
                H.judged = tick
                local nx, nz = At(W, s2)
                local gun = FarGun(C, nx, nz)
                local ok, lo, lt, theirs, ghost
                if not gun then ok, lo, lt, theirs, ghost = Foretold(st, C, H, core, nx, nz, tick) end
                if ok then
                    H.n.bounds = H.n.bounds + 1
                    F = Place(st, H, H.k + 1, s2, tick, 'bound')
                    Say(st, tick, string.format('bound to line %d at %.0f,%.0f (%.0f of %.0f along): %.0f mass; there %d known, %.0f thought; foretold lost %.0f killed %.0f', H.k, F.lx, F.lz, s2, W.len, mass,
                        table.getn(theirs), ghost, lo, lt))
                else
                    H.n.refused = H.n.refused + 1
                    H.why = gun and 'their artillery reaches it' or string.format('foretold lost %.0f killed %.0f (%d known, %.0f thought)', lo or 0, lt or 0, table.getn(theirs or {}), ghost or 0)
                end
            end
        end
    end
    Ledger(st, C, H, core, near, tick)
    Come(H, F, join, tick)
    Behind(st, C, H, F, core, mass, tick)
    Cover(st, C, H, F, tick)
    Camp.AntiAir(st, H, F.state == 'stand' and F.lx or cx, F.state == 'stand' and F.lz or cz, F.lx + 20 * F.dx, F.lz + 20 * F.dz, tick)
    if tick - H.said >= 600 then
        H.said = tick
        local n = H.n
        Say(st, tick, string.format('%s line %d (%.0f of %.0f along) at %.0f,%.0f, %.0f from it: core %d (%.0f), coming %d, waiting %.0f; theirs near %.0f, odds %+.2f, cover %s; %s; in all bounds %d, refused %d, go %d, step out %d, given up %d, home %d, behind %d, runs %d; a decision %.1f ms, most %.0f',
            F.state, H.k, H.s, W.len, F.lx, F.lz, Dist(cx, cz, F.lx, F.lz), table.getn(core), mass, table.getn(join), wm, F.theirs, F.odds, tostring(F.cover), H.why or '-',
            n.bounds, n.refused, n.sortie, n.step, n.give, n.home, n.det, n.runs, 1000 * (H.cost or 0) / math.max(1, H.costN or 1), 1000 * (H.costMax or 0)))
    end
    H.opt = { kind = 'strike', key = 'r20hold', x = F.lx, z = F.lz, own = true, score = 0, win = true, exchange = 99, lo = 0, lt = 0, raid = core }
    return H.opt
end

-- (round 64, r64Early) out sooner and with less. Against M28AI (12 games, 2026-12-31) the army of 600 to 2,000 mass stood 50 to 70 from
-- home from 8:00 to 14:00, in most looks with nothing of theirs near, for want of K.minMass; its armies stood 210 to 300 from its home on
-- the ground the extractors need. The forecast before each step out is the same. K64: what K holds instead, for the army that has the flag
K64 = { from = 3000, minMass = 600, keepMass = 350, waveLeast = 300, kill = 0.9, left = 0.4 }
local Base64 = { from = K.from, minMass = K.minMass, keepMass = K.keepMass, waveLeast = K.waveLeast, kill = K.kill, left = K.left }
local function Limits(st)
    local on = st.L.r64Early
    for k, v in Base64 do K[k] = on and (st.L['r64_' .. k] or K64[k]) or v end
end

function Step(st, C, body, bx, bz, D, gx, gz, tick)
    Kits()
    Limits(st)
    local H = State(st)
    if not Way(st, H) or tick < K.from then return nil end
    local F = st.front
    if F and F.own and H.opt and tick < H.next then return H.opt end
    if not (F and F.own) and tick < H.next then return nil end
    H.next = tick + K.every
    -- (the cost, for the log only)
    local clock = GetSystemTimeSecondsOnlyForProfileUse
    local t0 = clock()
    local o = Think(st, C, H, body, tick)
    local dt = clock() - t0
    H.cost, H.costN, H.costMax = (H.cost or 0) + dt, (H.costN or 0) + 1, math.max(H.costMax or 0, dt)
    return o
end

local function Marching(st, C, P, core, join, cx, cz, ex, ez, tick)
    Kits()
    local H = State(st)
    if not Way(st, H) then return false end
    local killed = Camp.Stat(st, 'Enemies_MassValue_Destroyed')
    local mass = Camp.Mass(core)
    local F = st.front
    local M = H.camp
    if F and F.state == 'drop' and tick >= (F.dropTill or 0) then F.state = 'march' end
    if not M or M.since ~= P.since then
        -- (a new campaign: the units are its own)
        Free(st, H)
        for _, list in { C.body or {}, C.waiting or {} } do for _, u in list do if Ok(u) then u.R20Body, u.R20Hold, u.R20To = nil, nil, nil end end end
        M = { since = P.since, x = cx, z = cz, snaps = {}, tick = tick, rest = tick + K.stopRest, lost = 0, mass = mass, fallen = 0, peak = 0, units = {} }
        H.camp = M
        H.opt, H.go, H.gx, H.led.open = nil, nil, nil, nil
        st.front = nil
        F = nil
    end
    local lost = Fallen(M, core, join)
    -- (bled out is measured against the most there was at once, the waves on their way counted: xh2_1 ended three campaigns against
    -- all that was ever sent, at 45,900 of ours together against 28,900 of theirs, and xhA1 one at 28:39 with 59,678)
    local alive = mass + (join[1] and Camp.Mass(join) or 0)
    M.peak = math.max(M.peak, alive)
    -- (0: not bled; the core alone can fall in a second to 702 with 6,000 beside it, xhcSL2 17:11)
    P.sent = alive < Camp.K.bled * M.peak and M.peak * mass / math.max(1, alive) or 0
    if F and F.stop then
        -- (it stands)
        if tick < H.next then return true end
        H.next = tick + K.every
        F.mass = mass
        local near = Camp.Around(C.T, cx, cz, K.nearR, nil, nil, 0, tick)
        Bleeds(st, M, F, mass, tick)
        local r = Look(st, C, H, F, core, near, cx, cz, mass, false, tick)
        Ledger(st, C, H, core, near, tick)
        Cover(st, C, H, F, tick)
        if F.stands then P.regroups = 0 end
        Camp.AntiAir(st, P, cx, cz, F.lx + 20 * F.dx, F.lz + 20 * F.dz, tick)
        local on
        if r == 'back' then on = 'it is lost here'
        elseif not r then
            if H.go then H.go, H.gx = nil, nil Stay(st, H, F, core, F.lx, F.lz, true) else Stay(st, H, F, core, H.shift and H.shift.x or F.lx, H.shift and H.shift.z or F.lz) end
            if H.shift and tick >= H.shift.till then H.shift = nil end
            if tick - F.since >= 2 * K.stay and math.mod(math.floor((tick - F.since) / K.every), 3) == 0 then
                local o = P.obj or { x = ex, z = ez }
                local left, _, margin = Camp.Foretell(P, core, Camp.Around(C.T, o.x, o.z, 90, cx, cz, 60, tick), o.x, o.z, 50)
                if left and margin >= K.stopMargin and (not join[1] or mass >= 1.2 * M.mass) then on = string.format('foretold %+.2f', margin) end
            end
        end
        if not on and tick - F.since >= K.stopMost then on = 'time' end
        if not on then return true end
        Say(st, tick, string.format('the campaign goes on after %.0f s (%s): %.0f mass, %.0f when it stopped', (tick - F.since) / 10, on, mass, M.mass))
        F.state, F.cover, F.taken, F.stop = 'march', false, false, nil
        if r == 'back' then F.state, F.dropTill = 'drop', tick + K.dropTicks end
        M.x, M.z, M.tick, M.rest, M.lost, M.mass, M.snaps = cx, cz, tick, tick + K.stopRest, lost, mass, {}
        H.go, H.gx, H.shift = nil, nil, nil
        P.obj, P.playTick = nil, nil
        return false
    end
    -- does it stop? 70 from the last place, and one of three: the next step foretold badly, a bad trade, a fifth of it lost
    table.insert(M.snaps, { tick = tick, lost = lost, killed = killed })
    while M.snaps[2] and tick - M.snaps[2].tick >= K.stopWindow do table.remove(M.snaps, 1) end
    if tick < M.rest or Dist(cx, cz, M.x, M.z) < K.stopAfter or Dist(cx, cz, ex, ez) < K.stopEnd then return false end
    local a = M.snaps[1]
    local dl, dk = lost - a.lost, killed - a.killed
    local why
    local f = P.fore
    if f and f.margin and f.margin < K.stopMargin then why = string.format('the next step foretold %+.2f', f.margin)
    elseif dl > 0.05 * mass and dk < K.stopTrade * dl then why = string.format('killed %.0f for %.0f in %.0f s', dk, dl, (tick - a.tick) / 10)
    elseif lost - M.lost > K.stopLost * M.mass then why = string.format('%.0f lost since it last stood', lost - M.lost) end
    if not why then return false end
    if FarGun(C, cx, cz) then return false end
    -- (the line where it is, the works on the way behind it)
    local W = H.way
    local s, off = Along(W, cx, cz)
    local px, pz = At(W, math.max(10, s - K.back))
    if off > 40 then
        local d = math.max(1, Dist(cx, cz, ex, ez))
        px, pz = cx - (ex - cx) / d * K.back, cz - (ez - cz) / d * K.back
    end
    local d = math.max(1, Dist(cx, cz, px, pz))
    H.serial = (H.serial or 0) + 1
    H.k, H.s = 0, s
    H.n.stops = H.n.stops + 1
    st.front = { n = H.serial, state = 'stand', stop = true, x = px, z = pz, lx = cx, lz = cz, dx = (cx - px) / d, dz = (cz - pz) / d, since = tick, placed = tick, mass0 = mass, own = false, cover = false, taken = false,
        odds = 0, mass = mass, theirs = 0, stands = false, homeUnder = P.homeUnder or false }
    H.go, H.gx, H.shift, H.bad = nil, nil, nil, 0
    M.mass = mass
    H.last = { x = cx, z = cz, tick = tick }
    Say(st, tick, string.format('the campaign stops at %.0f,%.0f (%.0f of %.0f along): %s; %.0f mass, %d on their way', cx, cz, s, W.len, why, mass, table.getn(join)))
    Stay(st, H, st.front, core, cx, cz, true)
    return true
end

-- while a campaign runs (campaign.lua Run, before the march): true when it stands at a point and has its orders
function Campaign(st, C, P, core, join, cx, cz, ex, ez, tick)
    local clock = GetSystemTimeSecondsOnlyForProfileUse
    local t0 = clock()
    local r = Marching(st, C, P, core, join, cx, cz, ex, ez, tick)
    local H = st.r20hold
    local dt = clock() - t0
    H.campCost, H.campN, H.campMax = (H.campCost or 0) + dt, (H.campN or 0) + 1, math.max(H.campMax or 0, dt)
    if tick - (H.campSaid or -9999) >= 600 then
        H.campSaid = tick
        Say(st, tick, string.format('a campaign\'s thought %.1f ms, most %.0f', 1000 * H.campCost / H.campN, 1000 * H.campMax))
    end
    return r
end

-- where a campaign steps back to: the newest place it stood, 40 to 160 away, else 60 back along the way (one that mustered
-- at a line far out has no trail behind it, and went 300 back, home: xh2_1 28:30); x, z, or nil
function Back(st, cx, cz)
    local H = State(st)
    local L = H.last
    if L then
        local d = Dist(L.x, L.z, cx, cz)
        if d >= 40 and d <= 160 then return L.x, L.z end
    end
    if H.way and H.way.pts and not H.way.no then
        local s, off = Along(H.way, cx, cz)
        if off < 60 and s > 120 then return At(H.way, s - 60) end
    end
    return nil
end

-- the campaign's forecast by the newer fight model (r20Fore): as Shadow.GateRecs
function Fore(ours, recs, opts)
    for _, r in recs do r.kite = nil end
    pcall(Shadow.MarkKite, ours, recs, recs[1] and recs[1].x or 0, recs[1] and recs[1].z or 0)
    return Shadow.Fight(ours, recs, opts)
end

-- (for the pits: lab/pits/xh5.lua)
Kit = { State = State, Look = Look, Stay = Stay, Ledger = Ledger, Kits = Kits, K = K }
