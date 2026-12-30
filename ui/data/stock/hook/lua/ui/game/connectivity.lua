-- [supcom-fork] F11 in a game with other players (sheet No. 111: "no panel to figure out who's lagging"). This file is a hook: the program reads
-- it after the game's /lua/ui/game/connectivity.lua, which stays as it is. In a Reforged game its key opens Reforged's network statistics
-- (/moho64ui/reforged/netstats.lua) in place of the original's window: that one shows only ping and silence, not whose PC is too slow, and
-- it lies over the battle and takes every key. The same key closes it. A Vanilla game keeps the original's window.
do
    local Original = CreateUI
    function CreateUI()
        local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
        if not ok or vanilla then return Original() end
        if SessionIsMultiplayer() then import('/moho64ui/reforged/netstats.lua').Run('reforged_network_stats') end
    end
end
