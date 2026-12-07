-- [supcom-fork] Reforged's chat commands and the chat cooldown (ours, 2026-12-01; /moho64ui/reforged/chat.lua). This
-- file is a hook: the program reads it after the game's /lua/ui/game/taunt.lua, which stays as it is. The game's chat
-- box hands every line typed to CheckForAndHandleTaunt first (true: handled, not sent); ours looks at it before the
-- game's own taunts do.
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
