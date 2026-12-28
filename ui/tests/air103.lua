ForkThread(function()
    WaitSeconds(5)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local got
    local old = OnSync
    function OnSync() old() if Sync.A103 then got = Sync.A103 end end
    local function sim(what) SimCallback({ Func = 'A103', Args = { what = what } }, false) end
    sim('rig') WaitSeconds(10)
    local function round(tag)
        got = nil sim('say') while not got do WaitFrames(1) end
        for _, u in got do
            if u.blip then
                GetCamera('WorldCamera'):SnapTo({ u[1], u[2], u[3] }, nil, 60)
                WaitSeconds(0.6)
                got = nil sim('say') while not got do WaitFrames(1) end
                for _, v in got do if v.bp == u.bp then u = v end end
                local p = view:Project({ u[1], u[2], u[3] })
                moho64ui_MouseMove(view.Left() + p.x + 2, view.Top() + p.y)
                WaitSeconds(0.4)
                local info = GetRolloverInfo()
                LOG(string.format('TEST note: %s %s info %s seen %s up %.1f mouse %d %d', tag, u.bp, tostring(info and info.blueprintId), tostring(u.seen), u.up, view.Left() + p.x + 2, view.Top() + p.y))
                moho64ui_CaptureForTests('air103-' .. tag .. '-' .. u.bp .. '.png')
                WaitSeconds(0.4)
            else LOG('TEST note: ' .. tag .. ' ' .. u.bp .. ' no blip') end
        end
    end
    round('radar')
    sim('eye') WaitSeconds(3) round('seen')
    LOG('TEST done: 0 failed')
end)
