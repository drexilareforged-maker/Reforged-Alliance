-- (TEST ONLY, fix-ui2) a callback to remove the engineers of an army (the unfinished building they leave stays)
do
    local Before = DoCallback
    function DoCallback(name, data, units)
        if name == 'TestKillEngineers' and CheatsEnabled() then
            for _, u in GetArmyBrain(data.army):GetListOfUnits(categories.ENGINEER - categories.COMMAND, false) or {} do
                if not u.Dead then u:Destroy() end
            end
            return
        end
        return Before(name, data, units)
    end
end
-- (TEST ONLY, fix-ui2) order the engineers of an army to build a power generator at x,z straight from the sim, then report the buildings' progress
do
    local Before2 = DoCallback
    function DoCallback(name, data, units)
        if name == 'TestBuildAt' and CheatsEnabled() then
            local engs = {}
            for _, u in GetArmyBrain(data.army):GetListOfUnits(categories.ENGINEER - categories.COMMAND, false) or {} do table.insert(engs, u) end
            IssueClearCommands(engs)
            IssueBuildMobile(engs, { data.x, GetTerrainHeight(data.x, data.z), data.z }, data.bp, {})
            LOG(string.format('TEST note: sim ordered %d engineer(s) to build %s at %.1f, %.1f', table.getn(engs), data.bp, data.x, data.z))
            return
        end
        if name == 'TestReportBuilding' and CheatsEnabled() then
            for _, u in GetArmyBrain(data.army):GetListOfUnits(categories.STRUCTURE, false) or {} do
                LOG(string.format('TEST note: structure %s fraction %.2f', u:GetUnitId(), u:GetFractionComplete()))
            end
            return
        end
        return Before2(name, data, units)
    end
end
