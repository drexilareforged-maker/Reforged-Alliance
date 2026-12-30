-- Our own work, MIT (LICENSE at the root of this project). Not part of M28AI and not under its licence: one small helper
-- written from a description of what it has to do, without the text it stands in for.
-- Used in the simulation: the same numbers give the same text on every PC, and nothing else is read or changed.

local floor, format = math.floor, string.format

-- One part of a colour, 0.0 to 1.0, as two hex digits: the nearest of 256 steps. nil counts as 0; what lies outside is cut off.
local function Part(value)
    if not value or value <= 0 then return '00' end
    if value >= 1 then return 'FF' end
    return format('%02X', floor(value * 255 + 0.5))
end

-- The engine's text for a colour: RRGGBB, or AARRGGBB when an alpha is given (0 is one).
function ColorRGB(red, green, blue, alpha)
    local text = Part(red) .. Part(green) .. Part(blue)
    if alpha ~= nil then text = Part(alpha) .. text end
    return text
end
