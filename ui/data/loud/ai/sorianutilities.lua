categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
-- LOUD AI for Reforged: the few helpers the LOUD AI calls that LOUD takes from a Sorian AI file. Written for this project
-- from how the AI calls them (name, arguments, what it does with the answer); nothing of the Sorian file is copied, and the
-- AI's taunt chat is left out (AISendChat does nothing). LOUD AI by Sprouto and the LOUD team; see CREDITS.

-- the AI's chat lines: left out
function AISendChat(channel, nickname, text, data) end

-- In this game's Lua type() answers 'cfunction' for a function made in C++, and the engine's own methods of a unit
-- (GetPosition, GetVelocity) are such functions. (Asked for 'function' alone, every unit passed for a position.)
local function IsFunction(f)
    local kind = type(f)
    return kind == 'function' or kind == 'cfunction'
end

local function PositionOf(thing)
    if not thing then return nil end
    if thing[1] then return thing end -- a position already (an engine vector raises when asked for any other key)
    if IsFunction(thing.GetPosition) then return thing:GetPosition() end
    return thing
end

-- How many units of `cat` of the given relation ('Enemy', 'Ally', 'Any') stand along the line from `start` to `finish`,
-- looking at every `step` along it with that radius. A unit counts once. (The AI asks it for anti-missile defences on a
-- missile's way.)
function NumberofUnitsBetweenPoints(aiBrain, start, finish, cat, step, alliance)
    if not start or not finish then return 0 end
    step = step or 90
    local dx, dz = finish[1] - start[1], finish[3] - start[3]
    local dist = math.sqrt(dx * dx + dz * dz)
    local n = math.max(1, math.ceil(dist / step))
    local seen, count = {}, 0
    for i = 0, n do
        local f = i / n
        local at = { start[1] + dx * f, start[2], start[3] + dz * f }
        for _, u in aiBrain:GetUnitsAroundPoint(cat, at, step, alliance or 'Enemy') do
            local id = u:GetEntityId()
            if not seen[id] and not u.Dead then
                seen[id] = true
                count = count + 1
            end
        end
    end
    return count
end

-- Where to aim at a moving target so that a shot of the given speed (units per tick) meets it: the target's position
-- moved along its velocity by the flight time. `launcher` is a unit or a position. For a unit the answer is a table of
-- its own: GetPosition gives the unit's one position table, which goes on following the unit.
local function LeadPoint(launcher, target, speed)
    local tpos = PositionOf(target)
    if not tpos then return nil end
    if tpos == target then return tpos end -- a position was given: nothing to lead
    if not IsFunction(target.GetVelocity) or target.Dead then return { tpos[1], tpos[2], tpos[3] } end
    local lpos = PositionOf(launcher) or tpos
    local vx, vy, vz = target:GetVelocity()
    if not vx then return { tpos[1], tpos[2], tpos[3] } end
    speed = speed or 3
    local dx, dz = tpos[1] - lpos[1], tpos[3] - lpos[3]
    local ticks = math.sqrt(dx * dx + dz * dz) / speed
    if ticks > 600 then ticks = 600 end
    return { tpos[1] + vx * ticks, tpos[2], tpos[3] + vz * ticks }
end

-- The tactical missile launchers' thread (TMLThread in aibehaviors.lua) asks this one and gives the answer to
-- IssueTactical, which takes a unit as well as a point. For a unit the answer has always been the unit itself (the
-- tests here asked type() for 'function' alone), so the launcher is ordered onto the unit. Kept so: a lead point needs
-- each tactical missile's own speed, and it would change every game with this AI from the first such shot. Not measured.
function LeadTarget(launcher, target, speed)
    return target or nil
end

-- The strategic missile launchers' thread (NukeAI in aibehaviors.lua) reads the answer as a point ([1] and [3]) and
-- orders the launch onto it: where a missile of 4 units a tick (the 40 a second that thread reckons its flight time
-- with) meets the target; for a building that is the building's own place.
function UnitLeadTarget(launcher, target)
    return LeadPoint(launcher, target, 4)
end

-- A shield of ours near the base `location` (a base name of the brain, or a position) that is down on health, from
-- the categories given: the unit to guard, or false.
function FindDamagedShield(aiBrain, location, cat)
    local pos = location
    if type(location) == 'string' then
        local base = aiBrain.BuilderManagers and aiBrain.BuilderManagers[location]
        pos = base and base.Position
    end
    if not pos then return false end
    if type(cat) == 'string' then cat = ParseEntityCategory(cat) end
    local best, bestFrac = false, 0.8
    for _, u in aiBrain:GetUnitsAroundPoint(cat or categories.SHIELD, pos, 70, 'Ally') do
        if not u.Dead and u:GetAIBrain() == aiBrain and u.MyShield and u:ShieldIsOn() then
            local max = u.MyShield:GetMaxHealth()
            if max and max > 0 then
                local frac = u.MyShield:GetHealth() / max
                if frac < bestFrac then best, bestFrac = u, frac end
            end
        end
    end
    return best
end

-- Among the enemy units near the platoon, in the order of the category list `atkPri`, the one least defended (its
-- surroundings hold the fewest defensive structures); the first category with any candidate decides. Returns a unit or false.
function AIFindUndefendedBrainTargetInRangeSorian(aiBrain, platoon, squad, maxRange, atkPri)
    local pos = platoon:GetPlatoonPosition()
    if not pos then return false end
    local enemies = aiBrain:GetUnitsAroundPoint(categories.ALLUNITS - categories.WALL, pos, maxRange or 50, 'Enemy')
    if not enemies[1] then return false end
    local defence = categories.STRUCTURE * categories.DEFENSE
    for _, name in atkPri or {} do
        local cat = name
        if type(cat) == 'string' then cat = ParseEntityCategory(cat) end
        local best, bestCount, bestDist = false, 1000000, 0
        for _, u in enemies do
            if not u.Dead and EntityCategoryContains(cat, u) then
                local up = u:GetPosition()
                local guards = table.getn(aiBrain:GetUnitsAroundPoint(defence, up, 40, 'Enemy'))
                local d = VDist2Sq(pos[1], pos[3], up[1], up[3])
                if guards < bestCount or (guards == bestCount and d < bestDist) then
                    best, bestCount, bestDist = u, guards, d
                end
            end
        end
        if best then return best end
    end
    return false
end
