-- (TEST ONLY: work/ui3/checks/run_ui3_test.sh joins this to a scratch copy of the fixes' SimCallbacks.lua; no build has it.)
-- [ui3] 2026-12-11, Q3-ui3: what the team kill test has the armies do (cheats on). UI3TeamKill { victim, killer, x, z }: a commander
-- of the army `victim` and a tank of the army `killer` a few metres off, and the tank is made the killer of the commander.
do
    local DoCallbackBeforeTeamKillTest = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3TeamKill' and CheatsEnabled() and type(data) == 'table' then
            ForkThread(function()
                local y = GetTerrainHeight(data.x, data.z)
                local cdr = CreateUnitHPR('uel0001', data.victim, data.x, y, data.z, 0, 0, 0)
                local tank = CreateUnitHPR('uel0201', data.killer, data.x + 4, GetTerrainHeight(data.x + 4, data.z), data.z, 0, 0, 0)
                WaitTicks(5)
                if cdr and tank and not cdr.Dead then cdr:Kill(tank, 'Normal', 0) end
            end)
            return
        end
        return DoCallbackBeforeTeamKillTest(name, data, units)
    end
end
