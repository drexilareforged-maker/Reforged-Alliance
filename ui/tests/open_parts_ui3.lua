-- [ui3] (ours, 2026-12-11; Q3-ui3, twelfth shift) The open parts of four entries:
-- - F-ui-071: the decimals (Signed, small figures to three places) and the upgrade icons: every enhancement of every
--   blueprint (the commanders and the support commanders, the four factions) in the left arm, right arm and back slots
--   has a small icon texture (vetbar.UpgradeTexture);
-- - F-ui-120: a player's clan tag in front of the name on a score board line (the game option ClanTags, by name; the run's
--   -Options carries one for "Commander"), in brackets, cleaned of brackets and spaces, at most 8 long, not on a name hidden
--   by Show Player Names on Allies Only;
-- - F-ui-150: the Escape key's quit question (HandleEsc with yes/no only) has a third button, Restart Session, when a
--   session is active and the game says it can restart (Yes / No / Restart Session, no second question); the original's
--   two-button question when it cannot, in a Vanilla game, or with Quick Exit on (it quits at once);
-- - F-ui-102: the 98 taunts of a Reforged game (taunts.lua Merge, the game's own table rebuilt by our hook): the numbers,
--   the 34 new lines, a number past the last is not a taunt; a Vanilla game keeps the game's 64.
-- Run by work/ui3/checks/run_ui3_test.sh (three armies, callbacks; Vanilla beside it), and once with -Replay (the quit
-- question's part only). Every check logs "TEST ok ..." or "TEST fail ..."; the last line is "TEST done: <n> failed".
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
local G = getfenv(0)

-- a replay run (the program's own scripts, /replay <file>): the front end starts the replay, the replay is the test
if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    local arg = GetCommandLineArg("/replay", 1)
    local file = arg and arg[1]
    if file then
        if LaunchReplaySession(file) == true then
            SetFrontEndData('replay_filename', file)  -- (as the game's Replay dialog does)
        else
            LOG("TEST FAIL the replay did not start: " .. tostring(file))
            LOG("TEST done: 1 failed")
        end
        return
    end
end

-- the quit question as the Escape handler makes it (QuickDialog stood in for, to read what it was asked and how often).
-- The handler keeps the dialog it made; its No button (the second) lets it go, so the caller presses it when done.
local asks = 0
local function Asked()
    local UIUtil = import('/lua/ui/uiutil.lua')
    local real = UIUtil.QuickDialog
    local got = nil
    UIUtil.QuickDialog = function(parent, text, b1, c1, b2, c2, b3, c3, destroy, modal)
        asks = asks + 1
        got = { text = text, b1 = b1, c1 = c1, b2 = b2, c2 = c2, b3 = b3, c3 = c3, modal = modal }
        return { Destroy = function() end }
    end
    local ok, why = pcall(import('/lua/ui/dialogs/eschandler.lua').HandleEsc, true)
    UIUtil.QuickDialog = real
    if not ok then LOG("TEST note: the handler failed: " .. tostring(why)) end
    return got
end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local replay = SessionIsReplay()
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged") .. (replay and ", replay" or ""))

    -- the Escape key's quit question
    local can = SessionCanRestart()
    LOG("TEST note: the game says the session " .. (can and "can" or "cannot") .. " restart")
    local q = Asked()
    check("the quit question is asked", q ~= nil, true)
    check("one question", asks, 1)
    if q then
        check("its text is the game's", string.find(tostring(q.text), 'quit', 1, true) ~= nil, true)
        check("Yes first", string.find(tostring(q.b1), 'Yes', 1, true) ~= nil, true)
        check("No second", string.find(tostring(q.b2), 'No', 1, true) ~= nil, true)
        check("Escape is No, Enter is Yes", (q.modal or {}).escapeButton == 2 and (q.modal or {}).enterButton == 1, true)
        if vanilla or not can then
            check(vanilla and "Vanilla: two buttons, the game's" or "a session that cannot restart: two buttons", q.b3 == nil, true)
        else
            check("the third button is Restart Session", q.b3, 'Restart Session')
            check("it has an action", type(q.c3), 'function')
            local restarted = 0
            G.RestartSession = function() restarted = restarted + 1 end
            q.c3()
            G.RestartSession = nil
            check("Restart Session restarts at once", restarted, 1)
            check("and asks nothing more", asks, 1)
        end
        if q.c2 and not (not vanilla and can) then q.c2() end
    end
    if replay then
        done()
        return
    end
    if not vanilla then
        -- a session that cannot restart: the game's two buttons
        local realCan = G.SessionCanRestart
        G.SessionCanRestart = function() return false end
        local q2 = Asked()
        G.SessionCanRestart = realCan
        check("a session that cannot restart: two buttons", q2 ~= nil and q2.b3 == nil, true)
        if q2 and q2.c2 then q2.c2() end
    end
    -- Quick Exit on: it quits at once, nothing is asked
    local Prefs0 = import('/lua/user/prefs.lua')
    local before = asks
    local exited = 0
    local realExit = G.ExitApplication
    G.ExitApplication = function() exited = exited + 1 end
    Prefs0.SetOption('quick_exit', 'true')
    local q3 = Asked()
    Prefs0.SetOption('quick_exit', 'false')
    G.ExitApplication = realExit
    check("Quick Exit: no question, the application quits", asks == before and q3 == nil and exited == 1, true)

    -- F-ui-071 the decimals
    local vetbar = import('/moho64ui/reforged/vetbar.lua')
    check("0.6", vetbar.Signed(0.6), '+0.6')
    check("1.25", vetbar.Signed(1.25), '+1.25')
    check("0.025", vetbar.Signed(0.025), '+0.025')
    check("0.004", vetbar.Signed(0.004), '+0.004')
    check("-0.025", vetbar.Signed(-0.025), '-0.025')
    check("-0.126 (two places from a tenth up)", vetbar.Signed(-0.126), '-0.13')
    check("99.96", vetbar.Signed(99.96), '+100')
    check("130.2", vetbar.Signed(130.2), '+130')

    -- F-ui-071 the upgrade icons: every enhancement in an arm or the back has one
    local units, enhancements, missing = 0, 0, {}
    for id, bp in __blueprints do
        if type(bp) == 'table' and type(bp.Enhancements) == 'table' and type(bp.BlueprintId) == 'string' and bp.BlueprintId == id then
            units = units + 1
            for name, e in bp.Enhancements do
                if type(e) == 'table' and e.Slot and e.Icon and not string.find(name, 'Remove$')
                    and (e.Slot == 'LCH' or e.Slot == 'RCH' or e.Slot == 'Back') then
                    enhancements = enhancements + 1
                    if not vetbar.UpgradeTexture(id, e.Slot, e) then table.insert(missing, id .. ':' .. name) end
                end
            end
        end
    end
    LOG("TEST note: " .. units .. " blueprints with enhancements, " .. enhancements .. " upgrades in an arm or the back")
    if table.getn(missing) > 0 then LOG("TEST note: no icon: " .. table.concat(missing, ' ')) end
    check("units with upgrades were found", units > 4 and enhancements > 20, true)
    check("every upgrade of an arm or the back has an icon", table.getn(missing), 0)

    -- F-ui-120 the clan tag
    local hud = import('/moho64ui/reforged/hud.lua')
    local armies = GetArmiesTable().armiesTable
    local me, ally, enemy = armies[1].nickname, armies[2].nickname, armies[3].nickname
    local fake = {}
    fake[me] = 'CLN'
    fake[ally] = ' [a]b c '
    fake[enemy] = '12345678901'
    hud.State.clanTags = fake
    check("the tag as given", hud.ClanTagOf(me), 'CLN')
    check("brackets and edge spaces cleaned", hud.ClanTagOf(ally), 'ab c')
    check("at most 6 bytes long", hud.ClanTagOf(enemy), '123456')
    check("no tag for a name with none", hud.ClanTagOf('Nobody'), nil)
    fake[me] = '[]'
    check("a tag that is nothing but brackets is none", hud.ClanTagOf(me), nil)
    fake[me] = 7
    check("a tag that is not text is none", hud.ClanTagOf(me), nil)
    hud.State.clanTags = nil
    local Prefs = import('/lua/user/prefs.lua')
    if vanilla then
        check("Vanilla: no score board", table.getn(hud.State.board or {}), 0)
    else
        -- the option the run was given
        check("the option's tag for the player", hud.ClanTagOf(me), 'CLN')
        check("none for the ally", hud.ClanTagOf(ally), nil)
        local waited = 0
        while table.getn(hud.State.board or {}) < 2 and waited < 60 do
            WaitSeconds(0.5)
            waited = waited + 0.5
        end
        local rows = hud.State.board or {}
        check("the board has the player's line and the ally's", table.getn(rows), 2)
        check("the player's line carries the tag", rows[1] and rows[1].shown, '[CLN] ' .. me)
        check("the ally's line has none", rows[2] and rows[2].shown, ally)
        Prefs.SetOption('reforged_show_names', 2)
        hud.State.clanTags = fake
        fake[me] = 'CLN'
        fake[enemy] = 'EN'
        check("Allies Only: an enemy is Player 3 with no tag", hud.BoardName(3), 'Player 3')
        check("Allies Only: the player's own name keeps its tag", hud.BoardName(1), '[CLN] ' .. me)
        Prefs.SetOption('reforged_show_names', 1)
        check("Names on: the enemy's tag shows", hud.BoardName(3), '[EN] ' .. enemy)
        hud.State.clanTags = nil
    end

    -- F-ui-102 the 98 taunts
    local taunts = import('/moho64ui/reforged/taunts.lua')
    local orig = {}
    for i = 1, 64 do orig[i] = { text = 'o' .. i, bank = 'B', cue = 'c' .. i } end
    local m = taunts.Merge(orig)
    check("the merge of 64 lines gives a table", m ~= nil, true)
    local count, complete = 0, true
    for n = 1, 98 do
        local l = m and m[n]
        if l then count = count + 1 end
        if not (l and l.text and l.bank and l.cue) then complete = false end
    end
    check("98 lines, each with a text, a bank and a cue", count == 98 and complete, true)
    check("none past 98", m and m[99], nil)
    local map = { [1] = 'o1', [16] = 'o16', [23] = 'o17', [30] = 'o24', [34] = 'o25', [41] = 'o32', [57] = 'o33', [64] = 'o40',
                  [65] = 'o41', [72] = 'o48', [73] = 'o49', [80] = 'o56', [84] = 'o57', [91] = 'o64' }
    local wrong = {}
    for n, text in map do
        if not (m and m[n] and m[n].text == text) then table.insert(wrong, n) end
    end
    check("the game's 64 keep their order at the shifted numbers", table.getn(wrong), 0)
    local news = 0
    for n, l in taunts.New do
        news = news + 1
        if not (m and m[n] == l) then table.insert(wrong, n) end
    end
    check("34 new lines, each at its number", news == 34 and table.getn(wrong) == 0, true)
    check("17 is Fletcher's new line", m and m[17].cue, 'X01_Fletcher_M01_02877')
    check("55 is the Vendetta line (the cue is spelled so)", m and m[55].cue, 'X06_Vedetta_T01_03018')
    check("98 is the last new line", m and m[98].cue, 'X06_Thel-Uuthow_T01_02978')
    check("a table of another size is left alone", taunts.Merge({ orig[1] }), nil)
    -- the game's own table, in the game, by what a typed number does
    local sent = {}
    local realSend = G.SessionSendChatMessage
    G.SessionSendChatMessage = function(msg) table.insert(sent, msg) end
    local chatModule = import('/lua/ui/game/taunt.lua')
    if vanilla then
        check("Vanilla: the table is the game's (nothing merged)", rawget(taunts, 'Live'), nil)
        check("Vanilla: /64 is a taunt", chatModule.CheckForAndHandleTaunt('/64'), true)
        check("Vanilla: /64 is sent", table.getn(sent), 1)
        chatModule.CheckForAndHandleTaunt('/65')
        chatModule.CheckForAndHandleTaunt('/98')
        check("Vanilla: /65 and /98 are no taunts, nothing more is sent", table.getn(sent), 1)
    else
        local live = taunts.Live
        check("the game's table was rebuilt", live ~= nil, true)
        local n = 0
        if live then for _ in live do n = n + 1 end end
        check("it has 98 lines", n, 98)
        check("17 in the game is the new Fletcher line", live and live[17] and live[17].cue, 'X01_Fletcher_M01_02877')
        check("23 in the game is the old Rhiza (the game's 17th)", live and live[23] and string.find(live[23].text, 'Rhiza', 1, true) ~= nil, true)
        check("5 is still Hall's", live and live[5] and string.find(live[5].text, 'Hall', 1, true) ~= nil, true)
        check("/98 is a taunt", chatModule.CheckForAndHandleTaunt('/98'), true)
        check("and is sent with its number", sent[1] and sent[1].Taunt == true and sent[1].data == 98, true)
        local before = table.getn(sent)
        chatModule.CheckForAndHandleTaunt('/99')
        check("/99 is no taunt: nothing is sent", table.getn(sent), before)
    end
    G.SessionSendChatMessage = realSend
    done()
end)
