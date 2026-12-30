-- (ours, 2026-12-29; TODO 255) several launch orders in a row, given with Shift by real clicks in the launch mode: what a launcher
-- does with the second and third place. In a Reforged game and in a Vanilla one. nukequeue255_sim.lua judges.
ForkThread(function()
    WaitSeconds(3)
    local CM = import('/lua/ui/game/commandmode.lua')
    local van = import('/moho64ui/reforged/mode.lua').Vanilla() and true or false
    local ids, stage, failed, before = nil, nil, 0, _G.OnSync
    _G.OnSync = function() if Sync.NQ255 then ids = Sync.NQ255 end if Sync.NQ255Stage then stage = Sync.NQ255Stage end return before() end
    local function Check(what, ok, got) if not ok then failed = failed + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
    -- one step in the simulation, to its end
    local function Sim(what, more)
        stage = nil
        SimCallback({ Func = 'NQ255', Args = { what = what, more = more, van = van } }, false)
        local t = 0 while stage ~= what and t < 240 do WaitSeconds(0.1) t = t + 0.1 end
        if stage ~= what then Check('step ' .. what .. ' ends', false, 'no answer') end
    end
    LOG('TEST note: vanilla ' .. tostring(van))
    Sim('make')
    if not ids then LOG('TEST done: no launchers') WaitSeconds(0.5) ExitApplication() return end
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    GetCamera('WorldCamera'):SnapTo(ids.at[2], nil, 170) WaitSeconds(0.8)
    local function shift(down) if down then moho64ui_Key(306, 'Shift', 'down') else moho64ui_Key(306, '', 'up') end WaitSeconds(0.3) end
    -- (a Vanilla game's interface has no GetUnitById of ours: the units are found by a selection)
    local function pick(list)
        local want, u = {}, {}
        for _, id in list do want[tostring(id)] = true end
        UISelectionByCategory('SILO', false, false, false, false)
        for _, x in GetSelectedUnits() or {} do if want[tostring(x:GetEntityId())] then table.insert(u, x) end end
        if table.getn(u) ~= table.getn(list) then Check('the launchers are found', false, table.getn(u) .. ' of ' .. table.getn(list)) end
        SelectUnits(u) WaitSeconds(0.3)
    end
    local function mode() return CM.GetCommandMode()[1] and 'on' or 'off' end
    -- Shift held, the launch mode, a click on each of the three places, Shift let go
    local function clicks(list, name)
        pick(list) shift(true)
        CM.StartCommandMode('order', { name = 'RULEUCC_' .. name }) WaitSeconds(0.2)
        local held = ''
        for i = 1, 3 do
            local s = view:Project(ids.at[i])
            moho64ui_MouseMove(s.x, s.y) WaitSeconds(0.2)
            moho64ui_MouseButton('Left', true, s.x, s.y, 'Shift') moho64ui_MouseButton('Left', false, s.x, s.y, 'Shift') WaitSeconds(0.3)
            held = held .. mode() .. ' '
        end
        shift(false)
        Check(name .. ': the launch mode stays while Shift is held and ends with it', held == 'on on on ' and mode() == 'off', held .. 'then ' .. mode())
        -- the player's next plain click on the map is no launch: it must not take the three orders away
        local s = view:Project({ ids.at[2][1] + 12, ids.at[2][2], ids.at[2][3] + 12 })
        moho64ui_MouseMove(s.x, s.y) WaitSeconds(0.2)
        moho64ui_MouseButton('Left', true, s.x, s.y, '') moho64ui_MouseButton('Left', false, s.x, s.y, '') WaitSeconds(0.3)
        if CM.GetCommandMode()[1] then CM.EndCommandMode(true) end
        WaitSeconds(0.5)
    end
    local function both() clicks(ids.nuke, 'Nuke') clicks(ids.tml, 'Tactical') end
    both() Sim('kept')
    SetGameSpeed(10)
    for i = 1, 3 do Sim('one', i) end                      -- a missile at a time: each to the next place
    SetGameSpeed(0) Sim('store') both() SetGameSpeed(10) Sim('all')            -- three in store: one to each place
    SetGameSpeed(0) both() pick(ids.nuke) IssueCommand('UNITCOMMAND_Stop') pick(ids.tml) IssueCommand('UNITCOMMAND_Stop') WaitSeconds(0.5)
    SetGameSpeed(10) Sim('stopped')
    SetGameSpeed(0) both() SetGameSpeed(10) Sim('auto')    -- the launchers build their missiles by themselves
    SetGameSpeed(0) Sim('site') Sim('sitekept') SetGameSpeed(10) Sim('sitedone')
    Sim('done')
    LOG('TEST done: ' .. failed .. ' failed on the interface side')
    WaitSeconds(0.5) ExitApplication()
end)
