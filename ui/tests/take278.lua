-- (ours, 2026-12-29; TODO 278) reclaim and capture of an enemy's unit on the move; take278_sim.lua judges
ForkThread(function()
    WaitSeconds(2)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Take278Done then ended = true end return before() end
    SimCallback({ Func = 'Take278', Args = {} }, false)
    local t = nil
    local own = _G.OnSync _G.OnSync = function() if Sync.Take278 then t = Sync.Take278 end return own() end
    while not t do WaitFrames(1) end
    -- the player's own way: the engineer selected, the reclaim order chosen, a click on the moving enemy
    local view, cm = import('/lua/ui/game/worldview.lua').viewLeft, import('/lua/ui/game/commandmode.lua')
    local e, u = GetUnitById(t.e), GetUnitById(t.t)
    GetCamera('WorldCamera'):SnapTo(e:GetPosition(), nil, 40) WaitSeconds(1)
    for try = 1, 6 do
        SelectUnits({ e }) WaitFrames(2) cm.StartCommandMode('order', { name = 'RULEUCC_Reclaim' }) WaitFrames(2)
        local s = view:Project(u:GetPosition()) moho64ui_MouseMove(s.x, s.y) WaitFrames(2)
        s = view:Project(u:GetPosition()) moho64ui_MouseButton('Left', true, s.x, s.y) moho64ui_MouseButton('Left', false, s.x, s.y) WaitSeconds(0.4)
        local q = e:GetCommandQueue() LOG('TEST note: click ' .. try .. ', the engineer has the order ' .. tostring(q and q[1] and q[1].type))
        if q and q[1] then break end
    end
    cm.EndCommandMode(true)
    while not ended do WaitFrames(5) end
    WaitSeconds(1) ExitApplication()
end)
