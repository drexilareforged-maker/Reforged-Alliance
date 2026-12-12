-- (TEST ONLY: work/ui3/checks/run_test_ui3.ps1 -SimTest nuke_sim.lua joins this to a scratch copy of the fixes'
-- SimCallbacks.lua; no build has it.) [ui3] 2026-12-11, Q3-ui3: what the nuke marker test has the armies do (cheats on).
--   UI3Nuke { army, tx, tz, key }   a nuke launcher of the army near its start, one missile in its silo, and the order to
--                              launch it at (tx, tz); Sync.UI3Nuke[key] = true once the missile has left the silo
do
    local DoCallbackBeforeNukeTest = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3Nuke' and CheatsEnabled() and type(data) == 'table' then
            local brain = ArmyBrains[data.army]
            local sx, sz = brain:GetArmyStartPos()
            local x, z = sx + 14 + 6 * (brain.UI3Nukes or 0), sz + 14
            brain.UI3Nukes = (brain.UI3Nukes or 0) + 1
            local u = CreateUnitHPR('ueb2305', data.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            if u then
                u:GiveNukeSiloAmmo(1)
                IssueNuke({ u }, { data.tx, GetTerrainHeight(data.tx, data.tz), data.tz })
                ForkThread(function()
                    while not u:BeenDestroyed() and u:GetNukeSiloAmmoCount() > 0 do WaitTicks(2) end
                    if data.key then
                        if not Sync.UI3Nuke then Sync.UI3Nuke = {} end
                        Sync.UI3Nuke[data.key] = true
                    end
                end)
            end
            return
        end
        return DoCallbackBeforeNukeTest(name, data, units)
    end
end
