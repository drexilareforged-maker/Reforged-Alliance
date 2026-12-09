-- The avatars column's idle engineers and idle factories buttons (fix 40, 2026-12-09; a long-time player's report: the
-- "free engis" indicator a black square with its count "1"). As in the original game: the commander is never an idle
-- engineer (its own portrait shows its idle mark), so with only the commander idle there is no idle engineers button;
-- the button shows the picture of the highest tier of idle engineer (T1, T2, the UEF's T2 field engineer, T3, the
-- support commander) of the player's faction, drawn, and counts the idle engineers alone; its list counts each tier.
-- A busy engineer (a drone guarding its commander, with the lobby's drones for every faction) is not counted; a drone
-- told to stop goes back to assisting its commander at once (the original's own pod order, AssistCommander), so it is
-- never idle while its commander lives. Idle factories: structures only, as the original (an idle Fatboy is no idle
-- factory); a land factory shows its picture.
-- Run: work/panels/run.ps1 -Test idle_engineers.lua [-Faction 1..4] [-Scale 2] [-Options 'ReforgedDrones=all']
-- [-Window -GameArgs '/shots,<folder>'] (pictures of the column), or tools/reforged_tests.ps1 -Test idle_engineers.lua
-- (cheats on: the units come by the test callback TestSpawn).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function arg(name)
    local a = GetCommandLineArg(name, 1)
    return a and a[1]
end

ForkThread(function()
    WaitSeconds(5)
    local A = import('/lua/ui/game/avatars.lua')
    local army = GetFocusArmy()
    local faction = GetArmiesTable().armiesTable[army].faction + 1
    local F = import('/lua/factions.lua').Factions[faction]
    local key = ({ 'uef', 'aeon', 'cybran', 'seraphim' })[faction]
    local prefix = ({ 'ue', 'ua', 'ur', 'xs' })[faction]
    local scale = moho64ui_InterfaceScale and moho64ui_InterfaceScale() or 1
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local shots = arg('/shots')
    LOG(string.format("TEST note: faction %s, interface scale %s, drones %s", key, tostring(scale), tostring(options.ReforgedDrones)))
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("the player's commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    local spawned = 0
    local function spawn(bp, count, dx)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = army, x = home[1] - 20 + (dx or 0), z = home[3] - 14 - 4 * spawned, count = count or 1 } }, false)
        spawned = spawned + 1
    end
    local function idleIds()
        local list = {}
        for _, u in GetIdleEngineers() or {} do table.insert(list, u:GetBlueprint().BlueprintId) end
        table.sort(list)
        return table.concat(list, ',')
    end
    -- how a control's picture is drawn, from the program's own drawing of the interface at 5 x 5 points over it: the
    -- share of the points it changes (drawn with it against drawn without it: 0.00 for the black square, whose picture
    -- is a clear colour over the button's black inside) and the share that is bright (not black)
    -- (the world views hidden meanwhile: the interface's drawing alone, without the world's picture, is quick)
    local function shares(c)
        local WV = import('/lua/ui/game/worldview.lua')
        local hidden = {}
        for _, name in { 'viewLeft', 'viewRight' } do
            local v = WV[name]
            if v and not v:IsHidden() then v:Hide() table.insert(hidden, v) end
        end
        local points, with = {}, {}
        for i = 1, 5 do
            for j = 1, 5 do
                table.insert(points, { c.Left() + c.Width() * (i - 0.5) / 5, c.Top() + c.Height() * (j - 0.5) / 5 })
            end
        end
        for k, p in points do with[k] = moho64ui_PixelAt(p[1], p[2]) end
        c:Hide()
        local changed, bright = 0, 0
        for k, p in points do
            local w = with[k]
            if w then
                if w ~= moho64ui_PixelAt(p[1], p[2]) then changed = changed + 1 end
                local r, g, b = tonumber(string.sub(w, 3, 4), 16), tonumber(string.sub(w, 5, 6), 16), tonumber(string.sub(w, 7, 8), 16)
                if math.max(r, g, b) >= 0x30 then bright = bright + 1 end
            end
        end
        c:Show()
        for _, v in hidden do v:Show() end
        return changed / table.getn(points), bright / table.getn(points)
    end
    local function checkDrawn(tag, c)
        local changed, bright = shares(c)
        LOG(string.format("TEST note: %s: the picture changes %.2f of the button's middle, %.2f bright", tag, changed, bright))
        check(tag .. ": the picture is drawn over the button", changed >= 0.25, true)
        check(tag .. ": the picture is not a black square", bright >= 0.2, true)
    end
    local function shot(name)
        if shots then
            local file = string.format('%s\\avatars-%s-%s-%s.png', shots, key, name, tostring(scale))
            LOG("TEST note: picture " .. file .. " " .. tostring(moho64ui_InterfacePng(file)))
        end
    end

    -- the idle engineers button as it should be: there, the picture of the player's faction's engineer of that tier,
    -- in the game's files, loaded and drawn, and the count
    local function checkButton(tag, tier, count)
        local b = A.controls.idleEngineers
        check(tag .. ": the idle engineers button is there", b and true or false, true)
        if not b then return end
        local want = '/textures/ui/common' .. F.IdleEngTextures[tier]
        check(tag .. ": its picture is the " .. key .. " " .. tier .. " engineer's", moho64ui_Describe(b.icon), 'bitmap ' .. want)
        check(tag .. ": that picture is in the game's files", DiskGetFileInfo(want) and true or false, true)
        check(tag .. ": and loaded", (b.icon.BitmapWidth() or 0) > 0, true)
        checkDrawn(tag, b.icon)
        check(tag .. ": the count is the idle engineers'", b.count:GetText(), tostring(count))
    end

    -- 1. the commander alone, idle: no idle engineers button
    WaitSeconds(1)
    check("the commander is idle", cdr:IsIdle(), true)
    check("the commander is not an idle engineer", idleIds(), '')
    check("no idle engineers button for the commander alone", A.controls.idleEngineers and true or false, false)
    if A.controls.idleEngineers then
        local changed, bright = shares(A.controls.idleEngineers.icon)
        LOG(string.format("TEST note: the commander's button: count %s, picture %s, it changes %.2f of the button's middle, %.2f bright",
            A.controls.idleEngineers.count:GetText(), moho64ui_Describe(A.controls.idleEngineers.icon), changed, bright))
    end
    shot('commander-alone')
    local count = 0

    -- 2. with the lobby's drones for every faction: a drone bought for the commander guards it, so it is not idle; told
    -- to stop, it goes back to assisting its commander (the original's pod order), so it is still not idle
    if options.ReforgedDrones == 'all' and faction ~= 1 then
        SelectUnits({ cdr })
        SimCallback({ Func = 'ReforgedDrone', Args = {} }, true)
        SelectUnits(nil)
        local waited, drone = 0, nil
        while waited < 120 and not drone do
            WaitSeconds(1)
            waited = waited + 1
            UISelectionByCategory('POD', false, false, false, false)
            drone = (GetSelectedUnits() or {})[1]
            SelectUnits(nil)
        end
        LOG("TEST note: the bought drone came after " .. waited .. " s")
        check("the drone bought for the commander came", drone and drone:GetBlueprint().BlueprintId, 'uea0001')
        WaitSeconds(2)
        check("the drone guarding its commander is not idle: still no idle engineers button", A.controls.idleEngineers and true or false, false)
        if drone then
            SelectUnits({ drone })
            IssueCommand('UNITCOMMAND_Stop')
            SelectUnits(nil)
            WaitSeconds(2)
            local queue = {}
            for _, c in drone:GetCommandQueue() or {} do table.insert(queue, c.type) end
            LOG("TEST note: the drone, stopped: its orders " .. table.concat(queue, ','))
            check("the drone, stopped, assists its commander again: not idle", drone:IsIdle(), false)
            check("the drone, stopped: not an idle engineer", idleIds(), '')
            check("the drone, stopped: still no idle engineers button", A.controls.idleEngineers and true or false, false)
        end
    end

    -- 3. one tier after the other: the button shows the highest one's picture, of the player's faction
    local tiers = {
        { key = 'T1', bp = prefix .. 'l0105' },
        { key = 'T2', bp = prefix .. 'l0208' },
        { key = 'T2F', bp = 'xel0209', uef = true },
        { key = 'T3', bp = prefix .. 'l0309' },
        { key = 'SCU', bp = prefix .. 'l0301' },
    }

    for _, t in tiers do
        if not t.uef or faction == 1 then
            spawn(t.bp, 2)
            count = count + 2
            WaitSeconds(2)
            checkButton(t.key, t.key, count)
        end
    end
    shot('engineers')
    -- the list beside it: one line per tier, each with its own count (a busy drone is not counted)
    local b = A.controls.idleEngineers
    if b then
        b.expandCheck:SetCheck(true)
        WaitSeconds(0.5)
        local list = b.expandCheck.expandList
        check("the idle engineers' list opens", list ~= nil, true)
        if list then
            local lines = {}
            for i, e in list.icons or {} do
                if e.count and not e.count:IsHidden() then table.insert(lines, i .. '=' .. e.count:GetText()) end
            end
            table.sort(lines)
            check("the list counts each tier", table.concat(lines, ' '), faction == 1 and '1=2 2=2 3=2 4=2 5=2' or '1=2 2=2 4=2 5=2')
            shot('engineers-list')
        end
        b.expandCheck:SetCheck(false)
        WaitSeconds(0.3)
    end

    -- 4. factories: an idle Fatboy is not an idle factory; a land factory is, with its picture
    spawn('uel0401', 1, 40)
    WaitSeconds(3)
    local mobile = false
    for _, u in GetIdleFactories() or {} do if u:GetBlueprint().BlueprintId == 'uel0401' then mobile = true end end
    check("an idle Fatboy is not an idle factory", mobile, false)
    check("no idle factories button for it", A.controls.idleFactories and true or false, false)
    spawn(prefix .. 'b0101', 1, -12)
    WaitSeconds(3)
    local fb = A.controls.idleFactories
    check("an idle land factory gives the idle factories button", fb and true or false, true)
    if fb then
        local want = '/textures/ui/common' .. F.IdleFactoryTextures.LAND[1]
        check("its picture is the " .. key .. " tech 1 land factory's", moho64ui_Describe(fb.icon), 'bitmap ' .. want)
        checkDrawn("the land factory", fb.icon)
        check("its count", fb.count:GetText(), '1')
    end
    shot('factories')
    LOG("TEST done: " .. failed .. " failed")
end)
