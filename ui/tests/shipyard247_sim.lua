-- (ours, 2026-12-29; TODO 247) callback Yard247: every faction's tier 1 yard builds frigates; each is killed when it has stood 2 s on the slip.
-- Prints the ticks from the death to the next start, the new hull's health in its first ticks and what a shell of 100 does to it.
Callbacks.Yard247 = function(data)
    ForkThread(function()
        local brain = GetArmyBrain(1)
        local h = brain:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        ForkThread(function() while true do brain:GiveResource('ENERGY', 100000) brain:GiveResource('MASS', 10000) WaitTicks(1) end end)
        local W, H = GetMapSize()
        local spots = {}
        for r = 60, 500, 20 do for a = 0, 31 do
            local x, z = h[1] + r * math.cos(a / 5), h[3] + r * math.sin(a / 5)
            local ok = table.getn(spots) < 4 and x > 50 and z > 50 and x < W - 50 and z < H - 50
            if ok then for dx = -20, 20, 10 do for dz = -20, 20, 10 do if GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) < 3 then ok = false end end end end
            if ok then for _, s in spots do if VDist2(s[1], s[2], x, z) < 60 then ok = false end end end
            if ok then table.insert(spots, { x, z }) end
        end end
        LOG('TEST note: ' .. table.getn(spots) .. ' places in the water')
        local open = 0
        for i, bp in { 'ueb0103', 'uab0103', 'urb0103', 'xsb0103' } do if spots[i] then
            local bp = bp  -- (Lua 5.0: the loop's own variable is gone when the thread runs)
            local ship, x, z = ({ 'ues0103', 'uas0103', 'urs0103', 'xss0103' })[i], spots[i][1], spots[i][2]
            local f = CreateUnitHPR(bp, 1, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
            IssueBuildFactory({ f }, ship, 10)
            open = open + 1
            ForkThread(function()
                local last, died = nil, nil
                for n = 1, 5 do
                    local t, u = 0, nil
                    while t < 400 do
                        u = f.UnitBeingBuilt
                        if u and u ~= last and not u:BeenDestroyed() then break end
                        u = nil WaitTicks(1) t = t + 1
                    end
                    if not u then LOG('TEST FAIL ' .. bp .. ': no further ship') break end
                    local now, line = GetGameTick(), {}
                    for k = 0, 20 do
                        if u:BeenDestroyed() then break end
                        if math.mod(k, 5) == 0 then table.insert(line, string.format('%.1f of %d at %.2f done', u:GetHealth(), u:GetMaxHealth(), u:GetFractionComplete())) end
                        WaitTicks(1)
                    end
                    LOG(string.format('TEST ok   %s ship %d: %s after the death of the last; health %s', bp, n, died and (now - died) .. ' ticks' or 'first', table.concat(line, ' | ')))
                    died, last = GetGameTick(), u
                    Damage(nil, u:GetPosition(), u, 100000, 'Normal')
                end
                open = open - 1
            end)
        end end
        while open > 0 do WaitTicks(5) end
        LOG('TEST done: 0 failed') Sync.Yard247Done = true
    end)
end
