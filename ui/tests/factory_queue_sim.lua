-- (TEST ONLY: work/ui3/checks/run_ui3_test.sh joins this to a scratch copy of the fixes' SimCallbacks.lua; no build has it.)
-- [ui3] 2026-12-12, Q3-ui3: what the factory queue test has the armies do (cheats on). UI3Queue { army, bp, x, z, orders }:
-- a complete factory of the army at x, z, given the build orders { { id, count }, ... } in that order (no resources are
-- given, and it is paused: the orders stay in its queue as given).
do
    local DoCallbackBeforeQueueTest = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3Queue' and CheatsEnabled() and type(data) == 'table' then
            local f = CreateUnitHPR(data.bp, data.army, data.x, GetTerrainHeight(data.x, data.z), data.z, 0, 0, 0)
            if f then
                for _, o in data.orders or {} do IssueBuildFactory({ f }, o[1], o[2]) end
                f:SetPaused(true)    -- (the queue stays as given)
            end
            return
        end
        return DoCallbackBeforeQueueTest(name, data, units)
    end
end
