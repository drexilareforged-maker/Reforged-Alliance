-- FA Remastered: our fixes of other mods, on when their mod is (this file is a hook: the program reads it after the
-- game's /lua/mods.lua, which stays as it is). [supcom-fork] 2026-12-01: upstream's swap of M28AI for its variant is
-- out (requested: M28 and everything related to it removed); a mod a player installs is left as it is.
do
    local GameGetSelectedMods = GetSelectedMods
    function GetSelectedMods()
        local selected = GameGetSelectedMods()
        -- Our fixes of other mods (fa-remaster/mods/<name>, mounted at /mods/<name> by the program; the): a fix
        -- is on exactly when its mod is, and on disk; the game's mods list then records it, so a replay has it.
        local fixes = {
            ['E08710C8-B785-11E4-9CA4-35FF1C5D46B0'] = '0c5a9aee-2f06-451c-ab53-5b2e2e906a3e',  -- Ultra Shields: ultra-shields-fix
            ['6aa65d2a-5926-11dc-8314-0800200c9a08'] = '1f77a98d-bfde-4247-bfcb-75f9ee358e59',  -- Antares Unit Pack: antares-rework (local)
            ['9a9C61C0-1787-10DF-A0AD-BATTLEPACK005'] = '5e94b4c6-a027-4d20-a3c2-22fbc69ecc41',  -- Wyvern Battle Pack: wyvern-rework (local)
            ['62e2j64a-TOMA-3652-01370-146as555a8u3'] = '12a15f7a-5394-4561-b5ad-bc203e89894d',  -- Total Mayhem: totalmayhem-rework (local)
            ['3ce6feab-04dc-48a9-b945-a31d64c67dd2'] = 'f859cbab-dc93-47d9-b9e9-4c0829015a16',  -- Experimental SACUs: experimental-sacus-fix (local; UEL8301 out of the build menus, by request)
            ['51705a9a-a569-424a-80af-254222051555v22'] = 'ad20310d-5523-431b-8531-cd09e950a857',  -- Savers Schlachtfeld: schlachtfeld-fix (local; BlackOps' T2/T3 hydrocarbon plants out of the build menus where Savers' X2000/X3000 line is stronger)
        }
        if type(selected) == 'table' then
            local onDisk = {}
            for _, mod in AllMods() do onDisk[mod.uid] = true end
            for modUid, fixUid in fixes do
                if selected[modUid] and onDisk[fixUid] then
                    selected[fixUid] = true
                else
                    selected[fixUid] = nil
                end
            end
        end
        return selected
    end
end

-- [supcom-fork] UI mods turned on in the launcher (ours, 2026-12-01; the QoL list's "UI mods in the launcher"): the
-- launcher's Mods page lists the player's UI mods and passes those turned on with the launch, as one of the game's
-- arguments: /reforgeduimods uid,uid (after the engine's "--"). Here they are added to the mods the game selects, so
-- the game's own GetUiMods (and its session's start, SessionInit.lua) loads them with any turned on in the game's own
-- Mods menu. Only mods on disk that are UI mods: a sim mod named there is left out (sim mods go by the lobby).
do
    local function LauncherUiMods()
        local arg = rawget(_G, 'GetCommandLineArg') and GetCommandLineArg('/reforgeduimods', 1)
        local list = {}
        if type(arg) == 'table' and type(arg[1]) == 'string' then
            for uid in string.gfind(arg[1], '[^,]+') do list[uid] = true end
        end
        return list
    end

    local GetSelectedModsBeforeLauncher = GetSelectedMods
    function GetSelectedMods()
        local selected = GetSelectedModsBeforeLauncher()
        local wanted = LauncherUiMods()
        if next(wanted) and type(selected) == 'table' then
            local copy = {}
            for uid, v in selected do copy[uid] = v end
            for uid, mod in AllMods() do
                if wanted[uid] and mod.ui_only then copy[uid] = true end
            end
            return copy
        end
        return selected
    end
end

-- [campaignmods] (2027-01-02) The player's option to load game mods in campaign operations. The stock
-- GetCampaignMods gives a campaign only the Campaign Branch mod (the original's campaign balance), not the player's
-- selected mods. With Options > Gameplay's "Mods in Campaign Operations" on, the campaign gets the Campaign Branch
-- first and then the game mods the Mods menu has selected, the same list a skirmish would load, so they sit on top
-- of the campaign's own balance. Off (the default, and when there is no profile), the stock behavior is kept.
if type(GetCampaignMods) == 'function' and type(GetGameMods) == 'function' then
    local StockGetCampaignMods = GetCampaignMods
    local campaignBranch = '6AAFE20A-E851-11DB-B8BE-ECC755D89593'
    function GetCampaignMods(scenario)
        if not (scenario and scenario.type == 'campaign') then
            return StockGetCampaignMods(scenario)
        end
        local on = false
        -- (GetOptions is a C function in this Lua 5.0: type() reports "cfunction", not "function")
        local getOptions = rawget(_G, 'GetOptions')
        if getOptions then
            local ok, value = pcall(function() return tonumber(getOptions('reforged_campaign_mods')) end)
            on = ok and value == 1
        end
        if not on then
            return StockGetCampaignMods(scenario)
        end
        local selected = GetSelectedMods() or {}
        local game = {}
        for uid, enabled in pairs(selected) do
            if enabled and uid ~= campaignBranch then game[uid] = true end
        end
        local out = {}
        for _, mod in ipairs(GetGameMods({ [campaignBranch] = true })) do table.insert(out, mod) end
        for _, mod in ipairs(GetGameMods(game)) do table.insert(out, mod) end
        return out
    end
end
