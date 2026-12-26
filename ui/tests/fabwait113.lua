-- (ours, 2026-12-26; TODO 113) a fabricator switched off for want of energy says so in its panel, and no more once it works
ForkThread(function()
    WaitSeconds(4)
    local failed, ids, before = 0, nil, _G.OnSync
    local function check(what, ok) if not ok then failed = failed + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what) end
    _G.OnSync = function() if Sync.Fab113 then ids = Sync.Fab113 end return before() end
    local a = GetFocusArmy()
    import('/lua/user/prefs.lua').SetOption('reforged_single_unit_info', 1)
    SimCallback({ Func = 'Fab113', Args = { a = a, op = 'rich' } }, false)
    SimCallback({ Func = 'Fab113', Args = { a = a, op = 'make' } }, false)
    while not ids do WaitSeconds(0.1) end
    local view = import('/lua/ui/game/unitview.lua')
    local function said()
        local n, text = 0, nil
        for _, id in ids do
            local u = GetUnitById(id)
            SelectUnits({ u }) WaitSeconds(0.4)
            local c = view.controls
            local t = not c.actionText:IsHidden() and c.actionText:GetText() or ''
            if string.find(t, 'Low power', 1, true) then n = n + 1 end
            text = t
            local d = UnitData[id]
            LOG('TEST note ' .. id .. ' waiting ' .. tostring(d and d.ReforgedFabWaiting) .. ' energy ' .. tostring(GetEconomyTotals().stored.ENERGY) .. ' text "' .. t .. '" focus ' .. repr(d))
        end
        return n, text
    end
    WaitSeconds(3)
    local n, t = said() check('with energy none waits (' .. n .. ', "' .. t .. '")', n == 0)
    SimCallback({ Func = 'Fab113', Args = { a = a, op = 'poor' } }, false) WaitSeconds(3)
    n, t = said() check('without energy all three say so (' .. n .. ', "' .. t .. '")', n == 3)
    moho64ui_CaptureForTests("D:/sc64-build/round97/shots93/fab113.png") WaitSeconds(0.3)
    SimCallback({ Func = 'Fab113', Args = { a = a, op = 'rich' } }, false) WaitSeconds(3)
    n, t = said() check('with energy again none (' .. n .. ', "' .. t .. '")', n == 0)
    LOG('TEST done: ' .. failed .. ' failed') ExitApplication()
end)
