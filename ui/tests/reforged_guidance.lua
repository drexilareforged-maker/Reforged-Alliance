-- The missile guidance helper (the clean-room balance table's "weapon added" rows, F-bal-023; builder bal,
-- 2026-12-11): the sim's checks are ui/tests/reforged_guidance_sim.lua (a test-only callback, TestGuidance, its runner
-- adds to a scratch copy of the fixes); this script starts them and waits for the end. It also checks the interface's
-- own blueprints: the helper is there in a Reforged game (what the unit view lists) and not in a Vanilla one.
-- Run: work/bal/tools/fact_tests_bal.ps1 -Test reforged_guidance.lua -SimTest reforged_guidance_sim.lua -Frames 12000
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

local function has(id, label)
    for _, w in (__blueprints[id] and __blueprints[id].Weapon) or {} do
        if w.Label == label then return true end
    end
    return false
end

ForkThread(function()
    WaitSeconds(5)
    local reforged = (SessionGetScenarioInfo().Options or {}).ReforgedMode ~= 'vanilla'
    for _, id in { 'uaa0104', 'uaa0107', 'uea0107', 'ura0107', 'xsa0107' } do
        check((reforged and '' or 'Vanilla: ') .. 'the interface sees ' .. id .. "'s guidance helper: " .. tostring(reforged),
            has(id, 'GuidanceHelper'), reforged)
    end
    local done = false
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestGuidance == 'done' then done = true end
    end
    SimCallback({ Func = 'TestGuidance', Args = {} })
    local waited = 0
    while not done and waited < 300 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the sim's checks reach the end", done, true)
    LOG("TEST done: " .. failed .. " failed here; see the sim's TEST lines")
end)
