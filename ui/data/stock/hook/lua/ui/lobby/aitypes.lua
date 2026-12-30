-- [supcom-fork] The Reforged AI in the game lobby's list of AIs, on the original game's own scripts (SupCom 64 step 7,
-- 2026-11-30). This file is a hook: the program reads it after the game's /lua/ui/lobby/aitypes.lua, which stays as it
-- is; its `aitypes` is a plain list here. Ours (ui/data/reforged/ai.lua, started by data/fixes-stock/hook/lua/aibrain.lua
-- for any key that begins with "reforged") come first, in four levels (Extreme left out of the list, by
-- request). Since ui-31 the list was ours alone (by request); from ui-41 the game's own AIs follow ours
-- again, as the game lists them (requested: the game's classic AIs offered again): the game's own list is
-- kept, nothing of it is copied here.
do
    local ours = {
        { key = 'reforged_novice', name = "AI: Reforged Novice" },
        { key = 'reforged_apprentice', name = "AI: Reforged Apprentice" },
        { key = 'reforged', name = "AI: Reforged Intermediate" },
        { key = 'reforged_advanced', name = "AI: Reforged Advanced" },
    }
    -- (requested: the Reforged AI out for now, and back once fixed: a build with
    -- reforged/out.lua lists only the game's own AIs; data/fixes-stock's aibrain.lua plays them for any Reforged key)
    if DiskGetFileInfo('/moho64ui/reforged/out.lua') then ours = {} end
    local list = {}
    for i = 1, table.getn(ours) do table.insert(list, ours[i]) end
    -- (2026-12-20) The LOUD AI, next to ours: the LOUD project's AI, adapted for Reforged with its developer's permission
    -- (/moho64ui/loud/, started by data/fixes-stock/hook/lua/aibrain.lua for the key 'loud'). Its strength and adaptive
    -- settings are game options (lobbyOptions.lua); its tooltip (help/tooltips.lua) carries the credit.
    table.insert(list, { key = 'loud', name = "AI: LOUD" })
    -- [m28] (2026-12-29) M28AI by maudlin27, built in as a mod of its own (mods/M28AI-Reforged; CC BY-NC-SA 4.0, changed for
    -- Reforged). The program adds that mod to a game when an army here plays one of these keys. The names become the armies'
    -- nicknames, and M28 looks for "AI: M28" and "AIx: M28" in them: they stay the same in every language. Not listed in a
    -- build without the folder.
    if DiskGetFileInfo('/mods/M28AI-Reforged/mod_info.lua') then
        for i = 1, 2 do
            local cheat, before = i == 2 and 'cheat' or '', i == 2 and 'AIx: M28' or 'AI: M28'
            table.insert(list, { key = 'm28ai' .. cheat, name = before })
            for _, form in { 'Easy', 'Air', 'Land', 'Rush', 'Tech', 'Turtle', 'Navy', 'Random' } do
                local key = form == 'Easy' and 'e' or string.lower(form)
                table.insert(list, { key = 'm28ai' .. key .. cheat, name = before .. ' ' .. form })
            end
        end
    end
    local game = aitypes or {}
    for i = 1, table.getn(game) do
        local a = game[i]
        if type(a) == 'table' and type(a.key) == 'string' and string.sub(a.key, 1, 8) ~= 'reforged' then table.insert(list, a) end
    end
    aitypes = list
end
