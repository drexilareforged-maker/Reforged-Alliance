-- The interface's side of the engine batch checks (builder engine, 2026-12-12; archive/faf-parity/engine-batch.md).
-- It sends the test callback TestQ3 (ui/tests/reforged_q3_kit_sim.lua + ui/tests/reforged_engine_sim.lua, appended to
-- the scratch SimCallbacks.lua by work/engine/tools/eng_tests.ps1), waits for the sim's 'done' phase, and checks the
-- interface's own new calls while the sim's checks stand still for it (Sync.EngineTest, Sync.EngineIdle):
--   moho64ui_BuildSiteAt (the cursor's placement test), moho64ui_TerrainHeightAt, moho64ui_CopyToClipboard,
--   GetIdleFactories(true).
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function note(t) LOG("TEST note " .. t) end
-- (this Lua gives an engine call the type 'cfunction')
local function IsFn(f) return type(f) == 'function' or type(f) == 'cfunction' end
local reforged = true
do
    local ok, mode = pcall(import, '/moho64ui/reforged/mode.lua')
    if ok and mode and mode.Vanilla then reforged = not mode.Vanilla() end
end

ForkThread(function()
    WaitSeconds(5)
    local phase, placement, idle, heights, wreck = nil, nil, nil, nil, nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestQ3 then phase = Sync.TestQ3 end
        if Sync.EngineTest then placement = Sync.EngineTest end
        if Sync.EngineIdle then idle = Sync.EngineIdle end
        if Sync.EngineHeights then heights = Sync.EngineHeights end
        if Sync.EngineWreck then wreck = Sync.EngineWreck end
    end
    -- the calls exist
    check('moho64ui_BuildSiteAt exists', IsFn(moho64ui_BuildSiteAt), true)
    check('moho64ui_TerrainHeightAt exists', IsFn(moho64ui_TerrainHeightAt), true)
    check('moho64ui_CopyToClipboard exists', IsFn(moho64ui_CopyToClipboard), true)
    if IsFn(moho64ui_CopyToClipboard) then
        check('moho64ui_CopyToClipboard takes a text', pcall(moho64ui_CopyToClipboard, 'engine batch test line'), true)
    end
    SimCallback({ Func = 'TestQ3', Args = {} })
    local waited, didPlace, didIdle, didHeights, didWreck = 0, false, false, false, false
    while phase ~= 'done' and waited < 600 do
        if heights and not didHeights and IsFn(moho64ui_TerrainHeightAt) then
            didHeights = true
            for _, h in heights do
                local t, s = moho64ui_TerrainHeightAt(h[1], h[2])
                note(string.format('heights at %.1f, %.1f: interface %s / %s, sim %.4f / %.4f', h[1], h[2], tostring(t), tostring(s), h[3], h[4]))
                check('terrain height as the sim has it', t and math.abs(t - h[3]) < 0.001, true)
                check('surface height as the sim has it', s and math.abs(s - h[4]) < 0.001, true)
            end
            check('no height off the map', moho64ui_TerrainHeightAt(-50, -50) == nil, true)
        end
        if placement and not didPlace and IsFn(moho64ui_BuildSiteAt) then
            didPlace = true
            local r = placement.rock
            local x, y, z, ok = moho64ui_BuildSiteAt('ueb1101', { r[1], r[2], r[3] })
            note('cursor on the prop: site ' .. tostring(x) .. ', ' .. tostring(z) .. ', may build ' .. tostring(ok))
            check('the cursor refuses a power generator on a prop with OBSTRUCTSBUILDING', ok, false)
            if placement.free then
                local f = placement.free
                local _, _, _, ok2 = moho64ui_BuildSiteAt('ueb1101', { f[1], f[2], f[3] })
                check('the cursor takes the free spot the sim took', ok2, true)
            end
            check('an unknown blueprint gives nothing', moho64ui_BuildSiteAt('nosuchunit', { r[1], r[2], r[3] }) == nil, true)
        end
        -- (batch 2, E12) the cursor on a wreck: its own structure may be rebuilt on it, nothing else, nor one cell aside
        if wreck and not didWreck and IsFn(moho64ui_BuildSiteAt) then
            didWreck = true
            local a, o = wreck.at, wreck.off
            local _, _, _, same = moho64ui_BuildSiteAt('ueb0101', { a[1], a[2], a[3] })
            local _, _, _, aside = moho64ui_BuildSiteAt('ueb0101', { o[1], o[2], o[3] })
            local _, _, _, other = moho64ui_BuildSiteAt('ueb1101', { a[1], a[2], a[3] })
            note('cursor on the wreck: own ' .. tostring(same) .. ', aside ' .. tostring(aside) .. ', another ' .. tostring(other))
            if reforged then
                check('the cursor takes the land factory on its own wreck', same, true)
                check('the cursor refuses it one cell aside', aside, false)
                check('the cursor refuses another structure on the wreck', other, false)
            else
                check('Vanilla: the cursor refuses nothing on the wreck', same and aside and other, true)
            end
        end
        if idle and not didIdle then
            didIdle = true
            WaitSeconds(1)
            local function Has(list, id)
                for _, u in list or {} do
                    if u:GetBlueprint().BlueprintId == id then return true end
                end
                return false
            end
            -- (Reforged: the Fatboy builds through its own factory uel0401f, attached to it; Vanilla: the Fatboy itself)
            local fid = reforged and 'uel0401f' or 'uel0401'
            check('GetIdleFactories() leaves the mobile factory out (as before)', Has(GetIdleFactories(), fid), false)
            check('GetIdleFactories(true) lists the idle mobile factory ' .. fid, Has(GetIdleFactories(true), fid), true)
            check('GetIdleFactories(true) still lists the idle land factory', Has(GetIdleFactories(true), 'ueb0101'), true)
        end
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the sim's checks reach the end", phase, 'done')
    check('the placement case reached the interface', didPlace, reforged)
    check('the idle case reached the interface', didIdle, true)
    check('the wreck case reached the interface', didWreck, true)
    LOG("TEST done: " .. failed .. " failed")
end)
