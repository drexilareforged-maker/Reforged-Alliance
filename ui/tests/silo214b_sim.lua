local silo, kennel
local fails, mark, starts = 0, 0, 0
local function Check(name, ok, got) if not ok then fails = fails + 1 end LOG("TEST " .. (ok and "ok  " or "FAIL") .. " " .. name .. ": " .. tostring(got)) end
local function Pods() return GetArmyBrain(1):GetListOfUnits(categories.POD + categories.STATIONASSISTPOD, false) or {} end
local function AtWork() local n = 0 for _, u in Pods() do if u:IsUnitState('Repairing') then n = n + 1 end end return n end
Callbacks.Silo3 = function(data)
    local w, b = data.What, GetArmyBrain(1)
    if w == 'make' then
        local x, z = b:GetArmyStartPos()
        x = x + 20
        silo = CreateUnitHPR('ueb2305', 1, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
        kennel = CreateUnitHPR('xeb0104', 1, x + 9, GetSurfaceHeight(x + 9, z), z, 0, 0, 0)
        ForkThread(function() while true do b:GiveResource('Mass', 5000) b:GiveResource('Energy', 100000) WaitTicks(1) end end)
        silo:SetAutoMode(true)
    elseif w == 'working' then mark = silo:GetWorkProgress() Check('the drones help the missile', AtWork() > 0, AtWork() .. ' of ' .. table.getn(Pods()) .. ' at work, missile ' .. mark)
    elseif w == 'stopped' then mark = silo:GetWorkProgress()
    elseif w == 'still' then Check('paused: nobody at work, the missile stands still', AtWork() == 0 and math.abs(silo:GetWorkProgress() - mark) < 0.00001, AtWork() .. ' at work, ' .. silo:GetWorkProgress() .. ' was ' .. mark)
    elseif w == 'hurt' then silo:SetHealth(silo, silo:GetMaxHealth() * 0.8)
        ForkThread(function() local was = {} for i = 1, 90 do for k, u in Pods() do local now = u:IsUnitState('Repairing') if now and not was[k] then starts = starts + 1 end was[k] = now end WaitTicks(1) end end)
    elseif w == 'repaired' then local h = silo:GetHealth() / silo:GetMaxHealth()
        Check('paused and damaged: the drones repair it', h > 0.805 and AtWork() > 0, h .. ', at work ' .. AtWork() .. ', repairs begun ' .. starts) Check('  not begun over and over', starts <= table.getn(Pods()) * 2, starts)
        Check('  the missile stands still', math.abs(silo:GetWorkProgress() - mark) < 0.00001, silo:GetWorkProgress())
    elseif w == 'again' then Check('pause ended: they help again', AtWork() > 0 and silo:GetWorkProgress() > mark, AtWork() .. ' at work, ' .. silo:GetWorkProgress())
    elseif w == 'done' then LOG("TEST done: " .. fails .. " failed") end
end
