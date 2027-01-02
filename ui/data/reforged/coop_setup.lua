-- [coop] (ours, 2026-12-27) The setup of a campaign mission with partners, before the battle starts (called by
-- /moho64ui/lua/sc64_direct.lua SetSetup in the host's game): the launcher's lobby knows its players and the mission; which
-- armies the mission has of its own stands in the mission's scenario file. The first player gets the army "Player", then come the
-- mission's own armies, then the partners' (src/sim/session.cpp names them Coop1, Coop2, ...; coop_sim.lua sets them up).
-- The options and the mods are those the campaign starts a mission with (/lua/singleplayerlaunch.lua SetupCampaignSession).
-- (TODO 265, 2026-12-30) ReforgedCoop = 'shared': no armies for the partners; they stand among the setup's observers, and the
-- engine gives each the command of the player's army (src/sim/session.cpp).

function IsCoop(config)
    local how = config and config.GameOptions and config.GameOptions.ReforgedCoop
    return how == 'on' or how == 'shared'
end

function MissionSetup(config)
    local options = config.GameOptions
    local scenario = import('/lua/ui/maputil.lua').LoadScenario(options.ScenarioFile)
    if not scenario or scenario.type ~= 'campaign' then return nil, "This map isn't a campaign mission." end
    local armies = scenario.Configurations.standard.teams[1].armies
    local people = {}
    for slot, p in config.PlayerOptions do
        if p.Human then table.insert(people, {slot = slot, player = p}) end
    end
    table.sort(people, function(a, b) return a.slot < b.slot end)
    if not people[1] then return nil, "A mission needs a player." end
    if table.getn(people) > 8 then return nil, "A mission takes eight players at most." end
    local Default = import('/lua/ui/lobby/lobbyComm.lua').GetDefaultPlayerOptions
    local players = {}
    for i, name in armies do
        if i == 1 then
            players[1] = people[1].player
        else
            local ai = Default(name)
            ai.PlayerName = name
            ai.Human = false
            ai.Faction = 1
            ai.OwnerID = ''
            ai.AIPersonality = ''
            players[i] = ai
        end
        players[i].StartSpot = i
        players[i].Team = 1
    end
    local n = table.getn(armies)
    local factions = import('/lua/factions.lua').Factions
    local shared = options.ReforgedCoop == 'shared'
    config.Observers = config.Observers or {}
    if shared and config.Observers[1] then return nil, "A mission played together takes no watchers." end
    for k, one in people do
        if k > 1 and shared then
            table.insert(config.Observers, {OwnerID = one.player.OwnerID, PlayerName = one.player.PlayerName})
        elseif k > 1 then
            players[n + k - 1] = one.player
            one.player.StartSpot = n + k - 1
            one.player.Team = 1
            -- (TODO 340: the campaign is made for three factions; another one's units are all forbidden in it)
            if not factions[one.player.Faction] or one.player.Faction > 3 then one.player.Faction = 1 end
        end
    end
    config.PlayerOptions = players
    -- (the campaign's own balance, the game's mod CampaignBranch: a mission alone is always played with it)
    config.GameMods = import('/lua/mods.lua').GetCampaignMods(scenario)
    options.FogOfWar = 'explored'
    options.GameSpeed = 'adjustable'  -- (as a mission alone; skipping a cinematic needs it: skipnis.lua)
    options.Difficulty = tonumber(options.Difficulty) or 2
    options.DoNotShareUnitCap = true
    options.Timeouts = '-1'
    options.CivilianAlliance = 'none'
    options.Victory = 'sandbox'
    options.PrebuiltUnits = 'Off'
    options.NoRushOption = 'Off'
    -- (TODO 340: the players' unit limit, each army's own; simInit.lua [campcap] sets it, 500 is the mission's own)
    local units = tonumber(options.ReforgedCampaignUnits)
    options.ReforgedCampaignUnits = units and units > 500 and tostring(math.min(units, 1500)) or nil
    if options.ReforgedCoop == 'on' then
        options.SC64AITakeover = 'teammate'  -- (the army of one who leaves stays, commanded by another player until they are back)
        options.TeamLock = 'locked'          -- (nobody can break the alliance)
    end
    options.FACampaignFaction = (factions[people[1].player.Faction] or factions[1]).Key
    LOG('SupCom 64 online: a campaign mission, ' .. table.getn(people) .. ' player(s), ' .. (n - 1) .. ' armies of its own')
    return config
end
