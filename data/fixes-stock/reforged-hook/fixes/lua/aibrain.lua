-- [fixes] (2026-12-11, builder bugs2, third shift; clean-room sim.md F-sim-628) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /lua/aibrain.lua after the hooks before it). It wraps what it finds.
--
-- F-sim-628: a jammer's false blips come back after they were scouted. In the original a false blip that an army had
-- seen through stayed known for the rest of the game, so one pass of a scout ended a jammer's use for good. Here,
-- whenever an army loses its sight or omni contact with a jamming unit itself, a 15 s countdown starts for that unit
-- (every new loss starts it again); the countdowns are looked at once a second, and when one has run out the jammer
-- is switched off for 1 s and on again, which gives it a fresh set of false blips for everyone. A jammer its owner
-- has switched off stays off (the switch is its own reason; the reset only takes and gives back its own).
do
    local CountdownTicks = 150
    local Due = {}          -- [entity id] = { unit = jammer, tick = when its blips are made anew }
    local Watching = false

    local function Reset(self)
        self:DisableUnitIntel('Jammer', 'jammer-reset')
        WaitSeconds(1)
        if not self.Dead then self:EnableUnitIntel('Jammer', 'jammer-reset') end
    end

    local function Watch()
        while true do
            WaitSeconds(1)
            local now, ids = GetGameTick(), {}
            for id in Due do table.insert(ids, id) end
            table.sort(ids)
            for _, id in ids do
                local d = Due[id]
                local u = d.unit
                if u.Dead or u:BeenDestroyed() then
                    Due[id] = nil
                elseif now >= d.tick then
                    Due[id] = nil
                    if u:IsIntelEnabled('Jammer') then u:ForkThread(Reset) end
                end
            end
        end
    end

    local OnIntelChangeBeforeFixes = AIBrain.OnIntelChange
    AIBrain.OnIntelChange = function(self, blip, reconType, val)
        if not val and (reconType == 'LOSNow' or reconType == 'Omni') and blip then
            local u = blip:GetSource()
            if u and not u.Dead and blip == u:GetBlip(self:GetArmyIndex()) then
                local intel = u:GetBlueprint().Intel
                if intel and (intel.JammerBlips or 0) > 0 then
                    Due[u:GetEntityId()] = { unit = u, tick = GetGameTick() + CountdownTicks }
                    if not Watching then
                        Watching = true
                        ForkThread(Watch)
                    end
                end
            end
        end
        return OnIntelChangeBeforeFixes(self, blip, reconType, val)
    end
    -- [step9] (2026-12-24) The engine makes about 45 of these calls a beat in a large game and nearly all do nothing: it
    -- is told which function this is and which one it wraps, and no longer makes a call that would do nothing
    -- (src/sim/natives_gunit.cpp, IntelChangeIdle: the wrapped function is the original's and the brain has no intel
    -- trigger, and it is not the loss of LOSNow or Omni). Whoever changes the condition above changes it there too.
    local Remastered = rawget(_G, 'Remastered')
    if Remastered and Remastered.IntelChangeWrapper then Remastered.IntelChangeWrapper(AIBrain.OnIntelChange, OnIntelChangeBeforeFixes) end
end

-- (2026-12-26; TODO 95) in the class's definition too, so that a mod's class made from this one has it (hook/lua/aibrain.lua,
-- its last part). Must stay the last part of this file.
do
    local Ours = AIBrain
    AIBrain = Class(Ours) { OnIntelChange = Ours.OnIntelChange }
end
