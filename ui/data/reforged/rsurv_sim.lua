-- Reforged Survival, the simulation's half (ours, 2026-12-20; builder rsurv1, stage 1: the dome). The interface's half is
-- /moho64ui/reforged/rsurv.lua. Reforged games only, and only while the lobby's option ReforgedRSurvival is 'on' (the hooks that
-- call this file are in data/fixes-stock/reforged-hook/rsurv and are never read in a Vanilla game).
--
-- Stage 1 holds the dome and what it does to the world:
--   * the dome is a circle (x, z, radius) round the player's start; while it is UP
--       - the area is in sight (a vision entity of the dome's radius), whatever stands in it;
--       - a shield-like bubble (the game's own shield mesh, scaled up) is drawn over it and a glowing ring lies on the ground at its
--         edge (the interface draws the ring: rsurv.lua -> console remaster_dome);
--       - orders to a place outside are cut to its edge or refused (the engine: SetDomeLimit, sim/commands.cpp);
--       - a unit that is outside anyway (an aircraft's run, a push) is set back inside (Guard);
--     while it is DOWN none of that holds, but the vision circle stays (the player's area is never dark).
--   * Close(): every unit of the players that is outside the dome is destroyed.
--   * radar, sonar and omni are switched off on every unit (the hook rsurv/lua/sim/Unit.lua).
-- Determinism: only the simulation's own state, ticks and arithmetic. Nothing here reads a clock or a random number.

local Entity = import('/lua/sim/Entity.lua').Entity

-- The meshes of the game's own shields (loaded from the player's install at run time); the bubble's look by faction of the player.
ShieldMeshes = {
    '/effects/entities/Shield01/Shield01_mesh',          -- UEF
    '/effects/entities/AeonShield01/AeonShield01_mesh',  -- Aeon
    '/effects/entities/CybranShield01/CybranShield01_mesh', -- Cybran
    '/effects/entities/SeraphimShield01/SeraphimShield01_mesh', -- Seraphim
}

Tuning = {
    GuardTicks = 10,   -- how often units found outside are set back (while the dome is up)
    Inset = 1.0,       -- a unit set back stands this far inside the edge
    Slack = 1.5,       -- a unit is "outside" this far beyond the edge (a unit's own size and the formation's)
    EquatorMargin = 1.5, -- the equator stands this far above the highest ground in the circle
    LightOutside = 0.55, -- the light kept by ground seen outside the dome (the interface passes it to the renderer)
}

-- the dome's state; the interface hears of it through Sync.ReforgedRS.dome
Dome = {
    x = 0, z = 0, radius = 0,
    up = false,         -- the dome is up: nothing out of it, nothing in it
    closing = false,    -- the countdown to its closing runs (the ring pulses red)
    nextRadius = 0,     -- during a wave: the radius of the next dome (a dashed outline), 0 none
    vision = nil,       -- the vision entity (always, up or down)
    bubble = nil,       -- the shield-like mesh entity (only while up)
    armies = {},        -- the players' army numbers
    faction = 1,
    ticks = 0,
    height = 0,         -- the bubble's equator: above the highest ground inside the circle (the ring keeps its shape on hills)
}

-- what the last Close destroyed (for the tests)
LastClose = { killed = 0, kept = 0 }

local function Publish()
    local d = Dome
    Sync.ReforgedRS = Sync.ReforgedRS or {}
    Sync.ReforgedRS.dome = { x = d.x, z = d.z, r = d.radius, up = d.up, closing = d.closing, nxt = d.nextRadius, light = Tuning.LightOutside, h = d.height }
end

local function GroundY(x, z)
    return GetTerrainHeight(x, z)
end

-- The equator's height: the highest ground in the circle (72 directions, 8 rings, the centre) plus a margin.
local function EquatorHeight(x, z, radius)
    local top = GetTerrainHeight(x, z)
    for i = 0, 71 do
        local a = i * 0.0872665
        local c, s = math.cos(a), math.sin(a)
        for k = 1, 8 do
            local r = radius * k / 8
            local h = GetTerrainHeight(x + c * r, z + s * r)
            if h > top then top = h end
        end
    end
    return top + Tuning.EquatorMargin
end

local function MakeBubble()
    local d = Dome
    if d.bubble and not d.bubble:BeenDestroyed() then d.bubble:Destroy() end
    local e = Entity({ Owner = nil })
    e:SetPosition(Vector(d.x, d.height, d.z), true)
    e:SetMesh(ShieldMeshes[d.faction] or ShieldMeshes[1], false)
    e:SetDrawScale(d.radius * 2)
    e:SetVizToAllies('Intel')
    e:SetVizToEnemies('Intel')
    e:SetVizToNeutrals('Intel')
    d.bubble = e
end

local function UnmakeBubble()
    local d = Dome
    if d.bubble and not d.bubble:BeenDestroyed() then d.bubble:Destroy() end
    d.bubble = nil
end

-- The units of the players (every army in Dome.armies), alive.
local function PlayerUnits()
    local out = {}
    for _, army in Dome.armies do
        local brain = ArmyBrains[army]
        if brain then
            for _, u in brain:GetListOfUnits(categories.ALLUNITS, false) do
                if u and not u:BeenDestroyed() and not u.Dead then table.insert(out, u) end
            end
        end
    end
    return out
end

local function DistanceFromCentre(pos)
    local dx, dz = pos[1] - Dome.x, pos[3] - Dome.z
    return math.sqrt(dx * dx + dz * dz)
end

-- Is the unit outside the dome (carried units count by their carrier: they have no place of their own).
function IsOutside(unit, slack)
    if unit:IsUnitState('Attached') then return false end
    return DistanceFromCentre(unit:GetPosition()) > Dome.radius + (slack or 0)
end

-- ---- the dome -------------------------------------------------------------------------------------------------------------

-- Makes the dome: its centre, radius and the players' armies. It starts DOWN (call Up). The vision entity is made here and stays.
function Create(x, z, radius, armies, faction)
    local d = Dome
    d.x, d.z, d.radius = x, z, radius
    d.armies = armies
    d.height = EquatorHeight(x, z, radius)
    d.faction = faction or 1
    d.up = false
    d.closing = false
    d.nextRadius = 0
    if d.vision and not d.vision:BeenDestroyed() then d.vision:Destroy() end
    local v = Entity({ Owner = nil })
    v:SetPosition(Vector(x, GroundY(x, z), z), true)
    for _, army in armies do
        v:InitIntel(army, 'Vision', radius)
        v:EnableIntel('Vision')
    end
    d.vision = v
    d.ticks = 0
    Publish()
end

-- The dome's radius changes (it grows after a won wave): the sight and the bubble follow, the limit too while it is up.
function SetRadius(radius)
    local d = Dome
    d.radius = radius
    d.height = EquatorHeight(d.x, d.z, radius)
    if d.vision and not d.vision:BeenDestroyed() then
        d.vision:SetIntelRadius('Vision', radius)
    end
    if d.up then
        MakeBubble()
        SetDomeLimit(d.x, d.z, d.radius)
    end
    Publish()
end

-- The next dome's radius (shown as a dashed outline while the dome is down); 0 hides it.
function SetNext(radius)
    Dome.nextRadius = radius or 0
    Publish()
end

-- The dome comes up: the bubble, the limit on orders, the guard against strays.
function Up()
    local d = Dome
    d.up = true
    d.closing = false
    d.nextRadius = 0
    MakeBubble()
    SetDomeLimit(d.x, d.z, d.radius)
    Guard()   -- (anything outside is set back at once)
    Publish()
end

-- The dome goes down (a wave starts): no bubble, no limit. The sight stays.
function Down()
    local d = Dome
    d.up = false
    d.closing = false
    UnmakeBubble()
    SetDomeLimit(0, 0, 0)
    Publish()
end

-- The closing countdown has begun (or ended without a closing): the ring pulses red.
function SetClosing(on)
    Dome.closing = on and true or false
    Publish()
end

-- The dome closes: everything of the players outside it is destroyed (buildings and the commander too). Returns how many.
-- (Call Up after: it makes the bubble. The units outside are destroyed first so that nothing is set back by the guard.)
function Close()
    local killed, kept = 0, 0
    local doomed = {}
    for _, u in PlayerUnits() do
        if IsOutside(u, 0) then table.insert(doomed, u) else kept = kept + 1 end
    end
    for _, u in doomed do
        if not u:BeenDestroyed() then
            u:Kill()
            killed = killed + 1
        end
    end
    LastClose = { killed = killed, kept = kept }
    return killed, kept
end

-- (wave table 2, rsurv_waves.lua: a wave comes while enemies live) No dome, but its edge has moved: the players' buildings outside it are destroyed,
-- the units are not. Returns how many.
function CloseBuildings()
    local n = 0
    for _, u in PlayerUnits() do
        if EntityCategoryContains(categories.STRUCTURE, u) and IsOutside(u, 0) then u:Kill(); n = n + 1 end
    end
    return n
end

-- The strays: a unit outside the dome (past the slack) while it is up is set back to just inside the edge. (Aircraft that overshoot
-- a target, a unit pushed by another, a transport's drop: the engine cuts orders to the edge, this catches the rest.)
-- Returns how many were set back.
function Guard()
    local d = Dome
    if not d.up then return 0 end
    local n = 0
    for _, u in PlayerUnits() do
        if IsOutside(u, Tuning.Slack) then
            local p = u:GetPosition()
            local dx, dz = p[1] - d.x, p[3] - d.z
            local len = math.sqrt(dx * dx + dz * dz)
            local to = (d.radius - Tuning.Inset) / len
            local nx, nz = d.x + dx * to, d.z + dz * to
            Warp(u, Vector(nx, p[2] > GroundY(nx, nz) + 1 and p[2] or GroundY(nx, nz), nz))
            n = n + 1
        end
    end
    return n
end

-- Run every tick of the game by the mode's thread; does the guard every GuardTicks.
function Tick()
    local d = Dome
    d.ticks = d.ticks + 1
    if d.up and math.mod(d.ticks, Tuning.GuardTicks) == 0 then Guard() end
    if math.mod(d.ticks, 100) == 1 then Publish() end   -- (a client that joins late or a replay's start hears it too)
end
