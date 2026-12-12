-- The error fix of Watch after Defeat (ui/data/stock/hook/lua/ui/game/gameresult.lua and the simulation's half, block 7 of
-- data/fixes-stock/hook/lua/aibrain.lua). With observing allowed (AllowObservers true, as the launcher always sends it) the
-- defeat of the player's army must raise no error in the interface (the original's tabs.lua has no FocusArmyChanged and
-- its module's strict globals raise on a read of one; the hook reads it with rawget), the rest of that beat's OnSync must
-- run, and in a Reforged game the player's view is then freed over the whole map (the simulation takes the player's seat
-- off the defeated army). A Vanilla game: the view stays (the original's way: nothing frees it).
-- Run it with watch_defeat_err_sim.lua as the simulation's part (-SimTest) in a launched game of several armies (the
-- player's allies and enemies, Easy AIs), cheats off, observing allowed. The run's driver counts the lines "Error running
-- lua script" and "nonexistent global" in the log: both must be none.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
-- (the beats whose Sync had a game result and whose OnSync ran through to its end)
local resultBeats, finishedBeats = 0, 0
local OnSyncBeforeTest = OnSync
function OnSync()
    local had = Sync.GameResult and table.getn(Sync.GameResult) > 0
    if had then resultBeats = resultBeats + 1 end
    OnSyncBeforeTest()
    if had then finishedBeats = finishedBeats + 1 end
end
ForkThread(function()
    WaitSeconds(8)
    local own = GetFocusArmy()
    local vanilla = (SessionGetScenarioInfo().Options or {}).ReforgedMode == 'vanilla'
    check("observing is allowed", SessionIsObservingAllowed(), true)
    check("the player's seat commands his army", IsObserver(), false)
    SimCallback({Func = 'TestWdDefeat', Args = {army = own}}, false)
    local waited = 0
    while not GetArmiesTable().armiesTable[own].outOfGame and waited < 20 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the player's army is out of the game", GetArmiesTable().armiesTable[own].outOfGame, true)
    local watching = import("/lua/ui/game/gameresult.lua").RemasterWatchAfterDefeat
    waited = 0
    while watching and watching.state ~= 'watching' and waited < 30 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the defeat's beat was seen by OnSync", resultBeats >= 1, true)
    check("and OnSync went through to its end every time", finishedBeats, resultBeats)
    check("the game goes on for the others", SessionIsGameOver(), false)
    if vanilla then
        check("Vanilla: the view stays the defeated army's (the original's way)", tostring(watching and watching.state) .. " " .. tostring(GetFocusArmy()), "kept " .. own)
    else
        check("the view is freed over the whole map", tostring(watching and watching.state) .. " " .. tostring(GetFocusArmy()), "watching -1")
        check("which is observing", IsObserver(), true)
    end
    local before = GetGameTimeSeconds()
    WaitSeconds(6)  -- (the announcement of the freed view runs 4 seconds: its frames must raise nothing)
    check("the game still runs", GetGameTimeSeconds() > before, true)
    LOG("TEST done: " .. failed .. " failed")
end)
