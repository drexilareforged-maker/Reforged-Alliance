-- TEST ONLY (builder rules1, transports): the sim's half of ui/tests/rules1_transports_ui.lua. Appended to a scratch copy of
-- the SimCallbacks (cheats only; no build has it).
--   R1Rig { dx, dz }  a UEF transport with a mixed cargo (2 tanks, 2 medium tanks, 1 siege bot) loaded at (dx, dz) from the commander
--   R1Report {}       logs "TEST note R1 ..." with every transport's cargo (its blueprint and whether it is attached)
do
    local DoCallbackBeforeR1 = DoCallback
    local rig = {}
    function DoCallback(name, data, units)
        if not CheatsEnabled() or (name ~= 'R1Rig' and name ~= 'R1Report') then return DoCallbackBeforeR1(name, data, units) end
        local cdr = ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]
        local o = cdr:GetPosition()
        if name == 'R1Rig' then
            local x, z = o[1] + (data.dx or -30), o[3] + (data.dz or 30)
            local tr = CreateUnitHPR(data.transport or 'uea0104', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            tr:SetCanTakeDamage(false)
            rig.transport = tr
            rig.cargo = {}
            local plan = data.cargo or { 'uel0201', 'uel0201', 'uel0202', 'uel0202', 'uel0303' }
            for i, bp in plan do
                local ux, uz = x + 8 + math.mod(i, 3) * 4, z - 6 + math.floor(i / 3) * 4
                local u = CreateUnitHPR(bp, 1, ux, GetTerrainHeight(ux, uz), uz, 0, 0, 0)
                u:SetCanTakeDamage(false)
                table.insert(rig.cargo, u)
            end
            ForkThread(function()
                WaitSeconds(1)
                IssueTransportLoad(rig.cargo, tr)
            end)
        else
            local tr = rig.transport
            if not tr or tr:BeenDestroyed() then LOG('TEST note R1 no transport') return end
            local aboard = 0
            local parts = {}
            for _, u in rig.cargo do
                local on = not u:BeenDestroyed() and u:IsUnitState('Attached')
                if on then aboard = aboard + 1 end
                table.insert(parts, u:GetUnitId() .. (on and ':in' or ':out'))
            end
            LOG('TEST note R1 aboard ' .. aboard .. ' of ' .. table.getn(rig.cargo) .. ' (' .. table.concat(parts, ' ') .. ') layer ' .. tostring(tr:GetCurrentLayer()))
        end
    end
end
