-- [reforged-rules] (2026-12-11, builder fact) F-sim-387 (clean-room sim.md group D), package "unit-modes": joined to
-- the end of this unit's script in a Reforged game only. The Seraphim sniper bot fires one weapon in both modes. The
-- game's own class wrapped under its own name.
--   * The mode toggle (the weapon toggle, bit 1) gives the weapon MainGun the sniper mode's numbers (the blueprint's
--     SniperGun: projectile, range, rate of fire, firing tolerance, turret turn speed, damage, spread while moving,
--     target priorities, muzzle flash) or its own back. Its reload goes on across a switch: a switch never gives a
--     shot sooner than the weapon's last shot allows. The weapon SniperGun itself never fires.
--   * In sniper mode the unit slows to Reforged.SniperSpeedMult (0.75) of its speed after each shot, at once, for one
--     reload of that shot ((1 / rate of fire) s and a tick). The game's own slowed it for as long as the mode was on.
--   * Loaded into or let go from a transport, the mode goes back to normal (as the game's own did).
do
    local Base = XSL0305
    local SLandUnit = import('/lua/seraphimunits.lua').SLandUnit
    local Main = Base.Weapons.MainGun
    local Sniper = Base.Weapons.SniperGun

    local function WeaponBp(unit, label)
        for _, w in unit:GetBlueprint().Weapon or {} do
            if w.Label == label then return w end
        end
        return nil
    end

    local weapons = {}
    for k, v in Base.Weapons do weapons[k] = v end

    weapons.MainGun = Class(Main) {
        -- (the mode's numbers: ReforgedSniper, the SniperGun blueprint, while sniper mode is on)
        GetDamageTable = function(self)
            local t = Main.GetDamageTable(self)
            local s = self.ReforgedSniper
            if s then
                t.DamageAmount = (s.Damage or 0) + (self.DamageMod or 0)
                t.DamageRadius = (s.DamageRadius or 0) + (self.DamageRadiusMod or 0)
                t.DamageType = s.DamageType or t.DamageType
                t.DoTTime = s.DoTTime
                t.DoTPulses = s.DoTPulses
            end
            return t
        end,

        ReforgedSpread = function(self)
            local bp = self.ReforgedSniper or self:GetBlueprint()
            if self.ReforgedMoving and bp.FiringRandomnessWhileMoving then
                self:SetFiringRandomness(bp.FiringRandomnessWhileMoving)
            else
                self:SetFiringRandomness(bp.FiringRandomness or 0)
            end
        end,

        OnMotionHorzEventChange = function(self, new, old)
            Main.OnMotionHorzEventChange(self, new, old)
            self.ReforgedMoving = new ~= 'Stopped'
            self:ReforgedSpread()
        end,

        CreateProjectileAtMuzzle = function(self, muzzle)
            local proj = Main.CreateProjectileAtMuzzle(self, muzzle)
            local s = self.ReforgedSniper
            if s and not self.unit.Dead then self.unit:ReforgedSlowAfterShot(s) end
            return proj
        end,
    }

    weapons.SniperGun = Class(Sniper) {
        SetWeaponEnabled = function(self, enable)
            return Sniper.SetWeaponEnabled(self, false)
        end,
    }

    XSL0305 = Class(Base) {
        Weapons = weapons,

        OnScriptBitSet = function(self, bit)
            if bit ~= 1 then return Base.OnScriptBitSet(self, bit) end
            SLandUnit.OnScriptBitSet(self, bit)
            self:ReforgedMode(true)
        end,

        OnScriptBitClear = function(self, bit)
            if bit ~= 1 then return Base.OnScriptBitClear(self, bit) end
            SLandUnit.OnScriptBitClear(self, bit)
            self:ReforgedMode(false)
        end,

        ReforgedMode = function(self, sniper)
            local w = self:GetWeaponByLabel('MainGun')
            local bp = sniper and WeaponBp(self, 'SniperGun') or WeaponBp(self, 'MainGun')
            if not w or not bp then return end
            w.ReforgedSniper = sniper and bp or nil
            w.FxMuzzleFlash = sniper and Sniper.FxMuzzleFlash or nil  -- (nil: the class's own)
            if bp.ProjectileId then w:ChangeProjectileBlueprint(bp.ProjectileId) end
            if bp.MaxRadius then w:ChangeMaxRadius(bp.MaxRadius) end
            if bp.RateOfFire then w:ChangeRateOfFire(bp.RateOfFire) end
            w:ChangeFiringTolerance(bp.FiringTolerance or 0)
            if bp.TurretYawSpeed then w:SetTurretYawSpeed(bp.TurretYawSpeed) end
            if bp.TargetPriorities then w:SetWeaponPriorities(bp.TargetPriorities) end
            w:ReforgedSpread()
        end,

        ReforgedSlowAfterShot = function(self, wbp)
            local own = self:GetBlueprint().Reforged
            local mult = own and own.SniperSpeedMult or 0.75
            local token = (self.ReforgedSlowToken or 0) + 1
            self.ReforgedSlowToken = token
            self.ReforgedSlowed = true
            self:SetSpeedMult(mult)
            self:ForkThread(function(u)
                WaitSeconds(1 / (wbp.RateOfFire or 1))
                WaitTicks(1)
                if u.ReforgedSlowToken == token and not u.Dead then
                    u.ReforgedSlowed = nil
                    u:SetSpeedMult(1)
                end
            end)
        end,
    }
    TypeClass = XSL0305
end
