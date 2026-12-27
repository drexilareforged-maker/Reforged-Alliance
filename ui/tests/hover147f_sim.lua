-- (ours, 2026-12-27; TODO 147) a factory (option Hover147f, a blueprint) makes an engineer; each beat from its birth on told to the picture side
Callbacks.Hover147 = function(data)
    ForkThread(function()
        local a, bp = data.a, ScenarioInfo.Options.Hover147f
        local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local at
        for r = 30, 420, 10 do for k = 0, 23 do
            local x, z = home[1] + r * math.cos(k * 0.2618), home[3] + r * math.sin(k * 0.2618)
            if not at and x > 60 and z > 60 and x < ScenarioInfo.size[1] - 60 and z < ScenarioInfo.size[2] - 60 then
                local h, ok = GetTerrainHeight(x, z), true
                for dx = -8, 8, 4 do for dz = -8, 16, 4 do
                    if GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) > 0.05 or math.abs(GetTerrainHeight(x + dx, z + dz) - h) > 0.8 then ok = false end
                end end
                if ok then at = { math.floor(x) + 0.5, h, math.floor(z) + 0.5 } end
            end
        end end
        if not at then LOG('TEST FAIL no flat place') Sync.Hover147Done = true return end
        for _, t in GetReclaimablesInRect(Rect(at[1] - 10, at[3] - 10, at[1] + 10, at[3] + 30)) or {} do if not IsUnit(t) then t:Destroy() end end
        local f = CreateUnitHPR(bp, a, at[1], at[2], at[3], 0, 0, 0)
        Sync.Hover147 = { x = at[1], y = at[2], z = at[3] }
        WaitSeconds(4)
        f:SetBuildRate(80) f:SetConsumptionActive(false)
        local eng = string.sub(bp, 1, 2) .. 'l0105'
        IssueBuildFactory({ f }, eng, 1)
        local e
        while not e do WaitTicks(1) e = f.UnitBeingBuilt end
        while e:GetFractionComplete() < 1 do WaitTicks(1) end
        local t0 = GetGameTick()
        for i = 0, 40 do
            local p = e:GetPosition()
            LOG(string.format('TEST birth +%d idle %d move %d at %.2f %.2f %.2f', i, table.getn(e.IdleEffectsBag or {}), table.getn(e.MovementEffectsBag or {}), p[1] - at[1], p[2] - at[2], p[3] - at[3]))
            Sync.Hover147Birth = i
            WaitTicks(1)
        end
        Sync.Hover147Done = true
    end)
end
