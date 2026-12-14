-- [watch2] PR-65: a defeated player sees only what his team sees while an ally is still in the game. Seven armies (-Teams: the
-- player 1 with the allies 2-3, the enemies 4-7), observing allowed, cheats off, Reforged mode; the simulation's
-- part is watch_defeat_err_sim.lua (TestWdDefeat { army } = that army's OnDefeat). With -Vanilla the view is freed as
-- the original frees it (the defeat's seat), in Reforged it is not until the team is out.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function Seen()
    local info = SessionGetScenarioInfo()
    local w, h = 1024, 1024
    if info.size then w, h = info.size[1], info.size[2] end
    local get = rawget(_G, 'GetUnitsInRect')
    if not get then return -1 end
    local ok, list = pcall(get, Rect(0, 0, w, h))
    if not ok or not list then return -1 end
    local n = 0
    for _, u in list do
        local a = u:GetArmy()
        if a and a >= 4 then n = n + 1 end
    end
    return n
end
local function Defeat(army)
    SimCallback({Func = 'TestWdDefeat', Args = {army = army}}, false)
    local waited = 0
    while not GetArmiesTable().armiesTable[army].outOfGame and waited < 20 do WaitSeconds(0.5); waited = waited + 0.5 end
    check("army " .. army .. " is out", GetArmiesTable().armiesTable[army].outOfGame, true)
end
ForkThread(function()
    WaitSeconds(60)  -- (the AIs have built and scouted a little)
    local own = GetFocusArmy()
    local vanilla = (SessionGetScenarioInfo().Options or {}).ReforgedMode == 'vanilla'
    check("observing is allowed", SessionIsObservingAllowed(), true)
    local before = Seen()
    LOG("TEST info enemy units seen before the defeat: " .. before)
    Defeat(own)
    WaitSeconds(6)
    local watching = import("/lua/ui/game/gameresult.lua").RemasterWatchAfterDefeat
    if vanilla then
        check("Vanilla: the view stays the defeated army's", GetFocusArmy(), own)
    else
        check("allies are in: the view is still the team's", GetFocusArmy(), own)
        check("the watch state says the team", watching.state, 'team')
        pcall(SetFocusArmy, -1)
        WaitSeconds(2)
        check("no free view while an ally is in", GetFocusArmy(), own)
        pcall(SetFocusArmy, 3)  -- (army 4, an enemy)
        WaitSeconds(2)
        check("no enemy's view", GetFocusArmy(), own)
        pcall(SetFocusArmy, 1)  -- (army 2, an ally)
        WaitSeconds(2)
        check("(an ally's view is the team's too: not asked for here)", GetFocusArmy() == own or GetFocusArmy() == 1, true)
        local team = Seen()
        LOG("TEST info enemy units seen with allies in: " .. team)
        Defeat(2)
        WaitSeconds(4)
        check("one ally out, one in: still the team's view", GetFocusArmy() ~= -1, true)
        Defeat(3)
        local waited = 0
        while GetFocusArmy() ~= -1 and waited < 20 do WaitSeconds(0.5); waited = waited + 0.5 end
        check("the whole team out: the view is free", GetFocusArmy(), -1)
        WaitSeconds(3)
        local all = Seen()
        LOG("TEST info enemy units seen with the team out: " .. all)
        if all >= 0 then check("the free view sees more than the team did", all > team, true) end
    end
    check("the game goes on", SessionIsGameOver(), false)
    LOG("TEST done: " .. failed .. " failed")
end)
