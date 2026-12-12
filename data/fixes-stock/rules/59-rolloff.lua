-- [reforged-rules] (2026-12-12, builder fact) Naval factory roll-off points (clean-room sim.md F-sim-625). Run by the
-- Reforged blueprint layer in a Reforged game only. The naval factories' two roll-off points (spin and Y as they were;
-- the Z sign of each point kept): tech 1 Cybran urb0103 X -3, Z 8; UEF ueb0103 X -2.5, Z 8; Aeon uab0103 X -6, Z 8 (was
-- -4, 10); Seraphim xsb0103 X 5.1, Z 8 (was -4, 10); tech 2: urb0203 -3, ueb0203 -2.5, uab0203 -6, xsb0203 5.1 (Z 8
-- each; the Aeon and Seraphim ones were Z 10); tech 3: urb0303 -3, ueb0303 -3, uab0303 -6, xsb0303 4.5 (Z 8 each; the
-- Aeon and Seraphim ones were Z 10). In a Reforged game the rolloff package fits the X of every naval factory's point to
-- its build attach bone and stretches Z by the ship's length, on top of these.
rawget(_G, 'ReforgedBlueprintStep')('naval roll-off points', function(bps)
    local n = 0
    local units = (bps and bps.Unit) or {}
    for id, v in { urb0103 = { -3, 8 }, ueb0103 = { -2.5, 8 }, uab0103 = { -6, 8 }, xsb0103 = { 5.1, 8 },
                    urb0203 = { -3, 8 }, ueb0203 = { -2.5, 8 }, uab0203 = { -6, 8 }, xsb0203 = { 5.1, 8 },
                    urb0303 = { -3, 8 }, ueb0303 = { -3, 8 }, uab0303 = { -6, 8 }, xsb0303 = { 4.5, 8 } } do
        local bp = units[id]
        local points = type(bp) == 'table' and bp.Physics and bp.Physics.RollOffPoints
        if type(points) == 'table' then
            for _, p in points do
                p.X = v[1]
                if type(p.Z) == 'number' and p.Z ~= 0 then p.Z = (p.Z < 0 and -1 or 1) * v[2] end
            end
            n = n + 1
        end
    end
    return n
end)
