-- [cmd] Reforged Seraphim commander (ours, 2026-12-11; task Q3-sim area "Commanders", built from the plain-words
-- description in the clean-room notes sim.md F-sim-211). A Reforged hook (package "commanders"), joined to the end of
-- the game's own /units/XSL0001/XSL0001_script.lua in a Reforged game only. Both regeneration auras (RegenAura and
-- AdvancedRegenAura) work so (their values: the balance rows and rules/40-commanders.lua's new fields):
--   - every 51 ticks the commander finds the units within the aura's Radius that are its own or its allies', finished,
--     and in one of the categories its ReforgedUnitCategories names (a name the game lacks is passed over);
--   - each gets a buff until a little after the next search: regeneration of its max health (without this aura) times the aura's RegenPerSecond, at most the ceiling
--     for its kind (ReforgedRegenCaps: SUBCOMMANDER, EXPERIMENTAL, TECH3, TECH2, TECH1, the first that fits), its whole
--     regeneration never below the aura's RegenFloor; and its max health times the aura's MaxHealthFactor, the new
--     health not filled. The two auras' buffs are of two kinds of their own;
--   - the commander itself gets a lasting buff: ReforgedOwnerHealth more max health and NewRegenRate more
--     regeneration (the advanced aura's in place of the basic one's).
-- The game's own aura effect on the commander stays (the game's handling of the enhancements makes it).
do
    local Before = XSL0001
    local BuffModule = import('/lua/sim/Buff.lua')
    local KINDS = { 'SUBCOMMANDER', 'EXPERIMENTAL', 'TECH3', 'TECH2', 'TECH1' }
    local OWNER = { RegenAura = 'ReforgedSeraphimAuraOwner', AdvancedRegenAura = 'ReforgedSeraphimAdvancedAuraOwner' }

    -- the category of those names the game has (nil when none)
    local function CategoryOf(names)
        local cat = nil
        for _, name in names or {} do
            local ok, c = pcall(ParseEntityCategory, name)
            if ok and c then cat = cat and (cat + c) or c end
        end
        return cat
    end

    local function KindOf(unit)
        for _, kind in KINDS do
            if EntityCategoryContains(categories[kind], unit) then return kind end
        end
        return nil
    end

    -- (TODO 239) The buff lasts longer than the 51 ticks to the next search, so the new copy takes the old one's place. With 5 s it ran
    -- out in between: every 5 s a full unit's raised maximum fell back for a moment and cut its health, and a Hive or an engineer beside
    -- it repaired the same missing part for ever, for mass and energy.
    local LASTS = 5.5

    local function KindName(enh) return 'REFORGEDSERAPHIM' .. string.upper(enh) end

    -- a unit's max health without this aura (the buff may still be on: its own rise must not raise the regeneration)
    local function PlainMax(unit, enh, aura)
        local on = unit.Buffs and unit.Buffs.BuffTable and unit.Buffs.BuffTable[KindName(enh)]
        local max = unit:GetMaxHealth()
        if on and next(on) then max = math.floor(max / (aura.MaxHealthFactor or 1) + 0.5) end
        return max
    end

    -- the buff of an aura for `amount` regeneration (rounded to a whole number: one buff per amount)
    local function AuraBuff(enh, aura, amount)
        local name = 'ReforgedSeraphim' .. enh .. '_' .. amount
        if not Buffs[name] then
            BuffBlueprint {
                Name = name, DisplayName = name, BuffType = KindName(enh),
                Stacks = 'REPLACE', Duration = LASTS,
                Affects = {
                    Regen = { Add = amount, Mult = 1.0, Floor = aura.RegenFloor },
                    MaxHealth = { Add = 0, Mult = aura.MaxHealthFactor or 1.0, DoNoFill = true },
                },
            }
        end
        return name
    end

    local function AuraThread(self, enh)
        local aura = self:GetBlueprint().Enhancements[enh] or {}
        local cat = CategoryOf(aura.ReforgedUnitCategories)
        local caps = aura.ReforgedRegenCaps or {}
        local brain = self:GetAIBrain()
        while not self.Dead do
            if cat then
                for _, unit in brain:GetUnitsAroundPoint(cat, self:GetPosition(), aura.Radius or 0, 'Ally') or {} do
                    if not unit.Dead and unit:GetFractionComplete() >= 1 then
                        local amount = PlainMax(unit, enh, aura) * (aura.RegenPerSecond or 0)
                        local cap = caps[KindOf(unit) or '']
                        if cap and amount > cap then amount = cap end
                        BuffModule.ApplyBuff(unit, AuraBuff(enh, aura, math.floor(amount + 0.5)))
                    end
                end
            end
            WaitTicks(51)
        end
    end

    local function OwnerBuff(self, enh)
        local name = OWNER[enh]
        if not Buffs[name] then
            local bp = self:GetBlueprint().Enhancements[enh] or {}
            BuffBlueprint {
                Name = name, DisplayName = name, BuffType = 'REFORGEDSERAPHIMAURAOWNER', Stacks = 'REPLACE', Duration = -1,
                Affects = {
                    MaxHealth = { Add = bp.ReforgedOwnerHealth or 0, Mult = 1.0 },
                    Regen = { Add = bp.NewRegenRate or 0, Mult = 1.0 },
                },
            }
        end
        return name
    end

    XSL0001 = Class(Before) {
        -- (the game's own enhancement handling forks these)
        RegenBuffThread = function(self) AuraThread(self, 'RegenAura') end,
        AdvancedRegenBuffThread = function(self) AuraThread(self, 'AdvancedRegenAura') end,

        CreateEnhancement = function(self, enh)
            Before.CreateEnhancement(self, enh)
            if enh == 'RegenAura' or enh == 'AdvancedRegenAura' then
                -- (one owner buff at a time: the advanced one replaces the basic one, a buff kind of one)
                BuffModule.ApplyBuff(self, OwnerBuff(self, enh))
            elseif enh == 'RegenAuraRemove' or enh == 'AdvancedRegenAuraRemove' then
                for _, name in OWNER do
                    if BuffModule.HasBuff(self, name) then BuffModule.RemoveBuff(self, name) end
                end
            end
        end,
    }
    TypeClass = XSL0001
end

-- [cmd] (2026-12-11, F-sim-204) The start of the game: the warp-in keeps the game's own look and timings (hidden and
-- busy for 2.1 s, then the phase mesh for 6 s) but takes orders from the first beat (they run once the commander
-- shows), and the army's starting resources come 1 beat after the commander is made.
do
    local BeforeWarp = XSL0001
    XSL0001 = Class(BeforeWarp) {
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
    TypeClass = XSL0001
end
