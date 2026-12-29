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
    -- (TODO 256; a player selected his commander again for every upgrade: nothing said that they can be queued) one line under
    -- the upgrade's description, in the colour of the queue's numbers. `queued`: the details of an upgrade in the queue strip.
    local function QueueHint(bp, bpID, iconID, queued)
        if import('/moho64ui/reforged/mode.lua').Vanilla() or not View or not View.Description or View.Description:IsHidden() then return end
        local description = UnitDescriptions[bpID .. "-" .. iconID]
        if not description or string.find(bp.Name or '', 'Remove') then return end
        local first = View.Description.Value[1]
        local lines = import('/lua/maui/text.lua').WrapText(LOC(description), first.Width(), function(text) return first:GetStringAdvance(text) end)
        local hint = queued and "Right click: take it out of the queue." or "Click more upgrades: they are done one after another."
        WrapAndPlaceText(lines, LOC(hint), View.Description)
        local n = table.getn(lines)
        for i, line in View.Description.Value do line:SetColor(i <= n and UIUtil.fontColor or 'ffffd060') end
    end

    function ShowEnhancement(bp, bpID, iconID, iconPrefix, userUnit, queued)
        ShowEnhancementBeforeWeapons(bp, bpID, iconID, iconPrefix, userUnit)
        local ok, why = pcall(QueueHint, bp, bpID, iconID, queued)
        if not ok then WARN("Reforged upgrades: the queue's line: " .. tostring(why)) end
        pcall(function() import('/moho64ui/reforged/iconbadge.lua').Mark(View.UnitImg, View.UnitImg, nil, 10) end)
        pcall(function() import('/moho64ui/reforged/weapondetail.lua').Hide() end)
    end
end
