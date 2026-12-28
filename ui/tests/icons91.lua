-- (ours, 2026-12-26; TODO 91) the symbols' names in both the interface's and the drawn units' blueprints, and a picture
ForkThread(function()
    WaitSeconds(3)
    local bad, vanilla = 0, SessionGetScenarioInfo().Options.ReforgedMode == 'vanilla'
    local function check(what, ok, more) if not ok then bad = bad + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. (more and (': ' .. more) or '')) end
    local ids = { 'uel0303', 'xel0305', 'url0303', 'xrl0305', 'xsl0303', 'ueb1101', 'ueb1105', 'ueb1103', 'ueb1106', 'uab1105', 'xes0102', 'ues0201', 'uas0201', 'urs0201', 'xss0201' }
    local want = { xel0305 = 'icon_bot3_reforged_percival', xrl0305 = 'icon_bot3_reforged_brick', ues0201 = 'icon_ship2_directfire', uas0201 = 'icon_ship2_directfire', urs0201 = 'icon_ship2_directfire', xss0201 = 'icon_ship2_directfire',
        ueb1105 = 'icon_structure_energy', uab1105 = 'icon_structure_energy', urb1105 = 'icon_structure_energy', xsb1105 = 'icon_structure_energy', ueb1106 = 'icon_structure_mass', uab1106 = 'icon_structure_mass', urb1106 = 'icon_structure_mass', xsb1106 = 'icon_structure_mass' }
    local n, all = 0, 0
    for id, name in want do all = all + 1 if string.lower(__blueprints[id].StrategicIconName) == name then n = n + 1 end end
    check('the new symbols are there in Reforged only', n == (vanilla and 0 or all), n .. ' of ' .. all)
    check('the Cooper keeps its own', string.lower(__blueprints.xes0102.StrategicIconName) == 'icon_ship2_antinavy')
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Icons91 then got = Sync.Icons91 end return before() end
    SimCallback({ Func = 'Icons91', Args = { a = GetFocusArmy(), ids = ids } }, false)
    for k = 1, 60 do if got then break end WaitSeconds(0.25) end
    check('the units are made', got and true or false)
    if got then
        GetCamera('WorldCamera'):SnapTo({ got[1] - 4, got[2], got[3] - 16 }, nil, 260)
        WaitSeconds(1.5)
        moho64ui_CaptureForTests('D:/sc64-build/round103/out/pic/icons91-' .. (vanilla and 'v' or 'r') .. '.png') WaitSeconds(1)
    end
    LOG('TEST done: ' .. bad .. ' failed') ExitApplication()
end)
