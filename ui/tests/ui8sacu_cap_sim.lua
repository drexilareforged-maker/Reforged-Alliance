-- TEST ONLY (builder ui8sacu, PR-71): test callback for ui/tests/ui8sacu_cap_prompt.lua.
-- SacuExtractor { army, x, z }: a finished tech 1 mass extractor of the army at x, z, ordered to upgrade at once. Cheats only.
do
    local DoCallbackBeforeCap = DoCallback
    function DoCallback(name, data, units)
        if not CheatsEnabled() then return DoCallbackBeforeCap(name, data, units) end
        if name == 'SacuExtractor' then
            local u = CreateUnitHPR('ueb1103', data.army, data.x, GetTerrainHeight(data.x, data.z), data.z, 0, 0, 0)
            ForkThread(function()
                WaitTicks(3)
                IssueUpgrade({ u }, 'ueb1202')
            end)
            return
        end
        return DoCallbackBeforeCap(name, data, units)
    end
end
