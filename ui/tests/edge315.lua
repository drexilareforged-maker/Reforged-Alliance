-- (ours, 2026-12-31; TODO 315) aircraft that fly along the map's edge, or along the edge of the playable area, past enemy anti-air guns:
-- edge315_sim.lua sets them up, watches and judges. Game option Rect = 1: the playable area is a part of the map.
ForkThread(function()
    WaitSeconds(2)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Edge315Done then ended = true end return before() end
    SimCallback({ Func = 'Edge315', Args = { van = import('/moho64ui/reforged/mode.lua').Vanilla() and true or false } }, false)
    WaitSeconds(0.5)
    SetGameSpeed(10)
    while not ended do WaitSeconds(0.2) end
    ExitApplication()
end)
