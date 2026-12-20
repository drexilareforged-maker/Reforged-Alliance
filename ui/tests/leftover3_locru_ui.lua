-- leftover3 (2026-12-19, PR-115 rest) what wishes1_locru_ui.lua did not cover of the Russian texts: /moho64ui/reforged/locru.lua.
-- A front-end test (--stage setup --lua <this file> --frames 2); the language is made 'ru' or 'en' by Config.language.
--   1. the description of every key action of ours in the Key Bindings dialog (keydescriptions.lua; the plain texts, not the
--      game's own <LOC> tags) has a Russian text with Cyrillic letters and the same numbers; Hotkeys.Describe gives it in a
--      Russian game and the English in an English one;
--   2. the game's own value tags our options show (<LOC _On>, <LOC _Off>, <LOC _Low> to <LOC _Custom>): Russian when the game's
--      strings give the English back, the game's own text when they have one;
--   3. the graphics-memory strip's lines (memory_strip.lua Lines): the English exactly as before, and in Russian each line in
--      Russian with its numbers where the Russian word order wants them;
--   4. the GPU-Driven Rendering option's title and tip have a Russian text.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local R = import('/moho64ui/reforged/locru.lua')
local gameLOC = rawget(_G, 'LOC')
local function Cy(s) return string.find(s, '[\208\209]') ~= nil end
local function Digits(s) local out = {} for d in string.gfind(s, '%d+') do table.insert(out, d) end return table.concat(out, ',') end

-- 1. the key descriptions
local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
local plain, missing, noCyr, badNumbers, ours = 0, {}, {}, {}, {}
for id, text in descriptions do
    if type(text) == 'string' and string.sub(text, 1, 5) ~= '<LOC ' then
        plain = plain + 1
        local ru = R.Text(text)
        if not ru then table.insert(missing, id .. ': ' .. string.sub(text, 1, 60))
        else
            if not Cy(ru) then table.insert(noCyr, id) end
            if Digits(text) ~= Digits(ru) then table.insert(badNumbers, id .. ': ' .. text .. ' -> ' .. ru) end
            ours[id] = text
        end
    end
end
LOG("TEST note: " .. plain .. " plain key descriptions, " .. table.getn(missing) .. " without a Russian text")
for i, m in missing do if i <= 10 then LOG("TEST note: missing " .. m) end end
for i, m in badNumbers do if i <= 10 then LOG("TEST note: numbers differ " .. m) end end
check("there are key descriptions of ours to translate", plain > 300, true)
check("every plain key description has a Russian text", table.getn(missing), 0)
check("each Russian description has Cyrillic letters", table.getn(noCyr), 0)
check("and keeps the numbers", table.getn(badNumbers), 0)

local Hot = import('/moho64ui/reforged/hotkeys.lua')
local sample, sampleText = nil, nil
for id, text in ours do
    if string.find(text, 'Factory: Tech 3 battleship', 1, true) == 1 then sample, sampleText = id, text end
end
R.Config.language = 'en'
R.Uninstall()
check("English: Describe gives the English text", Hot.Describe(sample), sampleText)
R.Config.language = 'ru'
check("Russian: Install works", R.Install(), true)
check("Russian: Describe gives the Russian text", Hot.Describe(sample), R.Text(sampleText))
check("Russian: it is not the English", Hot.Describe(sample) ~= sampleText, true)
R.Uninstall()

-- 2. the game's own tags (the game's strings stood in for by a LOC that knows what the test wants); the loader's way: Install({ valueTags = true })
local function WithGame(fn, body)
    _G.LOC = fn
    R.Config.language = 'ru'
    R.Install({ valueTags = true })
    body()
    R.Uninstall()
    _G.LOC = gameLOC
end
WithGame(function(s) if s == '<LOC _On>' then return 'On' elseif s == '<LOC _Off>' then return 'Off' end return s end, function()
    check("tag: the game has no Russian: <LOC _On> is ours", LOC('<LOC _On>'), 'Вкл.')
    check("tag: <LOC _Off> is ours", LOC('<LOC _Off>'), 'Выкл.')
    check("tag: a tag we have no row for is the game's", LOC('<LOC _Yes>'), '<LOC _Yes>')
end)
WithGame(function(s) if s == '<LOC _On>' then return 'Включено' end return s end, function()
    check("tag: the game's own Russian is kept", LOC('<LOC _On>'), 'Включено')
end)
check("the game's LOC is back after the tests", rawget(_G, 'LOC') == gameLOC, true)

-- 3. the graphics-memory strip
local strip = import('/moho64ui/lua/memory_strip.lua')
local function Estimate()
    return { total = 6000, margin = 716.8, parts = {
        { id = 'textures', name = 'Textures', mb = 4400, measured = true },
        { id = 'world', name = 'Map, units and effects', mb = 400, measured = true },
        { id = 'made_ahead', name = 'Made ahead (what the armies may build)', mb = 1300, measured = true },
        { id = 'ray_tracing', name = 'Ray tracing', mb = 0, measured = false },
    } }
end
local function Texts(lines) local out = {} for _, l in lines do table.insert(out, l.text) end return out end
R.Config.language = 'en'
R.Uninstall()
local en = Texts(strip.Lines(Estimate(), { total = 9830, budget = 9830 }, {}))
check("English strip, line 1 as before", en[1], "Graphics memory, estimated for a large late game: about 4.6 GB (+/- 0.7) of the card's 9.6 GB")
check("English strip, line 2 as before", en[2], "Largest: Textures 4.3 GB, Map, units and effects 0.4 GB")
check("English strip, line 3 as before", en[3], "Plus up to 1.3 GB made ahead while there is room (never over the card).")
check("English strip, line 4 as before", en[4], "Not counted yet (not free): Ray tracing")
local enOver = Texts(strip.Lines(Estimate(), { total = 4096, budget = 4096 }, { { title = 'Texture Detail', value = 'High', saves = 600 } }))
check("English strip over the card, as before", enOver[table.getn(enOver)], "Over the card's memory by 0.6 GB. Gives the most back: Texture Detail High (0.6 GB)")
local enBudget = Texts(strip.Lines(Estimate(), { total = 9830, budget = 4096 }, {}))
check("English strip, the budget line, as before", enBudget[table.getn(enBudget)],
    "It fits the card, but Windows gives the game only 4.0 GB of it right now: other programs hold the rest. Close them before a large game.")
R.Config.language = 'ru'
check("Russian: Install works again", R.Install(), true)
local ru = Texts(strip.Lines(Estimate(), { total = 9830, budget = 9830 }, {}))
check("Russian strip, line 1", ru[1], "Видеопамять, оценка для большой игры на поздней стадии: около 4.6 ГБ (±0.7) из 9.6 ГБ памяти видеокарты")
check("Russian strip, line 2", ru[2], "Больше всего: Текстуры 4.3 ГБ, Карта, юниты и эффекты 0.4 ГБ")
check("Russian strip, line 3", ru[3], "Ещё до 1.3 ГБ заготавливается заранее, пока есть место (но не сверх памяти видеокарты).")
check("Russian strip, line 4", ru[4], "Пока не учтено (не бесплатно): Трассировка лучей")
local ruOver = Texts(strip.Lines(Estimate(), { total = 4096, budget = 4096 }, { { title = 'Texture Detail', value = 'High', saves = 600 } }))
check("Russian strip over the card", ruOver[table.getn(ruOver)], "Превышает память видеокарты на 0.6 ГБ. Больше всего вернут: Texture Detail High (0.6 ГБ)")
local ruBudget = Texts(strip.Lines(Estimate(), { total = 9830, budget = 4096 }, {}))
check("Russian strip, the budget line",  string.find(ruBudget[table.getn(ruBudget)], 'Windows сейчас выделяет игре из неё только 4.0 ГБ', 1, true) ~= nil, true)
R.Uninstall()

-- 4. the GPU-Driven Rendering option
local O = import('/lua/options/options.lua')
local found = false
for _, item in O.options.remaster.items do
    if item.key == 'remaster_gpu_driven' then
        found = true
        check("GPU-Driven Rendering: a Russian title", R.Text('GPU-Driven Rendering') ~= nil and Cy(R.Text('GPU-Driven Rendering')), true)
        check("GPU-Driven Rendering: the tip has a Russian text", item.tip ~= nil and (R.Text(item.tip) ~= nil or Cy(item.tip)), true)
    end
end
check("the GPU-Driven Rendering option is in the Remastered tab", found, true)

LOG("TEST done: " .. failed .. " failed")
