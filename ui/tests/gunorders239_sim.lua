-- (TODO 239) test callback Guns239: gunorders239.lua's guns, an unfinished gun, and what the guns' orders are.
local guns, half, eng
local function Q(u) return table.getn(u:GetCommandQueue() or {}) end
Callbacks.Guns239 = function(data)
    if data.what == 'make' then
        local h = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local function make(bp, dx, dz) local x, z = h[1] + dx, h[3] + dz return CreateUnitHPR(bp, 1, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
        guns = { make('ueb2303', 14, 0), make('urb2302', -16, 0) }
        eng = make('url0309', 0, 14)
        IssueBuildMobile({ eng }, Vector(h[1] - 2, h[2], h[3] + 26), 'urb2302', {})
        ForkThread(function()
            while true do
                GetArmyBrain(1):GiveResource('MASS', 5000) GetArmyBrain(1):GiveResource('ENERGY', 100000)
                if not half then for _, u in GetArmyBrain(1):GetListOfUnits(categories.urb2302, false) do if u:GetFractionComplete() < 1 then half = u end end end
                WaitTicks(5)
            end
        end)
        ForkThread(function()
            while not half do WaitTicks(5) end
            Sync.Guns239 = { t2 = guns[1]:GetEntityId(), t3 = guns[2]:GetEntityId(), half = half:GetEntityId() }
        end)
    elseif data.what == 'say' then
        for i, u in guns do
            local t = u:GetWeapon(1):GetCurrentTargetPos()
            LOG(string.format('TEST note: sim gun %d queue %d aims %s', i, Q(u), t and string.format('%.0f,%.0f', t[1], t[3]) or 'at nothing'))
        end
    elseif data.what == 'half' then
        IssueAttack({ half }, data.at)
        ForkThread(function() WaitTicks(3) LOG(string.format('TEST note: unfinished gun %.2f built, IssueAttack by script -> queue %d', half:GetFractionComplete(), Q(half))) end)
    end
end
