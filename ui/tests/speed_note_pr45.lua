-- PR-45: a "game speed changed" message only when the speed really changed (builder online3, 2026-12-12).
--   tools/reforged_tests.ps1 -Test speed_note_pr45.lua -Options "GameSpeed=adjustable" -Frames 900   (adjustable)
--   ... -Options "GameSpeed=normal"   (fixed: no line, no change, in both modes)
-- Reforged: asking for the speed it already has says nothing. Vanilla keeps the original's lines (one for each ask).
-- (uimain's hook counts the speed lines it lets the game print in uimain.ReforgedSpeedAnnounced; Vanilla's count is the
--  engine's notes, counted here.)
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local reforged = not import('/moho64ui/reforged/mode.lua').Vanilla()
local allowed = (SessionGetScenarioInfo().Options or {}).GameSpeed == 'adjustable'
local uimain = import("/lua/ui/uimain.lua")
local heard = 0
local before = uimain.NoteGameSpeedChanged
uimain.NoteGameSpeedChanged = function(client, rate) heard = heard + 1; before(client, rate) end
local lines = 0
-- (what the game printed: the hook's count in Reforged, the engine's notes in Vanilla)
local function printed()
    if not reforged then return heard end
    local ok, n = pcall(function() return uimain.ReforgedSpeedAnnounced end)  -- (without the hook: every note is a line)
    return ok and n or heard
end
local function ask(rate)
    local p = printed()
    SetGameSpeed(rate)
    WaitSeconds(0.3)
    return printed() - p
end
ForkThread(function()
    WaitSeconds(5)
    LOG("TEST note: " .. (reforged and "Reforged" or "Vanilla") .. ", speed option adjustable: " .. tostring(allowed))
    local same = (reforged or not allowed) and 0 or 1
    check("asking for the speed it has (0): " .. (same == 0 and "no line" or "the original's line"), ask(0), same)
    check("+3 asked: one line when it changes, none when fixed", ask(3), allowed and 1 or 0)
    check("+3 asked: the speed " .. (allowed and "changes" or "stays"), GetGameSpeed(), allowed and 3 or 0)
    check("+3 asked again: " .. (same == 0 and "no line" or "the original's line"), ask(3), same)
    check("back to 0: one line when it changes, none when fixed", ask(0), allowed and 1 or 0)
    LOG("TEST done: " .. failed .. " failed")
    ExitGame()
end)
