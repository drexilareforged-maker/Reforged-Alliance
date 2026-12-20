-- [rules1] (2026-12-19) TEST ONLY, item 8 (Discord 15.12 #12 "engineers cannot raise a shield's strength by assisting"):
-- engineers that assist (Guard: what a right click gives) or repair a shield generator whose shield is low (the generator
-- itself unhurt) restore the shield by the generator's own repair share in a Reforged game; the original's rule (a slow
-- trickle) stays in a Vanilla game. Appended after reforged_q3_kit_sim.lua (-SimTest). Both modes run it.
local function Feed(T)
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 1000000)
    brain:GiveStorage('MASS', 100000)
    local feed = { on = true }
    ForkThread(function()
        while feed.on do
            brain:GiveResource('ENERGY', 5000)
            brain:GiveResource('MASS', 500)
            WaitTicks(1)
        end
    end)
    return feed
end

Q3Tests['r1s 0 safe'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
end

Q3Tests['r1s 1 shield assist (item 8)'] = function(T)
    local feed = Feed(T)
    local gen = {
        guard = T.spawn('ueb4202', -40, 40),   -- assisted by a right click (Guard)
        repair = T.spawn('ueb4202', -15, 40),  -- repaired by an explicit Repair
        hurt = T.spawn('ueb4202', 10, 40),     -- generator and shield both hurt, repaired
        none = T.spawn('ueb4202', 35, 40),     -- nobody helps
    }
    WaitSeconds(3)
    local engs = { guard = {}, repair = {}, hurt = {} }
    local sumBR = 0
    for i = 1, 3 do
        engs.guard[i] = T.spawn('uel0309', -44 + i * 3, 20)
        engs.repair[i] = T.spawn('uel0309', -19 + i * 3, 20)
        engs.hurt[i] = T.spawn('uel0309', 6 + i * 3, 20)
    end
    local br = engs.guard[1]:GetBlueprint().Economy.BuildRate
    local bt = gen.guard:GetBlueprint().Economy.BuildTime
    sumBR = 3 * br
    WaitSeconds(2)
    local max = gen.guard.MyShield:GetMaxHealth()
    for _, g in pairs(gen) do g.MyShield:SetHealth(g, 0.2 * max) end
    gen.hurt:SetHealth(gen.hurt, 0.3 * gen.hurt:GetMaxHealth())
    local h0 = gen.guard.MyShield:GetHealth()
    local hp0 = gen.hurt:GetHealth()
    IssueGuard(engs.guard, gen.guard)
    IssueRepair(engs.repair, gen.repair)
    IssueRepair(engs.hurt, gen.hurt)
    -- the engineers first walk to the generator (about 8 s); the speed of the work is the fastest rise of one second
    local keys = { 'guard', 'repair', 'hurt' }
    local prev, best, series = {}, { guard = 0, repair = 0, hurt = 0 }, {}
    for _, k in ipairs(keys) do prev[k] = h0 end
    for i = 1, 16 do
        WaitSeconds(1)
        for _, k in ipairs(keys) do
            local h = gen[k].MyShield:GetHealth()
            if h - prev[k] > best[k] then best[k] = h - prev[k] end
            prev[k] = h
        end
        series[i] = string.format('%.0f', gen.guard.MyShield:GetHealth())
    end
    local g, r, hs = best.guard / max, best.repair / max, best.hurt / max
    local n = (gen.none.MyShield:GetHealth() - h0) / max
    T.note('guard shield health each second: ' .. table.concat(series, ' '))
    T.note(string.format('shield max %.0f, generator build time %.0f, 3 engineers build rate %.0f (the generator\'s own repair share a second: %.3f); fastest rise in a second as a share of the maximum: guard %.3f, repair %.3f, hurt generator %.3f; nobody helping: %.3f; hurt generator hp %.0f -> %.0f of %.0f',
        max, bt, sumBR, sumBR / bt, g, r, hs, n, hp0, gen.hurt:GetHealth(), gen.hurt:GetMaxHealth()))
    if T.reforged then
        local expect = math.min(1, sumBR / bt)
        T.check('Reforged: assisting (Guard) raises the shield by most of the generator\'s own repair share a second', g > 0.6 * expect, true)
        T.check('Reforged: repairing raises the shield by most of that share', r > 0.6 * expect, true)
        T.check('Reforged: a hurt generator gets its shield back too (at half speed)', hs > 0.25 * expect and hs < g, true)
        T.check('Reforged: the hurt generator itself is repaired', gen.hurt:GetHealth() > hp0 + 10, true)
        T.check('Reforged: the shield nobody helps stays put', n < 0.02, true)
        T.check('Reforged: the shield never goes above its maximum', gen.guard.MyShield:GetHealth() <= max + 1, true)
    else
        T.check('Vanilla: the original\'s slow rule (no second adds more than 2 percent of the maximum)', g < 0.02 and r < 0.02, true)
        T.check('Vanilla: the shield still rises a little (the original)', gen.guard.MyShield:GetHealth() > h0 + 50, true)
    end
    WaitSeconds(30)
    if T.reforged then T.check('Reforged: the assisted shield is full 30 seconds later', gen.guard.MyShield:GetHealth() >= max - 1, true) end
    feed.on = false
    T.clear({ gen.guard, gen.repair, gen.hurt, gen.none })
    T.clear(engs.guard) T.clear(engs.repair) T.clear(engs.hurt)
end
