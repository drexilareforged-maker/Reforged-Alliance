-- [supcom-fork] Reclaim labels (ours, 2026-12-01): a prop partly reclaimed tells the interface what it holds now, when
-- the reclaimer stops (the engine moves a prop's fraction as it is reclaimed and calls no script of the prop's; the
-- reclaimer's OnStopReclaim comes with the prop as its target). Joined to the end of /lua/sim/Unit.lua with the engine's
-- script fixes. Unit becomes a class of its own made from the game's, as /lua/sim/Prop.lua's hook explains: only so
-- do the unit classes made from this module's Unit afterwards (defaultunits.lua and the rest) have it. The rest is
-- /lua/sim/Prop.lua's hook.
do
    local UnitBeforeLabels = Unit
    Unit = Class(UnitBeforeLabels) {
        OnStopReclaim = function(self, target)
            if target and IsProp(target) and not target:BeenDestroyed() then
                local note = import('/lua/sim/Prop.lua').ReforgedNoteReclaim
                if note then note(target) end
            end
            return UnitBeforeLabels.OnStopReclaim(self, target)
        end,
    }
end

-- [supcom-fork] Notify (ours, 2026-12-01; the QoL list's "Notify": allies see a message when a commander's upgrade
-- starts or ends). A commander's enhancement work tells the interface: Sync.ReforgedNotify, a list of { army, unit (its
-- blueprint), work (the enhancement's name), what = 'start' | 'done' | 'stopped' }. The interface shows it to the
-- army's allies and to observers (our hook of /lua/UserSync.lua, /moho64ui/reforged/hud.lua), as the player's
-- Options allow. Nothing of the simulation changes. A class of its own made from the game's Unit, as the reclaim
-- labels' above.
-- [ui3] (2026-12-11, Q3-ui3, F-ui-068) Also support commanders' upgrades; each note of an upgrade also has the unit's
-- entity id (`id`, for the label over it while it upgrades: /moho64ui/reforged/notify.lua) and, when done, the seconds
-- it took (`took`). And the start of the constructions allies may want to hear of: { army, unit, kind = 'experimental'
-- (an experimental), 'tech' (a factory's upgrade to tech 2 or 3) or 'other' (a strategic missile launcher or a tech 3
-- artillery), what = 'start' }, and what = 'cancelled' when it is given up or destroyed before it is finished. A
-- player's game is told only of their own army and their allies while the game goes on; a watcher's game, a replay,
-- and every game once the game is over (IsGameOver, or victory.lua's gameOver) of every army. GetFocusArmy is each
-- player's own, and the check that the games stay the same leaves out the scripts' memory. Nothing in a Vanilla game:
-- no note, and nothing kept on the units.
do
    local UnitBeforeNotify = Unit

    local function Reforged() return (ScenarioInfo.Options or {}).ReforgedMode ~= 'vanilla' end

    local function Tell(note)
        local focus = GetFocusArmy()
        if not (focus == -1 or note.army == focus or IsAlly(focus, note.army) or SessionIsReplay() or IsGameOver()
            or import('/lua/victory.lua').gameOver) then return end
        if not Sync.ReforgedNotify then Sync.ReforgedNotify = {} end
        table.insert(Sync.ReforgedNotify, note)
    end

    local function Note(self, work, what)
        if type(work) ~= 'string' or not Reforged() or not EntityCategoryContains(categories.COMMAND + categories.SUBCOMMANDER, self) then return end
        local bp = self:GetBlueprint()
        if not (bp.Enhancements and bp.Enhancements[work]) or string.find(work, 'Remove$') then return end
        local now, took = GetGameTimeSeconds(), nil
        self.ReforgedWorkBegan = self.ReforgedWorkBegan or {}
        local began = self.ReforgedWorkBegan[work]
        if what == 'start' then
            self.ReforgedWorkBegan[work] = now
        else
            -- (an end is told once, and only of work whose start was: an enhancement given by a script, such as a
            -- preset's, tells nothing)
            if not began then return end
            if what == 'done' then took = now - began end
            self.ReforgedWorkBegan[work] = nil
        end
        Tell({ army = self:GetArmy(), unit = bp.BlueprintId, id = self:GetEntityId(), work = work, what = what, took = took })
    end

    -- ([ui3]) what kind of construction allies hear of, if any
    local function Kind(self, builder)
        if EntityCategoryContains(categories.EXPERIMENTAL, self) then return 'experimental' end
        if EntityCategoryContains(categories.STRUCTURE * categories.FACTORY * (categories.TECH2 + categories.TECH3), self)
            and builder and EntityCategoryContains(categories.FACTORY, builder) then return 'tech' end
        if EntityCategoryContains(categories.STRUCTURE * categories.STRATEGIC * categories.TECH3
            * (categories.NUKE + categories.ARTILLERY), self) then return 'other' end
    end

    Unit = Class(UnitBeforeNotify) {
        OnWorkBegin = function(self, work)
            local result = UnitBeforeNotify.OnWorkBegin(self, work)
            Note(self, work, 'start')
            return result
        end,
        OnWorkEnd = function(self, work)
            local result = UnitBeforeNotify.OnWorkEnd(self, work)
            Note(self, work, 'done')
            return result
        end,
        -- ([ui3] the game's own WorkingState has an OnWorkEnd of its own, which a state's lookup puts before the
        -- class's above, so a finished upgrade was never told: it is told here, when the state's OnWorkEnd fits it)
        CreateEnhancement = function(self, enh)
            local result = UnitBeforeNotify.CreateEnhancement(self, enh)
            Note(self, enh, 'done')
            return result
        end,
        OnWorkFail = function(self, work)
            local result = UnitBeforeNotify.OnWorkFail(self, work)
            Note(self, work, 'stopped')
            return result
        end,
        OnStartBeingBuilt = function(self, builder, layer)
            local result = UnitBeforeNotify.OnStartBeingBuilt(self, builder, layer)
            local kind = not self.ReforgedBuildKind and Reforged() and Kind(self, builder)
            if kind then
                self.ReforgedBuildKind = kind
                Tell({ army = self:GetArmy(), unit = self:GetBlueprint().BlueprintId, kind = kind, what = 'start' })
            end
            return result
        end,
        OnStopBeingBuilt = function(self, builder, layer)
            if self.ReforgedBuildKind then self.ReforgedBuildEnded = true end  -- (finished: no 'cancelled' later)
            return UnitBeforeNotify.OnStopBeingBuilt(self, builder, layer)
        end,
        OnDestroy = function(self)
            local kind = self.ReforgedBuildKind
            if kind and not self.ReforgedBuildEnded then
                self.ReforgedBuildEnded = true
                Tell({ army = self:GetArmy(), unit = self:GetBlueprint().BlueprintId, kind = kind, what = 'cancelled' })
            end
            return UnitBeforeNotify.OnDestroy(self)
        end,
    }
end

-- [r17-2a] (round 17 step 2a, item 2) The game's own fault, which bites the
-- Reforged AI: ConstructionUnit.OnUnpaused (defaultunits.lua 1580-1583) starts the build effects again on
-- self:GetUnitBeingBuilt() whatever became of that unit. An engineer paused on a structure that is destroyed meanwhile
-- (an unfinished structure nobody works on decays away) and then unpaused forks CreateBuildEffects on the destroyed
-- unit, and the Cybran build bots' IssueGuard (effectutilities.lua 445, "Invalid target set in IssueGuard") and the UEF
-- beams (effectutilities.lua 165, "Game object has been destroyed") raise. The Reforged AI's stall manager
-- (eco/stall.lua) pauses engineers and lets them go when their build is lost, so its Cybran and UEF games had them: 17
-- of the 29 script errors of the matrix r17-perf. Now no build effects start on a unit already destroyed (or none);
-- nothing else changes.
do
    local UnitBeforeEffects = Unit
    Unit = Class(UnitBeforeEffects) {
        StartBuildingEffects = function(self, unitBeingBuilt, order)
            if not unitBeingBuilt or unitBeingBuilt:BeenDestroyed() then return end
            return UnitBeforeEffects.StartBuildingEffects(self, unitBeingBuilt, order)
        end,
    }
end

-- [cmd] Support commander presets (2026-12-11, task AQ item 1; the clean-room notes sim-p1.md F-sim-008). A unit
-- whose blueprint has ReforgedPreset (made by the Reforged blueprint layer, data/fixes-stock/rules/30-presets.lua, in a
-- Reforged game only) is fitted with its preset's enhancements one tick after it is finished, in the listed order,
-- through the game's own CreateEnhancement (weapons, shields, intel, build rate and parts, as an enhancement finished
-- by hand; the blueprint's cost holds theirs, so nothing is charged). The tick's wait lets stealth and cloak take
-- hold. Dead by then: nothing. While it is built, its model shows only its preset's parts. Every other unit, and every
-- unit of a Vanilla game, is untouched.
do
    local UnitBeforePresets = Unit

    local function PresetOf(self)
        local p = self:GetBlueprint().ReforgedPreset
        if type(p) == 'table' and type(p.Enhancements) == 'table' then return p end
        return nil
    end

    -- the preset's parts on the model: every enhancement's part hidden, then the preset's own shown
    local function ShowParts(self, p)
        local all = self:GetBlueprint().Enhancements or {}
        local function Bones(list, show)
            for _, b in list or {} do
                if self:IsValidBone(b) then
                    if show then self:ShowBone(b, true) else self:HideBone(b, true) end
                end
            end
        end
        for _, e in all do
            if type(e) == 'table' then Bones(e.HideBones, false) end
        end
        for _, name in p.Enhancements do
            local e = all[name]
            if e then
                Bones(e.ShowBones, true)
                Bones(e.HideBones, false)
            end
        end
    end

    Unit = Class(UnitBeforePresets) {
        OnStartBeingBuilt = function(self, builder, layer)
            local result = UnitBeforePresets.OnStartBeingBuilt(self, builder, layer)
            local p = PresetOf(self)
            if p then
                local ok, why = pcall(ShowParts, self, p)
                if not ok then WARN('Reforged presets: the parts of ' .. tostring(self:GetBlueprint().BlueprintId) .. ': ' .. tostring(why)) end
            end
            return result
        end,

        OnStopBeingBuilt = function(self, builder, layer)
            local result = UnitBeforePresets.OnStopBeingBuilt(self, builder, layer)
            local p = PresetOf(self)
            if p and not self.ReforgedPresetFitted then
                self.ReforgedPresetFitted = true
                self:ForkThread(function(unit)
                    WaitTicks(1)
                    if unit.Dead or unit:BeenDestroyed() then return end
                    local all = unit:GetBlueprint().Enhancements or {}
                    for _, name in p.Enhancements do
                        if all[name] and not unit.Dead then unit:CreateEnhancement(name) end
                    end
                end)
            end
            return result
        end,
    }
end

-- [ui3] (2026-12-11, Q3-ui3, F-ui-090) A nuke launched, told to the team. When a nuke launcher makes its missile
-- (NukeCreatedAtUnit, called by the weapon as the missile is made, before it counts the silo's missile off) the
-- simulation says where it is aimed: Sync.ReforgedNuke = { { army, x, y, z, unit = the launcher's blueprint,
-- id = the launcher's entity id } }. A player's game is told only of their own army's and their allies' launches while the
-- game goes on, never an enemy's; a watcher's game (the focus on nobody), a replay and every game once the game is over
-- (IsGameOver, or victory.lua's gameOver) of every army's. GetFocusArmy is each player's own, and the check that the games
-- stay the same leaves out the scripts' memory, so what each game is told may differ; nothing in the simulation changes.
-- The interface shows the marker (/moho64ui/reforged/nukemarker.lua). A Vanilla game: nothing told.
do
    local UnitBeforeNukeMarker = Unit
    Unit = Class(UnitBeforeNukeMarker) {
        NukeCreatedAtUnit = function(self)
            if (ScenarioInfo.Options or {}).ReforgedMode ~= 'vanilla' and self:GetNukeSiloAmmoCount() > 0 then
                local army = self:GetArmy()
                local focus = GetFocusArmy()
                if focus == -1 or army == focus or IsAlly(focus, army) or SessionIsReplay() or IsGameOver()
                    or import('/lua/victory.lua').gameOver then
                    for i = 1, self:GetWeaponCount() do
                        local weapon = self:GetWeapon(i)
                        local bp = weapon and weapon:GetBlueprint()
                        if bp and bp.NukeWeapon then
                            local at = weapon:GetCurrentTargetPos()
                            if at then
                                if not Sync.ReforgedNuke then Sync.ReforgedNuke = {} end
                                table.insert(Sync.ReforgedNuke, { army = army, x = at[1], y = at[2], z = at[3],
                                    unit = self:GetBlueprint().BlueprintId, id = self:GetEntityId() })
                            end
                            break
                        end
                    end
                end
            end
            return UnitBeforeNukeMarker.NukeCreatedAtUnit(self)
        end,
    }
end

-- [ui3] (2026-12-11, Q3-ui3, F-ui-155) A commander killed by an ally. When a commander dies and the unit or shot that
-- killed it belongs to another army allied with its own, the simulation says so once: Sync.ReforgedTeamKill = { { victim,
-- killer (army numbers), time (game seconds) } }. Told as the nuke markers are: a player's game gets it for their own army and
-- their allies' while the game goes on; a watcher's game, a replay and every game once it is over get all. The interface
-- opens the Team kill window for the victim's player and a note for the rest (/moho64ui/reforged/teamkill.lua). Only read;
-- nothing in the simulation changes. A Vanilla game: nothing told.
do
    local UnitBeforeTeamKill = Unit
    Unit = Class(UnitBeforeTeamKill) {
        OnKilled = function(self, instigator, type, overkillRatio)
            if (ScenarioInfo.Options or {}).ReforgedMode ~= 'vanilla' and not self.ReforgedTeamKillTold
                and EntityCategoryContains(categories.COMMAND, self) then
                local victim = self:GetArmy()
                local killer = instigator and instigator.GetArmy and instigator:GetArmy()
                if killer and killer ~= victim and IsAlly(victim, killer) then
                    self.ReforgedTeamKillTold = true
                    local focus = GetFocusArmy()
                    if focus == -1 or victim == focus or IsAlly(focus, victim) or SessionIsReplay() or IsGameOver()
                        or import('/lua/victory.lua').gameOver then
                        if not Sync.ReforgedTeamKill then Sync.ReforgedTeamKill = {} end
                        table.insert(Sync.ReforgedTeamKill, { victim = victim, killer = killer, time = GetGameTimeSeconds() })
                    end
                end
            end
            return UnitBeforeTeamKill.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
end

-- [loudai2] (2026-12-20) The LOUD AI's needs of the units (ours, adapted from the LOUD project's unit scripts with its
-- developer's permission; /moho64ui/loud/unithooks.lua). Only while an army plays the LOUD AI (ScenarioInfo.LoudBrains,
-- set when its brain is made) and only for units of such an army (their SC64Loud flag, set when the unit is made): the
-- platoon a unit belongs to, the cheat buffs, the airpads' work, a structure's own upgrades. Every other unit, and every
-- game without the LOUD AI, runs the game's scripts as before. A class of its own made from the game's Unit, as above.
-- (the methods the AI calls on units, LaunchUpgradeThread, OnUpgradeComplete and SetupEngineerCallbacks, are on the
-- class for every game: nothing but the LOUD AI calls them)
do
    local UnitBeforeLoud = Unit
    local function Hooks() return import('/moho64ui/loud/unithooks.lua') end

    Unit = Class(UnitBeforeLoud) {
        OnCreate = function(self)
            UnitBeforeLoud.OnCreate(self)
            if ScenarioInfo.LoudBrains then
                -- (every unit, the enemy's too: the AI keeps its notes of units by these)
                local brain = self:GetAIBrain()
                self.EntityID = self:GetEntityId()
                self.BlueprintID = self:GetBlueprint().BlueprintId
                if self.Army == nil then self.Army = self:GetArmy() end
                self.ArmyIndex = brain and brain.ArmyIndex or self:GetArmy()
                self.CacheLayer = self:GetCurrentLayer()
                if EntityCategoryContains(categories.STRUCTURE, self) then
                    local x, y, z = self:GetPositionXYZ()
                    self.CachePosition = { x, y, z } -- (a structure's place does not change)
                end
                if brain and brain.SC64Loud then Hooks().OnCreate(self, brain) end
            end
        end,

        OnLayerChange = function(self, new, old)
            UnitBeforeLoud.OnLayerChange(self, new, old)
            if ScenarioInfo.LoudBrains then
                self.CacheLayer = new
                if new == 'Land' and self.SC64Loud then
                    import('/moho64ui/loud/signals.lua').OnLanded(self)
                    if old ~= 'None' then import('/moho64ui/loud/buff.lua').Landed(self) end
                end
            end
        end,

        -- (LOUD's ShieldIsOn, for its AI: a shield that recharges after it was shot down or lost its power still counts as on; only one that
        -- is switched off, or none, is off. The game's own ShieldIsOn stays as it is.)
        LoudShieldIsOn = function(self)
            local s = self.MyShield
            return s and (s:IsOn() or (s.OffHealth or -1) < 0) or false
        end,

        -- (a plane's sight is set back to the blueprint's when it takes off: the AI's bonus is put back on it, as in LOUD)
        OnMotionVertEventChange = function(self, new, old)
            UnitBeforeLoud.OnMotionVertEventChange(self, new, old)
            if self.SC64Loud and not self.Dead and (new == 'Up' or new == 'Top') then import('/moho64ui/loud/buff.lua').Sight(self) end
        end,

        -- (any army's unit: the LOUD AIs among its enemies are told)
        OnKilled = function(self, instigator, type, overkillRatio)
            if ScenarioInfo.LoudBrains then import('/moho64ui/loud/signals.lua').OnKilled(self) end
            return UnitBeforeLoud.OnKilled(self, instigator, type, overkillRatio)
        end,

        OnDestroy = function(self)
            if self.SC64Loud then Hooks().OnDestroy(self) end
            return UnitBeforeLoud.OnDestroy(self)
        end,

        OnDamage = function(self, instigator, amount, vector, damageType)
            if self.SC64Loud then Hooks().OnDamage(self) end
            return UnitBeforeLoud.OnDamage(self, instigator, amount, vector, damageType)
        end,

        OnStopBeingBuilt = function(self, builder, layer)
            UnitBeforeLoud.OnStopBeingBuilt(self, builder, layer)
            if self.SC64Loud then Hooks().OnStopBeingBuilt(self) end
        end,

        OnHealthChanged = function(self, new, old)
            UnitBeforeLoud.OnHealthChanged(self, new, old)
            if self.SC64LoudAir then Hooks().OnHealthChanged(self, new, old) end
        end,

        OnRunOutOfFuel = function(self)
            UnitBeforeLoud.OnRunOutOfFuel(self)
            if self.SC64LoudAir then Hooks().OnRunOutOfFuel(self) end
        end,

        OnGotFuel = function(self)
            UnitBeforeLoud.OnGotFuel(self)
            if self.SC64LoudBuffs then import('/moho64ui/loud/buff.lua').Move(self) end
        end,

        OnTransportAttach = function(self, attachBone, unit)
            UnitBeforeLoud.OnTransportAttach(self, attachBone, unit)
            if self.SC64Loud then Hooks().OnTransportAttach(self, unit) end
        end,

        OnTransportDetach = function(self, attachBone, unit)
            UnitBeforeLoud.OnTransportDetach(self, attachBone, unit)
            if self.SC64Loud then Hooks().OnTransportDetach(self, unit) end
        end,

        OnFailedToBuild = function(self)
            UnitBeforeLoud.OnFailedToBuild(self)
            if self.SC64Loud then Hooks().OnFailedToBuild(self) end
        end,

        -- (whoever reclaims it: the AI neither upgrades nor repairs a unit that is being taken apart)
        OnStartReclaim = function(self, target)
            UnitBeforeLoud.OnStartReclaim(self, target)
            if ScenarioInfo.LoudBrains and target and IsUnit(target) then target.BeingReclaimed = true end
        end,

        OnStopReclaim = function(self, target)
            UnitBeforeLoud.OnStopReclaim(self, target)
            if ScenarioInfo.LoudBrains and target and target.BeingReclaimed and IsUnit(target) then target.BeingReclaimed = false end
        end,

        OnTeleportUnit = function(self, teleporter, location, orientation)
            UnitBeforeLoud.OnTeleportUnit(self, teleporter, location, orientation)
            if self.SC64Loud then Hooks().OnTeleportUnit(self, location) end
        end,

        -- (the AI's callbacks come in types the game's units have no list for: the list is made when the first is added)
        AddUnitCallback = function(self, fn, cbtype)
            if ScenarioInfo.LoudBrains and fn and self.EventCallbacks and not self.EventCallbacks[cbtype] then
                self.EventCallbacks[cbtype] = {}
            end
            return UnitBeforeLoud.AddUnitCallback(self, fn, cbtype)
        end,

        AddOnUnitBuiltCallback = function(self, fn, category)
            if ScenarioInfo.LoudBrains and fn and self.EventCallbacks and not self.EventCallbacks.OnUnitBuilt then
                self.EventCallbacks.OnUnitBuilt = {}
            end
            return UnitBeforeLoud.AddOnUnitBuiltCallback(self, fn, category)
        end,

        AddOnStartBuildCallback = function(self, fn, category)
            if ScenarioInfo.LoudBrains and fn and self.EventCallbacks and not self.EventCallbacks.OnStartBuild then
                self.EventCallbacks.OnStartBuild = {}
            end
            return UnitBeforeLoud.AddOnStartBuildCallback(self, fn, category)
        end,

        GetCachePosition = function(self)
            return self.CachePosition or self:GetPosition()
        end,

        LaunchUpgradeThread = function(self, brain)
            return Hooks().Methods.LaunchUpgradeThread(self, brain)
        end,

        OnUpgradeComplete = function(self)
            return Hooks().Methods.OnUpgradeComplete(self)
        end,

        SetupEngineerCallbacks = function(self, EM)
            return Hooks().Methods.SetupEngineerCallbacks(self, EM)
        end,
    }
end

-- [m28] (2026-12-29) The built-in M28 reads UnitId (the blueprint's id) and EntityId off units, also off one just begun: set here
-- before anything else of the unit runs. Only in a game with that mod; no other game gets a class or a field more.
for _, m in __active_mods or {} do
    if m.uid == '7b0d2c54-1f7e-4c1b-9a35-m28reforged332' then
        local UnitBeforeM28 = Unit
        Unit = Class(UnitBeforeM28) {
            OnPreCreate = function(self)
                self.UnitId = self:GetBlueprint().BlueprintId
                self.EntityId = self:GetEntityId()
                return UnitBeforeM28.OnPreCreate(self)
            end,
        }
        break
    end
end
