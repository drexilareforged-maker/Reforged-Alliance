local now
local HQ214
local Ids = { 'ueb0101', 'ueb0101', 'ueb0302', 'ueb0302', nil, 'ueb0312', 'ueb0312', 'ueb2101' }
Callbacks.FactoryWreck = function(data, units)
    local bx, bz = GetArmyBrain(1):GetArmyStartPos()
    if data.What == 'make' then LOG('TEST note: wreck now ' .. (Ids[data.Case] or 'none'))
        local x, z = bx + 24, bz + 4
        for _, u in GetArmyBrain(1):GetUnitsAroundPoint(categories.ALLUNITS - categories.COMMAND, { x, 0, z }, 25, 'Ally') or {} do u:Destroy() end
        for _, e in GetReclaimablesInRect(Rect(x - 12, z - 12, x + 12, z + 12)) or {} do if IsProp(e) then e:Destroy() end end
        x, z = math.floor(x) + 0.5, math.floor(z) + 0.5
        now = { x = x, z = z }
        if not now.fed then ForkThread(function() while true do GetArmyBrain(1):GiveResource('Mass', 5000) GetArmyBrain(1):GiveResource('Energy', 100000) WaitTicks(1) end end) end
        if not HQ214 then HQ214 = CreateUnitHPR('ueb0302', 1, x - 60, GetSurfaceHeight(x - 60, z), z, 0, 0, 0) end   -- (a support factory needs its HQ)
        CreateUnitHPR('uel0309', 1, x + 10, GetSurfaceHeight(x + 10, z), z, 0, 0, 0)
        local id = Ids[data.Case]
        if data.Case ~= 5 then
            local f = CreateUnitHPR(id, 1, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
            f:CreateWreckageProp(0) f:Destroy()
        end
        if data.Case == 2 or data.Case == 4 or data.Case == 5 or data.Case == 7 or data.Case == 8 then
            local o = data.Case == 8 and 3.5 or 0
            local t = CreateUnitHPR('uel0201', 1, x + 1 + o, GetSurfaceHeight(x, z), z + 1.5 + o, 0, 0, 0)
            t:CreateWreckageProp(0) t:Destroy()
        end
    elseif data.What == 'at' then
        DoCallback('ReforgedRebuildWreck', { Location = { now.x + 1 + (data.Case == 8 and 3.5 or 0), 0, now.z + 1.5 + (data.Case == 8 and 3.5 or 0) }, Clear = true }, units)
        LOG("TEST note: units told " .. table.getn(units or {}))
    elseif data.What == 'say' then
        local l = {}
        for _, e in GetReclaimablesInRect(Rect(now.x - 6, now.z - 6, now.x + 6, now.z + 6)) or {} do if IsProp(e) then table.insert(l, 'wreck ' .. tostring(e.AssociatedBP) .. string.format(' (mass %.0f)', e.MassReclaim or 0)) end end
        for _, u in GetArmyBrain(1):GetUnitsAroundPoint(categories.STRUCTURE, { now.x, 0, now.z }, 4, 'Ally') or {} do table.insert(l, u:GetUnitId() .. string.format(' %.2f built', u:GetFractionComplete())) end
        LOG("TEST info " .. data.Text .. ": " .. table.concat(l, ', '))
    end
end
