-- Reforged Icons: the set goes on at the game's start, after the game's own hook took the last game's away (ui_IconSet 0).
do
    local OnFirstUpdateBeforeReforgedIcons = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeReforgedIcons()
        local ok, why = pcall(function()
            local value = (import('/lua/user/prefs.lua').GetFromCurrentProfile('options') or {}).reforged_icon_effects
            ConExecute("ui_IconEffects " .. (value == 0 and "0" or "1"))
            ConExecute("ui_IconSet /mods/Reforged-Icons/icons")
        end)
        if not ok then WARN("Reforged Icons: " .. tostring(why)) end
    end
end
