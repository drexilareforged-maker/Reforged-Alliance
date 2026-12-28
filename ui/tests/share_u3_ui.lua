-- [U3] (bugs1, 2026-12-11) The interface's half of the U3 checks: the game's own lobby's new options (its LAN lobby:
-- our lobbyOptions.lua hook), the revealed start positions (/moho64ui/reforged/revealstarts.lua), and the share story in
-- the simulation (share_u3_sim.lua, started here with the test-only callback TestShareU3; its result comes back as
-- Sync.U3ShareDone). Run by work/bugs1/checks/run_test_u3.ps1 -Eight -Test share_u3_ui.lua -SimTest share_u3_sim.lua
-- -Options 'ReforgedReveal=on' -StopAtDone, and again with -Options 'ReforgedReveal=on;ReforgedMode=vanilla'.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed" (the simulation's too).
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

local simDone = nil
local G = getfenv(0)
local OnSyncBeforeTest = G.OnSync
G.OnSync = function()
    OnSyncBeforeTest()
    if Sync.U3ShareDone then simDone = Sync.U3ShareDone end
end

ForkThread(function()
    WaitSeconds(2)
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local vanilla = options.ReforgedMode == 'vanilla'
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game, ReforgedReveal " .. tostring(options.ReforgedReveal))
    SimCallback({ Func = 'TestShareU3', Args = {} }, false)

    -- the game's own lobby's options (its LAN lobby)
    local opts = import('/lua/ui/lobby/lobbyOptions.lua').globalOpts
    local by = {}
    for _, o in opts do by[o.key] = o end
    local share = by.ReforgedShare
    local keys = {}
    for _, v in (share and share.values or {}) do table.insert(keys, v.key) end
    check("LAN lobby: Share on Defeat's values, the first two where they were", table.concat(keys, ","), "allies,off,untildeath,partial,traitors,defectors,civilians")
    check("LAN lobby: Unit Cap on Defeat", by.ReforgedCapShare and by.ReforgedCapShare.values[1].key .. "," .. by.ReforgedCapShare.values[2].key .. "," .. by.ReforgedCapShare.values[3].key, "allies,all,none")
    check("LAN lobby: Giving Units", by.ReforgedGive and by.ReforgedGive.values[2].key, "nobuilders")
    local tips = import('/lua/ui/help/tooltips.lua').Tooltips
    check("LAN lobby: the two new options' tooltips", (tips.Lobby_Reforged_Cap_Share and tips.Lobby_Reforged_Give) and true or false, true)

    -- the revealed starts: shown in a Reforged game whose launcher drew revealed starts, for the first minute
    local RS = import('/moho64ui/reforged/revealstarts.lua')
    local starts = RS.Starts()
    check("revealed starts: every army's start found (eight)", table.getn(starts), 8)
    local named = 0
    local armies = GetArmiesTable().armiesTable
    for _, s in starts do
        for _, a in armies do if a.nickname == s.name then named = named + 1 break end end
    end
    check("revealed starts: each labelled with its army's name", named, 8)
    check("revealed starts: shown now", RS.Shown(), not vanilla and options.ReforgedReveal == 'on')
    check("revealed starts: the labels on the world view", RS.Labels(), RS.Shown() and 7 or 0)  -- (the player's own start has none: TODO 214)
    while GetGameTimeSeconds() < 62 do WaitSeconds(1) end
    WaitSeconds(1)
    check("revealed starts: gone after the first minute", RS.Shown(), false)

    -- the simulation's story
    local waited = 0
    while simDone == nil and waited < 120 do WaitSeconds(1) waited = waited + 1 end
    check("the simulation's share story finished", simDone ~= nil, true)
    LOG("TEST done: " .. (failed + (simDone or 0)) .. " failed")
end)
