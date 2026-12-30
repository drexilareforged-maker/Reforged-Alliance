-- (ours, 2026-12-29; TODO 277) how many beats until a unit inside the sight radius is known: seen277_sim.lua measures the simulation,
-- this file the interface (the pointer resting on a building of the enemy: the first frame that names it).
ForkThread(function()
    WaitSeconds(2)
    local t, seen, before = nil, nil, _G.OnSync
    local ended = false
    _G.OnSync = function() if Sync.Seen277 then t = Sync.Seen277 end if Sync.Seen277Done then ended = true end return before() end
    SimCallback({ Func = 'Seen277', Args = {} }, false)
    while not t do WaitFrames(1) end
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    GetCamera('WorldCamera'):SnapTo(t.at, nil, 60)
    while not ended do
        local s = view:Project(t.at) moho64ui_MouseMove(s.x, s.y)
        local r = GetRolloverInfo()
        if r and r.blueprintId == 'ueb1101' and not seen then seen = GameTick() LOG('TEST note: the pointer names the building in beat ' .. seen) end
        WaitFrames(1)
    end
    WaitSeconds(1) ExitApplication()
end)
