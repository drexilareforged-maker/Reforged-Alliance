-- Reforged's area attack, the simulation's half (ours, 2026-12-11; built only from the
-- clean-room notes sim-p1.md F-sim-018). The interface's half is
-- /moho64ui/reforged/areaattack.lua; the order comes through our hook of /lua/SimCallbacks.lua:
--   ReforgedAreaAttack { Radius = world units }   with the selected units
-- It follows the click's own attack on the ground: the first selected unit's last order must be an attack at a place
-- (not on a unit), else nothing is done. That place is the disc's middle. With n units, n points are laid on the disc
-- as a sunflower (b = round(2 * sqrt(n)) of them on the rim; point k at the angle 2 pi k / phi^2, at the share
-- sqrt(k - 1/2) / sqrt(n - (b + 1) / 2) of the radius, or on the rim for the last b), and every selected unit is given
-- an attack on the ground at every point, k = 1 to n, after its others.
-- Our own choices where the notes leave room: at most MaxPoints points (a big selection would otherwise give each of
-- its units as many orders as it has units); a radius from MinRadius to MaxRadius.
-- What the units then do is the engine's, unchanged (seen on ours, ui/tests/reforged_attackground_steps.lua): each
-- attack on the ground ends after its weapon's AttackGroundTries shots when more orders wait, and goes to the end of
-- the queue, so the units go round the disc's points until they are given other orders.
-- Everything here depends only on the order's data and the simulation's state, so every player's game and every
-- replay does the same.

MinRadius = 4
MaxRadius = 200
MaxPoints = 50

local Phi = (1 + math.sqrt(5)) / 2

-- the n points of the disc around (x, z) of radius r: { {x, z}, ... }
function Sunflower(n, x, z, r)
    local out = {}
    if n < 1 then return out end
    local b = math.floor(2 * math.sqrt(n) + 0.5)
    local inner = math.sqrt(math.max(n - (b + 1) / 2, 0.5))
    for k = 1, n do
        local share = 1
        if k <= n - b then share = math.min(math.sqrt(k - 0.5) / inner, 1) end
        local angle = 2 * math.pi * k / (Phi * Phi)
        table.insert(out, { x + r * share * math.cos(angle), z + r * share * math.sin(angle) })
    end
    return out
end

local AttackKinds = { [10] = true, [11] = true }  -- (Attack, FormAttack)

function Apply(units, data)
    local r = tonumber(type(data) == 'table' and data.Radius)
    if not r or r < MinRadius or r > MaxRadius then return 0 end
    local first = units[1]
    if not first then return 0 end
    local queue = first:GetCommandQueue() or {}
    local last = queue[table.getn(queue)]
    if not last or not AttackKinds[last.commandType] or last.targetId or (last.x == 0 and last.z == 0) then return 0 end
    local n = math.min(table.getn(units), MaxPoints)
    local given = 0
    for _, p in Sunflower(n, last.x, last.z, r) do
        local ok = pcall(IssueAttack, units, { p[1], GetSurfaceHeight(p[1], p[2]), p[2] })
        if ok then given = given + 1 end
    end
    return given
end
