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
    local water, didWater = nil, false
    local shots, didShots = nil, false
    local nuke, didNuke = nil, false
    local blip, blipDone, blipSteps = nil, nil, 0
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestQ3 then phase = Sync.TestQ3 end
        if Sync.EngineTest then placement = Sync.EngineTest end
        if Sync.EngineIdle then idle = Sync.EngineIdle end
        if Sync.EngineHeights then heights = Sync.EngineHeights end
        if Sync.EngineWreck then wreck = Sync.EngineWreck end
        if Sync.EngineWater then water = Sync.EngineWater end
        if Sync.EngineShots then shots = Sync.EngineShots end
        if Sync.EngineNuke then nuke = Sync.EngineNuke end
        if Sync.EngineBlip then blip = Sync.EngineBlip end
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
            -- [wreck2] (2026-12-13, PR-42) taken when the prop is reclaimable (the build clears it first)
            check('the cursor on a power generator on a prop with OBSTRUCTSBUILDING: takes it when reclaimable, else refuses', ok, placement.reclaimable == true)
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
                -- [wreck2] (PR-42) only a wreck in the way: the cursor takes it (the build reclaims the wreck first)
                check('the cursor takes it one cell aside (the wreck reclaimed by the build first)', aside, true)
                check('the cursor takes another structure on the wreck (the wreck reclaimed by the build first)', other, true)
            else
                check('Vanilla: the cursor refuses nothing on the wreck', same and aside and other, true)
            end
        end
        -- (batch 5) water: the camera's lowest point, the cursor's ghost and an ordered site's ghost over it
        if water and not didWater then
            didWater = true
            local w = water
            local cam = GetCamera('WorldCamera')
            local view = import('/lua/ui/game/worldview.lua').viewLeft
            -- the nearest zoom over the water, by a script (SnapTo) and then by the player's wheel
            cam:SnapTo({ w.x, w.surface, w.z }, { 0, 0.7, 0 }, 5)
            WaitSeconds(0.5)
            local f = cam:GetFocusPosition()
            note(string.format('camera by script at zoom %.1f over water: focus y %.2f (bed %.2f, surface %.2f)', cam:GetZoom(), f[2],
                w.terrain, w.surface))
            check('PR-10: a script camera over water looks at the surface, not the lakebed', f[2] >= w.surface - 0.01, true)
            cam:SnapTo({ w.x, w.surface, w.z }, { 0, 1.2, 0 }, 60)
            WaitSeconds(0.3)
            cam:RevertRotation()
            local cx, cy = view.Left() + view.Width() / 2, view.Top() + view.Height() / 2
            moho64ui_MouseMove(cx, cy)
            for i = 1, 12 do
                moho64ui_MouseWheel(cx, cy, 3)
                WaitSeconds(0.1)
            end
            WaitSeconds(1.5)
            f = cam:GetFocusPosition()
            note(string.format('camera by the wheel at zoom %.1f over water: focus y %.2f (bed %.2f, surface %.2f)', cam:GetZoom(), f[2],
                w.terrain, w.surface))
            check('PR-10: zoomed down by the wheel over water, the focus stays on the surface', f[2] >= w.surface - 0.01, true)
            check('PR-10: the wheel took the camera down to the nearest zoom', cam:GetZoom() < 10, true)
            -- the cursor's ghost over the water, and the ordered site's
            cam:SnapTo({ w.x, w.surface, w.z }, { 0, 1.0, 0 }, 60)
            WaitSeconds(0.5)
            local commandmode = import('/lua/ui/game/commandmode.lua')
            UISelectionByCategory('ENGINEER', false, false, false, false)
            note('selected for the build mode: ' .. table.getn(GetSelectedUnits() or {}))
            for _, id in { 'ueb2104', 'ueb0103', 'url0402' } do
                commandmode.StartCommandMode('build', { name = id })
                local m0 = commandmode.GetCommandMode() or {}
                local at = view:Project({ w.x + 4, w.surface, w.z + 4 })
                moho64ui_MouseMove(at.x, at.y)
                WaitSeconds(0.5)
                local m1 = commandmode.GetCommandMode() or {}
                note(string.format('build mode %s: started %s %s, after the wait %s %s; mouse %.0f, %.0f', id, tostring(m0[1]),
                    tostring(m0[2] and m0[2].name), tostring(m1[1]), tostring(m1[2] and m1[2].name), at.x, at.y))
                -- (the picture's scene is made again only between beats: a few tries, each asking for a picture)
                local ghosts, skirts, tries = nil, nil, 0
                for i = 1, 60 do
                    tries = i
                    moho64ui_RangeRings()
                    ghosts, skirts = moho64ui_BuildGhosts()
                    local _, _, o = moho64ui_HandedGhosts()
                    if ghosts and ghosts[1] and o and (o.count or 0) > 0 then break end
                    WaitSeconds(0.1)
                end
                note('scene with the cursor ghost after ' .. tries .. ' tries')
                local g = ghosts and ghosts[1]
                note(string.format('cursor ghost %s: %s; mouse at the surface point %.1f, %.1f', id,
                    g and string.format('%.2f, %.2f, %.2f, free %s', g.x, g.y, g.z, tostring(g.free)) or 'none', w.x + 4, w.z + 4))
                for _, s in skirts or {} do note(string.format('ordered site %s at %.2f, %.2f, %.2f', s.blueprint, s.x, s.y, s.z)) end
                local handed, _, outlines = moho64ui_HandedGhosts()
                for _, h in handed or {} do
                    note(string.format('handed ghost %s at %.2f, %.2f, %.2f placing %s', h.blueprint, h.x, h.y, h.z, tostring(h.placing)))
                end
                outlines = outlines or {}
                note(string.format('outlines %s, lowest %.2f, highest %.2f', tostring(outlines.count), outlines.low or 0, outlines.high or 0))
                check('PR-11: a ghost under the cursor over water (' .. id .. ')', g ~= nil, true)
                if g then
                    if id == 'url0402' then
                        -- (an amphibious unit's site is the seabed's: the original's rule, unchanged)
                        check('the amphibious experimental ghost stands on the seabed', g.y < w.surface - 1, true)
                    else
                        check('PR-11: the ghost of the floating ' .. id .. ' on the surface', math.abs(g.y - w.surface) < 0.01, true)
                    end
                end
                check('PR-11: the building outlines over water lie on the surface (' .. id .. ')',
                    (outlines.count or 0) > 0 and outlines.low >= w.surface - 0.01, true)
                commandmode.EndCommandMode(true)
                WaitSeconds(0.2)
            end
        end
        -- (batch 5, PR-06) the projectiles' marks from far out: artillery firing; zoomed out (300) some, close (60) none
        if shots and not didShots and IsFn(moho64ui_DeviceState) then
            didShots = true
            local cam = GetCamera('WorldCamera')
            local function Most(seconds)
                local most = 0
                for i = 1, seconds * 10 do
                    WaitSeconds(0.1)
                    local ds = moho64ui_DeviceState()
                    most = math.max(most, ds and ds.world and ds.world.projectileMarks or 0)
                end
                return most
            end
            cam:SnapTo({ shots.x, shots.y, shots.z }, { 0, 1.5, 0 }, 300)
            local far = Most(3)
            cam:SnapTo({ shots.x, shots.y, shots.z }, { 0, 1.0, 0 }, 60)
            WaitSeconds(0.3)
            local near = Most(2)
            note('projectile marks: zoom 300 at most ' .. far .. ', zoom 60 at most ' .. near)
            check('PR-06: shells in flight show their marks from far out', far > 0, true)
            check('PR-06: and none close up (below the zoom of 128)', near, 0)
        end
        -- (seventh shift, PR-19) a strategic missile and an interceptor from far out: their pictures, the halo, the minimap
        if nuke and not didNuke and IsFn(moho64ui_DeviceState) then
            didNuke = true
            pcall(function()
                local mm = import('/lua/ui/game/minimap.lua')
                if not mm.GetMinimapState() then mm.ToggleMinimap() end
            end)
            local cam = GetCamera('WorldCamera')
            cam:SnapTo({ nuke.x, nuke.y, nuke.z }, { 0, 1.5, 0 }, 400)
            local pics, glows, mini, both, marks = 0, 0, 0, 0, 0
            for i = 1, 400 do
                WaitSeconds(0.1)
                local w = (moho64ui_DeviceState() or {}).world or {}
                pics = math.max(pics, w.projectilePictures or 0)
                glows = math.max(glows, w.projectileGlows or 0)
                mini = math.max(mini, w.minimapProjectileMarks or 0)
                marks = math.max(marks, w.projectileMarks or 0)
                if (w.projectilePictures or 0) >= 2 then both = both + 1 end
                if both >= 3 and i > 50 then break end
            end
            note('nuke marks: at most ' .. pics .. ' picture(s), ' .. glows .. ' halo(s), ' .. marks .. ' mark(s), ' .. mini ..
                ' on the minimap; ' .. both .. ' sample(s) with two pictures')
            check('PR-19: a strategic missile in flight shows its picture from far out', pics >= 1, true)
            check('PR-19: and the interceptor its own at the same time', both > 0, true)
            check('PR-19: the pictures glow', glows >= 1, true)
            -- (the minimap is drawn only with the interface: a run without a window draws none, so this is told, not
            -- checked; the hidden picture runs of D:\sc64-build\engine\pr19 show it)
            note('PR-19: marks on the minimap in this run (none without a window): ' .. mini)
        end
        -- (batch 5, PR-05) a blip's range rings: hovered while on radar alone none, once seen its own
        if blip and blip.step ~= blipDone then
            local b = blip
            blipDone = b.step
            local cam = GetCamera('WorldCamera')
            local view = import('/lua/ui/game/worldview.lua').viewLeft
            cam:SnapTo({ b.x, b.y, b.z }, { 0, 1.0, 0 }, 50)
            WaitSeconds(0.5)
            local at = view:Project({ b.x, b.y, b.z })
            moho64ui_MouseMove(at.x, at.y)
            WaitSeconds(0.5)
            local info = GetRolloverInfo()
            -- (switched on in this same frame: the script guard of PR-05 cannot turn it off in between)
            ConExecute('range_RenderHighlighted true')
            ConExecute('range_RenderHighlightedAll true')
            local rings, all = 0, 0
            for _, r in moho64ui_RangeRings() or {} do
                all = all + 1
                if r.pass == 'highlighted' then rings = rings + 1 end
            end
            note(string.format('blip %s: hovered %s, rings of the unit under the mouse %d (all %d)', b.step,
                tostring(info and info.blueprintId), rings, all))
            if b.step == 'radar' then
                check('PR-05: the hovered blip on radar alone reads as unknown', info and info.blueprintId, 'unknown')
                check('PR-05: no range rings for a blip not identified', rings, 0)
            else
                check('PR-05: the enemy seen now reads as itself', info and info.blueprintId, 'uel0201')
                check('PR-05: its range rings once seen', rings > 0, true)
            end
            blipSteps = blipSteps + 1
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
    check('the water case reached the interface', didWater, true)
    check('the projectile marks case reached the interface', didShots, true)
    check('the nuke marks case reached the interface', didNuke, true)
    check('both steps of the blip case reached the interface', blipSteps, 2)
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
