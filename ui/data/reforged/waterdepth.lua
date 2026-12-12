-- [wireup] Water depth under the cursor (ours, 2026-12-12; ui.md F-ui-085). With the Options' "Water Depth Indication" on, a mark
-- on the sea floor under the mouse and a short chain of small spheres between the floor and the surface show how deep the
-- water is. The floor mark turns red when the water is too shallow for ships (under 1.5). While a building is being placed
-- the mark snaps to the site the cursor's own placement test names. They are pictures only (world meshes); nothing about any
-- order changes. The heights come from the interface's own copy of the map (moho64ui_TerrainHeightAt, engine 2026-12-12).
-- Called from our hook of /lua/ui/controls/worldview.lua (OnUpdateCursor, every frame). Reforged games only. Far from the
-- ground (the camera's zoom past 300) the marks are gone. The option: 0 off, 1 only while a building is placed, 2 while any
-- command is being given, 3 always.
local Prefs = import('/lua/user/prefs.lua')

local Mesh = '/effects/Entities/Sphere01/Sphere01_lod0.scm'
local MeshTexture = '/effects/Entities/Sphere01/Sphere01_Albedo.dds'
local FarAway = 300
local Shallow = 1.5        -- under this the floor mark is red
local Spacing = 1.5        -- between the small spheres, in map units
local MostDots = 14
local Red, Plain = 'ffff3030', 'ff4fb4ff'

-- for the tests: what is drawn now { active, x, z, floor, surface, depth, shallow, dots, snapped }
State = { active = false, dots = 0 }

local floor = false        -- the mark on the sea floor
local dots = {}            -- the small spheres
local owner = false        -- the world view they are drawn for

local function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

function Mode()
    if not Reforged() then return 0 end
    local v = tonumber(Prefs.GetOption('reforged_water_depth')) or 0
    if v < 0 or v > 3 then return 0 end
    return v
end

-- the command mode now: nil when none, 'build' with the blueprint id while a building is placed
function Command()
    local ok, mode = pcall(function() return import('/lua/ui/game/commandmode.lua').GetCommandMode() end)
    if not ok or type(mode) ~= 'table' or not mode[1] then return nil end
    local data = mode[2]
    return mode[1], type(data) == 'table' and data.name or nil
end

local function MakeMesh(scale, color)
    local mesh = import('/lua/ui/controls/worldmesh.lua').WorldMesh()
    mesh:SetMesh({ MeshName = Mesh, TextureName = MeshTexture, ShaderName = 'Unit', UniformScale = scale, LODCutoff = 1000 })
    mesh:SetColor(color or Plain)
    mesh:SetHidden(true)
    return mesh
end

function Hide()
    owner = false
    if floor then floor:Destroy() floor = false end
    for _, d in dots do d:Destroy() end
    dots = {}
    State = { active = false, dots = 0 }
end

-- The spot to look at for a mouse position: the site of the building being placed (the cursor's placement test), else the
-- position itself. Returns x, z and whether it was snapped.
function Spot(at, command, name)
    if command == 'build' and name and moho64ui_BuildSiteAt then
        local ok, x, y, z = pcall(moho64ui_BuildSiteAt, name, { at[1], at[2], at[3] })
        if ok and x then return x, z, true end
    end
    return at[1], at[3], false
end

-- after the view's own OnUpdateCursor
Calls = 0   -- (for the tests: how often the view's update asked)
Why = ''    -- (for the tests: why the last update drew nothing)
function Update(view)
    Calls = Calls + 1
    -- (every world view asks: the one the mouse is over draws; another one only clears what it drew)
    if not view or not view.bMouseIn then
        if view and view == owner then Why = 'mouse left' owner = false return Hide() end
        return
    end
    local mode = Mode()
    if mode == 0 then Why = 'option off' return Hide() end
    owner = view
    local command, name = Command()
    if (mode == 1 and command ~= 'build') or (mode == 2 and not command) then Why = 'no command' return Hide() end
    if not moho64ui_TerrainHeightAt then Why = 'no height call' return Hide() end
    local at = GetMouseWorldPos()
    local zoom = GetCamera(view._cameraName or 'WorldCamera'):GetZoom()
    if not at or (zoom and zoom > FarAway) then Why = 'no ground or far: ' .. tostring(zoom) return Hide() end
    local x, z, snapped = Spot(at, command, name)
    local ground, surface = moho64ui_TerrainHeightAt(x, z)
    if not ground or not surface or surface - ground < 0.05 then Why = 'not over water' return Hide() end
    Why = 'drawn'
    local depth = surface - ground
    local shallow = depth < Shallow
    if not floor then floor = MakeMesh(0.5) end
    floor:SetColor(shallow and Red or Plain)
    floor:SetStance({ x, ground, z })
    floor:SetHidden(false)
    local n = math.min(MostDots, math.max(0, math.floor(depth / Spacing) - 1))
    for i = table.getn(dots) + 1, n do dots[i] = MakeMesh(0.12) end
    for i = n + 1, table.getn(dots) do
        dots[i]:Destroy()
        dots[i] = nil
    end
    for i = 1, n do
        dots[i]:SetStance({ x, ground + depth * i / (n + 1), z })
        dots[i]:SetHidden(false)
    end
    State = { active = true, x = x, z = z, floor = ground, surface = surface, depth = depth, shallow = shallow, dots = n, snapped = snapped }
end
