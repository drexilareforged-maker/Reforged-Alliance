-- (ours, 2026-12-29; TODO 272) test callback Reload272: 'make' one of each of the 28 kinds with a firing clock for army 1 and army 2, each
-- held at half of its cycle; 'mass' 300 more mobile guns so; 'fire' a mobile gun that really fires at the ground, for 30 s.
local kinds = { 'uab2302', 'uab2303', 'ual0111', 'ual0304', 'ueb2302', 'ueb2303', 'ueb2401', 'uel0111', 'uel0304', 'ues0202', 'ues0304', 'urb2302',
    'urb2303', 'url0111', 'url0304', 'urs0304', 'xab2307', 'xal0305', 'xas0306', 'xea0002', 'xel0306', 'xsb2302', 'xsb2303', 'xsl0111', 'xsl0304',
    'xsl0305', 'xss0202', 'xss0303' }
local all = {}
local function Make(bp, army, x, z)
    local ok, u = pcall(CreateUnitHPR, bp, army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    if not (ok and u) then LOG('TEST note: not made: ' .. bp .. ' ' .. tostring(u)) return end
    u.OnDamage = function() end
    u:SetFireState(1)
    for i = 1, u:GetWeaponCount() do u:GetWeapon(i):SetWeaponEnabled(false) end
    table.insert(all, u)
    return u
end
ForkThread(function()
    while true do
        for _, u in all do if not u:IsDead() then u:SetWorkProgress(0.5) end end
        WaitTicks(5)
    end
end)
Callbacks.Reload272 = function(data)
    local h = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
    local x, z = data.x, data.z
    if data.what == 'make' then
        for i, bp in kinds do
            local dx, dz = math.mod(i - 1, 7) * 14 - 42, math.floor((i - 1) / 7) * 14 - 28
            Make(bp, 1, x + dx, z + dz)
            Make(bp, 2, x + dx, z + dz + 70)
        end
    elseif data.what == 'mass' then
        for i = 0, 299 do Make('uel0304', 1, x - 45 + math.mod(i, 30) * 3, z + 32 + math.floor(i / 30) * 2) end
    elseif data.what == 'fire' then
        for _, u in all do if not u:IsDead() then u:Destroy() end end
        all = {}
        ForkThread(function() while true do GetArmyBrain(1):GiveResource('ENERGY', 100000) WaitTicks(1) end end)
        local u = CreateUnitHPR('uel0304', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        ForkThread(function()
            WaitTicks(10)
            local tx = x + (h[1] < x and 60 or -60)
            IssueAttack({ u }, { tx, GetTerrainHeight(tx, z), z })
            for i = 1, 6 do WaitTicks(50) LOG('TEST note: gun: work ' .. u:GetWorkProgress() .. ' orders ' .. table.getn(u:GetCommandQueue())) end
            IssueClearCommands({ u })
        end)
    end
end
