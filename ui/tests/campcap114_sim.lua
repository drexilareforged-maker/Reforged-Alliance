-- (ours, 2026-12-26; TODO 114) logs every army's unit limit a second after the operation began, and again later (test only)
ForkThread(function()
    for _, t in { 10, 600 } do
        while GetGameTick() < t do WaitTicks(5) end
        local text = ''
        for i, name in ListArmies() do text = text .. ' ' .. name .. '=' .. GetArmyUnitCap(i) .. ((ScenarioInfo.ArmySetup[name] or {}).Human and '(player)' or '') end
        LOG('TEST note: limits at tick ' .. GetGameTick() .. ':' .. text)
    end
end)
