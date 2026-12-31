-- (TODO 292) the score board's switch says in whole words what the mass and energy columns show; the words fit its box, in both modes of the game
local failed = 0
local function check(what, ok, more) if ok then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ' ' .. tostring(more)) end end
ForkThread(function()
    WaitSeconds(6)
    local hud = import('/moho64ui/reforged/hud.lua')
    local Prefs = import('/lua/user/prefs.lua')
    -- (ui-110, TODO 298: one table at the top right; 'two' in Options > Interface > Score Table still shows the board of before)
    local One = import('/moho64ui/reforged/scoretable.lua')
    local T = One.Panel()
    if not T then LOG("TEST FAIL no table") LOG("TEST done: 1 failed") return end
    Prefs.SetToCurrentProfile('reforged_board_eco', 'income')
    One.Refresh()
    for _, w in { 'Income', 'Balance', 'Stored', 'Income' } do
        WaitSeconds(1.5)
        local b = T
        One.Refresh()
        local t = b.mode.label
        check('the switch says ' .. w, t:GetText() == w, t:GetText())
        check('it fits its box: ' .. tostring(t.Width()) .. ' of ' .. tostring(b.mode.Width()), t.Width() <= b.mode.Width() - 2)
        local row = hud.State.board[1]
        LOG("TEST note " .. w .. ': mass ' .. tostring(row and row.values[1]) .. ', energy ' .. tostring(row and row.values[2]) .. ', left of the box ' .. tostring(b.mode.Left() - b.Left()) .. ' name ' .. tostring(b.head.name.Width and b.head.name:GetStringAdvance(b.head.name:GetText())))
        moho64ui_CaptureForTests('D:/sc64-build/r109/h/out/pics292/' .. string.lower(w) .. '.png') WaitSeconds(0.6)
        hud.NextEcoMode()
    end
    LOG("TEST done: " .. failed .. " failed")
end)
