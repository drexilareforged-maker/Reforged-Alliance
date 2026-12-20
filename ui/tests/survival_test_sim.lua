-- Survival tests, the sim's side. TEST ONLY: appended to the scratch copy of data/fixes-stock/hook/lua/SimCallbacks.lua
-- by the runner (-SimTest). The interface's side (survival_run.lua) sends TestSurvival (cheats only); the mode comes from the
-- test-only game option SurvivalTest (comma list): reap = every wave unit made is killed 3 seconds later (the defenders),
-- immortal = the first army's commander takes no damage, perf = immortal and the budget times SurvivalMul (default 40),
-- nestkill = the nests' cores are killed 15 seconds in, defend = army 1 gets a ring of heavy point defenses and 12 tech 3 tanks round its commander.
do
    local DoCallbackBeforeSurvivalTest = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestSurvival' or not CheatsEnabled() then
            return DoCallbackBeforeSurvivalTest(name, data, units)
        end
        local opts = ScenarioInfo.Options or {}
        local mode = ',' .. tostring(opts.SurvivalTest or '') .. ','
        local function Has(m) return string.find(mode, ',' .. m .. ',', 1, true) ~= nil end
        local Sv = import('/moho64ui/reforged/survival_sim.lua')
        if Has('dump') then
            ForkThread(function()
                local n = 0
                for id, bp in __blueprints do
                    if type(id) == 'string' and string.find(id, '^[uxd][earsl][lasb]%d%d%d%d$') and bp.Economy and (bp.Economy.BuildCostMass or 0) > 0 then
                        local cats = {}
                        for _, c in bp.Categories or {} do cats[c] = true end
                        local mob = bp.Physics and bp.Physics.MotionType
                        if not cats.STRUCTURE or cats.NUKE or cats.ARTILLERY or cats.ANTIAIR or cats.SHIELD or cats.DIRECTFIRE or cats.INDIRECTFIRE then
                            local keys = {}
                            for _, k in { 'TECH1','TECH2','TECH3','EXPERIMENTAL','LAND','AIR','NAVAL','STRUCTURE','SUBCOMMANDER','COMMAND','ENGINEER','SCOUT','ANTIAIR','ARTILLERY','NUKE','SHIELD','BOMBER','GROUNDATTACK','TRANSPORTATION','HOVER','AMPHIBIOUS','SUBMERSIBLE','DIRECTFIRE','INDIRECTFIRE','ANTINAVY','MOBILE','RECLAIMABLE','CRABEGG','COUNTERINTELLIGENCE','INTELLIGENCE','CARRIER','SNIPER','SILO','TACTICALMISSILELAUNCHER','MASSEXTRACTION','FACTORY','ANTIMISSILE','STEALTHFIELD','SCRAMBLER?','OVERLAYDIRECTFIRE','OVERLAYINDIRECTFIRE','OVERLAYANTIAIR','OVERLAYANTINAVY','OVERLAYCOUNTERINTEL','OVERLAYRADAR','OVERLAYOMNI','OVERLAYSONAR','OVERLAYDEFENSE','ANTISHIELD','MOBILESONAR','FIELDENG?', 'ORBITALSYSTEM','SATELLITE','EXPERIMENTAL', 'UNTARGETABLE', 'STEALTH?','WALL','POD','INSIGNIFICANTUNIT','UNSELECTABLE','CIVILIAN' } do
                                if cats[k] then table.insert(keys, k) end
                            end
                            local w = {}
                            for _, wp in bp.Weapon or {} do
                                table.insert(w, string.format("[%s|%s|r%s|d%s|rof%s|%s|%s|%s|mf%s]", tostring(wp.Label), tostring(wp.WeaponCategory), tostring(wp.MaxRadius), tostring(wp.Damage), tostring(wp.RateOfFire),
                                    tostring(wp.TargetRestrictOnlyAllow), tostring(wp.TargetRestrictDisallow), tostring(wp.FireTargetLayerCapsTable and (tostring(wp.FireTargetLayerCapsTable.Land) .. '/' .. tostring(wp.FireTargetLayerCapsTable.Water) .. '/' .. tostring(wp.FireTargetLayerCapsTable.Air) .. '/' .. tostring(wp.FireTargetLayerCapsTable.Seabed))), tostring(wp.ManualFire)))
                            end
                            local sh = bp.Defense and bp.Defense.Shield
                            local intel = bp.Intel or {}
                            LOG(string.format("BPDUMP %s|%s|mass %d|hp %s|spd %s|mt %s|%s|shield %s|cloak %s|stealth %s|radar %s|jam %s|tm %s|%s|%s",
                                id, bp.Description or '', bp.Economy.BuildCostMass, tostring(bp.Defense and bp.Defense.MaxHealth), tostring(bp.Physics and bp.Physics.MaxSpeed), tostring(mob),
                                table.concat(keys, ','), tostring(sh and sh.ShieldSize), tostring(intel.Cloak), tostring(intel.RadarStealth), tostring(intel.RadarRadius), tostring(intel.JamRadius and intel.JamRadius.Max),
                                tostring(bp.Economy.MaintenanceConsumptionPerSecondEnergy), table.concat(w, ''), tostring(bp.General and bp.General.UpgradesFrom)))
                            n = n + 1
                        end
                    end
                end
                LOG("BPDUMP done " .. n)
            end)
            Sync.TestSurvival = 'dump'
            return
        end
        if Has('mexfilter') then
            -- the extra mass markers kept by difficulty: two bases of four markers (and one of three)
            local fake = {}
            for _, base in { 'A', 'B' } do for k = 1, 4 do fake['SURVIVAL_EXTRA_MEX_' .. base .. '_' .. k] = {} end end
            for k = 1, 3 do fake['SURVIVAL_EXTRA_MEX_C_' .. k] = {} end
            for _, d in { 'easy', 'normal', 'hard', 'brutal' } do
                local skip = Sv.ExtraMexToSkip(fake, d)
                LOG(string.format("SURVMEX %s: of 11 extra mass markers %d are left out (%d kept)", d, table.getn(skip), 11 - table.getn(skip)))
            end
        end
        local cdr = ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]
        if Has('immortal') or Has('perf') then cdr:SetCanTakeDamage(false) end
        if opts.SurvivalStart then Sv.Tuning.StartWave = tonumber(opts.SurvivalStart) end
        if Has('perf') then
            Sv.Tuning.BudgetMul = tonumber(opts.SurvivalMul) or 40
        end
        if Has('defend') then
            local p = cdr:GetPosition()
            for i = 0, 9 do
                local a = i * 0.6283
                local x, z = p[1] + 14 * math.cos(a), p[3] + 14 * math.sin(a)
                CreateUnitHPR('ueb2301', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
            for i = 1, 12 do
                local x, z = p[1] - 10 + i * 2, p[3] + 6
                CreateUnitHPR('uel0303', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
        end
        if Has('reap') then
            ForkThread(function()
                local seen = {}
                while not IsGameOver() do
                    WaitTicks(10)
                    local S = Sv.State
                    if S then
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() then
                                local id = u:GetEntityId()
                                if not seen[id] then seen[id] = GetGameTick() end
                                if GetGameTick() - seen[id] >= 30 then u:Kill() end
                            end
                        end
                    end
                end
            end)
        end
        ForkThread(function()
            local last, lastWall = GetGameTick(), GetSystemTimeSecondsOnlyForProfileUse()
            while not IsGameOver() do
                WaitTicks(100)
                local S = Sv.State
                local now = GetSystemTimeSecondsOnlyForProfileUse()
                local ticks = GetGameTick() - last
                if S and Has('perf') then
                    LOG(string.format("SURVPERF tick %d wave %d alive %d pending %d: %.2f ms a tick over the last %d ticks",
                        GetGameTick(), S.wave, S.alive, table.getn(S.pending), (now - lastWall) * 1000 / ticks, ticks))
                end
                last, lastWall = GetGameTick(), now
            end
        end)
        if Has('tactics') then
            -- to see the fighting tactics: every 200 ticks a player tank is put 20 away from a wave artillery piece (it should
            -- step back), and a wave experimental is hurt down to 30% once (it should fall back to its escort)
            ForkThread(function()
                local hurt = {}
                WaitTicks(300)
                while not IsGameOver() do
                    WaitTicks(200)
                    local S = Sv.State
                    if S then
                        local done = false
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() then
                                if not done and u.SvRole == 'arty' and not u.SvGarrison then
                                    local p = u:GetPosition()
                                    local x, z = p[1] + 20, p[3]
                                    pcall(CreateUnitHPR, 'uel0201', ArmyBrains[1].Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                                    LOG("SURVTAC tank put near artillery " .. u:GetUnitId() .. " at tick " .. GetGameTick())
                                    done = true
                                end
                                if u.ReforgedBoss and not hurt[u:GetEntityId()] and EntityCategoryContains(categories.EXPERIMENTAL, u) and u:GetHealth() > u:GetMaxHealth() * 0.5 then
                                    hurt[u:GetEntityId()] = true
                                    u:SetHealth(u, u:GetMaxHealth() * 0.3)
                                    LOG("SURVTAC experimental " .. u:GetUnitId() .. " hurt to 30% at tick " .. GetGameTick())
                                end
                            end
                        end
                    end
                end
            end)
        end
        if Has('pathprobe') then
            -- which unit sizes can walk from each gate to the first player's start? (one line per gate and unit)
            ForkThread(function()
                WaitTicks(60)
                local S = Sv.State
                local sx, sz = ArmyBrains[1]:GetArmyStartPos()
                local ids = { 'uel0106', 'ual0101', 'ual0201', 'xal0203', 'uel0303', 'url0303', 'xsl0303', 'uel0401' }
                for gi, g in S.allGates do
                    for _, id in ids do
                        local okc, u = pcall(CreateUnitHPR, id, S.armies[1].Name, g.x, GetTerrainHeight(g.x, g.z), g.z, 0, 0, 0)
                        if okc and u then
                            local bp = u:GetBlueprint()
                            local ok2, can = pcall(function() return u:CanPathTo({ sx, GetTerrainHeight(sx, sz), sz }) end)
                            LOG(string.format("SURVPATH gate %d (%s) at (%d,%d) unit %s footprint %sx%s -> start (%d,%d): %s", gi, tostring(g.layer), g.x, g.z, id,
                                tostring(bp.Footprint and bp.Footprint.SizeX), tostring(bp.Footprint and bp.Footprint.SizeZ), sx, sz, tostring(can)))
                            u:Destroy()
                        end
                    end
                end
                -- from the places where wave units were left standing (spots given by the option SurvivalSpots: x,z/x,z): can a tank go on?
                for spot in string.gfind(tostring(opts.SurvivalSpots or ''), '[^/]+') do
                    local _, _, x, z = string.find(spot, '(-?[%d.]+),(-?[%d.]+)')
                    x, z = tonumber(x), tonumber(z)
                    if x then
                        local okc, u = pcall(CreateUnitHPR, 'ual0201', S.armies[1].Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                        if okc and u then
                            local res = {}
                            for _, q in { { sx, sz }, { 254, 380 }, { 254, 330 }, { 254, 300 }, { 200, 400 }, { 320, 420 }, { 254, 470 } } do
                                local ok2, can = pcall(function() return u:CanPathTo({ q[1], GetTerrainHeight(q[1], q[2]), q[2] }) end)
                                table.insert(res, string.format("(%d,%d)=%s", q[1], q[2], tostring(can)))
                            end
                            LOG(string.format("SURVPATH from spot (%d,%d) height %.1f: %s", x, z, GetTerrainHeight(x, z), table.concat(res, " ")))
                            u:Destroy()
                        end
                    end
                end
                LOG("SURVPATH done")
            end)
        end
        if Has('trace') then
            -- the way of the first 4 land units made for waves 4 and 5: place, orders and the squad's target every 100 ticks
            local traced = {}
            local prev = Sv.Tuning.OnUnit
            Sv.Tuning.OnUnit = function(u, id, wave, role)
                if prev then pcall(prev, u, id, wave, role) end
                if (wave == 4 or wave == 5) and role == 'core' and table.getn(traced) < 4 and not EntityCategoryContains(categories.AIR, u) then table.insert(traced, u) end
            end
            ForkThread(function()
                while not IsGameOver() do
                    WaitTicks(100)
                    for i, u in traced do
                        if u and not u.Dead and not u:BeenDestroyed() then
                            local p = u:GetPosition()
                            local q = u:GetCommandQueue()
                            LOG(string.format("SURVTRACE t=%d #%d %s at (%d,%d) h %.1f orders %d", GetGameTick(), i, u:GetUnitId(), p[1], p[3], p[2], q and table.getn(q) or -1))
                        end
                    end
                end
            end)
        end
        if Has('nook') then
            -- who goes into the dead end at (254,436), and with which order (the first order of its queue)?
            ForkThread(function()
                local logged, lastp = {}, {}
                while not IsGameOver() do
                    WaitTicks(10)
                    local S = Sv.State
                    if S then
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() and not EntityCategoryContains(categories.AIR, u) then
                                local id = u:GetEntityId()
                                local p = u:GetPosition()
                                local dx, dz = p[1] - (u.SvPx or p[1]), p[3] - (u.SvPz or p[3])
                                local d = math.sqrt(dx * dx + dz * dz)
                                if d > 6 and GetGameTick() - (u.SvBorn or 0) < 15 and not logged[id] then
                                    logged[id] = true
                                    local q = u:GetCommandQueue()
                                    local first = q and q[1]
                                    local lp = lastp[id]
                                    LOG(string.format("SURVNOOK t=%d %s role %s at (%d,%d) h %.1f came from (%s) orders %d first %s (%s,%s) age %d",
                                        GetGameTick(), u:GetUnitId(), tostring(u.SvRole), p[1], p[3], p[2], lp and (math.floor(lp[1]) .. "," .. math.floor(lp[2])) or "?",
                                        q and table.getn(q) or -1, tostring(first and first.commandType), first and first.x and math.floor(first.x) or "-", first and first.z and math.floor(first.z) or "-", GetGameTick() - (u.SvBorn or 0)))
                                end
                                lastp[id] = { p[1], p[3] }
                            end
                        end
                    end
                end
            end)
        end
        if Has('leftover') then
            -- once the last wave is made, every 60 s: what is still alive (blueprint, place, layer, orders, health)
            ForkThread(function()
                while not IsGameOver() do
                    WaitTicks(600)
                    local S = Sv.State
                    if S then
                        LOG(string.format("SURVTAC t=%d wave %d: artillery step-backs %d, experimental fall-backs %d, focus bursts %d, recycled %d, gave up %d", GetGameTick(), S.wave, S.kites, S.fallbacks, S.focus, S.recycled, S.gaveUp))
                    end
                    if S and S.allSpawned then
                        local n = 0
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() then
                                n = n + 1
                                local p = u:GetPosition()
                                local q = u:GetCommandQueue()
                                LOG(string.format("SURVLEFT t=%d %s at (%d,%d) layer %s orders %d hp %d/%d sq %s", GetGameTick(), u:GetUnitId(), p[1], p[3], tostring(u:GetCurrentLayer()),
                                    q and table.getn(q) or -1, u:GetHealth(), u:GetMaxHealth(), tostring(u.SurvSquad and u.SurvSquad.id)))
                            end
                        end
                        LOG("SURVLEFT total " .. n)
                    end
                end
            end)
        end
        if Has('census') then
            -- every wave unit made, counted by blueprint, one line per wave 30 ticks after it is finished (and the first tech 1 raiders by wave)
            local census, lastTick = {}, {}
            Sv.Tuning.OnUnit = function(u, id, wave, role)
                census[wave] = census[wave] or {}
                census[wave][id] = (census[wave][id] or 0) + 1
                lastTick[wave] = GetGameTick()
            end
            ForkThread(function()
                local logged = {}
                while not IsGameOver() do
                    WaitTicks(10)
                    for w, t in lastTick do
                        if GetGameTick() - t >= 30 and logged[w] ~= t then
                            logged[w] = t
                            local parts, n, t1, t1all = {}, 0, 0, 0
                            for bp, c in census[w] do
                                table.insert(parts, bp .. "=" .. c)
                                n = n + c
                                local b = __blueprints[bp]
                                local cats = {}
                                for _, k in b.Categories or {} do cats[k] = true end
                                if cats.TECH1 then t1all = t1all + c end
                                if cats.TECH1 and cats.LAND and not cats.ANTIAIR and not cats.ENGINEER then t1 = t1 + c end
                            end
                            table.sort(parts)
                            LOG("SURVCENSUS w=" .. w .. " n=" .. n .. " t1land=" .. t1 .. " t1all=" .. t1all .. " " .. table.concat(parts, " "))
                        end
                    end
                end
            end)
        end
        if Has('shields') then
            ForkThread(function()
                while not IsGameOver() do
                    WaitTicks(300)
                    local S = Sv.State
                    if S then
                        local n = 0
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() and n < 40 then
                                local bp = u:GetBlueprint()
                                if bp.Defense and bp.Defense.Shield and (bp.Defense.Shield.ShieldSize or 0) > 0 then
                                    local on = u.MyShield and u:ShieldIsOn()
                                    local hp = u.MyShield and u.MyShield:GetHealth()
                                    LOG(string.format("SURVSHIELD %s tick %d shield on %s health %s of %s energy stored %s", u:GetUnitId(), GetGameTick(), tostring(on), tostring(hp),
                                        tostring(u.MyShield and u.MyShield:GetMaxHealth()), tostring(S.armies[1]:GetEconomyStored('ENERGY'))))
                                    n = n + 1
                                end
                            end
                        end
                    end
                end
            end)
        end
        if Has('photos') then
            -- photos: asks the interface (survival_run.lua) for a picture when a squad of each kind is on its way
            ForkThread(function()
                local done = {}
                local function Shot(name, x, z, zoom, note)
                    if done[name] then return false end
                    done[name] = true
                    Sync.TestPhoto = { name = name, x = x, y = GetTerrainHeight(x, z), z = z, zoom = zoom, h = 2.4, p = 0.65 }
                    LOG(string.format("SURVPHOTO %s asked at tick %d at (%d, %d): %s", name, GetGameTick(), x, z, note or ''))
                    return true
                end
                while not IsGameOver() do
                    WaitTicks(25)
                    local S = Sv.State
                    if S then
                        local now = GetGameTick()
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() and u:GetUnitId() == 'uel0401' and u.MyShield and u:ShieldIsOn() and now - (u.SvBorn or now) > 60 then
                                local p = u:GetPosition()
                                if Shot('fatboy', p[1], p[3], 34, 'a Fatboy, shield health ' .. tostring(u.MyShield:GetHealth())) then break end
                            end
                        end
                        for _, sq in S.squads do
                            if sq.born and now - sq.born >= 250 and not sq.garrison and sq.cx then
                                local n, ids, nid, aa, shield, fighters, attack = 0, {}, 0, 0, 0, 0, 0
                                for _, u in sq.units do
                                    if not u.Dead and not u:BeenDestroyed() then
                                        n = n + 1
                                        local id = u:GetUnitId()
                                        if not ids[id] then ids[id] = true; nid = nid + 1 end
                                        if u.SvRole == 'aa' then aa = aa + 1 end
                                        if u.SvRole == 'shield' then shield = shield + 1 end
                                        if u.SvRole == 'fighter' then fighters = fighters + 1 end
                                        if u.SvRole == 'bomber' or u.SvRole == 'gunship' then attack = attack + 1 end
                                    end
                                end
                                local note = string.format("squad %d wave %d %s, %d units, %d kinds, %d AA, %d shields", sq.id, sq.wave or 0, sq.class, n, nid, aa, shield)
                                local shot = false
                                if sq.class == 'land' and n >= 8 and nid >= 3 and aa > 0 then
                                    shot = Shot('formation', sq.cx, sq.cz, 60, note) or Shot('aa', sq.cx, sq.cz, 45, note)
                                elseif sq.class == 'air' and fighters >= 2 and attack >= 3 then
                                    shot = Shot('airgroup', sq.cx, sq.cz, 95, note .. ', fighters ' .. fighters .. ', attackers ' .. attack)
                                elseif sq.class == 'navy' and n >= 3 then
                                    shot = Shot('naval', sq.cx, sq.cz, 70, note)
                                end
                                if shot then break end
                            end
                        end
                        local p = S.pockets and S.pockets[1]
                        if p and now - p.born > 200 then Shot('pocket', p.x, p.z, 90, 'pocket ' .. p.kind) end
                    end
                end
            end)
        end
        if Has('watermex') then
            -- a mass extractor of army 1 in shallow water, out of reach of bombers and gunships (they have no way to hit the seabed):
            -- logs its layer, whether any squad picks it as its target, and the air units idling near it
            ForkThread(function()
                WaitTicks(5)
                local S = Sv.State
                local p0 = cdr:GetPosition()
                local best
                for r = 40, 200, 20 do
                    for a = 0, 11 do
                        local x, z = p0[1] + r * math.cos(a * 0.5236), p0[3] + r * math.sin(a * 0.5236)
                        local depth = GetSurfaceHeight(x, z) - GetTerrainHeight(x, z)
                        if depth > 1.5 and depth < 8 and not best then best = { x, z, depth } end
                    end
                end
                if not best then LOG("SURVWATER no shallow water within 200 of the commander") return end
                local m = CreateUnitHPR('ueb1103', 1, best[1], GetTerrainHeight(best[1], best[2]), best[2], 0, 0, 0)
                LOG(string.format("SURVWATER mex at (%d, %d) depth %.1f layer %s", best[1], best[2], best[3], tostring(m:GetCurrentLayer())))
                local targeted, idle = {}, 0
                local lastLog = 0
                while not IsGameOver() do
                    WaitTicks(50)
                    for _, sq in S.squads do
                        if sq.target and sq.target.u == m and not targeted[sq.id] then
                            targeted[sq.id] = true
                            LOG(string.format("SURVWATER squad %d (%s) took the water mex as its target at tick %d", sq.id, sq.class, GetGameTick()))
                        end
                    end
                    for _, u in S.units do
                        if not u.Dead and not u:BeenDestroyed() and EntityCategoryContains(categories.AIR, u) then
                            local p = u:GetPosition()
                            local dx, dz = p[1] - best[1], p[3] - best[2]
                            if dx * dx + dz * dz < 60 * 60 and u:IsIdleState() and GetGameTick() - (u.SvBorn or 0) > 300 then idle = idle + 1 end
                        end
                    end
                    if GetGameTick() - lastLog >= 300 then
                        lastLog = GetGameTick()
                        LOG(string.format("SURVWATER tick %d: idle air checks near the water mex so far %d, mex alive %s, squads that targeted it %d", GetGameTick(), idle, tostring(not m.Dead), table.getn(targeted)))
                    end
                end
            end)
        end
        if Has('fatboy') then
            -- a Fatboy and a mobile shield of the wave army, near the players, to see that their shields stand (energy of the army)
            ForkThread(function()
                WaitTicks(40)
                local S = Sv.State
                local army = S.armies[1]
                local p0 = cdr:GetPosition()
                local made = {}
                for i, id in { 'uel0401', 'uel0307', 'uel0307', 'ual0307' } do
                    local x, z = p0[1] + 40 + i * 14, p0[3] + 30
                    local ok, u = pcall(CreateUnitHPR, id, army.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                    if ok and u then
                        table.insert(made, u)
                        u.SvBorn = GetGameTick()
                        if id == 'uel0401' then
                            WaitTicks(60)
                            LOG(string.format("SURVFATBOY at (%d, %d) shield on %s health %s of %s", x, z, tostring(u.MyShield and u:ShieldIsOn()), tostring(u.MyShield and u.MyShield:GetHealth()), tostring(u.MyShield and u.MyShield:GetMaxHealth())))
                            Sync.TestPhoto = { name = 'fatboy', x = x, y = GetTerrainHeight(x, z), z = z, zoom = 30, h = 2.4, p = 0.6 }
                        end
                    end
                end
                WaitTicks(200)
                for _, u in made do
                    if not u.Dead then LOG(string.format("SURVFATBOY %s shield on %s health %s of %s, army energy stored %s", u:GetUnitId(), tostring(u.MyShield and u:ShieldIsOn()), tostring(u.MyShield and u.MyShield:GetHealth()), tostring(u.MyShield and u.MyShield:GetMaxHealth()), tostring(army:GetEconomyStored('ENERGY')))) end
                end
                -- the shield takes damage: hit the Fatboy's shield with a shell, it must lose health while the Fatboy's own health stays
                local fat = made[1]
                if fat and not fat.Dead and fat.MyShield then
                    local before, hp0 = fat.MyShield:GetHealth(), fat:GetHealth()
                    DamageArea(cdr, fat:GetPosition(), 3, 5000, 'Normal', true)
                    WaitTicks(5)
                    LOG(string.format("SURVFATBOY after 5000 damage: shield %s -> %s, Fatboy health %s -> %s", tostring(before), tostring(fat.MyShield:GetHealth()), tostring(hp0), tostring(fat:GetHealth())))
                end
            end)
        end
        if Has('nestkill') then
            ForkThread(function()
                WaitTicks(150)
                for _, n in Sv.State.nests do
                    if n.core and not n.core.Dead then n.core:Kill() end
                end
            end)
        end
        Sync.TestSurvival = 'started'
    end
end
