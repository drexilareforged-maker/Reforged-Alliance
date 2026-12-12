-- (builder engine, batch 5; TEST ONLY) The interface's side of the hidden capture runs: the scene (engine5_capture_water.lua: the water one)
-- ('shots': zoomed out over the shelling, PR-06; 'water': placing a floating anti-air tower over the deep water, the
-- camera low, PR-10 / PR-11). The picture is saved by --screenshot at the run's last frame.
local which = 'shots'
ForkThread(function()
    WaitSeconds(5)
    local c = nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.EngineCapture then c = Sync.EngineCapture end
    end
    SimCallback({ Func = 'TestQ3', Args = {} })
    while not c do WaitSeconds(0.2) end
    local cam = GetCamera('WorldCamera')
    if which == 'shots' then
        cam:SnapTo(c.shots, { 0, 1.5, 0 }, 260)
        LOG('TEST note capture: shots at ' .. c.shots[1] .. ', ' .. c.shots[3])
    elseif c.water then
        local w = c.water
        cam:SnapTo({ w[1], w[2], w[3] }, { 0, 0.9, 0 }, 45)
        WaitSeconds(1)
        UISelectionByCategory('ENGINEER', false, false, false, false)
        import('/lua/ui/game/commandmode.lua').StartCommandMode('build', { name = 'ueb0103' })
        local view = import('/lua/ui/game/worldview.lua').viewLeft
        local at = view:Project({ w[1] - 10, w[2], w[3] + 4 })
        moho64ui_MouseMove(at.x, at.y)
        LOG('TEST note capture: water at ' .. w[1] .. ', ' .. w[3])
    end
    while true do WaitSeconds(1) end
end)
