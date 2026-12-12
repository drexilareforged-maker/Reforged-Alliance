-- [reforged-weapons] (2026-12-11, builder tgt) Sinking, strategic shots against aircraft, and trees knocked over by
-- crashes and death blasts (clean-room sim.md F-sim-369, 371, 373), a Reforged hook (package "falling": joined to the
-- end of /lua/sim/Unit.lua, only in a Reforged game). The aircraft's fall and crash are the package's
-- /lua/defaultunits.lua; the hidden shells are in its /lua/sim/Projectile.lua; the blueprint marks are
-- data/fixes-stock/rules/62-falling.lua.
--
-- F-sim-373 Every unit that is not a STRUCTURE and dies on the Water or Sub layer sinks (an aircraft that crashes into
--   the water too: the package's defaultunits.lua marks it):
--   - a NAVAL unit with a death animation, more than half built: the animation plays, and once the watched bone
--     (blueprint Display.ReforgedSinkBone, the root bone when missing) is within 0.2 of the sea floor the wreck is
--     made there and the unit removed; should the animation end first, the unit sinks on as below;
--   - a NAVAL unit with a death animation, half built or less: removed at once, no wreck;
--   - every other one: a hidden sinker shell carries it. After 4 x clamp((SizeX + SizeZ) / 2, 2, 7) ticks afloat the
--     shell sinks at 0.05 +- 0.02 (random) per second squared; when it reaches the ground (or after a time-out,
--     off the map: the time the fall would take plus 10 s) the wreck is made there and the unit removed. A unit
--     already at or below the sea floor is removed at once.
--   The wreck: none if overkilled (ratio over 1), under half built, or an unfinished EXPERIMENTAL or STRUCTURE (the
--   blueprint's WreckageLayers are not asked); worth what a wreck on the sea floor is worth (the balance's x 0.6);
--   placed where the unit sank, never under the ground. No "Destroyed" sound, no 5 s wait. A NAVAL unit that does
--   not sink plays no death animation, except an animation its own script chose for a death on land (the
--   blueprint's LandAnimationDeath: the Salem's land death).
-- F-sim-369/373 A unit's death weapon blast (DeathWeaponDamageThread) and an aircraft's crash knock over the trees in
--   their radius (ReforgedKnockTrees below: tree groups break up, then every standing tree falls away from the blast).
-- F-sim-371 A shell with REFORGEDKILLSAIR (strategic missiles and their interceptors) that touches a live aircraft
--   (AIR) that is not EXPERIMENTAL kills it (the shell's launcher the killer) and flies on; one that touches a falling
--   (dead) SATELLITE removes it and flies on. "Touches" is what the collide package says a shell meets: one of an
--   army allied to the aircraft passes it. A shell with REFORGEDSTRATEGICBOMB passes the units with
--   REFORGEDAIRSUPERIORITY. A shell with ReforgedPassesUnits (the package's hidden shells) passes every unit.
do
    local UnitBeforeFalling = Unit
    local Has = EntityCategoryContains
    local STRUCTURE = categories.STRUCTURE
    local NAVAL = categories.NAVAL
    local EXPERIMENTAL = categories.EXPERIMENTAL
    local AIR = categories.AIR
    local SATELLITE = categories.SATELLITE
    local KILLSAIR = categories.REFORGEDKILLSAIR
    local STRATEGICBOMB = categories.REFORGEDSTRATEGICBOMB
    local AIRSUPERIORITY = categories.REFORGEDAIRSUPERIORITY
    local SINKER = '/projectiles/reforgedsinker01/reforgedsinker01_proj.bp'

    local function Friends(a, b) return a == b or IsAlly(a, b) end
    -- (the package's own categories: the rules give them; none given, nothing has them)
    local function In(cat, e) return cat ~= nil and Has(cat, e) end

    -- Knocks over the trees within r of pos (planar): tree groups break up into trees first, then every standing tree
    -- falls, away from pos ('Force', as a blast's knock-down does; no unit, wreck or shield is touched).
    function ReforgedKnockTrees(instigator, pos, r)
        if not pos or not r or r <= 0 then return end
        local x, z = pos[1], pos[3]
        local function Near(e)
            local p = e:GetPosition()
            local dx, dz = p[1] - x, p[3] - z
            return dx * dx + dz * dz <= r * r, dx, dz
        end
        for _, e in pairs(GetReclaimablesInRect(x - r, z - r, x + r, z + r) or {}) do
            if not IsUnit(e) and e.Breakup and not e:BeenDestroyed() and Near(e) then
                e:Breakup()
            end
        end
        for _, e in pairs(GetReclaimablesInRect(x - r, z - r, x + r, z + r) or {}) do
            if not IsUnit(e) and e.FallingState and not e:BeenDestroyed() then
                local near, dx, dz = Near(e)
                if near then
                    local l = math.sqrt(dx * dx + dz * dz)
                    if l > 0.001 then dx, dz = dx / l, dz / l else dx, dz = 1, 0 end
                    e:OnDamage(instigator, 1, { dx, 0, dz }, 'Force')
                end
            end
        end
    end

    Unit = Class(UnitBeforeFalling) {
        OnCollisionCheck = function(self, other, firingWeapon)
            if other.ReforgedPassesUnits then return false end
            if In(KILLSAIR, other) then
                if self.Dead then
                    if Has(SATELLITE, self) then
                        if not self:BeenDestroyed() and not Friends(self:GetArmy(), other:GetArmy()) then
                            self:Destroy()
                        end
                        return false
                    end
                elseif Has(AIR, self) and not Has(EXPERIMENTAL, self) then
                    if UnitBeforeFalling.OnCollisionCheck(self, other, firingWeapon) then
                        local by = other:GetLauncher()
                        if by and by:BeenDestroyed() then by = nil end
                        self:Kill(by, 'Normal', 0)
                    end
                    return false
                end
            end
            if In(STRATEGICBOMB, other) and In(AIRSUPERIORITY, self) then return false end
            return UnitBeforeFalling.OnCollisionCheck(self, other, firingWeapon)
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            if not self.ReforgedFalling and not self.ReforgedSink then
                local layer = self:GetCurrentLayer()
                local display = self:GetBlueprint().Display or {}
                local anim = display.AnimationDeath
                local naval = Has(NAVAL, self)
                if (layer == 'Water' or layer == 'Sub') and not Has(STRUCTURE, self) then
                    if naval and anim then
                        if self:GetFractionComplete() > 0.5 then
                            self.ReforgedSink = 'anim'
                        else
                            self.ReforgedSink = 'gone'
                            self.PlayDeathAnimation = false
                        end
                    else
                        self.ReforgedSink = 'sinker'
                    end
                elseif naval and anim and anim ~= display.LandAnimationDeath then
                    self.PlayDeathAnimation = false
                end
            end
            return UnitBeforeFalling.OnKilled(self, instigator, type, overkillRatio)
        end,

        DeathThread = function(self, overkillRatio, instigator)
            if self.ReforgedSink then return self:ReforgedSinkThread(overkillRatio) end
            return UnitBeforeFalling.DeathThread(self, overkillRatio, instigator)
        end,

        DeathWeaponDamageThread = function(self, damageRadius, damage, damageType, damageFriendly)
            UnitBeforeFalling.DeathWeaponDamageThread(self, damageRadius, damage, damageType, damageFriendly)
            if not self:BeenDestroyed() then ReforgedKnockTrees(self, self:GetPosition(), damageRadius or 1) end
        end,

        -- (the watched bone; a name the unit lacks: the root)
        ReforgedSinkBone = function(self)
            local bone = (self:GetBlueprint().Display or {}).ReforgedSinkBone or 0
            if type(bone) == 'string' and not self:IsValidBone(bone) then bone = 0 end
            return bone
        end,

        -- true when the watched bone is within 0.2 of the ground under it (or below it)
        ReforgedOnSeaFloor = function(self)
            local p = self:GetPosition(self:ReforgedSinkBone())
            return p[2] - GetTerrainHeight(p[1], p[3]) <= 0.2
        end,

        ReforgedSinkThread = function(self, overkillRatio)
            -- (the death animation's thread, forked before this one, has set DeathAnimManip by the next tick)
            WaitTicks(1)
            self:DestroyAllDamageEffects()
            if self.PlayDestructionEffects then self:CreateDestructionEffects(self, overkillRatio) end
            if self.ReforgedSink == 'gone' then
                self:Destroy()
                return
            end
            local anim = self.ReforgedSink == 'anim' and self.DeathAnimManip
            if anim then
                local ended = false
                self:ForkThread(function()
                    WaitFor(anim)
                    ended = true
                end)
                while not ended do
                    if self:ReforgedOnSeaFloor() then return self:ReforgedSunk(overkillRatio) end
                    WaitTicks(1)
                end
            end
            if self:ReforgedOnSeaFloor() then return self:ReforgedSunk(overkillRatio) end
            -- (a copy: the entity's own position vector changes with every later GetPosition)
            local p = self:GetPosition()
            local pos = Vector(p[1], p[2], p[3])
            local s = self:CreateProjectile(SINKER, 0, 0, 0, 0, -1, 0)
            s.ReforgedUnit = self
            self.ReforgedSinker = s
            self.Trash:Add(s)
            Warp(s, pos, self:GetOrientation())
            if self:IsUnitState('Attached') then self:DetachFrom(true) end
            self:AttachBoneTo(-2, s, -1)
            local bp = self:GetBlueprint()
            local size = math.max(2, math.min(7, ((bp.SizeX or 1) + (bp.SizeZ or 1)) / 2))
            WaitTicks(math.floor(4 * size + 0.5))
            local a = 0.05 + Random() * 0.04 - 0.02
            if not s:BeenDestroyed() then s:SetBallisticAcceleration(-a) end
            local depth = math.max(0, pos[2] - GetTerrainHeight(pos[1], pos[3]))
            local limit = math.sqrt(2 * depth / (0.01 * a)) + 100
            local t = 0
            while t < limit and not s:BeenDestroyed() and not s.ReforgedLanded and not self:ReforgedOnSeaFloor() do
                WaitTicks(1)
                t = t + 1
            end
            return self:ReforgedSunk(overkillRatio)
        end,

        -- the sunk unit: its wreck where it lies, then it and its sinker are removed
        ReforgedSunk = function(self, overkillRatio)
            if self.ReforgedSunkDone or self:BeenDestroyed() then return end
            self.ReforgedSunkDone = true
            local spot = self:GetPosition(self:ReforgedSinkBone())
            if self.DeathAnimManip then
                -- (the wreck takes the unit's pose; the animation's offset of the hull is where it already lies)
                self.DeathAnimManip:Destroy()
                self.DeathAnimManip = nil
            end
            self:ReforgedWreckHere(overkillRatio, spot)
            local s = self.ReforgedSinker
            self.ReforgedSinker = nil
            self:Destroy()
            if s and not s:BeenDestroyed() then s:Destroy() end
        end,

        -- A wreck at spot (the unit's position when nil), valued as one on the sea floor, never under the ground.
        ReforgedWreckHere = function(self, overkillRatio, spot)
            if overkillRatio and overkillRatio > 1 then return end
            local done = self:GetFractionComplete()
            if done < 0.5 then return end
            if done < 1 and (Has(EXPERIMENTAL, self) or Has(STRUCTURE, self)) then return end
            self.GetCurrentLayer = function() return 'Seabed' end
            local prop = self:CreateWreckageProp(overkillRatio)
            self.GetCurrentLayer = nil
            if not prop then return end
            local p = spot or self:GetPosition()
            local ground = GetTerrainHeight(p[1], p[3]) + GetTerrainTypeOffset(p[1], p[3])
            Warp(prop, Vector(p[1], math.max(p[2], ground), p[3]))
            return prop
        end,
    }
end
