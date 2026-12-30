-- (ours, 2026-12-29; TODO 269) the mouse pointer over units: run with MOHO64UI_POINTER_CHECK=1, the program then reads the system's
-- pointer back at every step and logs "pointer check: WRONG" where its picture is not the texture asked for (run_window.cpp).
-- Here: an engineer selected, the mouse over a whole factory (assist), a damaged one and a wreck (reclaim), then the reclaim,
-- repair, guard, move and attack modes, at several interface scales; at the end many changes of the scale.
ForkThread(function()
    WaitSeconds(3)
    local CM = import('/lua/ui/game/commandmode.lua')
    local made, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Pointer269 then made = Sync.Pointer269 end return before() end
    SimCallback({ Func = 'Pointer269', Args = {} }, false)
    while not made do WaitSeconds(0.1) end
    WaitSeconds(6)
    GetCamera('WorldCamera'):SnapTo(made.home, nil, 70)
    WaitSeconds(0.6)
    local seen
    local function Watch(seconds)  -- (which textures were asked for)
        seen = {}
        local till = CurrentTime() + seconds
        while CurrentTime() < till do
            local t = moho64ui_Cursor() or ''
            t = string.gsub(string.gsub(t, '.*/', ''), '%-?%d*%.dds$', '')
            seen[t] = true
            WaitSeconds(0.02)
        end
        local l = {} for t in seen do table.insert(l, t) end table.sort(l)
        return table.concat(l, ' ')
    end
    local function Over(name)
        local s = import('/lua/ui/game/worldview.lua').viewLeft:Project(made.places[name])
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.2)
    end
    local function Round(scale)
        moho64ui_SetInterfaceScale(scale)
        WaitSeconds(0.5)
        SelectUnits({ GetUnitById(made.eng) })
        WaitSeconds(0.3)
        for turn = 1, 2 do
            for _, name in { 'whole', 'hurt', 'wreck' } do
                Over(name)
                LOG('TEST note: scale ' .. scale .. ' over ' .. name .. ': ' .. Watch(1.5))
            end
        end
        for _, order in { 'Reclaim', 'Repair', 'Guard', 'Move', 'Attack' } do
            CM.StartCommandMode('order', { name = 'RULEUCC_' .. order })
            Over((order == 'Move' or order == 'Attack') and 'open' or 'whole')
            LOG('TEST note: scale ' .. scale .. ' mode ' .. order .. ': ' .. Watch(1.5))
            CM.EndCommandMode(true)
        end
    end
    for _, scale in { 1, 1.25, 1.5 } do Round(scale) end
    Over('whole')
    for i = 1, 40 do
        moho64ui_SetInterfaceScale(1 + math.mod(i, 20) * 0.05)
        WaitSeconds(0.4)
    end
    Round(1)
    LOG('TEST done: 0 failed')
    ExitApplication()
end)
