-- [campsave] (2026-12-14, PR-68 second part) TEST ONLY: saving and loading a campaign mission. The same file serves the front
-- end and the game:
--   moho64ui --stage frontend --lua camp_save.lua --game-lua camp_save.lua ... -- /csop X1CA_001 [/csmode vanilla]
--            [/cssave 300,700,1200] [/csend 7200] [/csforce 500] [/csfaction uef]
--   (a game: the operation launched as the briefing's Launch button does; the faction chosen; /csforce: at that tick the
--    test's CampTest 'm1' forces the first mission's goal (X1CA_001); at each /cssave tick a save "campsave_<tick>";
--    "TEST done" at /csend)
--   moho64ui --load <save> --game-lua camp_save.lua -- /csend 7200 ...   (the save continued: the catch-up's facts, then
--    the same play to /csend: the faction chosen if asked again, CampTest at /csforce if the save had none)
-- Every beat after the catch-up the interface's operation events are logged "CSEV <tick> <what>", and at the end the
-- simulation's state (CampSaveState, camp_save_sim.lua) as "CSSTATE" lines, to be set beside the run that was never saved.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function Arg(name, default)
    local a = GetCommandLineArg and GetCommandLineArg(name, 1)
    return type(a) == 'table' and a[1] or default
end
local opKey = Arg('/csop', 'X1CA_001')
local mode = Arg('/csmode', 'reforged')
local faction = Arg('/csfaction', 'uef')
local difficulty = tonumber(Arg('/csdiff', '2')) or 2
local saves = {}
for t in string.gfind(Arg('/cssave', ''), '%d+') do table.insert(saves, tonumber(t)) end
local endAt = tonumber(Arg('/csend', '3000')) or 3000
local forceAt = tonumber(Arg('/csforce', '0')) or 0

if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    local scenario = import("/lua/ui/maputil.lua").LoadScenario("/maps/" .. opKey .. "/" .. opKey .. "_scenario.lua")
    local info = import("/lua/singleplayerlaunch.lua").SetupCampaignSession(scenario, difficulty, 1,
        {opKey = opKey, campaignID = faction, difficulty = difficulty}, false)
    if mode == 'vanilla' then info.scenarioInfo.Options.ReforgedMode = 'vanilla' end
    check("an operation writes its replay (createReplay)", info.createReplay, true)
    local ok, err = pcall(LaunchSinglePlayerSession, info)
    if not ok then LOG("TEST note: " .. tostring(err)) end
    check("LaunchSinglePlayerSession starts " .. opKey, ok, true)
    return
end

local savedInfo = rawget(_G, 'moho64ui_SavedGameInfo') and moho64ui_SavedGameInfo()
local loaded = savedInfo ~= nil

-- the operation's events as the interface gets them (after the catch-up: what the game's own scripts are given)
do
    local OnSyncBeforeTest = OnSync
    function OnSync()
        OnSyncBeforeTest()
        if moho64ui_SavedGameCatchingUp() then return end
        local t = GameTick()
        if Sync.PlayMFDMovie then LOG("CSEV " .. t .. " movie " .. tostring(Sync.PlayMFDMovie[1])) end
        if Sync.NISMode then LOG("CSEV " .. t .. " nis " .. tostring(Sync.NISMode)) end
        if Sync.RequestPlayerFaction then LOG("CSEV " .. t .. " faction asked") end
        if Sync.ObjectivesTable and next(Sync.ObjectivesTable) then
            local names = {}
            for k, o in Sync.ObjectivesTable do table.insert(names, tostring(k) .. ':' .. tostring(type(o) == 'table' and o.title or '?')) end
            table.sort(names)
            LOG("CSEV " .. t .. " objectives " .. table.concat(names, ' '))
        end
        if Sync.ObjectivesUpdateTable and next(Sync.ObjectivesUpdateTable) then
            local names = {}
            for _, u in Sync.ObjectivesUpdateTable do
                if type(u) == 'table' then table.insert(names, tostring(u.tag) .. '=' .. tostring(u.updateField) .. ':' .. tostring(type(u.updateData) == 'table' and '{}' or u.updateData)) end
            end
            table.sort(names)
            LOG("CSEV " .. t .. " objupdate " .. table.concat(names, ' '))
        end
        if Sync.CameraRequests then
            for _, r in Sync.CameraRequests do
                if type(r) == 'table' and r.Callback then LOG("CSEV " .. t .. " camera " .. tostring(r.Type or (r.Marker and 'marker') or '?')) end
            end
        end
    end
    local SimCallbackBeforeTest = SimCallback
    SimCallback = function(c, sel)
        if type(c) == 'table' and not moho64ui_SavedGameCatchingUp() then LOG("CSEV " .. GameTick() .. " answer " .. tostring(c.Func)) end
        return SimCallbackBeforeTest(c, sel)
    end
end

-- the faction button, caught as made (X1CA_001 asks for a faction)
local UIUtil = import("/lua/ui/uiutil.lua")
local makeButton = UIUtil.CreateButton
local factionButton = nil
UIUtil.CreateButton = function(parent, up, a, b, c, d, e, f)
    local button = makeButton(parent, up, a, b, c, d, e, f)
    if type(up) == "string" and string.find(up, "logo-" .. faction .. "_btn_up", 1, true) then factionButton = button end
    return button
end

local function SaveAt(tick)
    if Arg("/csallow", "0") == "1" then import("/lua/ui/game/gamemain.lua").SC64SavableOperations[opKey] = true end
    local called, worked, text = false, nil, nil
    local profile = import('/lua/user/prefs.lua').GetCurrentProfile().Name
    local name = 'campsave_' .. tick
    local path = GetSpecialFilePath(profile, name, 'SaveGame')
    InternalSaveGame(path, name, function(w, e) called = true worked = w text = e end)
    -- [fix-camp2] a save asked for inside a cutscene or a transmission is refused (gamemain.lua SC64CutsceneBusy): it is asked again
    -- until it is taken, and each refusal is a line CSREFUSED (the save is then made at the first moment the game allows it)
    if called and worked ~= true and text and string.find(text, 'cutscene or a transmission', 1, true) then
        LOG("CSREFUSED " .. tick .. " " .. tostring(GameTick()) .. " nis " .. tostring(import('/lua/ui/game/gamemain.lua').IsNISMode()) .. " head " .. tostring(import('/lua/ui/game/missiontext.lua').IsHeadPlaying()))
        return false
    end
    check("the save at tick " .. tick .. " is written", called and worked == true, true)
    if text then LOG("TEST note: " .. tostring(text)) end
    LOG("CSSAVE " .. tick .. " " .. tostring(GameTick()) .. " " .. tostring(path))
    return true
end

ForkThread(function()
    LOG("TEST note: " .. opKey .. (loaded and " continued from a save" or " played") .. ", " .. mode)
    if loaded then
        LOG(string.format("CSLOAD beats %s at %s catchingUp %s", tostring(savedInfo.beats), tostring(savedInfo.at), tostring(savedInfo.catchingUp)))
        for k, v in savedInfo.callbacks or {} do LOG("CSLOAD callback " .. k .. " count " .. v.count .. " last " .. v.last) end
        local started = CurrentTime()
        while moho64ui_SavedGameCatchingUp() do WaitSeconds(0.1) end
        LOG(string.format("CSLOAD caught up at tick %d after %.1f s (wall clock)", GameTick(), CurrentTime() - started))
        check("the save has caught up at its own end", GameTick() >= savedInfo.beats - 1, true)
        if Arg('/csspeed', '0') ~= '0' then  -- ([speedsave] TODO 152: the speed keys in a continued operation)
            check("the speed before a key", GetSimRate(), 0)
            for i = 1, 3 do ConExecute("WLD_IncreaseSimRate") end
            WaitSeconds(0.3)
            check("three times faster: +3", GetSimRate(), 3)
            ConExecute("WLD_DecreaseSimRate")
            WaitSeconds(0.3)
            check("one slower: +2", GetSimRate(), 2)
            ConExecute("WLD_ResetSimRate")
            WaitSeconds(0.3)
            check("reset: 0", GetSimRate(), 0)
        end
    end
    local forced = loaded and savedInfo.callbacks and (savedInfo.callbacks.CampTest ~= nil or savedInfo.callbacks.CampForce2 ~= nil)
    local factionDone = loaded and savedInfo.callbacks and savedInfo.callbacks.FactionSelection ~= nil
    local nextSave = 1
    while GameTick() < endAt do
        if factionButton and not factionDone then
            WaitSeconds(1)
            LOG("CSEV " .. GameTick() .. " faction clicked")
            factionButton.OnClick(factionButton)
            factionDone = true
            factionButton = nil
        end
        if forceAt > 0 and not forced and GameTick() >= forceAt then
            forced = true
            if opKey == "X1CA_001" then SimCallback({Func = "CampTest", Args = {what = "m1", seconds = 60}})
            else SimCallback({Func = "CampForce2", Args = {}}) end
        end
        if not loaded and saves[nextSave] and GameTick() >= saves[nextSave] then
            if SaveAt(saves[nextSave]) then nextSave = nextSave + 1 end
        end
        WaitSeconds(0.1)
    end
    UIUtil.CreateButton = makeButton
    SimCallback({Func = "CampSaveState", Args = {tag = 'end'}})
    WaitSeconds(1)
    LOG("TEST done: " .. failed .. " failed (in the interface; the simulation's TEST lines count too)")
end)
