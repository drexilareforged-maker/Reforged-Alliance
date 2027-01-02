-- [coop] (ours, 2026-12-27; players' wish PR-75: the campaign with friends, a mission as a lobby others join)
-- The simulation's side of a campaign mission played with partners (the game option ReforgedCoop = 'on').
--
-- An operation of the campaign knows one player: the army "Player", number 1. Its scripts are the game's own and stay as they
-- are. Each partner has an army of their own after the mission's armies (Coop1, Coop2, ...: src/sim/session.cpp), and what the
-- operation says of the player holds for the partners too:
--   an ally of the player and of each other; friend and enemy of the rest as the player is, also when that changes later;
--   a commander of the faction they chose, beside the player's, when the player's comes;
--   the same units allowed and forbidden, the same unit limit, the same start storage;
--   where the operation counts or awaits units of the player (areas, numbers, what they see), the partners' count as well.
-- (TODO 340, 2027-01-01) and
--   the enemy's attacks that grow with the player's units grow with all the players' (CountTogether);
--   the operation ends with the death of any player's commander, where it does with the first player's (CommanderRule);
--   what the operation protects or hides of the player's in a cinematic, it does of the partners' (Mirror, and the hooks);
--   a unit the operation allows to the player's faction only: a partner of another faction gets their own (UNLOCKS).
-- (TODO 265, 2026-12-30) With ReforgedCoop = 'shared' there are no armies for the partners: all command the player's army
-- (src/sim/session.cpp), and of all this only the questions below are left to do.
-- The operation's questions to the interface (a camera move is over, a film is over, the faction chosen) are answered once, by
-- one computer: the leader's, first the player's own. When the leader leaves, the next player leads (and keeps it, also when
-- the first comes back: a computer that is catching up does not know what the operation waits for).
-- Called from the hooks of /lua/sim/ScenarioUtilities.lua, /lua/scenarioframework.lua, /lua/scenariotriggers.lua,
-- /lua/SimObjectives.lua and /lua/SimCallbacks.lua. Without the option nothing here runs.

local armies = nil     -- the partners' army numbers
local PLAYER = 1

-- (an army for each partner)
function On()
    return ScenarioInfo.Options ~= nil and ScenarioInfo.Options.ReforgedCoop == 'on'
end

-- (several players in the mission, either way)
function Together()
    return On() or ScenarioInfo.Options ~= nil and ScenarioInfo.Options.ReforgedCoop == 'shared'
end

-- The partners' armies (their numbers), in order
function Partners()
    if armies then return armies end
    armies = {}
    if On() then
        for i, name in ListArmies() do
            if string.sub(name, 1, 4) == 'Coop' then table.insert(armies, i) end
        end
    end
    return armies
end

function IsPartner(army)
    for _, i in Partners() do if i == army then return true end end
    return false
end

local function Number(army)
    if type(army) == 'number' then return army end
    for i, name in ListArmies() do if name == army then return i end end
    return nil
end

-- The brains whose units count as the player's, or nil when `brain` is not the player's
function TeamOf(brain)
    if table.getn(Partners()) == 0 or not brain or brain ~= ArmyBrains[PLAYER] then return nil end
    local list = {brain}
    for _, i in Partners() do table.insert(list, ArmyBrains[i]) end
    return list
end

-- Before /lua/sim/ScenarioUtilities.lua InitializeScenarioArmies: the partners' armies in the operation's list, empty
function BeforeArmies(Scenario)
    local player = Scenario.Armies[ListArmies()[PLAYER]]
    if not player then return end
    -- (which mission this is, for its end screen and each player's own list of finished missions: the briefing's Launch
    --  button gives it with the session, an online start does not; the faction chosen in the mission replaces campaignID)
    local info = ScenarioInfo.campaignInfo or {}
    if not info.opKey then
        local _, _, key = string.find(ScenarioInfo.Options.ScenarioFile or '', '([^/]+)_scenario%.lua$')
        info.opKey = key and string.upper(key) or ''
        info.campaignID = ScenarioInfo.Options.FACampaignFaction
        info.difficulty = tonumber(ScenarioInfo.Options.Difficulty) or 2
        ScenarioInfo.campaignInfo = info
    end
    for _, i in Partners() do
        Scenario.Armies[ListArmies()[i]] = {
            personality = '', plans = '', color = nil, faction = player.faction or 0,
            Economy = {mass = player.Economy.mass, energy = player.Economy.energy},
            Alliances = {},
            Units = {type = 'GROUP', orders = '', platoon = '', Units = {INITIAL = {type = 'GROUP', orders = '', platoon = '', Units = {}}}},
            PlatoonBuilders = {next_platoon_builder_id = '0', Builders = {}},
        }
    end
end

-- As Follow, for what an operation sets for every army but the player's (`for i = 2, table.getn(ArmyBrains)`: not held by the edge
-- of the map's playable area, no score shown): a partner's army is a player's, so it is left alone there and goes by the player's
local function Mirror(name)
    local call = rawget(_G, name)
    if not call then return end
    rawset(_G, name, function(army, value)
        local i = Number(army)
        if i and IsPartner(i) then return end
        call(army, value)
        if i == PLAYER then
            for _, k in Partners() do call(k, value) end
        end
    end)
end

-- What an operation counts of the player's army ("more than 60 aircraft: two more groups") is counted of all players. Only when the
-- operation's own scripts ask, or the conditions its enemy bases build by; everybody else gets the one army's.
local CONDITIONS = '/lua/editor/otherarmyunitcountbuildconditions.lua'
local function OperationAsks()
    -- (0 getfenv, 1 pcall, 2 this function, 3 the brain's function below, 4 who called that)
    local ok, env = pcall(getfenv, 4)
    if not ok or type(env) ~= 'table' then return false end
    if env == ScenarioInfo.Env then return true end
    local module = rawget(env, '__moduleinfo')
    local name = module and module.name
    return name and (name == CONDITIONS or string.sub(name, 1, 6) == '/maps/') or false
end

local function CountTogether()
    local brain = ArmyBrains[PLAYER]
    local List, Number = brain.GetListOfUnits, brain.GetCurrentUnits
    -- (the player's own first: where an operation takes the first of a list, it is theirs as before)
    brain.GetListOfUnits = function(self, category, idle, built)
        local asks = OperationAsks()
        local all = List(self, category, idle, built)
        if asks then
            all = all or {}
            for _, i in Partners() do
                for _, u in ArmyBrains[i]:GetListOfUnits(category, idle, built) or {} do table.insert(all, u) end
            end
        end
        return all
    end
    brain.GetCurrentUnits = function(self, category)
        local asks = OperationAsks()
        local n = Number(self, category)
        if asks then
            for _, i in Partners() do n = n + ArmyBrains[i]:GetCurrentUnits(category) end
        end
        return n
    end
end

-- A number of the player's army an operation waits for (15 units of tier 3: the battleship comes), reached by all players together
local compare = {
    GreaterThan = function(a, b) return a > b end,
    GreaterThanOrEqual = function(a, b) return a >= b end,
    LessThan = function(a, b) return a < b end,
    LessThanOrEqual = function(a, b) return a <= b end,
    Equal = function(a, b) return a == b end,
}
function CanWatch(triggers)
    for _, t in triggers do if not compare[t.CompareType] then return false end end
    return true
end
function WatchNumbers(callback, team, triggers)
    while true do
        local reached = true
        for _, t in triggers do
            local n = 0
            for _, b in team do
                n = n + (t.Category and b:GetBlueprintStat(t.StatType, t.Category) or b:GetArmyStat(t.StatType, 0).Value)
            end
            if not compare[t.CompareType](n, t.Value) then reached = false break end
        end
        if reached then return callback(team[1]) end
        WaitTicks(5)
    end
end

-- The end of the operation with a commander's death. What the operation does when the player's commander dies (ScenarioInfo.PlayerCDR,
-- /lua/scenarioframework.lua CreateUnitDeathTrigger) it does when a partner's dies, with the camera on that one.
local rules = {}
local function Rule(cdr, call)
    cdr:AddUnitCallback(function(unit)
        -- (a cinematic, or over already: as the operation's own)
        if ScenarioInfo.OpEnded then return end
        LOG('SupCom 64: the commander of ' .. tostring(ArmyBrains[unit:GetArmy()].Nickname) .. ' is dead at tick ' .. GetGameTick())
        ScenarioInfo.PlayerCDR = unit
        call(unit)
    end, 'OnKilled')
end

function CommanderRule(call)
    table.insert(rules, call)
    for _, i in Partners() do
        local cdr = ArmyBrains[i].CoopCommander
        if cdr and not cdr:IsDead() then Rule(cdr, call) end
    end
end

-- A partner's commander dies as the player's does: two seconds after the last blow, so that the camera finds it
-- (PauseUnitDeath); and never in a cinematic, when nobody can lead it away
local function Prepare(cdr)
    import('/lua/scenarioframework.lua').PauseUnitDeath(cdr)
    local Hurt = cdr.DoTakeDamage
    cdr.DoTakeDamage = function(self, instigator, amount, vector, damageType)
        if ScenarioInfo.OpEnded then
            amount = math.min(amount, self:GetHealth() - 1)
            if amount <= 0 then return end
        end
        return Hurt(self, instigator, amount, vector, damageType)
    end
    for _, call in rules do Rule(cdr, call) end
end

-- The partners' commanders still standing
function Commanders()
    local list = {}
    for _, i in Partners() do
        local cdr = ArmyBrains[i].CoopCommander
        if cdr and not cdr:IsDead() then table.insert(list, cdr) end
    end
    return list
end

-- A building of the operation that a partner captures counts as captured by the player (X1CA_006's control centre asks which army it was)
function AsPlayer(captor)
    if not captor or not captor.GetArmy or not IsPartner(captor:GetArmy()) then return captor end
    return setmetatable({GetArmy = function() return PLAYER end, GetAIBrain = function() return ArmyBrains[PLAYER] end}, {__index = captor})
end

-- The units an operation allows as it goes on, each only when the player's faction is that unit's: [mission][part] = by faction
-- (1 UEF, 2 Aeon, 3 Cybran). A partner of another faction than the player's gets their own, two minutes into the part.
local UNLOCKS = {
    X1CA_001 = {{{'xel0305'}, {'xal0203'}, {'xrl0305'}}, {{}, {'xaa0202'}, {}}},
    X1CA_002 = {{{}, {'xal0305'}, {'xra0105'}}, {{'xeb2306'}, {}, {'xrl0302'}}, {}, {{'xel0306'}, {'xab1401'}, {}}},
    X1CA_003 = {{{'xes0205'}, {}, {'xrb2308'}}, {{'xes0102'}, {'xas0204'}, {'xrs0204', 'xrs0205'}}, {{'xes0307'}, {'xas0306', 'xab3301'}, {}}},
    X1CA_004 = {{{'xeb0104', 'xeb0204'}, {}, {'xrb0104', 'xrb0204', 'xrb0304'}}, {{}, {}, {'xrb3301'}}, {{}, {'xab2307'}, {}}},
    X1CA_005 = {{}, {{'xea0306'}, {'xaa0305'}, {'xra0305'}}, {{'xeb2402'}, {}, {}}},
    X1CA_006 = {{{}, {}, {'xrl0403'}}},
}

local function UnlockThread()
    local parts = UNLOCKS[ScenarioInfo.campaignInfo.opKey or '']
    if not parts then return end
    local done = 0
    while done < table.getn(parts) do
        WaitSeconds(5)
        -- (a part left early gives its units with the next one's)
        local part = tonumber(ScenarioInfo.MissionNumber) or 0
        if part > done then
            WaitSeconds(120)
            for p = done + 1, math.min(part, table.getn(parts)) do
                for _, i in Partners() do
                    local faction = (ScenarioInfo.ArmySetup[ListArmies()[i]] or {}).Faction
                    if faction == ArmyBrains[PLAYER]:GetFactionIndex() then faction = nil end  -- (theirs come with the player's)
                    for _, id in (faction and parts[p][faction] or {}) do
                        RemoveBuildRestriction(i, categories[id])
                        LOG('SupCom 64: ' .. ListArmies()[i] .. ' may build ' .. id .. ' at tick ' .. GetGameTick())
                        -- (marked as new in that player's own build menu; the screen alone)
                        if GetFocusArmy() == i then
                            if not Sync.NewTech then Sync.NewTech = {} end
                            table.insert(Sync.NewTech, {id})
                        end
                    end
                end
            end
            done = part
        end
    end
end

-- (colours no army of the campaign has: /lua/scenarioframework.lua's Set...Color)
local COLORS = {{46, 210, 215}, {255, 110, 220}, {240, 240, 240}}

local function Relation(a, b)
    if IsAlly(a, b) then return 'Ally' elseif IsEnemy(a, b) then return 'Enemy' end
    return 'Neutral'
end

-- The functions of the engine an operation names an army to: for the player's, the partners' too
local function Follow(name, twoArmies)
    local call = rawget(_G, name)
    if not call then return end
    rawset(_G, name, function(a, b, c, d)
        local result = call(a, b, c, d)
        if twoArmies then
            local x, y = Number(a), Number(b)
            if x == PLAYER and y and not IsPartner(y) then
                for _, i in Partners() do if i ~= y then call(i, b, c, d) end end
            elseif y == PLAYER and x and not IsPartner(x) then
                for _, i in Partners() do if i ~= x then call(a, i, c, d) end end
            end
        elseif Number(a) == PLAYER then
            for _, i in Partners() do call(i, b, c, d) end
        end
        return result
    end)
end

-- After it: friends and enemies, the player's rules for the partners from now on, and their commanders when the player's comes
function AfterArmies()
    -- (an operation's own script may ask for the army of the screen, as X1CA_002's for a sight marker: that is another army on
    --  every PC when each player has their own, and none in the replay. For the operation it is the player's, everywhere)
    ScenarioInfo.Env.GetFocusArmy = function() return PLAYER end
    ForkThread(LeaderThread)
    local mine = Partners()
    if table.getn(mine) == 0 then return end
    for j, name in ListArmies() do
        if j ~= PLAYER and not IsPartner(j) then
            for _, i in mine do
                SetAllianceOneWay(i, j, Relation(PLAYER, j))
                SetAllianceOneWay(j, i, Relation(j, PLAYER))
            end
        end
    end
    for _, i in mine do
        SetAlliance(i, PLAYER, 'Ally')
        for _, k in mine do if k ~= i then SetAlliance(i, k, 'Ally') end end
        local setup = ScenarioInfo.ArmySetup[ListArmies()[i]]
        if setup and setup.Faction then SetArmyFactionIndex(i, math.max(1, math.min(4, setup.Faction)) - 1) end
    end
    Follow('SetAlliance', true)
    Follow('SetAllianceOneWay', true)
    Follow('AddBuildRestriction')
    Follow('RemoveBuildRestriction')
    Follow('SetArmyUnitCap')
    Mirror('SetIgnorePlayableRect')
    Mirror('SetArmyShowScore')
    CountTogether()
    for n, i in mine do
        local c = COLORS[n]
        if c then SetArmyColor(i, c[1], c[2], c[3]) end
    end
    ForkThread(CommanderThread)
    ForkThread(UnlockThread)
    LOG('SupCom 64: a mission with ' .. table.getn(mine) .. ' partner(s)')
end

local commanders = {'uel0001', 'ual0001', 'url0001', 'xsl0001'}

-- A free place on dry ground for a commander, around x, z
local function PlaceNear(id, x, z, first)
    for ring = 1, 6 do
        local r = 5 + ring * 3
        for step = 0, 11 do
            local a = (first + step) * math.pi / 6
            local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
            local h, s = GetTerrainHeight(px, pz), GetSurfaceHeight(px, pz)
            if h >= s - 0.1 and ArmyBrains[PLAYER]:CanBuildStructureAt('ueb1101', {px, h, pz}) then return px, h, pz end
        end
    end
    return x + 6, GetSurfaceHeight(x + 6, z), z
end

function CommanderThread()
    local first = nil
    while not first do
        for _, u in ArmyBrains[PLAYER]:GetListOfUnits(categories.COMMAND, false) do
            if not u:IsDead() and not u:IsBeingBuilt() then first = u break end
        end
        if not first then WaitSeconds(0.5) end
    end
    local at = first:GetPosition()
    for n, i in Partners() do
        local setup = ScenarioInfo.ArmySetup[ListArmies()[i]] or {}
        local id = commanders[setup.Faction or 1] or commanders[1]
        local x, y, z = PlaceNear(id, at[1], at[3], (n - 1) * 4)
        local cdr = CreateUnitHPR(id, i, x, y, z, 0, 0, 0)
        if cdr then
            cdr:SetCustomName(ArmyBrains[i].Nickname or setup.PlayerName or 'Commander')
            ArmyBrains[i].CoopCommander = cdr
            Prepare(cdr)
            cdr:PlayCommanderWarpInEffect()
            LOG('SupCom 64: the commander of ' .. ListArmies()[i] .. ' stands at ' .. string.format('%.1f, %.1f', x, z))
        end
    end
end

-- One callback for several watchers: the first that fires calls it, the others are spent
function Once(call)
    local done = false
    return function(...)
        if done then return end
        done = true
        return call(unpack(arg))
    end
end

-- Who leads: a command source, counted from 1 as GetCurrentCommandSource does. The simulation's state alone decides, so it is the
-- same on every PC and in the replay.
local leader = nil
local answers = {}  -- [source][question] = {at = tick, call = the answer, count = how many}, of everybody
local handed = {}   -- [question] = the tick of the last answer the operation got

-- What has been answered, for the interface of a player who comes back or resumes a save (campaign_load.lua): the films by the
-- leader's own count (each PC plays them all, in turn; the operation waits for the leader's), the rest by what the operation got.
local function TellAnswered()
    local films = leader and answers[leader] and answers[leader].OnMovieFinished
    Sync.ReforgedCoopAnswered = {
        OnMovieFinished = {count = films and films.count or 0},
        OnCameraFinish = {last = handed.OnCameraFinish or -1},
        FactionSelection = {count = handed.FactionSelection and 1 or 0},
    }
end

-- The players still in the game: their sources from 1, the player's army first, each army's as the game began
local function Present()
    local list = {}
    local armiesOfPlayers = {PLAYER}
    for _, i in Partners() do table.insert(armiesOfPlayers, i) end
    for _, i in armiesOfPlayers do
        local now, own = ReforgedArmySources(i - 1)
        local there = {}
        for _, s in now or {} do there[s] = true end
        for _, s in own or {} do if there[s] then table.insert(list, s + 1) end end
    end
    return list
end

local present = ''
local function Lead()
    local list = Present()
    -- (who is in the game, for the line on the screen: coop_ui.lua)
    local now = ''
    for _, s in list do now = now .. ' ' .. s end
    if now ~= present then
        present = now
        Sync.ReforgedCoopPresent = list
    end
    for _, s in list do if s == leader then return end end
    local before = leader
    leader = list[1]
    if not leader then return end
    Sync.ReforgedCoopLeader = leader
    LOG('SupCom 64: the mission is led by player ' .. leader .. (before and (' (player ' .. before .. ' left)') or '') .. ' at tick ' .. GetGameTick())
    -- what the new leader's PC had answered already, and the old one's had not when it left
    if not before then return end
    local old = answers[before] or {}
    for _, question in {'OnMovieFinished', 'OnCameraFinish', 'MarkerOnScreen'} do
        local new = (answers[leader] or {})[question]
        if new and (not old[question] or old[question].at < new.at) then
            handed[question] = GetGameTick()
            new.call()
        end
    end
    TellAnswered()
end

function LeaderThread()
    while true do
        Lead()
        WaitTicks(5)
    end
end

-- /lua/SimCallbacks.lua: an answer of the interface to the operation; `call` hands it on
function Answer(question, call)
    local source = GetCurrentCommandSource()
    if not source then return call() end
    Lead()
    if not answers[source] then answers[source] = {} end
    local before = answers[source][question]
    answers[source][question] = {at = GetGameTick(), call = call, count = (before and before.count or 0) + 1}
    if leader and source ~= leader then return end
    -- (the faction is chosen once: a second choice would bring a second commander)
    if question == 'FactionSelection' and handed[question] then return end
    handed[question] = GetGameTick()
    TellAnswered()
    return call()
end

-- Whether the player whose order this is may skip a cinematic for everybody: the leader (skipnis.lua)
function MaySkip()
    local source = GetCurrentCommandSource()
    return not leader or not source or source == leader
end
