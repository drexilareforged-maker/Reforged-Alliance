-- [reforged-rules] (2026-12-11, builder bal) The blueprint dump for the Reforged balance proofs (tools/balance_check.py):
-- every blueprint the game's interface holds (__blueprints, copied from the session's one rules state, so the
-- simulation's own), written as one line per value: "<id>\t<path>\t<value>", sorted, numbers at full precision.
-- A run with a Vanilla session dumps the original game's blueprints; a Reforged one dumps them with the layer.
-- Run by work/bal/tools/bpdump.ps1, which puts BalanceDumpOut (the file to write) before this file. Test runs only:
-- moho64ui_WriteFileForTests writes nothing elsewhere.
local out = rawget(_G, 'BalanceDumpOut')
local fmt = string.format

local function KeyText(k)
    if type(k) == 'number' then return fmt('[%d]', k) end
    return tostring(k)
end

local function ValueText(v)
    local t = type(v)
    if t == 'number' then
        if v == math.floor(v) and math.abs(v) < 1e15 then return fmt('%d', v) end
        return fmt('%.9g', v)
    elseif t == 'string' then
        return 's:' .. string.gsub(string.gsub(v, '\\', '\\\\'), '[\t\r\n]', ' ')
    elseif t == 'boolean' then
        return v and 'true' or 'false'
    end
    return '<' .. t .. '>'
end

local function SortedKeys(tbl)
    local keys = {}
    for k in tbl do table.insert(keys, k) end
    table.sort(keys, function(a, b)
        local ta, tb = type(a), type(b)
        if ta ~= tb then return ta < tb end
        if ta == 'number' or ta == 'string' then return a < b end
        return tostring(a) < tostring(b)
    end)
    return keys
end

local lines = {}
local function Walk(id, prefix, tbl, seen)
    if seen[tbl] then
        table.insert(lines, id .. '\t' .. prefix .. '\t<cycle>')
        return
    end
    seen[tbl] = true
    local any = false
    for _, k in SortedKeys(tbl) do
        any = true
        local v = tbl[k]
        local path = prefix == '' and KeyText(k) or (prefix .. '.' .. KeyText(k))
        if type(v) == 'table' then
            Walk(id, path, v, seen)
        else
            table.insert(lines, id .. '\t' .. path .. '\t' .. ValueText(v))
        end
    end
    if not any then table.insert(lines, id .. '\t' .. prefix .. '\t{}') end
    seen[tbl] = nil
end

local count = 0
local ids = {}
for id, bp in __blueprints do
    if type(id) == 'string' and type(bp) == 'table' then table.insert(ids, id) end
end
table.sort(ids)
for _, id in ids do
    count = count + 1
    Walk(id, '', __blueprints[id], {})
end
local text = table.concat(lines, '\n') .. '\n'
local ok = out and moho64ui_WriteFileForTests(out, text)
LOG(fmt('TEST note balance dump: %d blueprints, %d values -> %s', count, table.getn(lines), tostring(out)))
LOG((ok and 'TEST ok   ' or 'TEST FAIL ') .. 'the blueprint dump is written')
LOG('TEST done: ' .. (ok and 0 or 1) .. ' failed')
