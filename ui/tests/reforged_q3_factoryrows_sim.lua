-- The balance's factory rows that the factories' code applies (builder fact, 2026-12-11; bal's list
-- work/bal/out/factory-rows-who.csv, "fact: code (REFORGEDHQ)" and "fact: code (the UEF field engineer)"), and the
-- balance's mobile factory rows against the mobile factories' module (F-sim-374). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua (see there). Reforged with the balance only: elsewhere it notes what it skips.
local function Has(id, cat)
    for _, c in (__blueprints[id] and __blueprints[id].Categories) or {} do
        if c == cat then return true end
    end
    return false
end

Q3Tests['factoryrows 1 code rows'] = function(T)
    if not T.reforged then return end
    -- the 24 HQs: REFORGEDHQ
    local missing = {}
    for _, f in { 'uab', 'ueb', 'urb', 'xsb' } do
        for _, n in { '0201', '0202', '0203', '0301', '0302', '0303' } do
            if not Has(f .. n, 'REFORGEDHQ') then table.insert(missing, f .. n) end
        end
    end
    T.check('the 24 HQs carry REFORGEDHQ (missing: ' .. table.concat(missing, ' ') .. ')', table.getn(missing), 0)
    -- the UEF tech 2 and tech 3 air and naval HQs build the field engineer
    local made = {}
    for i, id in { 'ueb0202', 'ueb0203', 'ueb0302', 'ueb0303' } do
        local u = T.spawn(id, -60 + 30 * i, 90)
        table.insert(made, u)
        WaitTicks(2)
        T.check(id .. ' may build the field engineer xel0209', u:CanBuild('xel0209') and true or false, true)
    end
    T.clear(made)
    -- the balance's rows on the units that build through a factory of their own
    if not Has('uel0401', 'REFORGEDMOVEWHILEBUILD') then
        T.note('no balance rows on the mobile factories in this tree: their check is skipped')
        return
    end
    for _, id in { 'uel0401', 'ues0401', 'uas0401', 'uaa0310', 'uas0303', 'urs0303', 'xss0303' } do
        T.check(id .. ' builds through a factory of its own', Has(id, 'EXTERNALFACTORY'), true)
        T.check(id .. '\'s own factory is one', Has(id .. 'f', 'FACTORY'), true)
    end
    for _, id in { 'uel0401', 'ues0401' } do
        T.check(id .. ' is no factory itself (the balance)', Has(id, 'FACTORY'), false)
        T.check(id .. ' has the balance\'s move-while-building marker', Has(id, 'REFORGEDMOVEWHILEBUILD'), true)
        T.check(id .. ' has the balance\'s in-flight-factory marker', Has(id, 'REFORGEDAIRFACTORY'), true)
    end
end
