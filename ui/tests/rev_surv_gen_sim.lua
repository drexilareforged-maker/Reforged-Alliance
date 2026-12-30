-- (review) RevClock minutes ahead; RevBase armies that get a base "1,2"; RevStart 'built' (commander away, a factory on the start place) | 'walls';
-- RevKinds "drop,beetle" each tried RevTimes times (else the schedule); RevKill "army:second"; RevUnitCap; RevLimit seconds
Callbacks.RevGen = function()
    local o = ScenarioInfo.Options
    local Sv = import('/moho64ui/reforged/survival_sim.lua')
    local function Alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    ForkThread(function()
        while GetGameTick() < 150 do WaitTicks(1) end
        local S = Sv.State
        if not S then LOG('TEST note: no Survival state') LOG('TEST done') return end
        LOG(string.format('TEST note: difficulty %s, surprises %s, armies %d, players %d, airOnly %s, gates %d + %d water', S.difficulty, tostring(S.surprise and S.surprise.level), table.getn(S.armies), table.getn(S.players), tostring(S.airOnly), table.getn(S.gates), table.getn(S.waterGates)))
        if o.RevClock then Sv.Tuning.ClockAdd = tonumber(o.RevClock) * 60 end
        if o.RevTuneCap then Sv.Tuning.Cap = tonumber(o.RevTuneCap) end
        local base = {}
        for a in string.gfind(o.RevBase or '1', '%d+') do
            local b = ArmyBrains[tonumber(a)]
            local c = b:GetListOfUnits(categories.COMMAND, false)[1]
            c:SetCanTakeDamage(false)
            local p = c:GetPosition()
            p = { p[1], p[2], p[3] }
            local list = { 'ueb0101', 'ueb0101', 'ueb1101', 'ueb1101', 'ueb1103', 'ueb1103', 'ueb1105', 'ueb1105', 'ueb2101', 'ueb2101', 'ueb2104', 'ueb2104', 'uel0105', 'uel0105', 'ueb1202', 'ueb1104', 'ueb2301', 'ueb1201', 'uel0201', 'uel0201' }
            if o.RevStart == 'built' then
                Warp(c, { p[1] + 14, GetTerrainHeight(p[1] + 14, p[3] + 14), p[3] + 14 })
                table.insert(base, CreateUnitHPR('ueb0101', b.Name, p[1], GetTerrainHeight(p[1], p[3]), p[3], 0, 0, 0))
            elseif o.RevStart == 'ring' then
                Warp(c, { p[1] + 14, GetTerrainHeight(p[1] + 14, p[3] + 14), p[3] + 14 })
                for i = -4, 4 do for _, q in { { i, -4 }, { i, 4 }, { -4, i }, { 4, i } } do
                    pcall(CreateUnitHPR, 'ueb5101', b.Name, p[1] + q[1], GetTerrainHeight(p[1] + q[1], p[3] + q[2]), p[3] + q[2], 0, 0, 0)
                end end
            elseif o.RevStart == 'walls' then
                for i = -32, 32 do for _, q in { { i, -32 }, { i, 32 }, { -32, i }, { 32, i } } do
                    pcall(CreateUnitHPR, 'ueb5101', b.Name, p[1] + q[1], GetTerrainHeight(p[1] + q[1], p[3] + q[2]), p[3] + q[2], 0, 0, 0)
                end end
            end
            for i, id in list do
                local r, an = 11 + 3.6 * math.sqrt(i), i * 2.39996
                local x, z = S.clamp(p[1] + r * math.cos(an), p[3] + r * math.sin(an))
                local ok, u = pcall(CreateUnitHPR, id, b.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                if ok and u then table.insert(base, u) end
            end
        end
        for a, t in string.gfind(o.RevKill or '', '(%d+):(%d+)') do
            local arm, at = tonumber(a), tonumber(t) * 10
            ForkThread(function()
                while GetGameTick() < at do WaitTicks(1) end
                local c = ArmyBrains[arm]:GetListOfUnits(categories.COMMAND, false)[1]
                c:SetCanTakeDamage(true) c:Kill()
                WaitTicks(50)
                LOG('TEST note: army ' .. arm .. ' defeated: ' .. tostring(ArmyBrains[arm]:IsDefeated()) .. ' at tick ' .. GetGameTick())
            end)
        end
        if o.RevReap then ForkThread(function()
            while not IsGameOver() do WaitTicks(10)
                for _, u in S.units do if Alive(u) and u.ReforgedWave and GetGameTick() - u.SvBorn >= 50 then u:Kill() end end
            end
        end) end
        while GetGameTick() < 200 do WaitTicks(1) end
        if o.RevKinds then
            local X = import('/moho64ui/reforged/survival_surprises.lua')
            S.surprise.next = 1e9
            for kind in string.gfind(o.RevKinds, '%a+') do
                local n, tries = 0, tonumber(o.RevTimes or '6')
                for i = 1, tries do
                    S.surprise.commanderAt = nil
                    S.surprise.launchers = {}
                    if X.Do(S, kind) then n = n + 1 end
                    WaitTicks(5)
                end
                LOG(string.format('TEST note: %s made %d times of %d', kind, n, tries))
            end
        end
        if o.RevLead then   -- the first beetle falls on the way: does the stealth field go on with the others?
            local bombs, veil = {}, nil
            for _, a in S.armies do for _, u in a:GetListOfUnits(categories.MOBILE * categories.LAND, false) do
                if u:GetUnitId() == 'xrl0302' then table.insert(bombs, u) elseif u:GetUnitId() == 'url0306' then veil = u end
            end end
            table.sort(bombs, function(x, y) return tonumber(x:GetEntityId()) < tonumber(y:GetEntityId()) end)
            ForkThread(function()
                while GetGameTick() < 2400 do
                    if GetGameTick() >= tonumber(o.RevLead) and Alive(bombs[1]) then bombs[1]:Destroy() LOG('TEST note: the first beetle of ' .. table.getn(bombs) .. ' is gone at tick ' .. GetGameTick()) end
                    local w = {}
                    for i, b in bombs do if Alive(b) and Alive(veil) then local p, q = b:GetPosition(), veil:GetPosition() table.insert(w, string.format('%d: %d', i, VDist2(p[1], p[3], q[1], q[3]))) end end
                    LOG('TEST note: tick ' .. GetGameTick() .. ' stealth field idle ' .. tostring(Alive(veil) and veil:IsIdleState()) .. ', distance to beetle ' .. table.concat(w, ', '))
                    WaitTicks(100)
                end
            end)
        end
        local limit = tonumber(o.RevLimit or '300') * 10
        while GetGameTick() < limit and not IsGameOver() do
            WaitTicks(10)
            if math.mod(GetGameTick(), 600) < 10 then
                local t, n = {}, 0
                for _, a in S.armies do for _, u in a:GetListOfUnits(categories.ALLUNITS, false) or {} do
                    if u.SvSurprise and Alive(u) then
                        n = n + 1
                        local p = u:GetPosition()
                        table.insert(t, string.format('%s(%d,%d)%s', u:GetUnitId(), p[1], p[3], u:IsUnitState('Attached') and 'a' or u:IsIdleState() and 'i' or ''))
                    end
                end end
                LOG(string.format('TEST note: tick %d wave %d alive %d, on the panel %d, destroyed %d of %d made, surprises made %d, %d surprise units: %s', GetGameTick(), S.wave, S.alive, S.alive - (S.hidden or 0), S.killed, S.spawned, S.surprise and S.surprise.made or -1, n, table.concat(t, ' ')))
            end
        end
        local lost = 0
        for _, u in base do if not Alive(u) then lost = lost + 1 end end
        LOG(string.format('TEST done at tick %d, over %s, base lost %d of %d, nudges %s, edge %s', GetGameTick(), tostring(IsGameOver()), lost, table.getn(base), tostring(S.surprise and S.surprise.nudges), tostring(S.surprise and S.surprise.edgeMade)))
    end)
end
