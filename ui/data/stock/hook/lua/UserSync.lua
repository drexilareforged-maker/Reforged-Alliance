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
        if Sync.ReforgedNotify or Sync.ReforgedEconomy or Sync.ReforgedTakeover or Sync.ReforgedBoard then
            local ok, why = pcall(function()
                local hud = import('/moho64ui/reforged/hud.lua')
                if Sync.ReforgedNotify then hud.Notify(Sync.ReforgedNotify) end
                if Sync.ReforgedEconomy then hud.Economy(Sync.ReforgedEconomy) end
                -- ([takeover] 2026-12-10: who took over a player who left, our fixes' aibrain.lua)
                if Sync.ReforgedTakeover then hud.Takeover(Sync.ReforgedTakeover) end
                -- ([ui3] 2026-12-11: the score board's mass and energy figures, our fixes' simInit.lua)
                if Sync.ReforgedBoard then hud.Board(Sync.ReforgedBoard) end
            end)
            if not ok then WARN("Reforged in-game information: " .. tostring(why)) end
        end
        if Sync.ReforgedArmyRestricted then  -- (TODO 214)
            local ok, why = pcall(function() import('/moho64ui/reforged/futurebuild.lua').Restricted(Sync.ReforgedArmyRestricted) end)
            if not ok then WARN("Reforged build menu: the army's restrictions: " .. tostring(why)) end
        end
        if Sync.ReforgedPaint then
            local ok, why = pcall(function() import('/moho64ui/reforged/paint.lua').Received(Sync.ReforgedPaint) end)
            if not ok then WARN("Reforged map painting: " .. tostring(why)) end
        end
    end
end

-- [cmd] (2026-12-11, task AQ item 3) "<player> self-destructed N units": each beat's Sync.ReforgedSelfDestructed (our
-- hook of /lua/selfdestruct.lua) shown to every other player and observer (/moho64ui/reforged/selfdestruct.lua).
do
    local OnSyncBeforeSelfDestruct = OnSync
    function OnSync()
        OnSyncBeforeSelfDestruct()
        if Sync.ReforgedSelfDestructed and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local ok, why = pcall(function() import('/moho64ui/reforged/selfdestruct.lua').Told(Sync.ReforgedSelfDestructed) end)
            if not ok then WARN("Reforged self-destruct: " .. tostring(why)) end
        end
    end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-090) Each beat's Sync.ReforgedNuke (a nuke launched: our fixes' hook of
-- /lua/sim/Unit.lua, told only of the player's own and allied launches) goes to /moho64ui/reforged/nukemarker.lua.
do
    local OnSyncBeforeNukeMarker = OnSync
    function OnSync()
        OnSyncBeforeNukeMarker()
        if Sync.ReforgedNuke then
            local ok, why = pcall(function() import('/moho64ui/reforged/nukemarker.lua').Launched(Sync.ReforgedNuke) end)
            if not ok then WARN("Reforged nuke marker: " .. tostring(why)) end
        end
    end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-071) Each beat's Sync.ReforgedVet (a unit's veterancy figures: our fixes' vetsync
-- package, told only of the player's own units and their allies') goes to /moho64ui/reforged/vetbar.lua.
do
    local OnSyncBeforeVetBar = OnSync
    function OnSync()
        OnSyncBeforeVetBar()
        if Sync.ReforgedVet then
            local ok, why = pcall(function() import('/moho64ui/reforged/vetbar.lua').Received(Sync.ReforgedVet) end)
            if not ok then WARN("Reforged veterancy bar: " .. tostring(why)) end
        end
        if Sync.ReforgedReclaimed then
            local ok, why = pcall(function() import('/moho64ui/reforged/vetbar.lua').ReclaimedReceived(Sync.ReforgedReclaimed) end)
            if not ok then WARN("Reforged reclaimed totals: " .. tostring(why)) end
        end
    end
end

-- [supcom-fork] Reforged's target priorities (ours, 2026-12-11): each beat's Sync.ReforgedTargetPriority (the units whose
-- set changed: /moho64ui/reforged/targeting_sim.lua) goes to /moho64ui/reforged/targeting.lua, which shows it on the
-- Attack button.
do
    local OnSyncBeforeTargeting = OnSync
    function OnSync()
        OnSyncBeforeTargeting()
        if Sync.ReforgedTargetPriority then
            local ok, why = pcall(function() import('/moho64ui/reforged/targeting.lua').OnSync(Sync.ReforgedTargetPriority) end)
            if not ok then WARN("Reforged target priorities: " .. tostring(why)) end
        end
    end
end

-- [Q3-ui2] (2026-12-11) Reforged's automatic overcharge: each beat's Sync.ReforgedAutoOC (the units whose switch changed: the
-- balance package's hook of /lua/sim/Unit.lua) goes to /moho64ui/reforged/autooc.lua, which shows it on the orders panel's
-- Auto button.
do
    local OnSyncBeforeAutoOC = OnSync
    function OnSync()
        OnSyncBeforeAutoOC()
        if Sync.ReforgedAutoOC and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local ok, why = pcall(function() import('/moho64ui/reforged/autooc.lua').OnSync(Sync.ReforgedAutoOC) end)
            if not ok then WARN("Reforged automatic overcharge: " .. tostring(why)) end
        end
    end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-062) Each second's Sync.ReforgedFabs (the armies' mass fabricator figures: our fixes'
-- simInit.lua, told only of the player's own army and its allies' while it plays) goes to /moho64ui/reforged/fabpanel.lua.
do
    local OnSyncBeforeFabs = OnSync
    function OnSync()
        OnSyncBeforeFabs()
        if Sync.ReforgedFabs then
            local ok, why = pcall(function() import('/moho64ui/reforged/fabpanel.lua').Received(Sync.ReforgedFabs) end)
            if not ok then WARN("Reforged fabricator panel: " .. tostring(why)) end
        end
    end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-155) Each beat's Sync.ReforgedTeamKill (a commander killed by an ally: our fixes'
-- sim/Unit.lua, told only of the player's own army and its allies' while it plays) goes to /moho64ui/reforged/teamkill.lua.
do
    local OnSyncBeforeTeamKill = OnSync
    function OnSync()
        OnSyncBeforeTeamKill()
        if Sync.ReforgedTeamKill then
            local ok, why = pcall(function() import('/moho64ui/reforged/teamkill.lua').Received(Sync.ReforgedTeamKill) end)
            if not ok then WARN("Reforged team kill: " .. tostring(why)) end
        end
    end
end

-- [U5] (bugs1, 2026-12-11) Reforged's team recall vote and gifts of units: each beat's Sync.ReforgedRecall (the vote of
-- the player's own team, its results: /moho64ui/reforged/recall_sim.lua) goes to /moho64ui/reforged/recall.lua, and
-- Sync.ReforgedGifts ("<giver> sent <receiver> N units" for the giver's team: our fixes' SimCallbacks.lua) to
-- /moho64ui/reforged/gift.lua.
do
    local OnSyncBeforeRecall = OnSync
    function OnSync()
        OnSyncBeforeRecall()
        if (Sync.ReforgedRecall or Sync.ReforgedGifts) and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            if Sync.ReforgedRecall then
                local ok, why = pcall(function() import('/moho64ui/reforged/recall.lua').OnSync(Sync.ReforgedRecall) end)
                if not ok then WARN("Reforged recall: " .. tostring(why)) end
            end
            if Sync.ReforgedGifts then
                local ok, why = pcall(function() import('/moho64ui/reforged/gift.lua').Told(Sync.ReforgedGifts) end)
                if not ok then WARN("Reforged gifts: " .. tostring(why)) end
            end
        end
    end
end

-- [U6] (bugs1, 2026-12-11) The score history the simulation hands over when the game is over (Sync.ReforgedScoreHistory,
-- our fixes' aibrain.lua block 8) goes to /moho64ui/reforged/scorescreen.lua, for the Graph and Dual pages of the score
-- screen.
do
    local OnSyncBeforeScoreHistory = OnSync
    function OnSync()
        OnSyncBeforeScoreHistory()
        if Sync.ReforgedScoreHistory and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local ok, why = pcall(function() import('/moho64ui/reforged/scorescreen.lua').Received(Sync.ReforgedScoreHistory) end)
            if not ok then WARN("Reforged score history: " .. tostring(why)) end
        end
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-089, engine batch 4 E19) Sync.ResumedBy (Reforged only: the command source whose Resume
-- ended a pause, once) goes to /moho64ui/reforged/pauserules.lua, which the Game Resumed banner reads (our hook of
-- /lua/ui/game/tabs.lua).
do
    local OnSyncBeforeResumedBy = OnSync
    function OnSync()
        OnSyncBeforeResumedBy()
        if Sync.ResumedBy and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local ok, why = pcall(function() import('/moho64ui/reforged/pauserules.lua').ResumedBy(Sync.ResumedBy) end)
            if not ok then WARN("Reforged resumed by: " .. tostring(why)) end
        end
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-150, Reader R-q4 Q21 b) The AIs' text lines: each beat's Sync.ReforgedAIChat (an AI
-- switched off, an AI that takes over a player who left: our fixes' aibrain.lua block 9) goes to /moho64ui/reforged/taunts.lua,
-- which posts them as chat lines.
do
    local OnSyncBeforeAIChat = OnSync
    function OnSync()
        OnSyncBeforeAIChat()
        if Sync.ReforgedAIChat and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local ok, why = pcall(function() import('/moho64ui/reforged/taunts.lua').AIChat(Sync.ReforgedAIChat) end)
            if not ok then WARN("Reforged AI chat: " .. tostring(why)) end
        end
    end
end

-- [campsave] (2026-12-14, PR-68) A saved game continued: while it catches up, the old transmissions, voices and camera moves
-- of an operation are held back and no sound plays; once it has, the ones the save was still waiting for are given anew
-- (/moho64ui/lua/campaign_load.lua). It runs first, on this beat's Sync, before the game's own OnSync and the hooks above.
do
    local OnSyncBeforeCampaignLoad = OnSync
    function OnSync()
        local ok, why = pcall(function() import('/moho64ui/lua/campaign_load.lua').OnSync() end)
        if not ok then WARN("SupCom 64 saved game: " .. tostring(why)) end
        OnSyncBeforeCampaignLoad()
    end
end

-- [survival] (ours, 2026-12-19) Each beat's Sync.ReforgedSurvival (the wave countdown, the enemy units alive, what
-- happened: our hook of /lua/simInit.lua, /moho64ui/reforged/survival_sim.lua) goes to /moho64ui/reforged/survival.lua.
do
    local OnSyncBeforeSurvival = OnSync
    function OnSync()
        OnSyncBeforeSurvival()
        if Sync.ReforgedSurvival and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local ok, why = pcall(function() import('/moho64ui/reforged/survival.lua').OnSync(Sync.ReforgedSurvival) end)
            if not ok then WARN("Reforged survival: " .. tostring(why)) end
        end
    end
end

-- [rsurv1] (ours, 2026-12-20) Reforged Survival: each beat's Sync.ReforgedRS (the dome: /moho64ui/reforged/rsurv_sim.lua) goes to
-- /moho64ui/reforged/rsurv.lua, which hands it to the renderer (the dark world and the ring). A new game starts with the dome off.
do
    local OnSyncBeforeRSurv = OnSync
    pcall(function() ConExecute("remaster_dome") end)
    function OnSync()
        OnSyncBeforeRSurv()
        if Sync.ReforgedRS and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local ok, why = pcall(function() import('/moho64ui/reforged/rsurv.lua').OnSync(Sync.ReforgedRS) end)
            if not ok then WARN("Reforged survival (rsurv): " .. tostring(why)) end
        end
    end
end

-- [skipnis] (ours, 2026-12-30) A campaign mission's cinematic can be skipped (/moho64ui/reforged/skipnis.lua).
do
    local OnSyncBeforeSkip = OnSync
    function OnSync()
        local ok, why = pcall(function() import('/moho64ui/reforged/skipnis.lua').Before() end)
        if not ok then WARN("Reforged skipping a cinematic: " .. tostring(why)) end
        OnSyncBeforeSkip()
        ok, why = pcall(function() import('/moho64ui/reforged/skipnis.lua').After() end)
        if not ok then WARN("Reforged skipping a cinematic: " .. tostring(why)) end
    end
end

-- [coop] (ours, 2026-12-27) A campaign mission with partners: first on this beat's Sync, a partner is not asked for the
-- faction, they are told who is choosing (/moho64ui/reforged/coop_ui.lua). Nothing without the option.
do
    local OnSyncBeforeCoop = OnSync
    function OnSync()
        local ok, why = pcall(function() import('/moho64ui/reforged/coop_ui.lua').OnSync() end)
        if not ok then WARN("Reforged co-op: " .. tostring(why)) end
        OnSyncBeforeCoop()
    end
end

-- [m28] (ours, 2026-12-29) The built-in M28's words. The simulation hands every PC the same rows; who sees and hears them is
-- decided here. Sync.AIChat: { group = 'all' | 'allies' | 'enemies' | an army number, text, sender = the army's number (two armies
-- may have one nickname) or its nickname }, shown as chat lines (the text through LOC); a text '/81' to all is a taunt by its number and goes the way of a player's taunt (its line,
-- its voice, the option Multiplayer Taunts, /mute). Sync.Voice: a row with Army (the voice lines for one team) is taken out for everybody who
-- is not of that army's team, before the game's own OnSync, which plays every row; a row without Army stays as it is. A watcher
-- gets everything. Only in a game with the built-in mod: a player's own copy of M28AI keeps its own ways.
do
    local OnSyncBeforeM28 = OnSync
    local function InGame()
        for _, m in rawget(_G, '__active_mods') or {} do
            if m.uid == '7b0d2c54-1f7e-4c1b-9a35-m28reforged332' then return true end
        end
        return false
    end
    local function OfTeam(army)
        local focus = GetFocusArmy()
        return focus == -1 or focus == army or IsAlly(focus, army)
    end
    -- M28 counts its taunts as Reforged's list of 98 does (/moho64ui/reforged/taunts.lua); a Vanilla game has the game's 64 under
    -- their own numbers, and a taunt it does not have is not sent.
    local function Taunt(sender, number)
        if import('/moho64ui/reforged/mode.lua').Vanilla() then
            local NumberOf, own = import('/moho64ui/reforged/taunts.lua').NumberOf, nil
            for i = 1, 64 do if NumberOf(i) == number then own = i break end end
            number = own
        end
        if number then import('/lua/ui/game/gamemain.lua').ReceiveChat(sender, { Taunt = true, data = number }) end
    end
    local function Chat(rows)
        local armies = GetArmiesTable().armiesTable
        for _, row in rows do
            local group, text, sender = row.group or row[1], row.text or row[2], row.sender or row[3]
            local from = nil
            for index, a in armies do
                if index == sender or a.nickname == sender then from = index break end
            end
            if from and type(text) == 'string' and text ~= '' then
                local focus = GetFocusArmy()
                local toMe = group == 'all' or focus == -1 or group == focus
                    or (group == 'allies' and OfTeam(from)) or (group == 'enemies' and not OfTeam(from))
                local _, _, taunt = string.find(text, '^/(%d+)$')
                local name, chat = armies[from].nickname, import('/lua/ui/game/chat.lua')
                if toMe and taunt then
                    chat.ReforgedFromArmy(from, function() Taunt(name, tonumber(taunt)) end)
                elseif toMe then
                    local to = group == 'allies' and 'allies' or type(group) == 'number' and 'private' or 'all'
                    chat.ReforgedFromArmy(from, function() chat.ReceiveChat(name, { Chat = true, text = LOC(text), to = to }) end)
                end
            end
        end
    end
    function OnSync()
        if (Sync.AIChat or (Sync.Voice and Sync.Voice[1])) and InGame() then
            local ok, why = pcall(function()
                if Sync.Voice then
                    for i = table.getn(Sync.Voice), 1, -1 do
                        local army = Sync.Voice[i].Army
                        if army and not OfTeam(army) then table.remove(Sync.Voice, i) end
                    end
                end
                if Sync.AIChat then Chat(Sync.AIChat) end
            end)
            if not ok then WARN("M28's messages: " .. tostring(why)) end
        end
        OnSyncBeforeM28()
    end
end
