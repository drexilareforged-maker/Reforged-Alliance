-- (ours, 2026-12-29; found with TODO 277) a game of more than 16 armies: armies277_sim.lua judges. Run with: -Map seen18 -Maps <ui/tests/maps>
-- -PlayersFile <ui/tests/maps/seen18/players8.lua> (a scenario of ours that names the game's own Seton's and ten more armies)
ForkThread(function()
    WaitSeconds(2)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Armies277Done then ended = true end return before() end
    SimCallback({ Func = 'Armies277', Args = {} }, false)
    while not ended do WaitFrames(5) end
    WaitSeconds(1) ExitApplication()
end)
