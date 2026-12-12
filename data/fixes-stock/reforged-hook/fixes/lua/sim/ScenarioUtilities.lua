-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-561, with F-sim-204) Reforged games only (a Reforged hook,
-- package "fixes"). The original hides a player's commander for 3 s at the start (CommanderWarpDelay) and blocks its
-- orders only once the warp-in itself begins, so an order given in those first seconds (a quick click on the unseen
-- commander) ran at once and put that player's first structure seconds ahead of everyone else's. Here a human
-- army's commander has its orders held from the start until it shows at the end of the warp-in's hidden part (the
-- commander script's WarpInEffectThread frees them), and the held orders then run. The "commanders" package's
-- warp-in (F-sim-204) frees the queue as the warp-in begins; for a held commander the hold is put back at once, so
-- orders given in the delay or the hidden part wait for the commander to show, as both rules ask. AI armies are not
-- held.
do
    local CommanderWarpDelayOfGame = CommanderWarpDelay
    CommanderWarpDelay = function(cdrUnit, delay)
        local held = false
        if cdrUnit and not cdrUnit:BeenDestroyed() then
            local brain = cdrUnit:GetAIBrain()
            if brain and brain.BrainType == 'Human' then
                held = true
                cdrUnit:SetBlockCommandQueue(true)
            end
        end
        local r = CommanderWarpDelayOfGame(cdrUnit, delay)
        if held and not cdrUnit:BeenDestroyed() and not cdrUnit.Dead then
            cdrUnit:SetBlockCommandQueue(true)
        end
        return r
    end
end
