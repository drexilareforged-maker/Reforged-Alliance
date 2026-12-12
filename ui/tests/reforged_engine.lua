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
    local pausedBy, resumedBy = nil, nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestQ3 then phase = Sync.TestQ3 end
        if Sync.EngineTest then placement = Sync.EngineTest end
        if Sync.EngineIdle then idle = Sync.EngineIdle end
        if Sync.EngineHeights then heights = Sync.EngineHeights end
        if Sync.EngineWreck then wreck = Sync.EngineWreck end
        if Sync.PausedBy then pausedBy = Sync.PausedBy end
        if Sync.ResumedBy then resumedBy = Sync.ResumedBy end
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
    -- (batch 4, E20) the network statistics: a game with no network has the one local client, all 0
    check('moho64ui_NetworkStats exists', IsFn(moho64ui_NetworkStats), true)
    if IsFn(moho64ui_NetworkStats) then
        local s = moho64ui_NetworkStats()
        local me = s and s[1] or {}
        note('network stats: ' .. table.getn(s or {}) .. ' client(s), local ' .. tostring(me['local']) .. ', protocol "' ..
            tostring(me.protocol) .. '", out ' .. tostring(me.bytesOut) .. ', in ' .. tostring(me.bytesIn) .. ', ping ' .. tostring(me.ping))
        check('network stats: one client, as GetSessionClients', table.getn(s or {}) == table.getn(GetSessionClients() or {}) and table.getn(s) == 1, true)
        check('network stats: the local client, no link', me['local'] == true and me.protocol == '' and me.connected == true, true)
        check('network stats: no traffic', me.bytesOut == 0 and me.bytesIn == 0 and me.packetsOut == 0 and me.rateIn == 0 and me.resends == 0, true)
    end
    -- (batch 4, E23) the Video tab: Level Of Detail's Extreme and the Bloom Intensity row act on the renderer's settings
    do
        local ok, mod = pcall(import, '/lua/options/options.lua')
        local video = {}
        if ok and mod and mod.options and mod.options.video then
            for _, item in mod.options.video.items do
                if item.key then video[item.key] = item end
            end
        end
        local lod, bloom = video.level_of_detail, video.bloom_intensity
        local states = lod and lod.custom and lod.custom.states or {}
        -- (the rows are Reforged only: a Vanilla game's Video tab keeps the game's own three levels and no Bloom Intensity)
        check('Level Of Detail offers Extreme last (Reforged only)', table.getn(states) == (reforged and 4 or 3) and
            (not reforged or states[4].key == 3), true)
        if lod and lod.set and IsFn(moho64ui_Looks) then
            lod.set('level_of_detail', 3, false)
            check('Level Of Detail Extreme: the model detail 2', moho64ui_Looks().meshDetail, 2)
            lod.set('level_of_detail', 2, false)
            check('Level Of Detail High: the model detail 1', moho64ui_Looks().meshDetail, 1)
        end
        check('the Video tab has Bloom Intensity (Reforged only)', (bloom ~= nil and bloom.default == 15) == reforged, true)
        if bloom and bloom.set and IsFn(moho64ui_Looks) then
            bloom.set('bloom_intensity', 17, false)
            local b = moho64ui_Looks().bloomIntensity
            check('Bloom Intensity 17: the renderer\'s 1.7', b and math.abs(b - 1.7) < 0.001, true)
            bloom.set('bloom_intensity', 15, false)
        end
    end
    -- (batch 4, E19) who resumed: Sync.ResumedBy names the source whose Resume ended the pause (Reforged only)
    if phase == 'done' then
        SessionRequestPause()
        local w = 0
        while not pausedBy and w < 10 do WaitSeconds(0.2) w = w + 0.2 end
        check('the pause reached the interface', pausedBy ~= nil, true)
        WaitSeconds(0.5)
        SessionResume()
        w = 0
        while not resumedBy and w < 5 do WaitSeconds(0.2) w = w + 0.2 end
        local me = SessionGetLocalCommandSource()
        note('paused by ' .. tostring(pausedBy) .. ', resumed by ' .. tostring(resumedBy) .. ', local source ' .. tostring(me))
        if reforged then
            check('Sync.ResumedBy names the local source', resumedBy, me)
        else
            check('Vanilla: no Sync.ResumedBy', resumedBy, nil)
        end
    end
    LOG("TEST done: " .. failed .. " failed")
end)
