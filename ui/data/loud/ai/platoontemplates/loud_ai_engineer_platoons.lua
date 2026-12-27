categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
--   /lua/ai/platoontemplates/Loud_AI_Engineer_Platoons.lua

--  Global engineer platoon templates
--  used when forming engineer tasks

-- COMMANDER
LoudPlatoonTemplate {Name = 'CommanderBuilder',
    GlobalSquads = {
        { categories.COMMAND, 1, 1, 'Support', 'none' },
    },        
}

LoudPlatoonTemplate {Name = 'CommanderEnhance',
    GlobalSquads = {
        { categories.COMMAND, 1, 1, 'Support', 'none' },
    },
}


-- GENERAL ENGINEER 
LoudPlatoonTemplate {Name = 'EngineerBuilder',
    Plan = 'EngineerBuildAI',
    GlobalSquads = {
        { categories.MOBILE * categories.ENGINEER, 1, 1, 'Support', 'none' },
    },        
}

LoudPlatoonTemplate {Name = 'EngineerGeneral',
	GlobalSquads = {
		{ categories.MOBILE * categories.ENGINEER, 1, 1, 'Support', 'none' },
	},
}


-- Engineer Transfers -- they all run DummyAI since a behavior will do whats needed here

LoudPlatoonTemplate {Name = 'T2EngineerTransfer',
    GlobalSquads = {
        { (categories.MOBILE * categories.ENGINEER * categories.TECH2), 1, 1, 'Support', 'none' },
    },
}

LoudPlatoonTemplate {Name = 'T3EngineerTransfer',
    GlobalSquads = {
        { (categories.MOBILE * categories.ENGINEER * categories.TECH3) - categories.SUBCOMMANDER, 1, 1, 'Support', 'none' },
    },
}

LoudPlatoonTemplate {Name = 'SubCommanderTransfer',
    GlobalSquads = {
        { categories.SUBCOMMANDER, 1, 1, 'Support', 'none' },
    },
}


