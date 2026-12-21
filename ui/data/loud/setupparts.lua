-- [LOUD AI port, Reforged] LOUD's InitializeSkirmishSystems as LOUD wrote it (LOUD AI by Sprouto and the LOUD team;
-- see CREDITS): the start-up of one AI's systems (monitors, pools, the main base).
local loudUtils = import('/moho64ui/loud/loudutilities.lua')

function InitializeSkirmishSystems(self)
    
    -- don't do anything else for a human player
    if self.BrainType == 'Human' then
        return
    end

    if ScenarioInfo.Options.AIResourceSharing == 'off' then
        
        self:SetResourceSharing(false)

    elseif ScenarioInfo.Options.AIResourceSharing == 'aiOnly' then

        for i, playerInfo in ArmyBrains do
            
            -- If this AI is allied to a human, disable resource sharing
            if playerInfo.BrainType == 'Human' and IsAlly(i, self.ArmyIndex) then
                
                self:SetResourceSharing(false)
                break
            end
        end

    else
        self:SetResourceSharing(true)
    end
    
    if ScenarioInfo.Options.FogOfWar == 'none' then
    
        LoudDebug("*AI DEBUG "..self.Nickname.." Fog of War turned off")
        
        self.NoFogOfWar = true
    end

    -- Create the Condition monitor
    self.ConditionsMonitor = import('/moho64ui/loud/sim/brainconditionsmonitor.lua').CreateConditionsMonitor(self)

    -- Create the Economy Data structures and start Economy monitor thread
    self:ForkThread1(loudUtils.EconomyMonitor)

    -- Base counters
    self.NumBases = 0
    self.NumBasesLand = 0
	self.NumBasesNaval = 0

	-- Veterancy multiplier
	self.VeterancyMult = 1.0

	-- set the base radius according to map size -- affects platoon formation radius and base alert radius
	local mapSizex = ScenarioInfo.size[1]

	local BuilderRadius = math.max(90, (mapSizex/16)) -- should give a range between 90 and 256+
	local BuilderRadius = math.min(BuilderRadius, 140) -- and then limit it to no more than 140

	local RallyPointRadius = 49	-- create automatic rally points at 49 from centre

	-- Set the flag that notes if an expansion base is being setup -- when an engineer takes on an expansion task, he'll set this flag to true
	-- when he dies or starts building the new base, he'll set it back to false
	-- we use this to keep the AI from doing more than one expansion at a time
	self.BaseExpansionUnderway = false

    --- create Persistent Pool platoons

    -- for isolating structures (used by LOUD AI)
    local structurepool = self:MakePlatoon('StructurePool','none')

    structurepool:UniquelyNamePlatoon('StructurePool')
    structurepool.BuilderName = 'Struc'
    structurepool.UsingTransport = true     -- insures that it never gets reviewed in a merge operation

	self.StructurePool = structurepool

    --- for isolating aircraft low on fuel (used by LOUD AI)
    local refuelpool = self:MakePlatoon('RefuelPool','none')

    refuelpool:UniquelyNamePlatoon('RefuelPool')
    refuelpool.BuilderName = 'Refuel'
    refuelpool.UsingTransport = true        -- never gets reviewed in a merge --

	self.RefuelPool = refuelpool

	--- the standard Army Pool
	local armypool = self:GetPlatoonUniquelyNamed('ArmyPool')

	armypool:UniquelyNamePlatoon('ArmyPool')
	armypool.BuilderName = 'Army'

	self.ArmyPool = armypool

	-- Start the Dead Base Monitor
	self:ForkThread1( loudUtils.DeadBaseMonitor )

    -- Start the Enemy Picker (AttackPlanner, etc)
    self.EnemyPickerThread = self:ForkThread( loudUtils.PickEnemy )

	-- Start the Path Generator
	self:ForkThread1( loudUtils.PathGeneratorThread )

    -- start PlatoonDistressMonitor
    self:ForkThread1( loudUtils.PlatoonDistressMonitor )

	-- start watching the intel data
	self:ForkThread1( loudUtils.ParseIntelThread )

	-- record the starting unit cap	
	-- caps of 1000+ trigger some conditions
	self.StartingUnitCap = GetArmyUnitCap(self.ArmyIndex)

    self:ForkThread( self.AddBuilderManagers, self:GetStartVector3f(), BuilderRadius, 'MAIN', false, RallyPointRadius, true, 'FRONT')

end
