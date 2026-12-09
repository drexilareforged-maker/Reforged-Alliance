-- [supcom-fork] The score panel's real game speed (2026-12-01; ui/data/stock/hook/lua/ui/game/score.lua). Run with the
-- game speed adjustable:
--   tools/reforged_tests.ps1 -Test real_speed.lua -Options "GameSpeed=adjustable" -Frames 9000
-- The speed asked for goes to +10; the clock then says it as the original does ("00:00:12 (+10)") and our score board's
-- game speed line both, the real one measured ("Game speed +10, Real +N" in State.speed, since 2026-12-08: in the clock
-- it ran under the unit count), the
-- real one never above what was asked (a run without a window takes its frames' fixed time as the PC's clock, so
-- the number itself is the run's, not a PC's).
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
    WaitSeconds(6)
    local score = import("/lua/ui/game/score.lua")
    check("the score panel's clock is there", score.controls ~= nil and score.controls.time ~= nil, true)
    ConExecute("WLD_GameSpeed 10")
    WaitSeconds(6)
    local text = score.controls.time and score.controls.time:GetText() or ""
    LOG("TEST note: the clock says " .. tostring(text) .. ", game speed " .. tostring(GetGameSpeed()))
    check("the clock says the speed asked for, as the original", string.find(text, "%(%+10%)$") ~= nil, true)
    local head = import("/moho64ui/reforged/hud.lua").State.speed or ""
    LOG("TEST note: the board's game speed line says " .. head)
    check("the game speed line says the speed asked for and the real one", string.find(head, "^Game speed %+10, Real [%+%-]%d+$") ~= nil, true)
    local real = score.ReforgedRealSpeed and score.ReforgedRealSpeed.real
    check("a real speed was measured", type(real), "number")
    check("the real speed is never above the one asked for", type(real) == "number" and real <= 10.5, true)
    ConExecute("WLD_GameSpeed 0")
    WaitSeconds(6)
    text = score.controls.time:GetText() or ""
    LOG("TEST note: back at normal speed the clock says " .. tostring(text))
    check("at normal speed it says +0 asked", string.find(text, "%(%+0%)$") ~= nil, true)
    head = import("/moho64ui/reforged/hud.lua").State.speed or ""
    LOG("TEST note: back at normal speed the game speed line says " .. head)
    check("the game speed line follows the speed asked for", string.find(head, "^Game speed %+0") ~= nil, true)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(0.5)
    ExitApplication()
end)
