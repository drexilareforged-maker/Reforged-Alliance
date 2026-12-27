categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
-- LOUD AI for Reforged: the buff calls the AI makes and the "cheat" buffs it hands its units (LOUD AI by Sprouto and the
-- LOUD team; see CREDITS). Built on the original game's /lua/sim/Buff.lua, which stays as it is: that one knows no
-- speed/acceleration/turn, storage, sonar, water-vision or shield effects, so those are left out of what is applied (the
-- names stay in the base definitions so the AI's own code, which edits copies of them, finds its fields).
-- Written for this project; the numbers are those of LOUD's definitions where an equal effect exists.

local Orig = import('/lua/sim/Buff.lua')

function ApplyBuff(unit, buffName, instigator) return Orig.ApplyBuff(unit, buffName, instigator) end
function RemoveBuff(unit, buffName, removeAllCounts, instigator) return Orig.RemoveBuff(unit, buffName, removeAllCounts, instigator) end
function HasBuff(unit, buffName) return Orig.HasBuff(unit, buffName) end

-- a buff changed after it was applied: take it off and put it on again (a unit without it gets nothing)
function RefreshBuff(unit, buffName, simple)
    if unit and not unit.Dead and Orig.HasBuff(unit, buffName) then
        Orig.RemoveBuff(unit, buffName, true)
        Orig.ApplyBuff(unit, buffName)
    end
end

function IsSimpleRefresh(buffDef) return false end

-- the effects the original game's buff code applies; the others are not registered on a unit
-- [fix-loudregen] RegenPercent is left out on purpose. LOUD's own Buff.lua multiplies a unit's normal regeneration by it; this
-- game's Buff.lua multiplies the MAXIMUM HEALTH, so a multiplier of 1 healed every LOUD unit in full each second. LOUD's meaning
-- is this game's 'Regen' (blueprint rate + veterancy, times Mult), so the LOUD bonus uses that one.
local Known = {
    Health = true, MaxHealth = true, Regen = true, Damage = true, DamageRadius = true,
    MaxRadius = true, MoveMult = true, Stun = true, WeaponsEnable = true, VisionRadius = true, RadarRadius = true,
    OmniRadius = true, BuildRate = true, EnergyActive = true, MassActive = true, EnergyMaintenance = true,
    MassMaintenance = true, EnergyProduction = true, MassProduction = true, EnergyWeapon = true, RateOfFire = true,
}

-- BuffBlueprint for a buff made while the game runs (the AI makes one per army): the effects the game cannot apply are left out
function BuffBlueprint_(def)
    local affects = {}
    for k, v in def.Affects or {} do
        if Known[k] then
            -- (the game's buff code starts a radar or omni on a unit that has none, and stops with an error when the
            -- radius it works out is 0: only a buff that adds to the radius may carry them)
            if (k ~= 'RadarRadius' and k ~= 'OmniRadius') or (type(v) == 'table' and (v.Add or 0) > 0) then affects[k] = v end
        end
    end
    BuffBlueprint {
        Name = def.Name, BuffType = def.BuffType, Stacks = def.Stacks, Duration = def.Duration,
        DisplayName = def.DisplayName, Affects = affects,
    }
end

-- the base definitions the AI copies (its names and fields as the AI's code expects them). The ones the AI
-- applies as they are (CheatENG, CheatMOBILE) hold only effects the game applies.
local registered = false
function Define()
    if registered then return end
    registered = true
    if not Buffs['LoudCheatIncome'] then
        BuffBlueprint { Name = 'LoudCheatIncome', BuffType = 'INCOMECHEAT', Stacks = 'ALWAYS', Duration = -1,
            Affects = { EnergyProduction = { Add = 0, Mult = 1 }, MassProduction = { Add = 0, Mult = 1 } } }
    end
    if not Buffs['LoudCheatBuildRate'] then
        BuffBlueprint { Name = 'LoudCheatBuildRate', BuffType = 'BUILDRATECHEAT', Stacks = 'ALWAYS', Duration = -1,
            Affects = { BuildRate = { Add = 0, Mult = 1 }, EnergyMaintenance = { Add = 0, Mult = 1 },
                        EnergyActive = { Add = 0, Mult = 1 }, MassActive = { Add = 0, Mult = 1 } } }
    end
    if not Buffs['LoudCheatIntel'] then
        BuffBlueprint { Name = 'LoudCheatIntel', BuffType = 'INTELCHEAT', Stacks = 'ALWAYS', Duration = -1,
            Affects = { VisionRadius = { Add = 0, Mult = 1 }, WaterVisionRadius = { Add = 0, Mult = 1 },
                        RadarRadius = { Add = 0, Mult = 1 }, SonarRadius = { Add = 0, Mult = 1 }, OmniRadius = { Add = 0, Mult = 1 } } }
    end
    if not Buffs['LoudCheatCDROmni'] then
        BuffBlueprint { Name = 'LoudCheatCDROmni', BuffType = 'COMMANDERCHEAT', ParsedEntityCategory = categories.COMMAND,
            Stacks = 'ALWAYS', Duration = -1,
            Affects = { OmniRadius = { Add = 16, Mult = 1 }, VisionRadius = { Add = 16, Mult = 1 }, WaterVisionRadius = { Add = 16, Mult = 1 } } }
    end
    if not Buffs['LoudCheatCDREnergyStorage'] then
        BuffBlueprint { Name = 'LoudCheatCDREnergyStorage', BuffType = 'STORAGE', Stacks = 'STACKS', Duration = -1,
            Affects = { EnergyStorage = { Add = 0, Mult = 0.01 } } }
    end
    if not Buffs['LoudCheatCDRMassStorage'] then
        BuffBlueprint { Name = 'LoudCheatCDRMassStorage', BuffType = 'STORAGE', Stacks = 'STACKS', Duration = -1,
            Affects = { MassStorage = { Add = 0, Mult = 0.01 } } }
    end
    if not Buffs['LoudCheatENG'] then
        BuffBlueprint { Name = 'LoudCheatENG', BuffType = 'ENGINEERCHEAT', ParsedEntityCategory = categories.ENGINEER,
            Stacks = 'ALWAYS', Duration = -1,
            Affects = { MoveMult = { Add = 0.3, Mult = 1.1 }, VisionRadius = { Add = 12, Mult = 1 }, OmniRadius = { Add = 4, Mult = 1 } } }
    end
    if not Buffs['LoudCheatMOBILE'] then
        BuffBlueprint { Name = 'LoudCheatMOBILE', BuffType = 'MOVEMENTCHEAT', ParsedEntityCategory = categories.MOBILE * categories.AIR,
            Stacks = 'ALWAYS', Duration = -1, Affects = { MoveMult = { Add = 0, Mult = 1.06 } } }
    end
    if not Buffs['LoudCheatALL'] then
        BuffBlueprint { Name = 'LoudCheatALL', BuffType = 'OVERALLCHEAT', Stacks = 'ALWAYS', Duration = -1,
            Affects = { MaxHealth = { Add = 0, Mult = 1 }, Regen = { Add = 0, Mult = 1 },
                        ShieldRegeneration = { Add = 0, Mult = 1 }, ShieldHealth = { Add = 0, Mult = 1 } } }
    end
end
Define()
