-- (TEST ONLY: work/ui3/checks/run_ui3_test.sh joins this to a scratch copy of the fixes' SimCallbacks.lua; no build has it.)
-- [ui3] 2026-12-12, Q3-ui3: what the AI chat test has the armies do (cheats on). UI3AIChat { what, army }: 'lost' switches the AI
-- army off (its brain's OnDefeat); 'took' has the army taken over by an AI as when its player leaves (the lobby option
-- SC64AITakeover 'on', the brain's AbandonedByPlayer).
do
    local DoCallbackBeforeAIChatTest = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3AIChat' and CheatsEnabled() and type(data) == 'table' then
            local brain = ArmyBrains[data.army]
            if data.what == 'lost' and brain then
                brain:OnDefeat()
            elseif data.what == 'took' and brain then
                ScenarioInfo.Options.SC64AITakeover = 'on'
                brain:AbandonedByPlayer()
            end
            return
        end
        return DoCallbackBeforeAIChatTest(name, data, units)
    end
end
