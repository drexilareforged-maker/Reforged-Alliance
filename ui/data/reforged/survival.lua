-- Reforged's Survival mode, the interface's half (ours, 2026-12-19). The simulation's half is
-- /moho64ui/reforged/survival_sim.lua; each beat's Sync.ReforgedSurvival reaches OnSync from our hook of
-- /lua/UserSync.lua. Shows a small panel at the top of the screen (the wave, the countdown, the enemy units alive,
-- the nests left), a notice for each thing that happens (a wave on its way and from where, a nest destroyed, the last
-- wave) and, at the end, the score: the waves survived. English, and Russian when the game's language is Russian.
-- Nothing here changes the game; every player's interface is told the same.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

-- for the tests: what the interface showed
State = { last = nil, lines = {}, panel = {}, created = false, ended = false, said = {} }
-- a test may make the language 'en' or 'ru': Config.language; and the news 'full', 'short' or 'none': Config.news
Config = {}

local Text = {
    title = { "Survival", "Выживание" },
    waveOf = { "Wave %d of %d", "Волна %d из %d" },
    wave = { "Wave %d", "Волна %d" },
    firstIn = { "First wave in %s", "Первая волна через %s" },
    nextIn = { "Next wave in %s", "Следующая волна через %s" },
    bossNote = { "boss wave", "волна с боссом" },
    alive = { "Enemy units alive: %d (limit %d)", "Вражеских юнитов: %d (предел %d)" },
    nests = { "Nests left: %d of %d", "Гнёзд осталось: %d из %d" },
    lastWave = { "Last wave: destroy it to win", "Последняя волна: уничтожьте её, чтобы победить" },
    startEndless = { "Survival begins: the waves never end. The first wave arrives in %s.",
        "Выживание начинается: волны не кончаются. Первая волна придёт через %s." },
    start = { "Survival begins: %d waves, %s difficulty. The first wave arrives in %s.",
        "Выживание начинается: волн — %d, сложность — %s. Первая волна придёт через %s." },
    spawn = { "Wave %d is coming (%d units) from: %s", "Идёт волна %d (юнитов: %d), откуда: %s" },
    spawnBoss = { "BOSS WAVE %d is coming (%d units) from: %s", "ВОЛНА С БОССОМ %d (юнитов: %d), откуда: %s" },
    held = { "Wave %d is held back: too many enemy units are still alive (%d of %d allowed)",
        "Волна %d задержана: враг ещё слишком многочислен (%d из %d)" },
    nest = { "A nest at the %s edge is destroyed. Later waves are weaker (%d of %d nests destroyed).",
        "Гнездо (%s) уничтожено. Следующие волны слабее (уничтожено гнёзд: %d из %d)." },
    final = { "That was the last wave. Destroy what is left to win.", "Это была последняя волна. Уничтожьте остатки врага, чтобы победить." },
    none = { "Survival is on, but this game has no enemy slot, or no human. Add an AI slot on another team: it becomes the wave army. This game plays as a normal one.",
        "Выживание включено, но в игре нет вражеского слота или человека. Добавьте слот ИИ в другой команде: он станет армией волн. Эта игра идёт как обычная." },
    win = { "Victory! You survived all %d waves.", "Победа! Вы пережили все волны (%d)." },
    loseOf = { "Defeat. Waves survived: %d of %d.", "Поражение. Волн пережито: %d из %d." },
    lose = { "Defeat. Waves survived: %d.", "Поражение. Волн пережито: %d." },
    stats = { "Enemy units destroyed: %d. Nests destroyed: %d of %d. Time: %s.",
        "Уничтожено вражеских юнитов: %d. Гнёзд уничтожено: %d из %d. Время: %s." },
    easy = { "easy", "лёгкая" }, normal = { "normal", "обычная" }, hard = { "hard", "тяжёлая" }, brutal = { "brutal", "жестокая" },
    adaptive = { "Adaptive: %s", "Адаптивная сложность: %s" },
    sites = { "Enemy sites: artillery %d, missiles %d, doomsday %d", "Вражеские объекты: артиллерия %d, ракеты %d, оружие конца света %d" },
    nukeIn = { "MISSILE LAUNCH IN %s", "ЗАПУСК РАКЕТЫ ЧЕРЕЗ %s" },
    pocketArty = { "The enemy has set up a long-range artillery position in the %s of the map, about %d units from your nearest base. It will shell your bases: go and destroy it.",
        "Враг построил позицию дальнобойной артиллерии в %s карты, примерно в %d юнитов от ближайшей вашей базы. Она будет обстреливать ваши базы: уничтожьте её." },
    pocketNuke = { "The enemy has set up a strategic missile launcher in the %s of the map, about %d units from your nearest base. Build missile defence, or go and destroy it.",
        "Враг построил стратегическую ракетную установку в %s карты, примерно в %d юнитов от ближайшей вашей базы. Постройте ПРО или уничтожьте её." },
    pocketDoom = { "The enemy has set up a doomsday weapon in the %s of the map, about %d units from your nearest base. Destroy it before it destroys you.",
        "Враг построил оружие конца света в %s карты, примерно в %d юнитов от ближайшей вашей базы. Уничтожьте его, пока оно не уничтожило вас." },
    -- (the lobby's Enemy News on Short: enough to go and look, not what stands where)
    spawnShort = { "Wave %d is coming from: %s", "Идёт волна %d, откуда: %s" },
    spawnBossShort = { "BOSS WAVE %d is coming from: %s", "ВОЛНА С БОССОМ %d, откуда: %s" },
    pocketShort = { "The enemy is building something out there. Send scouts to find it.", "Враг что-то строит на карте. Отправьте разведку." },
    nukeFireShort = { "A strategic missile was launched!", "Запущена стратегическая ракета!" },
    aliveShort = { "Enemy units alive: %d", "Вражеских юнитов: %d" },
    sitesShort = { "Enemy sites: %d", "Вражеских объектов: %d" },
    pocketDown = { "Enemy site destroyed: %s.", "Вражеский объект уничтожен: %s." },
    pocketDownShort = { "An enemy site was destroyed.", "Вражеский объект уничтожен." },
    kindArty = { "artillery position", "артиллерийская позиция" },
    kindNuke = { "missile launcher", "ракетная установка" },
    kindDoom = { "doomsday weapon", "оружие конца света" },
    nukeWarn = { "WARNING: a strategic missile will be launched in %d seconds!", "ВНИМАНИЕ: стратегическая ракета будет запущена через %d сек.!" },
    nukeFire = { "A strategic missile was launched at your bases (%s of the map)!", "Стратегическая ракета запущена по вашим базам (в %s карты)!" },
    sitesEnd = { "Enemy sites destroyed: %d of %d.", "Вражеских объектов уничтожено: %d из %d." },
    n = { "north", "север" }, ne = { "north-east", "северо-восток" }, e = { "east", "восток" }, se = { "south-east", "юго-восток" },
    s = { "south", "юг" }, sw = { "south-west", "юго-запад" }, w = { "west", "запад" }, nw = { "north-west", "северо-запад" },
    -- (where on the map, as a phrase: "в юго-западной части карты")
    part_n = { "north", "северной части" }, part_ne = { "north-east", "северо-восточной части" }, part_e = { "east", "восточной части" },
    part_se = { "south-east", "юго-восточной части" }, part_s = { "south", "южной части" }, part_sw = { "south-west", "юго-западной части" },
    part_w = { "west", "западной части" }, part_nw = { "north-west", "северо-западной части" },
}

function Russian()
    if Config.language then return Config.language == 'ru' end
    local l = ''
    pcall(function() l = tostring(rawget(_G, '__language') or '') end)
    l = string.lower(l)
    return l == 'ru' or string.sub(l, 1, 3) == 'ru-' or string.sub(l, 1, 3) == 'ru_'
end

function Say(key, ...)
    local row = Text[key]
    if not row then return tostring(key) end
    local text = Russian() and row[2] or row[1]
    if arg.n > 0 then return string.format(text, unpack(arg)) end
    return text
end

-- how much the interface tells of the enemy (the lobby's ReforgedSurvivalNews): 'full' (default) | 'short' | 'none'. Only what is shown: the game
-- is the same with each.
local function News()
    local v = Config.news
    if not v then pcall(function() v = SessionGetScenarioInfo().Options.ReforgedSurvivalNews end) end
    return (v == 'short' or v == 'none') and v or 'full'
end

local function Clock(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    return string.format("%d:%02d", math.floor(seconds / 60), math.mod(seconds, 60))
end

local function Directions(list)
    local words = {}
    for _, d in list or {} do table.insert(words, Say(d)) end
    return table.concat(words, ", ")
end

local function Notice(text, color)
    table.insert(State.lines, text)
    if table.getn(State.lines) > 100 then table.remove(State.lines, 1) end
    local ok, why = pcall(function() import('/moho64ui/reforged/hud.lua').Notice(text, color, 14) end)
    if not ok then LOG("Reforged survival: notice: " .. tostring(why)) end
end

-- ---- the panel -------------------------------------------------------------------------------------------------------

local controls = {}

local function CreatePanel()
    if controls.group or not GetFrame then return end
    local frame = GetFrame(0)
    local group = Group(frame)
    group.Depth:Set(1000)
    group.Width:Set(440)
    group.Height:Set(58)
    LayoutHelpers.AtHorizontalCenterIn(group, frame)
    LayoutHelpers.AtTopIn(group, frame, 48)
    group:DisableHitTest(true)
    local back = Bitmap(group)
    back:SetSolidColor('90000000')
    LayoutHelpers.FillParent(back, group)
    back:DisableHitTest()
    controls.group = group
    local sizes = { 17, 14, 12, 12, 12, 12 }
    local tops = { 4, 24, 41, 57, 73, 89 }
    controls.lines = {}
    for i = 1, 6 do
        local line = UIUtil.CreateText(group, '', sizes[i], UIUtil.bodyFont)
        line:SetDropShadow(true)
        line:DisableHitTest()
        LayoutHelpers.AtHorizontalCenterIn(line, group)
        LayoutHelpers.AtTopIn(line, group, tops[i])
        controls.lines[i] = line
    end
    State.created = true
end

-- the lines of the panel for a status `t`
function PanelText(t)
    local one, two, three, four, five, color = '', '', '', '', '', 'ffe8eef2'
    local total = t.n or 0
    local news = News()
    if t.s == 'wait' then
        one = Say('title') .. ": " .. Say('firstIn', Clock(t.t))
        if t.boss then color = 'fff0b070' end
    elseif t.s == 'run' then
        if total > 0 then one = Say('waveOf', t.w or 0, total) else one = Say('wave', t.w or 0) end
        if (t.t or 0) > 0 then
            two = Say('nextIn', Clock(t.t))
            if t.boss then two = two .. " (" .. Say('bossNote') .. ")"; color = 'fff0b070' end
        end
    elseif t.s == 'final' then
        one = Say('lastWave')
        color = 'fff0b070'
    end
    if t.s == 'run' or t.s == 'final' then
        if news == 'full' then three = Say('alive', t.alive or 0, t.cap or 0)
        elseif news == 'short' then three = Say('aliveShort', t.alive or 0) end
    end
    if (t.nestsTotal or 0) > 0 then
        local nests = Say('nests', t.nests or 0, t.nestsTotal)
        if two == '' then two = nests elseif three == '' then three = nests else three = three .. "  -  " .. nests end
    end
    if t.a ~= nil then
        local pct = t.a
        local word = (pct > 0 and "+" or "") .. tostring(pct) .. "%"
        four = Say('adaptive', word)
    end
    if (t.pa or 0) + (t.pn or 0) + (t.pd or 0) > 0 then
        if news == 'full' then five = Say('sites', t.pa or 0, t.pn or 0, t.pd or 0)
        elseif news == 'short' then five = Say('sitesShort', (t.pa or 0) + (t.pn or 0) + (t.pd or 0)) end
    end
    return one, two, three, color, four, five
end

-- [panelsaway] the game's panels put away (the photo mode): this one too; brought back: as the last news had it
local lastNews = false
function PanelsChanged()
    if import('/moho64ui/reforged/hud.lua').PanelsAway() then
        if controls.group and not IsDestroyed(controls.group) then controls.group:Hide() end
    elseif lastNews then
        Update(lastNews)
    end
end

function Update(t)
    lastNews = t
    if t.s == 'end' or t.s == 'none' then
        if controls.group then controls.group:Hide() end
        if State.noticeTop and State.noticeTop ~= 110 then
            State.noticeTop = nil
            pcall(function() import('/moho64ui/reforged/hud.lua').SetNoticeTop(110) end)
        end
        return
    end
    local one, two, three, color, four, five = PanelText(t)
    local nukeLine = ''
    if t.nk and t.nk <= 90 and News() == 'full' then nukeLine = Say('nukeIn', Clock(t.nk)) end
    State.panel = { one, two, three, four, five, nukeLine }
    CreatePanel()
    if not controls.group then return end
    if import('/moho64ui/reforged/hud.lua').PanelsAway() then return PanelsChanged() end  -- [panelsaway]
    controls.group:Show()
    local texts = { one, two, three, '', '', '' }
    local colors = { color, 'ffe8eef2', 'ffe8eef2', 'ffa8c0d0', 'ffe0b080', 'fff06060' }
    -- the extra lines follow each other: adaptive, enemy sites, the missile countdown (red)
    local at = 4
    for _, extra in { { four, 'ffa8c0d0' }, { five, 'ffe0b080' }, { nukeLine, 'fff06060' } } do
        if extra[1] ~= '' then
            texts[at] = extra[1]
            colors[at] = extra[2]
            at = at + 1
        end
    end
    local last = 3
    for i = 1, 6 do
        controls.lines[i]:SetText(texts[i])
        controls.lines[i]:SetColor(colors[i])
        if texts[i] ~= '' and i > last then last = i end
    end
    local height = ({ 58, 58, 58, 76, 92, 108 })[last]
    controls.group.Height:Set(height)
    -- (the notices start below the panel)
    if State.noticeTop ~= 52 + height then
        State.noticeTop = 52 + height
        pcall(function() import('/moho64ui/reforged/hud.lua').SetNoticeTop(State.noticeTop) end)
    end
end

-- ---- the end ---------------------------------------------------------------------------------------------------------

local function ShowEnd(e)
    State.ended = true
    local lines = {}
    if e.win then
        table.insert(lines, Say('win', e.n or 0))
    elseif (e.n or 0) > 0 then
        table.insert(lines, Say('loseOf', e.survived or 0, e.n))
    else
        table.insert(lines, Say('lose', e.survived or 0))
    end
    table.insert(lines, Say('stats', e.killed or 0, e.nestsDestroyed or 0, e.nestsTotal or 0, Clock(e.seconds)))
    if (e.pockets or 0) > 0 and News() ~= 'none' then table.insert(lines, Say('sitesEnd', e.pocketsCleared or 0, e.pockets)) end
    State.endLines = lines
    for i, line in lines do Notice(line, e.win and 'ff90e090' or 'fff08080') end
    if not GetFrame then return end
    local ok, why = pcall(function()
        local frame = GetFrame(0)
        local group = Group(frame)
        group.Depth:Set(1100)
        group.Width:Set(560)
        group.Height:Set(150)
        LayoutHelpers.AtHorizontalCenterIn(group, frame)
        LayoutHelpers.AtVerticalCenterIn(group, frame, -120)
        group:DisableHitTest(true)
        local back = Bitmap(group)
        back:SetSolidColor('c0000000')
        LayoutHelpers.FillParent(back, group)
        back:DisableHitTest()
        local head = UIUtil.CreateText(group, Say('title'), 22, UIUtil.titleFont)
        head:SetColor(e.win and 'ff90e090' or 'fff08080')
        head:SetDropShadow(true)
        head:DisableHitTest()
        LayoutHelpers.AtHorizontalCenterIn(head, group)
        LayoutHelpers.AtTopIn(head, group, 10)
        local y = 44
        for i, line in lines do
            local text = UIUtil.CreateText(group, line, 16, UIUtil.bodyFont)
            text:SetColor('ffe8eef2')
            text:SetDropShadow(true)
            text:DisableHitTest()
            LayoutHelpers.AtHorizontalCenterIn(text, group)
            LayoutHelpers.AtTopIn(text, group, y)
            y = y + 28
        end
        controls.endGroup = group
        ForkThread(function()
            WaitSeconds(45)
            if controls.endGroup then controls.endGroup:Destroy(); controls.endGroup = nil end
        end)
    end)
    if not ok then LOG("Reforged survival: the end panel: " .. tostring(why)) end
end

-- ---- what happened ---------------------------------------------------------------------------------------------------

local function Happened(e)
    local k = e.k
    local news = News()
    if news == 'none' and (k == 'wave' or k == 'held' or k == 'pocket' or k == 'pocketDown') then return end
    if news ~= 'full' and k == 'nukeWarn' then return end
    if k == 'start' then
        if (e.n or 0) > 0 then
            Notice(Say('start', e.n, Say(e.d or 'normal'), Clock(e.first)))
        else
            Notice(Say('startEndless', Clock(e.first)))
        end
    elseif k == 'wave' then
        local key = e.boss and 'spawnBoss' or 'spawn'
        local color = e.boss and 'fff0b070' or 'ffe8eef2'
        if news == 'short' then Notice(Say(key .. 'Short', e.w or 0, Directions(e.dirs)), color)
        else Notice(Say(key, e.w or 0, e.units or 0, Directions(e.dirs)), color) end
    elseif k == 'held' then
        Notice(Say('held', e.w or 0, e.alive or 0, e.cap or 0), 'ffe0a060')
    elseif k == 'nest' then
        Notice(Say('nest', Say(e.dir or 'n'), e.destroyed or 0, e.total or 0), 'ff90e090')
    elseif k == 'pocket' then
        if news == 'short' then return Notice(Say('pocketShort'), 'fff08060') end
        local key = e.type == 'nuke' and 'pocketNuke' or (e.type == 'doom' and 'pocketDoom' or 'pocketArty')
        Notice(Say(key, Say('part_' .. (e.dir or 'n')), e.dist or 0), 'fff08060')
    elseif k == 'pocketDown' then
        if news == 'short' then return Notice(Say('pocketDownShort'), 'ff90e090') end   -- (its guns can fall unseen: which kind it was is not told)
        local key = e.type == 'nuke' and 'kindNuke' or (e.type == 'doom' and 'kindDoom' or 'kindArty')
        Notice(Say('pocketDown', Say(key)), 'ff90e090')
    elseif k == 'nukeWarn' then
        Notice(Say('nukeWarn', e.t or 0), 'fff06060')
    elseif k == 'nukeFire' then
        if news ~= 'full' then return Notice(Say('nukeFireShort'), 'fff06060') end   -- (the game's own voice tells of a launch too)
        Notice(Say('nukeFire', Say('part_' .. (e.dir or 'n'))), 'fff06060')
    elseif k == 'final' then
        Notice(Say('final'), 'fff0b070')
    elseif k == 'end' then
        ShowEnd(e)
    end
end

-- Sync.ReforgedSurvival of a beat (our hook of /lua/UserSync.lua)
function OnSync(t)
    if type(t) ~= 'table' then return end
    State.last = t
    if t.s == 'none' then
        if not State.said.none then
            State.said.none = true
            Notice(Say('none'), 'ffe0a060')
        end
        return
    end
    for _, e in t.e or {} do
        local ok, why = pcall(Happened, e)
        if not ok then WARN("Reforged survival: " .. tostring(why)) end
    end
    local ok, why = pcall(Update, t)
    if not ok then WARN("Reforged survival panel: " .. tostring(why)) end
end
