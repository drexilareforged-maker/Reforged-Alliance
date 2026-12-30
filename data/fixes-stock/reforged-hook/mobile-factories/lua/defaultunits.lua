-- [reforged-rules] (2026-12-11, builder fact) Mobile factories build through a factory of their own (clean-room sim.md
-- group D: F-sim-374, 375 in part), package "mobile-factories": joined to the end of /lua/defaultunits.lua in a
-- Reforged game only. The factories' blueprints (<id>f, made from the helper zxa0002) are rules/53-mobile-factories.lua's;
-- they name the class below (bp.ScriptModule, bp.ScriptClass). The seven units' own scripts (this package's
-- units/<id>/<id>_script.lua) make their factory and do what is theirs: where the unit being built sits, its roll-off
-- or the carrier's storage, building only where the unit may.
--   * The factory: attached to its unit (through a plain entity on the unit's bone, just behind the unit), its model hidden, it cannot be damaged, killed, reclaimed or targeted, holds
--     its ground (fire state 2) and leaves no wreck. Its unit and it are each other's creator (the interface finds the
--     factory of a selected unit by it).
--   * Every 2 ticks its work progress is copied onto its unit (the unit's progress bar shows the build).
--   * Its start, stop and failed builds go to its unit. After a finished build it stays busy, its queue blocked, until
--     its unit says it is idle again (after the roll-off or the storing); a failed one leaves it idle at once.
--   * Paused or unpaused, it pauses or unpauses its unit, and the other way round (the repeat queue is the
--     interface's: the simulation has no way to set it).
--   * Destroyed, it destroys an unfinished unit in it. Its unit killed: the unfinished unit is let go and killed (by
--     the unit's killer, who is credited its mass times its health share as veterancy), then the factory is destroyed.
--   * A carrier's auto-deploy is told to its owner's and allies' interfaces while the game goes on, and to every
--     interface for a watcher, a replay or once the game is over (Sync.ReforgedAutoDeploy[entity id] = true | false).
do
    -- how far behind its unit's middle a factory stands: 1 past the back of the unit's collision box (the same sum
    -- places the factory's selection box in rules/53-mobile-factories.lua)
    function ReforgedExFacBehind(bp)
        return (bp.SizeZ or 0) * 0.5 - (bp.CollisionOffsetZ or 0) + 1
    end

    ReforgedExternalFactoryUnit = Class(FactoryUnit) {
        -- [bigmodel] (2026-12-13, PR-49) Its model is its unit's mesh at the factory's own scale (1.6, rules/53), many
        -- times the unit's. The game's own /lua/defaultunits.lua showed it again (ShowBone(0, ...) from a thread its
        -- unit class forks, seen on the UEF factories: the Fatboy's and the Atlantis'): a second, giant Fatboy or
        -- Atlantis over the real one, under the pointer and selected by a click there, with its rings. Now every bone
        -- is hidden, one by one, when it is made and when it is finished, and ShowBone does nothing on it.
        ReforgedHideAll = function(self)
            local n = self:GetBoneCount() or 0
            for i = 0, n - 1 do self:HideBone(i, false) end
        end,

        ShowBone = function(self, bone, children) end,

        OnStopBeingBuilt = function(self, builder, layer)
            FactoryUnit.OnStopBeingBuilt(self, builder, layer)
            self:ReforgedHideAll()
        end,

        OnCreate = function(self)
            FactoryUnit.OnCreate(self)
            self:ReforgedHideAll()
            self:SetCanTakeDamage(false)
            self:SetCanBeKilled(false)
            self:SetReclaimable(false)
            self:SetDoNotTarget(true)
            self:SetIsValidTarget(false)
            self:SetFireState(2)
        end,

        -- (the unit's own script calls this once the factory is made). The factory hangs on a plain entity on the
        -- unit's bone, not on the unit itself, so the unit's own scripts letting go of what is on its build bone
        -- (DetachAll) never let go of the factory. The entity stands just behind the unit's collision box: a factory
        -- starts nothing while an idle unit's box meets the spot where it stands (the engine's site test, as the
        -- original's), and an idle mobile factory would hold its own factory up.
        ReforgedAttach = function(self, parent, bone)
            self.ReforgedParent = parent
            for _, m in __active_mods or {} do  -- [m28] the built-in M28 finds the unit of a factory module by this field
                if m.uid == '7b0d2c54-1f7e-4c1b-9a35-m28reforged332' then self.Parent = parent end
            end
            local anchor = import('/lua/sim/Entity.lua').Entity({ Owner = parent })
            parent.Trash:Add(anchor)
            anchor:AttachBoneTo(-1, parent, bone or 0)
            anchor:SetParentOffset({ 0, 0, -ReforgedExFacBehind(parent:GetBlueprint()) })
            self.ReforgedAnchor = anchor
            self:AttachBoneTo(-2, anchor, -1)
            self:SetCreator(parent)
            parent:SetCreator(self)
            self:ForkThread(self.ReforgedProgressThread)
        end,

        ReforgedProgressThread = function(self)
            while not self:BeenDestroyed() do
                local p = self.ReforgedParent
                if not p or p:BeenDestroyed() or p.Dead then return end
                p:SetWorkProgress(self:GetWorkProgress() or 0)
                self:ReforgedFollowRally()
                WaitTicks(2)
            end
        end,

        -- [gameplay4] (2026-12-19, Discord 12-16: units built inside a Fatboy ran to the spot where it was built) The
        -- engine gives every factory an initial rally point, a fixed place in the world made when the factory is
        -- (SetUpInitialRally); a factory that is carried about has to have it follow. While the factory's first rally
        -- point is still the one the engine (or this function) made, and its unit has moved more than 4 since, the
        -- rally queue is cleared and the rally point made again 15 behind the unit, where a finished unit with no order
        -- is sent too (ReforgedExFacFinished). A rally point the player set instead (the queue's first) is never
        -- touched; one shift-queued behind the made one goes with it.
        ReforgedFollowRally = function(self)
            local r = self:GetRallyPoint()
            if type(r) ~= 'table' then return end   -- none yet
            local at = self:GetPosition()
            local d = self.ReforgedDefaultRally
            if not d then
                -- (the engine's own, made at the birth: nobody has had time to set one)
                self.ReforgedDefaultRally = { x = r[1], z = r[3], fx = at[1], fz = at[3] }
            elseif math.abs(d.x - r[1]) < 0.05 and math.abs(d.z - r[3]) < 0.05 then
                local dx, dz = at[1] - d.fx, at[3] - d.fz
                local p = self.ReforgedParent
                if dx * dx + dz * dz > 16 and p and not p.Dead and not p:BeenDestroyed() then
                    local to = p:CalculateWorldPositionFromRelative({ 0, 0, -15 })
                    IssueClearFactoryCommands({ self })
                    IssueFactoryRallyPoint({ self }, to)
                    self.ReforgedDefaultRally = { x = to[1], z = to[3], fx = at[1], fz = at[3] }
                end
            end
        end,

        OnStartBuild = function(self, unitBeingBuilt, order)
            FactoryUnit.OnStartBuild(self, unitBeingBuilt, order)
            local p = self.ReforgedParent
            if p and not p.Dead and p.ReforgedExFacStartBuild then p:ReforgedExFacStartBuild(self, unitBeingBuilt, order) end
        end,

        -- (where the unit being built sits is its unit's: ReforgedExFacStartBuild)
        BuildingState = State(FactoryUnit.BuildingState) {
            Main = function(self) end,
        },

        OnStopBuild = function(self, unitBeingBuilt, order)
            StructureUnit.OnStopBuild(self, unitBeingBuilt, order)
            self.BuildingUnit = false
            local u = unitBeingBuilt
            local done = u and not u:BeenDestroyed() and not u.Dead and u:GetFractionComplete() >= 1
            local p = self.ReforgedParent
            self:SetBusy(true)
            self:SetBlockCommandQueue(true)
            if done and p and not p.Dead and p.ReforgedExFacFinished then
                p:ReforgedExFacFinished(self, u, order)
            else
                if p and not p.Dead and p.ReforgedExFacFailed then p:ReforgedExFacFailed(self, u) end
                self:ForkThread(function(f)
                    WaitTicks(1)
                    f:ReforgedIdle()
                end)
            end
        end,

        OnFailedToBuild = function(self)
            FactoryUnit.OnFailedToBuild(self)
            local p = self.ReforgedParent
            if p and not p.Dead and p.ReforgedExFacFailed then p:ReforgedExFacFailed(self, self.UnitBeingBuilt) end
        end,

        -- its unit says it may build again
        ReforgedIdle = function(self)
            if self:BeenDestroyed() then return end
            self:SetBusy(false)
            self:SetBlockCommandQueue(false)
            ChangeState(self, self.IdleState)
        end,

        OnPaused = function(self)
            FactoryUnit.OnPaused(self)
            local p = self.ReforgedParent
            if p and not p.Dead and not p:IsPaused() then p:SetPaused(true) end
        end,

        OnUnpaused = function(self)
            FactoryUnit.OnUnpaused(self)
            local p = self.ReforgedParent
            if p and not p.Dead and p:IsPaused() then p:SetPaused(false) end
        end,

        OnDestroy = function(self)
            local u = self.UnitBeingBuilt
            if u and not u:BeenDestroyed() and not u.Dead and u:GetFractionComplete() < 1 then u:Destroy() end
            FactoryUnit.OnDestroy(self)
        end,

        CreateWreckage = function(self, overkillRatio) end,
    }

    -- The helpers the seven units' scripts call. ------------------------------------------------------------------

    -- makes the unit's factory (its blueprint's Reforged.ExternalFactory) and attaches it at the bone; once
    function ReforgedExFacCreate(parent, bone)
        local bp = parent:GetBlueprint()
        local fid = bp.Reforged and bp.Reforged.ExternalFactory
        if not fid or parent.ReforgedExternalFactory then return parent.ReforgedExternalFactory end
        local pos = parent:GetPosition()
        local f = CreateUnitHPR(fid, parent:GetArmy(), pos[1], pos[2], pos[3], 0, 0, 0)
        if not f then return nil end
        parent.ReforgedExternalFactory = f
        parent.Trash:Add(f)
        f:ReforgedAttach(parent, bone)
        if parent:IsPaused() then f:SetPaused(true) end
        return f
    end

    -- the unit's factory, while it lives
    function ReforgedExFacOf(parent)
        local f = parent.ReforgedExternalFactory
        if f and not f:BeenDestroyed() then return f end
        return nil
    end

    -- the unit killed (F-sim-375): the unfinished unit is let go and killed by the unit's killer, who is credited its
    -- mass times its health share as veterancy (the balance's mass veterancy, when a live enemy unit killed it), then
    -- the factory goes. (A unit that can carry others, as the Fatboy and the carriers can, has what hangs on it killed
    -- by the engine before its OnKilled, in its own name: the unit being built may be dead already here, its health
    -- as it was, and the credit is still its killer's.)
    function ReforgedExFacParentKilled(parent, instigator)
        local f = ReforgedExFacOf(parent)
        if not f then return end
        f:SetBusy(true)
        f:SetBlockCommandQueue(true)
        local u = f.UnitBeingBuilt
        if u and not u:BeenDestroyed() and u:GetFractionComplete() < 1 then
            local max = u:GetMaxHealth() or 0
            local worth = 0
            if max > 0 then worth = (u:GetBlueprint().Economy.BuildCostMass or 0) * (u:GetHealth() or 0) / max end
            u:DetachFrom(true)
            if not u.Dead then u:Kill(instigator, 'Normal', 0) end
            if worth > 0 and instigator and IsUnit(instigator) and not instigator:BeenDestroyed() and not instigator.Dead
                and IsEnemy(parent:GetArmy(), instigator:GetArmy()) and instigator.ReforgedAddVetMass then
                instigator:ReforgedAddVetMass(worth)
            end
        end
        f:Destroy()
    end

    -- the unit paused or unpaused: its factory too
    function ReforgedExFacPaused(parent, paused)
        local f = ReforgedExFacOf(parent)
        if f and f:IsPaused() ~= paused then f:SetPaused(paused) end
    end

    -- building allowed or not (F-sim-376, 378): off clears the factory's queue
    function ReforgedExFacAllow(parent, allowed)
        local f = ReforgedExFacOf(parent)
        if not f then return end
        if allowed then
            f:RemoveBuildRestriction(categories.ALLUNITS)
        else
            f:AddBuildRestriction(categories.ALLUNITS)
            IssueClearCommands({ f })
        end
        f:RequestRefreshUI()
    end

    -- The carriers (F-sim-377): a finished aircraft goes into the carrier's storage, unless the storage is full or
    -- the carrier's auto-deploy is on; then it is let go behind the carrier and follows the rally point. Stored units
    -- have their orders cleared a tick later.
    function ReforgedExFacStore(parent, f, unit, behind)
        unit:DetachFrom(true)
        if not parent.ReforgedAutoDeploy and parent:TransportHasAvailableStorage() then
            parent:AddUnitToStorage(unit)
            parent:ForkThread(function()
                WaitTicks(1)
                if not unit:BeenDestroyed() and not unit.Dead then IssueClearCommands({ unit }) end
            end)
        else
            unit:ShowBone(0, true)
            IssueMoveOffFactory({ unit }, parent:CalculateWorldPositionFromRelative({ 0, 0, -(behind or 20) }))
        end
        parent:RequestRefreshUI()
        f:ReforgedIdle()
    end

    -- What this client's interface may hear of (the score board's rule): while the game goes on, a player's interface
    -- hears of its own army's units and its allies' alone; a watcher, a replay and, once the game is over, every
    -- player hear of every unit's. GetFocusArmy is this client's own and no part of the game: the Sync table goes to
    -- this client's interface alone, so every client's simulation stays the same.
    local function SeenHere(army)
        local focus = GetFocusArmy()
        if focus == -1 or SessionIsReplay() or IsGameOver() then return true end
        return army == focus or IsAlly(focus, army)
    end

    -- auto-deploy on or off (F-sim-377), told to the interfaces that may hear of it (SeenHere)
    function ReforgedExFacSetAutoDeploy(parent, on)
        on = on and true or false
        if (parent.ReforgedAutoDeploy or false) == on then return end
        parent.ReforgedAutoDeploy = on or nil
        if SeenHere(parent:GetArmy()) then
            Sync.ReforgedAutoDeploy = Sync.ReforgedAutoDeploy or {}
            Sync.ReforgedAutoDeploy[parent:GetEntityId()] = on
        end
    end

    -- The Fatboy's death (F-sim-376): five blasts one after another at its bones nearest its killer (nearest its middle
    -- without one), each knocking over the trees within 2 to 5 of it, some set burning (a 'Fire' blow, then 'Force',
    -- to the props alone: an area blow would take health from every unit near, allies included).
    local function TreesHit(self, pos, radius)
        local x, z = pos[1], pos[3]
        for _, e in GetReclaimablesInRect(x - radius, z - radius, x + radius, z + radius) or {} do
            if IsProp(e) and not e:BeenDestroyed() and e.OnDamage then
                local p = e:GetPosition()
                local dx, dz = p[1] - x, p[3] - z
                local d = math.sqrt(dx * dx + dz * dz)
                if d <= radius then
                    if d > 0.01 then dx, dz = dx / d, dz / d else dx, dz = 1, 0 end
                    e:OnDamage(self, 1, { dx, 0, dz }, 'Fire')
                    if not e:BeenDestroyed() then e:OnDamage(self, 1, { dx, 0, dz }, 'Force') end
                end
            end
        end
    end

    local function DeathBlasts(self, instigator)
        if self:BeenDestroyed() then return end
        local from = nil
        if instigator and IsUnit(instigator) and not instigator:BeenDestroyed() then from = instigator:GetPosition() end
        from = from or self:GetPosition()
        local list = {}
        for i = 0, (self:GetBoneCount() or 1) - 1 do
            local p = self:GetPosition(i)
            local dx, dz = p[1] - from[1], p[3] - from[3]
            table.insert(list, { bone = i, d = dx * dx + dz * dz })
        end
        table.sort(list, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return a.bone < b.bone
        end)
        local explosion = import('/lua/defaultexplosions.lua')
        for k = 1, math.min(5, table.getn(list)) do
            if self:BeenDestroyed() then return end
            local bone = list[k].bone
            explosion.CreateDefaultHitExplosionAtBone(self, bone, 1.5 + Random())
            TreesHit(self, self:GetPosition(bone), 2 + 3 * Random())
            self.ReforgedDeathBlasts = k
            WaitTicks(2 + math.floor(3 * Random()))
        end
    end
    -- The seven units' classes: Base (the unit's own class) with its factory, by kind:
    --   'fatboy'  (F-sim-376): the unit being built sits on the build bone; finished, it slides off the back and is
    --             let go to follow the factory's rally and orders (moved off behind when it has none); on the
    --             seabed the factory may not build (its queue cleared), back on land it may again;
    --   'carrier' (F-sim-377: the three carriers, the Atlantis, the CZAR): the aircraft being built is hidden on the
    --             build bone; finished, it is stored or let go (ReforgedExFacStore);
    --   'tempest' (F-sim-378): the unit being built sits on the deck; finished, it is ordered 2 x max(SizeX, SizeZ, 6)
    --             behind and let go, and the factory waits 21 ticks; dived, the Tempest and its factory may not
    --             build, surfaced both may again.
    -- Every kind: paused or unpaused with its factory; killed, its unfinished unit dies (F-sim-375); an unload order
    -- that lets go of the unit being built (a carrier's deploy) attaches it again (F-sim-376).
    function ReforgedExFacParent(Base, kind)
        local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
        -- (the unit being built, attached where it is built: hidden in a carrier, on the deck of a Tempest)
        local function Seat(self, unit)
            unit:AttachBoneTo(-2, self, self.BuildAttachBone or 0)
            if kind == 'carrier' then
                unit:HideBone(0, true)
            elseif kind == 'tempest' then
                -- (the original's places on the deck)
                local off = 2.5
                if EntityCategoryContains(categories.ENGINEER + categories.uas0102 + categories.uas0103, unit) then
                    off = 1
                elseif EntityCategoryContains(categories.TECH2 - categories.ENGINEER, unit) then
                    off = 3
                elseif EntityCategoryContains(categories.uas0203, unit) then
                    off = 1.5
                end
                unit:SetParentOffset({ 0, 0, off })
            end
        end
        local c = {
            OnStopBeingBuilt = function(self, builder, layer)
                Base.OnStopBeingBuilt(self, builder, layer)
                ReforgedExFacCreate(self, 0)
                if kind == 'fatboy' and self:GetCurrentLayer() == 'Seabed' then ReforgedExFacAllow(self, false) end
                if kind == 'tempest' and layer ~= 'Water' then ReforgedExFacAllow(self, false) end
            end,

            OnKilled = function(self, instigator, type, overkillRatio)
                ReforgedExFacParentKilled(self, instigator)
                Base.OnKilled(self, instigator, type, overkillRatio)
                if kind == 'fatboy' then ForkThread(DeathBlasts, self, instigator) end
            end,

            OnTransportDetach = function(self, attachBone, unit)
                Base.OnTransportDetach(self, attachBone, unit)
                local f = ReforgedExFacOf(self)
                if not f or not Alive(unit) or f.UnitBeingBuilt ~= unit or unit:GetFractionComplete() >= 1 then return end
                self:ForkThread(function(self)
                    WaitTicks(1)
                    if Alive(self) and Alive(unit) and ReforgedExFacOf(self) == f and f.UnitBeingBuilt == unit
                        and unit:GetFractionComplete() < 1 and unit:GetParent() == unit then
                        Seat(self, unit)
                    end
                end)
            end,

            OnPaused = function(self)
                Base.OnPaused(self)
                ReforgedExFacPaused(self, true)
            end,

            OnUnpaused = function(self)
                Base.OnUnpaused(self)
                ReforgedExFacPaused(self, false)
            end,

            ReforgedExFacStartBuild = function(self, f, unit, order)
                if not Alive(unit) then return end
                Seat(self, unit)
                if kind == 'fatboy' then
                    if self.PrepareToBuildManipulator then self.PrepareToBuildManipulator:SetRate(self.PrepareToBuildAnimRate or 5) end
                    local slider = self.AttachmentSliderManip
                    if slider then
                        slider:SetGoal(0, unit:GetBlueprint().SizeY or 0, 0)
                        slider:SetSpeed(-1)
                    end
                end
            end,

            ReforgedExFacFinished = function(self, f, unit, order)
                if kind == 'carrier' then
                    ReforgedExFacStore(self, f, unit, 20)
                elseif kind == 'tempest' then
                    local bp = unit:GetBlueprint()
                    local behind = 2 * math.max(bp.SizeX or 0, bp.SizeZ or 0, 6)
                    IssueMoveOffFactory({ unit }, self:CalculateWorldPositionFromRelative({ 0, 0, -behind }))
                    unit:DetachFrom(true)
                    f:ForkThread(function(f)
                        WaitTicks(21)
                        f:ReforgedIdle()
                    end)
                else
                    self:ForkThread(function(self)
                        local slider = self.AttachmentSliderManip
                        if slider then
                            slider:SetSpeed(10)
                            slider:SetGoal(0, 0, 17)
                            WaitFor(slider)
                            slider:SetGoal(0, -3, 17)
                            WaitFor(slider)
                        end
                        if Alive(unit) then
                            unit:DetachFrom(true)
                            -- (it follows the factory's rally and orders, given at the finish; with none it is moved
                            -- off behind)
                            if table.getn(unit:GetCommandQueue() or {}) == 0 then
                                IssueMoveOffFactory({ unit }, self:CalculateWorldPositionFromRelative({ 0, 0, -15 }))
                            end
                        end
                        if slider then
                            slider:SetSpeed(-1)
                            slider:SetGoal(0, 0, 0)
                        end
                        if self.PrepareToBuildManipulator then self.PrepareToBuildManipulator:SetRate(-(self.PrepareToBuildAnimRate or 5)) end
                        f:ReforgedIdle()
                    end)
                end
            end,

            ReforgedExFacFailed = function(self, f, unit)
                if kind == 'fatboy' then
                    local slider = self.AttachmentSliderManip
                    if slider then
                        slider:SetSpeed(-1)
                        slider:SetGoal(0, 0, 0)
                    end
                    if self.PrepareToBuildManipulator then self.PrepareToBuildManipulator:SetRate(-(self.PrepareToBuildAnimRate or 5)) end
                end
            end,
        }
        if kind == 'fatboy' then
            c.OnLayerChange = function(self, new, old)
                Base.OnLayerChange(self, new, old)
                if new == 'Land' then
                    ReforgedExFacAllow(self, true)
                elseif new == 'Seabed' then
                    ReforgedExFacAllow(self, false)
                end
            end
        elseif kind == 'tempest' then
            c.OnMotionVertEventChange = function(self, new, old)
                Base.OnMotionVertEventChange(self, new, old)
                if new == 'Top' then
                    ReforgedExFacAllow(self, true)
                elseif new == 'Down' then
                    ReforgedExFacAllow(self, false)
                end
            end
        end
        return Class(Base)(c)
    end
end
