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

-- [supcom-fork] (PR-152, 2026-12-19) What to do about it. A player whose game was refused for "the game code" is told
-- which archive differs (Detail above) but not what to do. The cause seen in the field is a mod copied straight into the
-- game's own gamedata folder: extra .scd files and a changed stock archive such as lua.scd. Hint(mine, theirs, size)
-- gives a short fix in English then Russian ("en / ru"), or nil when there is nothing to say: no sources (an older game),
-- the lists agree, or the difference is not in a gamedata archive (then nothing is claimed).
--   an archive on one PC only ("extra" / "missing" in Detail): the PC that has it removes it from the game's gamedata folder;
--   a stock archive with other contents ("differs"): the store's file check repairs it (Steam: Verify integrity of game
--   files; GOG Galaxy: Verify / Repair); a mod's own archive that differs on both: removed, as above;
--   an archive whose name has "cap" in it: Reforged's lobby has its own Unit cap option (the launcher's lobby, "Unit cap",
--   125 to 8,000 per army; checked in launcher/ui/data.js 2026-12-19), said in every size.
-- size: 'long' (the log and the lobby's chat), 'short', 'tiny' (what is left when the launcher's 300 characters are used up).

local kStock = {  -- the archives the original game ships in gamedata (Steam), without the loc_*.scd of each language
    ambience = true, editor = true, effects = true, env = true, lua = true, meshes = true, mods = true, mohodata = true,
    moholua = true, objects = true, projectiles = true, props = true, schook = true, skins = true, textures = true, units = true,
}

local function Gamedata(name)  -- "gamedata/xyz.scd" -> "xyz" (lower case), or nil for anything else
    name = string.lower(tostring(name))
    local _, _, base = string.find(name, "^gamedata/([^/]+)%.scd$")
    -- ([uifiles] the scripts' archive comes by its folders: "gamedata/lua.scd/sim", src/core/vfs.cpp SourceName)
    if not base and string.find(name, "^gamedata/lua%.scd/[^/]+$") then base = "lua" end
    return base
end

local function IsStock(base)
    return kStock[base] == true or string.find(base, "^loc_") ~= nil
end

local kHints = {
    long = {
        remove = {
            en = "Fix: the PC that has the extra .scd files deletes them from the game's gamedata folder (a mod was copied into the game's folder).",
            ru = "Что делать: на ПК, где есть лишние .scd, удалите их из папки gamedata игры (мод скопирован в папку игры).",
        },
        verify = {
            en = "A changed game archive is repaired by the store's file check (Steam: Verify integrity of game files; GOG Galaxy: Verify / Repair).",
            ru = "Изменённый архив игры чинит проверка файлов в магазине (Steam: «Проверить целостность файлов игры»; GOG Galaxy: Verify / Repair).",
        },
        cap = {
            en = "Reforged has its own Unit cap option in the lobby, so the mod is not needed.",
            ru = "В лобби Reforged есть свой параметр «Лимит юнитов», так что мод не нужен.",
        },
    },
    short = {
        remove = {
            en = "Delete the mod's .scd files from the game's gamedata folder.",
            ru = "Удалите .scd мода из папки gamedata игры.",
        },
        verify = {
            en = "Changed archive: Verify integrity of game files (Steam/GOG).",
            ru = "Изменённый архив: проверьте целостность файлов игры (Steam/GOG).",
        },
        cap = { en = "Reforged has a lobby Unit cap option.", ru = "В лобби Reforged есть «Лимит юнитов»." },
    },
    tiny = {
        remove = { en = "Delete the mod's .scd from gamedata.", ru = "Удалите .scd мода из gamedata." },
        verify = { en = "Verify game files (Steam/GOG).", ru = "Проверьте файлы игры (Steam/GOG)." },
        cap = { en = "Reforged has a lobby Unit cap option.", ru = "В лобби Reforged есть «Лимит юнитов»." },
    },
}

function Hint(mine, theirs, size)
    local c = Compare(mine, theirs)
    if not c then return nil end
    local text = kHints[size or 'long']
    if not text then return nil end
    local remove, verify, cap = false, false, false
    for _, kind in { 'extra', 'missing' } do
        for _, name in c[kind] do
            local base = Gamedata(name)
            if base then
                remove = true
                if string.find(base, "cap", 1, true) then cap = true end
            end
        end
    end
    for _, name in c.differs do
        local base = Gamedata(name)
        if base then
            if IsStock(base) then verify = true else remove = true end
        end
    end
    if not remove and not verify then return nil end
    local en, ru = {}, {}
    local function Add(part)
        table.insert(en, part.en)
        table.insert(ru, part.ru)
    end
    if remove then Add(text.remove) end
    if verify then Add(text.verify) end
    if cap and remove and text.cap then Add(text.cap) end
    return table.concat(en, " ") .. " / " .. table.concat(ru, " ")
end

-- [editions375] Limits() -> what this copy's list of unit restrictions says, as a short text, or nil: its names and the categories
-- each one forbids, in name order, not its titles and tips. The editions sold have different files there; a battle reads the list
-- only when its lobby forbids units (so sc64_direct.lua compares this only then), and it is no part of `code` (src/core/interface_only.h).
function Limits()
    local ok, known = pcall(function() return import('/lua/ui/lobby/restrictedunitsdata.lua').restrictedUnits end)
    if not ok or type(known) ~= 'table' then return nil end
    local names = {}
    for name, _ in known do table.insert(names, tostring(name)) end
    table.sort(names)
    local a, b = 7, 11
    for _, name in names do
        local one = known[name]
        local text = name .. "=" .. table.concat(type(one) == 'table' and type(one.categories) == 'table' and one.categories or {}, ",") .. ";"
        for i = 1, string.len(text) do  -- (two small sums: every step stays a whole number)
            local c = string.byte(text, i)
            a, b = math.mod(a * 31 + c, 65521), math.mod(b * 57 + c, 65519)
        end
    end
    return string.format("%d-%d-%d", table.getn(names), a, b)
end

-- [editions375] does a lobby with these options forbid units (then, and only then, Limits counts)
function Limited(options)
    local ok, chosen = pcall(function() return options.RestrictedCategories end)
    return ok and type(chosen) == 'table' and next(chosen) ~= nil
end

-- [editions375] what to do when only that list differs in a game that forbids units, in English then Russian, or nil
function LimitsHint(mine, theirs, options)
    if mine.code ~= theirs.code or mine.limits == theirs.limits or not Limited(options) then return nil end
    return "Start without unit restrictions: the copies of the game have different lists of them. / " ..
        "Начните без запретов юнитов: в копиях игры разные списки запретов."
end
