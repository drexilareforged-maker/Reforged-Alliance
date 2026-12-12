-- [U4] (bugs1, 2026-12-11) The interface's half of the U4 checks: the restricted enhancements reach the interface (the
-- build menus leave them out: the game's own enhancementcommon.lua list), and the simulation's story
-- (restrict_u4_sim.lua, started here with the test-only callback TestRestrictU4; its result comes back as
-- Sync.U4RestrictDone). Run by work/bugs1/checks/run_test_u4.ps1 -Eight -Test restrict_u4_ui.lua -SimTest
-- restrict_u4_sim.lua -Restrict 'GUNSHIPST3,AMPHIBIOUS,T4,ENHTELEPORT,uel0201,ueb1103,uel0301,GAMEENDERS,NOSUCHTHING'
-- -Options 'CheatsEnabled=false' -StopAtDone, and again with ReforgedMode=vanilla. Every check logs "TEST ok ..." or
-- "TEST FAIL ..."; the last line is "TEST done: <n> failed" (the simulation's too).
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
    if Sync.U4RestrictDone then simDone = Sync.U4RestrictDone end
end

ForkThread(function()
    WaitSeconds(2)
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local vanilla = options.ReforgedMode == 'vanilla'
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game, cheats " .. tostring(options.CheatsEnabled))
    SimCallback({ Func = 'TestRestrictU4', Args = {} }, false)
    local listed = {}
    for _, e in import('/lua/enhancementcommon.lua').GetRestricted() or {} do listed[e] = true end
    check("the interface's restricted enhancements hold Teleporter", listed.Teleporter or false, not vanilla)
    check("and TeleporterRemove", listed.TeleporterRemove or false, not vanilla)
    check("and not the shield", listed.Shield or false, false)
    local waited = 0
    while simDone == nil and waited < 120 do WaitSeconds(1) waited = waited + 1 end
    check("the simulation's restriction story finished", simDone ~= nil, true)
    LOG("TEST done: " .. (failed + (simDone or 0)) .. " failed")
end)
