categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
-- LOUD AI for Reforged: what the AI needs of the units (adapted from the LOUD project's unit scripts, credit in CREDITS).
-- /moho64ui/loud/unithooks.lua
--
-- The game's unit scripts are not replaced. /lua/sim/Unit.lua's hook (data/fixes-stock/hook/lua/sim/Unit.lua) has a
-- block that, only while a LOUD AI is in the game (ScenarioInfo.LoudBrains) and only for units of a LOUD brain, calls
-- the functions below. Every other unit, and every game without the LOUD AI, runs the game's scripts as before.

local AIUtils = import('/moho64ui/loud/ai/aiutilities.lua')
local LoudUtils = import('/moho64ui/loud/loudutilities.lua')

local ALLUNITS = categories.ALLUNITS
local FACTORIES = categories.FACTORY
local ENERGYPRODUCTION = categories.ENERGYPRODUCTION * categories.STRUCTURE
local HYDRO = categories.HYDROCARBON
local EXTRACTOR = categories.MASSEXTRACTION * categories.STRUCTURE
local MASSFAB = categories.MASSFABRICATION * categories.STRUCTURE
local SHIELD = categories.SHIELD * categories.STRUCTURE
local INTEL = (categories.RADAR + categories.SONAR + categories.OMNI) * categories.STRUCTURE
local AIRUNITS = categories.AIR * categories.MOBILE - categories.INSIGNIFICANTUNIT
local TRANSPORTS = categories.TRANSPORTFOCUS - categories.uea0203 -- (the UEF gunship carries both labels)
local AIRPADS = categories.AIRSTAGINGPLATFORM * categories.STRUCTURE
local TECH1, TECH2 = categories.TECH1, categories.TECH2

local MakePlatoon = moho.aibrain_methods.MakePlatoon
local AssignUnitsToPlatoon = moho.aibrain_methods.AssignUnitsToPlatoon
local PlatoonExists = moho.aibrain_methods.PlatoonExists

-- True for a unit of a LOUD brain (the flag is set when the unit is made)
function IsLoud(unit)
    return unit.SC64Loud and true or false
end

-- called when a unit of a LOUD brain is made (after the game's own OnCreate)
function OnCreate(unit, brain)
    unit.SC64Loud = true
    unit.PlatoonHandle = false
    if EntityCategoryContains(categories.MOBILE, unit) then
        -- [ferry] the room the unit takes in a transport (LOUD's MobileUnit.OnPreCreate): without it the AI's transport
        -- code refuses every airlift. (The engine fills in 1 where a blueprint names none.)
        unit.TransportClass = unit:GetBlueprint().Transport.TransportClass or false
    end
    if brain.CheatingAI then
        unit:ForkThread(AIUtils.ApplyCheatBuffs)
    end
end

function OnDestroy(unit)
    unit.PlatoonHandle = nil
end

-- the platoon a damaged unit belongs to is told, when it asks for help or retreats
function OnDamage(unit)
    local platoon = unit.PlatoonHandle
    if platoon and (platoon.CallForHelpAI or platoon.RetreatAI) then
        if (not platoon.DistressCall) and (not platoon.UnderAttack) then
            local brain = unit:GetAIBrain()
            if PlatoonExists(brain, platoon) and not platoon.UnderAttack then
                platoon:ForkThread(platoon.PlatoonUnderAttack, brain)
            end
        end
    end
end

local function AirProblem(unit)
    if not unit.InRefit and not unit.EventCallbacks['OnTransportDetach'] then
        LoudUtils.ProcessAirUnits(unit, unit:GetAIBrain())
    end
end

-- an AI's mass fabricator rests while energy is short or the mass store is full (LOUD's MassFabricationUnit)
local function MassFabThread(unit, brain)
    local on = true
    WaitTicks(50)
    while not unit.Dead do
        local energy, mass = brain:GetEconomyStoredRatio('ENERGY') * 100, brain:GetEconomyStoredRatio('MASS') * 100
        local trend = brain:GetEconomyTrend('ENERGY') * 10
        if on and (mass > 95 or (energy < 25 and trend < 700)) then
            on = false
            unit:OnProductionPaused()
        elseif not on and mass <= 95 and energy > 50 and trend > 350 then
            on = true
            unit:OnProductionUnpaused()
        end
        WaitTicks(41)
    end
end

-- called after the game's OnStopBeingBuilt
function OnStopBeingBuilt(unit)
    local brain = unit:GetAIBrain()
    local bp = unit:GetBlueprint()
    -- units with a sequence of enhancements: not the factories and subcommanders (the AI picks theirs elsewhere)
    if bp.Enhancements and bp.Enhancements.Sequence and brain.BrainType ~= 'Human'
        and not (EntityCategoryContains(categories.FACTORY, unit) or EntityCategoryContains(categories.SUBCOMMANDER, unit)) then
        if not unit.EnhancementsComplete and not unit.EnhanceThread then
            unit.EnhanceThread = unit:ForkThread(import('/moho64ui/loud/ai/aibehaviors.lua').FactorySelfEnhanceThread, brain.FactionIndex, brain)
        end
    end
    -- air units: damaged or out of fuel, the airpads' work (ProcessAirUnits); transports join the transport pool
    if brain.BrainType == 'AI' and brain.Nickname ~= 'civilian' and EntityCategoryContains(AIRUNITS, unit) then
        if EntityCategoryContains(TRANSPORTS, unit) then
            unit:ForkThread(import('/moho64ui/loud/ai/transportutilities.lua').AssignTransportToPool, brain)
        else
            unit.SC64LoudAir = true
            unit:AddUnitCallback(AirProblem, 'OnRunOutOfFuel') -- (a patrol sends a plane home with this when its fuel is low)
        end
    end
    if unit.SC64LoudBuffs then import('/moho64ui/loud/buff.lua').Shield(unit) end
    if brain.BrainType ~= 'Human' and EntityCategoryContains(MASSFAB, unit) and not EntityCategoryContains(categories.EXPERIMENTAL, unit) then
        unit:ForkThread(MassFabThread, brain)
    end
end

-- Unit.OnHealthChanged(new, old) of a unit marked SC64LoudAir: hurt below half, the airpads are told
function OnHealthChanged(unit, new, old)
    if unit.SC64LoudAir and not unit.InRefit and new < old and new < 0.5 then
        AirProblem(unit)
    end
end

function OnRunOutOfFuel(unit)
    if unit.SC64LoudAir then
        AirProblem(unit)
    end
end

-- [ferry] a unit on an airpad is marked (LOUD's AirStagingPlatformUnit): the AI does not pick a transport that stands there
function OnTransportAttach(pad, unit)
    if unit and EntityCategoryContains(AIRPADS, pad) then unit.Attached = true end
end

function OnTransportDetach(pad, unit)
    if unit then unit.Attached = nil end
    pad:DoUnitCallbacks('OnTransportDetach', unit) -- (LOUD's Unit does: an emptied transport goes back to its pool at once)
end

-- [ferry] an engineer that teleports: the AI waits while 'teleporting' and looks at 'teleported' right after it (LOUD's
-- Unit). The order's own state tells when it is over: it ends with every way a teleport can end, whichever script runs the
-- jump (Reforged's balance and teleport packages have their own).
local function TeleportWatch(unit, x, z)
    while not unit:IsDead() and unit:IsUnitState('Teleporting') do WaitTicks(1) end
    if unit:IsDead() then return end
    local p = unit:GetPosition()
    unit.teleported = VDist2(p[1], p[3], x, z) < 10
    unit.teleporting = nil
    if unit.teleported then import('/moho64ui/loud/signals.lua').OnTeleported(unit, p) end
    WaitTicks(10) -- (the AI looks every third tick; an old mark must not speak for a later teleport that is refused)
    unit.teleported = false
end

-- a structure's upgrade failed: it may take orders again (LOUD's UpgradingState)
function OnFailedToBuild(unit)
    if unit.Upgrading and EntityCategoryContains(categories.STRUCTURE, unit) then unit.Upgrading = nil end
end

function OnTeleportUnit(unit, location)
    if unit.SC64LoudTeleport then KillThread(unit.SC64LoudTeleport) end
    unit.teleporting = true
    unit.teleported = false
    unit.SC64LoudTeleport = unit:ForkThread(TeleportWatch, location[1], location[3])
end

-- a weapon's callback list (the game's weapons have none). LOUD's weapons run it in OnWeaponFired, after a whole salvo has
-- left (a bomber's bombs are out); the game calls OnWeaponFired at the same place and does nothing there. OnFire would be
-- too early, and it belongs to the weapon's state of the moment.
function AddWeaponCallback(weapon, fn, cbtype)
    if cbtype ~= 'OnWeaponFired' then return end
    weapon.SC64LoudFired = weapon.SC64LoudFired or {}
    for _, had in weapon.SC64LoudFired do if had == fn then return end end
    table.insert(weapon.SC64LoudFired, fn)
    if weapon.SC64LoudFiredHook then return end
    weapon.SC64LoudFiredHook = true
    local before = weapon.OnWeaponFired
    weapon.OnWeaponFired = function(self)
        if before then before(self) end
        for _, cb in self.SC64LoudFired do cb(self, self.unit) end
    end
end

-------------------------------------------------------------------------------------------------------------------
-- Methods the AI calls on units (added to Unit by the hook)

Methods = {}

-- a structure's self upgrade: a thread per kind of structure, with the limits of the economy it waits for
Methods.LaunchUpgradeThread = function(unit, brain)
    if not unit.SC64Loud or not EntityCategoryContains(categories.STRUCTURE, unit) then return end
    local SelfUpgradeThread = import('/moho64ui/loud/ai/aibehaviors.lua').SelfUpgradeThread
    local PlatoonCallForHelpAI = import('/moho64ui/loud/platoon.lua').Platoon.PlatoonCallForHelpAI
    local faction = brain.FactionIndex
    local checkrate, initialdelay

    local function Platoon1(name, threat)
        -- each of these gets a platoon of its own, so that it can call for help
        local p = MakePlatoon(brain, name .. tostring(unit.EntityID), 'none')
        p.BuilderName = name .. tostring(unit.EntityID)
        p.MovementLayer = 'Land'
        p.UsingTransport = true -- never reviewed in a merge
        AssignUnitsToPlatoon(brain, p, {unit}, 'Support', 'none')
        p:ForkThread(PlatoonCallForHelpAI, brain, threat)
    end

    if EntityCategoryContains(FACTORIES, unit) then
        checkrate, initialdelay = 15, 90
        if EntityCategoryContains(TECH2, unit) then checkrate, initialdelay = 14, 110 end
        -- after 30 minutes a factory has no delay and checks faster
        if (brain.CycleTime or 0) > 1800 then checkrate, initialdelay = 12, 1 end
        if not unit.UpgradeThread then
            unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, 1.001, 1, 9999, 9999, checkrate, initialdelay, true, ScenarioInfo.DisplayFactoryBuilds)
        end
    end

    if EntityCategoryContains(ENERGYPRODUCTION, unit) and not unit.UpgradeThread then
        if EntityCategoryContains(TECH2, unit) then
            unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, 1, 0.75, 9999, 1.4, 15, 120, true, ScenarioInfo.StructureUpgradeDialog)
        else
            unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, 0.88, 0.75, 9999, 1.4, 14, 90, true, ScenarioInfo.StructureUpgradeDialog)
        end
    end

    if EntityCategoryContains(HYDRO, unit) then
        Platoon1('HYDROPlatoon', 1.5)
        if not unit.UpgradeThread then
            if EntityCategoryContains(TECH1, unit) then
                unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, 0.88, 0.75, 9999, 1.4, 15, 90, true, ScenarioInfo.StructureUpgradeDialog)
            else
                unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, 1, 0.82, 9999, 1.5, 15, 120, true, ScenarioInfo.StructureUpgradeDialog)
            end
        end
    end

    if EntityCategoryContains(EXTRACTOR, unit) then
        Platoon1('MEXPlatoon', 1.5)
        if not unit.UpgradeThread then
            if EntityCategoryContains(TECH1, unit) then
                unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, .66, 1.007, 9999, 9999, 13.5, 40, true, ScenarioInfo.StructureUpgradeDialog)
            else
                unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, .7, 1.008, 1.8, 9999, 14, 75, true, ScenarioInfo.StructureUpgradeDialog)
            end
        end
    end

    if EntityCategoryContains(MASSFAB, unit) then
        Platoon1('FABPlatoon', 5)
        if not unit.UpgradeThread then
            unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, .75, 1.007, 1.6, 9999, 16, 75, true, ScenarioInfo.StructureUpgradeDialog)
        end
    end

    if EntityCategoryContains(SHIELD, unit) and not unit.UpgradeThread then
        unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, 1.008, 1.0115, 9999, 9999, 24, 150, false, ScenarioInfo.StructureUpgradeDialog)
    end

    if EntityCategoryContains(INTEL, unit) and not unit.UpgradeThread then
        unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, 1.009, 1.0115, 9999, 9999, 24, 150, false, ScenarioInfo.StructureUpgradeDialog)
    end

    -- any other structure that has an upgrade
    local upgrades = __blueprints[unit.BlueprintID].General.UpgradesTo
    if upgrades and upgrades ~= '' and not unit.UpgradeThread then
        unit.UpgradeThread = unit:ForkThread(SelfUpgradeThread, faction, brain, 1.01, 1.03, 9999, 9999, 36, 300, false, ScenarioInfo.StructureUpgradeDialog)
    end

    if unit.UpgradeThread and unit.Trash then unit.Trash:Add(unit.UpgradeThread) end
    if unit.EnhanceThread and unit.Trash then unit.Trash:Add(unit.EnhanceThread) end
end

-- called (as a callback of the new unit) when a structure's upgrade is finished: the new structure may upgrade again
Methods.OnUpgradeComplete = function(unit)
    local brain = unit:GetAIBrain()
    if unit.LaunchUpgradeThread then
        unit:LaunchUpgradeThread(brain)
    end
end

-- an engineer that joins an engineer manager (EM): what it does when its work ends or fails
Methods.SetupEngineerCallbacks = function(eng, EM)
    if not (eng and not eng.Dead) then return end
    local FIND = string.find

    local function Next(unit, ok)
        local p = unit.PlatoonHandle
        if p and p.PlanName and FIND(p.PlanName, 'EngineerBuild') then
            p:ProcessBuildCommand(unit, ok)
        end
    end

    local EngineerBuildDone = function(unit, finishedUnit)
        if unit.PlatoonHandle and unit.PlatoonHandle.PlanName then
            -- the built unit is acknowledged even when the engineer that began it died and another finished it
            if not finishedUnit.ConstructionCompleted then
                EM:UnitConstructionFinished(eng, finishedUnit)
            end
            if unit.IssuedBuildCommand and finishedUnit:GetFractionComplete() == 1 then
                if not unit.NotBuildingThread then
                    Next(unit, true)
                end
            end
        end
    end
    local EngineerCaptureDone = function(unit) Next(unit, false) end
    local EngineerFailedCapture = function(unit) Next(unit, false) end
    local EngineerFailedToBuild = function(unit)
        if unit.PlatoonHandle and unit.PlatoonHandle.PlanName and not unit.NotBuildingThread and unit.IssuedBuildCommand then
            Next(unit, true)
        end
    end
    local EngineerStartBeingCaptured = function(unit)
        if unit.PlatoonHandle then
            local p = unit.PlatoonHandle
            p:SetAIPlan('ReturnToBaseAI', p:GetBrain())
        end
    end

    eng:AddOnUnitBuiltCallback(EngineerBuildDone, ALLUNITS)
    eng:AddOnStartBuildCallback(EM.UnitConstructionStarted, FACTORIES * categories.STRUCTURE)
    eng:AddUnitCallback(EngineerCaptureDone, 'OnStopCapture')
    eng:AddUnitCallback(EngineerFailedCapture, 'OnFailedCapture')
    eng:AddUnitCallback(EngineerFailedToBuild, 'OnFailedToBuild')
    eng:AddUnitCallback(EngineerStartBeingCaptured, 'OnStartBeingCaptured')
end
