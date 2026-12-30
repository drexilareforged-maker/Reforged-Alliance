-- (ours, 2026-12-29; TODO 275) launch orders of the nuke submarines and of the ship xss0302, in a Reforged game and in a Vanilla one.
-- subnuke275_sim.lua judges.
ForkThread(function()
    WaitSeconds(2)
    SetGameSpeed(10)
    SimCallback({ Func = 'SubNuke275', Args = { van = import('/moho64ui/reforged/mode.lua').Vanilla() and true or false } }, false)
    local t = 0
    while t < 200 and not Sync.SubNuke275Done do WaitSeconds(0.1) t = t + 0.1 end
    WaitSeconds(0.5)
    ExitApplication()
end)
