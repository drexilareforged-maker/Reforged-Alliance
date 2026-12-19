-- [camp3] (2026-12-18, PR-89 and PR-90) TEST ONLY: plays an operation (as camp_save.lua) and runs sim callbacks (camp_ops_pr89_sim.lua,
-- joined to a scratch SimCallbacks.lua) at given ticks: protect = the player's commander cannot die; list = the Seraphim's
-- factories; kill = every unit the player could target killed; status = the first objective's state; expect = TEST lines:
-- the first objective complete and the second mission begun.
--   X1CA_003: /c3 300:protect+2600:kill+3600:expect   (Reforged before the fix: the objective never completes; Vanilla completes)
--   X1CA_006: /c3 300:protect+4500:kill+6500:expect   (Reforged before the fix: the mission's script stops, no cutscene)
--   -- /csop X1CA_003 [/csmode vanilla] /c3 "1200:protect,1500:list,1600:kill,1800:status,2400:status" /csend 3000
local function Arg(name, default)
    local a = GetCommandLineArg and GetCommandLineArg(name, 1)
    return type(a) == 'table' and a[1] or default
end
local opKey = Arg('/csop', 'X1CA_003')
local mode = Arg('/csmode', 'reforged')
local faction = Arg('/csfaction', 'uef')
local difficulty = tonumber(Arg('/csdiff', '2')) or 2
local endAt = tonumber(Arg('/csend', '3000')) or 3000
local steps = {}
for tick, what in string.gfind(Arg('/c3', ''), '(%d+):(%a+)') do table.insert(steps, {tonumber(tick), what}) end
if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    local scenario = import("/lua/ui/maputil.lua").LoadScenario("/maps/" .. opKey .. "/" .. opKey .. "_scenario.lua")
    local info = import("/lua/singleplayerlaunch.lua").SetupCampaignSession(scenario, difficulty, 1,
        {opKey = opKey, campaignID = faction, difficulty = difficulty}, false)
    if mode == 'vanilla' then info.scenarioInfo.Options.ReforgedMode = 'vanilla' end
    local ok, err = pcall(LaunchSinglePlayerSession, info)
    LOG("TEST note: launch " .. tostring(ok) .. " " .. tostring(err))
    return
end
local UIUtil = import("/lua/ui/uiutil.lua")
local makeButton = UIUtil.CreateButton
local factionButton = nil
UIUtil.CreateButton = function(parent, up, a, b, c, d, e, f)
    local button = makeButton(parent, up, a, b, c, d, e, f)
    if type(up) == "string" and string.find(up, "logo-" .. faction .. "_btn_up", 1, true) then factionButton = button end
    return button
end
do  -- the interface's operation events
    local OnSyncBefore = OnSync
    function OnSync()
        OnSyncBefore()
        local t = GameTick()
        if Sync.PlayMFDMovie then LOG("C3EV " .. t .. " movie " .. tostring(Sync.PlayMFDMovie[1])) end
        if Sync.NISMode then LOG("C3EV " .. t .. " nis " .. tostring(Sync.NISMode)) end
        if Sync.ObjectivesTable and next(Sync.ObjectivesTable) then
            local names = {}
            for k, o in Sync.ObjectivesTable do table.insert(names, tostring(k) .. ':' .. tostring(type(o) == 'table' and o.title or '?')) end
            LOG("C3EV " .. t .. " objectives " .. table.concat(names, ' '))
        end
        if Sync.ObjectivesUpdateTable and next(Sync.ObjectivesUpdateTable) then
            local names = {}
            for _, u in Sync.ObjectivesUpdateTable do
                if type(u) == 'table' then table.insert(names, tostring(u.tag) .. '=' .. tostring(u.updateField) .. ':' .. tostring(type(u.updateData) == 'table' and '{}' or u.updateData)) end
            end
            LOG("C3EV " .. t .. " objupdate " .. table.concat(names, ' '))
        end
    end
end
ForkThread(function()
    LOG("TEST note: " .. opKey .. " played, " .. mode)
    local factionDone, nextStep = false, 1
    while GameTick() < endAt do
        if factionButton and not factionDone then
            WaitSeconds(1)
            factionButton.OnClick(factionButton)
            factionDone = true
            factionButton = nil
        end
        while steps[nextStep] and GameTick() >= steps[nextStep][1] do
            SimCallback({Func = "Camp3", Args = {what = steps[nextStep][2], tag = nextStep .. steps[nextStep][2], fletcher = (opKey == 'X1CA_006')}})
            nextStep = nextStep + 1
        end
        WaitSeconds(0.1)
    end
    UIUtil.CreateButton = makeButton
    SimCallback({Func = "Camp3", Args = {what = 'status', tag = 'end'}})
    SimCallback({Func = "CampSaveState", Args = {tag = 'end'}})
    WaitSeconds(1)
    LOG("TEST done")
end)
