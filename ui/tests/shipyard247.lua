-- (ours, 2026-12-29; TODO 247) shipyards whose unfinished ship is shot again and again: shipyard247_sim.lua measures
ForkThread(function()
    WaitSeconds(3)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Yard247Done then ended = true end return before() end
    LOG('TEST note: vanilla ' .. tostring(import('/moho64ui/reforged/mode.lua').Vanilla()))
    SimCallback({ Func = 'Yard247', Args = {} }, false)
    while not ended do WaitSeconds(0.2) end
    ExitApplication()
end)
