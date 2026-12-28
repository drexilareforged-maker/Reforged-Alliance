-- LOUD AI for Reforged: starts the LOUD AI on an army's brain (LOUD AI by Sprouto and the LOUD team; see CREDITS).
-- Called by the game's brain script (data/fixes-stock/hook/lua/aibrain.lua) for the lobby key 'loud', in Reforged games
-- only. The original game's AIBrain class stays as it is: LOUD's own methods (brainmethods.lua, as LOUD wrote them)
-- and the few of ours below are put on this one army's brain, and its platoons are made from LOUD's Platoon class
-- (the brain's PlatoonClass field, which the engine's MakePlatoon reads). Written for this project from LOUD's OnCreateAI.

import('/moho64ui/loud/core.lua').Prepare()
local Methods = import('/moho64ui/loud/brainmethods.lua').Methods

local factions = { 'UEF', 'Aeon', 'Cybran', 'Seraphim' }

-- the lobby's adaptive choice as LOUD numbers it: 1 fixed, 2 feedback, 3 time, 4 both
local function ActNumber(setup)
    local v = setup and setup.ACT
    if v == nil then v = (ScenarioInfo.Options or {}).LOUDAdaptive end
    if type(v) == 'string' then
        local m = { off = 1, fixed = 1, feedback = 2, ratio = 2, time = 3, both = 4 }
        return m[v] or tonumber(v) or 1
    end
    return tonumber(v) or 1
end

local function Strength(setup)
    local m = setup and tonumber(setup.Mult)
    if not m then m = tonumber((ScenarioInfo.Options or {}).LOUDMult) end
    return m or 1.0
end

-- the brain methods of ours that replace or wrap the game's
local Own = {}

-- the game's own OnDefeat does the rest (the army out of the game, its units given away or killed)
function Own.OnDefeat(self)
    local base = self.LoudBaseOnDefeat
    local ok, why = pcall(function() import('/moho64ui/loud/brain.lua').ShutDown(self) end)
    if not ok then WARN("LOUD AI: shutting down " .. tostring(self.Nickname) .. ": " .. tostring(why)) end
    return base(self)
end

-- what LOUD's OnDefeat does to the AI's own state: managers, threads and pools are taken apart
function ShutDown(self)
    if not self.BuilderManagers or self.BrainType == 'Human' then return end
    LoudDebug("*AI DEBUG Shutting down AI " .. tostring(self.Nickname))
    local LU = import('/moho64ui/loud/loudutilities.lua')
    -- [louddefeat] (2026-12-24, TODO 80) its watching threads (intel, distress, paths, bases, economy) and its platoons'
    -- end first: they went on over what is taken apart below and stopped with script errors one after the other
    if self.Trash then self.Trash:Destroy() end
    for _, p in self:GetPlatoonsList() or {} do
        if p.Trash then p.Trash:Destroy() end
    end
    self.AirRatio, self.LandRatio, self.NavalRatio = nil, nil, nil
    self.BadReclaimables = nil
    self.BaseAlertSounded = nil
    self.BaseExpansionUnderway = nil
    self.CurrentPlan = nil
    if self.ConditionsMonitor then
        if self.ConditionsMonitor.Trash then self.ConditionsMonitor.Trash:Destroy() end
        self.ConditionsMonitor:Destroy()
        self.ConditionsMonitor = nil
    end
    for k, v in self.BuilderManagers do
        if ScenarioInfo.DisplayBaseNames or self.DisplayBaseNames or v.MarkerID then
            ForkThread(LU.RemoveBaseMarker, self, k, v.MarkerID)
            v.MarkerID = nil
        end
        if v.RallyPoints then LU.RemoveBaseRallyPoints(self, v.BaseName, v.BaseType, v.RallyPointRadius) end
        if v.EngineerManager then v.EngineerManager:SetEnabled(self, false) end
        if v.FactoryManager then v.FactoryManager:SetEnabled(self, false) end
        if v.PlatoonFormManager then v.PlatoonFormManager:SetEnabled(self, false) end
        if v.FactoryManager then v.FactoryManager:Destroy() v.FactoryManager.BuilderData = nil end
        if v.PlatoonFormManager then v.PlatoonFormManager:Destroy() v.PlatoonFormManager.BuilderData = nil end
        if v.EngineerManager then v.EngineerManager:Destroy() v.EngineerManager.BuilderData = nil end
        v.PrimaryLandAttackBase, v.PrimarySeaAttackBase = nil, nil
        self.BuilderManagers[k] = nil
    end
    self.LastPrimaryLandAttackBase, self.LastPrimarySeaAttackBase = nil, nil
    self.MainBaseDead, self.NumBases, self.NumBasesLand, self.NumBasesNaval = nil, nil, nil, nil
    self.PrimaryLandAttackBase, self.PrimaryLandAttackBaseDistance = nil, nil
    self.PrimarySeaAttackBase, self.PrimarySeaAttackBaseDistance = nil, nil
    for _, name in { 'PathCacheThread', 'WaveThread', 'DrawPlanThread', 'AttackPlanMonitorThread', 'EnemyPickerThread' } do
        if self[name] then KillThread(self[name]) self[name] = nil end
    end
    self.PathCache = nil
    self.AttackPlan, self.EcoData, self.EnemyData, self.PathRequests = nil, nil, nil, nil
    self.PlatoonTemplates = nil
    -- [louddefeat] (empty, not gone. The ping list: the game's SpawnPing asks every ally's brain, the defeated ones' too, for
    -- it; without one it stopped there before it let the next ping through, and no player's ping worked for the rest of the
    -- game. The other two: a unit's own thread may still look into them until the unit is gone)
    self.PingCallbackList = {}
    self.IL = { HiPri = {}, LowPri = {}, LastScoutHi = false, LastScoutHiCount = 0, LastAirScoutHi = false,
        LastAirScoutHiCount = 0, LastAirScoutMust = false, MustScout = {} }
    self.PlatoonDistress = { AlertSounded = false, Platoons = {} }
    if self.RefuelPool then self:DisbandPlatoon(self.RefuelPool) end
    if self.StructurePool then self:DisbandPlatoon(self.StructurePool) end
    if self.TransportPool then self:DisbandPlatoon(self.TransportPool) end
    if self.ArmyPool and self.ArmyPool.AIThread then
        KillThread(self.ArmyPool.AIThread)
        if self.ArmyPool.Trash then self.ArmyPool.Trash:Destroy() end
        self:DisbandPlatoon(self.ArmyPool)
    end
    self.ArmyPool, self.RefuelPool, self.StructurePool, self.TransportPool, self.TransportSlotTable = nil, nil, nil, nil, nil
end

-- the AI is not a human's: a player who leaves is no business of it
function Own.AbandonedByPlayer(self)
    return self.LoudBaseAbandoned(self)
end

-- The original's scripts mark the place where a unit of this army dies as dangerous (MobileUnit.OnKilled in defaultunits.lua), up to
-- a hundred turns of the map long. LOUD's do not: they take a killed enemy's threat away instead (signals.lua). LOUD's own scripts
-- and signals.lua use the engine's method itself, not this one.
function Own.AssignThreatAtPosition(self)
end

-- Start the LOUD AI on this brain (the army the lobby gave the key 'loud').
function Start(self, planName)
    import('/moho64ui/loud/core.lua').Prepare()

    -- what the game's own brain sets up for any AI
    self:CreateBrainShared(planName)
    self:InitializeEconomyState()
    self.UnitBuiltTriggerList = self.UnitBuiltTriggerList or {}
    self.FactoryAssistList = self.FactoryAssistList or {}

    -- LOUD's methods, then ours over them
    self.LoudBaseOnDefeat = self.OnDefeat
    self.LoudBaseAbandoned = self.AbandonedByPlayer
    for k, v in Methods do self[k] = v end
    for k, v in Own do self[k] = v end

    -- LOUD's platoons for this army: the engine makes them from this class; the pool already made is moved to it
    local LoudPlatoon = import('/moho64ui/loud/platoon.lua').Platoon
    self.PlatoonClass = LoudPlatoon
    local pool = self:GetPlatoonUniquelyNamed('ArmyPool')
    if pool then setmetatable(pool, LoudPlatoon) end

    self.BrainType = 'AI'
    self.SC64Loud = true
    self.LoudThreat = true -- (the engine's threat maps and platoon sums take LOUD's numbers for this army: threat.lua)
    self.ArmyIndex = self:GetArmyIndex()
    self.FactionIndex = self:GetFactionIndex()
    self.FactionName = factions[self.FactionIndex]
    self.BuilderManagers = {}
    self.PingCallbackList = {}
    self.PlatoonTemplates = {}
    self.AirBias, self.AirRatio, self.AirProdRatio = 1, 0.01, 1
    self.LandBias, self.LandRatio, self.LandProdRatio = 1, 0.01, 1
    self.NavalRatio, self.NavalProdRatio, self.SubBias = 0.01, 1, 1

    -- every AI is a "cheating AI": the lobby's strength (Mult) is its bonus, never changed afterwards
    self.CheatingAI = true
    local setup = ScenarioInfo.ArmySetup[self.Name]
    self.Personality = setup.AIPersonality
    local m = Strength(setup)
    self.CheatValue = math.min(math.max(0.1, m), 99)
    self.Adaptive = ActNumber(setup)
    if self.Adaptive == 2 or self.Adaptive == 4 then self.FeedbackCheat = 0 end
    if self.Adaptive == 3 or self.Adaptive == 4 then self.TimeCheat = 0 end

    ScenarioInfo.LoudBrains = ScenarioInfo.LoudBrains or {}
    table.insert(ScenarioInfo.LoudBrains, self)

    -- the plan thread (base set-up, then the units of the pool go to the managers) and the adaptive subscription
    ForkThread(import('/moho64ui/loud/ai/aiarchetype-managerloader.lua').ExecutePlan, self)
    import('/moho64ui/loud/loudutilities.lua').SubscribeToACT(self)
    LOG("LOUD AI: army " .. self.ArmyIndex .. " (" .. tostring(self.Nickname) .. ") starts, strength " .. self.CheatValue ..
        ", adaptive " .. tostring(self.Adaptive == nil and 'off' or self.Adaptive))
end
