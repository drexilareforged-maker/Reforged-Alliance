-- [wreck2] (2026-12-12, PR-42) TEST ONLY, the interface's side of the wreck-on-site tests (the simulation's side:
-- ui/tests/wreck2_pr42_sim.lua, joined to the scratch fixes' SimCallbacks.lua). It starts the part named by the game
-- option W2Part ('all' unless given; a campaign run: /w2part on the command line) and answers for the cursor: for each
-- site the simulation lists (Sync.Wreck2Sites), moho64ui_BuildSiteAt, the placement test the cursor and the click use
-- (a site it refuses is drawn red and the click sends no order). The same file serves the front end of a campaign run:
--   moho64ui --stage frontend --lua wreck2_pr42.lua --game-lua wreck2_pr42.lua ... -- /w2camp X1CA_001 [/w2mode vanilla]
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
    return type(a) == 'table' and a[1] or default
end
local camp = Arg('/w2camp', nil)
local mode = Arg('/w2mode', 'reforged')

if camp and (not rawget(_G, "SessionIsActive") or not SessionIsActive()) then
    -- (the front end: the operation started as the briefing's Launch button starts it, as ui/tests/camp_ops.lua)
    local scenario = import("/lua/ui/maputil.lua").LoadScenario("/maps/" .. camp .. "/" .. camp .. "_scenario.lua")
    local info = import("/lua/singleplayerlaunch.lua").SetupCampaignSession(scenario, 2, 1,
        {opKey = camp, campaignID = "uef", difficulty = 2}, false)
    if mode == 'vanilla' then info.scenarioInfo.Options.ReforgedMode = 'vanilla' end
    local ok, err = pcall(LaunchSinglePlayerSession, info)
    if not ok then LOG("TEST note: " .. tostring(err)) end
    check("LaunchSinglePlayerSession starts " .. camp, ok, true)
    return
end

local UIUtil = import("/lua/ui/uiutil.lua")
local makeButton = UIUtil.CreateButton
local uef = nil
if camp then  -- (the operation asks for a faction: its UEF button, caught as made)
    UIUtil.CreateButton = function(parent, up, a, b, c, d, e, f)
        local button = makeButton(parent, up, a, b, c, d, e, f)
        if type(up) == "string" and string.find(up, "logo-uef_btn_up", 1, true) then uef = button end
        return button
    end
end

ForkThread(function()
    local sites, done = nil, nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.Wreck2Sites then sites = Sync.Wreck2Sites end
        if Sync.Wreck2Done then done = Sync.Wreck2Done end
    end
    local part
    if camp then
        local waited = 0
        while not uef and waited < 120 do WaitSeconds(1) waited = waited + 1 end
        check("the opening cinematic runs to the faction choice", uef ~= nil, true)
        UIUtil.CreateButton = makeButton
        if uef then uef.OnClick(uef) end
        waited = 0
        while not moho64ui_Looks().strategicIcons and waited < 180 do WaitSeconds(1) waited = waited + 1 end
        check("the opening cinematic ends", moho64ui_Looks().strategicIcons, true)
        WaitSeconds(3)
        part = 'camp'
    else
        WaitSeconds(3)
        local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
        part = ((info and info.Options) or {}).W2Part or 'all'
    end
    local vanilla = import("/moho64ui/reforged/mode.lua").Vanilla()
    LOG('TEST note: PR-42 wreck tests, part ' .. part .. ', ' .. (vanilla and 'Vanilla' or 'Reforged') .. ', focus army ' .. tostring(GetFocusArmy()))
    SimCallback({ Func = 'Wreck2Test', Args = { part = part, army = GetFocusArmy() } })
    local waited = 0
    local answered = false
    while done == nil and waited < 1500 do
        if sites and not answered then
            answered = true
            for _, s in sites do
                local x, y, z, ok = moho64ui_BuildSiteAt(s.id, s.pos)
                LOG(string.format('TEST note: cursor, %s: %s at (%.1f, %.1f) -> site (%s, %s), may build %s', s.tag, s.id, s.pos[1], s.pos[3],
                    tostring(x), tostring(z), tostring(ok)))
                check('the cursor ' .. (s.cursor and 'takes' or 'refuses') .. ' ' .. s.id .. ' on "' .. s.tag .. '"', ok, s.cursor)
            end
            SimCallback({ Func = 'Wreck2Ack', Args = {} })
        end
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the simulation's checks reach the end", done ~= nil, true)
    LOG("TEST done: " .. failed .. " failed in the interface; the simulation's: " .. tostring(done))
end)
