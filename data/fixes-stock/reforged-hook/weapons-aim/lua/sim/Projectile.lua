-- [reforged-weapons] (2026-12-11, builder tgt) Ground-tracking shots aim at a random point inside the target
-- (clean-room sim.md F-sim-356; balance.md package 6, the Aeon missiles' aim area), a Reforged hook (package
-- "weapons-aim": joined to the end of /lua/sim/Projectile.lua after the packages before it in name order; only in a
-- Reforged game). (Re-cut 2026-12-12: the point was kept on the unit and followed it; now it is fixed.)
--
--   A shell whose blueprint has Physics.TrackTargetGround chooses its aim point on its first tick (a thread forked by
--   its OnCreate; the original's aim at the target's place on the surface stands until then):
--   - the target: the unit its weapon aimed at when it was made (ReforgedTarget, the collide package's record), else
--     the unit it tracks (a radar blip: the unit behind it), else its launcher's target unit;
--   - at a unit: a random point inside the unit's hit box, in the unit's own frame: across (SizeX + margin) x
--     (r - 0.5) x spread; up (SizeY + margin) x (r - 0.5) x spread + SizeY / 2 + CollisionOffsetY; along (SizeZ +
--     margin) x (r - 0.5) x spread + CollisionOffsetZ; turned by the unit's orientation and added to its position. A
--     negative CollisionOffsetY is first folded into the height (SizeY + it, offset 0: the part of the box above the
--     unit's origin). Missing sizes count 1, missing offsets 0;
--   - on the ground: the target place plus (r - 0.5) x spread x (1 + margin) on each horizontal axis, at the surface;
--   - spread: the shell's Physics.ReforgedAimSpread (default 0.8 at a unit, 0 on the ground), margin: its
--     Physics.ReforgedAimMargin (default 0); r: the game's Random, one draw per axis (none with spread 0).
--   The point is FIXED (clarifications.md R-q5 Q24): the unit's place at that moment plus the chosen point turned by its
--   orientation then, set once as the shell's ground target; the shell does not follow the unit afterwards (one whose
--   unit died or left flies on to the point). A redirected copy (ReforgedRedirected) is left to the redirector, which
--   aims it itself.
--   proj.ReforgedAimLocal: the point chosen in the unit's frame ({across, up, along}), or nil.
do
    local ProjectileBeforeAim = Projectile

    local function Num(v, d)
        if type(v) == 'number' then return v end
        return d
    end

    local function Gone(e) return not e or e:BeenDestroyed() end

    -- the live unit an entity stands for (a radar blip: the unit behind it), or nil
    local function UnitOf(e)
        if Gone(e) then return nil end
        if IsBlip(e) then
            e = e:GetSource()
            if Gone(e) then return nil end
        end
        if IsUnit(e) and not e.Dead then return e end
        return nil
    end

    local function TargetUnit(self)
        local u = UnitOf(self.ReforgedTarget) or UnitOf(self:GetTrackingTarget())
        if u then return u end
        local l = self:GetLauncher()
        if l and IsUnit(l) and not l:BeenDestroyed() and l.GetTargetEntity then return UnitOf(l:GetTargetEntity()) end
        return nil
    end

    -- the engine's rotation of a vector by a quaternion {x, y, z, w}: v + 2w (q x v) + 2 q x (q x v)
    local function Turn(q, x, y, z)
        local qx, qy, qz, qw = q[1], q[2], q[3], q[4]
        local cx, cy, cz = qy * z - qz * y, qz * x - qx * z, qx * y - qy * x
        local dx, dy, dz = qy * cz - qz * cy, qz * cx - qx * cz, qx * cy - qy * cx
        return x + 2 * (qw * cx + dx), y + 2 * (qw * cy + dy), z + 2 * (qw * cz + dz)
    end

    local function BoxPoint(bp, spread, margin)
        local sy, oy = Num(bp.SizeY, 1), Num(bp.CollisionOffsetY, 0)
        if oy < 0 then
            sy, oy = math.max(0, sy + oy), 0
        end
        local x = (Num(bp.SizeX, 1) + margin) * (Random() - 0.5) * spread
        local y = (sy + margin) * (Random() - 0.5) * spread + sy / 2 + oy
        local z = (Num(bp.SizeZ, 1) + margin) * (Random() - 0.5) * spread + Num(bp.CollisionOffsetZ, 0)
        return x, y, z
    end

    local function Finite(x) return x == x and x > -1e30 and x < 1e30 end

    local function Choose(self)
        if self:BeenDestroyed() or self.ReforgedRedirected then return end
        local ph = self:GetBlueprint().Physics or {}
        local margin = Num(ph.ReforgedAimMargin, 0)
        local u = TargetUnit(self)
        if not u then
            local spread = Num(ph.ReforgedAimSpread, 0)
            if spread <= 0 or self:GetTrackingTarget() then return end
            local t = self:GetCurrentTargetPosition()
            if not (t and Finite(t[1]) and Finite(t[3])) then return end
            local x = t[1] + (Random() - 0.5) * spread * (1 + margin)
            local z = t[3] + (Random() - 0.5) * spread * (1 + margin)
            ProjectileBeforeAim.SetNewTargetGround(self, { x, GetSurfaceHeight(x, z), z })
            return
        end
        local x, y, z = BoxPoint(u:GetBlueprint(), Num(ph.ReforgedAimSpread, 0.8), margin)
        self.ReforgedAimLocal = { x, y, z }
        -- a FIXED ground point (clarifications.md R-q5 Q24): the unit's place now plus the point turned by its
        -- orientation now, set once as the shell's ground target; the shell does not follow the unit afterwards
        local pos = u:GetPosition()
        local p = { pos[1], pos[2], pos[3] }
        local ax, ay, az = Turn(u:GetOrientation(), x, y, z)
        local function Point() return { p[1] + ax, p[2] + ay, p[3] + az } end
        ProjectileBeforeAim.SetNewTargetGround(self, Point())
    end

    Projectile = Class(ProjectileBeforeAim) {
        OnCreate = function(self, inWater)
            ProjectileBeforeAim.OnCreate(self, inWater)
            local ph = self:GetBlueprint().Physics
            if ph and ph.TrackTargetGround and not self:BeenDestroyed() then self:ForkThread(Choose) end
        end,
    }
end
