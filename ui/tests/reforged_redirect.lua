-- The missile redirector (clean-room sim.md F-sim-362, F-sim-539; builder bal, 2026-12-11): the sim's checks are
-- ui/tests/reforged_redirect_sim.lua (a test-only callback, TestRedirect, its runner adds to a scratch copy of the
-- fixes); this script starts them and waits for the end. It also checks the interface's own blueprints: the redirector
-- is there in a Reforged game (what the unit view lists), and the ships' Zapper in a Vanilla one.
-- Run: work/bal/tools/fact_tests_bal.ps1 -Test reforged_redirect.lua -SimTest reforged_redirect_sim.lua -Frames 30000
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
        -- (a weapon the balance takes away stays in the list, marked Reforged.Removed)
        if w.Label == label and not (w.Reforged and w.Reforged.Removed) then return true end
    end
    return false
end

ForkThread(function()
    WaitSeconds(5)
    local reforged = (SessionGetScenarioInfo().Options or {}).ReforgedMode ~= 'vanilla'
    for _, id in { 'url0303', 'urs0202', 'urs0303' } do
        check((reforged and '' or 'Vanilla: ') .. 'the interface sees ' .. id .. "'s redirector: " .. tostring(reforged),
            has(id, 'MissileRedirect'), reforged)
    end
    for _, id in { 'urs0202', 'urs0303' } do
        check((reforged and '' or 'Vanilla: ') .. 'the interface sees ' .. id .. "'s Zapper in use: " .. tostring(not reforged),
            has(id, 'Zapper'), not reforged)
    end
    local done = false
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestRedirect == 'done' then done = true end
    end
    SimCallback({ Func = 'TestRedirect', Args = {} })
    local waited = 0
    while not done and waited < 700 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the sim's checks reach the end", done, true)
    LOG("TEST done: " .. failed .. " failed here; see the sim's TEST lines")
end)
