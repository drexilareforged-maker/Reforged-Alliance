-- [supcom-fork] Reforged's chat commands and the chat cooldown (ours, 2026-12-01; /moho64ui/reforged/chat.lua). This
-- file is a hook: the program reads it after the game's /lua/ui/game/taunt.lua, which stays as it is. The game's chat
-- box hands every line typed to CheckForAndHandleTaunt first (true: handled, not sent); ours looks at it before the
-- game's own taunts do.

-- [ui3] (ours, 2026-12-12; F-ui-150) A Reforged game has 98 numbered taunts, the game's 64 and 34 more between them
-- (/moho64ui/reforged/taunts.lua). This file is one chunk with the game's, so the game's own table `taunts` is in reach:
-- it is rebuilt here, in place, and the game's typed number, sender and receiver then use the 98 as they are. If the merge
-- cannot be done the game's table stays as it is. A Vanilla game keeps the game's 64.
do
    local ok, why = pcall(function()
        if not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local module = import('/moho64ui/reforged/taunts.lua')
            local merged = module.Merge(taunts)
            if merged then
                for k in taunts do taunts[k] = nil end
                for k, v in merged do taunts[k] = v end
                module.Live = taunts
            end
        end
    end)
    if not ok then WARN("Reforged taunts: " .. tostring(why)) end
end

do
    local CheckForAndHandleTauntBeforeReforged = CheckForAndHandleTaunt
    function CheckForAndHandleTaunt(text)
        local took = false
        local ok, why = pcall(function() took = import('/moho64ui/reforged/chat.lua').Typed(text) end)
        if not ok then WARN("Reforged chat: " .. tostring(why)) end
        if took then return true end
        return CheckForAndHandleTauntBeforeReforged(text)
    end
end

-- [ui3] (ours, 2026-12-12; F-ui-150) A Reforged game receives a taunt as the game does, with one more rule: a sender's voice
-- plays only when none of theirs played in the last 10 seconds (the text line always shows;
-- /moho64ui/reforged/taunts.lua Received). The game's own Init registers its receiver; a Reforged game registers ours in its
-- place. A Vanilla game keeps the game's own.
do
    local InitBeforeReforged = Init
    function Init()
        local reforged = false
        pcall(function() reforged = not import('/moho64ui/reforged/mode.lua').Vanilla() end)
        if not reforged then return InitBeforeReforged() end
        import('/lua/ui/game/gamemain.lua').RegisterChatFunc(function(sender, msg)
            local ok, why = pcall(function() import('/moho64ui/reforged/taunts.lua').Received(sender, msg, taunts) end)
            if not ok then WARN("Reforged taunt: " .. tostring(why)) end
        end, 'Taunt')
    end
end
