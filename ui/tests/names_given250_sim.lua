
-- (ours, 2026-12-29; TODO 250; TEST ONLY) hands an army's commander to another army
do
    local DoCallbackBefore250 = DoCallback
    function DoCallback(name, data, units)
        if name == 'Test250Give' then
            local cdr = GetArmyBrain(data.from):GetListOfUnits(categories.COMMAND, false)[1]
            local given = cdr and ChangeUnitArmy(cdr, data.to)
            LOG("TEST note: the simulation gave army " .. data.from .. "'s commander to army " .. data.to .. ": " .. tostring(given and given:GetEntityId()))
            return
        end
        return DoCallbackBefore250(name, data, units)
    end
end
