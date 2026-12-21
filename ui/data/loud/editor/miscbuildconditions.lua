-- Build conditions that are about the game, the map or the army's faction rather than its units (our own file for the
-- LOUD AI folder, 2026; written from what LOUD's version does).

local Util = import('/moho64ui/loud/ai/aiutilities.lua')
local AIGetClosestMarkerLocation = Util.AIGetClosestMarkerLocation
local AIGetReclaimablesAroundLocation = Util.AIGetReclaimablesAroundLocation

-- true when a random whole number from minNumber to maxNumber lies strictly between the two limits
function RandomNumber(aiBrain, higherThan, lowerThan, minNumber, maxNumber)
    local roll = Random(minNumber, maxNumber)
    return roll > higherThan and roll < lowerThan
end

-- true when the army's faction is one of up to three given
function FactionIndex(aiBrain, factionNum, otherFactionNum, thirdFacNum)
    local mine = aiBrain.FactionIndex
    return mine == factionNum or (otherFactionNum and mine == otherFactionNum) or (thirdFacNum and mine == thirdFacNum) or false
end

-- is there something worth reclaiming near the location that no engineer has failed on or is already taking?
local function WorthReclaiming(aiBrain, locType, range, worth)
    local found = AIGetReclaimablesAroundLocation(aiBrain, locType, range)
    if not found[1] then return false end
    aiBrain.BadReclaimables = aiBrain.BadReclaimables or {}
    for _, prop in found do
        if worth(prop) and not aiBrain.BadReclaimables[prop] and not prop.BeingReclaimed then
            return true
        end
    end
    return false
end

function ReclaimablesInArea(aiBrain, locType, range)
    return WorthReclaiming(aiBrain, locType, range, function(p)
        return (p.MassReclaim and p.MassReclaim > 1) or (p.EnergyReclaim and p.EnergyReclaim > 0)
    end)
end

function ReclaimablesInAreaEnergy(aiBrain, locType, range)
    return WorthReclaiming(aiBrain, locType, range, function(p)
        return p.EnergyReclaim and p.EnergyReclaim > 1
    end)
end

-- the army's own clock (seconds since its no-rush time ended), kept by the conditions monitor
function GreaterThanGameTime(aiBrain, num)
    return aiBrain.CycleTime > num
end

-- an island start is one with an 'Island' marker on the map; looked at once, then remembered
function IsIsland(aiBrain, check)
    if not aiBrain.islandCheck then
        local x, z = aiBrain:GetArmyStartPos()
        aiBrain.islandMarker = AIGetClosestMarkerLocation(aiBrain, 'Island', x, z)
        aiBrain.isIsland = aiBrain.islandMarker and true or false
        aiBrain.islandCheck = true
    end
    return check == aiBrain.isIsland
end

-- aiBrain.IsWaterMap is set when the builder tables are loaded (ai/aiaddbuildertable.lua)
function IsWaterMap(aiBrain, bool)
    return bool == aiBrain.IsWaterMap
end

function MapGreaterThan(aiBrain, size)
    local map = ScenarioInfo.size
    return map[1] > size or map[2] > size
end

function MapLessThan(aiBrain, size)
    local map = ScenarioInfo.size
    return map[1] <= size and map[2] <= size
end

-- false when the base's position lies outside the map's playable area
function BaseInPlayableArea(aiBrain, locationType)
    local area = ScenarioInfo.Playablearea
    if not area then return true end
    local at = aiBrain.BuilderManagers[locationType].Position
    if at[1] < area[1] or at[1] > area[3] then return false end
    if at[3] < area[2] or at[3] > area[4] then return false end
    return true
end
