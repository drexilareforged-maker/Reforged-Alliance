-- (M28 built in, 2026-12-29) A game with an M28 key, without one, without the folder, with a player's own copy: the simulation's checks are
-- m28_game_sim.lua's (joined to the scratch fixes' simInit.lua); here who sees M28's chat lines and hears its voice lines (the player is
-- army 1, the M28 army 2 an enemy or an ally). --stage setup --session <with the options TestM28...> --game-lua <this file>.
local failed = 0
local function check(what, got, want)
    local ok = tostring(got) == tostring(want)
    if not ok then failed = failed + 1 end
    LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got) .. (ok and '' or ', want ' .. tostring(want)))
end
ForkThread(function()
    local expect = SessionGetScenarioInfo().Options.TestM28
    local C = import('/lua/ui/game/chat.lua')
    local seen, heard, taunts = {}, {}, {}
    local G = import('/lua/ui/game/gamemain.lua')
    local Receive = G.ReceiveChat
    G.ReceiveChat = function(sender, data)
        if type(data) == 'table' and data.Taunt then table.insert(taunts, tostring(data.data)) end
        return Receive(sender, data)
    end
    C.ReceiveChat = function(sender, msg)
        if msg.text == LOC('<LOC tooltipui0098>') then table.insert(seen, msg.to) end  -- (the test's rows; M28 says things of its own)
        LOG('TEST info chat ' .. sender .. ' to ' .. tostring(msg.to) .. ': ' .. tostring(msg.text))
        if string.find(tostring(msg.text), '<LOC', 1, true) then check('the text is the game\'s, not its tag', msg.text, '') end
        if string.find(tostring(msg.text), '^/%d+$') then check('a taunt is not shown as its number', msg.text, '') end
    end
    local Before = _G.OnSync
    _G.OnSync = function()
        local mine = {}
        for _, v in Sync.Voice or {} do if string.sub(tostring(v.Cue), 1, 2) == 'T_' then table.insert(mine, v) end end
        local ok, why = pcall(Before)
        if not ok then check('OnSync', why, '') end
        if mine[1] then
            for _, v in Sync.Voice do if string.sub(tostring(v.Cue), 1, 2) == 'T_' then table.insert(heard, v.Cue) end end
        end
    end
    while GameTick() < 170 do WaitFrames(2) end
    if expect == 'in' then
        local watcher = GetFocusArmy() == -1  -- (no human in the game: everything is shown)
        local ally = not watcher and IsAlly(1, 2)
        check('chat lines for this player', table.concat(seen, ' '), watcher and 'all allies all private private' or ally and 'all allies private' or 'all all private')
        check('voice lines for this player', table.concat(heard, ' '), (watcher or ally) and 'T_all T_one T_two' or 'T_all T_one')
        -- (the rows '/28' and '/81': Reforged's list has both numbers; Vanilla's has the first as its 22 and lacks the second)
        check('the chat window shows the AI\'s lines', C.ReforgedConfigOptions()[2], true)
        check('taunts', table.concat(taunts, ' '), SessionGetScenarioInfo().Options.ReforgedMode == 'vanilla' and '22' or '28 81')
    end
    LOG('TEST done: ' .. failed .. ' failed')
    if not SessionGetScenarioInfo().Options.TestM28Stay then WaitFrames(3) ExitApplication() end
end)
