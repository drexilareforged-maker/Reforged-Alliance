-- [ui3] Bomber height under the cursor (ours, 2026-12-12; Q3-ui3, ui.md F-ui-086). With the Options' "Plane Height Indication" on and exactly
-- one bomber selected, three marks show where it would fly over the ground under the mouse: a ring on the ground (as wide as
-- the biggest splash of its weapons), a sphere at the height it flies at (its blueprint's Physics.Elevation) above that
-- point, and a column of small spheres between them. They are pictures only (a decal and world meshes); nothing about
-- any order changes. Far from the ground (the camera's zoom past 450) they are gone. Called from our hook of
-- /lua/ui/controls/worldview.lua (OnUpdateCursor, every frame). Reforged games only. The cursor's ground is the map's
-- surface (a hidden enemy unit is never looked at: only the selected bomber's own blueprint is read).
local Prefs = import('/lua/user/prefs.lua')

local RingTexture = '/textures/ui/common/game/AreaTargetDecal/weapon_icon_small.dds'
local Mesh = '/effects/Entities/Sphere01/Sphere01_lod0.scm'
local MeshTexture = '/effects/Entities/Sphere01/Sphere01_Albedo.dds'
local FarAway = 450
local Spacing = 4          -- between the small spheres, in map units
local MostDots = 12

-- for the tests: what is drawn now { active, ground = {x,y,z}, top = y, dots = n, height, size }
State = { active = false, dots = 0 }

local ring = false         -- the decal on the ground
local top = false          -- the sphere at the flying height
local dots = {}            -- the small spheres
local owner = false        -- the world view they are drawn for

local function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

function Enabled()
    local v = Prefs.GetOption('reforged_plane_height')
    return Reforged() and (v == 1 or v == true)
end

-- the one selected bomber's flying height and splash, or nil
function Selected()
    local selected = GetSelectedUnits()
    if not selected or table.getn(selected) ~= 1 then return nil end
    local u = selected[1]
    if not u or u:IsDead() or not u:IsInCategory('BOMBER') then return nil end
    local bp = u:GetBlueprint()
    local height = bp.Physics and tonumber(bp.Physics.Elevation) or nil
    if not height or height <= 0 then return nil end
    local size = 1
    for _, w in (bp.Weapon or {}) do
        local r = (tonumber(w.DamageRadius) or 0) + (tonumber(w.FixedSpreadRadius) or 0)
        if r > size then size = r end
    end
    return height, size
end

local function MakeMesh(scale)
    local mesh = import('/lua/ui/controls/worldmesh.lua').WorldMesh()
    mesh:SetMesh({ MeshName = Mesh, TextureName = MeshTexture, ShaderName = 'Unit', UniformScale = scale, LODCutoff = 1000 })
    mesh:SetHidden(true)
    return mesh
end

function Hide()
    owner = false
    if ring then ring:Destroy() ring = false end
    if top then top:Destroy() top = false end
    for _, d in dots do d:Destroy() end
    dots = {}
    State = { active = false, dots = 0 }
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
    if not Enabled() then Why = 'option off' return Hide() end
    owner = view
    local height, size = Selected()
    if not height then Why = 'no bomber' return Hide() end
    local at = GetMouseWorldPos()
    local zoom = GetCamera(view._cameraName or 'WorldCamera'):GetZoom()
    if not at or (zoom and zoom > FarAway) then Why = 'no ground or far: ' .. tostring(zoom) return Hide() end
    Why = 'drawn'
    if not ring then ring = import('/lua/user/UserDecal.lua').UserDecal {} ring:SetTexture(RingTexture) end
    ring:SetScale(Vector(size * 2, 1, size * 2))
    ring:SetPosition(at)
    if not top then top = MakeMesh(0.6) end
    local topY = at[2] + height
    top:SetStance({ at[1], topY, at[3] })
    top:SetHidden(false)
    local n = math.min(MostDots, math.max(0, math.floor(height / Spacing) - 1))
    for i = table.getn(dots) + 1, n do dots[i] = MakeMesh(0.15) end
    for i = n + 1, table.getn(dots) do
        dots[i]:Destroy()
        dots[i] = nil
    end
    for i = 1, n do
        dots[i]:SetStance({ at[1], at[2] + height * i / (n + 1), at[3] })
        dots[i]:SetHidden(false)
    end
    State = { active = true, ground = { at[1], at[2], at[3] }, top = topY, dots = n, height = height, size = size }
end
