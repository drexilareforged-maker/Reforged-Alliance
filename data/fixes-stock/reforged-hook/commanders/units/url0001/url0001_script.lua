-- [cmd] Reforged Cybran commander (ours, 2026-12-11; task Q3-sim area "Commanders", built from the plain-words
-- descriptions in the clean-room notes sim.md F-sim-208 and F-sim-209). A Reforged hook (package "commanders"), joined
-- to the end of the game's own /units/URL0001/URL0001_script.lua in a Reforged game only. The Back slot's chain of three
-- (the new middle step and the changed rows are rules/40-commanders.lua's):
--   1. Personal Stealth Generator (StealthGenerator): radar and sonar stealth, now with a stealth switch
--      (RULEUTC_StealthToggle; the game's own gave the cloak switch), and its NewHealth as more health;
--   2. Nano-Repair System (NanoRepairSystem, new; needs the stealth generator): its NewHealth as more health and its
--      NewRegenRate as more regeneration; stealth and its switch stay;
--   3. Personal Cloaking Generator (CloakingGenerator; now needs the nano-repair step): the stealth switch makes way
--      for the cloak switch, cloak on, and the game's own health bonus (its NewHealth).
-- The bonuses add up: a commander with all three has every one. Taking off a step takes off the steps below it too
-- (the rows' RemoveEnhancements): the switches, the stealth and cloak, and every bonus go with them. A step's state
-- is set from what the slot holds after the game's own handling, so any order of fitting and removing ends alike.
-- Also (F-sim-209, the torpedo part): the torpedo launcher's sonar takes its NewSonarRadius; taken off, the
-- blueprint's sonar radius again.
do
    local Before = URL0001
    local BuffModule = import('/lua/sim/Buff.lua')
    local STEALTH_BIT = 5   -- RULEUTC_StealthToggle
    local CLOAK_BIT = 8     -- RULEUTC_CloakToggle
    -- the chain's step by what the Back slot holds
    local Level = { StealthGenerator = 1, NanoRepairSystem = 2, CloakingGenerator = 3 }
    local Chain = {
        StealthGenerator = true, StealthGeneratorRemove = true, NanoRepairSystem = true, NanoRepairSystemRemove = true,
        CloakingGenerator = true, CloakingGeneratorRemove = true,
    }

    -- a permanent buff of `health` more max health and `regen` more regeneration, made once
    local function HealthBuff(name, health, regen)
        if not Buffs[name] then
            local affects = { MaxHealth = { Add = health or 0, Mult = 1.0 } }
            if regen and regen ~= 0 then affects.Regen = { Add = regen, Mult = 1.0 } end
            BuffBlueprint { Name = name, DisplayName = name, BuffType = string.upper(name), Stacks = 'REPLACE',
                Duration = -1, Affects = affects }
        end
        return name
    end

    local function SetBuff(unit, name, on)
        local has = BuffModule.HasBuff(unit, name)
        if on and not has then BuffModule.ApplyBuff(unit, name)
        elseif not on and has then BuffModule.RemoveBuff(unit, name) end
    end

    local function BackSlot(unit)
        local enh = SimUnitEnhancements and SimUnitEnhancements[unit:GetEntityId()]
        return enh and enh.Back
    end

    URL0001 = Class(Before) {
        OnScriptBitSet = function(self, bit)
            if bit == STEALTH_BIT then  -- (a set bit is the switch off, as the game's cloak switch)
                self:StopUnitAmbientSound('ActiveLoop')
                self:SetMaintenanceConsumptionInactive()
                self:DisableUnitIntel('RadarStealth')
                self:DisableUnitIntel('SonarStealth')
                return
            end
            return Before.OnScriptBitSet(self, bit)
        end,

        OnScriptBitClear = function(self, bit)
            if bit == STEALTH_BIT then
                self:PlayUnitAmbientSound('ActiveLoop')
                self:SetMaintenanceConsumptionActive()
                self:EnableUnitIntel('RadarStealth')
                self:EnableUnitIntel('SonarStealth')
                return
            end
            return Before.OnScriptBitClear(self, bit)
        end,

        -- the chain's state from the step the slot holds
        ReforgedBackChain = function(self)
            local level = Level[BackSlot(self) or ''] or 0
            local enhs = self:GetBlueprint().Enhancements or {}
            local stealth = enhs.StealthGenerator or {}
            local repair = enhs.NanoRepairSystem or {}
            SetBuff(self, HealthBuff('ReforgedCybranStealthHealth', stealth.NewHealth, 0), level >= 1 and (stealth.NewHealth or 0) ~= 0)
            SetBuff(self, HealthBuff('ReforgedCybranNanoRepair', repair.NewHealth, repair.NewRegenRate), level >= 2)
            -- the switches: stealth's for steps 1 and 2, cloak's for step 3 (a switch is left on before it goes)
            if level ~= 1 and level ~= 2 then
                if self:GetScriptBit('RULEUTC_StealthToggle') then self:SetScriptBit('RULEUTC_StealthToggle', false) end
                self:RemoveToggleCap('RULEUTC_StealthToggle')
            end
            if level ~= 3 then
                if self:GetScriptBit('RULEUTC_CloakToggle') then self:SetScriptBit('RULEUTC_CloakToggle', false) end
                self:RemoveToggleCap('RULEUTC_CloakToggle')
            end
            if level == 1 or level == 2 then
                self:AddToggleCap('RULEUTC_StealthToggle')
                self.StealthEnh, self.CloakEnh = true, false
                self:DisableUnitIntel('Cloak')
                if not self:GetScriptBit('RULEUTC_StealthToggle') then
                    self:EnableUnitIntel('RadarStealth')
                    self:EnableUnitIntel('SonarStealth')
                end
            elseif level == 3 then
                self:AddToggleCap('RULEUTC_CloakToggle')
                self.StealthEnh, self.CloakEnh = false, true
                self:EnableUnitIntel('Cloak')
                self:EnableUnitIntel('RadarStealth')
                self:EnableUnitIntel('SonarStealth')
            else
                self.StealthEnh, self.CloakEnh = false, false
                self:DisableUnitIntel('Cloak')
                self:DisableUnitIntel('RadarStealth')
                self:DisableUnitIntel('SonarStealth')
                self:SetMaintenanceConsumptionInactive()
                if BuffModule.HasBuff(self, 'CybranACUCloakBonus') then BuffModule.RemoveBuff(self, 'CybranACUCloakBonus') end
            end
            self.ReforgedBackLevel = level
        end,

        CreateEnhancement = function(self, enh)
            Before.CreateEnhancement(self, enh)
            if Chain[enh] then
                self:ReforgedBackChain()
            elseif enh == 'NaniteTorpedoTube' then
                local r = (self:GetBlueprint().Enhancements[enh] or {}).NewSonarRadius
                if r then self:SetIntelRadius('Sonar', r) end
            elseif enh == 'NaniteTorpedoTubeRemove' then
                local r = (self:GetBlueprint().Intel or {}).SonarRadius
                if r then self:SetIntelRadius('Sonar', r) end
            end
        end,
    }
    TypeClass = URL0001
end

-- [cmd] (2026-12-11, F-sim-204) The start of the game: the warp-in keeps the game's own look and timings (hidden and
-- busy for 2.1 s, then the phase mesh for 6 s) but takes orders from the first beat (they run once the commander
-- shows), and the army's starting resources come 1 beat after the commander is made.
do
    local BeforeWarp = URL0001
    URL0001 = Class(BeforeWarp) {
        PlayCommanderWarpInEffect = function(self)
            BeforeWarp.PlayCommanderWarpInEffect(self)
            self:SetBlockCommandQueue(false)
            self.ReforgedWarpUnblocked = true
        end,

        GiveInitialResources = function(self)
            WaitTicks(1)
            if self.Dead then return end
            local bp = self:GetBlueprint()
            local brain = self:GetAIBrain()
            brain:GiveResource('Energy', bp.Economy.StorageEnergy)
            brain:GiveResource('Mass', bp.Economy.StorageMass)
        end,
    }
    TypeClass = URL0001
end

-- [cmd] (2026-12-11, F-sim-209) The microwave laser stays off while the commander rides in a transport (looked at
-- every 4 beats); out of it, it is on again if its enhancement still has it on and no work holds it (our hook of
-- /lua/sim/Unit.lua).
do
    local BeforeLaser = URL0001
    local function LaserThread(self)
        while not self.Dead do
            local carried = self:IsUnitState('Attached') and true or false
            if carried ~= (self.ReforgedLaserCarried or false) then
                self.ReforgedLaserCarried = carried
                local wanted = self.ReforgedUpgradeWeapons and self.ReforgedUpgradeWeapons.MLG
                local w = self:GetWeaponByLabel('MLG')
                if w and wanted and not (carried == false and self.ReforgedWeaponsHeld) then
                    if carried then w:OnLostTarget() end
                    w:SetWeaponEnabled(not carried)
                    w:AimManipulatorSetEnabled(not carried)
                end
            end
            WaitTicks(4)
        end
    end
    URL0001 = Class(BeforeLaser) {
        OnStopBeingBuilt = function(self, builder, layer)
            local result = BeforeLaser.OnStopBeingBuilt(self, builder, layer)
            if not self.Dead and not self.ReforgedLaserThread then self.ReforgedLaserThread = self:ForkThread(LaserThread) end
            return result
        end,
    }
    TypeClass = URL0001
end

-- [cmd] (2026-12-11, F-sim-209) The build bots: 2 with no engineering suite, 3 with the first (AdvancedEngineering)
-- and 4 with the second (T3Engineering); the game's own made 5 always.
do
    local BeforeBots = URL0001
    local EffectUtilities = import('/lua/EffectUtilities.lua')
    local Bots = { AdvancedEngineering = 3, T3Engineering = 4 }
    URL0001 = Class(BeforeBots) {
        CreateBuildEffects = function(self, unitBeingBuilt, order)
            local enh = SimUnitEnhancements and SimUnitEnhancements[self:GetEntityId()]
            local n = Bots[(enh and enh.LCH) or ''] or 2
            EffectUtilities.SpawnBuildBots(self, unitBeingBuilt, n, self.BuildEffectsBag)
            EffectUtilities.CreateCybranBuildBeams(self, unitBeingBuilt, self:GetBlueprint().General.BuildBones.BuildEffectBones,
                self.BuildEffectsBag)
        end,
    }
    TypeClass = URL0001
end
