-- (r110-profile, 2026-12-30) What a finished campaign mission tells the launcher, for the boards by time (server: campaign.rs; launcher:
-- src-tauri/src/campaign.rs reads the game's log for this line, as it does for Reforged Survival's). One line, when the mission's end
-- reaches the interface (campaignmanager.lua OperationVictory, called by the game's own UserSync with ScenarioFramework.EndOperation's table):
--   Reforged campaign result: mission=X1CA_001 difficulty=2 seconds=1834 won=1 primary=1 secondary=0 loaded=0 cheats=0 mods=0 players=1 faction=uef replay=0
-- seconds: the game's own time (its ticks), so neither the game speed nor a pause nor a slow PC changes it. secondary: 1 all side objectives done, 0 not
-- all, none: the mission does not say (X1CA_005 and _006 never do). loaded=1: played on from a save (a save is the mission's orders from its first
-- tick, so the time still counts from the start). replay=1: a replay being watched: the launcher takes no notice, the replay's checker reads it.
-- Reforged games only: a Vanilla one says nothing. The interface only: the simulation is not touched.

-- (the original's own balance for its campaign, a mod every mission has: mods.lua GetCampaignMods. Not counted.)
local CampaignBranch = '6aafe20a-e851-11db-b8be-ecc755d89593'

local function Bit(v) return v and '1' or '0' end

local function Word(v)
    v = string.gsub(string.lower(tostring(v or '')), '[^%w_]', '')
    return v ~= '' and v or 'none'
end

-- The line for the end's table `ov`, or nil (no mission known)
function Line(ov)
    local scenario = SessionGetScenarioInfo and SessionGetScenarioInfo() or {}
    local info = scenario.campaignInfo or {}
    local mission = ov.opKey or info.opKey
    if not mission or mission == '' then return nil end
    local options = scenario.Options or {}
    local difficulty = tonumber(ov.difficulty) or tonumber(info.difficulty) or tonumber(options.Difficulty) or 0
    local mods = 0
    for _, m in rawget(_G, '__active_mods') or {} do
        if not m.ui_only and string.lower(tostring(m.uid)) ~= CampaignBranch then mods = mods + 1 end
    end
    local saved = rawget(_G, 'moho64ui_SavedGameInfo') and moho64ui_SavedGameInfo() or nil
    local players = table.getn(SessionGetCommandSourceNames and SessionGetCommandSourceNames() or {})
    -- (a single-player game has its cheats from this preference: game_session.cpp LaunchSinglePlayer)
    local cheats = GetPreference('debug.enable_debug_facilities') or options.CheatsEnabled == 'true'
    local secondary = 'none'
    if ov.allSecondary ~= nil then secondary = Bit(ov.allSecondary) end
    return string.format('Reforged campaign result: mission=%s difficulty=%d seconds=%d won=%s primary=%s secondary=%s loaded=%s cheats=%s mods=%d players=%d faction=%s replay=%s',
        string.upper(Word(mission)), difficulty, math.floor(GetGameTimeSeconds()), Bit(ov.success), Bit(ov.allPrimary), secondary, Bit(saved and not saved.rejoin),
        Bit(cheats), mods, math.max(players, 1), Word(ov.campaignID or info.campaignID), Bit(SessionIsReplay()))
end

-- (never in the way of the mission's end: a fault here is a warning)
function Note(ov)
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return end
    local ok, line = pcall(Line, ov)
    if ok and line then LOG(line) elseif not ok then WARN('campaign_result.lua: ' .. tostring(line)) end
end
