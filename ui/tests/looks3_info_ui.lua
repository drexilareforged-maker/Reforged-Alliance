-- looks3 (2026-12-19) UI checks for PR-121..126, 128, 129: the icon words (iconbadge.lua), the automatic overcharge button
-- of the support commander presets (autooc.lua), the shield line of the unit panel (shieldinfo.lua) and the charge cost in
-- the missile and teleport tooltips (chargecost.lua). Run as the game of tools/reforged_tests.ps1 (cheats on; a sim test with
-- TestSpawn, TestRich); in a Vanilla game the words and costs must not appear and the game's own tooltips stay.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(4)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local B = import('/moho64ui/reforged/iconbadge.lua')
    local C = import('/moho64ui/reforged/chargecost.lua')
    local S = import('/moho64ui/reforged/shieldinfo.lua')
    local A = import('/moho64ui/reforged/autooc.lua')
    -- PR-121/123/124/125: the words
    local words = { xsl0301_rf_engineer = 'ENG', xsl0301_rf_heavy = 'HVY', uel0301_rf_eco = 'ECO', ral0311 = 'T3 AA', rrl0312 = 'T3 AA', xsl0301 = false, uel0301 = false }
    for id, w in words do
        if (not vanilla) and __blueprints[id] or (vanilla and (id == 'xsl0301' or id == 'uel0301')) then
            local got = B.Label(id)
            check('word of ' .. id, got or false, (not vanilla) and w or false)
        end
    end
    check('HQ description suffix of an ordinary unit is empty', B.DescriptionSuffix('uel0301'), '')
    -- PR-128: the shield figure
    if __blueprints.ueb4202 then
        local m = S.Max({ shieldRatio = 1 }, __blueprints.ueb4202)
        check('a Shield Generator has a shield figure', (m or 0) > 0, true)
    end
    -- PR-129: the cost sentences
    local bp = __blueprints.ueb2305
    check('the nuke launcher has a missile sentence', C.MissileText(bp, true) ~= nil, true)
    check('the nuke launcher has no tactical sentence', C.MissileText(bp, false), nil)
    check('a TML has a tactical sentence', C.MissileText(__blueprints.ueb2108, false) ~= nil, true)
    C.Refresh({})
    local T = import('/lua/ui/help/tooltips.lua').Tooltips
    check('with nothing selected the nuke tooltip is the game\'s own', string.find(LOC(T.build_nuke.description or ''), 'Each missile costs', 1, true), nil)
    -- PR-126: the overcharge button
    if not vanilla then
        local cdr = GetArmyAvatars()[1]
        local home = cdr:GetPosition()
        SimCallback({ Func = 'TestRich', Args = { army = 1 } }, false)
        local ids = { 'xsl0301_rf_engineer', 'xsl0301_rf_advanced', 'xsl0301_rf_heavy', 'xsl0301_rf_combat', 'uel0301_rf_eco' }
        for k, id in ids do
            SimCallback({ Func = 'TestSpawn', Args = { bp = id, army = 1, x = home[1] + 10 + k * 5, z = home[3] + 10, count = 1 } }, false)
        end
        WaitSeconds(4)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local sel = {}
        for _, u in GetSelectedUnits() or {} do sel[u:GetBlueprint().BlueprintId] = u end
        SelectUnits(nil)
        local want = { xsl0301_rf_engineer = false, xsl0301_rf_advanced = true, xsl0301_rf_heavy = true, xsl0301_rf_combat = false, uel0301_rf_eco = false }
        for _, id in ids do
            if sel[id] then check('auto overcharge capable ' .. id, A.Capable(sel[id]), want[id]) end
        end
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
