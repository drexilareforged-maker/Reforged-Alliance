-- [supcom-fork] The Reforged AI in the game lobby's list of AIs, on the original game's own scripts (SupCom 64 step 7,
-- 2026-11-30). This file is a hook: the program reads it after the game's /lua/ui/lobby/aitypes.lua, which stays as it
-- is; its `aitypes` is a plain list here. Ours (ui/data/reforged/ai.lua, started by data/fixes-stock/hook/lua/aibrain.lua
-- for any key that begins with "reforged") come first, in four levels (Extreme left out of the list, the user,
-- 2026-12-01). Since ui-31 the list was ours alone (the user, 2026-12-01); from ui-41 the game's own AIs follow ours
-- again, as the game lists them (the user, 2026-12-05: "drop back in the games classic ai"): the game's own list is
-- kept, nothing of it is copied here.
do
    local ours = {
        { key = 'reforged_novice', name = "AI: Reforged Novice" },
        { key = 'reforged_apprentice', name = "AI: Reforged Apprentice" },
        { key = 'reforged', name = "AI: Reforged Intermediate" },
        { key = 'reforged_advanced', name = "AI: Reforged Advanced" },
    }
    -- (2026-12-08, the user: "remove the reforged AI for now. We will bring it back once fixed": a build with
    -- reforged/out.lua lists only the game's own AIs; data/fixes-stock's aibrain.lua plays them for any Reforged key)
    if DiskGetFileInfo('/moho64ui/reforged/out.lua') then ours = {} end
    local list = {}
    for i = 1, table.getn(ours) do table.insert(list, ours[i]) end
    local game = aitypes or {}
    for i = 1, table.getn(game) do
        local a = game[i]
        if type(a) == 'table' and type(a.key) == 'string' and string.sub(a.key, 1, 8) ~= 'reforged' then table.insert(list, a) end
    end
    aitypes = list
end
