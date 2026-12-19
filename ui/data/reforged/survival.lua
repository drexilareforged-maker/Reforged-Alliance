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
-- a test may make the language 'en' or 'ru': Config.language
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
    n = { "north", "север" }, ne = { "north-east", "северо-восток" }, e = { "east", "восток" }, se = { "south-east", "юго-восток" },
    s = { "south", "юг" }, sw = { "south-west", "юго-запад" }, w = { "west", "запад" }, nw = { "north-west", "северо-запад" },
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
    controls.line1 = UIUtil.CreateText(group, '', 17, UIUtil.bodyFont)
    controls.line1:SetDropShadow(true)
    controls.line1:DisableHitTest()
    LayoutHelpers.AtHorizontalCenterIn(controls.line1, group)
    LayoutHelpers.AtTopIn(controls.line1, group, 4)
    controls.line2 = UIUtil.CreateText(group, '', 14, UIUtil.bodyFont)
    controls.line2:SetDropShadow(true)
    controls.line2:DisableHitTest()
    LayoutHelpers.AtHorizontalCenterIn(controls.line2, group)
    LayoutHelpers.AtTopIn(controls.line2, group, 24)
    controls.line3 = UIUtil.CreateText(group, '', 12, UIUtil.bodyFont)
    controls.line3:SetDropShadow(true)
    controls.line3:DisableHitTest()
    LayoutHelpers.AtHorizontalCenterIn(controls.line3, group)
    LayoutHelpers.AtTopIn(controls.line3, group, 41)
    State.created = true
end

-- the three lines of the panel for a status `t`
function PanelText(t)
    local one, two, three, color = '', '', '', 'ffe8eef2'
    local total = t.n or 0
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
        three = Say('alive', t.alive or 0, t.cap or 0)
    end
    if (t.nestsTotal or 0) > 0 then
        local nests = Say('nests', t.nests or 0, t.nestsTotal)
        if two == '' then two = nests elseif three == '' then three = nests else three = three .. "  -  " .. nests end
    end
    return one, two, three, color
end

local function Update(t)
    if t.s == 'end' or t.s == 'none' then
        if controls.group then controls.group:Hide() end
        return
    end
    local one, two, three, color = PanelText(t)
    State.panel = { one, two, three }
    CreatePanel()
    if not controls.group then return end
    controls.group:Show()
    controls.line1:SetText(one)
    controls.line1:SetColor(color)
    controls.line2:SetText(two)
    controls.line3:SetText(three)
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
    State.endLines = lines
    for i, line in lines do Notice(line, e.win and 'ff90e090' or 'fff08080') end
    if not GetFrame then return end
    local ok, why = pcall(function()
        local frame = GetFrame(0)
        local group = Group(frame)
        group.Depth:Set(1100)
        group.Width:Set(560)
        group.Height:Set(120)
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
    if k == 'start' then
        if (e.n or 0) > 0 then
            Notice(Say('start', e.n, Say(e.d or 'normal'), Clock(e.first)))
        else
            Notice(Say('startEndless', Clock(e.first)))
        end
    elseif k == 'wave' then
        local key = e.boss and 'spawnBoss' or 'spawn'
        Notice(Say(key, e.w or 0, e.units or 0, Directions(e.dirs)), e.boss and 'fff0b070' or 'ffe8eef2')
    elseif k == 'held' then
        Notice(Say('held', e.w or 0, e.alive or 0, e.cap or 0), 'ffe0a060')
    elseif k == 'nest' then
        Notice(Say('nest', Say(e.dir or 'n'), e.destroyed or 0, e.total or 0), 'ff90e090')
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
