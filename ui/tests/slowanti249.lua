-- (ours, 2026-12-29; TODO 249) two speeds of anti-nuke after one nuke: slowanti249_sim.lua judges
ForkThread(function()
    WaitSeconds(3)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Slow249 then ended = true end return before() end
    LOG('TEST note: vanilla ' .. tostring(import('/moho64ui/reforged/mode.lua').Vanilla()))
    ConExecute('wld_GameSpeed 10')
    SimCallback({ Func = 'Slow249', Args = {} }, false)
    while not ended do WaitSeconds(0.2) end
    ExitApplication()
end)
