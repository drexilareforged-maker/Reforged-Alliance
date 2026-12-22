-- LOUD AI for Reforged: THE decision whether the LOUD AI plays an army or the Reforged AI Advanced does (written for this
-- project). /moho64ui/loud/canplay.lua
--
--   CanPlay(brain) -> true / false, reason
--
-- The one place of the fallback rule. It reads only what every PC in a game has alike (the map, the start markers, the
-- scenario's marker table after the generator has run) and nothing local, so the same army gets the same answer on every PC:
--   1. the map's AI path markers are made when the map lacks them (markers.lua; the map file is not changed);
--   2. the map must then have land or amphibious path nodes (the AI's attack paths are made of them);
--   3. the army's start must be at least MinEdge units from the edge of the map (the base layouts need room: loud_main_small / smaller check the same number).
-- Called by data/fixes-stock/hook/lua/aibrain.lua for the lobby key 'loud'. Anything else that must agree with it (an online
-- game's check at the lobby, a launcher note) asks this function, or copies its numbers from here.

MinEdge = 20   -- units from the map's edge; tools/loudmk.py sets it from tools/edge.txt (20: starts from 20 to 44 units were played well, 14 was not)

function Edge(brain)
    local x, z = brain:GetArmyStartPos()
    local sx, sz = GetMapSize()
    if not x or not sx then return nil end
    return math.min(x, z, sx - x, sz - z)
end

function CanPlay(brain)
    local audit = import('/moho64ui/loud/audit.lua')
    local okm, info = pcall(function() return import('/moho64ui/loud/markers.lua').Ensure() end)
    if not okm then WARN("LOUD AI: the path-marker step failed: " .. tostring(info)) end
    local supported = audit.MapSupported()
    if not supported then return false, 'no path nodes' end
    local margin = Edge(brain)
    if not margin then return false, 'no start position' end
    if margin < MinEdge then
        LOG(string.format("LOUD AI: army %d starts %.0f from the map's edge (LOUD's bases need %d)", brain:GetArmyIndex(), margin, MinEdge))
        return false, 'start near the edge'
    end
    return true
end
