ForkThread(function()
    WaitSeconds(5)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local N = SessionGetScenarioInfo().Options.SName or 'sel103'
    local got
    local old = OnSync
    function OnSync() old() if Sync.S103 then got = Sync.S103 end end
    local function say(what) got = nil SimCallback({ Func = 'S103', Args = { what = what } }, false) while not got do WaitFrames(1) end return got end
    say('rig') WaitSeconds(14)
    moho64ui_MouseMove(5, 450)
    for _, look in { 'modern', 'original' } do
        ConExecute('remaster_look ' .. look) WaitSeconds(2)
        for _, u in say('say') do
            local mine = GetUnitById(u.id)
            SelectUnits({ mine })
            local far = u.bp == 'uaa0310' and 170 or u.bp == 'ura0401' and 90 or 50
            GetCamera('WorldCamera'):SnapTo({ u[1], u[2], u[3] }, nil, far)
            WaitSeconds(0.3)
            for k = 1, 12 do GetCamera('WorldCamera'):SnapTo(mine:GetPosition(), nil, far) WaitFrames(1) end
            local p = view:Project(mine:GetPosition())
            LOG(string.format('TEST note: %s %s up %.1f at %d %d', look, u.bp, u.up, view.Left() + p.x, view.Top() + p.y))
            moho64ui_CaptureForTests(N .. '-' .. look .. '-' .. u.bp .. '.png')
            for k = 1, 4 do GetCamera('WorldCamera'):SnapTo(mine:GetPosition(), nil, far) WaitFrames(1) end
        end
    end
    LOG('TEST done: 0 failed')
end)
