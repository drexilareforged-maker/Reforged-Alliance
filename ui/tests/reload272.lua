-- (ours, 2026-12-29; TODO 272) The Options' Reload Bars: how many bars the renderer has listed (the life bars off, so only bars of work),
-- of 28 own units and 28 enemy ones held at half their firing cycle. When pointed at: none but the selected ones'. Always: 23 (artillery
-- and missile launchers; not the two sniper bots, the satellite and the two Seraphim ships that launch every 2 s), 323 with 300 guns more,
-- none for the enemy's; in a Vanilla game never. P272: the pictures' path and first part. Needs the program with remaster_reload_bars.
ForkThread(function()
    local failed = 0
    local function check(what, got, want)
        if got == want then LOG('TEST ok   ' .. what .. ': ' .. tostring(got)) else failed = failed + 1 LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want)) end
    end
    WaitSeconds(4)
    local o = SessionGetScenarioInfo().Options
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local LO = import('/moho64ui/reforged/lookopts.lua')
    local R = import('/moho64ui/reforged/locru.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local function bars() return moho64ui_DeviceState().world.barsListed end
    local function put(v) Prefs.SetOption('reforged_reload_bars', v) LO.Apply() WaitSeconds(0.5) end
    local function picture(name) if o.P272 then moho64ui_CaptureForTests(o.P272 .. '_' .. name .. '.png') WaitSeconds(0.7) end end
    local row
    for _, it in import('/lua/options/options.lua').options.ui.items do if it.key == 'reforged_reload_bars' then row = it end end
    check('the row is offered', row ~= nil, not vanilla)
    if row then
        check('default: when pointed at', row.default, 0)
        local texts = { row.title, row.tip, row.custom.states[1].text, row.custom.states[2].text }
        R.Config.language = 'ru'
        for i, t in texts do check('Russian text ' .. i, string.find(R.Text(t) or '', '[\208\209]') ~= nil, true) end
        R.Config.language = 'en'
    end
    check('off at the start', moho64ui_Looks().reloadBars, false)
    ConExecute('UI_RenderUnitBars false')
    local home = GetArmyAvatars()[1]:GetPosition()
    local w, h = SessionGetScenarioInfo().size[1], SessionGetScenarioInfo().size[2]
    local x, z = home[1] + (home[1] < w / 2 and 60 or -60), home[3] + (home[3] < h / 2 and 60 or -60)
    SimCallback({ Func = 'Reload272', Args = { what = 'make', x = x, z = z } })
    GetCamera('WorldCamera'):SnapTo({ x, home[2], z + 30 }, { 3.14159, 1.4, 0 }, 190)
    SelectUnits(nil) WaitSeconds(2)
    check('when pointed at: no bars', bars(), 0) picture('pointed')
    UISelectionByCategory('ARTILLERY EXPERIMENTAL', false, false, false, false) WaitSeconds(1)
    local n = table.getn(GetSelectedUnits() or {})
    check('a gun selected', n > 0, true)
    check('when pointed at: the selected ones', bars(), n)
    SelectUnits(nil) WaitSeconds(0.5)
    put(1)
    check('always', bars(), vanilla and 0 or 23) picture('always')
    SimCallback({ Func = 'Reload272', Args = { what = 'mass', x = x, z = z } }) WaitSeconds(1.5)
    check('always, 300 guns more', bars(), vanilla and 0 or 323) picture('mass')
    put(0)
    check('when pointed at again', bars(), 0)
    -- a gun that really fires
    put(1)
    SimCallback({ Func = 'Reload272', Args = { what = 'fire', x = x, z = z } })
    GetCamera('WorldCamera'):SnapTo({ x, home[2], z }, { 3.14159, 1.2, 0 }, 40)
    local seen, none = 0, 0
    for i = 1, 120 do WaitSeconds(0.25) if bars() == 1 then seen = seen + 1 if seen == 12 then picture('firing') end else none = none + 1 end end
    LOG('TEST note: the firing gun: a bar at ' .. seen .. ' looks, none at ' .. none)
    check('the firing gun shows its reload', seen > 10, not vanilla)
    WaitSeconds(14)
    check('no bar once it has stopped firing and reloaded', bars(), 0)
    Prefs.SetOption('reforged_reload_bars', 0)
    LOG('TEST done: ' .. failed .. ' failed')
end)
