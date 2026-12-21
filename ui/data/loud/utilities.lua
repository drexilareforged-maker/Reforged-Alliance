-- LOUD AI for Reforged: the one helper of LOUD's utilities.lua that the AI uses and the original game's does not have.
-- Written for this project from what the AI does with it (LOUD AI by Sprouto and the LOUD team; see CREDITS).

local LOUDACOS = math.acos

-- The heading, in degrees clockwise from north (+z), of the line from v2 to v1, as the formation orders take it
-- (IssueFormMove's last argument). v1 and v2 are 3-vectors; the result is in 0..360.
function GetDirectionInDegrees(v1, v2)
    local x, y, z = v1[1] - v2[1], v1[2] - v2[2], v1[3] - v2[3]
    local len = math.sqrt(x * x + y * y + z * z)
    if len == 0 then return 0 end
    local nz = z / len
    if nz > 1 then nz = 1 elseif nz < -1 then nz = -1 end
    local deg = LOUDACOS(nz) * (360 / 6.28)
    if x >= 0 then return deg end
    return 360 - deg
end
