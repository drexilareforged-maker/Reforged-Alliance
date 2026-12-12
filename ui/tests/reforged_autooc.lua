-- Automatic overcharge (clean-room F-sim-214; builder bal, 2026-12-11): the sim's checks are
-- ui/tests/reforged_autooc_sim.lua (a test-only callback, TestAutoOC, its runner adds to a scratch copy of the
-- fixes); this script starts them and switches the weapon on and off with the real callback, ReforgedAutoOvercharge,
-- on the selected commander, and checks the state the sim sends back (Sync.ReforgedAutoOC): its own commander's and
-- its ally's, never its enemy's. It also checks the interface's own blueprints have the weapon (what an order panel
-- reads). A Vanilla game: none of it.
-- Run: work/bal/tools/fact_tests_bal.ps1 -Test reforged_autooc.lua -SimTest reforged_autooc_sim.lua
-- -Options 'CheatsEnabled=false' (a scratch profile; add ReforgedMode=vanilla for the Vanilla game).
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

local function hasAuto(id)
    local bp = __blueprints[id]
    for _, w in (bp and bp.Weapon) or {} do
        if w.Label == 'AutoOverCharge' then return true end
    end
    return false
end

ForkThread(function()
    WaitSeconds(5)
    local reforged = (SessionGetScenarioInfo().Options or {}).ReforgedMode ~= 'vanilla'
    for _, id in { 'uel0001', 'ual0001', 'url0001', 'xsl0001', 'xsl0301' } do
        check("the interface's blueprint of " .. id .. (reforged and " has" or " (Vanilla) has no") .. " automatic weapon",
              hasAuto(id), reforged)
    end
    check("the interface's blueprint of a tank has none", hasAuto('uel0201'), false)
    local phase, state, heard, ids = nil, {}, {}, nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestAutoOC then phase = Sync.TestAutoOC end
        if Sync.TestAutoOCIds then ids = Sync.TestAutoOCIds end
        for id, on in Sync.ReforgedAutoOC or {} do
            state[id] = on
            heard[id] = true
        end
    end
    local function waitPhase(p, seconds)
        local waited = 0
        while phase ~= p and phase ~= 'done' and waited < seconds do
            WaitSeconds(0.1)
            waited = waited + 0.1
        end
        return phase == p
    end
    local function commander()
        UISelectionByCategory("COMMAND", false, false, false, false)
        local u = (GetSelectedUnits() or {})[1]
        return u
    end
    SimCallback({ Func = 'TestAutoOC', Args = {} })
    if waitPhase('off', 60) then
        check("the commanders' ids came", ids ~= nil, true)
        if ids then
            check("the interface heard of its own commander's switch", heard[ids.own], true)
            check("the interface heard of its ally's commander's switch", heard[ids.ally], true)
            check("the interface never heard of its enemy's commander's switch", heard[ids.foe], nil)
        end
        local cdr = commander()
        SimCallback({ Func = 'ReforgedAutoOvercharge', Args = { On = true } }, true)
        if waitPhase('on', 90) then
            check("the sim told the interface it is on", cdr and state[cdr:GetEntityId()], true)
            SimCallback({ Func = 'ReforgedAutoOvercharge', Args = { On = false } }, true)
            WaitSeconds(1)
            check("the sim told the interface it is off", cdr and state[cdr:GetEntityId()], false)
        end
        SelectUnits(nil)
    end
    waitPhase('done', 120)
    LOG("TEST done: " .. failed .. " failed")
end)
