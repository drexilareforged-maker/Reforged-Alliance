-- [supcom-fork] (PR-81, 2026-12-18) Which part of the game code differs between two PCs. "The game code" in the version
-- check (moho64ui_GameIdentity's `code`, ui/user/identity.h) is one number over some 40,000 files, so a player whose game
-- was refused could only be told "the game code differs". The identity now also lists `sources`: { { name, id, files } }
-- for each archive ("gamedata/lua.scd") or loose top folder the code's files are read from. Detail compares two such
-- lists and says, short and in English and Russian, which source differs (same name, other contents), is only on the
-- other PC ("extra": theirs has it, ours has not) or is missing from it ("missing": ours has it, theirs has not); the
-- caller's message already names whose PC `theirs` is. An identity without `sources` (an older game), or two lists that agree,
-- give nil: the caller's message stays as it was. Used by the lobby hooks (lobby.lua, both sets) and sc64_direct.lua.

local kShow = 2     -- sources named in a message; the rest as "+N"
local kName = 26    -- characters of a name shown

-- a name cut to kName bytes, never inside a UTF-8 character
local function Short(name)
    name = tostring(name)
    if string.len(name) <= kName then return name end
    local cut = kName - 2
    while cut > 1 do
        local b = string.byte(name, cut + 1)
        if b and b >= 128 and b < 192 then cut = cut - 1 else break end
    end
    return string.sub(name, 1, cut) .. ".."
end

local function ById(list)
    local by = {}
    if type(list) == 'table' then
        for _, s in list do
            if type(s) == 'table' and s.name then by[tostring(s.name)] = s end
        end
    end
    return by
end

-- Compare(mine, theirs) -> { differs = { name... }, extra = { name... }, missing = { name... } } | nil
--   extra: on theirs only; missing: on mine only; differs: on both, other contents. Names in sort order.
--   nil: either has no `sources`, or the lists agree.
function Compare(mine, theirs)
    if type(mine) ~= 'table' or type(theirs) ~= 'table' then return nil end
    if type(mine.sources) ~= 'table' or type(theirs.sources) ~= 'table' then return nil end
    local a, b = ById(mine.sources), ById(theirs.sources)
    local out = { differs = {}, extra = {}, missing = {} }
    for name, s in b do
        local m = a[name]
        if not m then
            table.insert(out.extra, name)
        elseif tostring(m.id) ~= tostring(s.id) or tostring(m.files) ~= tostring(s.files) then
            table.insert(out.differs, name)
        end
    end
    for name, _ in a do
        if not b[name] then table.insert(out.missing, name) end
    end
    table.sort(out.differs)
    table.sort(out.extra)
    table.sort(out.missing)
    if table.getn(out.differs) + table.getn(out.extra) + table.getn(out.missing) == 0 then return nil end
    return out
end

local kWords = {
    en = { differs = "%s differs", extra = "extra: %s", missing = "missing: %s" },
    ru = { differs = "%s отличается", extra = "лишнее: %s", missing = "нет: %s" },
}

local function Say(c, words)
    local items = {}
    for _, kind in { 'differs', 'extra', 'missing' } do
        for _, name in c[kind] do
            table.insert(items, string.format(words[kind], Short(name)))
        end
    end
    local shown = {}
    for i = 1, math.min(kShow, table.getn(items)) do shown[i] = items[i] end
    local text = table.concat(shown, "; ")
    if table.getn(items) > kShow then text = text .. string.format(" +%d", table.getn(items) - kShow) end
    return text
end

-- Detail(mine, theirs) -> "gamedata/lua.scd differs; extra: gamedata/foo.scd / gamedata/lua.scd отличается; лишнее: ..." | nil
--   English, then Russian; at most kShow sources, then " +N".
function Detail(mine, theirs)
    local c = Compare(mine, theirs)
    if not c then return nil end
    return Say(c, kWords.en) .. " / " .. Say(c, kWords.ru)
end
