-- (ours, 2026-12-30; TODO 235) joined to the simulation's simInit.lua (DRAIN=<this file> of run.sh); reads only: which units of the active mods each LOUD army has begun and finished, and the lists LOUD read
local Begin235 = BeginSession
function BeginSession()
    Begin235()
    ForkThread(function()
        local mine, n = {}, 0
        for id, bp in __blueprints do
            if type(id) == 'string' and type(bp) == 'table' and bp.Source and bp.Categories then
                for _, m in __active_mods do
                    if string.find(string.lower(bp.Source), string.lower(m.location) .. '/', 1, true) == 1 then mine[id] = true n = n + 1 end
                end
            end
        end
        WaitTicks(5)
        local kinds, entries = 0, 0
        for plat, byFaction in ScenarioInfo.CustomUnits or {} do
            kinds = kinds + 1
            for fac, list in byFaction do
                for _, e in list do
                    entries = entries + 1
                    if not __blueprints[string.lower(e[1])] then LOG('TEST FAIL a unit that does not exist is in the list: ' .. e[1]) end
                end
            end
        end
        LOG('TEST note: mods ' .. table.getn(__active_mods) .. ', units of them ' .. n .. ', kinds in the lists ' .. kinds .. ', entries ' .. entries)
        local begun, done = {}, {}
        while n > 0 do
            WaitTicks(20)
            for i, brain in ArmyBrains do
                for _, u in brain:GetListOfUnits(categories.ALLUNITS, false) do
                    local id, e = u:GetUnitId(), u:GetEntityId()
                    if mine[id] and not done[e] then
                        if not begun[e] then begun[e] = true end
                        if u:GetFractionComplete() == 1 then
                            done[e] = true
                            LOG('TEST built: tick ' .. GetGameTick() .. ' army ' .. i .. ' ' .. tostring(brain.FactionName) .. ' ' .. id)
                        end
                    end
                end
            end
        end
    end)
end
