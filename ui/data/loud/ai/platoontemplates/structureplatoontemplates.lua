categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
-- The structure platoons of the LOUD AI (our own file for the LOUD AI folder, 2026). Structures upgrade themselves
-- now, so these three only group certain structures to give them a behaviour of their own.

-- one platoon template with a single group: name, the AI plan it runs, the units of the group, how many (least, most),
-- and the squad kind and formation
local function Single(name, plan, units, least, most, squad, formation)
    LoudPlatoonTemplate {
        Name = name,
        Plan = plan,
        GlobalSquads = { { units, least, most, squad, formation } },
    }
end

local fixed = categories.STRUCTURE

Single('StrategicArtilleryStructure', 'ArtilleryAI',
    categories.ARTILLERY * fixed - categories.TACTICAL - categories.TECH2 - categories.TECH1, 1, 1, 'artillery', 'None')

Single('T3Nuke', 'NukeAIHub',
    categories.NUKE * fixed * (categories.TECH3 + categories.EXPERIMENTAL), 1, 6, 'attack', 'none')

Single('T4SatelliteExperimental', 'AirForceAILOUD',
    categories.SATELLITE, 1, 1, 'attack', 'none')
