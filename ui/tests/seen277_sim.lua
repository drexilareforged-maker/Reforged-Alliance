-- (ours, 2026-12-29; TODO 277) test callback Seen277: beats from "inside the radius" (true distance) to the army's blip, and back.
-- The original's rule: one army a beat looks (beat % all armies), and a moving circle is laid anew every 6 beats: never later than
-- armies + 6 beats. A later one is a fault of ours.
local fails = 0
local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
local function Make(bp, army, x, z) return CreateUnitHPR(bp, army, x, GetSurfaceHeight(x, z), z, 0, 0, 0) end
local function Flag(u, f) local b = not u:BeenDestroyed() and u:GetBlip(1) return b and b[f](b, 1) and true or false end
local function Sum(l)
    local n, s, lo, hi = 0, 0, 9999, -1
    for _, v in l do n = n + 1 s = s + v if v < lo then lo = v end if v > hi then hi = v end end
    return n .. ' measured, least ' .. lo .. ' most ' .. hi .. ' mean ' .. string.format('%.1f', s / math.max(1, n)) .. ' beats', hi, n
end
-- watches targets against a source for n beats: when each comes into the radius and is seen, leaves it and is lost
local function Watch(src, list, radius, n, flag)
    local first, seen, out, lost = {}, {}, {}, {}
    for i = 1, n do
        local p, now = src:GetPosition(), GetGameTick()
        for k, u in list do
            local q = u:GetPosition()
            local inside = VDist2(p[1], p[3], q[1], q[3]) <= radius
            local f = Flag(u, flag)
            if inside and not first[k] then first[k] = now end
            if f and first[k] and not seen[k] then seen[k] = now - first[k] end
            if not inside and seen[k] and not out[k] then out[k] = now end
            if out[k] and not f and not lost[k] then lost[k] = now - out[k] end
        end
        WaitTicks(1)
    end
    return seen, lost
end
Callbacks.Seen277 = function()
    ForkThread(function()
        local N = table.getn(ArmyBrains)
        local x, z = GetArmyBrain(1):GetArmyStartPos()
        local mx, mz = GetMapSize()
        local dx, dz = x < mx / 2 and 1 or -1, z < mz / 2 and 1 or -1
        LOG('TEST note: armies ' .. N)
        -- 1. nothing moves: a building of the enemy appears inside the commander's sight, in every phase of the round
        local d, first = {}, nil
        local com = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]
        local c = com:GetPosition()
        Sync.Seen277 = { at = { c[1] + dx * 12, c[2], c[3] + dz * 4 } } WaitTicks(40)
        for i = 1, 2 * N + 1 do
            local u = Make('ueb1101', 2, c[1] + dx * 12, c[3] + dz * 4)
            local t = GetGameTick()
            while not Flag(u, 'IsSeenNow') and GetGameTick() - t < 60 do WaitTicks(1) end
            table.insert(d, GetGameTick() - t)
            if i == 1 then LOG('TEST note: the first building made in beat ' .. t .. ' has its blip in beat ' .. GetGameTick()) WaitTicks(30) end
            u:Destroy() WaitTicks(N + 1 + math.mod(i * (i + 1) / 2, N))
        end
        local s, hi = Sum(d) Check('nothing moves, a new building in sight', hi <= N + 1, s)
        -- 2. a scout plane past buildings and engineers of the enemy
        local list, mob = {}, {}
        for i = 1, 14 do
            table.insert(list, Make('ueb1101', 2, x + dx * (70 + i * 17), z + dz * 24))
            local e = Make('uel0105', 2, x + dx * (70 + i * 17), z + dz * 10) table.insert(mob, e)
        end
        local p = GetArmyBrain(2):MakePlatoon('', '') GetArmyBrain(2):AssignUnitsToPlatoon(p, mob, 'Support', 'none')
        local sc = CreateUnitHPR('uea0101', 1, x, GetSurfaceHeight(x, z) + 20, z, 0, dx * 1.57, 0)
        IssueMove({ sc }, { x + dx * 460, 0, z })
        local both = {} for _, u in list do table.insert(both, u) end for _, u in mob do table.insert(both, u) end
        local seen, lost = Watch(sc, both, sc:GetBlueprint().Intel.VisionRadius, 330, 'IsSeenNow')
        local s, hi, n = Sum(seen) Check('scout plane, seen after entering the circle', n > 10 and hi <= N + 7, s)
        s, hi, n = Sum(lost) Check('scout plane, no longer seen after leaving it', n > 10 and hi <= N + 7, s)
        for _, u in both do if not u:BeenDestroyed() then u:Destroy() end end sc:Destroy()
        -- 3. a tank walking toward buildings
        list = {} for i = 1, 8 do table.insert(list, Make('ueb1101', 2, x + dx * (62 + i * 6), z + dz * 8)) end
        local tk = Make('uel0201', 1, x + dx * 30, z) tk:SetFireState(1)
        IssueMove({ tk }, { x + dx * 130, 0, z })
        s, hi, n = Sum((Watch(tk, list, 20, 300, 'IsSeenNow'))) Check('walking tank, seen after entering the circle', n > 2 and hi <= N + 7 + 12, s)  -- (its circle is short by up to 2 cells of 2, 12 beats of its walk)
        for _, u in list do u:Destroy() end tk:Destroy()
        -- 4. a radar just made: engineers beyond its sight, inside its radar
        d = {}
        for i = 1, 6 do
            local rx, rz = x + dx * 60, z
            local e = Make('uel0105', 2, rx + dx * 60, rz) WaitTicks(N + i)
            local r = Make('ueb3101', 1, rx, rz) local t = GetGameTick()
            while not Flag(e, 'IsOnRadar') and GetGameTick() - t < 80 do WaitTicks(1) end
            table.insert(d, GetGameTick() - t) r:Destroy() e:Destroy() WaitTicks(5)
        end
        s, hi = Sum(d) Check('a radar just made', hi <= N + 7, s)
        LOG('TEST done: ' .. fails .. ' failed') Sync.Seen277Done = true
    end)
end
