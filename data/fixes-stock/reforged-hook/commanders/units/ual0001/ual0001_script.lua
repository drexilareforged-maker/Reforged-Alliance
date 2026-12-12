-- [cmd] Reforged Aeon commander (ours, 2026-12-11; task Q3-sim area "Commanders", built from the plain-words description
-- in the clean-room notes sim.md F-sim-210). A Reforged hook (package "commanders"), joined to the end of the game's
-- own /units/UAL0001/UAL0001_script.lua in a Reforged game only. The new rows (the second range upgrade and its
-- removal) are rules/40-commanders.lua's.
--   - One reach for the gun (RightDisruptor), the overcharge (OverCharge), the Chrono Dampener and any other weapon
--     named in ReforgedRangeLabels (the automatic overcharge's, when the commander has one): the blueprint's gun range,
--     or the NewMaxRadius of what the LCH slot holds, the Enhanced Quantum Disruptor (CrysalisBeam) or the new
--     Advanced Quantum Disruptor (CrysalisBeamAdvanced; needs the first, takes its place in the slot). Set when the
--     commander is made and after every change of those upgrades; the removals take every one back to the gun's
--     blueprint range (the advanced one's removal takes both upgrades off: its row).
--   - The Chrono Dampener gives its NewHealth as more health, taken back with it.
-- Each reach is also kept in self.ReforgedWeaponRange[label].
do
    local Before = UAL0001
    local BuffModule = import('/lua/sim/Buff.lua')
    local RangeUpgrades = { CrysalisBeam = true, CrysalisBeamAdvanced = true }
    local RangeChanges = {
        CrysalisBeam = true, CrysalisBeamRemove = true, CrysalisBeamAdvanced = true, CrysalisBeamAdvancedRemove = true,
    }

    UAL0001 = Class(Before) {
        -- the weapons whose reach is the gun's (a label the commander lacks is passed over)
        ReforgedRangeLabels = { 'RightDisruptor', 'OverCharge', 'ChronoDampener', 'AutoOverCharge' },

        OnCreate = function(self)
            Before.OnCreate(self)
            self:ReforgedApplyRanges()
        end,

        -- the gun's reach now: the range upgrade's in the LCH slot, else the blueprint gun's
        ReforgedGunRange = function(self)
            local bp = self:GetBlueprint()
            local slots = SimUnitEnhancements and SimUnitEnhancements[self:GetEntityId()]
            local lch = slots and slots.LCH
            local up = lch and RangeUpgrades[lch] and bp.Enhancements and bp.Enhancements[lch]
            if up and up.NewMaxRadius then return up.NewMaxRadius end
            for _, w in bp.Weapon or {} do
                if w.Label == 'RightDisruptor' and w.MaxRadius then return w.MaxRadius end
            end
            return 22
        end,

        ReforgedApplyRanges = function(self)
            local r = self:ReforgedGunRange()
            self.ReforgedWeaponRange = self.ReforgedWeaponRange or {}
            for _, label in self.ReforgedRangeLabels do
                local w = self:GetWeaponByLabel(label)
                if w then
                    w:ChangeMaxRadius(r)
                    self.ReforgedWeaponRange[label] = r
                end
            end
        end,

        CreateEnhancement = function(self, enh)
            Before.CreateEnhancement(self, enh)
            if RangeChanges[enh] then
                self:ReforgedApplyRanges()
            elseif enh == 'ChronoDampener' or enh == 'ChronoDampenerRemove' then
                local name = 'ReforgedAeonDampenerHealth'
                local health = (self:GetBlueprint().Enhancements.ChronoDampener or {}).NewHealth or 0
                if not Buffs[name] then
                    BuffBlueprint { Name = name, DisplayName = name, BuffType = 'REFORGEDAEONDAMPENERHEALTH',
                        Stacks = 'REPLACE', Duration = -1, Affects = { MaxHealth = { Add = health, Mult = 1.0 } } }
                end
                local has = BuffModule.HasBuff(self, name)
                if enh == 'ChronoDampener' and health ~= 0 and not has then BuffModule.ApplyBuff(self, name)
                elseif enh == 'ChronoDampenerRemove' and has then BuffModule.RemoveBuff(self, name) end
            end
        end,
    }
    TypeClass = UAL0001
end

-- [cmd] (2026-12-11, F-sim-204) The start of the game: the warp-in keeps the game's own look and timings (hidden and
-- busy for 2.1 s, then the phase mesh for 6 s) but takes orders from the first beat (they run once the commander
-- shows), and the army's starting resources come 1 beat after the commander is made.
do
    local BeforeWarp = UAL0001
    UAL0001 = Class(BeforeWarp) {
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
    TypeClass = UAL0001
end
