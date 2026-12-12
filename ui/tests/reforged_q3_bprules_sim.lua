-- Blueprint-wide rules (builder fact, 2026-12-11; clean-room F-sim-335): the guard scan radius. TEST ONLY, appended
-- after ui/tests/reforged_q3_kit_sim.lua (see there).
Q3Tests.bprules = function(T)
    local function gsr(id)
        local bp = __blueprints[id]
        return bp and bp.AI and bp.AI.GuardScanRadius
    end
    -- (the rule reads only the first weapon in the list)
    local function range(id)
        local w = __blueprints[id].Weapon and __blueprints[id].Weapon[1]
        return w and w.MaxRadius
    end
    if not T.reforged then
        -- Vanilla: the original's values (the engine's default 25 where the blueprint leaves the field unset)
        T.check('Vanilla: the tech 1 tank has the default', gsr('uel0201'), 25)
        T.check('Vanilla: the tech 1 point defence too', gsr('ueb2101'), 25)
        T.check('Vanilla: the transport too', gsr('uea0107'), 25)
        T.check('Vanilla: a blueprint value stands', gsr('uaa0102'), 60)
        return
    end
    -- the weapon ranges may be the balance's: the rule's numbers follow them
    local r = range('uel0201')
    T.check('tech 1 tank: floor(1.1 x range ' .. tostring(r) .. ')', gsr('uel0201'), math.floor(math.min(1.1 * r, 40) + 1e-6))
    if r == 18 then T.check('tech 1 tank (range 18): 19', gsr('uel0201'), 19) end
    local aa = range('uel0104')
    T.check('tech 1 land anti-air: floor(0.8 x range ' .. tostring(aa) .. ')', gsr('uel0104'), math.floor(math.min(0.8 * aa, 40) + 1e-6))
    if aa == 32 then T.check('tech 1 land anti-air (range 32): 25', gsr('uel0104'), 25) end
    local fr = range('ues0103')
    T.check('tech 1 frigate: naval cap 80, floor(1.1 x ' .. tostring(fr) .. ')', gsr('ues0103'), math.floor(math.min(1.1 * fr, 80) + 1e-6))
    local gc = range('ual0401')
    T.check('Galactic Colossus: experimental cap 160, floor(1.1 x ' .. tostring(gc) .. ')', gsr('ual0401'), math.floor(math.min(1.1 * gc, 160) + 1e-6))
    T.check('a structure (tech 1 point defence): 0', gsr('ueb2101'), 0)
    T.check('a unit with only a crash weapon (transport): 0', gsr('uea0107'), 0)
    -- with the balance layer, the table's own values for these four are blueprint values, and stand
    local balance = __blueprints.uaa0102.AI.GuardScanRadius ~= 60
    if balance then
        T.note('the balance layer is on: its table values stand on the scout, the engineer and the two blueprint values')
        T.check("the Cybran land scout: the table's own value stands", gsr('url0101'), 26)
        T.check("an engineer: the table's own value stands", gsr('uel0105'), 26)
        T.check("the Aeon interceptor: the table's own value stands", gsr('uaa0102'), 45)
        T.check("the Cybran cruiser: the table's own value stands", gsr('urs0202'), 88)
    else
        T.check('a unit with no weapon (Cybran land scout): 0', gsr('url0101'), 0)
        T.check("an engineer keeps its own (unset: the engine's default 25)", gsr('uel0105'), 25)
        T.check('a blueprint value stands (Aeon interceptor 60)', gsr('uaa0102'), 60)
        T.check('a blueprint value stands (Cybran cruiser 300)', gsr('urs0202'), 300)
    end
    local eb = range('xsl0402')
    T.check('a mobile unit that is not selectable (the energy being) is not exempt: floor(1.1 x ' .. tostring(eb) .. ')',
        gsr('xsl0402'), math.floor(math.min(1.1 * eb, 160) + 1e-6))
    T.check('a unit whose first weapon is a crash impact (air scout): 0', gsr('uea0101'), 0)
    if balance then
        T.check("a commander (ENGINEER) keeps its own (the table's 31.5)", gsr('uel0001'), 31.5)
    else
        T.check('a commander (ENGINEER) keeps its own (unset: 25)', gsr('uel0001'), 25)
    end
    -- a support commander and a drone (ENGINEER, armed or not): never the rule's, their own value or the default
    -- (the original: the support commander unset, the drone 10; the balance table: 39 and unset)
    T.check('a support commander (ENGINEER) is left alone', gsr('uel0301'), balance and 39 or 25)
    T.check('a drone (ENGINEER) is left alone', gsr('uea0001'), balance and 25 or 10)
    -- and the live unit reads it
    local tank = T.spawn('uel0201', 30, 30)
    WaitTicks(2)
    T.check('a live tank\'s blueprint holds the value', tank:GetBlueprint().AI.GuardScanRadius, gsr('uel0201'))
    T.clear({ tank })
end
