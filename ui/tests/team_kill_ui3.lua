-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-155) The Team kill window (/moho64ui/reforged/teamkill.lua, told by our fixes' sim/Unit.lua). Run by
-- work/ui3/checks/run_ui3_test.sh with the sim helper team_kill_sim.lua (Seton's Clutch, three armies: the player, an ally, an
-- enemy): the ally's tank kills the player's second commander: the window opens, Report is held back for 10 seconds
-- (the label counts down), Forgive closes it; again, after the wait Report goes to the admins as a report on the ally (an
-- online game's GpgNetSend stood in for) and closes it; an enemy kill makes nothing; a kill of the ally's commander by the
-- player makes a line of text and no window. With ReforgedMode = 'vanilla': nothing is told.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local cdr = GetArmyAvatars()[1]
    local p = cdr:GetPosition()
    local army = GetFocusArmy()
    local T = import('/moho64ui/reforged/teamkill.lua')
    local function Kill(victim, killer, dz)
        SimCallback({ Func = 'UI3TeamKill', Args = { victim = victim, killer = killer, x = p[1] + 30, z = p[3] + dz } }, false)
    end
    -- an enemy kills the player's commander: not a team kill
    Kill(army, 3, 10)
    WaitSeconds(4)
    check("an enemy's kill makes no team kill", T.State.kills, 0)
    if vanilla then
        Kill(army, 2, 20)
        WaitSeconds(4)
        check("Vanilla: an ally's kill is not told", T.State.kills, 0)
        check("Vanilla: no window", T.IsOpen(), false)
        done()
        return
    end
    -- the ally kills the player's commander
    Kill(army, 2, 20)
    WaitSeconds(4)
    check("an ally's kill is told", T.State.kills, 1)
    check("the window opens for the victim", T.IsOpen(), true)
    local d = T.dialog
    check("Report is held back at first", d and d.report.enabled, false)
    check("its label counts down", d and string.find(d.report.label:GetText(), "Report (", 1, true) ~= nil, true)
    WaitSeconds(4)
    check("still held back after 4 seconds", d and d.report.enabled, false)
    d.forgive.HandleEvent(d.forgive, { Type = 'ButtonPress' })
    WaitSeconds(0.3)
    check("Forgive closes it", T.IsOpen(), false)
    check("Forgive reports nothing", T.State.reported, 0)
    -- again: Report after the wait
    local sent = {}
    local before = rawget(_G, 'GpgNetSend')
    rawset(_G, 'GpgNetActive', function() return true end)
    rawset(_G, 'GpgNetSend', function(...) table.insert(sent, arg) end)
    Kill(army, 2, 30)
    WaitSeconds(4)
    check("the second kill is told", T.State.kills, 2)
    d = T.dialog
    check("the window opens again", d ~= nil and T.IsOpen(), true)
    WaitSeconds(8)
    check("Report is free after the wait", d and d.report.enabled, true)
    check("its label is plain again", d and d.report.label:GetText(), "Report")
    d.report.HandleEvent(d.report, { Type = 'ButtonPress' })
    WaitSeconds(0.3)
    check("Report closes it", T.IsOpen(), false)
    check("one report went to the server", table.getn(sent), 1)
    check("it is a report on the killer", sent[1] and sent[1][1], 'ReforgedReport')
    check("it names the ally", sent[1] and sent[1][2], T.State.lastReport and T.State.lastReport.name)
    check("it tells when and who", T.State.lastReport and string.find(T.State.lastReport.what, "team kill at", 1, true) ~= nil, true)
    rawset(_G, 'GpgNetActive', nil)
    rawset(_G, 'GpgNetSend', before)
    -- the player kills the ally's commander: a line, no window
    local lines = table.getn(T.State.notes)
    Kill(2, army, 40)
    WaitSeconds(4)
    check("the ally's commander killed by the player: a line", table.getn(T.State.notes), lines + 1)
    check("no window for the player who did it", T.IsOpen(), false)
    done()
end)
