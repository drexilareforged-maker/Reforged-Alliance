-- (ours, 2026-12-27; TODO 147: "the glow under hovering units disappears after a while; the Aeon one first plays lying on its side")
-- a row of hover units on flat ground, standing, driven round, standing again; how many glow emitters each has
Callbacks.Hover147 = function(data)
    ForkThread(function()
        local a = data.a
        local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local at
        for r = 40, 420, 10 do for k = 0, 23 do
            local x, z = home[1] + r * math.cos(k * 0.2618), home[3] + r * math.sin(k * 0.2618)
            if not at and x > 60 and z > 60 and x < ScenarioInfo.size[1] - 60 and z < ScenarioInfo.size[2] - 60 then
                local h, ok = GetTerrainHeight(x, z), true
                for dx = -12, 12, 4 do for dz = -14, 6, 4 do
                    if GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) > 0.05 or math.abs(GetTerrainHeight(x + dx, z + dz) - h) > 1 then ok = false end
                end end
                if ok then at = { x, h, z } end
            end
        end end
        if not at then LOG('TEST FAIL no flat place') Sync.Hover147Done = true return end
        for _, t in GetReclaimablesInRect(Rect(at[1] - 16, at[3] - 18, at[1] + 16, at[3] + 26)) or {} do if not IsUnit(t) then t:Destroy() end end
        Sync.Hover147 = { x = at[1], y = at[2], z = at[3] }
        WaitSeconds(3)
        local us = {}
        for i, bp in { 'ual0105', 'ual0208', 'ual0309', 'ual0205', 'xsl0105', 'xsl0208', 'xsl0309', 'xsl0203' } do
            local u = CreateUnitHPR(bp, a, at[1] - 7.5 + (i - 1) * 2.2, at[2], at[3], 0, 0.6, 0)
            us[i] = u
            local was, id = u.UpdateMovementEffectsOnMotionEventChange, bp
            if ScenarioInfo.Options.Hover147Say then u.UpdateMovementEffectsOnMotionEventChange = function(self, new, old)
                was(self, new, old)
                LOG('TEST motion ' .. id .. ' at ' .. GetGameTick() .. ' ' .. tostring(old) .. ' -> ' .. tostring(new) .. ' on ' .. self:GetCurrentLayer() .. ' idle ' .. table.getn(self.IdleEffectsBag or {}) .. ' move ' .. table.getn(self.MovementEffectsBag or {}))
            end end
        end
        local function say(what)
            local s = ''
            for i, u in us do s = s .. ' ' .. u:GetUnitId() .. ' ' .. table.getn(u.IdleEffectsBag or {}) .. '+' .. table.getn(u.MovementEffectsBag or {}) end
            LOG('TEST bags ' .. what .. ':' .. s)
        end
        for _, s in { 1, 3, 12 } do WaitSeconds(s) say('standing') Sync.Hover147Shot = 'stand' .. s WaitSeconds(1) end
        for n = 1, tonumber(ScenarioInfo.Options.Hover147Laps or 6) do
            for i, u in us do IssueMove({ u }, { at[1] - 7.5 + (i - 1) * 2.2, at[2], at[3] - 9 }) IssueMove({ u }, { at[1] - 7.5 + (i - 1) * 2.2, at[2], at[3] }) end
            WaitSeconds(3) say('driving ' .. n) Sync.Hover147Shot = 'drive' .. n
            WaitSeconds(15) say('stopped ' .. n) Sync.Hover147Shot = 'stop' .. n
            WaitSeconds(1)
        end
        Sync.Hover147Done = true
    end)
end
