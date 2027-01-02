-- [supcom-fork] The campaign from the launcher (ours, 2026-12-06; requested: a launcher option to start or continue the
-- campaign). This file is a hook: the program reads it after the game's /lua/ui/uimain.lua, which stays as it is.
-- The launcher's Campaign buttons start the game with "-- /campaign new | continue | select". The first time the front
-- end starts it opens, in place of the main menu, through the game's own campaign screens:
--   new       the first operation's briefing (campaignmanager.LaunchBriefing, as after a won operation);
--   continue  the briefing of the operation after the last one finished, on any difficulty and in any of the
--             campaign's factions (the first operation's when none is; the last one's again when all are);
--   select    the game's own list of operations (selectcampaign.CreateUI, as the main menu's Campaign button opens).
-- In the briefing the player chooses their faction and difficulty and launches, as in the original. Later starts of the
-- front end (back from a game) are the game's own.
do
    local StartFrontEndUIBeforeCampaign = StartFrontEndUI
    local done = false

    local function NextOperation()
        local CM = import('/lua/ui/campaign/campaignmanager.lua')
        local bestCampaign, bestIndex = nil, 0
        for _, campaign in { 'uef', 'cybran', 'aeon' } do
            local ok, last = pcall(CM.GetLastCompletedOperation, campaign)
            if ok and last then
                for i, op in CM.campaignSequence[campaign] or {} do
                    if op == last and i > bestIndex then bestCampaign, bestIndex = campaign, i end
                end
            end
        end
        if not bestCampaign then return { opID = 'X1CA_001', campaignID = 'uef' } end
        local sequence = CM.campaignSequence[bestCampaign]
        return { opID = sequence[bestIndex + 1] or sequence[bestIndex], campaignID = bestCampaign }
    end

    function StartFrontEndUI()
        if done then return StartFrontEndUIBeforeCampaign() end
        done = true
        -- [briefing] (TODO 340) --briefing X1CA_00n: that mission's briefing alone (/moho64ui/reforged/briefing.lua)
        if GetCommandLineArg and GetCommandLineArg('/briefing', 1) then
            return import('/moho64ui/reforged/briefing.lua').Show()
        end
        local how = GetCommandLineArg and GetCommandLineArg('/campaign', 1)
        how = type(how) == 'table' and how[1]
        if how == 'new' or how == 'continue' or how == 'select' then
            -- (the original keeps the operations won in the player's profile and its main menu, which makes a player
            -- without one create it first, is skipped here: without a profile the win was not kept. Never changes a
            -- profile that exists. ui/data/reforged/campaignprofile.lua)
            pcall(function() import('/moho64ui/reforged/campaignprofile.lua').Ensure() end)
        end
        if how == 'new' or how == 'continue' then
            local ok, why = pcall(function()
                local op = how == 'new' and { opID = 'X1CA_001', campaignID = 'uef' } or NextOperation()
                LOG("Reforged: the campaign from the launcher (" .. how .. "): " .. tostring(op.opID) .. " of " .. tostring(op.campaignID))
                SetFrontEndData('NextOpBriefing', op)
                pcall(function() import('/moho64ui/reforged/campaignprofile.lua').Started = op end)  -- (for the test)
            end)
            if not ok then WARN("Reforged: the campaign from the launcher: " .. tostring(why)) end
            local result = StartFrontEndUIBeforeCampaign()
            SetFrontEndData('NextOpBriefing', nil)  -- (used: a later start of the front end is the game's own)
            return result
        elseif how == 'select' then
            -- (the game's start as it is, its main menu made as the list of operations, once)
            local main = import('/lua/ui/menus/main.lua')
            local CreateMenu = main.CreateUI
            main.CreateUI = function(...)
                main.CreateUI = CreateMenu
                local ok, why = pcall(function() import('/lua/ui/campaign/selectcampaign.lua').CreateUI() end)
                if not ok then
                    WARN("Reforged: the campaign from the launcher: " .. tostring(why))
                    return CreateMenu(unpack(arg))
                end
            end
        end
        return StartFrontEndUIBeforeCampaign()
    end
end

-- [hotbuild layout] (2026-12-10) Whether a dialog has given Escape a handler of its own (SetEscapeHandler): the
-- Hotbuild preset's Esc stops the selected units, but not while a dialog waits for Escape
-- (/moho64ui/reforged/hotkeys.lua StopOrEscape). The game's SetEscapeHandler does as before.
do
    local SetEscapeHandlerBeforeReforged = SetEscapeHandler
    local reforgedEscapeHandler = false
    function SetEscapeHandler(handler)
        reforgedEscapeHandler = handler and true or false
        return SetEscapeHandlerBeforeReforged(handler)
    end
    function ReforgedEscapeHandlerSet()
        return reforgedEscapeHandler
    end
end

-- ([ui-58 follow-up] 2026-12-11, a player's report: Escape in the main menu's Options asked to quit the game) While an
-- input-modal dialog that hears Escape itself is up (uiutil.lua: the Options, a question, the mod manager...), a
-- screen's own Escape handler (SetEscapeHandler: the main menu's exit question, the lobby's Exit, the replay list's
-- Back) waits. The key map's Escape runs this function first, and the engine then gives the same key down to the
-- dialog that holds the input, unless this function made a new one (ui/maui/input.cpp KeyEvent): the main menu's exit
-- question came up as a new input-modal dialog and the Options under it never heard the key. Without a screen handler
-- (a game) the game's own Escape runs as before (the command mode ended or the units deselected; the dialog hears the
-- key as well).
do
    local EscapeHandlerBeforeModal = EscapeHandler
    function EscapeHandler()
        local wait = false
        pcall(function()
            wait = ReforgedEscapeHandlerSet() and UIUtil.ReforgedEscapeModalUp() ~= nil
        end)
        if wait then return end
        return EscapeHandlerBeforeModal()
    end
end

-- [supcom-fork] PR-45 (ours, 2026-12-13; a player: "the game displays a message about changing the game speed even when
-- the speed change is not enabled in the game. The game speed does not change."). The game says "<name>: adjusting game
-- speed to +N" for every speed request it hears, also one that asks for the speed the game already has (nothing
-- changes then). Reforged: a request for the speed already asked for is not announced. A game whose lobby fixed the
-- speed takes no request at all (the engine drops them), so says nothing. Vanilla keeps the original's lines.
do
    local NoteGameSpeedChangedBeforeReforged = NoteGameSpeedChanged
    local lastAnnounced = 0
    ReforgedSpeedAnnounced = 0
    function NoteGameSpeedChanged(client, rate)
        if not import('/moho64ui/reforged/mode.lua').Vanilla() then
            if rate == lastAnnounced then return end
            lastAnnounced = rate
            ReforgedSpeedAnnounced = ReforgedSpeedAnnounced + 1  -- (counted for the test)
        end
        return NoteGameSpeedChangedBeforeReforged(client, rate)
    end
end

-- [noprofile] (2026-12-27, ours) A game started from the launcher by a player who never opened the game's own main menu (which asks for a
-- profile first): Prefs.SetToCurrentProfile does nothing without one, so no option, key or window place chosen in such a game was kept,
-- ever. A game's start therefore makes one too (campaignprofile.lua: never touches one that exists). The menu goes on asking as before.
do
    local StartGameUIBeforeProfile = StartGameUI
    if StartGameUIBeforeProfile then
        function StartGameUI()
            pcall(function() import('/moho64ui/reforged/campaignprofile.lua').Ensure('a game') end)
            return StartGameUIBeforeProfile()
        end
    end
end

-- [iface] (ours, 2027-01-01, TODO 366) the mod "Reforged Interface" in the main menu and the other pages before a battle (/moho64ui/reforged/frontlook.lua);
-- in a battle the mod's own hooks do it
do
    local SetupUIBeforeReforgedInterface = SetupUI
    local looked = false
    function SetupUI()
        local front = not looked and not (rawget(_G, 'SessionIsActive') and SessionIsActive())
        looked = true
        if front then pcall(function() import('/moho64ui/reforged/frontlook.lua').Before() end) end
        SetupUIBeforeReforgedInterface()
        if front then
            local ok, why = pcall(function() import('/moho64ui/reforged/frontlook.lua').After() end)
            if not ok then WARN("Reforged Interface: the main menu keeps the game's own look: " .. tostring(why)) end
        end
    end
end
