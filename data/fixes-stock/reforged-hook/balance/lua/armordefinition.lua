-- [reforged-rules] (2026-12-11, builder bal) The Reforged balance's armour table (clean-room F-bal-014), a Reforged hook
-- (package "balance", read only in a Reforged game: data/fixes-stock/reforged-hook/core/lua/system/Blueprints.lua). Joined
-- to the end of the original game's /lua/armordefinition.lua, which the engine reads once, at the first unit.
--   Commander: overcharge and other commanders' death blasts at full damage (the overcharge's own rule then sets a
--     fixed damage against commanders);
--   Structure: overcharge 25%, commanders' death blasts 3.2%;
--   new classes of ours: experimental structures (as Structure, and no damage from experimentals' footfalls),
--     air-superiority fighters (25% from the flying experimental's beam), tactical missile defences (as Structure,
--     and 55% from tactical missiles).
-- Damage types of ours the balance gives some weapons (ReforgedDeathBlast, ReforgedNuke, ReforgedBombBlast) deal
-- normal damage: a type a row does not name counts 1.0.
local function Row(name)
    for _, row in armordefinition do
        if row[1] == name then return row end
    end
    local row = { name }
    table.insert(armordefinition, row)
    return row
end
local function Set(name, damageType, mult)
    local row = Row(name)
    for i = 2, table.getn(row) do
        if string.find(row[i], damageType .. ' ', 1, true) == 1 then
            row[i] = damageType .. ' ' .. mult
            return
        end
    end
    table.insert(row, damageType .. ' ' .. mult)
end
Set('Commander', 'Overcharge', '1.0')
Set('Commander', 'Deathnuke', '1.0')
Set('Structure', 'Overcharge', '0.25')
Set('Structure', 'Deathnuke', '0.032')
Set('ReforgedExpStructure', 'Normal', '1.0')
Set('ReforgedExpStructure', 'Overcharge', '0.25')
Set('ReforgedExpStructure', 'Deathnuke', '0.032')
Set('ReforgedExpStructure', 'ExperimentalFootfall', '0.0')
Set('ReforgedASF', 'Normal', '1.0')
Set('ReforgedASF', 'ReforgedAirExpBeam', '0.25')
Set('ReforgedTMD', 'Normal', '1.0')
Set('ReforgedTMD', 'Overcharge', '0.25')
Set('ReforgedTMD', 'Deathnuke', '0.032')
Set('ReforgedTMD', 'ReforgedTacMissile', '0.55')
