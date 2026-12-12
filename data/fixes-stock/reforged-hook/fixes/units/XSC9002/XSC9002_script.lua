-- [fixes] (2026-12-11, builder bugs2, fifth shift; clean-room sim.md F-sim-571) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /units/XSC9002/XSC9002_script.lua). The jamming crystal keeps two short-lived
-- helper units of its army near it, which make its false radar signals; it removed them only when it was killed, so a
-- crystal that was reclaimed (or removed any other way) left its last pair, and the false signals, for good. Here
-- they go whenever the crystal goes.
do
    local Before = TypeClass

    local function DropHelpers(self)
        for _, key in { 'landChildUnit', 'airChildUnit' } do
            local helper = self[key]
            if helper and not helper:BeenDestroyed() then helper:Destroy() end
            self[key] = nil
        end
    end

    TypeClass = Class(Before) {
        OnReclaimed = function(self, reclaimer)
            DropHelpers(self)
            return Before.OnReclaimed(self, reclaimer)
        end,

        OnDestroy = function(self)
            DropHelpers(self)
            return Before.OnDestroy(self)
        end,
    }
end
