categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
--  Loud_AI_Engineer_Intel_Builders.lua
--- Builds all intelligence gathering units such
--- as air and land scouts, radar, sonar & optics 

local UCBC  = '/moho64ui/loud/editor/unitcountbuildconditions.lua'
local EBC   = '/moho64ui/loud/editor/economybuildconditions.lua'
local LUTL  = '/moho64ui/loud/loudutilities.lua'
local MIBC  = '/moho64ui/loud/editor/miscbuildconditions.lua'

local GetArmyUnitCap        = GetArmyUnitCap
local GetArmyUnitCostTotal  = GetArmyUnitCostTotal

local UnitsGreaterAtLocation                        = import(UCBC).UnitsGreaterAtLocation
local UnitsLessAtLocation                           = import(UCBC).UnitsLessAtLocation

local OPTICS    = categories.OPTICS
local RADAR     = categories.STRUCTURE * categories.OVERLAYRADAR * categories.INTELLIGENCE
local SONAR     = categories.STRUCTURE * categories.OVERLAYSONAR * categories.INTELLIGENCE
local T3ENERGY  = categories.ENERGYPRODUCTION * categories.TECH3


LoudBuilderGroup {BuilderGroupName = 'Engineer Radar Construction - Expansions', BuildersType = 'EngineerBuilder',
	
    LoudBuilder {BuilderName = 'Radar Engineer T1 - Expansion',
	
        PlatoonTemplate = 'EngineerBuilder',
		
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
		
        Priority = 760,

        PriorityFunction = function( builder, aiBrain, unit, manager )
        
            if aiBrain.NoFogOfWar then
                return 0, false
            end
	
            if GetArmyUnitCostTotal(aiBrain.ArmyIndex) / GetArmyUnitCap(aiBrain.ArmyIndex) > .8 then
                return 10, true
            end
            
            if UnitsGreaterAtLocation( aiBrain, manager.LocationType, 0, RADAR ) then
                return 12, true
            end

            return (builder.OldPriority or builder.Priority), true
        end,
		
        BuilderType = { 'T1' },
		
        BuilderConditions = {
            { EBC, 'GreaterThanEconEfficiencyOverTime', { 1.01, 1.025 }},
        },
		
        BuilderData = {
            Construction = {
                NearBasePerimeterPoints = true,
                
				BaseTemplateFile = '/moho64ui/loud/ai/aibuilders/loud_expansion_base_templates.lua',
				BaseTemplate = 'ExpansionLayout_II',

				MaxThreat = 30,
                
                BuildStructures = { 'T1Radar' },
            }
        }
    },	

    LoudBuilder {BuilderName = 'Radar Engineer T2 - Expansion',
	
        PlatoonTemplate = 'EngineerBuilder',
		
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
		
        Priority = 760,

        PriorityFunction = function( builder, aiBrain, unit, manager )
        
            if aiBrain.NoFogOfWar then
                return 0, false
            end
	
            if GetArmyUnitCostTotal(aiBrain.ArmyIndex) / GetArmyUnitCap(aiBrain.ArmyIndex) > .8 then
                return 10, true
            end
            
            if UnitsGreaterAtLocation( aiBrain, manager.LocationType, 0, RADAR ) then
                return 12, true
            end

            return (builder.OldPriority or builder.Priority), true
        end,
		
        BuilderType = { 'T2','T3','SubCommander' },
		
        BuilderConditions = {
            { EBC, 'GreaterThanEconEfficiencyOverTime', { 1.01, 1.025 }},
        },
		
        BuilderData = {
            Construction = {
                NearBasePerimeterPoints = true,
                
				BaseTemplateFile = '/moho64ui/loud/ai/aibuilders/loud_expansion_base_templates.lua',
				BaseTemplate = 'ExpansionLayout_II',

				MaxThreat = 30,
                
                BuildStructures = { 'T2Radar' },
            }
        }
    },
}

LoudBuilderGroup {BuilderGroupName = 'Engineer Sonar Builders', BuildersType = 'EngineerBuilder',
	
    LoudBuilder {BuilderName = 'Sonar Engineer',
	
        PlatoonTemplate = 'EngineerBuilder',
		
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
		
        Priority = 750,

        PriorityFunction = function( builder, aiBrain, unit, manager )
        
            if aiBrain.NoFogOfWar then
                return 0, false
            end
	
            if GetArmyUnitCostTotal(aiBrain.ArmyIndex) / GetArmyUnitCap(aiBrain.ArmyIndex) > .8 then
                return 10, true
            end
            
            if UnitsGreaterAtLocation( aiBrain, manager.LocationType, 0, SONAR ) then
                return 12, true
            end

            return (builder.OldPriority or builder.Priority), true
        end,

        BuilderType = { 'T2' },
		
        BuilderConditions = {
            { EBC, 'GreaterThanEconEfficiencyOverTime', { 1.02, 1.04 }}, 
        },
		
        BuilderData = {
            Construction = {
                NearBasePerimeterPoints = true,
				
				BaseTemplateFile = '/moho64ui/loud/ai/aibuilders/loud_expansion_base_templates.lua',
				BaseTemplate = 'NavalExpansionBase',

                BuildStructures = { 'T2Sonar' },
            }
        }
    },
}

LoudBuilderGroup {BuilderGroupName = 'Engineer Optics Construction', BuildersType = 'EngineerBuilder',
    
    LoudBuilder {BuilderName = 'Optics Aeon',

        PlatoonTemplate = 'EngineerBuilder',

		FactionIndex = 2,

		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },

        Priority = 760,

        PriorityFunction = function( builder, aiBrain, unit, manager )
        
            if aiBrain.NoFogOfWar then
                return 0, false
            end
	
            if GetArmyUnitCostTotal(aiBrain.ArmyIndex) / GetArmyUnitCap(aiBrain.ArmyIndex) > .8 then
                return 10, true
            end
            
            if UnitsLessAtLocation( aiBrain, manager.LocationType, 2, T3ENERGY ) then
                return 11, true
            end
            
            if UnitsGreaterAtLocation( aiBrain, manager.LocationType, 1, OPTICS ) then
                return 12, true
            end

            return (builder.OldPriority or builder.Priority), true
        end,

        BuilderConditions = {
			{ LUTL, 'NoBaseAlert', { 'LocationType' }},
			{ LUTL, 'GreaterThanEnergyIncome', { 33600 }},

            { EBC, 'GreaterThanEconEfficiencyOverTime', { 1.01, 1.02 }},
        },
		
        BuilderType = { 'T3','SubCommander' },

        BuilderData = {
            Construction = {
                NearBasePerimeterPoints = true,

				BaseTemplateFile = '/moho64ui/loud/ai/aibuilders/loud_main_base_templates.lua',
				BaseTemplate = 'SupportLayout',

                BuildStructures = { 'T3Optics' },
            }
        }
    },	

    LoudBuilder {BuilderName = 'Optics Cybran',
    
        PlatoonTemplate = 'EngineerBuilder',
        
		FactionIndex = 3,
        
		PlatoonAddFunctions = { { LUTL, 'NameEngineerUnits'}, },
        
        Priority = 760,

        PriorityFunction = function( builder, aiBrain, unit, manager )
        
            if aiBrain.NoFogOfWar then
                return 0, false
            end
	
            if GetArmyUnitCostTotal(aiBrain.ArmyIndex) / GetArmyUnitCap(aiBrain.ArmyIndex) > .8 then
                return 10, true
            end
            
            if UnitsLessAtLocation( aiBrain, manager.LocationType, 2, T3ENERGY ) then
                return 11, true
            end
            
            if UnitsGreaterAtLocation( aiBrain, manager.LocationType, 0, OPTICS ) then
                return 12, true
            end

            return (builder.OldPriority or builder.Priority), true
        end,
        
        BuilderConditions = {
			{ LUTL, 'NoBaseAlert', { 'LocationType' }},
			{ LUTL, 'GreaterThanEnergyIncome', { 33600 }},

            { MIBC, 'BaseInPlayableArea', { 'LocationType' }},
			
            { EBC, 'GreaterThanEconEfficiencyOverTime', { 1.01, 1.025 }},
        },
		
        BuilderType = { 'T3','SubCommander' },

        BuilderData = {
            Construction = {
                NearBasePerimeterPoints = true,

				BaseTemplateFile = '/moho64ui/loud/ai/aibuilders/loud_main_base_templates.lua',
				BaseTemplate = 'SupportLayout',

                BuildStructures = { 'T3Optics' },
            }
        }
    },

}

