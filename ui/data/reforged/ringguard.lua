-- No range ring for a unit that is not identified (ours, 2026-12-12; players' report PR-05: hovering an enemy radar blip
-- showed the weapon range ring of the unit behind it, which gave the unit away).
--
-- The program draws the rings of the unit under the mouse (the console variables range_RenderHighlighted, and
-- range_RenderHighlightedAll for a unit that is not the player's: an enemy's, an ally's) from what it knows of the
-- unit, not from what the player's army has seen of it. A blip never identified (radar or sonar alone) reads
-- blueprintId "unknown" in GetRolloverInfo, as the unit panel shows it: while the mouse is over one, the rings of units
-- that are not the player's go off, and they come back, as the option "Range Rings Under the Mouse" has them, the
-- moment the mouse leaves it. The player's own units are never unknown, so their rings stay. Both game modes.
--
-- Update is called by our hook of /lua/ui/game/unitview.lua with what GetRolloverInfo gave, each frame the panel asks.

local held = false   -- (the rings of other armies' units are off for an unknown blip)

-- the rings the player wants under the mouse: the option's value (on at first)
local function Wanted()
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption('reforged_rings_all') end)
    if not ok or v == nil then return true end
    return v ~= 0 and v ~= false
end

function Unknown(info)
    return info ~= nil and info.blueprintId == 'unknown'
end

function Held() return held end

function Update(info)
    local unknown = Unknown(info)
    if unknown == held then return end
    held = unknown
    ConExecute("range_RenderHighlightedAll " .. ((not unknown and Wanted()) and "true" or "false"))
end
