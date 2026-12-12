-- (TEST ONLY: work/ui3/checks/run_ui3_test.sh joins this to a scratch copy of the fixes' SimCallbacks.lua; no build has it.)
-- [ui3] 2026-12-12, Q3-ui3: what the upgrade chain test has the armies do (cheats on). UI3Struct { army, bp, x, z, upgrade }:
-- a complete structure of the army at x, z, paused; with `upgrade` (a blueprint id) an upgrade order to it is given, which
-- stays in its orders.
do
    local DoCallbackBeforeChainTest = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3Struct' and CheatsEnabled() and type(data) == 'table' then
            local f = CreateUnitHPR(data.bp, data.army, data.x, GetTerrainHeight(data.x, data.z), data.z, 0, 0, 0)
            if f then
                f:SetPaused(true)
                if data.upgrade then IssueUpgrade({ f }, data.upgrade) end
            end
            return
        end
        return DoCallbackBeforeChainTest(name, data, units)
    end
end
