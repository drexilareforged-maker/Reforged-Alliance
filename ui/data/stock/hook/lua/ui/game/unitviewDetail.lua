-- [ui3] (2026-12-12, Q3-ui3, F-ui-074) Weapon and armour detail over the build menu's tooltip (/moho64ui/reforged/weapondetail.lua; the
-- Options' Show Weapon Detail In The Build Menu, Reforged games only). The program reads this file after the game's own
-- /lua/ui/game/unitviewDetail.lua, in the same chunk.
do
    local ShowBeforeWeapons = Show
    function Show(bp, buildingUnit, bpID)
        ShowBeforeWeapons(bp, buildingUnit, bpID)
        -- [looks3] (2026-12-19, PR-121..125) the unit's word on its picture, and HQ after an HQ factory's name
        pcall(function()
            local B = import('/moho64ui/reforged/iconbadge.lua')
            local uid = bpID or (bp and bp.BlueprintId)
            B.Mark(View.UnitImg, View.UnitImg, uid, 10)
            local suffix = B.DescriptionSuffix(uid)
            if suffix ~= '' then View.UnitShortDesc:SetText(View.UnitShortDesc:GetText() .. suffix) end
        end)
        local ok, why = pcall(function() import('/moho64ui/reforged/weapondetail.lua').Show(View, bp, ViewState) end)
        if not ok then WARN("Reforged weapon detail: " .. tostring(why)) end
    end

    local ShowEnhancementBeforeWeapons = ShowEnhancement
    function ShowEnhancement(bp, bpID, iconID, iconPrefix, userUnit)
        ShowEnhancementBeforeWeapons(bp, bpID, iconID, iconPrefix, userUnit)
        pcall(function() import('/moho64ui/reforged/iconbadge.lua').Mark(View.UnitImg, View.UnitImg, nil, 10) end)
        pcall(function() import('/moho64ui/reforged/weapondetail.lua').Hide() end)
    end
end
