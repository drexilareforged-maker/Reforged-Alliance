local hives, wall, was = {}, {}, {}
local fails = 0
local function Check(name, ok, got) if not ok then fails = fails + 1 end LOG("TEST " .. (ok and "ok  " or "FAIL") .. " " .. name .. ": " .. tostring(got)) end
Callbacks.Hive214 = function(data)
    local w, b = data.What, GetArmyBrain(1)
    if w == 'make' then
        local x, z = b:GetArmyStartPos()
        for i, id in { 'xrb0104', 'xeb0104' } do
            local px, pz = x + 20, z - 30 + i * 60 - 30
            hives[i] = CreateUnitHPR(id, 1, px, GetSurfaceHeight(px, pz), pz, 0, 0, 0)
            wall[i] = CreateUnitHPR('ueb0101', 1, px + 10, GetSurfaceHeight(px + 10, pz), pz, 0, 0, 0)
        end
        ForkThread(function() while true do b:GiveResource('Mass', 5000) b:GiveResource('Energy', 100000) WaitTicks(1) end end)
    elseif w == 'hurt' then for i, u in wall do u:SetHealth(u, u:GetMaxHealth() * 0.3) was[i] = u:GetHealth() end
    elseif w == 'stopped' then LOG("TEST note: stop done")
    elseif w == 'before' or w == 'after' then
        for i, u in wall do Check(w .. ' the Stop, the ' .. ({ 'Hive', 'Kennel' })[i] .. ' repairs by itself', u:GetHealth() > was[i] + 50, math.floor(u:GetHealth()) .. ' was ' .. math.floor(was[i])) end
    elseif w == 'done' then LOG("TEST done: " .. fails .. " failed") end
end
