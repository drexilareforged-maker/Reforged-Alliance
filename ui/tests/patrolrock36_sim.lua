-- (ours, 2026-12-29; PR-36) test callback Rock36: do patrolling engineers take the map's OWN rocks? One rock of every kind that lies
-- on the map (reclaim with mass and no energy, not a wreck), an engineer of its own 14 cells beside it on a patrol past it and back; 90 s.
-- First with both stores nearly empty, then (other rocks of the same kinds) with the mass store full, which is the original's rule for "no".
Callbacks.Rock36 = function(data)
    ForkThread(function()
        local a, A = data.a, GetArmyBrain(data.a)
        local want = { MASS = 0.1, ENERGY = 0.1 }
        ForkThread(function() while true do
            for k, w in want do
                local have, r = A:GetEconomyStored(k), A:GetEconomyStoredRatio(k)
                local most = r > 0 and have / r or 0
                if most == 0 then A:GiveResource(k, 10)
                elseif have > most * w then A:TakeResource(k, have - most * w)
                else A:GiveResource(k, most * w - have) end
            end
            WaitTicks(1)
        end end)
        local sx, sz = GetMapSize()
        local kinds, order, trees, noshape = {}, {}, 0, 0
        for _, p in GetReclaimablesInRect({ x0 = 10, y0 = 10, x1 = sx - 10, y1 = sz - 10 }) or {} do
            if IsProp(p) and (p.MaxMassReclaim or 0) > 0 and (p.MaxEnergyReclaim or 0) == 0 and not p.IsWreckage then
                local q = p:GetPosition()
                if GetTerrainHeight(q[1], q[3]) >= GetSurfaceHeight(q[1], q[3]) then
                    local id = p:GetBlueprint().BlueprintId
                    if not kinds[id] then kinds[id] = {} table.insert(order, id) end
                    table.insert(kinds[id], p)
                end
            elseif IsProp(p) then trees = trees + 1 end
        end
        table.sort(order)
        LOG('TEST note: rock kinds ' .. table.getn(order) .. ', other props ' .. trees)
        local function round(name, nth, full)
            want.MASS = full and 1 or 0.1
            WaitTicks(20)
            local jobs, Mine = {}, {}
            for _, id in order do   -- (the rocks of this round and the next stay)
                for i = nth, 4 do if kinds[id][i] and not kinds[id][i]:BeenDestroyed() then Mine[kinds[id][i]:GetEntityId()] = true end end
            end
            for _, id in order do
                local list = kinds[id]
                local p = list[math.min(nth, table.getn(list))]
                if p and not p:BeenDestroyed() then
                    local q = p:GetPosition()
                    local spot
                    for i = 0, 7 do   -- a side of the rock on even ground
                        local x, z = q[1] + 14 * math.cos(i * math.pi / 4), q[3] + 14 * math.sin(i * math.pi / 4)
                        local x2, z2 = 2 * q[1] - x, 2 * q[3] - z
                        local h = GetTerrainHeight(q[1], q[3])
                        if x > 8 and z > 8 and x < sx - 8 and z < sz - 8 and math.abs(GetTerrainHeight(x, z) - h) < 2 and math.abs(GetTerrainHeight(x2, z2) - h) < 2
                            and GetTerrainHeight(x, z) >= GetSurfaceHeight(x, z) then spot = { x, z, x2, z2 } break end
                    end
                    if spot then
                        -- (nothing else to take near by: an engineer busy with trees reaches no rock in the time)
                        for _, o in GetReclaimablesInRect({ x0 = q[1] - 50, y0 = q[3] - 50, x1 = q[1] + 50, y1 = q[3] + 50 }) or {} do
                            if IsProp(o) and o ~= p and not Mine[o:GetEntityId()] then o:Destroy() end
                        end
                        local e = CreateUnitHPR('uel0105', a, spot[1], GetTerrainHeight(spot[1], spot[2]), spot[2], 0, 0, 0)
                        table.insert(jobs, { id = id, p = p, e = e, mass = p.MaxMassReclaim, spot = spot, n = table.getn(list) })
                    end
                end
            end
            WaitTicks(5)
            for _, j in jobs do
                local s = j.spot
                IssuePatrol({ j.e }, { s[3], GetTerrainHeight(s[3], s[4]), s[4] })
                IssuePatrol({ j.e }, { s[1], GetTerrainHeight(s[1], s[2]), s[2] })
            end
            for t = 1, 900 do
                for _, j in jobs do if not j.at and j.p:BeenDestroyed() then j.at = t end end
                WaitTicks(1)
            end
            local got = 0
            for _, j in jobs do
                if j.at then got = got + 1 end
                LOG('TEST note: ' .. name .. ' ' .. j.id .. ' (' .. j.n .. ' on the map) mass ' .. j.mass .. ' shape ' .. tostring(j.p.CollisionShape) .. ' taken after ' .. tostring(j.at) .. ' ticks')
                if not j.e:BeenDestroyed() then j.e:Destroy() end
            end
            LOG('TEST ' .. ((full and got == 0 or not full and got == table.getn(jobs)) and 'ok   ' or 'FAIL ') .. name .. ': ' .. got .. ' of ' .. table.getn(jobs) .. ' rocks taken, wanted ' .. (full and 'none' or 'all'))
        end
        round('room for mass', 1, false)
        round('mass store full', 2, true)
        Sync.Rock36Done = true
    end)
end
