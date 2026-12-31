-- Reforged Survival, the interface's half (ours, 2026-12-20; builder rsurv1). The simulation's halves are
-- /moho64ui/reforged/rsurv_sim.lua (the dome: Sync.ReforgedRS.dome) and rsurv_mode.lua (the rounds: Sync.ReforgedRS.round and .result).
-- Reforged games only (UserSync.lua checks), and only in a game whose option ReforgedRSurvival is 'on'.
--   - the dome is handed to the renderer (the console command remaster_dome: the dark world outside it, the bubble, the ring, the next
--     dome's outline);
--   - a panel at the top: the round, the phase and its clock, the enemies left, the wave's timer (THE DOME CLOSES IN m:ss, from the moment
--     the wave comes), the mass points under the dome; the wave card of the next wave (with the time it will have); the closing countdown
--     (red) with the Recall button; arrows for 5 seconds with a sound when a wave comes;
--   - no pausing and no slowing down in a Ranked run (surv-timer: PauseRefused, the wrappers in the hooks of gamemain.lua and tabs.lua);
--   - at the end the result (rounds survived, time, score) is shown, logged ("Reforged Survival result: ...") and kept in the profile
--     (ReforgedRSurvival_Last, and _Best by rounds, then time, then score) where the launcher can read it.
-- English, and Russian when the game's language is Russian.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

-- for the tests: what the interface heard and showed
State = { dome = nil, sent = '', last = nil, round = nil, lines = {}, panel = {}, said = {}, arrows = {}, recall = false, result = nil, saved = nil, night = false }
Config = {}

local Text = {
    title = { "Reforged Survival", "Reforged Survival" },
    round = { "Round %d", "Раунд %d" },
    roundBoss = { "Round %d  -  BOSS", "Раунд %d  -  БОСС" },
    build = { "Build time: %s", "Время на постройку: %s" },
    buildAt = { "Build time: %s (the wave comes at %s)", "Время на постройку: %s (волна придёт в %s)" },
    bigBuild = { "Wave %d in %s", "Волна %d через %s" },
    auto = { "This map is made for Reforged Survival, so the mode is on (Practice, easy). The Reforged Survival tab in the launcher starts it with the choices.", "Эта карта сделана для Reforged Survival, поэтому режим включён (тренировка, лёгкая). Во вкладке Reforged Survival в лаунчере можно выбрать режим." },
    wave = { "The wave is here: %d enemies left", "Волна пришла: врагов осталось %d" },
    waveLit = { "The last enemies are lit and charge: %d left", "Последние враги подсвечены и идут на штурм: осталось %d" },
    closing = { "THE DOME CLOSES IN %d", "КУПОЛ ЗАКРОЕТСЯ ЧЕРЕЗ %d" },
    closingHelp = { "Everything outside the new edge is destroyed. Recall brings your units home.", "Всё, что останется за новым краем, будет уничтожено. «Домой» вернёт ваши юниты." },
    recall = { "Recall", "Домой" },
    points = { "Mass points under the dome: %d of %d", "Точек массы под куполом: %d из %d" },
    noGrow = { "The dome can grow no further.", "Купол больше не может расти." },
    grow = { "Next dome: radius %d, +%d mass points", "Следующий купол: радиус %d, +%d точек массы" },
    card = { "Next wave: %d units%s", "Следующая волна: юнитов — %d%s" },
    cardKinds = { "land %d, air %d", "наземных %d, воздушных %d" },
    cardTier = { "tier %d", "уровень %d" },
    scouts = { "scouts", "разведчики" }, arty = { "artillery", "артиллерия" }, stealth = { "stealth", "невидимки" }, lrarty = { "siege artillery", "осадная артиллерия" },
    raider = { "raiders", "рейдеры" }, shield = { "shields", "щиты" }, heavy = { "heavy assault", "тяжёлый штурм" }, ex = { "experimental", "экспериментальный юнит" },
    bossLine = { "%d boss(es) with escorts", "боссов с охраной: %d" },
    mod_armoured = { "Armoured: enemies have half as much health again", "Бронированные: у врагов здоровья в полтора раза больше" },
    mod_fast = { "Fast: enemies move a third faster", "Быстрые: враги быстрее на треть" },
    mod_double = { "Double swarm: nearly twice the enemies", "Двойной рой: врагов почти вдвое больше" },
    mod_air = { "Air raid: most of the wave flies", "Воздушный налёт: большая часть волны летит" },
    noNukes = { "The enemy has no strategic missiles: you need no defence against them.", "У врага нет стратегических ракет: защита от них не нужна." },
    mod_night = { "Night: you see even less outside the dome", "Ночь: вне купола видно ещё меньше" },
    arrow = { "WAVE: %s", "ВОЛНА: %s" },
    n = { "north", "север" }, ne = { "north-east", "северо-восток" }, e = { "east", "восток" }, se = { "south-east", "юго-восток" },
    s = { "south", "юг" }, sw = { "south-west", "юго-запад" }, w = { "west", "запад" }, nw = { "north-west", "северо-запад" },
    straggle = { "The dome closes soon: the last enemies (%d) are lit and charge it.", "Купол скоро закроется: последние враги (%d) подсвечены и идут на штурм." },
    closed = { "The dome is closed. %d of your units outside were destroyed.", "Купол закрыт. Уничтожено ваших юнитов снаружи: %d." },
    -- [surv-timer] the wave's timer
    domeIn = { "THE DOME CLOSES IN %s", "КУПОЛ ЗАКРОЕТСЯ ЧЕРЕЗ %s" },
    cardTimer = { "Time to clear it: %s. Then the dome closes and the rest is destroyed.", "Время на волну: %s. Потом купол закроется, оставшиеся враги погибнут." },
    timeout = { "Time is up: the dome closes. Enemies still alive: %d. They will be destroyed with it.", "Время вышло: купол закрывается. Врагов осталось: %d, они будут уничтожены вместе с куполом." },
    purged = { "Enemies still alive when the dome closed, destroyed: %d.", "Уцелевших врагов уничтожено: %d." },
    noPause = { "No pausing in Ranked survival", "В рейтинговом режиме пауза недоступна" },
    noSlow = { "No slowing the game down in Ranked survival", "В рейтинговом режиме нельзя замедлять игру" },
    -- wave table 2 (rsurv_waves.lua, 2026-12-30): the clock that never waits
    next = { "The next wave comes in %s", "Следующая волна придёт через %s" },
    nextAt = { "The next wave comes in %s (at %s)", "Следующая волна придёт через %s (в %s)" },
    left = { "Enemies alive: %d", "Живых врагов: %d" },
    dead = { "This wave is destroyed", "Эта волна уничтожена" },
    clock = { "The waves come by the clock, whether the last one is dead or not.", "Волны идут по часам, даже если прошлая ещё жива." },
    clockSites = { "From about round %d on the enemy builds artillery and missile launchers.", "Примерно с раунда %d враг строит артиллерию и ракетные установки." },
    cardDark = { "Next wave: %d units. What it is shows when it lands.", "Следующая волна: юнитов — %d. Какая она, станет видно, когда придёт." },
    mod_siege = { "Siege: much artillery behind shields", "Осада: много артиллерии под щитами" },
    mod_titans = { "Titans: more experimentals than usual", "Титаны: экспериментальных юнитов больше обычного" },
    edge = { "The next wave comes in 15 seconds. Your buildings outside the red edge will be destroyed.", "Следующая волна через 15 секунд. Ваши постройки за красным краем будут уничтожены." },
    latesite = { "The enemy's site still stands: no dome this time.", "Вражеская установка ещё стоит: купола не будет." },
    latenone = { "The wave held out too long: no dome this time.", "Волна держалась слишком долго: купола не будет." },
    late = { "The next wave is here and %d older enemies still live: no dome this time.", "Пришла следующая волна, а старых врагов ещё %d: купола не будет." },
    lateLost = { "Your buildings outside the new edge were destroyed: %d.", "Уничтожено ваших построек за новым краем: %d." },
    siteArty = { "The enemy has built heavy artillery in the %s, %d away. It opens fire in %s. Destroy it, or keep shields over your base. While it stands the dome stays open.",
        "Враг построил тяжёлую артиллерию (%s, расстояние %d). Она откроет огонь через %s. Уничтожьте её или держите базу под щитами. Пока она стоит, купол открыт." },
    siteNuke = { "The enemy has built a strategic missile launcher in the %s, %d away. First launch in %s. Destroy it or build strategic missile defence. While it stands the dome stays open.",
        "Враг построил стратегическую ракетную установку (%s, расстояние %d). Первый запуск через %s. Уничтожьте её или постройте ПРО. Пока она стоит, купол открыт." },
    lineArty = { "Enemy artillery, %s: fires in %s", "Артиллерия врага, %s: огонь через %s" },
    lineArtyOn = { "Enemy artillery, %s: it shells your buildings", "Артиллерия врага, %s: обстреливает ваши постройки" },
    lineNuke = { "Enemy missile launcher, %s: launch in %s", "Ракетная установка врага, %s: запуск через %s" },
    siteDown = { "Destroyed: the enemy's artillery.", "Артиллерия врага уничтожена." },
    siteDownNuke = { "Destroyed: the enemy's missile launcher.", "Ракетная установка врага уничтожена." },
    nukeWarn = { "WARNING: the enemy launches a strategic missile in %d seconds!", "ВНИМАНИЕ: враг запустит стратегическую ракету через %d сек.!" },
    nukeFire = { "A strategic missile is on its way to your buildings in the %s!", "Стратегическая ракета летит к вашим постройкам (%s)!" },
    bigNuke = { "MISSILE LAUNCH IN %s", "ЗАПУСК РАКЕТЫ ЧЕРЕЗ %s" },
    over = { "Reforged Survival is over", "Reforged Survival окончен" },
    result = { "Rounds survived: %d.  Time: %s.  Score: %.0f.", "Раундов пережито: %d.  Время: %s.  Счёт: %.0f." },
    best = { "A new best.", "Новый рекорд." },
    modeRanked = { "Ranked", "Рейтинговый" }, modeEasy = { "Practice, easy", "Тренировка, лёгкая" }, modeHard = { "Practice, hard", "Тренировка, тяжёлая" },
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

local function Notice(text, color)
    table.insert(State.lines, text)
    if table.getn(State.lines) > 100 then table.remove(State.lines, 1) end
    pcall(function() import('/moho64ui/reforged/hud.lua').Notice(text, color, 14) end)
end

-- ---- the dome, for the renderer -----------------------------------------------------------------------------------------------

-- The renderer's dark world and ring, from the last state: "x z radius light ring next height".
function Apply(d)
    State.dome = d
    local ring = 0
    if d.closing then ring = 2 elseif d.up then ring = 1 end
    local light = d.light or 0.55
    if State.night then light = 0.12 end
    local text = string.format("%.2f %.2f %.2f %.2f %d %.2f %.2f", d.x, d.z, d.r, light, ring, d.nxt or 0, d.h or 0)
    if text ~= State.sent then
        State.sent = text
        ConExecute("remaster_dome " .. text)
    end
end

-- Off: the original's fog (no game, or a game that is not this mode).
function Off()
    State.dome = nil
    State.sent = ''
    ConExecute("remaster_dome")
end

-- ---- the panel ---------------------------------------------------------------------------------------------------------------

local controls = {}

local function CreatePanel()
    if controls.group or not GetFrame then return end
    local frame = GetFrame(0)
    local group = Group(frame)
    group.Depth:Set(1000)
    group.Width:Set(560)
    group.Height:Set(112)
    LayoutHelpers.AtHorizontalCenterIn(group, frame)
    LayoutHelpers.AtTopIn(group, frame, 48)
    group:DisableHitTest(true)
    local back = Bitmap(group)
    back:SetSolidColor('90000000')
    LayoutHelpers.FillParent(back, group)
    back:DisableHitTest()
    controls.group = group
    -- [rsdark1] the big countdown of the build phase, under the panel at the top centre
    local big = UIUtil.CreateText(frame, '', 38, UIUtil.titleFont)
    big:SetDropShadow(true)
    big:DisableHitTest()
    big.Depth:Set(1005)
    LayoutHelpers.AtHorizontalCenterIn(big, frame)
    LayoutHelpers.AtTopIn(big, frame, 188)
    big:Hide()
    controls.big = big
    local sizes = { 18, 15, 13, 13, 13, 13, 13, 13 }   -- [surv-timer] (eight lines: a boss round with a modifier and the wave's time)
    local tops = { 4, 26, 46, 63, 80, 97, 114, 131 }
    controls.lines = {}
    for i = 1, 8 do
        local line = UIUtil.CreateText(group, '', sizes[i], UIUtil.bodyFont)
        line:SetDropShadow(true)
        line:DisableHitTest()
        LayoutHelpers.AtHorizontalCenterIn(line, group)
        LayoutHelpers.AtTopIn(line, group, tops[i])
        controls.lines[i] = line
    end
    -- the Recall button (shown while the dome is closing)
    local button = Bitmap(frame)
    button:SetSolidColor('dd5a1a14')
    button.Depth:Set(1010)
    button.Width:Set(140)
    button.Height:Set(34)
    LayoutHelpers.AtHorizontalCenterIn(button, frame)
    LayoutHelpers.AtTopIn(button, frame, 190)
    local label = UIUtil.CreateText(button, '', 18, UIUtil.bodyFont)
    label:SetDropShadow(true)
    label:DisableHitTest()
    LayoutHelpers.AtCenterIn(label, button)
    button.label = label
    button.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            self:SetSolidColor('ffa02a20')
        elseif event.Type == 'MouseExit' then
            self:SetSolidColor('dd5a1a14')
        elseif event.Type == 'ButtonPress' and not (event.Modifiers and (event.Modifiers.Middle or event.Modifiers.Right)) then
            PlaySound(Sound({ Cue = 'UI_Economy_Click', Bank = 'Interface' }))
            Recall()
            return true
        end
        return false
    end
    button:Hide()
    controls.button = button
end

-- the Recall button's work (also the tests')
function Recall()
    State.recall = true
    SimCallback({ Func = 'ReforgedRSurvRecall', Args = {} }, true)
end

-- the wave card's words
function CardText(c)
    if not c then return '' end
    local kinds = Say('cardKinds', c.land or 0, c.air or 0) .. ", " .. Say('cardTier', c.tier or 1)
    local has = {}
    for _, k in { 'scout', 'raider', 'arty', 'lrarty', 'stealth', 'shield', 'heavy', 'ex' } do
        if c.has and c.has[k] then table.insert(has, Say(k == 'scout' and 'scouts' or k)) end
    end
    local extra = ' (' .. kinds .. (has[1] and (": " .. table.concat(has, ", ")) or "") .. ')'
    return Say('card', c.units or 0, extra)
end

local PhaseColor = { build = 'ffe8eef2', wave = 'fff0b070', closing = 'fff06060' }

-- (table 2) an enemy site's line: where, and when it fires
function SiteLine(s)
    if s.k == 'nuke' then return Say('lineNuke', Say(s.d), Clock(s.t)) end
    return s.t and Say('lineArty', Say(s.d), Clock(s.t)) or Say('lineArtyOn', Say(s.d))
end

-- the panel's lines for a round state `t` (also the tests')
function PanelText(t)
    local color = PhaseColor[t.ph or 'build'] or 'ffe8eef2'
    local one = Say(t.boss and 'roundBoss' or 'round', t.r or 0)
    if t.mode then one = one .. "   [" .. Say(t.mode == 'easy' and 'modeEasy' or (t.mode == 'hard' and 'modeHard' or 'modeRanked')) .. "]" end
    local lines = { one }
    if t.tb == 2 and t.ph ~= 'closing' then
        if t.ph == 'wave' then table.insert(lines, (t.alive or 0) > 0 and Say('left', t.alive) or Say('dead')) end
        table.insert(lines, t.ph == 'build' and t.at and Say('nextAt', Clock(t.t), Clock(t.at)) or Say('next', Clock(t.t)))
        local st = {}
        for i, s in t.st or {} do st[i] = s end
        table.sort(st, function(p, q) return (p.t or 9999) < (q.t or 9999) end)
        for i = 1, math.min(2, table.getn(st)) do table.insert(lines, SiteLine(st[i])) end   -- (the two that are due first; the box has room for no more)
        if t.ph == 'wave' and t.mod and t.mod ~= '' then table.insert(lines, Say('mod_' .. t.mod)) end
    elseif t.ph == 'build' then
        if t.at then table.insert(lines, Say('buildAt', Clock(t.t), Clock(t.at))) else table.insert(lines, Say('build', Clock(t.t))) end
    elseif t.ph == 'wave' then
        table.insert(lines, Say(t.straggle and 'waveLit' or 'wave', t.alive or 0))
        table.insert(lines, Say('domeIn', Clock(t.t)))   -- [surv-timer] (the wave's timer, from the moment the wave came)
    elseif t.ph == 'closing' then
        table.insert(lines, Say('closing', t.t or 0))
        table.insert(lines, Say('closingHelp'))
    end
    if (t.mt or 0) > 0 then table.insert(lines, Say('points', t.mx or 0, t.mt or 0)) end
    if t.ph ~= 'closing' then
        if t.grow then
            table.insert(lines, Say('grow', math.floor((t.nxt or 0) + 0.5), t.card and t.card.add or 0))
        else
            table.insert(lines, Say('noGrow'))
        end
    end
    if t.ph == 'build' and t.card then
        table.insert(lines, t.card.dark and Say('cardDark', t.card.units or 0) or CardText(t.card))
        if (t.card.timer or 0) > 0 then table.insert(lines, Say('cardTimer', Clock(t.card.timer))) end   -- [surv-timer]
        if t.tb == 2 then
            if t.card.site then
                table.insert(lines, Say('clock'))
                table.insert(lines, Say('clockSites', t.card.site))
            end
        elseif (t.r or 1) == 1 then table.insert(lines, Say('noNukes')) end   -- [surv47] (TODO 48: said before the first wave)
        if (t.card.boss or 0) > 0 then table.insert(lines, Say('bossLine', t.card.boss)) end
        if t.card.mod and t.card.mod ~= '' and not t.card.dark then table.insert(lines, Say('mod_' .. t.card.mod)) end
    end
    return lines, color
end

-- [rsdark1] the big countdown of the build phase ("Wave 1 in 3:50"), also the tests'; red for the last 15 seconds
function BigText(t)
    if t and t.tb == 2 then   -- (the clock never stops: a launch in the last 30 seconds, then the next wave)
        for _, s in t.st or {} do if s.k == 'nuke' and s.t and s.t <= 30 then return Say('bigNuke', Clock(s.t)), 'fff06060' end end
        if t.ph == 'wave' and (t.t or 99) <= 30 then return Say('bigBuild', (t.r or 0) + 1, Clock(t.t)), (t.t or 0) <= 15 and 'fff06060' or 'fff4e8b0' end
        if t.ph == 'wave' then return '', 'ffffffff' end
    end
    -- [surv-timer] (the wave's last 30 seconds: the timer under the panel, so it is not missed in the fight)
    if t and t.ph == 'wave' and (t.t or 99) <= 30 and t.tl then return Say('domeIn', Clock(t.t)), 'fff06060' end
    if not t or t.ph ~= 'build' then return '', 'ffffffff' end
    local color = (t.t or 0) <= 15 and 'fff06060' or 'fff4e8b0'
    return Say('bigBuild', t.r or 1, Clock(t.t)), color
end

-- [panelsaway] the game's panels put away (the photo mode): this one too; brought back: as the last news had it
local lastNews = false
function PanelsChanged()
    if import('/moho64ui/reforged/hud.lua').PanelsAway() then
        for _, c in { controls.group, controls.big, controls.button } do
            if c and not IsDestroyed(c) then c:Hide() end
        end
    elseif lastNews then
        Update(lastNews)
    end
end

function Update(t)
    lastNews = t
    if t.ph == 'over' then
        if controls.group then controls.group:Hide() end
        if controls.big then controls.big:Hide() end
        if controls.button then controls.button:Hide() end
        return
    end
    CreatePanel()
    if not controls.group then return end
    local lines, color = PanelText(t)
    State.panel = lines
    if import('/moho64ui/reforged/hud.lua').PanelsAway() then return PanelsChanged() end  -- [panelsaway]
    controls.group:Show()
    local shown = 0
    for i = 1, 8 do
        local text = lines[i] or ''
        controls.lines[i]:SetText(text)
        local c = 'ffd0dce4'
        if i == 1 then c = color elseif i <= 3 and t.ph == 'closing' then c = 'fff09080'
        elseif t.tb == 2 and i > 2 and i <= 2 + table.getn(t.st or {}) + (t.ph == 'wave' and 1 or 0) and (i > 3 or t.ph ~= 'wave') then c = 'fff08060'
        elseif i == 3 and t.ph == 'wave' then c = (t.t or 99) <= 30 and 'fff06060' or 'fff4e8b0' end   -- [surv-timer] (the timer's line)
        controls.lines[i]:SetColor(c)
        if text ~= '' then shown = i end
    end
    local height = ({ 28, 46, 64, 82, 98, 115, 132, 149, 166 })[math.max(1, shown + 1)] or 166
    controls.group.Height:Set(height)
    -- [rsdark1] the big countdown (build phase; [surv-timer] and the wave's last 30 seconds), under the panel whatever its height
    local bigTop = math.max(188, 48 + height + 8)
    if State.bigTop ~= bigTop then
        State.bigTop = bigTop
        if controls.big then pcall(function() LayoutHelpers.AtTopIn(controls.big, GetFrame(0), bigTop) end) end
    end
    local bigText, bigColor = BigText(t)
    State.big = bigText
    if controls.big then
        if bigText ~= '' then
            controls.big:SetText(bigText)
            controls.big:SetColor(bigColor)
            controls.big:Show()
        else
            controls.big:Hide()
        end
    end
    -- (the notices start below the panel, and below the big countdown while it shows)
    local top = 52 + height
    if bigText ~= '' and top < bigTop + 48 then top = bigTop + 48 end
    if State.noticeTop ~= top then
        State.noticeTop = top
        pcall(function() import('/moho64ui/reforged/hud.lua').SetNoticeTop(State.noticeTop) end)
    end
    -- [rsdark1] (the mode came on by itself because the map is made for it: said once)
    if t.auto and not State.autoSaid then
        State.autoSaid = true
        Notice(Say('auto'), 'fff4e8b0')
    end
    if controls.button then
        if t.ph == 'closing' then
            controls.button.label:SetText(Say('recall'))
            controls.button:Show()
        else
            controls.button:Hide()
        end
    end
end

-- ---- the arrows --------------------------------------------------------------------------------------------------------------

-- screen places (fractions of the screen) and the signs of the eight directions (north is up)
local Places = {
    n = { 0.5, 0.2, "^" }, ne = { 0.86, 0.24, "/" }, e = { 0.93, 0.5, ">" }, se = { 0.88, 0.86, "\\" },
    s = { 0.5, 0.88, "v" }, sw = { 0.12, 0.86, "/" }, w = { 0.07, 0.5, "<" }, nw = { 0.14, 0.24, "\\" },
}

local function Arrows(e)
    local words = {}
    for _, d in e.dirs or {} do table.insert(words, Say(d)) end
    local text = Say('arrow', table.concat(words, ", "))
    State.arrows = { text = text, dirs = e.dirs }
    Notice(text, e.boss and 'fff0b070' or 'fff09080')
    pcall(function() PlaySound(Sound({ Cue = 'UI_Menu_Error_01', Bank = 'Interface' })) end)
    if not GetFrame then return end
    local ok, why = pcall(function()
        local frame = GetFrame(0)
        if controls.arrowGroup then controls.arrowGroup:Destroy() end
        local group = Group(frame)
        group.Depth:Set(1050)
        LayoutHelpers.FillParent(group, frame)
        group:DisableHitTest(true)
        controls.arrowGroup = group
        for _, d in e.dirs or {} do
            local p = Places[d]
            if p then
                local glyph = UIUtil.CreateText(group, p[3] .. " " .. string.upper(d), 44, UIUtil.titleFont)
                glyph:SetColor('fff04030')
                glyph:SetDropShadow(true)
                glyph:DisableHitTest()
                glyph.Left:Set(function() return group.Left() + group.Width() * p[1] - glyph.Width() / 2 end)
                glyph.Top:Set(function() return group.Top() + group.Height() * p[2] - glyph.Height() / 2 end)
            end
        end
        ForkThread(function()
            WaitSeconds(e.t or 5)
            if controls.arrowGroup == group then group:Destroy(); controls.arrowGroup = nil end
        end)
    end)
    if not ok then LOG("Reforged Survival: the arrows: " .. tostring(why)) end
end

-- ---- what happened -----------------------------------------------------------------------------------------------------------

local function Happened(e)
    local k = e.k
    if k == 'arrows' then
        Arrows(e)
        if e.mod and e.mod ~= '' then Notice(Say('mod_' .. e.mod), 'fff0b070') end
    elseif k == 'edge' then
        Notice(Say('edge'), 'fff08080')
    elseif k == 'late' then
        Notice((e.n or 0) > 0 and Say('late', e.n) or Say(e.site and 'latesite' or 'latenone'), 'fff0b070')
        if (e.killed or 0) > 0 then Notice(Say('lateLost', e.killed), 'fff08080') end
    elseif k == 'pocket' then
        Notice(Say(e.type == 'nuke' and 'siteNuke' or 'siteArty', Say(e.dir or 'n'), e.dist or 0, Clock(e.t)), 'fff08060')
        pcall(function() PlaySound(Sound({ Cue = 'UI_Menu_Error_01', Bank = 'Interface' })) end)
    elseif k == 'pocketDown' then
        Notice(Say(e.type == 'nuke' and 'siteDownNuke' or 'siteDown'), 'ff90e090')
    elseif k == 'nukeWarn' then
        Notice(Say('nukeWarn', e.t or 0), 'fff06060')
        pcall(function() PlaySound(Sound({ Cue = 'UI_Menu_Error_01', Bank = 'Interface' })) end)
    elseif k == 'nukeFire' then
        Notice(Say('nukeFire', Say(e.dir or 'n')), 'fff06060')
    elseif k == 'straggle' then
        Notice(Say('straggle', e.n or 0), 'fff0b070')
    elseif k == 'timeout' then
        Notice(Say('timeout', e.n or 0), 'fff08080')   -- [surv-timer]
    elseif k == 'closed' then
        if (e.killed or 0) > 0 then Notice(Say('closed', e.killed), 'fff08080') end
        if (e.purged or 0) > 0 then Notice(Say('purged', e.purged), 'fff0b070') end   -- [surv-timer]
    end
end

-- ---- the result ---------------------------------------------------------------------------------------------------------------

-- ranking: rounds survived, then the shorter time, then the score. On wave table 2 every round comes at the same second for everyone, so more
-- time is time survived in the last round: the longer one ranks. Runs of two tables are never compared: the newer table's stands.
local function Better(a, b)
    if not b then return true end
    if (a.table or 1) ~= (b.table or 1) then return (a.table or 1) > (b.table or 1) end
    if (a.rounds or 0) ~= (b.rounds or 0) then return (a.rounds or 0) > (b.rounds or 0) end
    if (a.seconds or 0) ~= (b.seconds or 0) then
        if (a.table or 1) >= 2 then return (a.seconds or 0) > (b.seconds or 0) end
        return (a.seconds or 0) < (b.seconds or 0)
    end
    return (a.score or 0) > (b.score or 0)
end

function Result(r)
    if State.result then return end
    State.result = r
    local line = string.format("rounds=%d round=%d seconds=%d score=%.0f mode=%s seed=%s ended=%s table=%d", r.rounds or 0, r.round or 0, r.seconds or 0, r.score or 0, tostring(r.mode), tostring(r.seed or ''), tostring(r.ended or 'dead'), r.tb or 1)
    LOG("Reforged Survival result: " .. line)
    -- kept in the profile, where the launcher reads it
    local ok, why = pcall(function()
        local Prefs = import('/lua/user/prefs.lua')
        local mine = { rounds = r.rounds or 0, round = r.round or 0, seconds = r.seconds or 0, score = r.score or 0, mode = r.mode or 'ranked', seed = r.seed or '', ended = r.ended or 'dead', table = r.tb or 1 }
        Prefs.SetToCurrentProfile('ReforgedRSurvival_Last', mine)
        local best = Prefs.GetFromCurrentProfile('ReforgedRSurvival_Best')
        if type(best) ~= 'table' or Better(mine, best) then
            Prefs.SetToCurrentProfile('ReforgedRSurvival_Best', mine)
            State.saved = 'best'
        else
            State.saved = 'last'
        end
        Prefs.SavePreferences()
    end)
    if not ok then LOG("Reforged Survival: the result could not be kept: " .. tostring(why)) end
    local lines = { Say('over'), Say('result', r.rounds or 0, Clock(r.seconds), r.score or 0) }
    if State.saved == 'best' then table.insert(lines, Say('best')) end
    State.endLines = lines
    for _, l in lines do Notice(l, 'fff0b070') end
    if not GetFrame then return end
    local ok2, why2 = pcall(function()
        local frame = GetFrame(0)
        local group = Group(frame)
        group.Depth:Set(1100)
        group.Width:Set(560)
        group.Height:Set(40 + 30 * table.getn(lines))
        LayoutHelpers.AtHorizontalCenterIn(group, frame)
        LayoutHelpers.AtVerticalCenterIn(group, frame, -120)
        group:DisableHitTest(true)
        local back = Bitmap(group)
        back:SetSolidColor('c0000000')
        LayoutHelpers.FillParent(back, group)
        back:DisableHitTest()
        local y = 12
        for i, l in lines do
            local text = UIUtil.CreateText(group, l, i == 1 and 22 or 17, i == 1 and UIUtil.titleFont or UIUtil.bodyFont)
            text:SetColor('ffe8eef2')
            text:SetDropShadow(true)
            text:DisableHitTest()
            LayoutHelpers.AtHorizontalCenterIn(text, group)
            LayoutHelpers.AtTopIn(text, group, y)
            y = y + (i == 1 and 36 or 28)
        end
        controls.endGroup = group
        ForkThread(function()
            WaitSeconds(60)
            if controls.endGroup then controls.endGroup:Destroy(); controls.endGroup = nil end
        end)
    end)
    if not ok2 then LOG("Reforged Survival: the end panel: " .. tostring(why2)) end
end

-- A round cleared is a result already: the same line as a leaving player's (ended=quit), written when the round is cleared, so that a game
-- that ends in a way the mode cannot hear (the window closed, a crash, the program ended) still has its rounds. The launcher takes the log's
-- last "Reforged Survival result:" line: the death's or the leaving's, when there is one, is after these.
local function Checkpoint(t)
    local n = t.survived or 0
    if n <= (State.checkpoint or 0) or State.result then return end
    State.checkpoint = n
    LOG(string.format("Reforged Survival result: rounds=%d round=%d seconds=%d score=%.0f mode=%s seed=%s ended=quit table=%d", n, t.r or n, t.sec or 0, t.score or 0, tostring(t.mode or 'ranked'), tostring(t.seed or ''), t.tb or 1))
end

-- ---- no pausing, no slowing down in a Ranked run (surv-timer, 2026-12-21) ------------------------------------------------------------
-- Player feedback: "the infinite number of pauses means the player can use them to keep up with tasks they wouldn't otherwise manage".
-- In a Ranked run (the mode on, mode ranked, a game being played: not a replay, not over) the game's pause is refused wherever it is asked
-- (the Pause key, the pause button, the chat, the console: every one of them calls the global SessionRequestPause, which the hook of
-- /lua/ui/game/gamemain.lua wraps) and the game is not let run slower than normal (the speed keys' commands reach the engine directly, so
-- a watcher puts a speed below 0 back; slower than normal is a pause in disguise). Faster than normal stays as the game's own option
-- allows it (a game from the launcher is Normal speed, no change possible). A Practice run, a replay and every other game keep both.
-- The replay proves it: a counted run's replay holds no pause request (the server looks).

-- is this game a Ranked run being played now
function RankedRun()
    local ok, v = pcall(function()
        if SessionIsReplay and SessionIsReplay() then return false end
        if import('/moho64ui/reforged/mode.lua').Vanilla() then return false end
        local t = State.round
        if t then return t.mode == 'ranked' and t.ph ~= 'over' end
        -- (the first beats, before the mode has spoken: the lobby's options)
        local o = SessionGetScenarioInfo().Options
        if o.ReforgedRSurvival ~= 'on' then return false end
        return not (o.ReforgedRSurvivalMode == 'easy' or o.ReforgedRSurvivalMode == 'hard')
    end)
    return ok and v and true or false
end

-- a short note, not more often than every 3 seconds (the pause key held down)
local function Refused(key)
    State.refused = (State.refused or 0) + 1
    local now = 0
    pcall(function() now = GetSystemTimeSeconds() end)
    if State.refusedAt and now - State.refusedAt < 3 then return end
    State.refusedAt = now
    Notice(Say(key), 'fff0b070')
end

-- SessionRequestPause asks (the hook of gamemain.lua): true = refused (the note is shown, the pause button put back up)
function PauseDenied()
    if not RankedRun() then return false end
    State.pauseDenied = (State.pauseDenied or 0) + 1
    Refused('noPause')
    pcall(function() import('/lua/ui/game/tabs.lua').ReforgedPauseUndo() end)
    return true
end

-- the speed watcher: a game slower than normal in a Ranked run is put back to normal (every quarter of a second of real time)
local function WatchSpeed()
    if State.speedWatch then return end
    State.speedWatch = true
    ForkThread(function()
        while true do
            WaitSeconds(0.25)
            if RankedRun() then
                local ok, v = pcall(GetGameSpeed)
                if ok and type(v) == 'number' and v < 0 then
                    pcall(SetGameSpeed, 0)
                    State.slowSeen = v
                    State.slowDenied = (State.slowDenied or 0) + 1
                    Refused('noSlow')
                end
            end
        end
    end)
end

-- ---- the beat ------------------------------------------------------------------------------------------------------------------

-- [surv47] (TODO 105) the support commanders' resource upgrade is forbidden in this mode (rsurv_mode.lua NoResourceUpgrade): taken out
-- of this state's copy of the units too, so that no button offers it
local upgradeGone = false
local function NoResourceUpgrade()
    upgradeGone = true
    for id, bp in __blueprints do
        if type(id) == 'string' and type(bp) == 'table' and type(bp.Enhancements) == 'table' and bp.Enhancements.ResourceAllocation then
            local base = string.sub(id, 1, 7)
            if base == 'uel0301' or base == 'ual0301' or base == 'url0301' or base == 'xsl0301' then bp.Enhancements.ResourceAllocation = nil end
        end
    end
end

function OnSync(t)
    State.last = t
    if t.round then
        if not upgradeGone then pcall(NoResourceUpgrade) end
        State.round = t.round
        if t.round.mode == 'ranked' then WatchSpeed() end
        State.night = t.round.night and true or false
        for _, e in t.round.e or {} do
            local ok, why = pcall(Happened, e)
            if not ok then WARN("Reforged Survival: " .. tostring(why)) end
        end
        local ok, why = pcall(Update, t.round)
        if not ok then WARN("Reforged Survival panel: " .. tostring(why)) end
        pcall(Checkpoint, t.round)
    end
    if t.dome then Apply(t.dome) end
    if t.result then
        local ok, why = pcall(Result, t.result)
        if not ok then WARN("Reforged Survival result: " .. tostring(why)) end
    end
end
