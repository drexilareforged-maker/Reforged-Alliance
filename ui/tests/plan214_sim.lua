local hq3
Callbacks.CommanderPlan = function(data)
    local b = GetArmyBrain(1)
    local x, z = b:GetArmyStartPos()
    local u = b:GetListOfUnits(categories.COMMAND, false)[1]
    local w = data.what
    local function At(dx, dz) return { x + dx, GetSurfaceHeight(x + dx, z + dz), z + dz } end
    local function Make(id, dx, dz) local p = At(dx, dz) return CreateUnitHPR(id, 1, p[1], p[2], p[3], 0, 0, 0) end
    b:GiveStorage('Mass', 200000) b:GiveStorage('Energy', 2000000) b:GiveStorage('Mass', 200000)
    if w == 'slow' then u:SetBuildRate(10) end
    if w == 'fast' then
        u:SetBuildRate(3000)
        ForkThread(function() for i = 1, 300 do b:GiveResource('Mass', 100000) b:GiveResource('Energy', 1000000) WaitTicks(1) end end)
    end
    if w == 'hq2' then Make('ueb0201', -20, 0) end
    if w == 'hq3' then hq3 = Make('ueb0301', -20, 14) end
    if w == 'nohq3' then hq3:Destroy() end
    if w == 'stop' then IssueClearCommands({ u }) end
    if w == 'fit' then u:CreateEnhancement('AdvancedEngineering') u:CreateEnhancement('T3Engineering') end
    if w == 'shield2' then u:CreateEnhancement('ShieldGeneratorField') end
    if w == 'shield' then u:CreateEnhancement('Shield') u:CreateEnhancement('ShieldGeneratorField') u:SetBuildRate(1) end
    if w == 'count' then
        local s = {}
        for _, id in { 'ueb0211', 'ueb0311', 'ueb1101' } do table.insert(s, id .. ' ' .. table.getn(b:GetListOfUnits(categories[id], false))) end
        LOG("TEST info units there: " .. table.concat(s, ', ') .. "; may the army build ueb0211: " .. tostring(not IsBuildRestricted(1, 'ueb0211')))
    end
end
