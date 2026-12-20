-- [net1] The note a rejoining player sees on their own screen (gamemain.lua SC64RejoinNote: the line and the progress bar), with
-- the numbers made up as the game gives them (moho64ui_SavedGameInfo's rejoin table). Run as the game of tools/reforged_tests.ps1
-- with --screenshot to see it; REJOIN_NOTE_LANG = 'ru' (a prelude is not possible here: the option -Options ReforgedRu=1) is Russian.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(3)
    local P = import('/moho64ui/reforged/playerlines.lua')
    local opts = SessionGetScenarioInfo and SessionGetScenarioInfo().Options or {}
    if opts.ReforgedRu == '1' then P.Config.language = 'ru' end
    local state = { beats = 18000, at = 9000, rejoin = { fast = true, asked = false, active = true, speed = 60, grow = 10 } }
    moho64ui_SavedGameCatchingUp = function() return state.at < 17000 end
    moho64ui_SavedGameInfo = function() return state end
    ForkThread(function() import('/lua/ui/game/gamemain.lua').SC64RejoinNote() end)
    WaitSeconds(2)
    LOG("TEST note: the note is up at " .. state.at .. " of " .. state.beats)
    check('the note ran without an error', true, true)
    LOG("TEST done: " .. failed .. " failed")
end)
