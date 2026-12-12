-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-517) Reforged games only (a Reforged hook, package
-- "fixes": joined to the end of /units/UAL0301/UAL0301_script.lua). The enhancement SystemIntegrityCompensator set the unit's whole
-- regeneration to its NewRegenRate (SetRegenRate), and a veterancy level set it back to the blueprint's plus the
-- veterancy's (the buffs' sum), so one of the two was always lost. Here the enhancement's regeneration is a buff of its
-- own (NewRegenRate less the blueprint's regeneration, added), summed with every other regeneration buff; its removal
-- takes the buff away.
do
    local Before = TypeClass
    local BuffModule = import('/lua/sim/Buff.lua')
    local NAME = 'ReforgedEnhancementRegenUAL0301'

    TypeClass = Class(Before) {
        CreateEnhancement = function(self, enh)
            Before.CreateEnhancement(self, enh)
            if enh == 'SystemIntegrityCompensator' then
                local bp = self:GetBlueprint()
                local e = bp.Enhancements and bp.Enhancements[enh] or {}
                local add = (e.NewRegenRate or 0) - (bp.Defense.RegenRate or 0)
                if not Buffs[NAME] then
                    BuffBlueprint {
                        Name = NAME,
                        DisplayName = NAME,
                        BuffType = 'REFORGEDENHANCEMENTREGEN',
                        Stacks = 'REPLACE',
                        Duration = -1,
                        Affects = { Regen = { Add = add, Mult = 1.0 } },
                    }
                end
                if BuffModule.HasBuff(self, NAME) then BuffModule.RemoveBuff(self, NAME) end
                BuffModule.ApplyBuff(self, NAME)
            elseif enh == 'SystemIntegrityCompensatorRemove' then
                if BuffModule.HasBuff(self, NAME) then BuffModule.RemoveBuff(self, NAME) end
            end
        end,
    }
end
