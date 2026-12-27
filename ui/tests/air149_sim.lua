-- (ours, 2026-12-27; TODO 149: "Seraphim T1 and T2 transports: the engine's glow hangs in the air behind the tail") aircraft (option
-- Air149, blueprints with commas) fly past a place, side by side; the picture side is told where the first one is
Callbacks.Air149 = function(data)
    ForkThread(function()
        local a = data.a
        local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local x, z = math.max(200, math.min(ScenarioInfo.size[1] - 200, home[1])), math.max(200, math.min(ScenarioInfo.size[2] - 200, home[3]))
        local us = {}
        for id in string.gfind(ScenarioInfo.Options.Air149, '[^,]+') do
            local n = table.getn(us)
            local px, pz = x - 90, z + n * 14
            us[n + 1] = CreateUnitHPR(id, a, px, GetSurfaceHeight(px, pz) + 18, pz, 1.5708, 0, 0)
        end
        WaitTicks(2)
        for i, u in us do IssueMove({ u }, { x + 300, 0, z + (i - 1) * 14 }) end
        WaitSeconds(6)
        for n, u in us do
            for s = 1, 3 do
                local p = u:GetPosition()
                Sync.Air149 = { g = GetSurfaceHeight(p[1], p[3] - 7), x = p[1], y = p[2], z = p[3], name = u:GetUnitId() .. '-' .. s, id = u:GetEntityId() }
                LOG(string.format('TEST %s at %.1f %.1f %.1f', u:GetUnitId(), p[1], p[2], p[3]))
                WaitTicks(8)
            end
            WaitTicks(2)
        end
        Sync.Air149Done = true
    end)
end
