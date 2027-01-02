-- (ours, 2026-12-31; TODO 317, 318, a player's two reports on ui-110) A replay: a click on a player's line of the one score table
-- (/moho64ui/reforged/scoretable.lua) looks through that army also while the replay is held and once it has played to its end,
-- the head says that it is over, and the menu's Restart Replay starts it over; also one that is held: it plays again at once.
-- Run with --replay or -Replay <a short two-player game's LastGame.SCFAReplay>; the game option Pics = a folder for pictures.
if not rawget(_G, 'SessionIsActive') or not SessionIsActive() then
    local file = (GetCommandLineArg('/replay', 1) or {})[1]
    LOG("TEST note: the replay starts: " .. tostring(file and LaunchReplaySession(file)))
    return
end
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
-- the menu's Restart Replay, answered with Yes (`round` is what the next run finds in the profile)
local function restart(round)
    local Prefs = import('/lua/user/prefs.lua')
    Prefs.SetToCurrentProfile('TestRestarted317', round) SavePreferences()
    local tabs = import('/lua/ui/game/tabs.lua')
    local UIUtil = import('/lua/ui/uiutil.lua')
    local before, yes = UIUtil.QuickDialog, nil
    UIUtil.QuickDialog = function(parent, text, b1, f1, ...) yes = f1 return before(parent, text, b1, f1, unpack(arg)) end
    tabs.RemasterMenuAction('RestartReplay')()
    UIUtil.QuickDialog = before
    WaitSeconds(0.5)
    check('it asks first', yes ~= nil, true)
    local ok, why = pcall(yes)
    check('Yes: no error', ok and '' or tostring(why), '')
    WaitSeconds(15)
    check('the replay started over', false, true)
    LOG('TEST done: ' .. failed .. ' failed')
end
ForkThread(function()
    local Prefs = import('/lua/user/prefs.lua')
    local again = Prefs.GetFromCurrentProfile('TestRestarted317')
    if again == 2 then WaitSeconds(6) else while GameTick() < 40 do WaitSeconds(0.1) end end
    if again then
        local t = GameTick()
        LOG('TEST note: run ' .. tostring(again) .. ' at beat ' .. t)
        check('started over: early in the replay again', t < 200, true)
        check('and it is a replay that runs', SessionIsReplay() and not SessionIsPaused(), true)
        WaitSeconds(2)
        check('its beats go on', GameTick() > t and t > 0, true)
        if again == 1 then
            SessionRequestPause() WaitSeconds(1.2)
            check('held before it is started over once more', SessionIsPaused(), true)
            restart(2)
            return
        end
        LOG('TEST done: ' .. failed .. ' failed')
        return
    end
    local one = import('/moho64ui/reforged/scoretable.lua')
    local T = one.Panel()
    WaitSeconds(1)
    local function pic(name) local p = GetCommandLineArg('/pics', 1) if p then moho64ui_CaptureForTests(p[1] .. name .. '.png') WaitSeconds(0.6) end end
    local function click(n, off)
        local r = T.lines[n]
        local x, y = r.Left() + (off or 60), r.Top() + 7
        moho64ui_MouseMove(x, y) WaitSeconds(0.6)
        moho64ui_MouseButton("Left", true, x, y) WaitFrames(2) moho64ui_MouseButton("Left", false, x, y)
        WaitSeconds(0.6)
    end
    local function looks(what)
        for n = 1, 2 do click(n)
            -- (the view changes with the next beat; one beat of an M28 game's first map work can take a second and more)
            for i = 1, 30 do if GetFocusArmy() == T.lines[n].army then break end WaitSeconds(0.1) end
            check(what .. ': a click on line ' .. n .. ' looks through that army', GetFocusArmy(), T.lines[n].army) end
        check(what .. ": its line is marked", T.lines[2].name.wasColor, 'ffffa030')
        ConExecute('SetFocusArmy -1') WaitSeconds(0.6)
        check(what .. ': and everything again', GetFocusArmy(), -1)
        moho64ui_MouseMove(500, 420) WaitSeconds(0.8)
    end
    looks('playing')
    pic('playing')
    SessionRequestPause() WaitSeconds(1.2)
    local tick = GameTick()
    check('held', SessionIsPaused(), true)
    looks('held')
    check('held: no beat ran', GameTick(), tick)
    SessionResume() WaitSeconds(0.5)
    check('goes on', GameTick() > tick, true)
    SetGameSpeed(10)
    local last, same = -1, 0
    while same < 12 do WaitSeconds(0.25) if GameTick() == last then same = same + 1 else same = 0 last = GameTick() end end
    local t = moho64ui_ReplayTimeline()
    check('it has played to its end', t.tick, t.ticks)
    check('the head says so', T.speed:GetText(), one.Word('Replay over'))
    looks('at its end')
    pic('over')
    restart(1)
end)
