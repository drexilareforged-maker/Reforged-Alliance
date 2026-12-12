-- The weapons the Reforged balance adds to five units of the game's own (rules/11-added-weapons.lua; builder bal,
-- 2026-12-12): the sim's checks are ui/tests/reforged_addedweapons_sim.lua (a test-only callback, TestAddedWeapons,
-- its runner adds to a scratch copy of the fixes); this script starts them and waits for the end.
-- Run: work/bal/tools/fact_tests_bal.ps1 -Test reforged_addedweapons.lua -SimTest reforged_addedweapons_sim.lua -Frames 30000
-- (a game with cheats on a scratch profile; -Options 'ReforgedMode=vanilla' for the Vanilla game).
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
    local done = false
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestAddedWeapons == 'done' then done = true end
    end
    SimCallback({ Func = 'TestAddedWeapons', Args = {} })
    local waited = 0
    while not done and waited < 600 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the sim's checks reach the end", done, true)
    LOG("TEST done: " .. failed .. " failed here; see the sim's TEST lines")
end)
