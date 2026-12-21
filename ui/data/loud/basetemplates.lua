-- The skirmish AI's base layouts: for each faction two lists of structure kinds, each with the grid of places they may
-- be built on, nearest the base's centre first (columns, then rows). Written for the LOUD AI folder (our own file): the
-- places are made by loops, the kinds are plain lists of the game's structure category names.
-- (The LOUD AI's table has the same shape as the game's own /lua/basetemplates.lua: BaseTemplates[faction][list] =
-- { kinds, place, place, ... }, a place being { x, y, 0 } relative to the base.)

local kindsA = (
    "MassStorage EnergyStorage T3Storage T1MassCreation T1Radar T2Radar T3Radar T1Resource T2Resource " ..
    "T3Resource T1EnergyProduction T2EnergyProduction T1HydroCarbon T2RadarJammer T3ShieldDefense " ..
    "T3StrategicMissile T2AirStagingPlatform T3AirStagingPlatform Wall T2Wall T1AADefense T1GroundDefense " ..
    "T1NavalDefense T2NavalDefense T3NavalDefense T1Sonar T2Sonar T3Sonar T3Optics  "
)
local kindsB = (
    "T2StrategicMissile T2ShieldDefense T3StrategicMissileDefense T2Artillery T2AADefense T2GroundDefense " ..
    "T3GroundDefense T3AADefense T2MissileDefense T1LandFactory T2LandFactory T3LandFactory T3QuantumGate " ..
    "T1AirFactory T2AirFactory T3AirFactory T1SeaFactory T2SeaFactory T3SeaFactory T2EngineerSupport " ..
    "T3EngineerSupport T3EnergyProduction T3Artillery T4Artillery T3RapidArtillery T3MassCreation " ..
    "T4SatelliteExperimental T4LandExperimental1 T4LandExperimental2 T4LandExperimental3 " ..
    "T4LandExperimental4 T4AirExperimental1 T4AirExperimental2 T4AirExperimental3 T4SeaExperimental1 " ..
    "T4SeaExperimental2 T4EconExperimental  "
)

local function Words(text)
    local list = {}
    for w in string.gfind(text, "%S+") do table.insert(list, w) end
    return list
end

-- a list: the kinds, then the places of a grid (x from xlo to xhi, y from ylo to yhi, both in steps of 2)
local function Layout(kinds, xlo, xhi, ylo, yhi)
    local entry = { Words(kinds) }
    for x = xlo, xhi, 2 do
        for y = ylo, yhi, 2 do
            table.insert(entry, { x, y, 0 })
        end
    end
    return entry
end

-- one faction's pair of lists (made again for each faction, so that no two factions share a table)
local function Faction()
    return {
        Layout(kindsA, -10, 10, -11, 11),
        Layout(kindsB, -11, 11, -10, 10),
    }
end

BaseTemplates = { Faction(), Faction(), Faction(), Faction() }
