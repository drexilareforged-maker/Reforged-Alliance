-- LOUD AI for Reforged: what LOUD's game tells its AIs from its ordinary scripts (start of the game, killed units, teleports,
-- landing planes). /moho64ui/loud/signals.lua. Adapted from LOUD's scenarioutilities.lua, defaultunits.lua and unit.lua (LOUD
-- AI by Sprouto and the LOUD team; see CREDITS). Only the armies of LOUD's AI are told; every other AI's map stays as it is.
-- The AI's threat maps hold what is seen of the enemies and what scripts put there ("assigned"); assigned numbers above zero
-- shrink by their share of the first amount at every turn of the map, numbers below zero stay.

local Assign = moho.aibrain_methods.AssignThreatAtPosition
local AIRUNITS = categories.AIR * categories.MOBILE - categories.POD

-- The start: every AI knows where the enemies' commanders stand. Without it the AI sees an empty map in its first seconds,
-- picks no enemy and has no plan of attack until it looks again eight minutes later. (setup.lua, before the AIs' systems)
function Commanders(brain)
    for _, other in ArmyBrains do
        if not ArmyIsCivilian(other:GetArmyIndex()) and IsEnemy(other:GetArmyIndex(), brain.ArmyIndex) then
            for _, unit in other:GetListOfUnits(categories.COMMAND, false) or {} do
                Assign(brain, unit:GetPosition(), 5000, 0.03, 'Economy')
            end
        end
    end
    -- (and its own, as its commander arrives)
    if ScenarioInfo.Options['PrebuiltUnits'] == 'Off' then
        ForkThread(function()
            WaitSeconds(3)
            for _, unit in brain:GetListOfUnits(categories.COMMAND, false) or {} do
                Assign(brain, unit:GetPosition(), 5000, 0.03, 'Economy')
            end
        end)
    end
end

-- A mobile unit is killed: its enemies among LOUD's AIs take its threat off the place at once, and put it back bit by bit
-- while the map forgets the unit itself. The fifty steps do not add up to the whole exactly: a crumb such as -0.0000009 stayed, and as
-- numbers below zero never fade, the place was lost for good (the job "Land Expansion Base" takes it, its engineer refuses it: 1105
-- times in one battle; LOUD's own game has it too). The last step gives a thousandth more, which the map's next turn clears.
local function Fade(brain, position, amounts)
    for kind, amount in amounts do Assign(brain, position, -amount, 0.05, kind) end
    WaitTicks(291)
    for i = 1, 50 do
        for kind, amount in amounts do Assign(brain, position, amount * 0.02 + (i == 50 and 0.001 or 0), 1, kind) end
        WaitTicks(31)
    end
end

function OnKilled(unit)
    if not EntityCategoryContains(categories.MOBILE, unit) then return end
    local bp = unit:GetBlueprint().Defense
    if not bp then return end
    local amounts
    for kind, name in { AntiAir = 'AirThreatLevel', AntiSub = 'SubThreatLevel', AntiSurface = 'SurfaceThreatLevel' } do
        local amount = bp['Loud' .. name] or bp[name] or 0
        if amount > 0 then
            if not amounts then amounts = {} end
            amounts[kind] = amount
        end
    end
    if not amounts then return end
    local army, position = unit:GetArmy(), unit:GetPosition()
    for _, brain in ScenarioInfo.LoudBrains do
        if IsEnemy(army, brain.ArmyIndex) then
            ForkThread(Fade, brain, { position[1], position[2], position[3] }, amounts)
        end
    end
end

-- A unit of an AI has teleported: its own army marks the place.
function OnTeleported(unit, location)
    Assign(unit:GetAIBrain(), location, 1000, 0.05, 'Economy')
end

-- A plane of an AI comes down: outside every base of its army it is sent home (planes that wander off would stand there).
function OnLanded(unit)
    if not EntityCategoryContains(AIRUNITS, unit) or EntityCategoryContains(categories.TRANSPORTFOCUS, unit) then return end
    local brain = unit:GetAIBrain()
    if brain.BrainType ~= 'AI' or not brain.BuilderManagers or not brain.ArmyPool then return end -- (no pool: the army is defeated)
    local at = unit:GetPosition()
    for _, base in brain.BuilderManagers do
        if base.Position and base.Radius and VDist2Sq(base.Position[1], base.Position[3], at[1], at[3]) < base.Radius * base.Radius then return end
    end
    ForkThread(import('/moho64ui/loud/ai/transportutilities.lua').ReturnTransportsToPool, brain, { unit }, true)
end
