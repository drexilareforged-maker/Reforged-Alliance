-- (ours, 2026-12-26; TODO 72) the lobby's map settings: notes what the map holds; run with -Options 'ReforgedEmptyStarts=none;ReforgedMapReclaim=200;ReforgedMapWrecks=0' and others and compare the notes
ForkThread(function()
    WaitSeconds(3)
    local got, wreck, before = nil, nil, _G.OnSync
    _G.OnSync = function() if Sync.MapSettings72 then got = Sync.MapSettings72 end if Sync.MapSettings72Wreck then wreck = Sync.MapSettings72Wreck end return before() end
    SimCallback({ Func = 'MapSettings72', Args = {} }, false)
    SimCallback({ Func = 'MapSettings72Wreck', Args = { a = GetFocusArmy() } }, false)
    for k = 1, 80 do if got and wreck then break end WaitSeconds(0.25) end
    if not got or not wreck then LOG('TEST FAIL no answer') ExitApplication() return end
    local o = SessionGetScenarioInfo().Options
    LOG(string.format('TEST note: starts=%s reclaim=%s wrecks=%s | mass %d deposits %d hydro %d | rocks %d mass %.0f energy %.0f | wrecks %d mass %.0f | a new wreck %.1f', tostring(o.ReforgedEmptyStarts), tostring(o.ReforgedMapReclaim), tostring(o.ReforgedMapWrecks),
        got.mass, got.deposits, got.hydro, got.rocks, got.rockMass, got.rockEnergy, got.wrecks, got.wreckMass, wreck))
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    LOG('TEST ok   the game runs, tick ' .. GameTick())
    LOG('TEST done: 0 failed') ExitApplication()
end)
