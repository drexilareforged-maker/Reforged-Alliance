-- (ours, 2026-12-26; TODO 72) test callback MapSettings72: what the map holds, counted in the simulation
Callbacks.MapSettings72 = function(data)
    local out = { mass = 0, hydro = 0, rocks = 0, rockMass = 0, rockEnergy = 0, wrecks = 0, wreckMass = 0, near = 0, timeOk = true }
    for _, m in import('/lua/sim/ScenarioUtilities.lua').GetMarkers() do
        if m.type == 'Mass' then out.mass = out.mass + 1 elseif m.type == 'Hydrocarbon' then out.hydro = out.hydro + 1 end
    end
    local sx, sz = GetMapSize()
    local deposits = 0
    for _, e in GetReclaimablesInRect(Rect(0, 0, sx, sz)) or {} do
        if IsProp(e) then
            local id = string.lower(e:GetBlueprint().BlueprintId or '')
            if string.find(id, 'massdeposit') then deposits = deposits + 1
            elseif string.find(id, 'wreck') then out.wrecks = out.wrecks + 1 out.wreckMass = out.wreckMass + (e.MassReclaim or 0)
            elseif (e.MaxMassReclaim or 0) > 0 or (e.MaxEnergyReclaim or 0) > 0 then
                out.rocks = out.rocks + 1 out.rockMass = out.rockMass + e.MassReclaim out.rockEnergy = out.rockEnergy + e.EnergyReclaim
            end
        end
    end
    out.deposits = deposits
    Sync.MapSettings72 = out
end
-- a tank made and killed now: its wreck must be worth the usual (the setting is for the wrecks of the start only)
Callbacks.MapSettings72Wreck = function(data)
    ForkThread(function()
        local at = GetArmyBrain(data.a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local u = CreateUnitHPR('uel0202', data.a, at[1] + 12, at[2], at[3] + 12, 0, 0, 0)
        WaitTicks(5) u:Kill() WaitTicks(60)
        local best = 0
        for _, e in GetReclaimablesInRect(Rect(at[1] + 6, at[3] + 6, at[1] + 18, at[3] + 18)) or {} do
            if IsProp(e) and string.find(string.lower(e:GetBlueprint().BlueprintId or ''), 'wreck') then best = math.max(best, e.MassReclaim or 0) end
        end
        Sync.MapSettings72Wreck = best
    end)
end
