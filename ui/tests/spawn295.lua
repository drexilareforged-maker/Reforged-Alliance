-- (ours, 2026-12-30; TODO 295, players' wish "make the cheat panel movable; I can't work with it when there are many players") the Debug
-- Spawn window with many players, and moved with the mouse. Run with 18 armies as armies277 (-Map seen18 -Maps <ui/tests/maps>
-- -PlayersFile <.../seen18/players8.lua>) and in a common game of two; Reforged and Vanilla: the same.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(5)
    local M = import('/lua/ui/dialogs/createunit.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local frame = GetFrame(0)
    local armies = table.getsize(GetArmiesTable().armiesTable)
    LOG('TEST note: ' .. armies .. ' armies, screen ' .. frame.Width() .. ' x ' .. frame.Height())
    local function open() M.CreateDialog(700, 500) WaitSeconds(0.5) return (M.ReforgedDialogForTests()) end
    local function drag(x, y, tx, ty, button)
        moho64ui_MouseMove(x, y) WaitSeconds(0.2)
        moho64ui_MouseButton(button or 'Left', true, x, y) WaitSeconds(0.2)
        moho64ui_MouseMove((x + tx) / 2, (y + ty) / 2) WaitSeconds(0.2)
        moho64ui_MouseMove(tx, ty) WaitSeconds(0.2)
        moho64ui_MouseButton(button or 'Left', false, tx, ty) WaitSeconds(0.4)
    end
    local function shape(d, name)
        check(name .. ': inside the screen', d.Left() >= 0 and M.ReforgedBar.Top() >= 0 and d.Right() <= frame.Right() and d.Bottom() <= frame.Bottom(), true)
        local lowest, groups = 0, M.ReforgedPartsForTests()
        for _, g in groups do lowest = math.max(lowest, g.Bottom()) end
        LOG('TEST note: ' .. name .. ': window ' .. d.Left() .. ',' .. d.Top() .. ' ' .. d.Width() .. ' x ' .. d.Height() .. ', filters down to ' .. (lowest - d.Top())
            .. ', unit lines ' .. table.getn(d.unitEntries))
        check(name .. ': the filters end above the buttons', lowest < d.Bottom() - 40, true)
        check(name .. ': at least five lines of units', table.getn(d.unitEntries) >= 5, true)
        check(name .. ': the last line ends above the buttons', d.unitEntries[table.getn(d.unitEntries)].Bottom() <= d.unitList.Bottom(), true)
    end
    local d = open()
    check('the window opens', d ~= false and d ~= nil, true)
    if not d then LOG('TEST done: 1 failed') ExitApplication() return end
    shape(d, 'not moved yet')
    local bar = M.ReforgedBar
    local x0, y0 = d.Left(), d.Top()
    drag(bar.Left() + 40, bar.Top() + 9, bar.Left() + 40 - 200, bar.Top() + 9 - 30)
    check('dragged by the bar: 200 to the left', d.Left(), x0 - 200)
    check('... and up, not beyond the screen', d.Top(), math.max(y0 - 30, 18))
    local x1, y1 = d.Left(), d.Top()
    M.CreateDialog(10, 10) WaitSeconds(0.3)
    check('the key again closes it', M.ReforgedDialogForTests() == false, true)
    d = open()
    check('opened again: where it was moved to', d.Left() .. ' ' .. d.Top(), x1 .. ' ' .. y1)
    shape(d, 'moved')
    drag(M.ReforgedBar.Left() + 40, M.ReforgedBar.Top() + 9, 5000, 5000)
    check('dragged past the corner: it stays inside', d.Right() <= frame.Right() and d.Bottom() <= frame.Bottom(), true)
    drag(M.ReforgedBar.Left() + 40, M.ReforgedBar.Top() + 9, M.ReforgedBar.Left() + 40, M.ReforgedBar.Top() + 9, 'Right')
    check('the right button on the bar: at the cursor again', d.Left() .. ' ' .. d.Top(), x0 .. ' ' .. y0)
    check('... and the place is forgotten', Prefs.GetFromCurrentProfile('reforged_spawn_window'), false)
    LOG('TEST done: ' .. failed .. ' failed')
    ExitApplication()
end)
