-- [reforged-weapons] (2026-12-11, builder bal) The missile redirector as a weapon (clean-room sim.md F-sim-362, with
-- F-sim-539's launcher rules), a Reforged hook (package "missiles": joined to the end of /lua/sim/Unit.lua only in a
-- Reforged game). The weapon is MissileRedirect, which rules/11-made-weapons.lua gives the Loyalist (url0303), the
-- Cybran cruiser (urs0202) and carrier (urs0303); it aims at enemy tactical missiles (its blueprint's targets), and its
-- class is this file's, whatever unit has it (Unit.GetWeaponClass). When it fires at a missile not redirected before:
--   - the missile is taken away and the weapon makes an identical one (the same projectile blueprint, damage data and
--     rings, health, place, facing and speed): the new one is the redirector's army's, its launcher the redirector;
--     the flight its own script started is stopped (ReforgedStopFlight where the "flight" package gives one, and every
--     thread its creation forked), and it is marked to hit its own side's units too (ReforgedCollideFriendly, the
--     collide package) and never to be redirected again (ReforgedRedirected);
--   - for 1 tick it flies on as it was; then its lifetime becomes 30 s and it turns at 240 deg/s onto a point 12 above
--     itself (2 to each side at random);
--   - 10 ticks later, if the missile's launcher is still there, it aims at a random point inside the launcher's hitbox
--     (spread 0.8: F-sim-356's rule; just under the water when that point is under water, F-sim-539) and glides there
--     on the tactical missile flight (F-sim-359, the "flight" package's ReforgedGlide) where the missile has one, else
--     turns at 80 deg/s (the "no flight model" rate); if not, it takes 200 damage;
--   - a beam links the redirector and the missile for 14 ticks.
-- Nothing a player sends: no callback, no sync. unit.ReforgedRedirects counts the redirects of a unit (for the tests).
do
    local UnitBeforeMissiles = Unit

    local RedirectBeams = { '/effects/emitters/particle_cannon_beam_02_emit.bp' }
    local BeamTicks = 14
    local Spread = 0.8
    local STRATEGIC = categories.STRATEGIC

    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

    -- a random point inside the unit's hitbox, in the world: across, up and along (a negative CollisionOffsetY taken off
    -- the height), turned by the unit's orientation (the engine's quaternion {x, y, z, w})
    local function HitboxPoint(u)
        local bp = u:GetBlueprint()
        local sx, sy, sz = bp.SizeX or 1, bp.SizeY or 1, bp.SizeZ or 1
        local oy, oz = bp.CollisionOffsetY or 0, bp.CollisionOffsetZ or 0
        if oy < 0 then
            sy = math.max(0, sy + oy)
            oy = 0
        end
        local vx = sx * (Random() - 0.5) * Spread
        local vy = sy * (Random() - 0.5) * Spread + sy / 2 + oy
        local vz = sz * (Random() - 0.5) * Spread + oz
        local q = u:GetOrientation()
        local x, y, z, w = q[1], q[2], q[3], q[4]
        local rx = (1 - 2 * (y * y + z * z)) * vx + 2 * (x * y - w * z) * vy + 2 * (x * z + w * y) * vz
        local ry = 2 * (x * y + w * z) * vx + (1 - 2 * (x * x + z * z)) * vy + 2 * (y * z - w * x) * vz
        local rz = 2 * (x * z - w * y) * vx + 2 * (y * z + w * x) * vy + (1 - 2 * (x * x + y * y)) * vz
        local p = u:GetPosition()
        local px, py, pz = p[1] + rx, p[2] + ry, p[3] + rz
        local surface = GetSurfaceHeight(px, pz)
        if py < surface and surface > GetTerrainHeight(px, pz) then py = surface - 0.1 end
        return px, py, pz
    end

    -- the redirected missile's flight: up first, then back at its launcher
    local function Flight(copy, launcher, instigator)
        WaitTicks(1)
        if copy:BeenDestroyed() then return end
        copy:SetLifetime(30)
        copy:SetTurnRate(240)
        local p = copy:GetPosition()
        copy:SetNewTargetGroundXYZ(p[1] + (Random() * 4 - 2), p[2] + 12, p[3] + (Random() * 4 - 2))
        copy:TrackTarget(true)
        WaitTicks(10)
        if copy:BeenDestroyed() then return end
        if Alive(launcher) then
            local x, y, z = HitboxPoint(launcher)
            copy:SetNewTargetGroundXYZ(x, y, z)
            copy:TrackTarget(true)
            if not (copy.ReforgedGlide and copy:ReforgedGlide()) then copy:SetTurnRate(80) end
        else
            copy:DoTakeDamage(instigator, 200, Vector(0, 1, 0), 'Normal')
        end
    end

    local function DropBeams(beams)
        WaitTicks(BeamTicks)
        for _, b in beams do b:Destroy() end
    end

    -- Takes `old`, the enemy missile the weapon fired at, and sends its copy back.
    local function RedirectMissile(weapon, muzzle, old)
        local unit = weapon.unit
        if not Alive(unit) or old:BeenDestroyed() or old.ReforgedRedirected then return end
        if not IsEnemy(unit:GetArmy(), old:GetArmy()) or EntityCategoryContains(STRATEGIC, old) then return end
        local launcher = old:GetLauncher()
        local pos = old:GetPosition()
        local vx, vy, vz = old:GetVelocity()   -- (per tick)
        -- the copy is the weapon's shell (made while the weapon's target, `old`, is still there), then put in its place
        weapon:ChangeProjectileBlueprint(old:GetBlueprint().BlueprintId)
        local copy = weapon:CreateProjectile(muzzle)
        if not copy then return end
        if copy:BeenDestroyed() then return end
        if copy.ReforgedStopFlight then copy:ReforgedStopFlight() end
        for i, v in copy.Trash or {} do
            if type(i) == 'number' and type(v) == 'thread' then
                KillThread(v)
                copy.Trash[i] = nil
            end
        end
        copy:TrackTarget(false)
        copy:SetNewTargetGroundXYZ(pos[1], pos[2], pos[3])
        copy:SetPosition(pos, true)
        copy:SetOrientation(old:GetOrientation(), true)
        copy:SetVelocity(10 * vx, 10 * vy, 10 * vz)
        local damage = {}
        for k, v in old.DamageData or {} do damage[k] = v end
        copy.DamageData = damage
        copy.Data = old.Data
        copy.ReforgedRings = old.ReforgedRings
        copy:SetMaxHealth(old:GetMaxHealth())
        copy:SetHealth(copy, old:GetHealth())
        copy.ReforgedRedirected = true
        copy.ReforgedCollideFriendly = true
        copy.ReforgedWeapon = nil
        copy.ReforgedTarget = Alive(launcher) and launcher or nil
        old:Destroy()
        unit.ReforgedRedirects = (unit.ReforgedRedirects or 0) + 1
        unit.ReforgedRedirected = copy
        copy:ForkThread(Flight, launcher, unit)
        local beams = {}
        local army = unit:GetArmy()
        for _, b in RedirectBeams do
            table.insert(beams, AttachBeamEntityToEntity(copy, -1, unit, muzzle, army, b))
        end
        ForkThread(DropBeams, beams)
    end

    -- the weapon's class: a projectile weapon whose shot is the redirect
    local RedirectClass = nil
    local function RedirectWeaponClass()
        if RedirectClass then return RedirectClass end
        RedirectClass = Class(import('/lua/sim/defaultweapons.lua').DefaultProjectileWeapon) {
            FxMuzzleFlash = {},

            CreateProjectileAtMuzzle = function(self, muzzle)
                local bp = self:GetBlueprint()
                if bp.Audio and bp.Audio.Fire then self:PlaySound(bp.Audio.Fire) end
                local target = self:GetCurrentTarget()
                if target and IsProjectile(target) then RedirectMissile(self, muzzle, target) end
                return nil
            end,
        }
        return RedirectClass
    end

    Unit = Class(UnitBeforeMissiles) {
        GetWeaponClass = function(self, label)
            if label == 'MissileRedirect' then return RedirectWeaponClass() end
            return UnitBeforeMissiles.GetWeaponClass(self, label)
        end,
    }
end
