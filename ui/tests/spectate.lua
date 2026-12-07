-- [supcom-fork] Spectating (SupCom 64, the user, 2026-11-29): "a spectate option so I can watch them all fight while
-- being able to see everything", and "select a player in game so I can only see what they see". A launched game of
-- two AI armies whose table makes the player its one observer (the launcher's skirmish with no slot of his:
-- Observers = { {OwnerID '1'} }, AllowObservers true). Checked: the player watches the whole map from the start (no
-- focus army, observing); the note that says how to switch comes; a click on an army's name in FAF's score list
-- shows that army only, a click on the other army's name switches to it, a click on the Observer line shows the whole
-- map again; the game runs on. Run it as tools/ui_tests.ps1's 'spectate.lua:2400:spectate'.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function waitFocus(army)
    local waited = 0
    while GetFocusArmy() ~= army and waited < 40 do
        WaitSeconds(0.1)
        waited = waited + 1
    end
    return GetFocusArmy()
end
-- the score list's line of an army (0: its Observer line), clicked as a player clicks it
local function lineOf(army)
    for _, line in import("/lua/ui/game/score.lua").controls.armyLines or {} do
        if line.armyID == army then return line end
    end
end
local function click(army)
    local line = lineOf(army)
    if not line then return false end
    line:HandleEvent({Type = "ButtonPress", Modifiers = {Left = true}})
    return true
end

ForkThread(function()
    WaitSeconds(2)
    check("the player is an observer from the start", IsObserver(), true)
    check("no focus army: the whole map", GetFocusArmy(), -1)
    check("observing is allowed, by the game's option", SessionIsObservingAllowed(), true)
    check("not a replay", SessionIsReplay(), false)
    local armies = 0
    for _, army in GetArmiesTable().armiesTable do
        if not army.civilian then armies = armies + 1 end
    end
    check("two armies play", armies, 2)
    local players = 0
    for _, army in GetArmiesTable().armiesTable do
        if army.human then players = players + 1 end
    end
    check("none of them is a human's", players, 0)

    local note = import("/lua/ui/game/gamemain.lua").SC64Spectating  -- (our hook's, in gamemain's module)
    local waited = 0
    while not (note and note.told) and waited < 100 do
        WaitSeconds(0.1)
        waited = waited + 1
    end
    check("the note says how to switch views", note and note.told, true)

    check("the score list has army 1's line", lineOf(1) ~= nil, true)
    check("and army 2's", lineOf(2) ~= nil, true)
    -- (FAF's score.lua puts its Observer line in the list only as it shows it, for a player with no focus army; a
    -- hidden panel, as in a run without a window, hides its lines with it)
    local obs = lineOf(0)
    check("and its Observer line, put in the list", obs ~= nil, true)
    local panel = import("/lua/ui/game/score.lua").controls.bg
    LOG("TEST note: the Observer line hidden " .. tostring(obs and obs:IsHidden()) .. ", the score panel hidden " ..
        tostring(panel and panel:IsHidden()))

    check("a click on army 2's name", click(2), true)
    check("shows army 2's view only", waitFocus(2), 2)
    check("which is not observing every army", IsObserver(), false)
    check("a click on army 1's name", click(1), true)
    check("switches to army 1's view", waitFocus(1), 1)
    check("a click on the Observer line", click(0), true)
    check("shows the whole map again", waitFocus(-1), -1)
    check("observing", IsObserver(), true)
    check("and army 2 once more", click(2) and waitFocus(2), 2)
    SetFocusArmy(-1)
    check("SetFocusArmy(-1) too", waitFocus(-1), -1)

    local before = GetGameTimeSeconds()
    WaitSeconds(2)
    check("the game runs on", GetGameTimeSeconds() > before and not SessionIsGameOver(), true)
    LOG("TEST done: " .. failed .. " failed")
end)
