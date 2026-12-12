-- [ui3] The nuke marker (ours, 2026-12-11; Q3-ui3, ui.md F-ui-090). When you or an ally launch a nuke, a red marker for 10
-- seconds at its target: the game's own ping display (rings spreading from the spot, a red arrow on the edge of the
-- screen when it is off it, a sound) and a ring on the ground the size of the blast's outer radius. What the simulation
-- tells each game (Sync.ReforgedNuke: our fixes' hook of /lua/sim/Unit.lua) is only the player's own and allied launches
-- (a watcher's game and a game that is over are told every army's); a replay shows none, nor does a cut-scene (the
-- campaign's NIS mode: the interface is hidden and the launch is part of the scene). A second marker of the same
-- army is made only if it is more than 10 map units from that army's last one or more than 8 seconds after it. Reforged
-- games only (a Vanilla game is told nothing).
-- Called from our hook of /lua/UserSync.lua with each beat's list.
local Lifetime = 10          -- seconds a marker stays
local PingRounds = 8         -- the game's ping display does a round in 1.2 seconds: about 10 seconds
local SameSpot = 10          -- map units
local SameTime = 8           -- seconds
local Ring = '/game/marker/ring_red02-blur.dds'
local Texture = '/textures/ui/common/game/AreaTargetDecal/nuke_icon_small.dds'

-- for the tests: the last of each army ({ x, z, time }), the markers made (a list of { army, x, z, size }), the ones alive
State = { last = {}, made = {}, alive = 0 }

local function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

local function OuterRadius(unit)
    local bp = __blueprints and unit and (__blueprints[unit] or __blueprints[string.lower(unit)])
    local radius = 0
    for _, w in (bp and bp.Weapon or {}) do
        radius = math.max(radius, tonumber(w.NukeOuterRingRadius) or 0)
    end
    return radius
end

local function Make(note)
    local size = OuterRadius(note.unit) * 2
    table.insert(State.made, { army = note.army, x = note.x, z = note.z, size = size })
    State.alive = State.alive + 1
    pcall(function()
        import('/lua/ui/game/ping.lua').DisplayPing({ {
            Owner = note.army - 1, Location = { note.x, note.y, note.z }, Lifetime = PingRounds, Type = 'attack',
            Ring = Ring, ArrowColor = 'red', Sound = 'Aeon_Select_Radar',
        } })
    end)
    ForkThread(function()
        local decal = nil
        if size > 0 then
            local ok, made = pcall(function() return import('/lua/user/UserDecal.lua').UserDecal {} end)
            if ok and made then
                decal = made
                decal:SetTexture(Texture)
                decal:SetScale(Vector(size, 1, size))
                decal:SetPosition(Vector(note.x, note.y, note.z))
            end
        end
        WaitSeconds(Lifetime)
        if decal then decal:Destroy() end
        State.alive = State.alive - 1
    end)
end

-- is a cut-scene on (the game's NIS mode)?
local function CutScene()
    local ok, on = pcall(function() return import('/lua/ui/game/gamemain.lua').IsNISMode() end)
    return ok and on and true or false
end

-- the list of one beat's launches
function Launched(list)
    if type(list) ~= 'table' or not Reforged() or SessionIsReplay() or CutScene() then return end
    for _, note in list do
        if type(note) == 'table' and note.army and note.x and note.z then
            local now = GetGameTimeSeconds()
            local last = State.last[note.army]
            local near = last and (note.x - last.x) * (note.x - last.x) + (note.z - last.z) * (note.z - last.z) <= SameSpot * SameSpot
            if not (last and near and now - last.time <= SameTime) then
                State.last[note.army] = { x = note.x, z = note.z, time = now }
                Make(note)
            end
        end
    end
end
