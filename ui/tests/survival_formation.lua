-- (TODO 228) see survival_formation_sim.lua. A Survival game: options ReforgedSurvival=on, ReforgedSurvivalNests=off, SurvivalStart=12
ForkThread(function()
    WaitSeconds(3)
    ConExecute('WLD_GameSpeed 10')
    SimCallback({ Func = "SurvivalFormation", Args = {} })
end)
