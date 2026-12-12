-- [ui3] (2026-12-11, Q3-ui3, F-ui-076) Factories start on repeat build, in a Reforged game when the Options say so
-- (/moho64ui/reforged/factoryrepeat.lua). This file is a hook: the program reads it after the game's
-- /lua/ui/game/rallypoint.lua, in the same chunk; the game's OnSelectionChanged calls this module's.
do
    local OnSelectionChangedBeforeRepeat = OnSelectionChanged
    function OnSelectionChanged(selection)
        OnSelectionChangedBeforeRepeat(selection)
        local ok, why = pcall(function() import('/moho64ui/reforged/factoryrepeat.lua').Selected(selection) end)
        if not ok then WARN("Reforged factory repeat: " .. tostring(why)) end
    end
end
