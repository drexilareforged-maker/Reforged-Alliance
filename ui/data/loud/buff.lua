categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
-- LOUD AI for Reforged: the buff calls the AI makes and the "cheat" buffs it hands its units (LOUD AI by Sprouto and the
-- LOUD team; see CREDITS). Built on the original game's /lua/sim/Buff.lua, which stays as it is. What that one does not know
-- (storage, sonar, water vision, shields, speed apart from turning) or works out otherwise than LOUD's (omni and radar) is done here: a definition is
-- kept whole under its name, where the AI's code changes its numbers, and its part for the game's file under name .. ' (game)'.
-- Written for this project; the numbers are those of LOUD's definitions where an equal effect exists.

local Orig = import('/lua/sim/Buff.lua')

local function GamePart(buffName) return Buffs[buffName .. ' (game)'] and buffName .. ' (game)' or buffName end

local RADII = { OmniRadius = 'Omni', RadarRadius = 'Radar', SonarRadius = 'Sonar', WaterVisionRadius = 'WaterVision' }

-- (blueprint number + everything added) times every factor, over the buffs of ours the unit has
local function Sum(unit, effect, base)
    local add, mult = 0, 1
    for _, affects in unit.SC64LoudBuffs do
        local v = affects[effect]
        if v then add, mult = add + (v.Add or 0), mult * (v.Mult or 1) end
    end
    return (base + add) * mult
end

local Shield_
local function Own(unit, buffName, effects)
    local bp = unit:GetBlueprint()
    for effect, _ in effects do
        local kind = RADII[effect]
        if effect == 'SpeedMult' then unit:SetSpeedMult(Sum(unit, effect, 1))
        elseif effect == 'AccelMult' then unit:SetAccMult(Sum(unit, effect, 1))
        elseif effect == 'TurnMult' then unit:SetTurnMult(Sum(unit, effect, 1))
        elseif kind then
            local base = bp.Intel[effect] or 0
            local value = Sum(unit, effect, base)
            if base > 0 then
                unit:SetIntelRadius(kind, value) -- (switched on and off by the unit's own script)
            elseif value > 0 then
                if not unit:IsIntelEnabled(kind) then unit:InitIntel(unit:GetArmy(), kind, value) end
                unit:SetIntelRadius(kind, value)
                unit:EnableIntel(kind)
            end
        elseif effect == 'EnergyStorage' or effect == 'MassStorage' then
            -- (the commander of an outnumbered AI: room for more, and the room filled. The engine keeps one such gift at a time)
            local energy, brain = effect == 'EnergyStorage', unit:GetAIBrain()
            local value = Sum(unit, effect, energy and bp.Economy.StorageEnergy or bp.Economy.StorageMass or 1)
            brain:GiveStorage(energy and 'ENERGY' or 'MASS', value)
            brain:GiveResource(energy and 'Energy' or 'Mass', energy and value or value - 1)
        end
    end
    Shield_(unit)
end

-- a shield is made when its unit is finished: called then too (unithooks.lua)
function Shield(unit)
    local shield, bp = unit.MyShield, unit:GetBlueprint().Defense.Shield
    if not unit.SC64LoudBuffs or not shield or not bp then return end
    local health, regen = Sum(unit, 'ShieldHealth', 0 + (bp.ShieldMaxHealth or 1)), Sum(unit, 'ShieldRegeneration', bp.ShieldRegenRate or 1)
    if shield:GetMaxHealth() == bp.ShieldMaxHealth or shield.SC64Loud then
        if shield:GetMaxHealth() ~= health then
            local full = shield:GetHealth() >= shield:GetMaxHealth()
            shield.SC64Loud = true
            shield:SetMaxHealth(health)
            if full then shield:SetHealth(shield, health) end
        end
        if shield.RegenRate then shield.RegenRate = regen end
    end
end

Shield_ = Shield

-- a plane that took off: its sight with the bonus (a tick later: the game's own plane script sets the blueprint's right after this)
function Sight(unit)
    local has, base = unit.Buffs and unit.Buffs.Affects and unit.Buffs.Affects.VisionRadius, unit:GetBlueprint().Intel.VisionRadius or 0
    if not has or not next(has) then return end
    local right = Orig.BuffCalculate(unit, nil, 'VisionRadius', base)
    if right == base then return end
    unit:ForkThread(function(self)
        WaitTicks(1)
        if not self.Dead then self:SetIntelRadius('Vision', right) end
    end)
end

-- a plane that has fuel again: the game's plane script sets speed, acceleration and turning to 1 right after this; the bonus again a tick later
function Move(unit)
    if not unit.SC64LoudBuffs then return end
    unit:ForkThread(function(self)
        WaitTicks(1)
        if not self.Dead then Own(self, nil, { SpeedMult = true, AccelMult = true, TurnMult = true }) end
    end)
end

-- a plane that comes down, an engineer that is set down or comes ashore: LOUD's unit script gives every mobile unit its ordinary speed
-- when it changes onto land, and so takes the speed bonus off for good (measured in LOUD's own game: 30 of 30 landings). A loaded
-- transport and a plane without fuel keep the speed this game gives them.
function Landed(unit)
    if unit.Dead or not unit.SC64LoudBuffs or Sum(unit, 'SpeedMult', 1) == 1 then return end
    if EntityCategoryContains(categories.AIR, unit) then
        if unit:GetFuelRatio() == 0 then return end
        if EntityCategoryContains(categories.TRANSPORTFOCUS, unit) and table.getn(unit:GetCargo() or {}) > 0 then return end
    end
    unit:SetSpeedMult(1)
end

-- LOUD's aircraft heal by themselves, this game's do not. The AI's refit (loudutilities.lua AirUnitRefitThread) keeps a damaged plane
-- until its health is full: here a transport, which no air pad takes, stayed for good (counted: 1.3 an army after 20 minutes), and a
-- plane as long as no pad had room. So while the refit lasts, and only then, LOUD's own rate (health a second) times the army's bonus.
-- mult = false: the refit is over, the unit's own rate again.
local LoudRegen = { dea0202 = 4, dra0202 = 6, uaa0101 = 0.1, uaa0102 = 1, uaa0103 = 1, uaa0104 = 6, uaa0107 = 2, uaa0203 = 4,
    uaa0204 = 4, uaa0302 = 2, uaa0303 = 6, uaa0304 = 6, uaa0310 = 22, uea0101 = 0.1, uea0102 = 1, uea0103 = 1, uea0104 = 6,
    uea0107 = 2, uea0203 = 3, uea0204 = 4, uea0302 = 2, uea0303 = 6, uea0304 = 6, uea0305 = 6, ura0101 = 1, ura0102 = 2,
    ura0103 = 2, ura0104 = 9, ura0107 = 4, ura0203 = 5, ura0204 = 6, ura0302 = 3, ura0303 = 8, ura0304 = 10, xaa0202 = 4,
    xaa0305 = 6, xaa0306 = 6, xea0306 = 15, xra0105 = 2, xra0305 = 10, xsa0101 = 0.1, xsa0102 = 1, xsa0103 = 1,
    xsa0104 = 6, xsa0107 = 2, xsa0202 = 5, xsa0203 = 4, xsa0204 = 5, xsa0302 = 2, xsa0303 = 8, xsa0304 = 8 }
function Heal(unit, mult)
    local own = Orig.BuffCalculate(unit, nil, 'Regen', unit:GetBlueprint().Defense.RegenRate or 0)
    local loud = mult and LoudRegen[unit.BlueprintID]
    unit:SetRegenRate(loud and math.max(own, loud * mult) or own)
end

function ApplyBuff(unit, buffName, instigator)
    local def = Buffs[buffName]
    if unit.Dead or def and def.ParsedEntityCategory and not EntityCategoryContains(def.ParsedEntityCategory, unit) then return end
    Orig.ApplyBuff(unit, GamePart(buffName), instigator)
    if def and def.LoudEffects then
        unit.SC64LoudBuffs = unit.SC64LoudBuffs or {}
        local now = {}
        for effect, v in def.LoudEffects do now[effect] = { Add = v.Add, Mult = v.Mult } end
        unit.SC64LoudBuffs[buffName] = now
        Own(unit, buffName, now)
    end
end

function RemoveBuff(unit, buffName, removeAllCounts, instigator)
    Orig.RemoveBuff(unit, GamePart(buffName), removeAllCounts, instigator)
    local had = unit.SC64LoudBuffs and unit.SC64LoudBuffs[buffName]
    if had then
        unit.SC64LoudBuffs[buffName] = nil
        Own(unit, buffName, had)
    end
end

function HasBuff(unit, buffName) return Orig.HasBuff(unit, GamePart(buffName)) end

-- a buff changed after it was applied: take it off and put it on again (a unit without it gets nothing)
function RefreshBuff(unit, buffName, simple)
    if unit and not unit.Dead and HasBuff(unit, buffName) then
        RemoveBuff(unit, buffName, true)
        ApplyBuff(unit, buffName)
    end
end

function IsSimpleRefresh(buffDef) return false end

-- the effects the original game's buff code applies; the others are not registered on a unit
-- [fix-loudregen] RegenPercent is left out on purpose. LOUD's own Buff.lua multiplies a unit's normal regeneration by it; this
-- game's Buff.lua multiplies the MAXIMUM HEALTH, so a multiplier of 1 healed every LOUD unit in full each second. LOUD's meaning
-- is this game's 'Regen' (blueprint rate + veterancy, times Mult), so the LOUD bonus uses that one.
local Known = {
    Health = true, MaxHealth = true, Regen = true, Damage = true, DamageRadius = true,
    MaxRadius = true, MoveMult = true, Stun = true, WeaponsEnable = true, VisionRadius = true, 
    BuildRate = true, EnergyActive = true, MassActive = true, EnergyMaintenance = true,
    MassMaintenance = true, EnergyProduction = true, MassProduction = true, EnergyWeapon = true, RateOfFire = true,
}

-- BuffBlueprint for the AI's buffs (it makes some per army while the game runs): whole under its name, the game's part beside it.
-- The effects are the same tables in both: a number the AI changes in the one is changed in the other.
function BuffBlueprint_(def)
    local game, ours, any = {}, {}, false
    for k, v in def.Affects or {} do
        if Known[k] then game[k] = v else ours[k] = v any = true end
    end
    Buffs[def.Name] = { Name = def.Name, BuffType = def.BuffType, Stacks = def.Stacks, Duration = def.Duration, DisplayName = def.DisplayName,
        ParsedEntityCategory = def.ParsedEntityCategory, Affects = def.Affects or {}, LoudEffects = any and ours or nil }
    Buffs[def.Name .. ' (game)'] = { Name = def.Name .. ' (game)', BuffType = def.BuffType, Stacks = def.Stacks, Duration = def.Duration,
        DisplayName = def.DisplayName, Affects = game }
end

-- the base definitions the AI copies (its names and fields as the AI's code expects them)
local registered = false
function Define()
    if registered then return end
    registered = true
    if not Buffs['LoudCheatIncome'] then
        BuffBlueprint_ { Name = 'LoudCheatIncome', BuffType = 'INCOMECHEAT', Stacks = 'ALWAYS', Duration = -1,
            Affects = { EnergyProduction = { Add = 0, Mult = 1 }, MassProduction = { Add = 0, Mult = 1 } } }
    end
    if not Buffs['LoudCheatBuildRate'] then
        BuffBlueprint_ { Name = 'LoudCheatBuildRate', BuffType = 'BUILDRATECHEAT', Stacks = 'ALWAYS', Duration = -1,
            Affects = { BuildRate = { Add = 0, Mult = 1 }, EnergyMaintenance = { Add = 0, Mult = 1 },
                        EnergyActive = { Add = 0, Mult = 1 }, MassActive = { Add = 0, Mult = 1 } } }
    end
    if not Buffs['LoudCheatIntel'] then
        BuffBlueprint_ { Name = 'LoudCheatIntel', BuffType = 'INTELCHEAT', Stacks = 'ALWAYS', Duration = -1,
            Affects = { VisionRadius = { Add = 0, Mult = 1 }, WaterVisionRadius = { Add = 0, Mult = 1 },
                        RadarRadius = { Add = 0, Mult = 1 }, SonarRadius = { Add = 0, Mult = 1 }, OmniRadius = { Add = 0, Mult = 1 } } }
    end
    if not Buffs['LoudCheatCDROmni'] then
        BuffBlueprint_ { Name = 'LoudCheatCDROmni', BuffType = 'COMMANDERCHEAT', ParsedEntityCategory = categories.COMMAND,
            Stacks = 'ALWAYS', Duration = -1,
            Affects = { OmniRadius = { Add = 16, Mult = 1 }, VisionRadius = { Add = 16, Mult = 1 }, WaterVisionRadius = { Add = 16, Mult = 1 } } }
    end
    if not Buffs['LoudCheatCDREnergyStorage'] then
        BuffBlueprint_ { Name = 'LoudCheatCDREnergyStorage', BuffType = 'STORAGE', Stacks = 'STACKS', Duration = -1,
            Affects = { EnergyStorage = { Add = 0, Mult = 0.01 } } }
    end
    if not Buffs['LoudCheatCDRMassStorage'] then
        BuffBlueprint_ { Name = 'LoudCheatCDRMassStorage', BuffType = 'STORAGE', Stacks = 'STACKS', Duration = -1,
            Affects = { MassStorage = { Add = 0, Mult = 0.01 } } }
    end
    if not Buffs['LoudCheatENG'] then
        BuffBlueprint_ { Name = 'LoudCheatENG', BuffType = 'ENGINEERCHEAT', ParsedEntityCategory = categories.ENGINEER,
            Stacks = 'ALWAYS', Duration = -1,
            Affects = { SpeedMult = { Add = 0.3, Mult = 1.1 }, AccelMult = { Add = 0, Mult = 1.08 }, TurnMult = { Add = 0, Mult = 1.08 },
                        VisionRadius = { Add = 12, Mult = 1 }, WaterVisionRadius = { Add = 28, Mult = 1 }, OmniRadius = { Add = 4, Mult = 1 } } }
    end
    if not Buffs['LoudCheatMOBILE'] then
        BuffBlueprint_ { Name = 'LoudCheatMOBILE', BuffType = 'MOVEMENTCHEAT', ParsedEntityCategory = categories.MOBILE * categories.AIR,
            Stacks = 'ALWAYS', Duration = -1, 
            Affects = { SpeedMult = { Add = 0, Mult = 1.06 }, AccelMult = { Add = 0, Mult = 1.06 }, TurnMult = { Add = 0, Mult = 1.08 } } }
    end
    if not Buffs['LoudCheatALL'] then
        BuffBlueprint_ { Name = 'LoudCheatALL', BuffType = 'OVERALLCHEAT', Stacks = 'ALWAYS', Duration = -1,
            Affects = { MaxHealth = { Add = 0, Mult = 1 }, Regen = { Add = 0, Mult = 1 },
                        ShieldRegeneration = { Add = 0, Mult = 1 }, ShieldHealth = { Add = 0, Mult = 1 } } }
    end
end
Define()
