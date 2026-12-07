-- [supcom-fork] A player can't take another army's view while his own army plays (SupCom 64, 2026-11-30): in a game
-- of his, observing not allowed, cheats off, a click on the enemy's name in FAF's score list (the console's
-- SetFocusArmy) and SetFocusArmy are refused, as the original's ValidateFocusArmyRequest refuses them (REQUESTS.md,
-- ui 58). In a network game the same click would show a player every army's units. Run it as tools/ui_tests.ps1's
-- 'focus_refused.lua:1500:plain' (the launcher's session: the player against M28, AllowObservers false).
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function click(army)
    for _, line in import("/lua/ui/game/score.lua").controls.armyLines or {} do
        if line.armyID == army then
            line:HandleEvent({Type = "ButtonPress", Modifiers = {Left = true}})
            return true
        end
    end
    return false
end

ForkThread(function()
    WaitSeconds(2)
    local options = SessionGetScenarioInfo().Options or {}
    LOG("TEST note: AllowObservers " .. tostring(options.AllowObservers) .. ", CheatsEnabled " .. tostring(options.CheatsEnabled) ..
        ", local source " .. tostring(SessionGetLocalCommandSource()))
    check("the player looks through his army", GetFocusArmy(), 1)
    check("observing is not allowed", SessionIsObservingAllowed(), false)
    check("a click on the enemy's name", click(2), true)
    WaitSeconds(1.5)
    check("is refused: still his own army's view", GetFocusArmy(), 1)
    SetFocusArmy(-1)
    WaitSeconds(1.5)
    check("SetFocusArmy(-1) is refused too", GetFocusArmy(), 1)
    ConExecute("SetFocusArmy 1")
    WaitSeconds(1.5)
    check("and the console's SetFocusArmy 1", GetFocusArmy(), 1)
    -- (later in the game too: once the commanders are in and the AI plays)
    while GetGameTimeSeconds() < 20 do WaitSeconds(0.5) end
    check("at 20 s a click on the enemy's name", click(2), true)
    WaitSeconds(1.5)
    check("is still refused", GetFocusArmy(), 1)
    LOG("TEST done: " .. failed .. " failed")
end)
