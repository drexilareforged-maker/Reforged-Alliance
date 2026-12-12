-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-150, Reader R-q4 Q21) The taunts' last parts (/moho64ui/reforged/taunts.lua, our hooks of
-- /lua/ui/game/taunt.lua and /lua/UserSync.lua, our fixes' aibrain.lua block 9). Run by work/ui3/checks/run_test_ui3.ps1 -Test
-- ai_chat_ui3.lua -SimTest ai_chat_sim.lua -ThreeArmies -Callbacks: Seton's Clutch, 1 the player, 2 an allied AI, 3 an enemy AI.
-- - the receiving rule: with the option Multiplayer Taunts on, a sender's voice plays only when none of theirs played in the
--   last 10 seconds, and the text line always shows; a number with no line is ignored; with the option off nothing happens;
--   a Vanilla game keeps the game's own receiver (every voice plays);
-- - the AIs' lines: an enemy AI switched off says one of its 7 defeat lines to the player, an allied AI's is not shown to
--   the player; an AI that takes over the player's army says one of its 3 lines to everyone. Vanilla: none of it.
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

ForkThread(function()
    WaitSeconds(5)
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local taunts = import('/moho64ui/reforged/taunts.lua')
    local chat = import('/lua/ui/game/chat.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local G = getfenv(0)
    local voices = 0
    local realPlay, realStop = G.PlayVoice, G.StopSound
    G.PlayVoice = function() voices = voices + 1 return nil end
    G.StopSound = function() end
    local function lines(text)
        local n = 0
        for _, e in chat.ReforgedHistory() do
            if e.text == text then n = n + 1 end
        end
        return n
    end
    local function countOf(set)
        local n = 0
        for _, text in set do n = n + lines(text) end
        return n
    end
    local text1 = LOC((rawget(taunts, 'Live') and taunts.Live[1] or {}).text or '')
    Prefs.SetOption('mp_taunt_head_enabled', 'true')

    -- the receiving rule, through the game's own send
    SessionSendChatMessage({ Taunt = true, data = 1 })
    SessionSendChatMessage({ Taunt = true, data = 1 })
    WaitSeconds(2)
    if vanilla then
        check("Vanilla: the game's own receiver plays every voice", voices, 2)
        check("Vanilla: the rule's counters are untouched", taunts.Played + taunts.Held, 0)
    else
        check("two taunts at once: one voice", voices, 1)
        check("the rule counted one played, one held back", taunts.Played * 10 + taunts.Held, 11)
        check("the text of both is in the chat", text1 ~= '' and lines(text1) >= 2, true)
        -- ten seconds later the voice plays again
        for k in taunts.VoiceAt do taunts.VoiceAt[k] = taunts.VoiceAt[k] - 11 end
        SessionSendChatMessage({ Taunt = true, data = 1 })
        WaitSeconds(2)
        check("11 seconds later the voice plays", voices, 2)
        -- another sender is not held back
        check("another sender's voice plays", taunts.Received('Other', { data = 2 }, taunts.Live), true)
        check("   and plays", voices, 3)
        check("an index with no line is ignored", taunts.Received('Other', { data = 99 }, taunts.Live), false)
        Prefs.SetOption('mp_taunt_head_enabled', 'false')
        check("the option off: nothing happens", taunts.Received('Third', { data = 1 }, taunts.Live), false)
        check("   no voice", voices, 3)
        Prefs.SetOption('mp_taunt_head_enabled', 'true')
    end
    G.PlayVoice, G.StopSound = realPlay, realStop

    -- the AIs' lines
    local armies = GetArmiesTable().armiesTable
    local ally, enemy = armies[2].nickname, armies[3].nickname
    SimCallback({ Func = 'UI3AIChat', Args = { what = 'lost', army = 2 } }, false)
    WaitSeconds(3)
    if vanilla then
        check("Vanilla: no AI line", countOf(taunts.Lines.lost) + countOf(taunts.Lines.took), 0)
        check("Vanilla: nothing shown", table.getn(taunts.Shown), 0)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    check("an allied AI's defeat line is not shown to the player", countOf(taunts.Lines.lost), 0)
    SimCallback({ Func = 'UI3AIChat', Args = { what = 'lost', army = 3 } }, false)
    WaitSeconds(3)
    check("an enemy AI's defeat line is shown", countOf(taunts.Lines.lost), 1)
    local shown = taunts.Shown[table.getn(taunts.Shown)]
    check("it came from the enemy's army, kind lost", shown and shown.army == 3 and shown.kind == 'lost', true)
    check("it is one of the 7 lines", table.getn(taunts.Lines.lost), 7)
    SimCallback({ Func = 'UI3AIChat', Args = { what = 'took', army = 1 } }, false)
    WaitSeconds(3)
    check("an AI taking over says its line to everyone", countOf(taunts.Lines.took), 1)
    shown = taunts.Shown[table.getn(taunts.Shown)]
    check("it is from the army taken over, kind took", shown and shown.army == 1 and shown.kind == 'took', true)
    check("it is one of the 3 lines", table.getn(taunts.Lines.took), 3)
    -- (the unit tests of the pick)
    local before = table.getn(taunts.Shown)
    taunts.AIChat({ { army = 3, kind = 'lost', pick = 8 } })
    check("a pick past the set wraps (8 of 7 lines is the 2nd)", taunts.Shown[before + 1] and taunts.Shown[before + 1].text, taunts.Lines.lost[2])
    taunts.AIChat({ { army = 3, kind = 'nonsense', pick = 1 }, { army = 99, kind = 'took', pick = 1 }, 'x' })
    check("an unknown kind, an unknown army or junk shows nothing", table.getn(taunts.Shown), before + 1)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
