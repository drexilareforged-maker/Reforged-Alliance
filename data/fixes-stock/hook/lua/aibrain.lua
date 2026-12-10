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
do
    local function Teammate(self)
        local me = self:GetArmyIndex()
        local best, bestHuman, bestCount
        for _, brain in ArmyBrains do
            local i = brain:GetArmyIndex()
            -- (ReforgedTeamOut: an army that decapitation is about to defeat with this one: our victory.lua hook)
            if i ~= me and not brain:IsDefeated() and not brain.ReforgedTeamOut and not ArmyIsCivilian(i) and IsAlly(me, i) then
                local human = brain.BrainType == 'Human'
                local count = table.getn(brain:GetListOfUnits(categories.ALLUNITS, false) or {})
                if not best or (human and not bestHuman) or (human == bestHuman and count > bestCount) then
                    best, bestHuman, bestCount = brain, human, count
                end
            end
        end
        return best
    end

    local OnDefeatBeforeShare = AIBrain.OnDefeat
    AIBrain.OnDefeat = function(self)
        local options = ScenarioInfo.Options or {}
        if options.ReforgedShare == 'allies' and options.ReforgedMode ~= 'vanilla' and not self:IsDefeated() and not IsGameOver() then
            local index = self:GetArmyIndex()
            local ok, why = pcall(function()
                local to = Teammate(self)
                if not to then return end
                local units = self:GetListOfUnits(categories.ALLUNITS - categories.COMMAND, false) or {}
                if not units[1] then return end
                local given = import('/lua/SimUtils.lua').TransferUnitsOwnership(units, to:GetArmyIndex()) or {}
                LOG(string.format("Reforged: army %d is defeated at tick %d: %d of its %d units go to its teammate, army %d (%s)",
                    index, GetGameTick(), table.getn(given), table.getn(units), to:GetArmyIndex(), tostring(to.Nickname)))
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
