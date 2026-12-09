-- [supcom-fork] Our layer on the original game's own scripts (SupCom 64 step 7, 2026-11-30). Joined to the end of
-- /lua/aibrain.lua with the engine's script fixes, so live games and their replays have it alike.
--
-- 1. The Reforged AI (ours: /moho64ui/reforged/ai.lua). An army whose lobby AI key begins with "reforged" is not
--    given the game's own AI: its brain is set up as the game sets up any brain (the shared part, the economy's
--    state), and the Reforged AI is started on it. It has no skirmish systems of the game's (SkirmishSystems stays
--    unset, so ScenarioUtilities.InitializeArmies starts none).
--
-- 2. An AI takes over a player who leaves (step 6 task F; the user: "have an AI take over someones spot if they leave
--    or disconnect"). When the last player who commands an army is gone, the lockstep ends their command source on
--    every player's game at the same beat and the engine calls the army's AbandonedByPlayer; the game's own rule then
--    defeats the army. With the lobby option SC64AITakeover = 'on' a human army goes on under the Reforged AI
--    instead, from the army as it stands.
do
    local ReforgedAI = '/moho64ui/reforged/ai.lua'

    -- (2026-12-06, the user: "a toggle ... to play vanilla FA without my additional scripts. So it will be reforged or
    -- vanilla": the lobby's ReforgedMode. In a Vanilla game a Reforged AI's key, should one reach it, plays the game's
    -- own AI of about its strength; the launcher offers only the game's own AIs there)
    local VanillaAI = { reforged_novice = 'easy', reforged_apprentice = 'medium', reforged = 'medium', reforged_intermediate = 'medium',
        reforged_advanced = 'adaptive', reforged_extreme = 'adaptive' }
    -- (2026-12-08, the user: "our reforged ai is broken and causing the game to crash after sometime ... remove the
    -- reforged AI for now. We will bring it back once fixed": a build whose interface files hold reforged/out.lua never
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

    local GameAbandoned = AIBrain.AbandonedByPlayer
    AIBrain.AbandonedByPlayer = function(self)
        local options = ScenarioInfo.Options or {}
        if AIOut or options.SC64AITakeover ~= 'on' or options.ReforgedMode == 'vanilla' or IsGameOver() or self.BrainType ~= 'Human' or self:IsDefeated() then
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

-- 3. Share on defeat (ours, 2026-12-01; the user: "write up some scripts to replace the FAF scripts that were removed so
--    we can get those functions back. Just make sure it's your own scripts"). With the lobby option ReforgedShare =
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
        if self.ReforgedThread then
            KillThread(self.ReforgedThread)
            self.ReforgedThread = nil
        end
        local ai = import('/moho64ui/reforged/ai.lua')
        local stop = rawget(ai, 'Stop')
        if stop then pcall(stop, self) end
        self.BrainType = 'Human'
        self.SC64Reforged = nil
        self.SC64TakenOver = nil
        LOG("SupCom 64: army " .. index .. " (" .. tostring(self.Nickname) .. ") is its player's again at tick " .. GetGameTick() .. " (they rejoined)")
    end

    local AbandonedBeforeRejoin = AIBrain.AbandonedByPlayer
    AIBrain.AbandonedByPlayer = function(self)
        local result = AbandonedBeforeRejoin(self)
        if self.SC64TakenOver then self.OnReforgedRejoin = LetGo end
        return result
    end
end
