-- [reforged-weapons] (2026-12-11, builder tgt) Killed aircraft fall and crash, bounce off bubble shields; landed
-- aircraft, fuel and air staging (clean-room sim.md F-sim-368, 369, 370, 372), a Reforged hook (package "falling":
-- joined to the end of /lua/defaultunits.lua, only in a Reforged game). Sinking and the trees are the package's
-- /lua/sim/Unit.lua, the hidden shells its /lua/sim/Projectile.lua and lua/shield.lua.
--
-- F-sim-368 An aircraft killed complete, in the Air layer or (anywhere) a TRANSPORTATION unit, always falls (the
--   original's DestroyNoFallRandomChance is no longer rolled). At its death: its collisions are switched off (shells
--   and beams pass through), its crash damage is read from its weapon labelled DeathImpact (damage, radius, type,
--   friendly; the weapon's Reforged.CrashShieldMult, 1 when missing, for shields), the air death effects play, the
--   normal death runs (death callbacks, the killer's credit and veterancy, the shield and intel switched off), its
--   vision goes to 0 (blueprint Intel.ReforgedFallingVision: a vision marker rides with it instead), and a hidden
--   crash collider follows it. It cannot die again. An aircraft killed in a carrier's storage (attached, complete,
--   not refuelling) runs the death with no animation or death weapon and is removed at once; an unfinished one, or
--   a landed one that is no transport, dies as a ground unit.
-- F-sim-369 Its crash, once: where it meets the ground or the water (the engine's impact, its collider's, or one of
--   its animated bones touching the terrain), the remaining crash damage is dealt in the DeathImpact radius (its type
--   and friendly setting) and the trees there are knocked over. On water: the water impact sound and splash, and it
--   sinks (the package's sim/Unit.lua); on land its wreck lies on the ground. Then the normal death thread runs, so a
--   wreck is made either way.
-- F-sim-370 The first bubble shield its collider meets (lua/shield.lua of this package) takes min(20 % of its maximum
--   health, remaining crash damage x the shield multiplier); what the shield took comes off the crash damage. An
--   aircraft that is not EXPERIMENTAL and not TRANSPORTATION (the tech 2 gunship uea0203 bounces all the same)
--   bounces: with V = SizeX x SizeY x SizeZ, v its velocity per tick and n the shield's outward normal where it hit,
--   spin min(4 / V, 2) on each axis, KE = 0.5 V |v|^2, s = min(50 / (0.5 KE), 2), c = 10 x the cosine between v and
--   the inward normal (to -1..1), and its new velocity (per second, to +-7 across and +-4 up or down)
--   = 10 x (1 - 0.65 c s / 2) x (v - s n (v . n)); it rides on its collider from there until the collider meets the
--   ground or the water. The others let the collider go and fall on (the shield's own hit effect shows the impact).
-- F-sim-372 Landed (vertical motion Bottom): vision and water vision halved, collision back to the blueprint's box;
--   up again (Up, or Top from Down or Bottom): both restored and the SizeSphere sphere back (set, as before, when the
--   aircraft is finished). Out of fuel: speed x 0.35, acceleration and turning x 0.25. A killed air staging platform
--   first lets go of every docked aircraft. A falling aircraft's vertical motion changes nothing.
do
    local AirUnitBeforeFalling = AirUnit
    local StagingBeforeFalling = AirStagingPlatformUnit
    local Has = EntityCategoryContains
    local EXPERIMENTAL = categories.EXPERIMENTAL
    local TRANSPORTATION = categories.TRANSPORTATION
    local COLLIDER = '/projectiles/reforgedcrashcollider01/reforgedcrashcollider01_proj.bp'
    local EffectUtil = import('/lua/EffectUtilities.lua')
    local EffectTemplate = import('/lua/EffectTemplates.lua')

    -- the DeathImpact weapon's crash: damage left, radius, type, friendly, shield multiplier
    local function CrashOf(bp)
        for _, w in pairs(bp.Weapon or {}) do
            if w.Label == 'DeathImpact' then
                return {
                    left = w.Damage or 0, radius = w.DamageRadius or 0, type = w.DamageType or 'Normal',
                    friendly = w.DamageFriendly, mult = (w.Reforged and w.Reforged.CrashShieldMult) or 1,
                }
            end
        end
    end

    local function Clamp(x, lo, hi)
        if x < lo then return lo elseif x > hi then return hi end
        return x
    end

    local function SetSphere(self)
        local bp = self:GetBlueprint()
        if bp.SizeSphere then
            self:SetCollisionShape('Sphere', bp.CollisionSphereOffsetX or 0, bp.CollisionSphereOffsetY or 0,
                bp.CollisionSphereOffsetZ or 0, bp.SizeSphere)
        end
    end

    AirUnit = Class(AirUnitBeforeFalling) {
        OnMotionVertEventChange = function(self, new, old)
            if self.ReforgedFalling then return end
            AirUnitBeforeFalling.OnMotionVertEventChange(self, new, old)
            if self.Dead then return end
            local bp = self:GetBlueprint()
            local water = (bp.Intel or {}).WaterVisionRadius or 0
            if new == 'Bottom' then
                if water > 0 then self:SetIntelRadius('WaterVision', water / 2) end
                if bp.SizeSphere then self:RevertCollisionShape() end
            elseif new == 'Up' or (new == 'Top' and (old == 'Down' or old == 'Bottom')) then
                if water > 0 then self:SetIntelRadius('WaterVision', water) end
                SetSphere(self)
            end
        end,

        OnRunOutOfFuel = function(self)
            AirUnitBeforeFalling.OnRunOutOfFuel(self)
            self:SetSpeedMult(0.35)
            -- (rules1, 2026-12-19: the bombs package makes a bomb as if the bomber still flew at its full speed)
            self.ReforgedFuelMult = 0.35
        end,

        OnGotFuel = function(self)
            AirUnitBeforeFalling.OnGotFuel(self)
            self.ReforgedFuelMult = nil
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            if self.ReforgedFalling then return end
            local done = self:GetFractionComplete() >= 1
            if done and self:IsUnitState('Attached') and not self:IsUnitState('Refueling') then
                -- (killed in a carrier's storage)
                self.PlayDeathAnimation = false
                self.DeathWeaponEnabled = false
                MobileUnit.OnKilled(self, instigator, type, overkillRatio)
                self:Destroy()
                return
            end
            local layer = self:GetCurrentLayer()
            if not done or (layer ~= 'Air' and not Has(TRANSPORTATION, self)) then
                self.DeathBounce = 1
                return MobileUnit.OnKilled(self, instigator, type, overkillRatio)
            end
            local bp = self:GetBlueprint()
            self.ReforgedFalling = true
            self.DisallowCollisions = true
            self.OverKillRatio = overkillRatio
            self.ReforgedCrash = CrashOf(bp)
            self:CreateUnitAirDestructionEffects(1.0)
            self:DestroyTopSpeedEffects()
            self:DestroyBeamExhaust()
            MobileUnit.OnKilled(self, instigator, type, overkillRatio)
            if self:BeenDestroyed() then return end
            local intel = bp.Intel or {}
            if intel.ReforgedFallingVision and (intel.VisionRadius or 0) > 0 then
                local pos = self:GetPosition()
                local marker = import('/lua/sim/VizMarker.lua').VizMarker({
                    X = pos[1], Z = pos[3], Radius = intel.VisionRadius, LifeTime = -1, Army = self:GetArmy(),
                    Omni = false, Radar = false, Vision = true, WaterVision = false,
                })
                marker:AttachTo(self, -1)
                self.Trash:Add(marker)
            end
            self:SetIntelRadius('Vision', 0)
            if (intel.WaterVisionRadius or 0) > 0 then self:SetIntelRadius('WaterVision', 0) end
            if layer == 'Air' then
                local c = self:CreateProjectile(COLLIDER, 0, 0, 0, 0, -1, 0)
                c.ReforgedUnit = self
                self.ReforgedCollider = c
                self.Trash:Add(c)
                self:ReforgedFollow(c)
            end
            self:ForkThread(self.ReforgedFallThread)
        end,

        -- the collider where the aircraft is, moving as it moves (per second)
        ReforgedFollow = function(self, c)
            Warp(c, self:GetPosition(), self:GetOrientation())
            local vx, vy, vz = self:GetVelocity()
            c:SetVelocity(10 * vx, 10 * vy, 10 * vz)
        end,

        -- Each tick while it falls: the collider follows it; out of the Air layer with no impact called (a landed
        -- transport) it crashes where it is; a collider it rode that is gone lets it fall on. 300 s at most.
        ReforgedFallThread = function(self)
            for i = 1, 3000 do
                if self:BeenDestroyed() or self.ReforgedImpacted then return end
                local riding = self.ReforgedRiding
                if riding then
                    if riding:BeenDestroyed() then
                        self.ReforgedRiding = nil
                        self.ReforgedCollider = nil
                        self:DetachFrom(true)
                    end
                else
                    local layer = self:GetCurrentLayer()
                    if layer ~= 'Air' then
                        self:ReforgedCrashImpact((layer == 'Water' or layer == 'Sub') and 'Water' or 'Terrain')
                        return
                    end
                    local c = self.ReforgedCollider
                    if c and not c:BeenDestroyed() then self:ReforgedFollow(c) end
                end
                WaitTicks(1)
            end
            self:ReforgedCrashImpact('Terrain')
        end,

        -- F-sim-370: the first bubble shield its collider c met
        ReforgedShieldHit = function(self, c, shield)
            if self.ReforgedImpacted or self.ReforgedShieldDone or shield:BeenDestroyed() then return end
            if shield.ReforgedPersonal or shield.OwnerShieldMesh then return end
            self.ReforgedShieldDone = true
            c:SetCollideEntity(false)
            local crash = self.ReforgedCrash
            if crash and crash.left > 0 then
                local amount = math.min(0.2 * shield:GetMaxHealth(), crash.left * crash.mult)
                if amount > 0 then
                    local before = shield:GetHealth()
                    Damage(self, c:GetPosition(), shield, amount, crash.type)
                    local after = shield:BeenDestroyed() and 0 or shield:GetHealth()
                    if before > after then crash.left = math.max(0, crash.left - (before - after)) end
                end
            end
            local bp = self:GetBlueprint()
            if Has(EXPERIMENTAL, self) or (Has(TRANSPORTATION, self) and self:GetUnitId() ~= 'uea0203') then
                self.ReforgedCollider = nil
                c:Destroy()
                return
            end
            local V = (bp.SizeX or 1) * (bp.SizeY or 1) * (bp.SizeZ or 1)
            if V <= 0 then V = 1 end
            local spin = math.min(4 / V, 2)
            local vx, vy, vz = self:GetVelocity()
            local speed2 = vx * vx + vy * vy + vz * vz
            local ke = 0.5 * V * speed2
            local s = 2
            if ke > 0 then s = math.min(50 / (0.5 * ke), 2) end
            local sp, hp = shield:GetPosition(), c:GetPosition()
            local nx, ny, nz = hp[1] - sp[1], hp[2] - sp[2], hp[3] - sp[3]
            local nl = math.sqrt(nx * nx + ny * ny + nz * nz)
            if nl > 0.001 then nx, ny, nz = nx / nl, ny / nl, nz / nl else nx, ny, nz = 0, 1, 0 end
            local dot = vx * nx + vy * ny + vz * nz
            local cos = 0
            if speed2 > 0 then cos = -dot / math.sqrt(speed2) end
            local factor = 1 - 0.65 * Clamp(10 * cos, -1, 1) * s / 2
            local ox = Clamp(10 * factor * (vx - s * nx * dot), -7, 7)
            local oy = Clamp(10 * factor * (vy - s * ny * dot), -4, 4)
            local oz = Clamp(10 * factor * (vz - s * nz * dot), -7, 7)
            Warp(c, self:GetPosition(), self:GetOrientation())
            c:SetVelocity(ox, oy, oz)
            c:SetLocalAngularVelocity(spin, spin, spin)
            if self:IsUnitState('Attached') then self:DetachFrom(true) end
            self:AttachBoneTo(-2, c, -1)
            self.ReforgedRiding = c
        end,

        -- F-sim-369: the crash, once
        ReforgedCrashImpact = function(self, with)
            if self.ReforgedImpacted or self:BeenDestroyed() then return end
            self.ReforgedImpacted = true
            local c = self.ReforgedCollider
            self.ReforgedCollider = nil
            if self.ReforgedRiding then
                self.ReforgedRiding = nil
                self:DetachFrom(true)
            end
            if c and not c:BeenDestroyed() then c:Destroy() end
            local pos = self:GetPosition()
            local crash = self.ReforgedCrash
            if crash then
                if crash.left > 0 and crash.radius > 0 then
                    DamageArea(self, pos, crash.radius, crash.left, crash.type, crash.friendly)
                end
                import('/lua/sim/Unit.lua').ReforgedKnockTrees(self, pos, crash.radius)
            end
            if with == 'Water' then
                self:PlayUnitSound('AirUnitWaterImpact')
                EffectUtil.CreateEffects(self, self:GetArmy(), EffectTemplate.DefaultProjectileWaterImpact)
                self.ReforgedSink = 'sinker'
            else
                self.ReforgedCrashLayer = 'Land'
            end
            self:ForkThread(self.DeathThread, self.OverKillRatio)
        end,

        OnImpact = function(self, with, other)
            if self.ReforgedFalling then
                self:ReforgedCrashImpact(with == 'Water' and 'Water' or 'Terrain')
                return
            end
            return AirUnitBeforeFalling.OnImpact(self, with, other)
        end,

        OnAnimTerrainCollision = function(self, bone, x, y, z)
            if self.ReforgedFalling then self:ReforgedCrashImpact('Terrain') end
        end,

        -- (the death thread Unit.OnKilled starts waits for the crash, which starts its own)
        DeathThread = function(self, overkillRatio, instigator)
            if self.ReforgedFalling and not self.ReforgedImpacted then return end
            return AirUnitBeforeFalling.DeathThread(self, overkillRatio, instigator)
        end,

        -- (a crash on land leaves its wreck on the ground, whatever the layer the fall ended in)
        CreateWreckage = function(self, overkillRatio)
            if not self.ReforgedCrashLayer then return AirUnitBeforeFalling.CreateWreckage(self, overkillRatio) end
            local layer = self.ReforgedCrashLayer
            self.GetCurrentLayer = function() return layer end
            local r = AirUnitBeforeFalling.CreateWreckage(self, overkillRatio)
            self.GetCurrentLayer = nil
            return r
        end,
    }

    -- (the engine's kill destroys most of a carrier's cargo before the unit's OnKilled runs; SetDead, which the
    -- engine calls at the kill before that and nothing else calls, lets the docked aircraft go first)
    AirStagingPlatformUnit = Class(StagingBeforeFalling) {
        SetDead = function(self)
            if not self.Dead and self:TestCommandCaps('RULEUCC_Transport') then self:TransportDetachAllUnits(false) end
            return StagingBeforeFalling.SetDead(self)
        end,
    }
end
