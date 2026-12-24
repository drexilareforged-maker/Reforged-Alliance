-- TEST ONLY (builder fix-transport, 2026-12-23; TODO 62 and 56): where a transport lets its cargo go. Six kinds of cargo,
-- each in its own transport, are sent (IssueTransportUnload) to points of several kinds: flat land, a slope, a cliff, the
-- shore, shallow water, deep water near land, deep water far from land, water deeper than a walker can stand in. For each: how
-- many were let go, how far from the chosen point, on which layer, how many are still aboard when the order is over.
-- Runs after fixes_kit_sim.lua (FixTests).
local KINDS = {
    { name = 'land',      tr = 'uea0104', bp = 'uel0201', n = 8 },
    { name = 'engineer1', tr = 'uea0107', bp = 'uel0105', n = 6 },
    { name = 'engineer',  tr = 'uaa0104', bp = 'ual0105', n = 6 },
    { name = 'hover',     tr = 'xsa0104', bp = 'xsl0203', n = 4 },
    { name = 'amphib',    tr = 'ura0104', bp = 'url0203', n = 4 },
    { name = 'commander', tr = 'uea0104', bp = 'uel0001', n = 1 },
    { name = 'mixed',     tr = 'uaa0104', bp = 'ual0105', n = 3, bp2 = 'uel0201', n2 = 3 },
}
local function Depth(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) end
local function Step(x, z)
    local h = GetTerrainHeight(x, z)
    return math.max(math.abs(GetTerrainHeight(x + 1, z) - h), math.abs(GetTerrainHeight(x, z + 1) - h))
end
-- smallest and largest depth, largest step in a square of half side r
local function Area(x, z, r)
    local lo, hi, st, stl = 1e9, -1e9, 0, 1e9
    for dx = -r, r, 1 do for dz = -r, r, 1 do
        local d, s = Depth(x + dx, z + dz), Step(x + dx, z + dz)
        if d < lo then lo = d end if d > hi then hi = d end
        if s > st then st = s end if s < stl then stl = s end
    end end
    return lo, hi, st, stl
end
local function LandWithin(x, z, r, size)
    for dx = -r, r, 6 do for dz = -r, r, 6 do
        local a, b = x + dx, z + dz
        if a > 8 and b > 8 and a < size - 8 and b < size - 8 and dx * dx + dz * dz <= r * r and Depth(a, b) <= 0 then return true end
    end end
    return false
end
local function Find(T, size)
    local P = {}
    local want = { 'flat', 'slope', 'cliff', 'shore', 'shallow', 'deep', 'far', 'abyss' }
    local o = T.origin
    for r = 40, 600, 8 do
        for k = 0, 47 do
            local a = k * math.pi / 24
            local x, z = math.floor(o[1] + r * math.cos(a)) + 0.5, math.floor(o[3] + r * math.sin(a)) + 0.5
            if x > 30 and z > 30 and x < size - 30 and z < size - 30 then
                local lo, hi, st, stl = Area(x, z, 4)
                if not P.flat and hi <= 0 and st < 0.1 then P.flat = { x, z } end
                if not P.slope and hi <= 0 and st < 0.7 and stl > 0.32 then P.slope = { x, z } end
                if not P.cliff and hi <= 0 and st > 0.8 then
                    local _, _, _, m = Area(x, z, 1)
                    if m > 0.8 then P.cliff = { x, z } end
                end
                if not P.shore and lo <= 0 and hi > 0.5 and hi < 4 and Depth(x, z) <= 0 and st < 0.7 then P.shore = { x, z } end
                if not P.shallow and lo > 0.3 and hi < 3 and st < 0.7 then P.shallow = { x, z } end
                if not P.deep and lo > 5 and hi < 22 and st < 0.7 and LandWithin(x, z, 90, size) then P.deep = { x, z } end
                if not P.far and lo > 3 and hi < 24 and st < 0.7 and not LandWithin(x, z, 190, size) then P.far = { x, z } end
                if not P.abyss and lo > 26 then P.abyss = { x, z } end
            end
        end
    end
    local L = {}
    for _, n in want do
        local p = P[n]
        if p then
            table.insert(L, { name = n, x = p[1], z = p[2] })
            T.note(string.format('XP point %s at %.1f,%.1f depth %.1f', n, p[1], p[2], Depth(p[1], p[2])))
        else T.note('XP no point of kind ' .. n) end
    end
    return L
end
local function One(T, K, P, slot, out)
    local bx, bz = -45 + math.mod(slot, 4) * 26, -30 + math.floor(slot / 4) * 30
    local t = T.spawn(K.tr, bx, bz)
    t:SetCanTakeDamage(false) t:SetCanBeKilled(false)
    local riders = {}
    for i = 1, K.n + (K.n2 or 0) do
        local u = T.spawn(i <= K.n and K.bp or K.bp2, bx - 5 + math.mod(i, 4) * 3, bz + 6 + math.floor(i / 4) * 3)
        u:SetCanTakeDamage(false)  -- (but a unit that comes down where it cannot stand is killed by the game: counted)
        table.insert(riders, u)
    end
    WaitSeconds(2)
    IssueTransportLoad(riders, t)
    local last, since = -1, 0
    for i = 1, 90 do
        WaitSeconds(1)
        local c = table.getn(t:GetCargo() or {})
        if c ~= last then last, since = c, 0 else since = since + 1 end
        if c >= table.getn(riders) or (c > 0 and since >= 15) then break end
    end
    local loaded = {}
    for _, u in riders do if u:IsUnitState('Attached') then table.insert(loaded, u) end end
    IssueClearCommands({ t })
    IssueTransportUnload({ t }, { P.x, GetSurfaceHeight(P.x, P.z), P.z })
    local at, first = {}, nil
    for i = 1, 1800 do
        WaitTicks(1)
        for k, u in loaded do
            if not at[k] and not T.gone(u) and not u:IsUnitState('Attached') then
                local p = u:GetPosition()
                at[k] = VDist2(p[1], p[3], P.x, P.z)
                first = first or i
            end
        end
        if table.getn(t:GetCommandQueue() or {}) == 0 then break end
    end
    WaitSeconds(8)
    local n, dmax, dsum, lay, lost = 0, 0, 0, {}, 0
    for k, u in loaded do
        if T.gone(u) then lost = lost + 1 end
        if at[k] and not T.gone(u) then
            n = n + 1
            local p = u:GetPosition()
            at[k] = VDist2(p[1], p[3], P.x, P.z)  -- (where it stands now)
            if at[k] > dmax then dmax = at[k] end
            dsum = dsum + at[k]
            local l = u:GetCurrentLayer()
            lay[l] = (lay[l] or 0) + 1
        end
    end
    local ls = ''
    for l, c in lay do ls = ls .. ' ' .. l .. '=' .. c end
    local left = table.getn(t:GetCargo() or {})
    out[P.name .. ' ' .. K.name] = string.format('XP %-8s %-9s loaded %d down alive %d lost %d aboard %d dist mean %.1f max %.1f layers%s; first after %s ticks',
        P.name, K.name, table.getn(loaded), n, lost, left, n > 0 and dsum / n or -1, dmax, ls, tostring(first))
    LOG(out[P.name .. ' ' .. K.name])
    T.clear(riders) T.clear({ t })
end
FixTests['transport 1 places'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    local size = ScenarioInfo.size[1]
    local L = Find(T, size)
    local N = table.getn(L)
    for round = 0, N - 1 do
        local out, busy = {}, 0
        for k, K in KINDS do
            if k <= N or true then
                busy = busy + 1
                local kk, P = k, L[math.mod(round + k, N) + 1]
                ForkThread(function()
                    One(T, KINDS[kk], P, kk - 1, out)
                    busy = busy - 1
                end)
            end
        end
        local w = 0
        while busy > 0 and w < 330 do WaitSeconds(1) w = w + 1 end
        WaitSeconds(1)
    end
end
