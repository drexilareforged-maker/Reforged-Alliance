-- (ours, 2026-12-29; TODO 249) several enemy nukes at once against one or two anti-nukes: antimany249_sim.lua judges
ForkThread(function()
    WaitSeconds(3)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.AntiMany249Done then ended = true end return before() end
    LOG('TEST note: vanilla ' .. tostring(import('/moho64ui/reforged/mode.lua').Vanilla()))
    ConExecute('wld_GameSpeed 10')
    SimCallback({ Func = 'AntiMany249', Args = {} }, false)
    while not ended do WaitSeconds(0.2) end
    ExitApplication()
end)
