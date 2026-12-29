-- (ours, 2026-12-29; TODO 256 e) planes that go to refuel and repair by themselves on patrols and attack-moves; air256_sim.lua sets the
-- planes up, watches and judges. Game options: Air256 = pad, carrier, full, none, kill, far, all, mixed, lone; Rot = 0..3 (which faction and plane a group has).
ForkThread(function()
    WaitSeconds(2)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Air256Done then ended = true end return before() end
    SimCallback({ Func = 'Air256', Args = { van = import('/moho64ui/reforged/mode.lua').Vanilla() and true or false } }, false)
    WaitSeconds(0.5)
    SetGameSpeed(10)
    while not ended do WaitSeconds(0.2) end
    ExitApplication()
end)
