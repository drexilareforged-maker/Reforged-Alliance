-- (ours, 2026-12-31; TODO 315) test callback Edge315 (see edge315.lua). In the original nothing outside the playable area is seen by anybody.
-- Reforged: an aircraft out there is seen as at the nearest edge, guns fire at it and an order on it is taken. Vanilla: as the original.
local function Run(data)
    local fails, van = 0, data.van
    local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
    local mx, mz = GetMapSize()
    local r = { 0, 0, mx, mz }
    if tonumber(ScenarioInfo.Options.Rect or 0) == 1 then
        r = { math.floor(mx * 0.1), math.floor(mz * 0.12), math.floor(mx * 0.95), math.floor(mz * 0.9) }
        SetPlayableRect(r[1], r[2], r[3], r[4])
    end
    -- dry, flat ground near one of the four edges, away from both starts: in from the edge by `a`, along it by `s`
    local edges = { { r[1], r[2], 1, 0, 0, 1, r[3] - r[1] }, { r[1], r[4], 1, 0, 0, -1, r[3] - r[1] }, { r[1], r[2], 0, 1, 1, 0, r[4] - r[2] }, { r[3], r[2], 0, 1, -1, 0, r[4] - r[2] } }
    local E, mid
    local only = tonumber(ScenarioInfo.Options.Edge or 0)   -- (1 top, 2 bottom, 3 left, 4 right; 0: the first that has a place)
    for n, e in edges do if only == 0 or only == n then
        for s = 200, e[7] - 200, 10 do
            if not E then
                local ok = true
                for ds = -24, 24, 8 do for a = 8, 32, 8 do
                    local x, z = e[1] + e[3] * (s + ds) + e[5] * a, e[2] + e[4] * (s + ds) + e[6] * a
                    if GetSurfaceHeight(x, z) > GetTerrainHeight(x, z) + 0.01 then ok = false end
                end end
                for i = 1, 2 do
                    local h = GetArmyBrain(i):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
                    if VDist2(h[1], h[3], e[1] + e[3] * s, e[2] + e[4] * s) < 160 then ok = false end
                end
                if ok then E, mid = e, s end
            end
        end
    end end
    if not E then Check('a place at the edge', false, 'none') Sync.Edge315Done = true return end
    local function At(a, s) local x, z = E[1] + E[3] * (mid + s) + E[5] * a, E[2] + E[4] * (mid + s) + E[6] * a return { x, GetSurfaceHeight(x, z), z } end
    local function Mk(bp, army, a, s, up) local p = At(a, s) return CreateUnitHPR(bp, army, p[1], p[2] + (up or 0), p[3], 0, 0, 0) end
    LOG(string.format('TEST note: area %d,%d to %d,%d; the guns at %.0f,%.0f', r[1], r[2], r[3], r[4], At(14, 0)[1], At(14, 0)[3]))
    local foe = GetArmyBrain(2)
    local radar = Mk('ueb3104', 2, 26, 0)
    local guns = { Mk('ueb2204', 2, 12, -16), Mk('ueb2204', 2, 12, 0), Mk('ueb2204', 2, 12, 16) }
    local far = Mk('uel0201', 1, 60, 0)   -- (ours by the edge: nothing changes for the ground)
    local planes = {}
    for i, bp in { 'uea0102', 'uea0102', 'uea0103', 'uea0103', 'uea0203', 'uea0203', 'uea0101', 'uea0101' } do
        local u = Mk(bp, 1, -14, -150 - i * 6, 15)   -- (outside: they come in to the edge itself only at the end of the way)
        u:SetFireState(1)
        u.T = { bp = bp, out = 0, seen = 0, off = 0, hit = 0, h = u:GetHealth() }
        table.insert(planes, u)
    end
    WaitTicks(5)
    for n = 1, 6 do for _, u in planes do IssueMove({ u }, At(0, math.mod(n, 2) == 1 and 170 or -170)) end end
    local taken, asked
    for t = 1, 900 do
        WaitTicks(1)
        foe:GiveResource('ENERGY', 500) foe:GiveResource('MASS', 50)
        for _, u in planes do if not u:IsDead() then
            local p, T = u:GetPosition(), u.T
            local off = math.max(r[1] - p[1], r[2] - p[3], p[1] - r[3], p[3] - r[4])
            local s = (p[1] - At(0, 0)[1]) * E[3] + (p[3] - At(0, 0)[3]) * E[4]
            if math.abs(s) < 60 and off > 0 then
                T.out, T.off = T.out + 1, math.max(T.off, off)
                local b = u:GetBlip(2)
                if b and not b:BeenDestroyed() and (b:IsSeenNow(2) or b:IsOnRadar(2) or b:IsOnOmni(2)) and not b:IsKnownFake(2) then
                    T.seen = T.seen + 1
                    -- (an order on one that is out there)
                    if not asked and off > 0.5 then
                        asked = Mk('uea0102', 2, 30, 0, 15)
                        IssueAttack({ asked }, u)
                        taken = table.getn(asked:GetCommandQueue() or {})
                    end
                end
            end
            T.last = off
            if u:GetHealth() < T.h then if off > 0 then T.hit = T.hit + T.h - u:GetHealth() end T.h = u:GetHealth() end
        elseif not u.T.dead then u.T.dead = true if (u.T.last or 0) > 0 then u.T.hit = u.T.hit + u.T.h end end end
    end
    local out, seen, dead, hurt, hit = 0, 0, 0, 0, 0
    for i, u in planes do
        local T = u.T
        out, seen, hit = out + T.out, seen + T.seen, hit + T.hit
        if u:IsDead() then dead = dead + 1 elseif u:GetHealth() < u:GetMaxHealth() then hurt = hurt + 1 end
        LOG(string.format('TEST note: %s #%d ticks outside by the guns %d, seen %d, at most %.1f outside, damage taken outside %.0f%s', T.bp, i, T.out, T.seen, T.off, T.hit, u:IsDead() and ', shot down' or ''))
    end
    Check('planes flew outside the area by the guns', out > 20, out .. ' ticks')
    if van then Check('Vanilla: nobody sees them there, nothing hits them (the original)', seen == 0 and hit == 0, seen .. ' of ' .. out .. ', damage ' .. hit)
    else
        Check('they are seen there', seen >= out * 0.9, seen .. ' of ' .. out)
        Check('the guns hit them out there', hit > 500, 'damage ' .. math.floor(hit) .. ', ' .. dead .. ' down')
        Check('an attack order on one outside is taken', taken and taken > 0, taken)
    end
    LOG('TEST note: down ' .. dead .. ', hurt ' .. hurt)
    LOG('TEST done: ' .. fails .. ' failed')
    Sync.Edge315Done = true
end
Callbacks.Edge315 = function(data) ForkThread(Run, data) end
