-- TEST ONLY (builder mapcompat, 2026-12-19): the community-map compatibility shims (data/fixes-stock/hook/lua/sim/ScenarioUtilities.lua,
-- both modes): ScenarioUtils.CreateWreckage(unit, keepUnit). Appended after reforged_q3_kit_sim.lua. A power generator is made
-- and turned into its wreck: the unit must be gone and a wreck prop of it must lie on its place; with keepUnit = true the unit stays
-- and the wreck is made as well. The module's own other functions are still the game's (the shim is added only when absent).
Q3Tests['mapcompat CreateWreckage'] = function(T)
    local SU = import('/lua/sim/ScenarioUtilities.lua')
    T.check('ScenarioUtils.CreateWreckage exists', type(SU.CreateWreckage), 'function')
    T.check('the game own ScenarioUtils.CreateArmyGroup is still there', type(SU.CreateArmyGroup), 'function')
    local function WrecksNear(x, z)
        local n = 0
        for _, e in GetReclaimablesInRect(x - 6, z - 6, x + 6, z + 6) or {} do
            if IsProp(e) and not e:BeenDestroyed() and type(e.AssociatedBP) == 'string' then n = n + 1 end
        end
        return n
    end
    local p = T.pos(14, 30)
    local before = WrecksNear(p[1], p[3])
    local u = T.spawn('ueb1101', 14, 30)
    WaitTicks(3)
    T.check('the unit is made', T.gone(u), false)
    u:GetBlueprint().Wreckage.MassMult = 0.5
    SU.CreateWreckage(u, false)
    WaitTicks(3)
    T.check('keepUnit false: the unit is gone', T.gone(u), true)
    local after = WrecksNear(p[1], p[3])
    T.check('keepUnit false: a wreck lies on its place', after > before, true)
    local q = T.pos(-14, 30)
    local b2 = WrecksNear(q[1], q[3])
    local k = T.spawn('ueb1101', -14, 30)
    WaitTicks(3)
    SU.CreateWreckage(k, true)
    WaitTicks(3)
    T.check('keepUnit true: the unit stays', T.gone(k), false)
    T.check('keepUnit true: a wreck is made', WrecksNear(q[1], q[3]) > b2, true)
    T.clear({ k })
    -- a destroyed unit and nil must not raise
    local ok1 = pcall(SU.CreateWreckage, nil, false)
    T.check('nil unit is ignored', ok1, true)
    local d = T.spawn('ueb1101', 0, 40)
    d:Destroy()
    WaitTicks(2)
    local ok2 = pcall(SU.CreateWreckage, d, false)
    T.check('a destroyed unit is ignored', ok2, true)
end
