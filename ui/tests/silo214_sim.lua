local silo, help, acu
local fails, mark, acuMark = 0, 0, 0
local function Check(name, ok, got) if not ok then fails = fails + 1 end LOG("TEST " .. (ok and "ok  " or "FAIL") .. " " .. name .. ": " .. tostring(got)) end
local function AtWork() local n = 0 for i, u in help do if not u:BeenDestroyed() and u:IsUnitState('Repairing') then n = n + 1 end end return n end
Callbacks.Silo2 = function(data)
    local w, van = data.What, data.Vanilla
    local b = GetArmyBrain(1)
    if w == 'make' then
        local x, z = b:GetArmyStartPos()
        x = x + 20
        silo = CreateUnitHPR('ueb2305', 1, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
        help = {}
        for i = 1, 6 do table.insert(help, CreateUnitHPR('xea3204', 1, x - 9 + i * 3, GetSurfaceHeight(x, z + 9), z + 9, 0, 0, 0)) end
        for i = 1, 4 do table.insert(help, CreateUnitHPR('uel0309', 1, x - 9 + i * 3, GetSurfaceHeight(x, z + 12), z + 12, 0, 0, 0)) end
        ForkThread(function() while true do b:GiveResource('Mass', 5000) b:GiveResource('Energy', 100000) WaitTicks(1) end end)
        silo:SetAutoMode(true)
        IssueGuard(help, silo)
        acu = CreateUnitHPR('uel0001', 1, x - 40, GetSurfaceHeight(x - 40, z), z, 0, 0, 0)
        acu:CreateEnhancement('TacticalMissile')
        IssueSiloBuildTactical({ acu })
    elseif w == 'working' then
        mark = silo:GetWorkProgress()
        Check('the missile is being built with help', silo:IsUnitState('SiloBuildingAmmo') and mark > 0 and AtWork() > 5, mark .. ' helpers ' .. AtWork())
    elseif w == 'stopped' then
        mark = silo:GetWorkProgress()
        if van then Check('vanilla: Stop drops the missile', mark == 0 and not silo:IsUnitState('SiloBuildingAmmo'), mark)
        else Check('Stop: the missile is kept, the silo paused', mark > 0 and silo:IsPaused(), mark) end
    elseif w == 'still' or w == 'still2' then
        local p = silo:GetWorkProgress()
        Check(w .. ': nothing goes on', math.abs(p - mark) < 0.00001 and AtWork() == 0, p .. ' was ' .. mark .. ' helpers ' .. AtWork())
    elseif w == 'hurt' then
        silo:SetHealth(silo, silo:GetMaxHealth() * 0.9)
    elseif w == 'repaired' then
        local p = silo:GetWorkProgress()
        Check('a damaged paused silo is repaired, its missile stands still', silo:GetHealth() > silo:GetMaxHealth() * 0.9 + 10 and math.abs(p - mark) < 0.00001, silo:GetHealth() / silo:GetMaxHealth() .. ' missile ' .. p)
    elseif w == 'again' then
        local p = silo:GetWorkProgress()
        Check('pause ended: built on with help', p > mark and AtWork() > 5, p .. ' helpers ' .. AtWork())
    elseif w == 'acubefore' then
        acuMark = acu:GetWorkProgress() + acu:GetTacticalSiloAmmoCount()
        Check('the commander builds a missile of its own', acuMark > 0, acuMark)
    elseif w == 'acuafter' then
        local p = acu:GetWorkProgress() + acu:GetTacticalSiloAmmoCount()
        if van then Check('vanilla: Stop drops the commander\'s missile under way', acu:GetWorkProgress() == 0, p)
        else Check('Stop on a commander does not cost its missile', p >= acuMark, p .. ' was ' .. acuMark) end
    elseif w == 'done' then
        LOG("TEST done: " .. fails .. " failed")
    end
end
