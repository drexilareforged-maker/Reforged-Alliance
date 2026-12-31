-- [reforged-rules] (2026-12-11, builder bal) The Reforged adjacency bonuses (clean-room balance.md rule 3.5), a Reforged
-- hook (package "balance": joined to the end of /lua/sim/AdjacencyBuffs.lua only in a Reforged game). Which buildings
-- give and take a bonus stays the original's but for the rate of fire (below); only the bonus values change, per size class
-- of the receiving building (a negative value is a cost or reload cut, a positive one a production bonus).
do
    local function Set(name, affect, value)
        local b = Buffs[name]
        if b and b.Affects and b.Affects[affect] then
            b.Affects[affect].Add = value
        else
            WARN('Reforged adjacency: no buff ', name, ' with ', affect)
        end
    end
    local function Sizes(prefix, affect, values)
        for size, value in pairs(values) do Set(prefix .. size, affect, value) end
    end

    -- T1 power generator
    Sizes('T1PowerEnergyBuildBonusSize', 'EnergyActive', { [12] = -0.0208, [16] = -0.01563, [20] = -0.0025 })
    Sizes('T1PowerEnergyMaintenanceBonusSize', 'EnergyMaintenance', { [12] = -0.0208, [16] = -0.01563 })
    Sizes('T1PowerEnergyWeaponBonusSize', 'EnergyWeapon', { [12] = -0.0083 })
    Sizes('T1PowerRateOfFireBonusSize', 'RateOfFire', { [4] = -0.04, [12] = -0.0083 })
    -- T2 power generator and hydrocarbon plant
    Sizes('T2PowerEnergyBuildBonusSize', 'EnergyActive', { [20] = -0.125 })
    Sizes('T2PowerRateOfFireBonusSize', 'RateOfFire', { [4] = -0.0625, [8] = -0.0625, [12] = -0.0625, [16] = -0.0625, [20] = -0.025 })
    -- T3 power generator
    Sizes('T3PowerEnergyBuildBonusSize', 'EnergyActive', { [16] = -0.1562, [20] = -0.05 })
    Sizes('T3PowerRateOfFireBonusSize', 'RateOfFire', { [4] = -0.1, [8] = -0.1, [12] = -0.1, [16] = -0.1, [20] = -0.04 })
    -- (TODO 304) The rate of fire: the original's lists name only the buff of size 4 (tier 2 artillery
    -- and the Aeon rapid-fire artillery); those of the larger sizes were written and never given.
    --   * Tier 3 artillery (size 16) has a tier 3 generator's: a reload 10 % shorter for each, as tier 2 artillery's, with
    --     its four sides taken 40 %. Tier 3 artillery alone: the original's buff would take every armed building of the size.
    --   * The Aeon rapid-fire artillery, which the balance made size 20, has the generators' bonus again, by its size's values.
    local function Give(list, name, category)
        if not Buffs[name] then return WARN('Reforged adjacency: no buff ', name) end
        Buffs[name].EntityCategory = category
        table.insert(list, name)
    end
    Give(T3PowerGeneratorAdjacencyBuffs, 'T3PowerRateOfFireBonusSize16', 'STRUCTURE SIZE16 ARTILLERY TECH3')
    Give(T1PowerGeneratorAdjacencyBuffs, 'T1PowerRateOfFireBonusSize20', 'STRUCTURE SIZE20 ARTILLERY')
    Give(T2PowerGeneratorAdjacencyBuffs, 'T2PowerRateOfFireBonusSize20', 'STRUCTURE SIZE20 ARTILLERY')
    Give(HydrocarbonAdjacencyBuffs, 'T2PowerRateOfFireBonusSize20', 'STRUCTURE SIZE20 ARTILLERY')
    Give(T3PowerGeneratorAdjacencyBuffs, 'T3PowerRateOfFireBonusSize20', 'STRUCTURE SIZE20 ARTILLERY')
    -- mass extractors
    Sizes('T1MEXMassBuildBonusSize', 'MassActive', { [12] = -0.0333, [16] = -0.075, [20] = -0.075 })
    Sizes('T2MEXMassBuildBonusSize', 'MassActive', { [16] = -0.1, [20] = -0.1 })
    Sizes('T3MEXMassBuildBonusSize', 'MassActive', { [12] = -0.0667, [16] = -0.125, [20] = -0.125 })
    -- mass fabricators (the T2 one's buffs are named T1Fabricator)
    Sizes('T1FabricatorMassBuildBonusSize', 'MassActive', { [16] = -0.0125, [20] = -0.0075 })
    Sizes('T3FabricatorMassBuildBonusSize', 'MassActive', { [4] = -0.2, [8] = -0.2, [12] = -0.125, [16] = -0.2, [20] = -0.0375 })
    -- storages
    Sizes('T1EnergyStorageEnergyProductionBonusSize', 'EnergyProduction', { [4] = 0.25, [8] = 0.125, [12] = 0.083334, [16] = 0.0625, [20] = 0.05 })
    Sizes('T1MassStorageMassProductionBonusSize', 'MassProduction', { [12] = 0.03 })
end
