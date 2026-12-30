-- (M28 built in, 2026-12-29) The game lobby's list of AIs, its tooltips and its options with M28 (mods/M28AI-Reforged), and without the
-- folder. In the front end, as lobby_import.lua: --stage frontend --lua <this file>, with --our-mods <folder that holds M28AI-Reforged>
-- (or none: then nothing of M28 may be listed).
local failed = 0
local function check(what, got, want)
    local ok = tostring(got) == tostring(want)
    if not ok then failed = failed + 1 end
    LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got) .. (ok and '' or ', want ' .. tostring(want)))
end
local have = DiskGetFileInfo('/mods/M28AI-Reforged/mod_info.lua') and true or false
LOG('TEST note: the folder is ' .. (have and 'there' or 'missing'))
local list = import('/lua/ui/lobby/aitypes.lua').aitypes
local tips = import('/lua/ui/help/tooltips.lua').Tooltips
local at, n, names, order = {}, 0, true, {}
for i, a in list do
    at[a.key] = i
    if string.sub(a.key, 1, 3) == 'm28' then
        n = n + 1
        table.insert(order, a.key)
        local cheat = string.sub(a.key, -5) == 'cheat'
        if string.find(a.name, cheat and 'AIx: M28' or 'AI: M28', 1, true) ~= 1 then names = false LOG('TEST info ' .. a.key .. ' is called ' .. a.name) end
        local t = tips['aitype_' .. a.key]
        if not t or t.title ~= a.name or not string.find(t.description, 'maudlin27', 1, true) then names = false LOG('TEST info no tooltip with credit for ' .. a.key) end
    end
end
check('M28 forms listed', n, have and 18 or 0)
check('names hold AI: M28 / AIx: M28, tooltips carry the credit', names, true)
if have then
    check('their order', table.concat(order, ' '), 'm28ai m28aie m28aiair m28ailand m28airush m28aitech m28aiturtle m28ainavy m28airandom m28aicheat m28aiecheat m28aiaircheat m28ailandcheat m28airushcheat m28aitechcheat m28aiturtlecheat m28ainavycheat m28airandomcheat')
    check('after LOUD, before the game\'s own', at.loud < at.m28ai and at.m28airandomcheat < at.easy, true)
end
-- the options: the rows of the mod's own list, the same default, the same type
local opts = {}
for _, o in import('/lua/ui/lobby/lobbyOptions.lua').globalOpts do opts[o.key] = o end
local rows = {}
if have then
    local ok, why = pcall(function() rows = dofile('/mods/M28AI-Reforged/reforged/options.lua') end)
    if type(rows) ~= 'table' then
        rows = {}
        LOG('TEST info options.lua not read here: ' .. tostring(why))
    end
end
local offered = 0
for key, o in opts do
    if string.sub(key, 1, 3) == 'M28' then
        offered = offered + 1
        check(key .. ' has a tooltip', tips[o.pref] and tips[o.pref].title == o.label, true)
        LOG('TEST info ' .. key .. ' ' .. o.label .. ' default ' .. type(o.values[o.default].key) .. ' ' .. tostring(o.values[o.default].key) .. ' of ' .. table.getn(o.values))
        for _, r in rows do
            if r.key == key then
                check(key .. ': default as the mod says', type(o.values[o.default].key) .. ' ' .. tostring(o.values[o.default].key), (r.kind == 'number' and 'number ' or 'string ') .. tostring(r.default))
                check(key .. ': as many values', table.getn(o.values), table.getn(r.values))
            end
        end
    end
end
check('M28 options offered', offered, have and 7 or 0)
check('no bonus offered, nor a change of it', tostring(opts.CheatMult) .. ' ' .. tostring(opts.BuildMult) .. ' ' .. tostring(opts.M28OvwR) .. ' ' .. tostring(opts.M28OvwT) .. ' ' .. tostring(opts.M28OvwC), 'nil nil nil nil nil')
LOG('TEST done: ' .. failed .. ' failed')
