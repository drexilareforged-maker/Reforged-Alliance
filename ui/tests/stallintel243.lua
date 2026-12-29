-- (ours, 2026-12-29; TODO 243) units with intel finished while the army has no energy: stallintel243_sim.lua judges
ForkThread(function()
    WaitSeconds(3)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Stall243Done then ended = true end return before() end
    SimCallback({ Func = 'Stall243', Args = {} }, false)
    while not ended do WaitSeconds(0.2) end
    ExitApplication()
end)
