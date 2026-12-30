-- [m28] (2026-12-29) What the built-in M28AI (mods/M28AI-Reforged) needs of Reforged's blueprints. Only in a game with that mod
-- (src/sim/session.cpp adds it when an army plays an M28 key): in any other game this file registers nothing.
--   * The Aeon tactical missile defence (uab4201) keeps the original's RangeCategory, which the balance rows take off: M28 finds the
--     range of a missile defence by it.
--   * The factory module of a mobile factory (rules/53-mobile-factories.lua) carries its unit's LAND, AIR or NAVALCARRIER category:
--     M28 tells the modules apart by them.
-- (The UEF commander's nano-repair needs nothing here: rules/10-balance.lua, TODO 264, gives it the original's slot, name, icon and
-- bones in every Reforged game.)
for _, m in __active_mods or {} do
    if m.uid == '7b0d2c54-1f7e-4c1b-9a35-m28reforged332' then
        ReforgedBlueprintStep('M28', function(bps)
            local defence, modules = 0, 0
            for _, w in (bps.Unit.uab4201 or {}).Weapon or {} do
                if w.Label == 'AntiMissile' and not w.RangeCategory then
                    w.RangeCategory = 'UWRC_Countermeasure'
                    defence = defence + 1
                end
            end
            for _, bp in bps.Unit do
                local of = type(bp.Reforged) == 'table' and bp.Reforged.ExternalFactoryOf
                for _, c in of and bps.Unit[of] and bps.Unit[of].Categories or {} do
                    if c == 'LAND' or c == 'AIR' or c == 'NAVALCARRIER' then
                        table.insert(bp.Categories, c)
                        modules = modules + 1
                    end
                end
            end
            LOG('Reforged rules for M28: ', defence, ' missile defence(s), ', modules, ' factory module(s)')
        end)
        break
    end
end
