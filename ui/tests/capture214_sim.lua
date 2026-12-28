local silo, eng = nil, {}
local fails = 0
local function Check(name, ok, got) if not ok then fails = fails + 1 end LOG("TEST " .. (ok and "ok  " or "FAIL") .. " " .. name .. ": " .. tostring(got)) end
Callbacks.Capture214 = function(data)
    local w, b = data.What, GetArmyBrain(1)
    if w == 'make' then
        local x, z = b:GetArmyStartPos()
        x = x + 24
        silo = CreateUnitHPR('ueb2305', 2, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
        silo:SetAutoMode(true)
        for i = 1, 3 do local px, pz = x - 9, z - 4 + i * 2 eng[i] = CreateUnitHPR('uel0309', 1, px, GetSurfaceHeight(px, pz), pz, 0, 0, 0) end
        ForkThread(function() while true do for _, a in { b, GetArmyBrain(2) } do a:GiveResource('Mass', 5000) a:GiveResource('Energy', 100000) end WaitTicks(1) end end)
    elseif w == 'go' then
        ForkThread(function() while not silo:IsDead() do silo:SetPaused(true) WaitTicks(1) end end)
        LOG("TEST note: missile " .. silo:GetWorkProgress() .. ", building " .. tostring(silo:IsUnitState('SiloBuildingAmmo')))
        IssueClearCommands(eng) IssueCapture({ eng[1] }, silo) IssueGuard({ eng[2], eng[3] }, eng[1])
    elseif w == 'look' then
        local s = '' for i = 1, 3 do s = s .. tostring(eng[i]:IsUnitState('Capturing')) .. ' ' .. tostring(eng[i]:GetWorkProgress()) .. ', ' end
        Check('all three capture', eng[1]:IsUnitState('Capturing') and eng[2]:IsUnitState('Capturing') and eng[3]:IsUnitState('Capturing'), s .. 'silo army ' .. silo:GetArmy())
    elseif w == 'done' then LOG("TEST done: " .. fails .. " failed") end
end
