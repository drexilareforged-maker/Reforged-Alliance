-- [supcom-fork] (2026-12-11, builder fact; clean-room sim.md F-sim-379) Reforged games only (a Reforged hook, package
-- "deaths"; the "fixes" package after it holds the blast back below 50 % built). The Galactic Colossus's death blast is
-- dealt 5 ahead of its centre, along the way it faces, not at the centre. Its death thread looks DamageArea up in this
-- script's own module, so the module gets its own DamageArea, which moves the dying Colossus's own blast (dealt at its
-- position) forward and passes everything else to the one before it.
do
    local DamageAreaBeforeDeaths = DamageArea
    local ahead = 5

    DamageArea = function(instigator, position, radius, damage, kind, friendly)
        if type(instigator) == 'table' and instigator.Dead and instigator.BeenDestroyed and not instigator:BeenDestroyed()
            and type(position) == 'table' and instigator.GetOrientation then
            local p = instigator:GetPosition()
            if math.abs(position[1] - p[1]) < 0.01 and math.abs(position[3] - p[3]) < 0.01 then
                local q = instigator:GetOrientation()
                local x, y, z, w = q[1], q[2], q[3], q[4]
                local fx, fz = 2 * (x * z + w * y), 1 - 2 * (x * x + y * y)
                local n = math.sqrt(fx * fx + fz * fz)
                if n > 0.0001 then
                    position = Vector(p[1] + fx / n * ahead, p[2], p[3] + fz / n * ahead)
                end
            end
        end
        return DamageAreaBeforeDeaths(instigator, position, radius, damage, kind, friendly)
    end
end
