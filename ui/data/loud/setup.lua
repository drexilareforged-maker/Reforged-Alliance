-- LOUD AI for Reforged: the game-wide part of the AI's start-up, done once the armies, teams and alliances are set (the end
-- of the game's BeginSession). LOUD does this inside its InitializeArmies; here it is a call of ours, made only when a
-- LOUD brain exists (LOUD AI by Sprouto and the LOUD team; see CREDITS). Adapted from LOUD's ScenarioUtilities.lua.

local Parts = import('/moho64ui/loud/setupparts.lua')
local AIUtil = import('/moho64ui/loud/ai/aiutilities.lua')
local LU = import('/moho64ui/loud/loudutilities.lua')

-- every brain, human or another AI, has the fields LOUD's code reads of the armies it looks at
local function EnsureFields(brain)
    if not brain.ArmyIndex then brain.ArmyIndex = brain:GetArmyIndex() end
    if not brain.FactionIndex then brain.FactionIndex = brain:GetFactionIndex() end
    if not brain.BuilderManagers then
        brain.BuilderManagers = { MAIN = { Position = brain:GetStartVector3f(), CountedBase = true } }
    end
    if not brain.PingCallbackList then brain.PingCallbackList = {} end
    if not brain.StartPosX then
        local x, z = brain:GetArmyStartPos()
        brain.StartPosX, brain.StartPosZ = x, z
    end
end

-- which team the army is on, and the sizes of the teams (LOUD's InitializeTeams, without LOUD's lobby colours)
local function InitializeTeams(self)
    local setup = ScenarioInfo.ArmySetup[self.Name]
    if setup.Team == 1 then self.Team = -1 * self.ArmyIndex else self.Team = setup.Team end
    local opponents, teamSize = 0, 1
    for index, other in ArmyBrains do
        if not (ArmyIsCivilian(other:GetArmyIndex()) or index == self.ArmyIndex) then
            if IsAlly(index, self.ArmyIndex) then teamSize = teamSize + 1 else opponents = opponents + 1 end
        end
    end
    self.NumOpponents = opponents
    self.OutnumberedRatio = 1
    self.Players = ScenarioInfo.Options.PlayerCount
    self.TeamSize = teamSize
    if teamSize >= ScenarioInfo.biggestTeamSize then ScenarioInfo.biggestTeamSize = teamSize end
end

-- the map's mass points, as LOUD's CreateResources counts them
local function MassPoints()
    ScenarioInfo['Mass'] = nil
    ScenarioInfo.NumMassPoints = table.getn(AIUtil.AIGetMarkerLocations('Mass'))
    ScenarioInfo.StartingMassPointList = table.copy(AIUtil.AIGetMarkerLocations('Mass'))
    ScenarioInfo.MassPointDeposits = ScenarioInfo.NumMassPoints
    ScenarioInfo.ExtractorsPerDeposit = 1
    ScenarioInfo.MassPointShare = math.min(12 + ScenarioInfo.Options.PlayerCount,
        math.floor(ScenarioInfo.MassPointDeposits / ScenarioInfo.Options.PlayerCount) - 1) * ScenarioInfo.ExtractorsPerDeposit
end

-- a map whose script closes a part of it: LOUD's own ScenarioFramework tells its AI, this game's keeps the area in MapData
local function PlayableArea()
    local area, size = ScenarioInfo.MapData and ScenarioInfo.MapData.PlayableRect, ScenarioInfo.size
    if area and (area[1] > 0 or area[2] > 0 or area[3] < size[1] or area[4] < size[2]) then
        ScenarioInfo.Playablearea = area
    else
        ScenarioInfo.Playablearea = nil
    end
end

-- Run once, from the end of BeginSession, when the game has LOUD brains.
function Run()
    local loud = ScenarioInfo.LoudBrains
    if not loud or not loud[1] or ScenarioInfo.LoudSetupDone then return end
    ScenarioInfo.LoudSetupDone = true
    local options = ScenarioInfo.Options
    if not options.PlayerCount then
        local n = 0
        for _, other in ArmyBrains do if not ArmyIsCivilian(other:GetArmyIndex()) then n = n + 1 end end
        options.PlayerCount = n
    end
    ScenarioInfo.biggestTeamSize = 0
    for _, brain in ArmyBrains do EnsureFields(brain) end
    PlayableArea()
    ForkThread(function() while true do WaitTicks(50) PlayableArea() end end)
    MassPoints()

    -- teams first (all of them: the sizes need every army), then each AI's own systems
    for _, brain in ArmyBrains do
        if not ArmyIsCivilian(brain:GetArmyIndex()) then
            local ok, why = pcall(InitializeTeams, brain)
            if not ok then WARN("LOUD AI: teams of " .. tostring(brain.Nickname) .. ": " .. tostring(why)) end
        end
    end
    -- the units mods offer to the AI (their lua/CustomUnits lists), before any AI chooses what to build; LOUD does this at the
    -- same place, once for each AI army (TODO 235). With no mod on there is nothing to read.
    for _, brain in loud do
        local ok, why = pcall(LU.AddCustomUnitSupport, brain)
        if not ok then WARN("LOUD AI: units of mods for " .. tostring(brain.Nickname) .. ": " .. tostring(why)) end
    end
    for _, brain in loud do
        local told, reason = pcall(import('/moho64ui/loud/signals.lua').Commanders, brain)
        if not told then WARN("LOUD AI: start signals of " .. tostring(brain.Nickname) .. ": " .. tostring(reason)) end
        local ok, why = pcall(Parts.InitializeSkirmishSystems, brain)
        if not ok then WARN("LOUD AI: start-up of " .. tostring(brain.Nickname) .. ": " .. tostring(why)) end
    end

    -- the cheat set-up of each AI (needs the team sizes)
    ScenarioInfo.TeamMassPointList = {}
    for _, brain in loud do
        local ok, why = pcall(function()
            brain.NeedTransports = true
            brain.OutnumberedRatio = math.max(1, ScenarioInfo.biggestTeamSize / brain.TeamSize)
            brain.MassPointShare = math.min(12 + options.PlayerCount,
                math.floor(ScenarioInfo.MassPointDeposits / options.PlayerCount) - 1) * ScenarioInfo.ExtractorsPerDeposit
            if brain.OutnumberedRatio >= brain.CheatValue then
                brain.MassPointShare = math.min((math.floor(ScenarioInfo.MassPointDeposits / options.PlayerCount) + 1) * ScenarioInfo.ExtractorsPerDeposit,
                    math.floor(brain.MassPointShare * (brain.OutnumberedRatio / brain.CheatValue)))
            end
            AIUtil.SetupAICheat(brain)
            if brain.Personality == 'loud' then
                -- how many units may start a self-upgrade at once
                brain.UpgradeIssued = 0
                brain.UpgradeIssuedLimit = 1
                if brain.OutnumberedRatio > 1.0 then
                    brain.UpgradeIssuedLimit = brain.UpgradeIssuedLimit + 1
                    if brain.OutnumberedRatio >= 1.5 then
                        if brain.OutnumberedRatio >= 2.0 then
                            brain.UpgradeIssuedLimit = brain.UpgradeIssuedLimit + 1
                            if brain.OutnumberedRatio >= 4.0 then brain.UpgradeIssuedLimit = brain.UpgradeIssuedLimit + 1 end
                        end
                    end
                end
                LU.BuildScoutLocations(brain)
                if not ScenarioInfo.TeamMassPointList[brain.Team] then
                    ScenarioInfo.TeamMassPointList[brain.Team] = {}
                    if ScenarioInfo.StartingMassPointList[1] then
                        ScenarioInfo.TeamMassPointList[brain.Team] = table.copy(ScenarioInfo.StartingMassPointList)
                    end
                end
                brain.StartingMassPointList = {}
                if brain.OutnumberedRatio >= 1.5 and brain.VeterancyMult < brain.OutnumberedRatio and options['PrebuiltUnits'] == 'Off' then
                    brain:OnSpawnPreBuiltUnits(math.max(1, brain.OutnumberedRatio))
                end
                brain.WaveThread = ForkThread(LU.SpawnWaveThread, brain)
            end
            AIUtil.SetupAICheatUnitCap(brain, ScenarioInfo.biggestTeamSize)
        end)
        if not ok then WARN("LOUD AI: cheat set-up of " .. tostring(brain.Nickname) .. ": " .. tostring(why)) end
    end

    -- each team takes the mass points nearest to its AIs
    for k, v in ScenarioInfo.TeamMassPointList do
        local count, apply = 0, true
        while apply do
            apply = false
            for _, brain in ArmyBrains do
                if ScenarioInfo.TeamMassPointList[brain.Team] and count < (brain.MassPointShare or 0) then
                    if brain.BrainType == 'AI' and brain.Team == k and brain.StartingMassPointList then
                        local at = { brain.StartPosX or 0, 0, brain.StartPosZ or 0 }
                        if not brain.StartPosX then
                            local x, z = brain:GetArmyStartPos()
                            brain.StartPosX, brain.StartPosZ = x, z
                            at = { x, 0, z }
                        end
                        table.sort(ScenarioInfo.TeamMassPointList[brain.Team], function(a, b) return VDist3(a.Position, at) < VDist3(b.Position, at) end)
                        if ScenarioInfo.TeamMassPointList[brain.Team][1] then
                            table.insert(brain.StartingMassPointList, table.remove(ScenarioInfo.TeamMassPointList[brain.Team], 1))
                            apply = true
                        end
                    end
                end
            end
            count = count + 1
        end
    end
    LU.StartAdaptiveCheatThreads()
    ScenarioInfo.StartingMassPointList = nil
    ScenarioInfo.TeamMassPointList = nil
    LOG("LOUD AI: the game-wide set-up is done for " .. table.getn(loud) .. " AI(s)")
end
