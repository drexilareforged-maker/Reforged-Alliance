-- [supcom-fork] Our layer on the original game's own scripts (SupCom 64 step 7, 2026-11-30). Joined to the end of
-- /lua/aibrain.lua with the engine's script fixes, so live games and their replays have it alike.
--
-- 1. The Reforged AI (ours: /moho64ui/reforged/ai.lua). An army whose lobby AI key begins with "reforged" is not
--    given the game's own AI: its brain is set up as the game sets up any brain (the shared part, the economy's
--    state), and the Reforged AI is started on it. It has no skirmish systems of the game's (SkirmishSystems stays
--    unset, so ScenarioUtilities.InitializeArmies starts none).
--
-- 2. An AI takes over a player who leaves (step 6 task F; requested: an AI takes the place of a player who leaves or is
--    disconnected). When the last player who commands an army is gone, the lockstep ends their command source on
--    every player's game at the same beat and the engine calls the army's AbandonedByPlayer; the game's own rule then
--    defeats the army. With the lobby option SC64AITakeover = 'on' a human army goes on under the Reforged AI
--    instead, from the army as it stands.
--    (2026-12-10, a player: a teammate takes over a player who leaves) With SC64AITakeover = 'teammate' the army goes
--    to a teammate still in the game first: their command source is added to the army's (the engine's
--    SetCommandSource), so they command it beside their own, and it stays a human army. The teammate: the allied human
--    army with the lowest number whose player is still in the game (their own source still commands it: the engine's
--    ReforgedArmySources) and is not the player whose leaving brought this here. With none (a free-for-all, or the
--    whole team gone) the AI takes over as with 'on' (with the AI out of the build: the game's own rule). When that
--    teammate leaves in turn, the army is abandoned again and goes the same way. A player who rejoins gets it back
--    (4. below). Every player's game is told (Sync.ReforgedTakeover: /moho64ui/reforged/hud.lua). Only the simulation's
--    state decides, so every player's game and every replay do the same at the same beat.
do
    local ReforgedAI = '/moho64ui/reforged/ai.lua'

    -- (requested: a switch to play plain Forged Alliance without the Reforged scripts, Reforged or
    -- Vanilla: the lobby's ReforgedMode. In a Vanilla game a Reforged AI's key, should one reach it, plays the game's
    -- own AI of about its strength; the launcher offers only the game's own AIs there)
    local VanillaAI = { reforged_novice = 'easy', reforged_apprentice = 'medium', reforged = 'medium', reforged_intermediate = 'medium',
        reforged_advanced = 'adaptive', reforged_extreme = 'adaptive' }
    -- (requested: the Reforged AI out for now, after crashes in
    -- long games, and back once fixed: a build whose interface files hold reforged/out.lua never
    -- starts the Reforged AI. Every Reforged key plays the game's own AI of about its strength, as in a Vanilla game, from
    -- any launcher, rehost or resume; and no AI takes over a player who leaves (2. below: the game's own rule, so with
    -- Share on Defeat their units go to a teammate). The development source has no out.lua, so its tools still play it.
    -- Read once, when this file loads: every player's game of one build alike.)
    local AIOut = DiskGetFileInfo('/moho64ui/reforged/out.lua') and true or false
    if AIOut then LOG("SupCom 64: the Reforged AI is out of this build (reforged/out.lua): the game's own AIs play its keys") end
    local GameOnCreateAI = AIBrain.OnCreateAI
    AIBrain.OnCreateAI = function(self, planName)
        local setup = ScenarioInfo.ArmySetup[self.Name]
        local key = setup and setup.AIPersonality
        if (AIOut or (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla') and type(key) == 'string' and string.sub(key, 1, 8) == 'reforged' then
            setup.AIPersonality = VanillaAI[key] or 'medium'
            return GameOnCreateAI(self, planName)
        end
        -- (2026-12-20, the LOUD AI: the lobby's "AI: LOUD", key 'loud'. Reforged games only; a Vanilla game plays the game's
        -- own Adaptive AI for it, as it does for a Reforged key. A map without the path nodes the LOUD AI goes by plays the
        -- Reforged AI Advanced, with a line in the log; /moho64ui/loud/audit.lua. Everything of it is in /moho64ui/loud/)
        if key == 'loud' then
            if (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' then
                LOG("SupCom 64: the LOUD AI plays in Reforged games only: army " .. self:GetArmyIndex() .. " is the game's Adaptive AI in this Vanilla game")
                setup.AIPersonality = 'adaptive'
                return GameOnCreateAI(self, planName)
            end
            local supported = false
            -- (the one decision, /moho64ui/loud/canplay.lua: the map's path markers (made when it has none) and the start's distance
            -- from the map's edge; the same answer on every PC)
            local ok, why = pcall(function()
                supported = import('/moho64ui/loud/canplay.lua').CanPlay(self)
            end)
            if not ok then WARN("SupCom 64: the LOUD AI could not check the map's markers: " .. tostring(why)) end
            if supported then
                local started, err = pcall(function() import('/moho64ui/loud/brain.lua').Start(self, planName) end)
                if started then return end
                WARN("SupCom 64: the LOUD AI could not start for army " .. self:GetArmyIndex() .. ": " .. tostring(err) .. "; the Reforged AI Advanced plays it")
                -- (a brain half made by Start is made again from the start below: Start made nothing a second CreateBrainShared cannot redo)
            else
                WARN("SupCom 64: the LOUD AI cannot play here: the Reforged AI Advanced plays army " .. self:GetArmyIndex() .. " instead (no path nodes, or its start is too near the map's edge: see the lines above)")
            end
            setup.AIPersonality = 'reforged_advanced'
            key = 'reforged_advanced'
            if AIOut then setup.AIPersonality = 'adaptive' return GameOnCreateAI(self, planName) end
        end
        -- [m28] (2026-12-29) The built-in M28 starts by its own hook, joined after this file. Its key without the mod in the game
        -- (its files missing, or a map that is no skirmish map: src/sim/session.cpp): the Reforged AI Advanced plays, in Vanilla
        -- the game's Adaptive AI. The list of mods is part of the game, so every PC and every replay does the same.
        if type(key) == 'string' and string.sub(key, 1, 3) == 'm28' then
            local active = false
            for _, m in __active_mods or {} do
                if m.uid == '7b0d2c54-1f7e-4c1b-9a35-m28reforged332' then active = true end
            end
            if not active then
                local instead = (AIOut or (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla') and 'adaptive' or 'reforged_advanced'
                WARN("SupCom 64: M28 is not in this game: " .. instead .. " plays army " .. self:GetArmyIndex() .. " (its key: " .. key .. ")")
                setup.AIPersonality = instead
                key = instead
            end
        end
        if type(key) ~= 'string' or string.sub(key, 1, 8) ~= 'reforged' then
            return GameOnCreateAI(self, planName)
        end
        self:CreateBrainShared(planName)
        self:InitializeEconomyState()
        self.UnitBuiltTriggerList = {}
        self.FactoryAssistList = {}
        self.BrainType = 'AI'
        self.SC64Reforged = true
        import(ReforgedAI).Start(self)
    end

    -- (a line in the log for each army's end: for the tests, and for reading a game's log afterwards)
    local GameOnDefeat, GameOnVictory = AIBrain.OnDefeat, AIBrain.OnVictory
    AIBrain.OnDefeat = function(self)
        LOG("SupCom 64: army " .. self:GetArmyIndex() .. " (" .. tostring(self.Nickname) .. ") is defeated at tick " .. GetGameTick())
        return GameOnDefeat(self)
    end
    AIBrain.OnVictory = function(self)
        LOG("SupCom 64: army " .. self:GetArmyIndex() .. " (" .. tostring(self.Nickname) .. ") has won at tick " .. GetGameTick())
        return GameOnVictory(self)
    end

    -- (for every player's interface: who took the army over)
    local function Tell(army, what, by)
        if not Sync.ReforgedTakeover then Sync.ReforgedTakeover = {} end
        table.insert(Sync.ReforgedTakeover, { army = army, what = what, by = by })
    end

    -- 'teammate': a teammate still in the game commands the army from now on. True when one does.
    local function TeammateTakesOver(self)
        local me = self:GetArmyIndex()
        -- (the sources whose leaving brought this here: the army's own, and the teammate's who held it before)
        local gone = {}
        local _, own = ReforgedArmySources(me - 1)
        for _, src in own or {} do gone[src] = true end
        if self.SC64MateSource then gone[self.SC64MateSource] = true end
        self.SC64Mate, self.SC64MateSource = nil, nil
        for k = 1, table.getn(ArmyBrains) do
            local brain = ArmyBrains[k]
            local i = brain and brain:GetArmyIndex()
            if brain and i ~= me and brain.BrainType == 'Human' and not brain:IsDefeated() and not brain.ReforgedTeamOut
                and not ArmyIsCivilian(i) and IsAlly(me, i) then
                local now, theirs = ReforgedArmySources(i - 1)
                local present = {}
                for _, src in now or {} do present[src] = true end
                for _, src in theirs or {} do
                    if present[src] and not gone[src] then
                        SetCommandSource(me - 1, src, true)
                        self.SC64TakenOver = GetGameTick()
                        self.SC64Mate, self.SC64MateSource = i, src
                        LOG("SupCom 64: " .. tostring(self.Nickname) .. " left at tick " .. GetGameTick() .. ": their teammate "
                            .. tostring(brain.Nickname) .. " (army " .. i .. ") takes over army " .. me)
                        Tell(me, 'teammate', i)
                        return true
                    end
                end
            end
        end
        return false
    end

    local GameAbandoned = AIBrain.AbandonedByPlayer
    AIBrain.AbandonedByPlayer = function(self)
        local options = ScenarioInfo.Options or {}
        local mode = options.SC64AITakeover
        local teammate = mode == 'teammate'
        if teammate and options.ReforgedMode ~= 'vanilla' and not IsGameOver() and self.BrainType == 'Human' and not self:IsDefeated() then
            local ok, taken = pcall(TeammateTakesOver, self)
            if not ok then WARN("SupCom 64: no teammate could take over army " .. self:GetArmyIndex() .. ": " .. tostring(taken)) end
            if ok and taken then return end
            -- (no teammate left: an AI, as with 'on')
            mode = 'on'
            self.SC64TakenOver = nil
            LOG("SupCom 64: " .. tostring(self.Nickname) .. " left at tick " .. GetGameTick() .. ": no teammate is left to take over army " .. self:GetArmyIndex())
        end
        if AIOut or mode ~= 'on' or options.ReforgedMode == 'vanilla' or IsGameOver() or self.BrainType ~= 'Human' or self:IsDefeated() then
            return GameAbandoned(self)
        end
        local index, name = self:GetArmyIndex(), tostring(self.Nickname)
        local ok, why = pcall(function()
            self.SC64TakenOver = GetGameTick()
            self.BrainType = 'AI'
            self.SC64Reforged = true
            import(ReforgedAI).Start(self)
        end)
        if not ok then
            WARN("SupCom 64: the AI couldn't take over army " .. index .. " (" .. name .. "): " .. tostring(why) .. "; the game's own rule instead")
            self.BrainType = 'Human'
            return GameAbandoned(self)
        end
        LOG("SupCom 64: " .. name .. " left at tick " .. GetGameTick() .. ": the Reforged AI takes over army " .. index)
        if teammate then Tell(index, 'ai') end
        -- (for the log, and the tests: what the AI has after a minute)
        ForkThread(function()
            WaitSeconds(60)
            if not self:IsDefeated() then
                LOG(string.format("SupCom 64: army %d, the AI's for a minute: %d units, brain %s", index,
                    table.getn(self:GetListOfUnits(categories.ALLUNITS, false) or {}), tostring(self.BrainType)))
            end
        end)
    end
end

-- 3. Share on defeat (ours, 2026-12-01; requested: our own scripts in place of the removed
--    FAF scripts, so that their functions come back). With the lobby option ReforgedShare =
--    'allies', a defeated army's units go to a teammate still in the game, instead of being destroyed 20 seconds later
--    by the game's own rule (AIBrain.OnDefeat's KillArmy, which then finds only what could not be handed over). The
--    teammate: a human one before an AI, then the one with the most units, then the lower army number. Commanders are
--    not handed over. With no teammate left, or with 'off' (the original game's way), nothing changes. The units go by
--    the game's own TransferUnitsOwnership (/lua/SimUtils.lua: veterancy, upgrades, health, missiles and shields kept),
--    before the army is out of the game, since that function refuses a defeated army's units. Only the simulation's
--    state decides, so every player's game and every replay hands the same units to the same army.
--    [U3] (bugs1, 2026-12-11; F-ui-126, F-sim-401 to 408, our own build from the clean-room notes) More choices of
--    ReforgedShare, and the unit cap's (ReforgedCapShare), Reforged games only. The units still go when the army is
--    defeated (before it is out of the game, as above), the most valuable (mass) first, each to the first receiver that
--    takes it (one at its unit cap refuses it: the next one gets it); what nobody takes, and what a choice keeps back, is
--    destroyed by the game's own rule 20 seconds later. The receivers, best first: a human army before an AI, then the
--    one with the most units, then the lower army number. A gift between allies is marked with its giver
--    (ReforgedGiver: our SimCallbacks.lua give guard): "lent" below is what this army gave to others, "borrowed" what it
--    was given by an army still in the game.
--    - 'allies': every unit but the commanders goes to the teammates; what it lent stays where it is, for good.
--    - 'untildeath': what it borrowed goes back to its givers; 20 seconds later what it lent dies, and its walls too;
--      the rest is destroyed as by the game's rule.
--    - 'partial': what it borrowed goes back; its structures and engineers (not commanders or walls) go to the teammates;
--      what it lent stays if it is a structure or an engineer and dies 20 seconds later if not.
--    - 'traitors': what it lent comes back first, then everything but commanders and walls goes to its killer: the army
--      that last killed one of its commanders (Assassination; with Decapitation the one that killed the latest
--      commander of its team), else the one that killed its last unit lost. None, or itself: nothing goes.
--    - 'defectors': as 'traitors', to its enemies still in the game; 'civilians': to the map's civilian armies.
--    - 'off' (the original game's way), and a value this build does not know: nothing.
--    The unit cap (ReforgedCapShare, 'allies' unless set): the defeated army's cap is shared out among its teammates
--    still in the game ('allies'), or among every army still in the game but the civilians ('all'), added to theirs,
--    before its units are handed over; 'none' leaves every cap as it is. (The game's own UpdateUnitCap, which set every
--    cap back to the starting one, does nothing in a Reforged game: our share hook of /lua/SimUtils.lua.)
do
    local function Count(brain) return table.getn(brain:GetListOfUnits(categories.ALLUNITS, false) or {}) end
    -- the armies that may receive (`which`: 'allies', 'enemies' or 'civilians'), best first
    local function Receivers(self, which)
        local me = self:GetArmyIndex()
        local list = {}
        for _, brain in ArmyBrains do
            local i = brain:GetArmyIndex()
            -- (ReforgedTeamOut: an army that decapitation is about to defeat with this one: our victory.lua hook)
            if i ~= me and not brain:IsDefeated() and not brain.ReforgedTeamOut then
                local civilian = ArmyIsCivilian(i)
                if (which == 'allies' and not civilian and IsAlly(me, i)) or (which == 'enemies' and not civilian and IsEnemy(me, i))
                    or (which == 'civilians' and civilian) then
                    table.insert(list, { brain = brain, human = brain.BrainType == 'Human', count = Count(brain), index = i })
                end
            end
        end
        table.sort(list, function(a, b)
            if a.human ~= b.human then return a.human end
            if a.count ~= b.count then return a.count > b.count end
            return a.index < b.index
        end)
        local out = {}
        for k, r in list do out[k] = r.brain end
        return out
    end
    local function Alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    -- units handed over, the most valuable first, each to the first of `to` that takes it; a giver mark goes with a
    -- unit (but not back to its own giver). The number given.
    local function HandOver(units, to)
        if not to[1] then return 0 end
        local SimUtils = import('/lua/SimUtils.lua')
        local list = {}
        for _, u in units do
            if Alive(u) then
                local e = u:GetBlueprint().Economy
                table.insert(list, { u = u, mass = e and e.BuildCostMass or 0, id = tonumber(u:GetEntityId()) or 0 })
            end
        end
        table.sort(list, function(a, b) if a.mass ~= b.mass then return a.mass > b.mass end return a.id < b.id end)
        local given = 0
        for _, x in list do
            local u = x.u
            if Alive(u) then  -- (one carried by a unit handed over before went with it)
                local mark = u.ReforgedGiver
                for _, brain in to do
                    local new = SimUtils.TransferUnitsOwnership({ u }, brain:GetArmyIndex())
                    if new and new[1] then
                        if mark ~= brain:GetArmyIndex() then new[1].ReforgedGiver = mark end
                        given = given + 1
                        break
                    end
                end
            end
        end
        return given
    end
    -- what this army lent: units of other armies still in the game marked with it
    local function Lent(me)
        local out = {}
        for _, brain in ArmyBrains do
            if brain:GetArmyIndex() ~= me and not brain:IsDefeated() then
                for _, u in brain:GetListOfUnits(categories.ALLUNITS, false) or {} do
                    if u.ReforgedGiver == me and Alive(u) then table.insert(out, u) end
                end
            end
        end
        return out
    end
    -- what it borrowed, back to each giver still in the game
    local function GiveBack(self)
        local back = 0
        for _, u in self:GetListOfUnits(categories.ALLUNITS, false) or {} do
            local giver = u.ReforgedGiver and ArmyBrains[u.ReforgedGiver]
            if giver and Alive(u) and not giver:IsDefeated() and not giver.ReforgedTeamOut then
                back = back + HandOver({ u }, { giver })
            end
        end
        return back
    end
    -- the killer for 'traitors' (above), or nil
    local function Killer(self)
        local victory = (ScenarioInfo.Options or {}).Victory
        local me = self:GetArmyIndex()
        local by
        if victory == 'demoralization' then
            by = self.ReforgedKilledBy  -- (a commander's killer: our commanders hook of /lua/sim/Unit.lua)
        elseif victory == 'decapitation' then
            for _, brain in ArmyBrains do
                local k = brain.ReforgedKilledBy
                if k and (brain == self or IsAlly(me, brain:GetArmyIndex())) and (not by or k.tick > by.tick) then by = k end
            end
        else
            by = self.ReforgedLastKiller  -- (any unit's: our share hook of /lua/sim/Unit.lua)
        end
        local army = by and by.army
        if not army or army == me or not ArmyBrains[army] or ArmyBrains[army]:IsDefeated() then return nil end
        return ArmyBrains[army]
    end
    -- the cap shared out (above)
    local function ShareCap(self, rule)
        if rule == 'none' then return end
        local me = self:GetArmyIndex()
        local cap = GetArmyUnitCap(me) or 0
        local to = {}
        for _, brain in ArmyBrains do
            local i = brain:GetArmyIndex()
            if i ~= me and not brain:IsDefeated() and not brain.ReforgedTeamOut and not ArmyIsCivilian(i) and (rule == 'all' or IsAlly(me, i)) then
                table.insert(to, i)
            end
        end
        local n = table.getn(to)
        if n == 0 or cap <= 0 then return end
        local each, extra = math.floor(cap / n), math.mod(math.floor(cap), n)
        for k, i in to do SetArmyUnitCap(i, GetArmyUnitCap(i) + each + (k <= extra and 1 or 0)) end
        LOG(string.format("Reforged: army %d's unit cap of %d shared out among %d armies", me, cap, n))
    end
    -- 20 seconds after the defeat (as the game's own rule): what it lent dies, all of it or what `spare` does not hold
    local function KillLent(me, spare, walls, self)
        ForkThread(function()
            WaitSeconds(20)
            if IsGameOver() then return end
            for _, u in Lent(me) do
                if not (spare and EntityCategoryContains(spare, u)) then u:Kill() end
            end
            if walls then
                for _, u in self:GetListOfUnits(categories.WALL, false) or {} do
                    if Alive(u) then u:Kill() end
                end
            end
        end)
    end

    local Kept = categories.COMMAND + categories.WALL
    local Base = (categories.STRUCTURE + categories.ENGINEER) - categories.COMMAND - categories.WALL
    local OnDefeatBeforeShare = AIBrain.OnDefeat
    AIBrain.OnDefeat = function(self)
        local options = ScenarioInfo.Options or {}
        local rule = options.ReforgedShare
        if options.ReforgedMode ~= 'vanilla' and not self:IsDefeated() and not IsGameOver() then
            local index = self:GetArmyIndex()
            local ok, why = pcall(function()
                ShareCap(self, options.ReforgedCapShare or 'allies')
                -- [U5] (bugs1, 2026-12-11; F-sim-442) an army its team recalled (/moho64ui/reforged/recall_sim.lua): its
                -- units go to the enemies with 'defectors', to the civilians with 'civilians', and with any other choice
                -- nowhere (the game's own end of a defeated army); its support commanders are never handed over either.
                local kept = Kept
                if self.ReforgedRecalled then
                    kept = Kept + categories.SUBCOMMANDER
                    if rule ~= 'defectors' and rule ~= 'civilians' then
                        LOG(string.format("Reforged: army %d is defeated at tick %d (recalled): nothing handed over", index, GetGameTick()))
                        return
                    end
                end
                local given, back, units, to = 0, 0, nil, nil
                if rule == 'allies' then
                    for _, u in Lent(index) do u.ReforgedGiver = nil end
                    to = Receivers(self, 'allies')
                    units = self:GetListOfUnits(categories.ALLUNITS - categories.COMMAND, false) or {}
                elseif rule == 'untildeath' then
                    back = GiveBack(self)
                    KillLent(index, nil, true, self)
                elseif rule == 'partial' then
                    back = GiveBack(self)
                    for _, u in Lent(index) do if EntityCategoryContains(Base, u) then u.ReforgedGiver = nil end end
                    KillLent(index, Base, false, self)
                    to = Receivers(self, 'allies')
                    units = self:GetListOfUnits(Base, false) or {}
                elseif rule == 'traitors' or rule == 'defectors' or rule == 'civilians' then
                    local killer = rule == 'traitors' and Killer(self)
                    to = rule == 'traitors' and (killer and { killer } or {}) or Receivers(self, rule == 'defectors' and 'enemies' or 'civilians')
                    if to[1] then
                        HandOver(Lent(index), { self })
                        units = self:GetListOfUnits(categories.ALLUNITS - kept, false) or {}
                    end
                else
                    return
                end
                if units and units[1] and to and to[1] then given = HandOver(units, to) end
                LOG(string.format("Reforged: army %d is defeated at tick %d (share: %s): %d units handed over to %s, %d given back",
                    index, GetGameTick(), tostring(rule), given, to and to[1] and ("army " .. to[1]:GetArmyIndex() .. " (" .. tostring(to[1].Nickname) .. ")" .. (to[2] and " and others" or "")) or "nobody", back))
            end)
            if not ok then WARN("Reforged: army " .. index .. "'s units could not all be handed over: " .. tostring(why)) end
        end
        return OnDefeatBeforeShare(self)
    end
end

-- 4. A player back in a battle under way (ours, 2026-12-02; the engine's rejoin, sim/lockstep.h): the stream's
--    ReforgedRestoreSource gives the army's command source back and calls OnReforgedRejoin on its brain. The AI that
--    took the army over (2. above) lets go of it: its thread ends, and the army is a human player's again. The AI's
--    orders already given stay until the player gives others. Every player's game, and the replay, does it at the same
--    beat. (The method is put on the taken-over brain itself: the game's Class takes no new field once made.)
do
    local function LetGo(self)
        local index = self:GetArmyIndex()
        -- ([takeover] 2026-12-10: a teammate who held it lets go of it: their source off the army; the army was never
        -- the AI's then)
        local mate = self.SC64Mate
        if self.SC64MateSource then
            SetCommandSource(index - 1, self.SC64MateSource, false)
            self.SC64Mate, self.SC64MateSource = nil, nil
            if not Sync.ReforgedTakeover then Sync.ReforgedTakeover = {} end
            table.insert(Sync.ReforgedTakeover, { army = index, what = 'back', by = mate })
        else
            if self.ReforgedThread then
                KillThread(self.ReforgedThread)
                self.ReforgedThread = nil
            end
            local ai = import('/moho64ui/reforged/ai.lua')
            local stop = rawget(ai, 'Stop')
            if stop then pcall(stop, self) end
            if (ScenarioInfo.Options or {}).SC64AITakeover == 'teammate' then
                if not Sync.ReforgedTakeover then Sync.ReforgedTakeover = {} end
                table.insert(Sync.ReforgedTakeover, { army = index, what = 'back' })
            end
        end
        self.BrainType = 'Human'
        self.SC64Reforged = nil
        self.SC64TakenOver = nil
        LOG("SupCom 64: army " .. index .. " (" .. tostring(self.Nickname) .. ") is its player's again at tick " .. GetGameTick()
            .. " (they rejoined)" .. (mate and ("; their teammate, army " .. mate .. ", lets go of it") or ""))
    end

    local AbandonedBeforeRejoin = AIBrain.AbandonedByPlayer
    AIBrain.AbandonedByPlayer = function(self)
        local result = AbandonedBeforeRejoin(self)
        if self.SC64TakenOver then self.OnReforgedRejoin = LetGo end
        return result
    end
end

-- 5. [takeover] (2026-12-10) A teammate who commands the army of a player who left (2. above, 'teammate') is defeated in
--    turn: before anything of theirs is handed over (3. above), each army they held goes on as if its player had just
--    left: their source off it, then the army's AbandonedByPlayer, which finds the next teammate still in the game (not
--    them: their source is the one that went) or else the AI. So no army is left commanded by a defeated player, and
--    Share on defeat never hands units to an army that nobody commands. Only the simulation's state decides.
do
    local OnDefeatBeforeHandOn = AIBrain.OnDefeat
    AIBrain.OnDefeat = function(self)
        local me = self:GetArmyIndex()
        if not IsGameOver() then
            for k = 1, table.getn(ArmyBrains) do
                local held = ArmyBrains[k]
                if held and held ~= self and held.SC64Mate == me and held.SC64MateSource and not held:IsDefeated() then
                    local index = held:GetArmyIndex()
                    local ok, why = pcall(function()
                        SetCommandSource(index - 1, held.SC64MateSource, false)
                        LOG("SupCom 64: army " .. me .. " (" .. tostring(self.Nickname) .. "), who held army " .. index
                            .. " for its player, is defeated at tick " .. GetGameTick() .. ": the army goes on")
                        held:AbandonedByPlayer()
                    end)
                    if not ok then WARN("SupCom 64: army " .. index .. " could not go on from army " .. me .. ": " .. tostring(why)) end
                end
            end
        end
        return OnDefeatBeforeHandOn(self)
    end
end

-- 6. [ui3] (2026-12-11, Q3-ui3) The enemies' economy kept from players while the game goes on (Reforged games). The
--    game's own score sync (SyncScores, every second) tells every player's interface every army's income, spending and
--    the mass and energy it has made, where a changed interface could show them. A player's game is now told zeros
--    there for the armies that are neither theirs nor their allies' (the tables' shape kept, as the score screen reads
--    them); a watcher's game, a replay, and every game once it is over (victory.lua's gameOver, set 3 s before the game
--    ends; the score screen shows the figures last told) are told them all. The original keeps no history of these (its
--    scoreaccum.lua keeps only the last), so the score screen at the end is whole. GetFocusArmy is each player's own,
--    and the check that the games stay the same leaves out the scripts' memory, so what each game is told may differ.
--    A Vanilla game: the game's own.
--    [hidescores] (2026-12-26, TODO 85, a player's wish) With the lobby's ReforgedScores = 'team' the rest goes the same way:
--    the score and every count of an enemy army are not told at all, and the interface's panel shows a dash for it
--    (ReforgedHidden; ui/data/stock/hook/lua/ui/game/score.lua).
do
    local SyncScoresBeforeKept = SyncScores
    local function Zeroed(t)
        for k, v in t do
            if type(v) == 'number' then t[k] = 0 elseif type(v) == 'table' then Zeroed(v) end
        end
    end
    function SyncScores()
        SyncScoresBeforeKept()
        if (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' then return end
        local focus = GetFocusArmy()
        if focus == -1 or SessionIsReplay() or IsGameOver() or import('/lua/victory.lua').gameOver then return end
        local hide = (ScenarioInfo.Options or {}).ReforgedScores == 'team' and not ScenarioInfo.campaignInfo
        for index, s in Sync.Score or {} do
            if hide and index ~= focus and not IsAlly(focus, index) then
                for _, part in s do if type(part) == 'table' then Zeroed(part) end end
                s.ReforgedHidden = true
            elseif index ~= focus and not IsAlly(focus, index) then
                if type(s.resources) == 'table' then Zeroed(s.resources) end
                if type(s.general) == 'table' then s.general.mass, s.general.energy = 0, 0 end
            end
        end
    end
end

-- 7. [bugs1] (2026-12-11) Watch after Defeat's simulation half (Reforged games). The interface's hook of
--    /lua/ui/game/gameresult.lua frees a defeated player's view over the whole map (the lobby's RemasterWatchAfterDefeat,
--    on unless chosen; only where observing is allowed) but the game's own script asks for it in vain while the player's
--    command source still commands his army: the engine refuses a free view then. So when a human army is defeated in a
--    game that allows observers, the command sources it began with are taken off it, at this beat on every player's game
--    and in the replay (the engine's SetCommandSource; no AbandonedByPlayer comes of it). Never for an army an AI or a
--    teammate holds (2. and 5. above), a campaign, a game that is over, or a Vanilla game.
-- 7b. [watch2] (PR-65, fairness online; Reforged games) While at least one ally is still in the game, a defeated player
--    keeps his seat on his dead army: the view stays that army's, which shows what its allies see together (vision and
--    radar), and the engine lets such a seat ask for no other army and no free view (RequestFocusArmyChecked). The seat
--    comes off, and the view over the whole map is freed, only when the whole team is out (or he had no allies): at the
--    defeat of the team's last army, for every defeated human of that team at once.
do
    local function SeatOff(brain)
        local index = brain:GetArmyIndex()
        local now, own = ReforgedArmySources(index - 1)
        local present = {}
        for _, src in now or {} do present[src] = true end
        for _, src in own or {} do
            if present[src] then SetCommandSource(index - 1, src, false) end
        end
        brain.SC64SeatOff = true
        brain.SC64WatchTeam = nil
        LOG("SupCom 64: army " .. index .. " (" .. tostring(brain.Nickname) .. ") is defeated: its player's seat is off the army (Watch after Defeat)")
    end
    local function AlliesLeft(brain)
        local me = brain:GetArmyIndex()
        for i, other in ArmyBrains do
            if other ~= brain and not ArmyIsCivilian(i) and IsAlly(me, i) and not other:IsDefeated() and not other.ReforgedTeamOut then
                return true
            end
        end
        return false
    end
    local OnDefeatBeforeSeat = AIBrain.OnDefeat
    AIBrain.OnDefeat = function(self)
        local result = OnDefeatBeforeSeat(self)
        local options = ScenarioInfo.Options or {}
        if options.ReforgedMode ~= 'vanilla' and options.AllowObservers == true and options.RemasterWatchAfterDefeat ~= 'off'
            and not ScenarioInfo.campaignInfo and not IsGameOver() and self.BrainType == 'Human'
            and not self.SC64TakenOver and not self.SC64MateSource then
            if AlliesLeft(self) then
                self.SC64WatchTeam = true
                LOG("SupCom 64: army " .. self:GetArmyIndex() .. " (" .. tostring(self.Nickname) .. ") is defeated: its player sees what the team sees (allies are still in)")
            else
                SeatOff(self)
            end
            -- (a team whose last army is out: every defeated teammate's view is freed now)
            for i, other in ArmyBrains do
                if other ~= self and other.SC64WatchTeam and not AlliesLeft(other) then SeatOff(other) end
            end
        end
        return result
    end
end

-- 8. [bugs1] (2026-12-11, U6: the end-of-game score screen's Chart, Graph and Dual pages; Reforged games) The score
--    over the game's time. Every 10 seconds of game time (a first sample at the start, a last one when the game ends)
--    each army's figures are read from the brain's own statistics, the ones the game's score sync is made of, and kept
--    in a table of the simulation: 33 numbers an army (score; units killed, built, lost, and their mass; mass and
--    energy made, income, spent, wasted; killed, built and lost of the commander, land, air, naval, structures and
--    experimentals). Past 400 samples every second one is dropped and the interval doubles. The table is read only: it
--    changes nothing of the game. It is handed to the interface once, when the game is over (victory.lua's gameOver, 3
--    seconds before the game ends, or the game's own end at once: IsGameOver), in Sync.ReforgedScoreHistory: a list of
--    { army, count, t = the samples' times, f = the 33 lists of the army's numbers }, one army a beat; so every player's
--    interface, a watcher's and a replay's gets the whole of it, enemies' economy included, only when the game is over.
--    A Vanilla game: no sampling, no sync.
do
    local Hist = { t = {}, a = {}, interval = 10, sent = false }
    local Classes = { 'COMMAND', 'LAND', 'AIR', 'NAVAL', 'STRUCTURE', 'EXPERIMENTAL' }
    local Fields = 33

    local function Sample(brain, v)
        local function S(name) return brain:GetArmyStat(name, 0.0).Value end
        v[1] = brain:CalculateScore()
        v[2], v[3], v[4] = S('Enemies_Killed'), S('Units_History'), S('Units_Killed')
        v[5], v[6], v[7] = S('Enemies_MassValue_Destroyed'), S('Units_MassValue_Built'), S('Units_MassValue_Lost')
        v[8], v[9], v[10], v[11] = S('Economy_TotalProduced_Mass'), S('Economy_Income_Mass'), S('Economy_TotalConsumed_Mass'), S('Economy_AccumExcess_Mass')
        v[12], v[13], v[14], v[15] = S('Economy_TotalProduced_Energy'), S('Economy_Income_Energy'), S('Economy_TotalConsumed_Energy'), S('Economy_AccumExcess_Energy')
        local n = 15
        for _, name in Classes do
            local cat = categories[name]
            v[n + 1] = brain:GetBlueprintStat('Enemies_Killed', cat)
            v[n + 2] = brain:GetBlueprintStat('Units_History', cat)
            v[n + 3] = brain:GetBlueprintStat('Units_Killed', cat)
            n = n + 3
        end
    end

    local function Take()
        local row = {}
        for index, brain in ArmyBrains do
            local v = {}
            Sample(brain, v)
            row[index] = v
        end
        local at = table.getn(Hist.t) + 1
        Hist.t[at] = GetGameTimeSeconds()
        for index, v in row do
            local a = Hist.a[index]
            if not a then
                a = {}
                for k = 1, Fields do a[k] = {} end
                Hist.a[index] = a
            end
            for k = 1, Fields do a[k][at] = v[k] or 0 end
        end
        if at > 400 then
            -- (every second sample goes, the first and the newest stay as far as an odd count allows)
            local keep = {}
            for i = 1, at, 2 do table.insert(keep, i) end
            local t2 = {}
            for k, i in keep do t2[k] = Hist.t[i] end
            Hist.t = t2
            for index, a in Hist.a do
                for f = 1, Fields do
                    local l2 = {}
                    for k, i in keep do l2[k] = a[f][i] end
                    a[f] = l2
                end
            end
            Hist.interval = Hist.interval * 2
        end
    end

    local function Send(index)
        local a = Hist.a[index]
        if not a then return end
        if not Sync.ReforgedScoreHistory then Sync.ReforgedScoreHistory = {} end
        table.insert(Sync.ReforgedScoreHistory, { army = index, count = table.getn(Hist.t), t = Hist.t, f = a })
    end

    local function SendAll()
        if Hist.sent then return end
        Hist.sent = true
        pcall(Take)
        for index, _ in Hist.a do Send(index) end
        LOG("SupCom 64: the score history is handed to the interface: " .. table.getn(Hist.t) .. " samples, every " .. Hist.interval .. " s at the end")
    end

    local function Run()
        local last = -1000
        while not Hist.sent do
            local now = GetGameTimeSeconds()
            if import('/lua/victory.lua').gameOver or IsGameOver() then
                SendAll()
                return
            end
            if now - last >= Hist.interval then
                local ok, why = pcall(Take)
                if not ok then WARN("SupCom 64: the score history could not be sampled: " .. tostring(why)) return end
                last = now
            end
            WaitSeconds(0.1)
        end
    end

    local CollectBeforeHistory = CollectCurrentScores
    function CollectCurrentScores()
        if (ScenarioInfo.Options or {}).ReforgedMode ~= 'vanilla' then ForkThread(Run) end
        return CollectBeforeHistory()
    end

    -- for the tests: the table as it is now
    ReforgedScoreHistoryState = function() return Hist end
end

-- 9. [ui3] (2026-12-12; F-ui-150, Reader R-q4 Q21 b) The AIs' text lines, in a Reforged game. An AI says a line to its enemies
--    when it is switched off (defeated: any AI, the game's own and ours, and one that took a player's army), and one to
--    everyone when it takes over the army of a player who left (2. above, SC64AITakeover 'on'). The simulation only says
--    that and when, in Sync.ReforgedAIChat { army, kind = 'lost' | 'took', pick } (the pick follows from the tick and the
--    army, so every player's game and every replay picks the same line and nothing of the game's state, its random numbers
--    included, is touched); the interface has the lines and posts them as chat lines (/moho64ui/reforged/taunts.lua).
--    Once an army. No campaign, no Vanilla game.
do
    local function Said(brain, kind)
        if not Sync.ReforgedAIChat then Sync.ReforgedAIChat = {} end
        local index = brain:GetArmyIndex()
        table.insert(Sync.ReforgedAIChat, { army = index, kind = kind, pick = GetGameTick() + index * 7 })
    end

    local OnDefeatBeforeSay = AIBrain.OnDefeat
    AIBrain.OnDefeat = function(self)
        local options = ScenarioInfo.Options or {}
        if options.ReforgedMode ~= 'vanilla' and self.BrainType == 'AI' and not self.ReforgedSaidLost and not self:IsDefeated()
            and not ScenarioInfo.campaignInfo then
            self.ReforgedSaidLost = true
            pcall(Said, self, 'lost')
        end
        return OnDefeatBeforeSay(self)
    end

    local AbandonedBeforeSay = AIBrain.AbandonedByPlayer
    AIBrain.AbandonedByPlayer = function(self)
        local wasHuman = self.BrainType == 'Human'
        local result = AbandonedBeforeSay(self)
        if (ScenarioInfo.Options or {}).ReforgedMode ~= 'vanilla' and wasHuman and self.BrainType == 'AI' and self.SC64TakenOver
            and not IsGameOver() and not ScenarioInfo.campaignInfo then
            pcall(Said, self, 'took')
        end
        return result
    end
end

-- [fixes] (2026-12-26; TODO 95) AIBrain becomes a class of its own that has the functions above in its definition. The game's
-- Class gives a class made from another the other's definition (its __spec), not what was put in its fields later
-- (/lua/system/class.lua; the same as in /lua/sim/Prop.lua's hook). A mod that makes its own AIBrain from this one (its
-- aibrain.lua is joined after ours) lost all of them: the LOUD and Reforged AIs were played by the game's own AI, and
-- no AI or teammate took over a player who left. Must stay the last part of this file.
do
    local Ours = AIBrain
    AIBrain = Class(Ours) {
        OnCreateAI = Ours.OnCreateAI,
        OnDefeat = Ours.OnDefeat,
        OnVictory = Ours.OnVictory,
        AbandonedByPlayer = Ours.AbandonedByPlayer,
    }
end
