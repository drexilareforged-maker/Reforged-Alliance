-- (ours, 2026-12-29; TODO 119's rest) a launch click on an EMPTY silo is kept until the missile is there, as in the original; run in
-- a Reforged game and in a Vanilla one (there the order is given as the game's own click gives it). emptysilo119_sim.lua judges.
ForkThread(function()
    WaitSeconds(3)
    local L, CM = import('/moho64ui/reforged/launch.lua'), import('/lua/ui/game/commandmode.lua')
    local van = import('/moho64ui/reforged/mode.lua').Vanilla()
    local ids, ended, before = nil, false, _G.OnSync
    _G.OnSync = function() if Sync.Empty119 then ids = Sync.Empty119 end if Sync.Empty119Done then ended = true end return before() end
    local function Sim(what) SimCallback({ Func = 'Empty119', Args = { what = what, van = van and true or false } }, false) WaitSeconds(0.4) end
    LOG('TEST note: vanilla ' .. tostring(van))
    Sim('make') while not ids do WaitSeconds(0.1) end
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    GetCamera('WorldCamera'):SnapTo(ids.at, nil, 60) WaitSeconds(0.6)
    -- the click of the launch mode at the ground point (with the units selected)
    local function click(list, kind, shift)
        if van then return Sim('van' .. kind) end
        local u = {} for _, id in list do table.insert(u, GetUnitById(id)) end
        SelectUnits(u) WaitSeconds(0.3)
        CM.StartCommandMode('order', { name = kind == 'Nuke' and 'RULEUCC_Nuke' or 'RULEUCC_Tactical' }) WaitSeconds(0.2)
        local s = view:Project(ids.at) moho64ui_MouseMove(s.x, s.y) WaitSeconds(0.2)
        local took = L.LeftPress(view, { Type = 'ButtonPress', Modifiers = { Left = true, Shift = shift } })
        CM.EndCommandMode(true) SelectUnits(nil)
        LOG('TEST note: ' .. kind .. ' click taken ' .. tostring(took))
        WaitSeconds(0.4)
    end
    click(ids.tml, 'Tactical') click(ids.nuke, 'Nuke') WaitSeconds(6) Sim('kept')
    if not van then click(ids.tml, 'Tactical') WaitSeconds(1) Sim('one') click(ids.tml, 'Tactical', true) WaitSeconds(1) Sim('two') end
    Sim('arm') WaitSeconds(60) Sim('left')
    -- (TODO 119 itself: a second and a third order to a launcher that has launched and is idle again)
    if not van then for i = 1, 2 do Sim('arm') click(ids.tml, 'Tactical') click(ids.nuke, 'Nuke') WaitSeconds(60) Sim('again') end end
    -- a missile under way is not lost by a click
    Sim('build') WaitSeconds(12) Sim('under') click(ids.tml, 'Tactical') click(ids.nuke, 'Nuke') WaitSeconds(1) Sim('still')
    Sim('done') local t = 0 while not ended and t < 20 do WaitSeconds(0.2) t = t + 0.2 end
    ExitApplication()
end)
