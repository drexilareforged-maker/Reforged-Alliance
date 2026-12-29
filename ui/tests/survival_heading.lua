-- (TODO 228) see survival_heading_sim.lua. A plain game on a map with open water (SCMP_009, Seton's Clutch), with a window
ForkThread(function()
    WaitSeconds(3)
    ConExecute('WLD_GameSpeed 10')
    SimCallback({ Func = "SurvivalHeading", Args = {} })
end)
