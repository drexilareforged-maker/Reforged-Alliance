-- [reforged-weapons] (2026-12-11, builder tgt) Beams reveal their shooter and kill missiles (clean-room sim.md
-- F-sim-363, 364), a Reforged hook (package "weapons-beams": joined to the end of /lua/sim/CollisionBeam.lua; only in
-- a Reforged game). The engine checks what an enabled beam meets every BeamCollisionDelay and calls its OnImpact each
-- time; the beam classes of every weapon are made from this module's CollisionBeam after it loads.
--
--   F-sim-363 While a beam with a launcher meets a unit (land, air or under water) of an army that is not the
--             launcher's nor allied to it, that army sees a spot of radius 2 at the beam's origin (a vision marker,
--             moved along with the origin). When the beam meets something else, or is switched off or destroyed, the
--             marker goes; and if that army had no blip of the shooter when the beam began to reveal it, and 10 ticks
--             later detects it by no other means (not seen by its own units, not on its radar, sonar or omni), the
--             blips in that spot are flushed (FlushIntelInRect: what is still there is seen again at the next intel
--             update), so a structure seen only through its own beam is not remembered.
--   F-sim-364 A beam with an area radius that meets a MISSILE also deals its damage to that missile directly (area
--             damage does not hurt shells); a beam whose damage is 0 deals none (the original logged an error for it).
do
    local BeamBeforeReveal = CollisionBeam
    local UnitHits = { Unit = true, UnitAir = true, UnitUnderwater = true }
    local VizMarker = nil
    local Has = EntityCategoryContains

    local function Origin(self)
        local ok, p = pcall(function() return self:GetPosition(0) end)
        if ok and p then return p end
        local l = self:GetLauncher()
        return l and l:GetPosition()
    end

    local function Detected(shooter, army)
        local blip = shooter:GetBlip(army)
        if not blip then return false end
        return blip:IsSeenNow(army) or blip:IsOnRadar(army) or blip:IsOnSonar(army) or blip:IsOnOmni(army)
    end

    local function ClearThread(shooter, army, x, z)
        WaitTicks(10)
        if shooter:BeenDestroyed() or shooter.Dead then return end
        if Detected(shooter, army) then return end
        FlushIntelInRect(x - 2, z - 2, x + 2, z + 2)
    end

    local function EndReveal(self)
        local r = self.ReforgedReveal
        if not r then return end
        self.ReforgedReveal = nil
        if r.marker and not r.marker:BeenDestroyed() then r.marker:Destroy() end
        if not r.known and r.shooter and not r.shooter:BeenDestroyed() then
            ForkThread(ClearThread, r.shooter, r.army, r.x, r.z)
        end
    end

    local function Reveal(self, target)
        local shooter = self:GetLauncher()
        if not shooter or shooter:BeenDestroyed() then return EndReveal(self) end
        local army = target:GetArmy()
        local own = shooter:GetArmy()
        if army == own or IsAlly(own, army) then return EndReveal(self) end
        local p = Origin(self)
        if not p then return EndReveal(self) end
        local r = self.ReforgedReveal
        if r and r.army ~= army then
            EndReveal(self)
            r = nil
        end
        if not r then
            VizMarker = VizMarker or import('/lua/sim/VizMarker.lua').VizMarker
            r = { shooter = shooter, army = army, x = p[1], z = p[3], known = shooter:GetBlip(army) ~= nil }
            r.marker = VizMarker { X = p[1], Z = p[3], Radius = 2, LifeTime = -1, Army = army, Omni = false,
                                   Radar = false, Vision = true, WaterVision = true }
            self.ReforgedReveal = r
        elseif (r.x - p[1]) * (r.x - p[1]) + (r.z - p[3]) * (r.z - p[3]) > 0.25 then
            r.x, r.z = p[1], p[3]
            if r.marker and not r.marker:BeenDestroyed() then Warp(r.marker, Vector(p[1], 0, p[3])) end
        end
    end

    -- the beam's damage with its weapon's damage modifiers (as DoDamage reckons it)
    local function Amount(self, damageData)
        local damage = damageData.DamageAmount or 0
        local w = self.Weapon
        for _, v in (w and w.DamageModifiers) or {} do damage = damage * v end
        return damage
    end

    CollisionBeam = Class(BeamBeforeReveal) {
        OnImpact = function(self, impactType, targetEntity)
            if UnitHits[impactType] and targetEntity and IsUnit(targetEntity) and not targetEntity:BeenDestroyed() then
                Reveal(self, targetEntity)
            elseif self.ReforgedReveal then
                EndReveal(self)
            end
            return BeamBeforeReveal.OnImpact(self, impactType, targetEntity)
        end,

        DoDamage = function(self, instigator, damageData, targetEntity)
            local damage = Amount(self, damageData)
            if damage <= 0 then return end
            BeamBeforeReveal.DoDamage(self, instigator, damageData, targetEntity)
            if instigator and targetEntity and (damageData.DamageRadius or 0) > 0 and not IsUnit(targetEntity)
                and not targetEntity:BeenDestroyed() and Has(categories.MISSILE, targetEntity) then
                Damage(instigator, self:GetPosition(), targetEntity, damage, damageData.DamageType or 'Normal')
            end
        end,

        OnDisable = function(self)
            EndReveal(self)
            return BeamBeforeReveal.OnDisable(self)
        end,

        OnDestroy = function(self)
            EndReveal(self)
            return BeamBeforeReveal.OnDestroy(self)
        end,
    }
end
