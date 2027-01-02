-- [briefing] (TODO 340) The program started with --briefing <mission>: the briefing and nothing else (/moho64ui/reforged/briefing.lua).
-- In front of this file: BRIEFING_MISSION, BRIEFING_END 'Launch' | 'Back' | 'Esc' (how it is left). The runner looks at the exit code
-- (0) and that the profile holds nothing of the campaign.
--   moho64ui --stage frontend --briefing X1CA_001 --briefing-faction 2 --lua <this file> ...
local failed = 0
local function check(what, got, want)
    if got == want then LOG('TEST ok   ' .. what)
    else failed = failed + 1 LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want)) end
end
local function WaitFor(cond, seconds)
    local stop = moho64ui_WallSeconds() + seconds
    while not cond() and moho64ui_WallSeconds() < stop do WaitFrames(1) end
    return cond() and true or false
end
local function Esc() moho64ui_Key(27, '', 'down') moho64ui_Key(27, '', 'up') end
ForkThread(function()
    local B = import('/moho64ui/reforged/briefing.lua')
    local Prefs = import('/lua/user/prefs.lua')
    check('the mission asked for', B.Asked(), BRIEFING_MISSION)
    if BRIEFING_MISSION == 'X1CA_001' then
        check('first the opening film', B.State, 'film')
        WaitFor(function() return false end, 3)
        check('which plays on', B.State, 'film')
        Esc()
    end
    check('the briefing stands', WaitFor(function() return B.State == 'briefing' and B.Buttons.Launch and B.Buttons.Back end, 20), true)
    WaitFor(function() return false end, 3)
    if rawget(_G, 'BRIEFING_SHOT') then moho64ui_CaptureForTests(BRIEFING_SHOT) WaitFor(function() return false end, 1) end
    Esc()
    WaitFor(function() return false end, 2)
    check('Esc skips its film, the briefing stays', B.State, 'briefing')
    if rawget(_G, 'BRIEFING_SHOT') then moho64ui_CaptureForTests(string.gsub(BRIEFING_SHOT, '%.png', '-2.png')) WaitFor(function() return false end, 1) end
    check('nothing of the campaign in the profile', repr(Prefs.GetFromCurrentProfile('campaign')) .. repr(Prefs.GetFromCurrentProfile('Last_Op_Selected')) .. repr(Prefs.GetFromCurrentProfile('briefing_log')), 'nilnilnil')
    LOG('TEST done: ' .. failed .. ' failed')
    if BRIEFING_END == 'Esc' then Esc() else B.Buttons[BRIEFING_END].OnClick(B.Buttons[BRIEFING_END]) end
    WaitFor(function() return false end, 20)
    LOG('TEST FAIL still open 20 seconds after ' .. BRIEFING_END)
    ExitApplication()
end)
