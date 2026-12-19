-- [ui5] The coverage ring of a radar, sonar or omni sensor being placed, easy to see (ours, 2026-12-19; players' report PR-130 "a
-- radar should show its coverage radius when it is being placed"). The engine already draws it, as the original does (range_RenderBuild
-- in ui/user/range_rings.cpp: while a building is placed, the ring of each range overlay whose categories hold it, at the cursor,
-- measured on the blueprint), but in the overlay's own colour, which for Radar, Sonar and Omni is a dark teal, green or red at a
-- hair's thickness (rangeoverlayparams.lua): on the ground it is all but invisible. In a Reforged game, from the moment the
-- placing mode starts with a blueprint that has a radar, sonar or omni radius until it ends, the three overlays are given a bright
-- colour of their own hue and a thicker line (SetOverlayFilter again, as multifunction.lua sets them), then the game's values go back.
-- Interface only; a Vanilla game keeps the original's colours.
Active = false   -- (for the tests) the overlays are bright now
Last = {}        -- (for the tests) { name = { normal, outerNear, outerFar } } as sent last
local Bright = { Radar = 'ff30e0ff', Sonar = 'ff70ff30', Omni = 'ffff5050' }   -- (first byte: the glow, as the game's own: left 0 below)
local Kinds = { 'Radar', 'Sonar', 'Omni' }

local function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

-- whether a blueprint senses by radar, sonar or omni
function Senses(bp)
    local i = bp and bp.Intel
    if type(i) ~= 'table' then return false end
    return (tonumber(i.RadarRadius) or 0) > 0 or (tonumber(i.SonarRadius) or 0) > 0 or (tonumber(i.OmniRadius) or 0) > 0
end

local function Send(name, normal, outerScale)
    local params = import('/lua/ui/game/rangeoverlayparams.lua').RangeOverlayParams
    local info = params and params[name]
    if not info or not SetOverlayFilter then return end
    SetOverlayFilter(name, info.Categories, normal or info.NormalColor, info.SelectColor, info.RolloverColor,
        info.Inner[1], info.Inner[2], info.Outer[1] * (outerScale or 1), info.Outer[2] * (outerScale or 1))

    Last[name] = { normal or info.NormalColor, info.Outer[1] * (outerScale or 1), info.Outer[2] * (outerScale or 1) }
end

function Start(mode, data)
    if mode ~= 'build' or type(data) ~= 'table' or not Reforged() then return end
    local bp = data.name and __blueprints[data.name]
    if not Senses(bp) then return end
    for _, name in Kinds do
        -- (the first byte is the glow amount: the game's own colour keeps its, the RRGGBB is ours)
        local info = import('/lua/ui/game/rangeoverlayparams.lua').RangeOverlayParams[name]
        local glow = info and string.sub(info.NormalColor, 1, 2) or '00'
        Send(name, glow .. string.sub(Bright[name], 3), 4)
    end
    Active = true
end

function End()
    if not Active then return end
    Active = false
    for _, name in Kinds do Send(name, nil, 1) end
end
