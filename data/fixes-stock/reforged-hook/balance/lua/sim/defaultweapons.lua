-- [reforged-rules] (2026-12-11, builder bal) The Reforged overcharge (clean-room balance.md rule 3.1), a Reforged hook
-- (package "balance": joined to the end of /lua/sim/defaultweapons.lua only in a Reforged game). Every faction's
-- overcharge weapon class is made from this module's DefaultProjectileWeapon after it loads, so this class of our own
-- takes its place for them (the classes this file made before, the beam weapons, are not overcharges).
--
-- An overcharge weapon (OverChargeWeapon = true):
--   - fires only while the army holds at least its EnergyRequired (7500) and drains nothing as it fires;
--   - each shell sets its damage when it lands, from the energy stored then and what it hit, and drains 6 energy per
--     point of damage at once (Reforged.Overcharge... in the weapon's blueprint: the minimum, maximum and share);
--   - a structure takes exactly 800 and a commander exactly 400 (the units' and shields' Reforged hooks).
do
    local Base = DefaultProjectileWeapon

    local PerDamage = 6          -- energy per point of damage
    local MobileRadius = 2.7     -- mobile units looked for around the impact
    local ExpRadius = 13.2       -- land experimentals looked for around the impact
    local ShieldGenerators = { ual0307 = true, uel0307 = true, xsl0307 = true }

    local function Has(cat, unit) return EntityCategoryContains(cat, unit) end

    local function Alive(u) return u and not u:BeenDestroyed() and not u:IsDead() end

    local function ShellLeaves(s)
        if s.counted then
            s.counted = false
            s.brain.ReforgedOCShells = math.max(0, (s.brain.ReforgedOCShells or 1) - 1)
        end
    end

    -- The shell's damage and drain, set just before the shell's own impact deals it.
    local function Impact(proj, targetType, target)
        local s = proj.ReforgedOC
        if not s or s.done then return end
        s.done = true
        local brain = s.brain
        local stored = brain:GetEconomyStored('ENERGY')
        local shells = math.max(1, brain.ReforgedOCShells or 1)
        local limited = s.share * stored / shells / PerDamage
        local damage = math.min(s.max, limited)
        local pos = proj:GetPosition()
        local radius = (proj.DamageData and proj.DamageData.DamageRadius) or 0

        local unitHit = target and IsUnit(target) and target or nil
        local shieldHit = targetType == 'Shield' and target or nil
        local ideal, found = 0, false
        for _, u in pairs(brain:GetUnitsAroundPoint(categories.MOBILE - categories.COMMAND, pos, MobileRadius, 'Enemy') or {}) do
            if Alive(u) then
                local h = u:GetHealth()
                if u.MyShield and u.MyShield:IsOn() then h = h + u.MyShield:GetHealth() end
                if h > ideal then ideal = h end
                found = true
            end
        end
        local exps = categories.MOBILE * categories.EXPERIMENTAL * categories.LAND
        for _, u in pairs(brain:GetUnitsAroundPoint(exps, pos, ExpRadius, 'Enemy') or {}) do
            if Alive(u) then
                local bp = u:GetBlueprint()
                local up = u:GetPosition()
                local dx, dz = up[1] - pos[1], up[3] - pos[3]
                local reach = math.min(bp.SizeX or 0, bp.SizeZ or 0) + radius
                if dx * dx + dz * dz <= reach * reach then
                    local v = u:GetHealth()
                    if Has(categories.UEF, u) and u.MyShield and u.MyShield:IsOn() then v = u.MyShield:GetMaxHealth() end
                    if v > ideal then ideal = v end
                    found = true
                end
            end
        end
        if unitHit and Has(categories.EXPERIMENTAL, unitHit) then
            if unitHit:GetHealth() > ideal then ideal = unitHit:GetHealth() end
            found = true
        end
        local mark = nil
        if shieldHit and shieldHit.Owner and IsUnit(shieldHit.Owner) then
            local owner = shieldHit.Owner
            if Has(categories.STRUCTURE, owner) then
                ideal = s.min
            else
                ideal = shieldHit:GetMaxHealth()
                if ShieldGenerators[string.lower(owner:GetUnitId())] then mark = owner end
            end
            found = true
        end
        if not found then ideal = s.min end

        local drain
        if not found and not unitHit and not shieldHit then
            damage = s.min                         -- the ground, nothing near: the minimum, the full requirement
            drain = s.required
        else
            damage = math.max(s.min, math.min(damage, ideal))
            if stored < s.required then damage = limited end
            drain = PerDamage * damage
        end
        if proj.DamageData then proj.DamageData.DamageAmount = damage end
        brain:TakeResource('ENERGY', drain)
        ShellLeaves(s)
        if mark then
            local launcher = s.unit
            ForkThread(function()
                WaitTicks(1)
                if Alive(mark) and not (mark.MyShield and mark.MyShield:IsOn() and mark.MyShield:GetHealth() > 0) then
                    mark:Kill(Alive(launcher) and launcher or nil, 'Overcharge', 0)
                end
            end)
        end
    end

    DefaultProjectileWeapon = Class(Base) {
        CanWeaponFire = function(self)
            local bp = self:GetBlueprint()
            if bp.OverChargeWeapon and (bp.EnergyRequired or 0) > 0 then
                if self.unit:GetAIBrain():GetEconomyStored('ENERGY') < bp.EnergyRequired then return false end
            end
            return Base.CanWeaponFire(self)
        end,

        CreateProjectileAtMuzzle = function(self, muzzle)
            local proj = Base.CreateProjectileAtMuzzle(self, muzzle)
            local bp = self:GetBlueprint()
            if not bp.OverChargeWeapon or not proj or proj:BeenDestroyed() then return proj end
            local own = bp.Reforged or {}
            local brain = self.unit:GetAIBrain()
            local s = {
                brain = brain, unit = self.unit, counted = true,
                min = own.OverchargeMinDamage or 1250,
                max = own.OverchargeMaxDamage or 15000,
                share = own.OverchargeEnergyShare or 0.9,
                required = bp.EnergyRequired or 7500,
            }
            brain.ReforgedOCShells = (brain.ReforgedOCShells or 0) + 1
            proj.ReforgedOC = s
            local onImpact, onDestroy = proj.OnImpact, proj.OnDestroy
            proj.OnImpact = function(p, targetType, target)
                Impact(p, targetType, target)
                return onImpact(p, targetType, target)
            end
            proj.OnDestroy = function(p)
                ShellLeaves(s)
                return onDestroy(p)
            end
            return proj
        end,
    }
end
