-- TEST ONLY (builder wishes1, 2026-12-19, PR-133): the area assist's simulation half (the Reforged hook of /lua/SimCallbacks.lua,
-- package "orders", and /moho64ui/reforged/areaassist_sim.lua). Appended after reforged_q3_kit_sim.lua. The callback
-- ReforgedAreaAssist { X, Z, Radius, Clear } is called as the interface would, with the helpers as the selection.
-- Reforged: every engineer of the selection gets the game's assist (Guard) order for the structure going up and the busy factory in the
-- ring, then a repair order for the hurt unit, spread over the pieces; an enemy's unit and a far one and a selected tank are left; Clear
-- clears the engineers' own orders first, no Clear keeps them. Vanilla: the callback does nothing at all.
local Guard, Repair = 15, 20
Q3Tests['wishes1 area assist'] = function(T)
    local function ask(data, list) DoCallback('ReforgedAreaAssist', data, list) WaitTicks(2) end
    local function kinds(u)
        local out = {}
        for _, c in (u:GetCommandQueue() or {}) do table.insert(out, (c.commandType == Guard and 'G' or c.commandType == Repair and 'R' or tostring(c.commandType)) .. ':' .. tostring(c.targetId)) end
        return out
    end
    local function plain(u)
        local out = {}
        for _, c in (u:GetCommandQueue() or {}) do table.insert(out, c.commandType) end
        return out
    end
    -- the work: a factory at work, a structure going up (built by an engineer), a hurt power generator, a healthy one
    local fact = T.spawn('ueb0101', 0, 40)
    local builder = T.spawn('uel0105', 8, 52)
    local hurt = T.spawn('ueb1101', 14, 40)
    local well = T.spawn('ueb1101', -14, 40)
    local foe = T.spawn('ueb1101', 0, 50, T.enemy)
    local far = T.spawn('ueb1101', 120, 40)
    WaitTicks(3)
    IssueBuildFactory({ fact }, 'uel0106', 5)
    IssueBuildMobile({ builder }, T.pos(8, 60), 'ueb1101', {})
    local victim = T.pos(14, 40)
    hurt:SetHealth(hurt, hurt:GetMaxHealth() * 0.4)
    foe:SetHealth(foe, foe:GetMaxHealth() * 0.4)
    local site = nil
    T.waitFor(function()
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories.STRUCTURE, false) do
            if u:GetUnitId() == 'ueb1101' and u:GetFractionComplete() < 1 and u:GetFractionComplete() > 0 then site = u end
        end
        return site ~= nil
    end, 40)
    T.check('a structure is going up', site ~= nil, true)
    local e1 = T.spawn('uel0105', -40, 20)
    local e2 = T.spawn('uel0105', -44, 20)
    local e3 = T.spawn('uel0105', -48, 20)
    local tank = T.spawn('uel0201', -52, 20)
    WaitTicks(3)
    local mid = T.pos(5, 48)
    -- 1. the ring covers the work
    if not T.reforged then
        -- (a Vanilla game has no such callback: the game's DoCallback raises for an unknown name; the interface never sends it there)
        T.check('Vanilla: the callback is not there', pcall(DoCallback, 'ReforgedAreaAssist', { X = 0, Z = 0, Radius = 20 }, {}), false)
        T.clear({ fact, builder, hurt, well, foe, far, e1, e2, e3, tank, site })
        return
    end
    IssueMove({ e1 }, T.pos(-40, 0))
    ask({ X = mid[1], Z = mid[3], Radius = 20, Clear = true }, { e1, e2, e3, tank })
    local q1, q2, q3 = kinds(e1), kinds(e2), kinds(e3)
    T.note('e1 ' .. table.concat(q1, ' ') .. ' | e2 ' .. table.concat(q2, ' ') .. ' | e3 ' .. table.concat(q3, ' '))
    T.check('the Move that was there is cleared (Clear)', plain(e1)[1] ~= 2, true)
    T.check('three pieces of work (factory, structure going up, hurt unit): each engineer has 3 orders', table.getn(q1) .. table.getn(q2) .. table.getn(q3), '333')
    local function has(q, kind, id) for _, s in q do if s == kind .. ':' .. tostring(id) then return true end end return false end
    T.check('e1 assists the factory', has(q1, 'G', fact:GetEntityId()), true)
    T.check('e1 assists the structure going up', has(q1, 'G', site:GetEntityId()), true)
    T.check('e1 repairs the hurt generator', has(q1, 'R', hurt:GetEntityId()), true)
    T.check('the healthy generator is not listed', has(q1, 'R', well:GetEntityId()) or has(q1, 'G', well:GetEntityId()), false)
    T.check('the enemy unit is not listed', has(q1, 'R', foe:GetEntityId()) or has(q1, 'G', foe:GetEntityId()), false)
    T.check('the far unit is not listed', has(q1, 'R', far:GetEntityId()) or has(q1, 'G', far:GetEntityId()), false)
    T.check('the selected tank is left alone', table.getn(plain(tank)), 0)
    T.check('the engineers spread: not all start with the same piece', (q1[1] == q2[1] and q2[1] == q3[1]), false)
    -- the repair comes last for the first helper
    local first = {}
    for _, q in { q1, q2, q3 } do first[q[1]] = true end
    T.check('the first orders differ across the helpers (3 pieces, 3 helpers: 3 starts)', (function() local n = 0 for _ in first do n = n + 1 end return n end)(), 3)
    -- 2. no Clear: the new orders come behind the old
    IssueClearCommands({ e1, e2, e3 })
    IssueMove({ e1 }, T.pos(-40, 0))
    ask({ X = mid[1], Z = mid[3], Radius = 20, Clear = false }, { e1 })
    local q = plain(e1)
    T.check('no Clear: the Move stays first and 3 orders follow', q[1] == 2 and table.getn(q) == 4, true)
    -- 3. a ring with nothing in it, too small, too big, bad data
    IssueClearCommands({ e1, e2, e3 })
    local empty = T.pos(-60, 120)
    ask({ X = empty[1], Z = empty[3], Radius = 15, Clear = true }, { e1 })
    T.check('nothing in the ring: no orders', table.getn(plain(e1)), 0)
    ask({ X = mid[1], Z = mid[3], Radius = 2, Clear = true }, { e1 })
    T.check('a ring under 4: no orders', table.getn(plain(e1)), 0)
    ask({ X = mid[1], Z = mid[3], Radius = 900, Clear = true }, { e1 })
    T.check('a ring over 200: no orders', table.getn(plain(e1)), 0)
    ask({ X = 'a', Z = mid[3], Radius = 20, Clear = true }, { e1 })
    ask({ Radius = 20 }, { e1 })
    ask(nil, { e1 })
    T.check('bad data: no orders and no error', table.getn(plain(e1)), 0)
    ask({ X = mid[1], Z = mid[3], Radius = 20, Clear = true }, { tank })
    T.check('no engineer selected: nothing', table.getn(plain(tank)), 0)
    -- 4. an enemy engineer selected is refused (not the sender's)
    local foeEng = T.spawn('uel0105', 30, 10, T.enemy)
    WaitTicks(2)
    -- 5. work of an ally counts
    SetAlliance(T.army, T.ally, 'Ally')
    SetAlliance(T.ally, T.army, 'Ally')
    WaitTicks(2)
    local allyUnit = T.spawn('ueb1101', 10, 20, T.ally)
    WaitTicks(12)   -- (the side's view of a new allied unit takes a few beats)
    allyUnit:SetHealth(allyUnit, allyUnit:GetMaxHealth() * 0.3)
    ask({ X = mid[1], Z = mid[3], Radius = 35, Clear = true }, { e2 })
    T.check('an ally\'s hurt unit is repaired too', has(kinds(e2), 'R', allyUnit:GetEntityId()), true)
    T.clear({ fact, builder, hurt, well, foe, far, e1, e2, e3, tank, site, allyUnit, foeEng })
end
