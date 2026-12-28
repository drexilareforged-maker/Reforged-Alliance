-- [ui3] (2026-12-11, Q3-ui3, F-ui-071) The veterancy figures told to the interface (a Reforged hook, package "vetsync": the
-- engine joins it to the end of /lua/sim/Unit.lua only in a Reforged game, after the balance package, which keeps
-- the mass a unit has helped to kill and its level). Whenever a unit's mass or level changes the simulation puts
-- Sync.ReforgedVet[<entity id as text>] = { l = level, m = mass killed so far, lo = the mass the level began at,
-- hi = the mass of the next level (nil at the last) } for the unit panel's veterancy bar (/moho64ui/reforged/vetbar.lua).
-- A player's game is told only of their own units and their allies' while the game goes on; a watcher's game (the focus
-- on nobody), a replay and every game once the game is over (IsGameOver, or victory.lua's gameOver) of every army's.
-- GetFocusArmy is each player's own, and the check that the games stay the same leaves out the scripts' memory, so
-- what each game is told may differ; nothing in the simulation changes.
-- ([ui3] the second part, below: what a unit has reclaimed, Sync.ReforgedReclaimed, told the same way.)
-- ([vetfresh] 2026-12-27, TODO 180, a player: "it shows that veteran status exists, but it's actually not there (the unit has just
-- been built at the factory)": a dead unit's entity id is given to a new unit later, and the panel showed the dead one's
-- figures for it. A new unit whose id figures were told of before is told of as new: false.)
local ReforgedVetTold, ReforgedReclaimedTold = {}, {}
do
    local UnitBeforeVetSync = Unit

    local function Tell(unit)
        local thresholds = unit.ReforgedVetLevels
        if not thresholds then return end   -- (a unit that never gains veterancy)
        local army = unit:GetArmy()
        local focus = GetFocusArmy()
        if not (focus == -1 or army == focus or IsAlly(focus, army) or SessionIsReplay() or IsGameOver()
            or import('/lua/victory.lua').gameOver) then return end
        local level = unit.VeteranLevel or 0
        if not Sync.ReforgedVet then Sync.ReforgedVet = {} end
        ReforgedVetTold[tostring(unit:GetEntityId())] = true
        Sync.ReforgedVet[tostring(unit:GetEntityId())] = {
            l = level, m = unit.ReforgedVetMass or 0,
            lo = level > 0 and thresholds[level] or 0, hi = level < 5 and thresholds[level + 1] or nil,
        }
    end

    Unit = Class(UnitBeforeVetSync) {
        OnCreate = function(self)
            local id = tostring(self:GetEntityId())
            if ReforgedVetTold[id] then
                ReforgedVetTold[id] = nil
                if not Sync.ReforgedVet then Sync.ReforgedVet = {} end
                Sync.ReforgedVet[id] = false
            end
            if ReforgedReclaimedTold[id] then
                ReforgedReclaimedTold[id] = nil
                if not Sync.ReforgedReclaimed then Sync.ReforgedReclaimed = {} end
                Sync.ReforgedReclaimed[id] = false
            end
            return UnitBeforeVetSync.OnCreate(self)
        end,

        ReforgedAddVetMass = function(self, mass)
            local result = UnitBeforeVetSync.ReforgedAddVetMass(self, mass)
            Tell(self)
            return result
        end,

        SetVeteranLevel = function(self, level)
            local result = UnitBeforeVetSync.SetVeteranLevel(self, level)
            Tell(self)
            return result
        end,
    }
end

-- [ui3] (2026-12-11, Q3-ui3, F-ui-071) What each unit has reclaimed, told to the interface (the unit panel's "Reclaimed" line,
-- /moho64ui/reforged/vetbar.lua). A unit reclaiming a prop (a wreck, a tree) is looked at when the work starts and each
-- second until it stops: the fraction of the prop it took since the last look times the prop's mass and energy (what the
-- engine books for the army: the prop's MassReclaim and EnergyReclaim as they were when the work began, times the
-- fraction taken). Sync.ReforgedReclaimed[<entity id as text>] = { m = mass so far, e = energy so far } is told when a
-- unit's totals change, with the same per-game filter as above. A unit reclaimed (not a prop) is not counted. Nothing
-- in the simulation changes: the totals are kept on the unit, read by nothing in the sim.
do
    local UnitBeforeReclaimed = Unit

    local function Told(unit)
        local army = unit:GetArmy()
        local focus = GetFocusArmy()
        if not (focus == -1 or army == focus or IsAlly(focus, army) or SessionIsReplay() or IsGameOver()
            or import('/lua/victory.lua').gameOver) then return end
        if not Sync.ReforgedReclaimed then Sync.ReforgedReclaimed = {} end
        ReforgedReclaimedTold[tostring(unit:GetEntityId())] = true
        Sync.ReforgedReclaimed[tostring(unit:GetEntityId())] = { m = unit.ReforgedReclaimedMass or 0, e = unit.ReforgedReclaimedEnergy or 0 }
    end

    local function FractionOf(target)
        local ok, f = pcall(function() return target:GetFractionComplete() end)
        if ok and type(f) == 'number' then return f end
        return nil
    end

    -- the part of the work since the last look
    local function Look(unit, r)
        local target = r.target
        local now = 0
        if not target:BeenDestroyed() then now = FractionOf(target) or r.left end
        local taken = r.left - now
        if taken > 0 then
            r.left = now
            unit.ReforgedReclaimedMass = (unit.ReforgedReclaimedMass or 0) + taken * r.mass
            unit.ReforgedReclaimedEnergy = (unit.ReforgedReclaimedEnergy or 0) + taken * r.energy
            Told(unit)
        end
    end

    Unit = Class(UnitBeforeReclaimed) {
        OnStartReclaim = function(self, target)
            local result = UnitBeforeReclaimed.OnStartReclaim(self, target)
            self.ReforgedReclaiming = nil
            if target and not target:BeenDestroyed() and type(target.MassReclaim) == 'number' then
                local left = FractionOf(target)
                if left then
                    local r = { target = target, left = left, mass = target.MassReclaim, energy = type(target.EnergyReclaim) == 'number' and target.EnergyReclaim or 0 }
                    self.ReforgedReclaiming = r
                    self:ForkThread(function(unit)
                        while unit.ReforgedReclaiming == r and not unit:BeenDestroyed() do
                            WaitSeconds(1)
                            if unit.ReforgedReclaiming == r then Look(unit, r) end
                        end
                    end)
                end
            end
            return result
        end,

        OnStopReclaim = function(self, target)
            local r = self.ReforgedReclaiming
            if r then
                self.ReforgedReclaiming = nil
                Look(self, r)
            end
            return UnitBeforeReclaimed.OnStopReclaim(self, target)
        end,
    }
end
