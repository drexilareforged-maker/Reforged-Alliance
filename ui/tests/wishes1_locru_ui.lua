-- wishes1 (2026-12-19, PR-115) Russian texts of the settings, tooltips and lobby options we added (/moho64ui/reforged/locru.lua, put in
-- front of the game's LOC by our hook of /lua/ui/uiutil.lua in a game whose language is Russian). A front-end test (--stage setup --lua
-- <this file> --frames 2). The language is made 'ru' or 'en' by Config.language.
--   1. English: Install does nothing and LOC is the game's own;
--   2. Russian: a text of ours is shown in Russian, a text the table does not hold and the game's own <LOC> tags go to the game's LOC;
--   3. coverage: every title, tip and state text of every option of ours (keys reforged_*, remaster_*) in the Options dialog, every
--      label, help and value text of the lobby options of ours (keys Remaster*, Reforged*, DisconnectionDelay) and the tooltips of
--      ours (ids with reforged / remaster / aitype_remastered / lob_Reforged / Lobby_Reforged / Lobby_Remaster) has a Russian text
--      (the Survival options excepted: lobbyOptions.lua gives them their own), that holds Cyrillic letters and the same numbers.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local R = import('/moho64ui/reforged/locru.lua')
local gameLOC = rawget(_G, 'LOC')

-- 1. English
R.Config.language = 'en'
check("English: not Russian", R.Russian(), false)
check("English: Install does nothing", R.Install(), false)
check("English: LOC is the game's", rawget(_G, 'LOC') == gameLOC, true)
check("English: a text stays", LOC('Go to Section'), 'Go to Section')

-- 2. Russian
R.Config.language = 'ru'
check("Russian: is Russian", R.Russian(), true)
check("Russian: Install works", R.Install(), true)
check("Russian: LOC changed", rawget(_G, 'LOC') ~= gameLOC, true)
check("Russian: a text of ours", LOC('Go to Section'), R.Text('Go to Section'))
check("Russian: and it is not the English", LOC('Go to Section') ~= 'Go to Section', true)
check("Russian: a text the table lacks stays", LOC('Some text nobody translated'), 'Some text nobody translated')
check("Russian: the game's own tag goes to the game", LOC('<LOC _Off>'), gameLOC('<LOC _Off>'))
check("Russian: a tag with an English text the game lacks", LOC('<LOC nokey_wishes1>Hello'), 'Hello')
check("Russian: nil", LOC(nil), nil)
check("Russian: Install again is harmless", R.Install(), true)
R.Uninstall()
check("Uninstall: the game's LOC is back", rawget(_G, 'LOC') == gameLOC, true)

-- 3. coverage
local function Cy(s) return string.find(s, '[\208\209]') ~= nil end
local function Digits(s) local out = {} for d in string.gfind(s, '%d+') do table.insert(out, d) end return table.concat(out, ',') end
local missing, badNumbers, cyr = {}, {}, 0
local total = 0
local function need(where, text)
    if type(text) ~= 'string' or text == '' or string.sub(text, 1, 5) == '<LOC ' then return end
    if string.find(text, '^[%d%.%%x, ]+$') then return end   -- a number or a size
    total = total + 1
    local ru = R.Text(text)
    if not ru then table.insert(missing, where .. ': ' .. string.sub(text, 1, 60)) return end
    if not Cy(ru) and not string.find(ru, '^[%w%s%.%-%(%)]+$') then table.insert(missing, where .. ': no Russian letters: ' .. string.sub(ru, 1, 60)) end
    cyr = cyr + 1
    if Digits(text) ~= Digits(ru) then table.insert(badNumbers, where .. ': ' .. string.sub(text, 1, 50) .. ' -> ' .. string.sub(ru, 1, 50)) end
end
-- (names that are brand or standard names, shown as they are)
local same = { ['Direct3D 12'] = true, ['Vulkan'] = true, ['FA Remastered'] = true, ['Reforged'] = true, ['Remastered'] = true }
local function Need(where, text) if not same[text] then need(where, text) end end
local O = import('/lua/options/options.lua')
local function Ours(key) return type(key) == 'string' and (string.find(key, '^reforged_') or string.find(key, '^remaster_')) end
-- names of the community model's maker are not carried in the table (rule): those two texts are left out
local function Skip(text) return string.find(text, 'by [%w]+%)') ~= nil or string.find(text, 'remade by') ~= nil end
for tab, data in O.options do
    for _, it in data.items or {} do
        if Ours(it.key) then
            if it.title and not Skip(it.title) then Need(it.key .. '.title', it.title) end
            if it.tip and not Skip(it.tip) then Need(it.key .. '.tip', it.tip) end
            local c = it.custom
            if c and type(c.states) == 'table' then
                for _, s in c.states do if s.text and not Skip(s.text) then Need(it.key .. '.state', s.text) end end
            end
            if c and c.text then Need(it.key .. '.button', c.text) end
        end
    end
end
check("options: texts looked at", total > 150, true)
local lobbyOpts = import('/lua/ui/lobby/lobbyOptions.lua')
local before = total
for _, o in lobbyOpts.globalOpts do
    if type(o.key) == 'string' and (string.find(o.key, '^Remaster') or string.find(o.key, '^Reforged') or o.key == 'DisconnectionDelay')
       and not string.find(o.key, '^ReforgedSurvival') then
        Need(o.key .. '.label', o.label)
        Need(o.key .. '.help', o.help)
        for _, v in o.values or {} do Need(o.key .. '.' .. tostring(v.key), v.text) Need(o.key .. '.' .. tostring(v.key) .. '.help', v.help) end
    end
end
check("lobby options: texts looked at", total - before > 80, true)
local T = import('/lua/ui/help/tooltips.lua').Tooltips
local before2 = total
for id, t in T do
    if type(t) == 'table' and (string.find(id, 'reforged') or string.find(id, 'remaster') or string.find(id, 'aitype_remastered') or string.find(id, 'Reforged') or string.find(id, 'Remaster')) then
        if t.title and not Skip(t.title) then Need(id .. '.title', t.title) end
        if t.description and not Skip(t.description) then Need(id .. '.description', t.description) end
    end
end
check("tooltips: texts looked at", total - before2 > 20, true)
for _, m in missing do LOG("TEST FAIL no Russian text: " .. m) end
for _, m in badNumbers do LOG("TEST FAIL numbers differ: " .. m) end
check("every text of ours has a Russian one", table.getn(missing), 0)
check("every Russian text keeps the numbers", table.getn(badNumbers), 0)
LOG("TEST note: " .. total .. " texts checked, " .. cyr .. " with a Russian text")
LOG("TEST done: " .. failed .. " failed")
ExitApplication()
