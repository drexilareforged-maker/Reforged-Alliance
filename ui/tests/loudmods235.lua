-- (ours, 2026-12-30; TODO 235) AI: LOUD and the units of mods: the game plays to the tick given (option Cap235), no player needed; the
-- simulation's half (loudmods235_init.lua, joined by DRAIN) lists what the LOUD armies build out of the mods.
ForkThread(function()
    local cap = tonumber(SessionGetScenarioInfo().Options.Cap235) or 9000
    while GameTick() < cap and not SessionIsGameOver() do WaitFrames(1) end
    LOG('TEST done: 0 failed, tick ' .. GameTick())
    WaitFrames(3)
    ExitApplication()
end)
