

-- (TEST ONLY: work/ui3/checks/run_test_ui3.ps1 -SimTest score_sync_sim.lua joins this to a scratch copy of the fixes'
-- SimCallbacks.lua; no build has it.) [ui3] 2026-12-11, Q3-ui3: UI3GameOver marks the game over as victory.lua does
-- when it is decided (its gameOver), without ending it, so a test sees what the score sync tells then.
do
    local DoCallbackBeforeGameOver = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3GameOver' and CheatsEnabled() then
            import('/lua/victory.lua').gameOver = true
            return
        end
        return DoCallbackBeforeGameOver(name, data, units)
    end
end
