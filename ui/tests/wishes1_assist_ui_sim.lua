-- TEST ONLY (builder wishes1, PR-133): test callback W1Work { x, z } for ui/tests/wishes1_assist_ui.lua: at (x, z) a factory
-- at work, an engineer building a power generator and a hurt power generator (all the player's); W1Engineers { x, z, n }: n
-- engineers (the player's) in a row from (x, z). Cheats only.
do
    local DoCallbackBeforeW1 = DoCallback
    function DoCallback(name, data, units)
        if CheatsEnabled() and name == 'W1Work' then
            local function make(bp, dx, dz)
                local x, z = data.x + dx, data.z + dz
                return CreateUnitHPR(bp, 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
            local fact = make('ueb0101', 0, 0)
            local builder = make('uel0105', 8, 12)
            local hurt = make('ueb1101', 14, 0)
            ForkThread(function()
                WaitTicks(3)
                IssueBuildFactory({ fact }, 'uel0106', 5)
                local x, z = data.x + 8, data.z + 20
                IssueBuildMobile({ builder }, { x, GetTerrainHeight(x, z), z }, 'ueb1101', {})
                hurt:SetHealth(hurt, hurt:GetMaxHealth() * 0.4)
            end)
            return
        elseif CheatsEnabled() and name == 'W1Collect' then
            local eng = ArmyBrains[1]:GetListOfUnits(categories.ENGINEER - categories.COMMAND, false)
            local w = import('/moho64ui/reforged/areaassist_sim.lua').Collect({ eng[1] }, data.x, data.z, data.r)
            local l = {}
            for _, x in w do table.insert(l, x.kind .. ':' .. x.unit:GetUnitId() .. '@' .. string.format('%.1f', x.d) .. ' f' .. string.format('%.2f', x.unit:GetFractionComplete())) end
            LOG('TEST note: collect ' .. table.concat(l, ' '))
            return
        elseif CheatsEnabled() and name == 'W1Engineers' then
            for i = 1, data.n or 3 do
                local x, z = data.x + (i - 1) * 3, data.z
                CreateUnitHPR('uel0105', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
            return
        end
        return DoCallbackBeforeW1(name, data, units)
    end
end
