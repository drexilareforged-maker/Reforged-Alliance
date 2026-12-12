-- Turrets need bones (rules/12-turret-bones.lua; builder bal, 2026-12-11): the sim's checks are
-- ui/tests/reforged_turrets_sim.lua (a test-only callback, TestTurrets, its runner adds to a scratch copy of the
-- fixes); this script starts them and waits for the end. It also checks the interface's own blueprints: the
-- Atlantis's (ues0401) missile racks are unturreted in either game.
-- Run: work/bal/tools/fact_tests_bal.ps1 -Test reforged_turrets.lua -SimTest reforged_turrets_sim.lua -Frames 8000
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
    local turreted = 0
    for _, w in (__blueprints.ues0401 and __blueprints.ues0401.Weapon) or {} do
        if string.find(w.Label or '', '^MissileRack') and w.Turreted == true then turreted = turreted + 1 end
    end
    check((reforged and '' or 'Vanilla: ') .. "the interface sees the Atlantis's missile racks unturreted", turreted, 0)
    local done = false
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestTurrets == 'done' then done = true end
    end
    SimCallback({ Func = 'TestTurrets', Args = {} })
    local waited = 0
    while not done and waited < 120 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the sim's checks reach the end", done, true)
    LOG("TEST done: " .. failed .. " failed here; see the sim's TEST lines")
end)
