-- [camp] (2026-12-12, builder camp) The players' campaign reports PR-01, PR-02 and PR-04 (archive/faf-parity/
-- reports-2026-12-12.md), each on an operation started as the briefing's Launch button starts it (as
-- ui/tests/campaign.lua). TEST ONLY. The same file serves the front end and the game:
--   moho64ui --stage frontend --lua ui/tests/camp_ops.lua --game-lua ui/tests/camp_ops.lua ... -- /campop <op>
--            [/campdiff 1|2|3] [/campmode reforged|vanilla] [/camprestart 1] [/campreplay 1]
-- with ui/tests/camp_ops_sim.lua joined to the fixes' SimCallbacks.lua (its CampTest callback, test only):
--   m1     X1CA_001, UEF chosen, the first mission's goal forced (every Order factory killed): the operation's armies
--          keep the relations its save gives (UEF and the town's Civilians no enemies), the map expands for the
--          second mission and the town still stands 90 s after it is made (PR-01);
--   rebuild X1CA_002: a power generator of the Loyalists' base killed and another unit's wreck laid on its site;
--          their base manager must rebuild it: Reforged after its engineer reclaims that wreck (it refuses the site),
--          Vanilla as before; /camprestart 1: once more after the game menu's Restart (PR-02);
--   army   X1CA_002: no other army is listed as the player's, so no "Your armies" bar shows (PR-04).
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
local op = Arg('/campop', 'm1')
local difficulty = tonumber(Arg('/campdiff', '3')) or 3
local mode = Arg('/campmode', 'reforged')
local restart = Arg('/camprestart', '0') == '1'
local opKey = op == 'm1' and 'X1CA_001' or 'X1CA_002'

if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    local scenario = import("/lua/ui/maputil.lua").LoadScenario("/maps/" .. opKey .. "/" .. opKey .. "_scenario.lua")
    local info = import("/lua/singleplayerlaunch.lua").SetupCampaignSession(scenario, difficulty, 1,
        {opKey = opKey, campaignID = "uef", difficulty = difficulty}, false)
    if mode == 'vanilla' then info.scenarioInfo.Options.ReforgedMode = 'vanilla' end
    -- (/campreplay 1: the operation's replay written, which the game itself never makes, to be played back for the
    -- replay check)
    if Arg('/campreplay', '0') == '1' then info.createReplay = true end
    local ok, err = pcall(LaunchSinglePlayerSession, info)
    if not ok then LOG("TEST note: " .. tostring(err)) end
    check("LaunchSinglePlayerSession starts " .. opKey, ok, true)
    return
end

local function WaitGame(seconds)
    local start = GetGameTimeSeconds()
    while GetGameTimeSeconds() - start < seconds do WaitSeconds(1) end
end
local function WaitIntro()
    local waited = 0
    while not moho64ui_Looks().strategicIcons and waited < 180 do
        WaitSeconds(1)
        waited = waited + 1
    end
    check("the opening cinematic ends", moho64ui_Looks().strategicIcons, true)
end

local UIUtil = import("/lua/ui/uiutil.lua")
local makeButton = UIUtil.CreateButton
local uef = nil
if op == 'm1' then  -- (the operation asks for a faction: its UEF button, caught as made)
    UIUtil.CreateButton = function(parent, up, a, b, c, d, e, f)
        local button = makeButton(parent, up, a, b, c, d, e, f)
        if type(up) == "string" and string.find(up, "logo-uef_btn_up", 1, true) then uef = button end
        return button
    end
end
ForkThread(function()
    local vanilla = import("/moho64ui/reforged/mode.lua").Vanilla()
    LOG("TEST note: " .. op .. " on " .. opKey .. ", difficulty " .. difficulty .. ", " .. (vanilla and "Vanilla" or "Reforged"))
    check("the mode asked for", vanilla, mode == 'vanilla')
    if op == 'm1' then
        local waited = 0
        while not uef and waited < 120 do
            WaitSeconds(1)
            waited = waited + 1
        end
        check("the opening cinematic runs to the faction choice", uef ~= nil, true)
        UIUtil.CreateButton = makeButton
        if uef then uef.OnClick(uef) end
        WaitIntro()
        WaitSeconds(5)
        SimCallback({Func = "CampTest", Args = {what = "m1", seconds = 200}})
        WaitGame(210)
    elseif op == 'rebuild' then
        WaitIntro()
        WaitSeconds(3)
        local round = (GetPreference('camp_round') or 0) + 1
        SetPreference('camp_round', round)
        SimCallback({Func = "CampTest", Args = {what = "rebuild", seconds = 480, round = round}})
        WaitGame(490)
        if restart and round == 1 then  -- (the game menu's Restart: the same operation starts over, and is checked again)
            LOG("TEST note: the session starts over (RestartSession)")
            SavePreferences()
            RestartSession()
            return
        end
    elseif op == 'army' then
        WaitIntro()
        WaitSeconds(3)
        LOG("TEST note: the session gives the player's command source to " .. table.getn(moho64ui_CommandedArmies() or {}) .. " armies")
        check("a single-player operation is no network game", SessionIsMultiplayer(), false)
        if not vanilla then
            local hud = import("/moho64ui/reforged/hud.lua")
            check("the Reforged interface is made", hud.State.created, true)
            check("no other army is listed as the player's (no army buttons at the top)", table.getn(hud.State.commanded or {}) < 2, true)
            check("no army is listed as the player's in a single-player session", table.getn(hud.Commanded()), 0)
            check("the score board offers no switch to another army", hud.CommandsOthers(2), false)
        end
    end
    LOG("TEST done: " .. failed .. " failed (in the interface; the simulation's TEST lines count too)")
end)
