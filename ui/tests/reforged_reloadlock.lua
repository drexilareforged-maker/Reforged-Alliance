-- The reload lock of missile and torpedo defences and the table's data rows of F-sim-608/529/603/702/610 plus the
-- Atlantis's fourth rack (builder bal, 2026-12-11): the sim's checks are ui/tests/reforged_reloadlock_sim.lua (a test-only
-- callback, TestReloadLock, its runner adds to a scratch copy of the fixes); this script starts them and waits for the
-- end. It also checks the interface's own blueprints: the marked weapons and the claws' rows are there in a Reforged game.
-- Run: work/bal/tools/fact_tests_bal.ps1 -Test reforged_reloadlock.lua -SimTest reforged_reloadlock_sim.lua -Frames 12000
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
    local reforged = (SessionGetScenarioInfo().Options or {}).ReforgedMode ~= 'vanilla'
    local marked = 0
    for id, bp in __blueprints do
        if type(id) == 'string' and bp.Weapon and bp.BlueprintId == id then
            for _, w in bp.Weapon do
                if w.ReforgedOffWhileReloading then marked = marked + 1 end
            end
        end
    end
    check((reforged and '' or 'Vanilla: ') .. 'the interface sees the marked weapons: ' .. (reforged and '40' or 'none'),
        marked, reforged and 40 or 0)
    local done = false
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestReloadLock == 'done' then done = true end
    end
    SimCallback({ Func = 'TestReloadLock', Args = {} })
    local waited = 0
    while not done and waited < 300 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the sim's checks reach the end", done, true)
    LOG("TEST done: " .. failed .. " failed here; see the sim's TEST lines")
end)
