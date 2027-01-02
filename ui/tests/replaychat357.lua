-- (TODO 357, 358, test only) A game with No Rush and chat lines, then its replay (the front end starts it: /replay <file>): the clock says
-- the time played and No Rush's time stands by itself; Enter opens the chat window in the replay, to read only. Options: RIPictures,
-- NoRushOption (minutes), ReforgedMode, Table ('two': the two tables).
if not rawget(_G, 'SessionIsActive') or not SessionIsActive() then
    local file = (GetCommandLineArg('/replay', 1) or {})[1]
    LOG("TEST note: the replay starts: " .. tostring(file and LaunchReplaySession(file)))
    return
end
local opts = SessionGetScenarioInfo().Options or {}
if opts.Table == 'two' then import('/lua/user/prefs.lua').SetOption('reforged_score_table', 'two') end
ForkThread(function()
    local o = opts
    local failed, passed = 0, 0
    local function check(what, good, got) if good then passed = passed + 1 LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. " got " .. tostring(got)) end end
    local pics, replay, vanilla = (o.RIPictures or 'pic') .. (SessionIsReplay() and '-replay' or '-game'), SessionIsReplay(), o.ReforgedMode == 'vanilla'
    local function shot(name) moho64ui_CaptureForTests(pics .. "-" .. name .. ".png") WaitSeconds(0.4) end
    local score, one, chat = import('/lua/ui/game/score.lua'), import('/moho64ui/reforged/scoretable.lua'), import('/lua/ui/game/chat.lua')
    local function enter() moho64ui_Key(13) WaitSeconds(0.5) end
    WaitSeconds(6)
    if not replay then
        SessionSendChatMessage({ Chat = true, to = 'all', text = 'Good luck, have fun!' }) WaitSeconds(0.5)
        SessionSendChatMessage({ Chat = true, to = 'allies', text = 'I take the middle, you the two hills in the west; then we go for the islands together before they have their navy.' }) WaitSeconds(0.5)
        chat.ReceiveChat('Watcher', { Chat = true, to = 'all', text = 'A watcher\'s line\twith a tab' }) WaitSeconds(0.5)
        chat.ReceiveChat('Enemy', { Chat = true, to = 'all', text = 'An AI line, not kept' })
    end
    WaitSeconds(2)
    local minutes = tonumber(o.NoRushOption)
    local function clock()
        local said, no = score.controls.time:GetText(), nil
        for _, t in { score.controls.reforgedNoRush or false, one.Panel() and one.Panel().noRush or false } do
            if t and t:GetText() ~= '' and not t:IsHidden() then no = t:GetText() end
        end
        return said, no
    end
    if minutes then
        local said, no = clock()
        local played = string.sub(said, 1, 8) == GetGameTime()
        if vanilla then check('Vanilla: the clock is what is left, as the original', not played and not no, said .. ' / ' .. tostring(no))
        else
            check('the clock says the time played', played, said .. ' / ' .. GetGameTime())
            local _, _, m, s = string.find(no or '', '(%d+):(%d%d)')
            check('what is left of No Rush has its name', m and math.abs(minutes * 60 - GetGameTimeSeconds() - m * 60 - s) < 2, no)
            local t = score.ReforgedOne.on and one.Panel().noRush or score.controls.reforgedNoRush
            LOG("TEST note: the line " .. t.Left() .. "-" .. t.Right() .. ", the table " .. score.controls.bgTop.Left() .. "-" .. score.controls.bgTop.Right())
        end
    end
    shot('clock')
    if replay then
        while GameTick() < 120 do WaitSeconds(0.2) end
        check('closed at first', chat.ReforgedState().hidden)
        enter()
        local s = chat.ReforgedState()
        check(vanilla and 'Vanilla: Enter does nothing, as the original' or 'Enter opens the window', s.hidden == vanilla, s.hidden)
        if not vanilla then
            check('the three lines of the players', s.lines == 3, s.lines)
            check('the long line is whole', s.last and s.last.text == 'A watcher\'s line with a tab', s.last and s.last.text)
            shot('chat')
            WaitSeconds(18)
            check('it stays', not chat.ReforgedState().hidden)
            enter()
            check('Enter closes it', chat.ReforgedState().hidden)
        end
    elseif not vanilla then
        enter() check('a game: Enter opens the window', not chat.ReforgedState().hidden) shot('chat') enter()
        check('a game: Enter closes it', chat.ReforgedState().hidden)
    end
    if minutes == 1 then
        while GetGameTimeSeconds() < 62 do WaitSeconds(0.5) end
        local said, no = clock()
        for i = 1, 20 do if string.sub(said, 1, 8) == GetGameTime() then break end WaitFrames(1) said, no = clock() end  -- (the line is written anew once a second)
        check('after No Rush: the clock', string.sub(said, 1, 8) == GetGameTime(), said .. ' at ' .. GetGameTime())
        check('after No Rush: no line of it', no == nil, no)
        shot('after')
    end
    LOG("TEST done: " .. failed .. " failed, " .. passed .. " passed")
end)
