-- [supcom-fork] Reforged's reclaim labels (ours, 2026-12-01). This file is a hook: the program reads it after the game's
-- /lua/UserSync.lua, which stays as it is. After the game's own OnSync, each beat's Sync.ReforgedReclaim (the props whose
-- mass to reclaim changed: our hook of /lua/sim/Prop.lua) goes to /moho64ui/reforged/reclaimlabels.lua, every beat, so
-- that it also notices a new game and a jump back on a replay's timeline.
do
    local OnSyncBeforeReclaimLabels = OnSync
    function OnSync()
        OnSyncBeforeReclaimLabels()
        if import('/moho64ui/reforged/mode.lua').Vanilla() then return end  -- (a Vanilla game: /moho64ui/reforged/mode.lua)
        local ok, why = pcall(function()
            import('/moho64ui/reforged/reclaimlabels.lua').Update(Sync.ReforgedReclaim)
        end)
        if not ok then WARN("Reforged reclaim labels: " .. tostring(why)) end
    end
end

-- [supcom-fork] Reforged's in-game information and map painting (ours, 2026-12-01): after the game's own OnSync, each
-- beat's Sync.ReforgedNotify (a commander's upgrade: our hook of /lua/sim/Unit.lua), Sync.ReforgedEconomy (the
-- extractor counts: our hook of /lua/simInit.lua) and Sync.ReforgedPaint (strokes painted on the map: our hook of
-- /lua/SimCallbacks.lua) go to /moho64ui/reforged/hud.lua and paint.lua.
do
    local OnSyncBeforeHud = OnSync
    function OnSync()
        OnSyncBeforeHud()
        if import('/moho64ui/reforged/mode.lua').Vanilla() then return end
        if Sync.ReforgedNotify or Sync.ReforgedEconomy or Sync.ReforgedTakeover then
            local ok, why = pcall(function()
                local hud = import('/moho64ui/reforged/hud.lua')
                if Sync.ReforgedNotify then hud.Notify(Sync.ReforgedNotify) end
                if Sync.ReforgedEconomy then hud.Economy(Sync.ReforgedEconomy) end
                -- ([takeover] 2026-12-10: who took over a player who left, our fixes' aibrain.lua)
                if Sync.ReforgedTakeover then hud.Takeover(Sync.ReforgedTakeover) end
            end)
            if not ok then WARN("Reforged in-game information: " .. tostring(why)) end
        end
        if Sync.ReforgedPaint then
            local ok, why = pcall(function() import('/moho64ui/reforged/paint.lua').Received(Sync.ReforgedPaint) end)
            if not ok then WARN("Reforged map painting: " .. tostring(why)) end
        end
    end
end
