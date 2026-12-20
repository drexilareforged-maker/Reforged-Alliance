-- [camp1] (2026-12-20) The campaign's progress needs a profile (ui/data/reforged/campaignprofile.lua; a player: "The mission
-- list screen is unavailable after first mission is done. I can't start from mission 2."): the launcher's campaign
-- buttons skip the original's main menu, which makes a player create a profile, and without one the win of operation 1
-- was written nowhere. TEST ONLY. One file for the front end and the game, in two phases, each its own run on a scratch
-- preferences file (Game.prefs; --prefs, never the player's), the second on what the first left:
--   play   moho64ui --stage frontend --lua F --game-lua F ... -- /campaign new|continue|select /profphase play
--            [/campmode reforged|vanilla]: the operation 1 launched as the briefing's Launch button does (as
--            ui/tests/campaign.lua), its end as the simulation hands it (Sync.OperationComplete, won on Medium); the
--            profile must note the win and the next operation's briefing must wait.
--   after  the same command line with /profphase after: a front end that starts as the launcher starts it.
--   /profmade created|have|none   what campaignprofile.Ensure must have answered at the start ('none': not called)
--   /profexpect <opID>            continue and new: the operation whose briefing the start opened
--   /proffinished <ids>           the operations IsOperationFinished('uef') finds won, comma separated ('' for none)
--   /profnames <names>            the profiles' names, in order, after the start ('' skips the check)
--   /proflast <id>                play: the last operation won after operation 1's end (default X1CA_001; a profile
--                                 that had more won before keeps it)
-- Select: the original's Select Operation screen shows its timeline film on a profile's first visit and notes it in the
-- profile (ViewedTimeline); with no profile it could not, so the screen never got past the film: a visit must leave the
-- note. A profile that already had one stays as it is.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function Arg(name, default)
    local a = GetCommandLineArg and GetCommandLineArg(name, 1)
    local v = type(a) == 'table' and a[1] or default
    if v == '-' then v = '' end
    return v
end
local phase = Arg('/profphase', 'after')
local how = Arg('/campaign', 'none')
local Prefs = import('/lua/user/prefs.lua')
local CM = import('/lua/ui/campaign/campaignmanager.lua')
local ok, module = pcall(import, '/moho64ui/reforged/campaignprofile.lua')
if not ok then module = {} end  -- (a build without the fix: the checks below say so)

local function Names()
    local names = {}
    for _, p in GetPreference('profile.profiles') or {} do table.insert(names, p.Name) end
    return table.concat(names, ",")
end
local function Finished()
    local ids = {}
    for _, id in CM.campaignSequence.uef do
        if CM.IsOperationFinished('uef', id) then table.insert(ids, id) end
    end
    return table.concat(ids, ",")
end

if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    -- the front end, as the launcher's start left it
    local made = Arg('/profmade', 'created')
    check("a profile is current after the start", type(Prefs.GetCurrentProfile()) == 'table', true)
    check("what the start did about the profile", module.Last or 'none', made)
    local names = Arg('/profnames', '')
    if names ~= '' then check("the profiles, in order", Names(), names) end
    if how == 'new' or how == 'continue' then
        local want = Arg('/profexpect', 'X1CA_001')
        check("the start opened the briefing of", module.Started and module.Started.opID, want)
    elseif how == 'select' then
        check("the Select Operation screen's first visit is noted in the profile", Prefs.GetFromCurrentProfile('ViewedTimeline'), true)
    end
    if phase == 'after' then
        check("the operations won, as the profile has them", Finished(), Arg('/proffinished', ''))
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    -- phase play: operation 1 launched as the briefing's Launch button does
    local file = "/maps/X1CA_001/X1CA_001_scenario.lua"
    local scenario = import("/lua/ui/maputil.lua").LoadScenario(file)
    local info = import("/lua/singleplayerlaunch.lua").SetupCampaignSession(scenario, 2, 1,
        {opKey = "X1CA_001", campaignID = "uef", difficulty = 2}, false)
    if Arg('/campmode', 'reforged') == 'vanilla' then info.scenarioInfo.Options.ReforgedMode = 'vanilla' end
    local started, err = pcall(LaunchSinglePlayerSession, info)
    if not started then LOG("TEST note: " .. tostring(err)) end
    check("LaunchSinglePlayerSession starts operation 1", started, true)
    SetPreference('moho64ui_test_campprofile_failed', failed)  -- (the game's state counts on from here)
else
    failed = GetPreference('moho64ui_test_campprofile_failed', 0)
    ForkThread(function()
        WaitSeconds(6)
        check("a campaign session is running", SessionGetScenarioInfo().type, "campaign")
        check("in the mode asked for", SessionGetScenarioInfo().Options.ReforgedMode == 'vanilla' and 'vanilla' or 'reforged', Arg('/campmode', 'reforged'))
        local before = GetPreference('profile.current')
        local opData = import("/maps/X1CA_001/X1CA_001_operation.lua").operationData
        -- (the table ScenarioFramework.EndOperation makes: the operation's key, the campaign, the difficulty)
        Sync.OperationComplete = {opKey = "X1CA_001", success = true, difficulty = 2, allPrimary = true, allSecondary = false,
                                  campaignID = "uef", allBonus = false, faction = "uef", opData = opData}
        local ended, why = pcall(OnSync)
        if not ended then LOG("TEST note: " .. tostring(why)) end
        check("the operation's end reaches the interface", ended, true)
        check("a profile is current when the operation ends", type(Prefs.GetCurrentProfile()) == 'table', true)
        check("the current profile did not change by the end", GetPreference('profile.current'), before or GetPreference('profile.current'))
        local camp = Prefs.GetFromCurrentProfile("campaign") or {}
        local noted = camp.uef and camp.uef.X1CA_001 and camp.uef.X1CA_001[2]
        check("the profile notes operation 1 won (all primary objectives)", noted and noted.allPrimary, true)
        check("operation 1 counts as finished", CM.IsOperationFinished('uef', 'X1CA_001'), true)
        check("operation 2 can be chosen", CM.IsOperationSelectable('uef', 'X1CA_002'), true)
        check("the last operation won", CM.GetLastCompletedOperation('uef'), Arg('/proflast', 'X1CA_001'))
        local nextOp = GetFrontEndData("NextOpBriefing")
        check("the next operation's briefing waits", type(nextOp) == "table" and nextOp.opID, "X1CA_002")
        LOG("TEST done: " .. failed .. " failed")
    end)
end
