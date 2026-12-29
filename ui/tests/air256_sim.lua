-- (ours, 2026-12-29; TODO 256 e) test callback Air256 (see air256.lua): six groups of five planes of one kind, each with another order;
-- the first plane has 15 % fuel, the last half its health (in 'full' three are low and there is one platform for all).
local function Run(data)
    local kind, rot = ScenarioInfo.Options.Air256 or 'pad', tonumber(ScenarioInfo.Options.Rot or 0)
    local secs = tonumber(ScenarioInfo.Options.Secs or 200)
    local ref = not data.van
    local fails = 0
    local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
    local h = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
    local mx, mz = GetMapSize()
    local ax, az = mx / 2 - h[1], mz / 2 - h[3]
    local l = math.sqrt(ax * ax + az * az) ax, az = ax / l, az / l
    local function At(a, s) local x, z = h[1] + ax * a - az * s, h[3] + az * a + ax * s return { x, GetSurfaceHeight(x, z), z } end
    local fac = { 'ue', 'ua', 'ur', 'xs' }
    local planes = { 'a0102', 'a0103', 'a0203', 'a0303', 'a0304' }
    local orders = { 'patrol', 'attackmove', 'formpatrol', 'formattack', 'guard', 'move' }
    -- where they can land
    local pads = {}
    local function Pad(bp, a, s) local p = At(a, s) local u = CreateUnitHPR(bp, 1, p[1], p[2], p[3], 0, 0, 0) table.insert(pads, u) return u end
    if kind == 'pad' or kind == 'kill' or kind == 'all' or kind == 'mixed' then for i, bp in { 'ueb5202', 'uab5202', 'urb5202', 'xsb5202' } do Pad(bp, 45, -50 + i * 20) end
    elseif kind == 'full' then Pad('ueb5202', 45, 0)
    elseif kind == 'far' then Pad('ueb5202', 470, 0)
    elseif kind == 'carrier' then
        local best
        for r = 20, 260, 10 do for s = -200, 200, 10 do if not best then
            local ok = true
            for x = -12, 12, 6 do for z = -12, 12, 6 do local p = At(r + x, s + z) if p[2] < GetTerrainHeight(p[1], p[3]) + 6 then ok = false end end end
            if ok then best = { r, s } end
        end end end
        if best then Pad('ues0401', best[1], best[2]) LOG('TEST note: carrier at ' .. best[1] .. ' ' .. best[2]) else LOG('TEST note: no water') end
    end
    local far = 0
    local groups = {}
    for g, order in orders do
        local bp = fac[math.mod(g + rot, 4) + 1] .. planes[math.mod(g + rot * 2, 5) + 1]
        local G = { order = order, bp = bp, u = {}, A = At(110 + far + g * 10, -70), B = At(110 + far + g * 10, 70), low = {}, laps = 0 }
        for i = 1, 5 do
            local p = At(100 + far + g * 10, -60 + i * 5)
            local u = CreateUnitHPR(bp, 1, p[1], p[2] + 12, p[3], 0, 0, 0)
            u.T = { i = i } table.insert(G.u, u)
        end
        -- (mixed: three tanks in the same orders, shown in the log only)
        if kind == 'mixed' and g < 5 then G.all = {} for _, u in G.u do table.insert(G.all, u) end for i = 1, 3 do local p = At(100 + g * 10, -60 + i * 4) G['tank' .. i] = CreateUnitHPR('uel0201', 1, p[1], p[2], p[3], 0, 0, 0) table.insert(G.all, G['tank' .. i]) end end
        table.insert(groups, G)
    end
    WaitTicks(5)
    local deg = math.atan2(-az, ax) * 180 / math.pi
    for _, G in groups do
        for i, u in G.u do
            if i == 1 or (kind == 'full' and i == 2) or (kind == 'all' and i < 5) then u:SetFuelRatio(0.15) u.T.low = 'fuel'
            elseif i == 5 then u:SetHealth(nil, u:GetMaxHealth() * 0.5) u.T.low = 'health' end
        end
        local o, n = G.order, 0
        if o == 'guard' then
            local p = At(110 + far, 0) G.ward = CreateUnitHPR('uel0201', 1, p[1], p[2], p[3], 0, 0, 0) IssueGuard(G.all or G.u, G.ward)
        elseif o == 'patrol' then IssuePatrol(G.all or G.u, G.B) IssuePatrol(G.all or G.u, G.A)
        elseif o == 'formpatrol' then IssueFormPatrol(G.all or G.u, G.B, 'AttackFormation', deg) IssueFormPatrol(G.all or G.u, G.A, 'AttackFormation', deg + 180)
        else for n = 1, 20 do local to = math.mod(n, 2) == 1 and G.B or G.A
            if o == 'attackmove' then IssueAggressiveMove(G.all or G.u, to) elseif o == 'move' then IssueMove(G.all or G.u, to)
            else IssueFormAggressiveMove(G.all or G.u, to, 'AttackFormation', deg + (math.mod(n, 2) == 1 and 0 or 180)) end
        end end
    end
    local start = GetGameTick()
    local killed
    for t = 1, secs * 2 do
        WaitTicks(5)
        local s = (GetGameTick() - start) / 10
        for _, G in groups do
            for i, u in G.u do
                local T = u.T
                if not u:IsDead() then
                    local r = u:IsUnitState('Refueling')
                    if r and not T.r then T.n = (T.n or 0) + 1 T.went = T.went or s end
                    if T.r and not r then T.back = s T.f, T.h = u:GetFuelRatio(), u:GetHealth() / u:GetMaxHealth() end
                    T.r = r
                    if u:IsUnitState('Attached') then T.dock = T.dock or s if killed == nil and kind == 'kill' then killed = false end end
                    -- the ends of the way it has come by, in turn
                    local p = u:GetPosition()
                    local dA, dB = VDist2(p[1], p[3], G.A[1], G.A[3]), VDist2(p[1], p[3], G.B[1], G.B[3])
                    if dA < 45 and T.at ~= 'A' then T.at = 'A' T.laps = (T.laps or 0) + 1 if T.back then T.after = (T.after or 0) + 1 end end
                    if dB < 45 and T.at ~= 'B' then T.at = 'B' T.laps = (T.laps or 0) + 1 if T.back then T.after = (T.after or 0) + 1 end end
                end
            end
        end
        -- (Watch = an order: that group's places every 4 s, along and across the way, with the orders left)
        if ScenarioInfo.Options.Watch and math.mod(t, 8) == 0 then for _, G in groups do if G.order == ScenarioInfo.Options.Watch then
            local line = 'TEST note: watch ' .. s
            for i, u in G.u do if not u:IsDead() then local p = u:GetPosition() local dx, dz = p[1] - h[1], p[3] - h[3]
                line = line .. string.format(' | %d,%d q%d%s', dx * -az + dz * ax, dx * ax + dz * az, table.getn(u:GetCommandQueue() or {}), u.T.r and 'R' or '') end end
            LOG(line)
        end end end
        -- (kill: every platform goes while the planes are on their way to it)
        if kind == 'kill' and s > 3 and table.getn(pads) > 0 then
            local on = false for _, G in groups do for _, u in G.u do if u.T.r then on = true end end end
            if on then WaitTicks(12) for _, p in pads do p:Destroy() end pads = {} LOG('TEST note: platforms destroyed at ' .. s) end
        end
        if t == secs * 2 - 120 then for _, G in groups do for _, u in G.u do u.T.late = u.T.laps or 0 end end end
        if t == 60 then for _, G in groups do for _, u in G.u do u.T.early = u.T.laps or 0 end end end
    end
    for _, G in groups do
        local function F(v) return v and string.format('%.1f', v) or '-' end
        local mid = G.u[3]
        for i, u in G.u do
            local T = u.T
            if u:IsDead() then LOG('TEST note: ' .. G.order .. ' ' .. G.bp .. ' ' .. i .. ' DEAD')
            else
                local p, q = u:GetPosition(), mid:IsDead() and u:GetPosition() or mid:GetPosition()
                LOG('TEST note: ' .. G.order .. ' ' .. G.bp .. ' #' .. i .. (T.low and ' low ' .. T.low or '') .. ' went ' .. F(T.went) .. ' x' .. (T.n or 0) .. ' docked ' .. F(T.dock)
                    .. ' back ' .. F(T.back) .. ' with fuel ' .. F(T.f) .. ' health ' .. F(T.h) .. ' | ends passed ' .. (T.laps or 0) .. ' after ' .. (T.after or 0)
                    .. ' queue ' .. table.getn(u:GetCommandQueue() or {}) .. ' pat ' .. tostring(u:IsUnitState('Patrolling')) .. ' from #3 ' .. F(VDist2(p[1], p[3], q[1], q[3])))
            end
        end
        if G.tank1 then for i = 1, 3 do local p = G['tank' .. i]:GetPosition() local dx, dz = p[1] - h[1], p[3] - h[3] LOG(string.format('TEST note: %s tank %d at %d,%d queue %d', G.order, i, dx * -az + dz * ax, dx * ax + dz * az, table.getn(G['tank' .. i]:GetCommandQueue() or {}))) end end
        local asks = G.order ~= 'move' and (ref or (G.order ~= 'formpatrol' and G.order ~= 'formattack'))
        local a, b = G.u[1].T, G.u[5].T
        if kind == 'pad' or kind == 'carrier' or kind == 'mixed' then
            if asks then
                Check(G.order .. ' the low planes dock, come back full and go on', a.f and a.f > 0.95 and b.h and b.h > 0.99 and (G.order == 'guard' or ((a.after or 0) > 1 and (b.after or 0) > 1)), F(a.f) .. ' ' .. F(b.h) .. ' ends after ' .. (a.after or 0) .. ' ' .. (b.after or 0))
                Check(G.order .. ' no flying to and fro (a second try when the first platform was just taken)', a.n and a.n < 3 and b.n and b.n < 3, (a.n or 0) .. ' ' .. (b.n or 0))
            else Check(G.order .. ' nobody leaves', not a.n and not b.n, (a.n or 0) .. ' ' .. (b.n or 0)) end
        elseif kind == 'none' or kind == 'far' then Check(G.order .. ' nobody leaves', not a.n and not b.n, (a.n or 0) .. ' ' .. (b.n or 0)) end
        if G.order ~= 'guard' then for i, u in G.u do if not (u.T.r or u.T.back and u.T.back > secs - 60) then Check(G.order .. ' #' .. i .. ' does not stand in the last minute', (u.T.laps or 0) > (u.T.late or 0), (u.T.late or 0) .. ' to ' .. (u.T.laps or 0)) end end end
        for i = 2, 4 do if not G.u[i].T.low then local T = G.u[i].T Check(G.order .. ' #' .. i .. ' goes on', G.order == 'guard' or ((T.laps or 0) - (T.early or 0) >= 3), (T.laps or 0) .. ' ends, ' .. (T.early or 0) .. ' in the first 30 s') end end
    end
    LOG('TEST done: ' .. fails .. ' failed')
    Sync.Air256Done = true
end
-- (lone: one low plane in formation with tanks that never get to the leg's end: it is served, then flies to and fro by itself)
local function Lone(data)
    local fails, secs = 0, tonumber(ScenarioInfo.Options.Secs or 100)
    local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
    local h = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
    local mx, mz = GetMapSize()
    local ax, az = mx / 2 - h[1], mz / 2 - h[3]
    local l = math.sqrt(ax * ax + az * az) ax, az = ax / l, az / l
    local function At(a, s) local x, z = h[1] + ax * a - az * s, h[3] + az * a + ax * s return { x, GetSurfaceHeight(x, z), z } end
    local function Mk(bp, a, s, up) local p = At(a, s) return CreateUnitHPR(bp, 1, p[1], p[2] + (up or 0), p[3], 0, 0, 0) end
    for i = 1, 4 do Mk('ueb5202', 45, -50 + i * 20) end
    local deg, groups = math.atan2(-az, ax) * 180 / math.pi, {}
    for g, o in { 'formpatrol', 'formattack' } do
        local G = { o = o, A = At(110 + g * 15, -70), B = At(110 + g * 15, 70), u = Mk('uea0203', 105 + g * 15, -60, 12), laps = 0, after = 0, late = 0 }
        G.all = { G.u }
        for i = 1, 3 do local t = Mk('uel0201', 110 + g * 15, -50 + i * 3) t:SetImmobile(true) table.insert(G.all, t) end
        table.insert(groups, G)
    end
    WaitTicks(5)
    for _, G in groups do
        G.u:SetFuelRatio(0.15) G.u:SetHealth(nil, G.u:GetMaxHealth() * 0.5)
        if G.o == 'formpatrol' then IssueFormPatrol(G.all, G.B, 'AttackFormation', deg) IssueFormPatrol(G.all, G.A, 'AttackFormation', deg + 180)
        else for n = 1, 40 do local b = math.mod(n, 2) == 1 IssueFormAggressiveMove(G.all, b and G.B or G.A, 'AttackFormation', deg + (b and 0 or 180)) end end
    end
    for t = 1, secs * 2 do
        WaitTicks(5)
        for _, G in groups do if not G.u:IsDead() then
            local r, p = G.u:IsUnitState('Refueling'), G.u:GetPosition()
            if G.r and not r then G.f, G.back = G.u:GetFuelRatio(), t / 2 end
            G.r = r
            for k, e in { A = G.A, B = G.B } do if VDist2(p[1], p[3], e[1], e[3]) < 45 and G.at ~= k then G.at = k if G.back then G.after = G.after + 1 end end end
            if t == secs * 2 - 60 then G.late = G.after end
        end end
    end
    for _, G in groups do
        if data.van then Check(G.o .. ' the lone plane does not leave', not G.back, tostring(G.back))
        else
            Check(G.o .. ' the lone plane is served', G.f and G.f > 0.95, tostring(G.f) .. ' at ' .. tostring(G.back))
            Check(G.o .. ' the lone plane goes on without the tanks', G.after > G.late and G.after > 2, G.after .. ' ends after, ' .. (G.after - G.late) .. ' in the last 30 s')
        end
    end
    LOG('TEST done: ' .. fails .. ' failed')
    Sync.Air256Done = true
end
Callbacks.Air256 = function(data) ForkThread(ScenarioInfo.Options.Air256 == 'lone' and Lone or Run, data) end
