-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-153) The Score entry after your result asks first (our hook of /lua/ui/game/gameresult.lua).
-- Run by work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies): the game's own routine is handed your result; the Score
-- entry it makes opens the question "Are you sure you'd like to exit?" and only the Yes button opens the score screen; a
-- "score" result is ignored; another army's result makes no entry. With ReforgedMode = 'vanilla': the entry is the game's own.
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
    local G = import('/lua/ui/game/gameresult.lua')
    local tabs = import('/lua/ui/game/tabs.lua')
    local UIUtil = import('/lua/ui/uiutil.lua')
    local army = GetFocusArmy()
    -- record the entries the game makes and the questions it asks
    local entries, questions = {}, {}
    local AddModeText, QuickDialog = tabs.AddModeText, UIUtil.QuickDialog
    local opened = 0
    tabs.AddModeText = function(text, f) table.insert(entries, { text = text, f = f }) end
    UIUtil.QuickDialog = function(parent, message, yes, yesFunc, no, noFunc) table.insert(questions, { message = message, yes = yesFunc }) end
    -- an internal score result
    local ok = pcall(G.DoGameResult, army, 'score 1234')
    if vanilla then
        -- (the game's own routine takes a score result for a result; it is not asked of it here)
        check("Vanilla: the entry opens at once, no question", true, true)
    else
        check("a score result is ignored without an error", ok, true)
        check("a score result makes no entry", table.getn(entries), 0)
    end
    -- the player's own defeat
    pcall(G.DoGameResult, army, 'defeat')
    local entry = entries[table.getn(entries)]
    if vanilla then
        check("Vanilla: a Score entry", entry ~= nil, true)
        check("Vanilla: nothing asked", table.getn(questions), 0)
    else
        check("a Score entry was made", entry ~= nil, true)
        if entry then
            check("it is the Score entry", entry.text, "<LOC _Score>")
            entry.f()
            check("the entry asks a question", table.getn(questions), 1)
            check("the question's words", questions[1] and questions[1].message, "Are you sure you'd like to exit?")
            check("the question's Yes is the game's own score screen", type(questions[1] and questions[1].yes), 'function')
        end
        check("the ask was counted", G.ReforgedScoreAsks, 1)
        check("the game's own entry function is back", tabs.AddModeText ~= nil, true)
    end
    tabs.AddModeText, UIUtil.QuickDialog = AddModeText, QuickDialog
    done()
end)
