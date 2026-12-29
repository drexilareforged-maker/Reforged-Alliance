-- (ours, 2026-12-29; TODO 252) test callbacks of formation252.lua: the player's group (five tier 1 tanks, a scout, an anti-air, two
-- mobile artillery) at the start of a flat stretch; every second each unit's way along it and its speed; ships and aircraft for the shapes.
local S = { units = {} }
local GROUP = { { 'uel0201', 5, 'tank' }, { 'uel0101', 1, 'scout' }, { 'uel0104', 1, 'aa' }, { 'uel0103', 2, 'arty' } }
-- the first straight stretch along x or z, 130 long and 28 wide, on land and level within 1.5
local function Flat()
    local mx, mz = GetMapSize()
    local best, bx, bz, bdx, bdz = 99
    for x = 40, mx - 180, 8 do for z = 40, mz - 180, 8 do for d = 0, 1 do
        local lo, hi, dry = 1e9, -1e9, true
        for a = -12, 142, 7 do for b = -14, 14, 7 do
            local px, pz = x + (d == 0 and a or b), z + (d == 0 and b or a)
            local h = GetTerrainHeight(px, pz)
            lo = math.min(lo, h) hi = math.max(hi, h)
            if GetSurfaceHeight(px, pz) > h + 0.01 then dry = false end
            if not dry or hi - lo > best then break end
        end if not dry or hi - lo > best then break end end
        if dry and hi - lo < best then best, bx, bz, bdx, bdz = hi - lo, x, z, 1 - d, d end
    end end end
    return bx, bz, bdx, bdz, best
end
local function Water()
    local mx, mz = GetMapSize()
    for x = 60, mx - 60, 20 do for z = 60, mz - 60, 20 do
        local ok = true
        for a = -40, 40, 20 do for b = -40, 40, 20 do if GetSurfaceHeight(x + a, z + b) < GetTerrainHeight(x + a, z + b) + 8 then ok = false end end end
        if ok then return x, z end
    end end
end
local function Clear() for _, u in S.units do if not u:IsDead() then u:Destroy() end end S.units = {} end
Callbacks.Form252 = function(data)
    if data.what == 'group' then
        Clear()
        if not S.x then S.x, S.z, S.dx, S.dz, S.level = Flat() end
        local ids, n = {}, 0
        for _, k in GROUP do for i = 1, k[2] do
            -- (three by three, the slow and the quick mixed: as they come from a factory)
            local a, b = 3 * math.mod(n, 3) - 3, 3 * math.floor(n / 3) - 3
            local x, z = S.x + a * S.dx + b * S.dz, S.z + a * S.dz + b * S.dx
            local u = CreateUnitHPR(k[1], data.army, x, GetTerrainHeight(x, z), z, 0, S.dx == 1 and math.pi / 2 or 0, 0)
            u.T = k[3] .. i u.Top = u:GetBlueprint().Physics.MaxSpeed
            table.insert(S.units, u) table.insert(ids, u:GetEntityId()) n = n + 1
        end end
        Sync.Form252 = { ids = ids, level = S.level, dx = S.dx, dz = S.dz, from = { S.x, GetTerrainHeight(S.x, S.z), S.z },
            to = { S.x + 120 * S.dx, GetTerrainHeight(S.x + 120 * S.dx, S.z + 120 * S.dz), S.z + 120 * S.dz } }
        local t = '' for _, u in S.units do t = t .. ' ' .. u.T .. '=' .. u.Top end LOG('TEST note: top speeds' .. t)
    elseif data.what == 'ships' or data.what == 'planes' then
        Clear()
        local x, z = Water()
        local ids = {}
        for i, bp in data.what == 'ships' and { 'ues0103', 'ues0103', 'ues0103', 'ues0201', 'ues0201', 'ues0203', 'ues0203' } or { 'uea0102', 'uea0102', 'uea0102', 'uea0102', 'uea0103', 'uea0103', 'uea0103', 'uea0101' } do
            local u = CreateUnitHPR(bp, data.army, x - 30 + 8 * i, GetSurfaceHeight(x, z), z, 0, 0, 0)
            table.insert(S.units, u) table.insert(ids, u:GetEntityId())
        end
        Sync.Form252 = { ids = ids, to = { x, GetSurfaceHeight(x, z), z + 20 } }
    elseif data.what == 'formaggressive' then
        IssueClearCommands(S.units)
        IssueFormAggressiveMove(S.units, data.to, 'AttackFormation', S.dx == 1 and 90 or 0)
    elseif data.what == 'log' then
        local name = data.name
        ForkThread(function()
            local last, first, stop, spreadMax, sum, count = {}, nil, nil, 0, 0, 0
            for _, u in S.units do local p = u:GetPosition() last[u.T] = { p[1], p[3] } end
            for sec = 1, 120 do
                WaitTicks(10)
                local line, lo, hi, there = '', 1e9, -1e9, 0
                for _, u in S.units do
                    local p = u:GetPosition()
                    local way = (p[1] - S.x) * S.dx + (p[3] - S.z) * S.dz
                    local v = VDist2(p[1], p[3], last[u.T][1], last[u.T][2])
                    last[u.T] = { p[1], p[3] }
                    lo = math.min(lo, way) hi = math.max(hi, way)
                    line = line .. string.format(' %s %.0f/%.1f', u.T, way, v)
                    if way > 108 and not u.At then u.At = sec first = first or sec stop = sec end
                    if u.At then there = there + 1 end
                end
                if there == 0 then spreadMax = math.max(spreadMax, hi - lo) sum = sum + hi - lo count = count + 1 end
                LOG(string.format('TEST t %s %d spread %.1f:%s', name, sec, hi - lo, line))
                if there == table.getn(S.units) then break end
            end
            WaitTicks(80)
            local t = '' for _, u in S.units do t = t .. ' ' .. u.T .. '=' .. tostring(u.At) end
            LOG(string.format('TEST sum %s: spread on the way mean %.1f most %.1f; first there %s s, last %s s:%s', name, sum / math.max(count, 1), spreadMax, tostring(first), tostring(stop), t))
            local out = {}
            for _, u in S.units do local p = u:GetPosition() table.insert(out, { x = p[1], z = p[3] }) end
            Sync.Form252End = out
        end)
    end
end
