categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
--   /lua/ai/Loud_AI_Artillery_Builders.lua

local UCBC  = '/moho64ui/loud/editor/unitcountbuildconditions.lua'
local EBC   = '/moho64ui/loud/editor/economybuildconditions.lua'
local LUTL  = '/moho64ui/loud/loudutilities.lua'
local MIBC  = '/moho64ui/loud/editor/miscbuildconditions.lua'

local CategoryRestricted = import('/moho64ui/loud/game.lua').CategoryRestricted

local LessThan30MinutesRemain = function(self, aiBrain)

	if aiBrain.VictoryTime then

		if aiBrain.VictoryTime < ( aiBrain.CycleTime + ( 60 * 30 ) ) then	-- less than 30 minutes left

			return true

		end

	end

	return false

end

local ANTIARTY      = categories.ANTIARTILLERY
local ARTY          = categories.ARTILLERY
local SHIELD        = categories.SHIELD
local STRUCTURE     = categories.STRUCTURE
local STRATEGIC     = categories.STRATEGIC

local T4ARTY        = categories.ueb2401 + categories.xab2307 + categories.url0401 + categories.xsb2401

local NUKE          = STRUCTURE * categories.NUKE

local TECH1         = categories.TECH1
local TECH2         = categories.TECH2


LoudBuilderGroup {BuilderGroupName = 'Engineer Artillery Construction T3', BuildersRestriction = 'STRATEGICARTILLERY', BuildersType = 'EngineerBuilder',
	
    LoudBuilder {BuilderName = 'Artillery T3',
	
        PlatoonTemplate = 'EngineerBuilder',
        
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
		
        Priority = 750,
		
		PriorityFunction = function(self, aiBrain)

            if LessThan30MinutesRemain(self, aiBrain) then
                return 0, false
            end
            
            if aiBrain.LandBias > 1 then
                return self.Priority + 100, true
            end

            return self.Priority, true            
        end,

        BuilderConditions = {
			{ LUTL, 'NoBaseAlert', { 'LocationType' }},

			{ LUTL, 'GreaterThanEnergyIncome', { 18900 }},

			{ EBC, 'GreaterThanEconStorageCurrent', { 400, 5000 }},			

			{ EBC, 'GreaterThanEconTrendEfficiencyOverTime', { 2, 75, 1.0125, 1.025 }},

			{ UCBC, 'UnitsLessAtLocation', { 'LocationType', 4, (STRATEGIC * ARTY * STRUCTURE) - TECH2 }},

            { UCBC, 'CheckUnitRange', { 'LocationType', 'T3Artillery', STRUCTURE - TECH1} },
        },
		
        BuilderType = {'SubCommander'},
		
        BuilderData = {
			DesiresAssist = true,
            NumAssistees = 2,
			
            Construction = {
				Radius = 52,
                NearBasePerimeterPoints = true,
				
				BasePerimeterOrientation = 'FRONT',
				BasePerimeterSelection = true,
				
                BuildStructures = {'T3Artillery'},
            }
        }
    },
}

LoudBuilderGroup {BuilderGroupName = 'Engineer Artillery Construction T4', BuildersRestriction = 'EXPERIMENTALARTILLERY', BuildersType = 'EngineerBuilder',
	
	-- this platoon covers Mavor, Scathis, Ylonna Oss & Salvation
    LoudBuilder {BuilderName = 'Artillery Experimental',
	
        PlatoonTemplate = 'EngineerBuilder',
        
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
		
        Priority = 750,
		
		PriorityFunction = function(self, aiBrain)

            if LessThan30MinutesRemain(self, aiBrain) then
                return 0, false
            end
            
            if aiBrain.LandBias > 1 then
                return self.Priority + 100, true
            end

            return self.Priority, true            
        end,

		InstanceCount = 1,
		
        BuilderConditions = {
			{ LUTL, 'NoBaseAlert', { 'LocationType' }},

            --- only on maps > 20k
			{ MIBC, 'MapGreaterThan', { 1024 } },            

			{ LUTL, 'GreaterThanEnergyIncome', { 33600 }},
            
			{ LUTL, 'UnitsGreaterAtLocation', { 'LocationType', 4, STRUCTURE * SHIELD - ANTIARTY }},

			{ EBC, 'GreaterThanEconStorageCurrent', { 400, 5000 }},			

            { EBC, 'GreaterThanEconTrendEfficiencyOverTime', { 2, 75, 1.015, 1.025 }},

			{ UCBC, 'UnitsLessAtLocation', { 'LocationType', 3, T4ARTY }},
        },
		
        BuilderType = {'SubCommander'},
		
        BuilderData = {
			DesiresAssist = true,
            NumAssistees = 6,
			
            Construction = {
				Radius = 50,
                NearBasePerimeterPoints = true,
				
				BasePerimeterOrientation = 'FRONT',
				BasePerimeterSelection = true,
				
                BuildStructures = {'T4Artillery'},
            }
        }
    },
}

LoudBuilderGroup {BuilderGroupName = 'Engineer Artillery Construction T3 Expansions', BuildersRestriction = 'STRATEGICARTILLERY', BuildersType = 'EngineerBuilder',
	
    LoudBuilder {BuilderName = 'Artillery T3 Expansions',
	
        PlatoonTemplate = 'EngineerBuilder',
        
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
		
        Priority = 750,
		
		PriorityFunction = function(self, aiBrain)

            if LessThan30MinutesRemain(self, aiBrain) then
                return 0, false
            end
            
            if aiBrain.LandBias > 1 then
                return self.Priority + 100, true
            end

            return self.Priority, true            
        end,

        BuilderConditions = {
            { LUTL, 'UnitCapCheckLess', { .85 } },

			{ LUTL, 'NoBaseAlert', { 'LocationType' }},

			{ LUTL, 'GreaterThanEnergyIncome', { 21000 }},
            
			{ LUTL, 'UnitsGreaterAtLocation', { 'LocationType', 4, STRUCTURE * SHIELD - ANTIARTY }},

			{ EBC, 'GreaterThanEconStorageCurrent', { 400, 5000 }},			
            
			{ EBC, 'GreaterThanEconTrendEfficiencyOverTime', { 2, 75, 1.0125, 1.025 }},

			{ UCBC, 'UnitsLessAtLocation', { 'LocationType', 4, (STRATEGIC * ARTY * STRUCTURE) - TECH2 }},

            { UCBC, 'CheckUnitRange', { 'LocationType', 'T3Artillery', STRUCTURE - TECH1} },
        },
		
        BuilderType = {'SubCommander'},
		
        BuilderData = {
			DesiresAssist = true,
            NumAssistees = 4,
            
            Construction = {
				Radius = 48,
                NearBasePerimeterPoints = true,
				
				BasePerimeterOrientation = 'FRONT',
				BasePerimeterSelection = true,
				
                BuildStructures = {'T3Artillery'},
            }
        }
    },
}

LoudBuilderGroup {BuilderGroupName = 'Engineer Artillery Construction T4 Expansions', BuildersRestriction = 'EXPERIMENTALARTILLERY', BuildersType = 'EngineerBuilder',

    LoudBuilder {BuilderName = 'Artillery Experimental Expansions',
	
        PlatoonTemplate = 'EngineerBuilder',
        
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
		
        Priority = 750,
		
		PriorityFunction = function(self, aiBrain)

            if LessThan30MinutesRemain(self, aiBrain) then
                return 0, false
            end
            
            if aiBrain.LandBias > 1 then
                return self.Priority + 100, true
            end

            return self.Priority, true            
        end,

		InstanceCount = 1,
		
        BuilderConditions = {
			{ LUTL, 'NoBaseAlert', { 'LocationType' }},

            --- only on maps > 20k
			{ MIBC, 'MapGreaterThan', { 1024 } },            

			{ LUTL, 'GreaterThanEnergyIncome', { 33600 }},

			{ LUTL, 'UnitsGreaterAtLocation', { 'LocationType', 4, STRUCTURE * SHIELD - ANTIARTY }},

			{ EBC, 'GreaterThanEconStorageCurrent', { 400, 5000 }},			

			{ EBC, 'GreaterThanEconTrendEfficiencyOverTime', { 2.5, 100, 1.02, 1.03 }},

			{ UCBC, 'UnitsLessAtLocation', { 'LocationType', 3, T4ARTY }},
        },
		
        BuilderType = {'SubCommander'},
		
        BuilderData = {
			DesiresAssist = true,
            NumAssistees = 6,
			
            Construction = {
				Radius = 46,
                NearBasePerimeterPoints = true,
				
				BasePerimeterOrientation = 'FRONT',
				BasePerimeterSelection = true,

                BuildStructures = {'T4Artillery'},
            }
        }
    },
}

LoudBuilderGroup {BuilderGroupName = 'Engineer Nuke Construction', BuildersRestriction = 'NUKE', BuildersType = 'EngineerBuilder',
	
    LoudBuilder {BuilderName = 'Nuke Silo',
	
        PlatoonTemplate = 'EngineerBuilder',
        
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
		
        Priority = 750,
		
		PriorityFunction = function(self, aiBrain)

            if LessThan30MinutesRemain(self, aiBrain) then
                return 0, false
            end
            
            if aiBrain.LandBias > 1 then
                return self.Priority + 100, true
            end

            return self.Priority, true            
        end,

        BuilderConditions = {
			{ LUTL, 'NoBaseAlert', { 'LocationType' }},		

            { LUTL, 'UnitCapCheckLess', { .95 } },		

			{ LUTL, 'GreaterThanEnergyIncome', { 16800 }},

			{ EBC, 'GreaterThanEconStorageCurrent', { 400, 5000 }},			
			
			{ EBC, 'GreaterThanEconTrendEfficiencyOverTime', { 2, 75, 1.0125, 1.025 }},

			{ UCBC, 'UnitsLessAtLocation', { 'LocationType', 4, NUKE }},			
        },
		
        BuilderType = {'SubCommander'},
		
        BuilderData = {
			DesiresAssist = true,
            NumAssistees = 4,
			
            Construction = {
			
				NearBasePerimeterPoints = true,
				
				BaseTemplateFile = '/moho64ui/loud/ai/aibuilders/loud_main_base_templates.lua',
				BaseTemplate = 'BaseDefenseLayout',
				
                BuildStructures = {'T3StrategicMissile'},
            }
        }
    },
}

LoudBuilderGroup {BuilderGroupName = 'Engineer Nuke Construction Expansions', BuildersRestriction = 'NUKE', BuildersType = 'EngineerBuilder',
	
    LoudBuilder {BuilderName = 'Nuke Silo Expansions',
	
        PlatoonTemplate = 'EngineerBuilder',
        
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
		
        Priority = 750,
		
		PriorityFunction = function(self, aiBrain)

            if LessThan30MinutesRemain(self, aiBrain) then
                return 0, false
            end
            
            if aiBrain.LandBias > 1 then
                return self.Priority + 100, true
            end

            return self.Priority, true            
        end,

        BuilderConditions = {
            { LUTL, 'UnitCapCheckLess', { .95 } },		

			{ LUTL, 'NoBaseAlert', { 'LocationType' }},

			{ LUTL, 'GreaterThanEnergyIncome', { 21000 }},

			{ EBC, 'GreaterThanEconStorageCurrent', { 400, 5000 }},			
			
			{ EBC, 'GreaterThanEconTrendEfficiencyOverTime', { 2.5, 100, 1.02, 1.03 }},

			{ UCBC, 'UnitsLessAtLocation', { 'LocationType', 1, NUKE }},			
        },
		
        BuilderType = {'SubCommander'},
		
        BuilderData = {
		
			DesiresAssist = true,
            NumAssistees = 3,
			
            Construction = {
			
				Radius = 1,

				NearBasePerimeterPoints = true,
				BasePerimeterOrientation = 'FRONT',
				
				BaseTemplateFile = '/moho64ui/loud/ai/aibuilders/loud_expansion_base_templates.lua',
				BaseTemplate = 'ExpansionLayout_II',
				
                BuildStructures = {'T3StrategicMissile'},
            }
        }
    },
}

