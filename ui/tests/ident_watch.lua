-- [trails] [birdsgrass] The identity runs' camera (ours, 2026-12-09): no orders, no sim callbacks, only the camera, so that
-- the game is the simulation's own (work/trails/ident/ident_fight.lua sets up its fight) and each beat's fingerprint can be
-- set beside another build's. The camera looks at the fight east of the player's commander from three heights in turn
-- (30, 55, 14), a second each, the trails, the birds and the grass drawn there; after IdentSeconds (240) of game time it
-- says "TEST done" and leaves the program (ExitApplication: the game ended as a player's would, its records written whole).
ForkThread(function()
    WaitSeconds(2)
    local cdr = GetArmyAvatars()[1]
    if not cdr then LOG("TEST FAIL: no commander") return end
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local seconds = tonumber(o.IdentSeconds or '') or 240
    local home = cdr:GetPosition()
    local at = { home[1] + 29, home[2], home[3] + 16 }
    local zooms = { 30, 55, 14 }
    local n = 0
    while GetGameTimeSeconds() < seconds do
        n = n + 1
        GetCamera('WorldCamera'):SnapTo(at, { 1.57, 1.0, 0 }, zooms[math.mod(n, 3) + 1])
        WaitSeconds(1)
    end
    LOG(string.format("TEST note: the game at %.1f s, tick %d", GetGameTimeSeconds(), GameTick and GameTick() or -1))
    LOG("TEST done")
    WaitSeconds(0.5)
    if ExitApplication then ExitApplication() end
end)
