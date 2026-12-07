-- [supcom-fork] Reclaim labels, the simulation's half (ours, 2026-12-01; the user: "write up some scripts to replace the
-- FAF scripts that were removed so we can get those functions back. Just make sure it's your own scripts"). Joined to
-- the end of /lua/sim/Prop.lua with the engine's script fixes, so it runs before any prop class is made from Prop
-- (Wreckage, Tree and TreeGroup copy Prop's functions when they are made, and call Prop.OnCreate / OnDestroy by name).
--
-- Each beat's Sync carries ReforgedReclaim = { [prop's entity id] = { mass, x, y, z } or false }: the props whose mass
-- to reclaim changed in that beat (made, damaged, partly reclaimed: /lua/sim/Unit.lua's hook, moved, gone). Only props
-- holding MinMass or more are told of; one that falls below it, or is gone, is told of as false, once. A prop's mass is
-- what a reclaim of it would still give: its MassReclaim (the game's scripts lower that for a damaged wreck) times the
-- part of it not yet reclaimed (the engine's fraction). The interface's half is /moho64ui/reforged/reclaimlabels.lua.
-- Nothing of the game depends on it: it reads the props, keeps what it last told on the prop, and writes the Sync
-- table, which goes to the interface alone.
do
    local MinMass = 1

    local function Tell(id, what)
        local s = Sync.ReforgedReclaim
        if not s then
            s = {}
            Sync.ReforgedReclaim = s
        end
        s[id] = what
    end

    -- the mass a reclaim of the prop would still give
    local function MassLeft(prop)
        local mass = prop.MassReclaim
        if type(mass) ~= 'number' or mass <= 0 then return 0 end
        local left = prop:GetFractionComplete()
        if type(left) ~= 'number' or left > 1 then left = 1 end
        if left < 0 then left = 0 end
        return mass * left
    end

    -- Tells the interface of the prop's mass when it differs from what was last told. (A function of this module, not
    -- of the class: the game's Class refuses fields added to a class once it is made, /lua/system/class.lua; the
    -- functions it has may be replaced, as below.) /lua/sim/Unit.lua's hook calls it too.
    function ReforgedNoteReclaim(prop)
        if prop:BeenDestroyed() then return end
        local mass = MassLeft(prop)
        local told = prop.ReforgedReclaimTold
        if mass >= MinMass then
            local x, y, z = prop:GetPositionXYZ()
            if told and told[1] == mass and told[2] == x and told[4] == z then return end
            told = { mass, x, y, z }
            prop.ReforgedReclaimTold = told
            Tell(prop:GetEntityId(), told)
        elseif told then
            prop.ReforgedReclaimTold = nil
            Tell(prop:GetEntityId(), false)
        end
    end

    -- Prop becomes a class of its own made from the game's: the game's Class gives a class made from another the
    -- other's definition (its __spec), not what was put in its fields later (/lua/system/class.lua InsertIndexFields),
    -- so only a new class reaches Wreckage, Tree and TreeGroup, which wreckage.lua and proptree.lua make from this
    -- module's Prop once this file has run. The engine makes a plain prop from this module's Prop too.
    local PropBeforeLabels = Prop
    Prop = Class(PropBeforeLabels) {
        OnCreate = function(self)
            PropBeforeLabels.OnCreate(self)
            ReforgedNoteReclaim(self)
        end,

        SetReclaimValues = function(self, masstimemult, energytimemult, mass, energy)
            PropBeforeLabels.SetReclaimValues(self, masstimemult, energytimemult, mass, energy)
            ReforgedNoteReclaim(self)
        end,

        SetMaxReclaimValues = function(self, masstimemult, energytimemult, mass, energy)
            PropBeforeLabels.SetMaxReclaimValues(self, masstimemult, energytimemult, mass, energy)
            ReforgedNoteReclaim(self)
        end,

        OnDestroy = function(self)
            if self.ReforgedReclaimTold then
                self.ReforgedReclaimTold = nil
                Tell(self:GetEntityId(), false)
            end
            return PropBeforeLabels.OnDestroy(self)
        end,
    }
end
