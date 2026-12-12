-- (TEST ONLY: work/ui3/checks/run_ui3_test.sh joins this to a scratch copy of the fixes' SimCallbacks.lua; no build has it.)
-- [ui3] 2026-12-11, Q3-ui3: what the mass fabricator panel's test has the armies do (cheats on). UI3Fab { army, op, n }:
-- op 'off' switches the production of the army's first n mass fabricators off (op 'on': back on), op 'kill' kills n of them.
do
    local DoCallbackBeforeFabTest = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3Fab' and CheatsEnabled() and type(data) == 'table' then
            if data.op == 'rich' then
                -- the economy rule pauses fabricators when energy is short: keep the army's energy full
                ForkThread(function()
                    while true do
                        ArmyBrains[data.army]:GiveResource('ENERGY', 100000)
                        WaitTicks(2)
                    end
                end)
                return
            end
            local list = ArmyBrains[data.army]:GetListOfUnits(categories.MASSFABRICATION, false) or {}
            local done = 0
            for _, u in list do
                if done >= (data.n or 1) then break end
                if not u.Dead then
                    if data.op == 'kill' then u:Kill(u, 'Normal', 0)
                    elseif data.op == 'fstate' then u.ReforgedFabState = data.state
                    else u:SetScriptBit('RULEUTC_ProductionToggle', data.op == 'off') end
                    done = done + 1
                end
            end
            return
        end
        return DoCallbackBeforeFabTest(name, data, units)
    end
end
