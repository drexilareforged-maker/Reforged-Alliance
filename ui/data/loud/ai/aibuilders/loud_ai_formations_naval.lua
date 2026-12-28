categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
--  Loud_AI_Naval_Attack_Builders.lua

local UCBC  = '/moho64ui/loud/editor/unitcountbuildconditions.lua'
local TBC   = '/moho64ui/loud/editor/threatbuildconditions.lua'
local LUTL  = '/moho64ui/loud/loudutilities.lua'
local BHVR  = '/moho64ui/loud/ai/aibehaviors.lua'

-- this function will turn a builder off if the enemy is not active in the water
local IsEnemyNavalActive = function(self,aiBrain,manager)

	if aiBrain.NavalRatio and (aiBrain.NavalRatio > .011 and aiBrain.NavalRatio <= 10) then
		return self.OldPriority or self.Priority, true
	end

	return 10, true
	
end


local PlatoonCategoryCountAroundPosition    = moho.platoon_methods.PlatoonCategoryCountAroundPosition

local BATTLESHIP    = categories.BATTLESHIP
local BOMBARD       = categories.BOMBARDMENT
local CRUISER       = categories.CRUISER
local DEFENSIVE     = categories.DEFENSIVEBOAT
local DESTROYER     = categories.DESTROYER
local FRIGATE       = categories.FRIGATE
local SUBMARINE     = categories.SUBMARINE + categories.xes0102

local DEFENSE       = categories.DEFENSE
local ECONOMIC      = categories.ECONOMIC
local FACTORY       = categories.FACTORY
local MOBILE        = categories.MOBILE
local NAVAL         = categories.NAVAL
local STRUCTURE     = categories.STRUCTURE
local NUKE          = categories.NUKE

LoudBuilderGroup {BuilderGroupName = 'Sea Scout Formations', BuildersType = 'PlatoonFormBuilder',

    LoudBuilder {BuilderName = 'Water Scout Formation',
	
        PlatoonTemplate = 'T1WaterScoutForm',

		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'}, {BHVR, 'RetreatAI'}  },

		PlatoonAddPlans = { 'DistressResponseAI', 'PlatoonCallForHelpAI' },		

		PlatoonAIPlan = 'ScoutingAI',

        Priority = 740,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio >= 10 then
                    return 11, true
                end
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

        InstanceCount = 5,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
		BuilderConditions = {
            { LUTL, 'NavalStrengthRatioLessThan', { 10 } },

			{ LUTL, 'NoBaseAlert', { 'LocationType' }},

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, FRIGATE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, SUBMARINE }},
		},
    },

}

LoudBuilderGroup {BuilderGroupName = 'Sea Scout Formations - Small', BuildersType = 'PlatoonFormBuilder',

    LoudBuilder {BuilderName = 'Water Scout Formation - Small',
	
        PlatoonTemplate = 'T1WaterScoutForm',

		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'}, {BHVR, 'RetreatAI'} },

		PlatoonAddPlans = { 'DistressResponseAI', 'PlatoonCallForHelpAI' },		

		PlatoonAIPlan = 'ScoutingAI',

        Priority = 740,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio >= 10 then
                    return 11, true
                end
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

        InstanceCount = 3,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
		BuilderConditions = {
            { LUTL, 'NavalStrengthRatioLessThan', { 10 } },

			{ LUTL, 'NoBaseAlert', { 'LocationType' }},

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, FRIGATE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, SUBMARINE }},            
		},
    },
}

LoudBuilderGroup {BuilderGroupName = 'Naval Formations', BuildersType = 'PlatoonFormBuilder',

    -- this builder drives action only when naval strength is very high
    LoudBuilder {BuilderName = 'Water Scout Formation - High Strength',
	
        PlatoonTemplate = 'T1WaterScoutForm',

		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'}, {BHVR, 'RetreatAI'}  },

		PlatoonAddPlans = { 'DistressResponseAI', 'PlatoonCallForHelpAI' },		

		PlatoonAIPlan = 'ScoutingAI',

        Priority = 750,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio < 6 then
                    return 11, true
                end
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

        InstanceCount = 1,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
		BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { 6 } },

			{ LUTL, 'NoBaseAlert', { 'LocationType' }},

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, FRIGATE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, SUBMARINE }},
		},
    },    

	-- we always hunt water MEX
    LoudBuilder {BuilderName = 'Sub Sea Attack MEX',
	
        PlatoonTemplate = 'MassAttackNaval',
		
		PlatoonAIPlan = 'GuardPointNaval',
		
		PlatoonAddFunctions = { {BHVR, 'BroadcastPlatoonPlan'}, {BHVR, 'RetreatAI'} },
		
		PlatoonAddPlans = { 'DistressResponseAI', 'PlatoonCallForHelpAI' },
		
        Priority = 750,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 7 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,
		
        InstanceCount = 2,
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'UnitCapCheckLess', { .95 } },

			{ LUTL, 'NoBaseAlert', { 'LocationType' }},

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 8, SUBMARINE }},
        },
		
        BuilderData = {
			DistressRange = 160,
            DistressReactionTime = 32,
			DistressTypes = 'Naval',
			DistressThreshold = 8,
			
			MissionTime = 1200,		-- 20 minute mission			
			
			PointType = 'Unit',
			PointCategory = ECONOMIC + FACTORY,
			PointSourceSelf = true,
			PointFaction = 'Enemy',
			PointRadius = 2000,
			PointSort = 'Safest',
			PointMin = 200,
			PointMax = 2000,
			
			StrCategory = STRUCTURE * DEFENSE,
			StrRadius = 32,
			StrTrigger = false,
			StrMin = -1,
			StrMax = 12,
            
            ThreatMin = -999,
            ThreatMaxRatio = 1.2,
            ThreatRings = 0,
            ThreatType = 'AntiSub',
			
			UntCategory = NAVAL * MOBILE,
			UntRadius = 64,
			UntTrigger = false,
			UntMin = -1,
			UntMax = 12,
			
            PrioritizedCategories = { 'FACTORY','ECONOMIC' },
			
			GuardRadius = 40,
			GuardTimer = 6,
			
			MergeLimit = 18,
			
			AggressiveMove = true,
			
			AllowInWater = "Only",
			
			UseFormation = 'AttackFormation',
        },
    },	

    -- SEA ATTACK formations only appear when there is enemy Naval Activity

    -- T1 Sea Attack only forms when Naval Ratio < 4 to conserve units for bigger formations when ratio is higher
    -- and will not form if there are ANY Battleships at the location
    LoudBuilder {BuilderName = 'T1 Sea Attack - UEF',
	
        PlatoonTemplate = 'SeaAttack Small',

		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'}, {BHVR, 'RetreatAI'} },

		PlatoonAIPlan = 'AttackForceAI',

		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },

        Priority = 750,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio < .1 or aiBrain.NavalRatio > 10 then
                    return 11, true
                end
             
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 2 then 
                    return 11, true
                end  
                
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) > 0 then
                    return 11, true
                end

            else
                return 10, true
            end
        end,

		FactionIndex = 1,

        InstanceCount = 2,

		RTBLocation = 'Any',

        BuilderType = 'Any',

        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioLessThan', { 4 } },
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, FRIGATE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 1, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, DEFENSIVE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, DESTROYER }},
        },
		
        BuilderData = {
			DistressRange = 160,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 6,
			
			MissionTime = 540,		-- 9 minute mission
            SearchRadius = 180,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'AttackFormation',
			
			PrioritizedCategories = { 'NAVAL FACTORY','NAVAL MOBILE','ECONOMIC STRUCTURE', },
        },
    },
	
    LoudBuilder {BuilderName = 'T1 Sea Attack - Aeon',
	
        PlatoonTemplate = 'SeaAttack Small',

		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'}, {BHVR, 'RetreatAI'} },

		PlatoonAIPlan = 'AttackForceAI',

		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },

        Priority = 750,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio < .1 or aiBrain.NavalRatio > 10 then
                    return 11, true
                end
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 2 then 
                    return 11, true
                end  
                
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) > 0 then
                    return 11, true
                end

            else
                return 10, true
            end
        end,

		FactionIndex = 2,

        InstanceCount = 2,

		RTBLocation = 'Any',

        BuilderType = 'Any',

        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioLessThan', { 4 } },
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, FRIGATE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 1, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 1, DESTROYER }},
        },
		
        BuilderData = {
			DistressRange = 160,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 8,
			
			MissionTime = 540,		-- 9 minute mission
            SearchRadius = 180,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'AttackFormation',
			
			PrioritizedCategories = { 'NAVAL FACTORY','NAVAL MOBILE','ECONOMIC STRUCTURE', },
        },
    },
	
    LoudBuilder {BuilderName = 'T1 Sea Attack - Cybran',
	
        PlatoonTemplate = 'SeaAttack Small',

		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'}, {BHVR, 'RetreatAI'} },

		PlatoonAIPlan = 'AttackForceAI',

		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },

        Priority = 750,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio < .1 or aiBrain.NavalRatio > 10 then
                    return 11, true
                end
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 2 then 
                    return 11, true
                end  
                
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) > 0 then
                    return 11, true
                end

            else
                return 10, true
            end
        end,

		FactionIndex = 3,

        InstanceCount = 2,

		RTBLocation = 'Any',

        BuilderType = 'Any',

        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioLessThan', { 4 } },
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, FRIGATE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 1, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, DEFENSIVE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, DESTROYER }},
        },
		
        BuilderData = {
			DistressRange = 160,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 8,

			MissionTime = 540,		-- 9 minute mission
            SearchRadius = 180,     -- use Prioritized Categories as primary target selection
            
			UseFormation = 'AttackFormation',

			PrioritizedCategories = { 'NAVAL FACTORY','NAVAL MOBILE','ECONOMIC STRUCTURE', },
        },
    },
	
    LoudBuilder {BuilderName = 'T1 Sea Attack - Sera',
	
        PlatoonTemplate = 'SeaAttack Small',

		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'}, {BHVR, 'RetreatAI'} },

		PlatoonAIPlan = 'AttackForceAI',

		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },

        Priority = 750,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio < .1 or aiBrain.NavalRatio > 10 then
                    return 11, true
                end
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 2 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DESTROYER, manager.Location, manager.Radius ) < 1 then 
                    return 11, true
                end  
                
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) > 0 then
                    return 11, true
                end

            else
                return 10, true
            end
        end,

		FactionIndex = 4,

        InstanceCount = 2,

		RTBLocation = 'Any',

        BuilderType = 'Any',

        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioLessThan', { 4 } },
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, FRIGATE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 1, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, DESTROYER }},
        },
		
        BuilderData = {
			DistressRange = 160,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 8,
			
			MissionTime = 540,		-- 9 minute mission
            SearchRadius = 180,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'AttackFormation',

			PrioritizedCategories = { 'NAVAL FACTORY','NAVAL MOBILE','ECONOMIC STRUCTURE', },
        },
    },

    -- T2 Sea Attack is the first real flotilla with Battleships
    LoudBuilder {BuilderName = 'T2 Sea Attack - UEF',
	
        PlatoonTemplate = 'SeaAttack Medium',
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'AttackForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },
		
        Priority = 751,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) < 1 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DESTROYER, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 9 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DEFENSIVE, manager.Location, manager.Radius ) < 2 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

		FactionIndex = 1,
		
        InstanceCount = 2,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, BATTLESHIP }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, DESTROYER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, FRIGATE }},
   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 8, SUBMARINE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 1, DEFENSIVE }},
        },
		
        BuilderData = {
			DistressRange = 185,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 12,
			
			MissionTime = 720,		-- 12 minute mission
            SearchRadius = 220,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'GrowthFormation',
			
			PrioritizedCategories = { 'NAVAL FACTORY','NAVAL MOBILE','SUBCOMMANDER','EXPERIMENTAL NAVAL', },
        },
    },
	
    LoudBuilder {BuilderName = 'T2 Sea Attack - Aeon',
	
        PlatoonTemplate = 'SeaAttack Medium',
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'AttackForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },
		
        Priority = 751,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) < 1 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DESTROYER, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 9 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

		FactionIndex = 2,
		
        InstanceCount = 2,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, BATTLESHIP }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, DESTROYER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, FRIGATE }},
   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 8, SUBMARINE }},
        },
		
        BuilderData = {
		
			DistressRange = 185,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 12,
			
			MissionTime = 720,		-- 12 minute mission
            SearchRadius = 220,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'GrowthFormation',

			PrioritizedCategories = { 'NAVAL FACTORY','NAVAL MOBILE','SUBCOMMANDER','EXPERIMENTAL NAVAL', },
        },
    },
	
    LoudBuilder {BuilderName = 'T2 Sea Attack - Cybran',
	
        PlatoonTemplate = 'SeaAttack Medium',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'AttackForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },
		
        Priority = 751,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) < 1 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DESTROYER, manager.Location, manager.Radius ) < 2 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 9 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DEFENSIVE, manager.Location, manager.Radius ) < 2 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

		FactionIndex = 3,
		
        InstanceCount = 2,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, BATTLESHIP }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 1, DESTROYER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, FRIGATE }},
   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 8, SUBMARINE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 1, DEFENSIVE }},
        },
		
        BuilderData = {
			DistressRange = 185,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 12,
			
			MissionTime = 720,		-- 12 minute mission
            SearchRadius = 220,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'GrowthFormation',
			
			PrioritizedCategories = { 'NAVAL FACTORY','NAVAL MOBILE','SUBCOMMANDER','EXPERIMENTAL NAVAL', },
        },
    },
	
    LoudBuilder {BuilderName = 'T2 Sea Attack - Sera',
	
        PlatoonTemplate = 'SeaAttack Medium',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'AttackForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },
		
        Priority = 751,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) < 1 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DESTROYER, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 9 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

		FactionIndex = 4,
		
        InstanceCount = 2,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, BATTLESHIP }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, DESTROYER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, FRIGATE }},
   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 8, SUBMARINE }},
        },
		
        BuilderData = {
			DistressRange = 185,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 12,
			
			MissionTime = 720,		-- 12 minute mission
            SearchRadius = 220,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'GrowthFormation',

			PrioritizedCategories = { 'NAVAL FACTORY','NAVAL MOBILE','SUBCOMMANDER','EXPERIMENTAL NAVAL', },
        },
    },


    LoudBuilder {BuilderName = 'T3 Sea Attack - UEF',
	
        PlatoonTemplate = 'SeaAttack Large',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'AttackForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },
		
        Priority = 752,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DESTROYER, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 7 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 15 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DEFENSIVE, manager.Location, manager.Radius ) < 6 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

		FactionIndex = 1,
		
        InstanceCount = 3,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, BATTLESHIP }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, DESTROYER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 6, FRIGATE }},
   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 14, SUBMARINE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 5, DEFENSIVE }},
        },
		
        BuilderData = {
			DistressRange = 225,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 15,
			
			MissionTime = 1320,		-- 22 minute mission
            SearchRadius = 220,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'GrowthFormation',
			
			PrioritizedCategories = { 'NAVAL','SUBCOMMANDER','EXPERIMENTAL NAVAL','EXPERIMENTAL STRUCTURE','EXPERIMENTAL LAND', },
        },
    },
	
    LoudBuilder {BuilderName = 'T3 Sea Attack - Aeon',
	
        PlatoonTemplate = 'SeaAttack Large',
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'AttackForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },
		
        Priority = 752,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DESTROYER, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 7 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 9 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

		FactionIndex = 2,
		
        InstanceCount = 3,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, BATTLESHIP }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, DESTROYER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 6, FRIGATE }},
   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 8, SUBMARINE }},
        },
		
        BuilderData = {
			DistressRange = 225,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 15,
			
			MissionTime = 1320,		-- 22 minute mission
            SearchRadius = 220,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'GrowthFormation',
			
			PrioritizedCategories = { 'NAVAL','SUBCOMMANDER','EXPERIMENTAL NAVAL','EXPERIMENTAL STRUCTURE','EXPERIMENTAL LAND', },
        },
    },
	
    LoudBuilder {BuilderName = 'T3 Sea Attack - Cybran',
	
        PlatoonTemplate = 'SeaAttack Large',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'AttackForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },
		
        Priority = 752,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DESTROYER, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 7 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 9 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DEFENSIVE, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

		FactionIndex = 3,
		
        InstanceCount = 3,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, BATTLESHIP }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, DESTROYER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 6, FRIGATE }},
   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 8, SUBMARINE }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, DEFENSIVE }},
        },
		
        BuilderData = {
			DistressRange = 225,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 15,
			
			MissionTime = 1320,		-- 22 minute mission
            SearchRadius = 220,     -- use Prioritized Categories as primary target selection
			
			UseFormation = 'GrowthFormation',
			
			PrioritizedCategories = { 'NAVAL','SUBCOMMANDER','EXPERIMENTAL NAVAL','EXPERIMENTAL STRUCTURE','EXPERIMENTAL LAND', },
        },
    },

    LoudBuilder {BuilderName = 'T3 Sea Attack - Sera',
	
        PlatoonTemplate = 'SeaAttack Large',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'AttackForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI','DistressResponseAI' },
		
        Priority = 752,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BATTLESHIP, manager.Location, manager.Radius ) < 3 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, DESTROYER, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 7 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 9 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

		FactionIndex = 4,
		
        InstanceCount = 3,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { .1 } },

   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 2, BATTLESHIP }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 4, DESTROYER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, CRUISER }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 6, FRIGATE }},
   			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 8, SUBMARINE }},
        },
		
        BuilderData = {
			DistressRange = 225,
            DistressReactionTime = 32,            
			DistressTypes = 'Naval',
			DistressThreshold = 15,
			
			MissionTime = 1320,		-- 22 minute mission
            SearchRadius = 220,     -- use Prioritized Categories as primary target selection            
			
			UseFormation = 'GrowthFormation',
			
			PrioritizedCategories = { 'NAVAL','SUBCOMMANDER','EXPERIMENTAL NAVAL','EXPERIMENTAL STRUCTURE','EXPERIMENTAL LAND', },
        },
    },

    -- NAVAL BOMBARDMENT
    LoudBuilder {BuilderName = 'Sea Attack - Local Raiding',
	
        PlatoonTemplate = 'SeaAttack Local',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'BombardForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI' },
		
        Priority = 752,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio < 0.6 or aiBrain.NavalRatio > 3 then
                    return 11, true
                end
             
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

        InstanceCount = 1,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioLessThan', { 3 } },        
            { LUTL, 'NavalStrengthRatioGreaterThan', { .6 } },

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, FRIGATE }},
        },
		
        BuilderData = {
        
            BombardRange = 24, -- (LOUD: 30, for frigates' guns of 36; 28 in this game)
            
            MergeLimit = 12,
            
            MissionRadius = 750,    -- radius for target position acquisition
			
			MissionTime = 720,		-- 12 minute mission
			
			UseFormation = 'AttackFormation',
			
			PrioritizedCategories = { 'ECONOMIC','ENGINEER','NAVAL','LAND' },
        },
    },

    LoudBuilder {BuilderName = 'Sea Attack - Coastal Raiding',
	
        PlatoonTemplate = 'SeaAttack Raiding',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'BombardForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI' },
		
        Priority = 753,
		
		PriorityFunction = function(self, aiBrain, manager)
          
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio < 3 or aiBrain.NavalRatio > 4.5 then
                    return 11, true
                end
              
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  

            else
                return 10, true
            end
        end,

        InstanceCount = 2,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioLessThan', { 4.5 } },        
            { LUTL, 'NavalStrengthRatioGreaterThan', { 3 } },

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, FRIGATE }},
        },
		
        BuilderData = {
        
            BombardRange = 26, -- (LOUD: 32)
            
            MergeLimit = 12,
            
            MissionRadius = 1200,
			
			MissionTime = 1500,		-- 25 minute mission
			
			UseFormation = 'AttackFormation',
			
			PrioritizedCategories = { 'ECONOMIC','FACTORY','ENGINEER','DEFENSE','NAVAL','LAND' },
        },
    },

-- Bombardment platoons only differ with respect to the level of air control the AI has 
-- this alters the number of Cruisers required to form the platoon
    LoudBuilder {BuilderName = 'Sea Attack - Bombardment - High Air Ratio',
	
        PlatoonTemplate = 'SeaAttack Bombardment',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'BombardForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI' },
		
        Priority = 754,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio < 4 or aiBrain.AirRatio < 3 then
                    return 11, true
                end
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BOMBARD, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 2 then 
                    return 11, true
                end  

                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
    
            else
                return 10, true
            end
        end,

        InstanceCount = 3,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { 4 } },
            { LUTL, 'AirStrengthRatioGreaterThan', { 3 } },

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, BOMBARD }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 1, CRUISER }},
        },
		
        BuilderData = {
        
            BombardRange = 100,
            
            MissionRadius = 1800,
			
			MissionTime = 2400,		-- 40 minute mission
			
			UseFormation = 'LOUDClusterFormation',
			
			PrioritizedCategories = { 'ECONOMIC', 'FACTORY','EXPERIMENTAL NAVAL','EXPERIMENTAL STRUCTURE','EXPERIMENTAL LAND','NAVAL','LAND' },
        },
    },
    
    LoudBuilder {BuilderName = 'Sea Attack - Bombardment',
	
        PlatoonTemplate = 'SeaAttack Bombardment',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAIPlan = 'BombardForceAI',		
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI' },
		
        Priority = 754,
		
		PriorityFunction = function(self, aiBrain, manager)
            
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
            
                if aiBrain.NavalRatio < 4 or aiBrain.AirRatio > 3 then
                    return 11, true
                end
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, BOMBARD, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  
            
                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, CRUISER, manager.Location, manager.Radius ) < 4 then 
                    return 11, true
                end  

                if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, FRIGATE, manager.Location, manager.Radius ) < 5 then 
                    return 11, true
                end  
    
            else
                return 10, true
            end
        end,

        InstanceCount = 3,
		
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NavalStrengthRatioGreaterThan', { 4 } },        
            { LUTL, 'AirStrengthRatioLessThan', { 3 } },

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, BOMBARD }},
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, CRUISER }},
        },
		
        BuilderData = {
        
            BombardRange = 100,
            
            MissionRadius = 1800,
			
			MissionTime = 2400,		-- 40 minute mission
			
			UseFormation = 'LOUDClusterFormation',
			
			PrioritizedCategories = { 'ECONOMIC', 'FACTORY','EXPERIMENTAL NAVAL','EXPERIMENTAL STRUCTURE','EXPERIMENTAL LAND','NAVAL','LAND' },
        },
    },

    LoudBuilder {BuilderName = 'Naval Base Sub Patrol',
	
        PlatoonTemplate = 'SeaAttack Submarine - Base Patrol',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'}, },
		
		PlatoonAddPlans = { 'DistressResponseAI','PlatoonCallForHelpAI' },
		
		PlatoonAIPlan = 'PlatoonPatrolPointAI',
		
        Priority = 745,
		
		PriorityFunction = function(self, aiBrain, manager)

            if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, SUBMARINE, manager.Location, manager.Radius ) < 4 then 
                return 11, true
            end  

        end,


        InstanceCount = 2,
		
        BuilderType = 'Any',
		
        BuilderConditions = {
			{ TBC, 'ThreatCloserThan', { 'LocationType', 250, 75, 'Naval' }},

			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 3, SUBMARINE }},            
        },
		
        BuilderData = {
			DistressRange = 200,
            DistressReactionTime = 32,
			DistressTypes = 'Naval',
			DistressThreshold = 6,
			
			BasePerimeterOrientation = '',
			
			Radius = 75,
			
			PatrolTime = 240,	-- 4 minutes
			PatrolType = true,
        },

    },

    -- NAVAL BASE Patrols only appear if there is a NAVAL threat
    -- within 8km of the naval base - therefore these can still 
    -- form even if intel says no enemy naval activity.
--[[    
    LoudBuilder {BuilderName = 'Naval Base Patrol',
	
        PlatoonTemplate = 'SeaAttack Medium - Base Patrol',
        
		PlatoonAddFunctions = { {BHVR, 'AirLandToggle'}, {BHVR, 'BroadcastPlatoonPlan'}, },
		
		PlatoonAddPlans = { 'DistressResponseAI','PlatoonCallForHelpAI' },
		
		PlatoonAIPlan = 'PlatoonPatrolPointAI',
		
        Priority = 745,

        InstanceCount = 2,
		
        BuilderType = 'Any',
		
        BuilderData = {
			DistressRange = 160,
			DistressTypes = 'Naval',
			DistressThreshold = 6,
			
			BasePerimeterOrientation = '',
			
			Radius = 75,
			
			PatrolTime = 240,	-- 4 minutes
			PatrolType = true,
        },
		
        BuilderConditions = {
			{ TBC, 'ThreatCloserThan', { 'LocationType', 250, 75, 'Naval' }},
        },
    },
--]]
	
--[[	
	-- this is supressed for now - 
	LoudBuilder {BuilderName = 'T3 Sea Attack Nuke',
	
        PlatoonTemplate = 'SeaNuke',
		PlatoonAddFunctions = { {BHVR, 'BroadcastPlatoonPlan'} },
		
		PlatoonAddPlans = { 'PlatoonCallForHelpAI' },
		
		PlatoonAIPlan = 'AttackForceAI',		

        Priority = 0,	--700,
		
        InstanceCount = 3,
		RTBLocation = 'Any',
		
        BuilderType = 'Any',
		
        BuilderData = {
		
			MergeLimit = 1,
			UseFormation = 'AttackFormation',
            ThreatWeights = {
                IgnoreStrongerTargetsRatio = 100.0, 
                PrimaryThreatTargetType = 'Naval',
                SecondaryThreatTargetType = 'Economy',
                SecondaryThreatWeight = 0.1,
                WeakAttackThreatWeight = 1,
                VeryNearThreatWeight = 10,
                NearThreatWeight = 5,
                MidThreatWeight = 1,                
                FarThreatWeight = 1,            
            },
			
        },
		
		BuilderConditions = {
		
			{ UCBC, 'PoolGreaterAtLocation', { 'LocationType', 0, NUKE }},
			
        },
    },
--]]
	
	LoudBuilder {BuilderName = 'Reinforce Primary - Naval',
	
        PlatoonTemplate = 'SeaAttack Reinforcement',
        
		PlatoonAddFunctions = { {BHVR, 'BroadcastPlatoonPlan'}, {BHVR, 'PlatoonWatchPrimarySeaAttackBase'} },
		
		PlatoonAIPlan = 'ReinforceNavalAI',
		
        Priority = 10,
		
		PriorityFunction = function(self, aiBrain, manager)
        
            if aiBrain.BuilderManagers[manager.LocationType].PrimarySeaAttackBase then
                return 10, true
            end

            if PlatoonCategoryCountAroundPosition( aiBrain.ArmyPool, MOBILE * NAVAL, manager.Location, manager.Radius ) < 2 then 
                return 11, true
            end

            return 800, true

        end,

        InstanceCount = 2,
		
        BuilderType = 'Any',
		
        BuilderConditions = {
            { LUTL, 'NoBaseAlert', { 'LocationType' }},
			{ TBC, 'ThreatFurtherThan', { 'LocationType', 300, 'Naval', 500 }},            
        },
		
        BuilderData = {
            UseFormation = 'GrowthFormation',
        },    
    },
	
}