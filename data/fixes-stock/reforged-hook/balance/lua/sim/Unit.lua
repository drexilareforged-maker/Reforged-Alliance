-- [reforged-rules] (2026-12-11, builder bal) The Reforged balance's rules for units, a Reforged hook (package "balance":
-- the engine joins it to the end of /lua/sim/Unit.lua only in a Reforged game). Written from the clean-room notes
-- (the project's clean-room balance notes, balance.md, rules 3.1, 3.3, 3.4, 3.7 and 3.11). Unit becomes a class of its own made from the
-- game's, as the engine's fix files do it, so every unit class made from this module's Unit afterwards has it.
--
--   veterancy (3.3): by the mass of what a unit helped to kill, not by kill counts;
--   wrecks (3.4): the value from the whole cost (upgrades too) times a tech share, less on water, slower to reclaim,
--     and none from a unit under half built (an experimental or a structure: none unless finished);
--   transports (3.7): slower by what they carry;
--   overcharge (3.1): a structure takes exactly 800 of it and a commander exactly 400 (the shell's own damage is the
--     weapon's, /lua/sim/defaultweapons.lua's hook);
--   teleport (3.11): the commanders and the support commanders that teleport pay by distance (d, in 3D, from where
--     the unit stands when the jump starts): energy = flat + 0.5 x d^2.1, at most 2,500,000, and time = delay +
--     0.00001 x d^2.1 s, at most 50 s; other units pay as the original, a delay of theirs added to the time with the
--     energy scaled up as much; and the arrival deals 100 damage within 4, to friends too (not to the teleporter).
-- A unit's own values are in its blueprint's Reforged table (the balance data): VetMassMult, NoVeterancy,
-- VetMassLevels, VetHeal, TransportSpeedReduction, TeleportByDistance, TeleportDelay, TeleportFlatEnergy.
do
    local UnitBeforeBalance = Unit

    local function Has(cat, unit) return EntityCategoryContains(cat, unit) end

    -- The mass and energy of a unit with the upgrades it carries. (A ready-fitted support commander's build cost
    -- holds the upgrades it comes with, bp.ReforgedPreset.Enhancements: those are not counted twice)
    local function TotalCost(unit)
        local bp = unit:GetBlueprint()
        local mass = bp.Economy.BuildCostMass or 0
        local energy = bp.Economy.BuildCostEnergy or 0
        local paid = {}
        if type(bp.ReforgedPreset) == 'table' and type(bp.ReforgedPreset.Enhancements) == 'table' then
            for _, name in ipairs(bp.ReforgedPreset.Enhancements) do paid[name] = true end
        end
        local have = import('/lua/enhancementcommon.lua').GetEnhancements(unit:GetEntityId())
        if have and bp.Enhancements then
            for _, name in pairs(have) do
                local e = bp.Enhancements[name]
                if type(e) == 'table' and not paid[name] then
                    mass = mass + (e.BuildCostMass or 0)
                    energy = energy + (e.BuildCostEnergy or 0)
                end
            end
        end
        return mass, energy
    end

    ------------------------------------------------------------------------------------------------------------------
    -- Veterancy (3.3)

    local VetRegen = {   -- regen per level, by row
        T1 = { 1, 2, 3, 4, 5 },
        T2 = { 3, 6, 9, 12, 15 },
        T3 = { 6, 12, 18, 24, 30 },
        SCU = { 9, 18, 27, 36, 45 },
        EXP = { 25, 50, 75, 100, 125 },
    }
    local ShipRow = { T1 = 'T2', T2 = 'T3', T3 = 'SCU' }

    -- The unit's kind: its regen row and its default mass multiplier.
    local function VetKind(unit)
        if Has(categories.COMMAND, unit) then return 'T3', 2 end
        if Has(categories.SUBCOMMANDER, unit) then return 'SCU', 2 end
        if Has(categories.EXPERIMENTAL, unit) then return 'EXP', 2 end
        local row, mult = nil, 2
        if Has(categories.TECH1, unit) then row, mult = 'T1', 2
        elseif Has(categories.TECH2, unit) then row, mult = 'T2', 1.5
        elseif Has(categories.TECH3, unit) then row, mult = 'T3', 1.25
        else return 'T1', 2 end
        if Has(categories.NAVAL, unit) and Has(categories.MOBILE, unit) then row = ShipRow[row] end
        return row, mult
    end

    -- Whether a weapon can kill: death blasts, crash damage and the like do not count.
    local function RealWeapon(w)
        local label = w.Label or ''
        if label == 'DeathWeapon' or label == 'DeathImpact' or string.find(label, 'Death', 1, true) then return false end
        if w.WeaponCategory == 'Death' or w.WeaponCategory == 'Teleport' then return false end
        if w.DummyWeapon then return false end
        return true
    end

    -- The cumulative mass thresholds of levels 1 to 5, or nil when the unit never gains veterancy.
    local function VetThresholds(unit)
        local bp = unit:GetBlueprint()
        local own = bp.Reforged or {}
        if own.NoVeterancy then return nil end
        local armed = false
        for _, w in pairs(bp.Weapon or {}) do
            if RealWeapon(w) then armed = true break end
        end
        if not armed then return nil end
        local t = {}
        if type(own.VetMassLevels) == 'table' then
            local sum = 0
            for i = 1, 5 do
                sum = sum + (own.VetMassLevels[i] or own.VetMassLevels[table.getn(own.VetMassLevels)] or 0)
                t[i] = sum
            end
        else
            local _, mult = VetKind(unit)
            mult = own.VetMassMult or mult
            local mass = bp.Economy.BuildCostMass or 0
            for i = 1, 5 do t[i] = i * mult * mass end
        end
        return t
    end

    local function VetBuff(name, btype, affects)
        if not Buffs[name] then
            BuffBlueprint {
                Name = name,
                DisplayName = name,
                BuffType = btype,
                Stacks = 'REPLACE',
                Duration = -1,
                Affects = affects,
            }
        end
        return name
    end

    -- The weapon classes of the weapons rules/11-added-weapons.lua gives units whose scripts have none for them: the
    -- tactical missile defence the Aeon and Seraphim carriers get is the same faction's cruiser's weapon (flare
    -- effect and all), so it takes that weapon's class.
    local MissileDefenseClass = {
        uas0303 = { '/lua/aeonweapons.lua', 'AAMWillOWisp' },
        xss0303 = { '/lua/seraphimweapons.lua', 'SAMElectrumMissileDefense' },
    }

    Unit = Class(UnitBeforeBalance) {

        GetWeaponClass = function(self, label)
            if label == 'AntiMissile' and not (self.Weapons and self.Weapons[label]) then
                local c = MissileDefenseClass[self:GetBlueprint().BlueprintId]
                if c then return import(c[1])[c[2]] end
            end
            return UnitBeforeBalance.GetWeaponClass(self, label)
        end,

        -- The original's level up by kill counts is not used.
        OnKilledUnit = function(self, unitKilled)
        end,

        CheckVeteranLevel = function(self)
        end,

        -- A level: max health 1.1 to 1.5 of the base (not filled), a one-time heal, regen by kind.
        SetVeteranLevel = function(self, level)
            if level < 1 then return end
            if level > 5 then level = 5 end
            self.VeteranLevel = level
            local bp = self:GetBlueprint()
            local own = bp.Reforged or {}
            local base = bp.Defense.MaxHealth or 1
            Buff.ApplyBuff(self, VetBuff('ReforgedVetHealth' .. level, 'VETERANCYHEALTH',
                { MaxHealth = { Add = 0, Mult = 1 + 0.1 * level, DoNoFill = true } }))
            local row = VetKind(self)
            Buff.ApplyBuff(self, VetBuff('ReforgedVetRegen' .. row .. level, 'VETERANCYREGEN',
                { Regen = { Add = VetRegen[row][level], Mult = 1 } }))
            local heal = 0.1
            if type(own.VetHeal) == 'table' then heal = own.VetHeal[level] or heal end
            self:AdjustHealth(self, heal * base)
            self:GetAIBrain():OnBrainUnitVeterancyLevel(self, level)
            self:DoUnitCallbacks('OnVeteran')
        end,

        -- Mass credited for a kill. Below level 5 a credit is at most one level's width, so one kill gives at most
        -- one level.
        ReforgedAddVetMass = function(self, mass)
            if mass <= 0 or self:BeenDestroyed() or self:IsDead() then return end
            if self.ReforgedVetLevels == nil then self.ReforgedVetLevels = VetThresholds(self) or false end
            local t = self.ReforgedVetLevels
            if not t then return end
            local level = self.VeteranLevel or 0
            local have = self.ReforgedVetMass or 0
            if level < 5 then
                local width = t[level + 1] - (level > 0 and t[level] or 0)
                if mass > width then mass = width end
            end
            have = have + mass
            self.ReforgedVetMass = have
            if level < 5 and have >= t[level + 1] then
                self:SetVeteranLevel(level + 1)
            end
        end,

        -- The damage each enemy unit dealt, for the credit when this unit dies.
        DoTakeDamage = function(self, instigator, amount, vector, damageType)
            if damageType == 'Overcharge' then
                if Has(categories.COMMAND, self) then
                    amount = 400
                elseif Has(categories.STRUCTURE, self) then
                    amount = 800
                end
            end
            if amount > 0 and instigator and IsUnit(instigator) and IsEnemy(self:GetArmy(), instigator:GetArmy()) then
                local dealt = math.min(amount, self:GetHealth())
                if dealt > 0 then
                    local rec = self.ReforgedDamagers
                    if not rec then
                        rec = {}
                        self.ReforgedDamagers = rec
                    end
                    local id = instigator:GetEntityId()
                    local r = rec[id]
                    if r then
                        r.amount = r.amount + dealt
                    else
                        rec[id] = { unit = instigator, amount = dealt }
                    end
                    self.ReforgedDamageTotal = (self.ReforgedDamageTotal or 0) + dealt
                end
            end
            return UnitBeforeBalance.DoTakeDamage(self, instigator, amount, vector, damageType)
        end,

        -- Worth = fraction built x whole mass cost, shared by the damage each living enemy unit dealt.
        ReforgedShareVeterancy = function(self)
            if self.ReforgedVetShared then return end
            self.ReforgedVetShared = true
            local rec, total = self.ReforgedDamagers, self.ReforgedDamageTotal or 0
            if not rec or total <= 0 then return end
            local mass = TotalCost(self)
            local worth = self:GetFractionComplete() * mass
            if worth <= 0 then return end
            local ids = {}
            for id in pairs(rec) do table.insert(ids, id) end
            table.sort(ids)
            for _, id in ipairs(ids) do
                local r = rec[id]
                local u = r.unit
                if u and not u:BeenDestroyed() and not u:IsDead() and u.ReforgedAddVetMass then
                    u:ReforgedAddVetMass(worth * r.amount / total)
                end
            end
            self.ReforgedDamagers = nil
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            self:ReforgedShareVeterancy()
            return UnitBeforeBalance.OnKilled(self, instigator, type, overkillRatio)
        end,

        --------------------------------------------------------------------------------------------------------------
        -- Wrecks (3.4)

        CreateWreckage = function(self, overkillRatio)
            local fraction = self:GetFractionComplete()
            if fraction < 0.5 then return end
            if fraction < 1 and (Has(categories.EXPERIMENTAL, self) or Has(categories.STRUCTURE, self)) then return end
            return UnitBeforeBalance.CreateWreckage(self, overkillRatio)
        end,

        CreateWreckageProp = function(self, overkillRatio)
            local prop = UnitBeforeBalance.CreateWreckageProp(self, overkillRatio)
            if not prop then return prop end
            local bp = self:GetBlueprint()
            local tech = 1
            if Has(categories.COMMAND, self) or Has(categories.SUBCOMMANDER, self) then tech = 0.9
            elseif Has(categories.EXPERIMENTAL, self) then tech = 0.6
            elseif Has(categories.TECH3, self) then tech = 0.7
            elseif Has(categories.TECH2, self) then tech = 0.8
            elseif Has(categories.TECH1, self) then tech = 0.9 end
            local layer = self:GetCurrentLayer()
            if layer == 'Water' or layer == 'Sub' or layer == 'Seabed' then tech = tech * 0.6 end
            local m, e = TotalCost(self)
            local mass = m * (bp.Wreckage.MassMult or 0) * tech
            local energy = e * (bp.Wreckage.EnergyMult or 0) * tech
            local time = (bp.Wreckage.ReclaimTimeMultiplier or 1) * 2
            prop:SetMaxReclaimValues(time, time, mass, energy)
            local fraction = self:GetFractionComplete()
            local ok = overkillRatio or 1
            prop:SetReclaimValues(time - time * ok, time - time * ok, (mass - mass * ok) * fraction,
                (energy - energy * ok) * fraction)
            return prop
        end,

        --------------------------------------------------------------------------------------------------------------
        -- Transport speed with cargo (3.7)

        ReforgedCargoSpeed = function(self, leaving)
            local top = self:GetBlueprint().Air.MaxAirspeed
            if not top or top <= 0 then return end
            local sum = 0
            for _, u in pairs(self:GetCargo() or {}) do
                if u ~= leaving and not u:BeenDestroyed() then
                    local own = u:GetBlueprint().Reforged
                    local take = own and own.TransportSpeedReduction
                    if not take then
                        if Has(categories.COMMAND + categories.SUBCOMMANDER + categories.EXPERIMENTAL
                               + categories.NAVAL + categories.STRUCTURE, u) then take = 1
                        elseif Has(categories.TECH3, u) then take = 0.6
                        elseif Has(categories.TECH2, u) then take = 0.3
                        else take = 0.15 end
                    end
                    sum = sum + take
                end
            end
            local mult = (top - sum) / top
            if mult < 0.3 then mult = 0.3 end
            self:SetSpeedMult(mult)
        end,

        OnTransportAttach = function(self, attachBone, unit)
            UnitBeforeBalance.OnTransportAttach(self, attachBone, unit)
            self:ReforgedCargoSpeed()
        end,

        OnTransportDetach = function(self, attachBone, unit)
            UnitBeforeBalance.OnTransportDetach(self, attachBone, unit)
            self:ReforgedCargoSpeed(unit)
        end,

        -- A teleport's energy and time to `location`.
        ReforgedTeleportCost = function(self, location)
            local bp = self:GetBlueprint()
            local eco, own = bp.Economy or {}, bp.Reforged or {}
            if own.TeleportByDistance then
                local pos = self:GetPosition()
                local dx, dy, dz = location[1] - pos[1], location[2] - pos[2], location[3] - pos[3]
                local p = math.pow(math.sqrt(dx * dx + dy * dy + dz * dz), 2.1)
                return math.min(2500000, (own.TeleportFlatEnergy or 75000) + 0.5 * p),
                       math.min(50, (own.TeleportDelay or 0) + 0.00001 * p)
            end
            local energy = (eco.BuildCostMass or 0) * (eco.TeleportMassMod or 0.01)
                         + (eco.BuildCostEnergy or 0) * (eco.TeleportEnergyMod or 0.01)
            local time = energy * (eco.TeleportTimeMod or 0.01)
            local delay = own.TeleportDelay
            if delay and delay > 0 and time > 0 then
                energy = energy * (time + delay) / time
                time = time + delay
            end
            return energy, time
        end,

        -- The original's teleport, with the cost above and the arrival blast.
        InitiateTeleportThread = function(self, teleporter, location, orientation)
            self.UnitBeingTeleported = self
            self:SetImmobile(true)
            self:PlayUnitSound('TeleportStart')
            self:PlayUnitAmbientSound('TeleportLoop')
            local energy, time = self:ReforgedTeleportCost(location)
            self.TeleportDrain = CreateEconomyEvent(self, energy or 100, 0, time or 5, self.UpdateTeleportProgress)
            self:PlayTeleportChargeEffects()
            WaitFor(self.TeleportDrain)
            if self.TeleportDrain then
                RemoveEconomyEvent(self, self.TeleportDrain)
                self.TeleportDrain = nil
            end
            self:PlayTeleportOutEffects()
            self:CleanupTeleportChargeEffects()
            WaitSeconds(0.1)
            self:SetWorkProgress(0.0)
            Warp(self, location, orientation)
            self:PlayTeleportInEffects()
            DamageArea(self, location, 4, 100, 'Normal', true, false)
            WaitSeconds(0.1)
            self:StopUnitAmbientSound('TeleportLoop')
            self:PlayUnitSound('TeleportEnd')
            self:SetImmobile(false)
            self.UnitBeingTeleported = nil
            self.TeleportThread = nil
        end,
    }
end
