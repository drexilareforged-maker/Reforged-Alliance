-- The selection tolerance switched off (Q3-ui2, 2026-12-11; ui.md F-ui-029 edge case of F-ui-045: "hard move and launch
-- ignore mode turn the tolerance off while they are active"). The engine's ui_SelectTolerance is 10 in a game's play; while
-- hard move is on it is below 0 (a click picks no unit), and back at 10 when hard move is off; the same while the
-- tactical or strategic missile launch mode is on with the option "Launch commands ignore units" on Always, but not on
-- Never; a click on the commander selects it before and after, and not while hard move is on. A Vanilla game keeps the
-- engine's 10 in the launch mode. Run as the game of tools/reforged_tests.ps1 (three armies, cheats on), once as it is and
-- once with ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is
-- "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function conVar(name)
    for _, v in moho64ui_ConsoleNames and moho64ui_ConsoleNames() or {} do
        if string.lower(v.name) == string.lower(name) then return tonumber(v.value) end
    end
    return nil
end

ForkThread(function()
    WaitSeconds(6)
    local UK = import('/moho64ui/reforged/unitkeys.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cam = GetCamera('WorldCamera')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local function selected() local l = GetSelectedUnits(); return l and l[1] or nil end
    local function clickCommander(keep)
        if not keep then SelectUnits(nil) end
        cam:SnapTo(home, nil, 70)
        WaitSeconds(0.6)
        local s = view:Project(home)
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.2)
        moho64ui_MouseButton("Left", true, s.x, s.y)
        moho64ui_MouseButton("Left", false, s.x, s.y)
        WaitSeconds(0.4)
        local u = selected()
        return u ~= nil and u:GetEntityId() == cdr:GetEntityId()
    end

    check("the tolerance in play is 10", conVar('ui_SelectTolerance'), 10)
    check("a click on the commander selects it", clickCommander(), true)

    -- launch mode, with the option on Always (the default)
    CM.StartCommandMode('order', { name = 'RULEUCC_Tactical' })
    WaitSeconds(0.3)
    if vanilla then
        check("Vanilla: the launch mode leaves the tolerance at 10", conVar('ui_SelectTolerance'), 10)
        CM.EndCommandMode(true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the tactical launch mode (Always): the tolerance is off", conVar('ui_SelectTolerance') ~= nil and conVar('ui_SelectTolerance') < 0, true)
    CM.EndCommandMode(true)
    WaitSeconds(0.3)
    check("the mode over: back at 10", conVar('ui_SelectTolerance'), 10)
    CM.StartCommandMode('order', { name = 'RULEUCC_Nuke' })
    WaitSeconds(0.3)
    check("the strategic launch mode (Always): the tolerance is off", conVar('ui_SelectTolerance') ~= nil and conVar('ui_SelectTolerance') < 0, true)
    CM.EndCommandMode(true)
    WaitSeconds(0.3)
    Prefs.SetOption('reforged_launch_ignore_units', 3)
    CM.StartCommandMode('order', { name = 'RULEUCC_Tactical' })
    WaitSeconds(0.3)
    check("the launch mode with the option on Never: the tolerance stays 10", conVar('ui_SelectTolerance'), 10)
    CM.EndCommandMode(true)
    Prefs.SetOption('reforged_launch_ignore_units', 0)
    CM.StartCommandMode('order', { name = 'RULEUCC_Reclaim' })
    WaitSeconds(0.3)
    check("another order mode (reclaim): the reclaim row's 10", conVar('ui_SelectTolerance'), 10)
    CM.EndCommandMode(true)
    WaitSeconds(0.3)

    -- hard move
    SelectUnits({ cdr })
    WaitSeconds(0.3)
    UK.Run('reforged_hard_move')
    WaitSeconds(0.3)
    check("hard move on", UK.IsHardMove(), true)
    check("hard move: the tolerance is off", conVar('ui_SelectTolerance') ~= nil and conVar('ui_SelectTolerance') < 0, true)
    clickCommander(true)
    check("hard move: a click on the commander picks nothing (the selection is let go)", selected() == nil, true)
    SelectUnits({ cdr })
    WaitSeconds(0.3)
    check("with hard move already ended by the empty selection it is off", UK.IsHardMove(), false)
    UK.Run('reforged_hard_move')
    WaitSeconds(0.3)
    UK.Run('reforged_hard_move')
    WaitSeconds(0.3)
    check("hard move off", UK.IsHardMove(), false)
    check("hard move off: the tolerance is 10 again", conVar('ui_SelectTolerance'), 10)
    check("and a click on the commander selects it again", clickCommander(), true)
    -- an empty selection ends hard move, and the tolerance with it
    SelectUnits({ cdr })
    WaitSeconds(0.3)
    UK.Run('reforged_hard_move')
    WaitSeconds(0.3)
    SelectUnits(nil)
    WaitSeconds(1.2)
    check("an empty selection: hard move off", UK.IsHardMove(), false)
    check("and the tolerance 10 again", conVar('ui_SelectTolerance'), 10)
    LOG("TEST done: " .. failed .. " failed")
end)
