-- [ui3] (2026-12-12, Q3-ui3, F-ui-074) Weapon and armour detail over the build menu's tooltip (/moho64ui/reforged/weapondetail.lua; the
-- Options' Show Weapon Detail In The Build Menu, Reforged games only). The program reads this file after the game's own
-- /lua/ui/game/unitviewDetail.lua, in the same chunk.
do
    local ShowBeforeWeapons = Show
    function Show(bp, buildingUnit, bpID)
        ShowBeforeWeapons(bp, buildingUnit, bpID)
        local ok, why = pcall(function() import('/moho64ui/reforged/weapondetail.lua').Show(View, bp, ViewState) end)
        if not ok then WARN("Reforged weapon detail: " .. tostring(why)) end
    end

    local ShowEnhancementBeforeWeapons = ShowEnhancement
    function ShowEnhancement(bp, bpID, iconID, iconPrefix, userUnit)
        ShowEnhancementBeforeWeapons(bp, bpID, iconID, iconPrefix, userUnit)
        pcall(function() import('/moho64ui/reforged/weapondetail.lua').Hide() end)
    end
end
