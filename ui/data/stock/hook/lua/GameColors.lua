-- [supcom-fork] Reforged's colours 11 to 20 (ours, 2026-12-01: /moho64ui/reforged/colors.lua). This file is a hook: the
-- program reads it after the game's /lua/GameColors.lua, which stays as it is. They follow the original's ten in both of
-- its lists, so a lobby's colour number 11 to 20 is one of ours for the army, its icons and the score list. (The
-- engine hands the world's picture the same list: ui/user/session_bindings.cpp ArmyColorsForWorld.)
do
    local extra = import('/moho64ui/reforged/colors.lua').Extra
    for i = 1, table.getn(extra) do
        table.insert(GameColors.PlayerColors, extra[i])
        table.insert(GameColors.ArmyColors, extra[i])
    end
end
