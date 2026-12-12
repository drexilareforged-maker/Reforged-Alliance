-- [Q3-ui2] (2026-12-11) Reforged's zoom pop (ui.md F-ui-087; keys.md 8). Our own, from the clean-room notes and the
-- original game's scripts only. One key action, `reforged_zoom_pop` (no key at first), under the game's own "Camera"
-- heading, Reforged games only. Pressed with the camera zoomed out past 40% of its farthest zoom, the camera jumps to
-- the ground under the mouse, at the distance of the option "Zoom pop distance" (1 to 160, 80 at first), with the
-- lean the game gives that distance. Pressed any other time (the camera nearer), it is reset: over the middle of the
-- map and as far out as it goes, as the game's own reset does. A Vanilla game has none of it.

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

-- for the tests: what the last press did ('jump' or 'reset'), and where to
Last = {}

-- how far out counts as zoomed out: this share of the farthest zoom
Share = 0.4
-- the lean's two ends, in degrees (as the game's camera has them: 40 nearest, straight down farthest)
local NearPitch, FarPitch = 40, 89.9

-- the option's distance: 1 to 160, 80 at first
function Distance()
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption('reforged_zoom_pop_distance') end)
    if not ok or type(v) ~= 'number' then return 80 end
    return math.max(1, math.min(160, v))
end

-- the lean (radians) the game gives a camera at this zoom: by the logarithm of the zoom between nearest and farthest
local function PitchFor(zoom, min, max)
    local blend = 1
    if max > min then blend = (math.log(zoom) - math.log(min)) / (math.log(max) - math.log(min)) end
    blend = math.max(0, math.min(1, blend))
    return (NearPitch + blend * (FarPitch - NearPitch)) * math.pi / 180
end

function Pop()
    if Vanilla() then return end
    local cam = GetCamera('WorldCamera')
    if not cam then return end
    local min, max, zoom = cam:GetMinZoom(), cam:GetMaxZoom(), cam:GetZoom()
    if zoom > Share * max then
        local at = GetMouseWorldPos()
        if not at then return end
        local to = math.max(min, math.min(Distance(), max))
        local saved = cam:SaveSettings()
        cam:SnapTo({ at[1], at[2] or 0, at[3] }, { saved.Heading, PitchFor(to, min, max), 0 }, to)
        Last = { what = 'jump', zoom = to }
    else
        cam:Reset()
        Last = { what = 'reset' }
    end
end

Actions = {
    { name = 'reforged_zoom_pop', category = 'camera',
      text = 'Zoom pop (zoomed out: jump to the ground under the mouse at the set distance; nearer: reset the camera)' },
}

-- A key action of ours pressed (our keyactions.lua hook makes each one call this)
function Run(name)
    if Vanilla() then return end
    if name == 'reforged_zoom_pop' then
        local ok, why = pcall(Pop)
        if not ok then WARN("Reforged zoom pop: " .. tostring(why)) end
    end
end
