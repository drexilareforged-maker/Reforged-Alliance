-- [modpictures] (2026-12-27, TODO 162, a player's screenshots: "Place Holder" in place of many BlackOps units) A mod's own pictures for
-- the interface. The game looks for a unit's picture only under /textures/ui/common/icons/units/, and many older unit packs keep
-- theirs in their own folder: <mod>/textures/ui/... (as the game's own tree) or <mod>/icons/units/. Every control asks here (our hook
-- of /lua/maui/bitmap.lua): a picture the game does not have is taken from the mods that are switched on, the first that has it.
-- The game's own pictures always stay; the list is made once a session, with no search of the disk afterwards.
State = { list = false, found = 0 }

local function Build(exists)
    local mods = rawget(_G, '__active_mods')
    if type(mods) ~= 'table' then return nil end  -- (the menus: no mod is switched on yet; asked again)
    local list, found = {}, 0
    local function Add(gamePath, file)
        gamePath = string.lower(gamePath)
        if list[gamePath] == nil and not exists(gamePath) then
            list[gamePath] = file
            found = found + 1
        end
    end
    for _, mod in mods do
        local at = type(mod.location) == 'string' and string.lower(mod.location) or false
        if at then
            for _, file in DiskFindFiles(at .. '/textures/ui', '*.dds') or {} do
                file = string.lower(file)
                local from = string.find(file, '/textures/ui/', 1, true)
                if from then Add(string.sub(file, from), file) end
            end
            for _, file in DiskFindFiles(at .. '/icons/units', '*_icon.dds') or {} do
                local _, _, name = string.find(string.lower(file), '/icons/units/([^/]+)$')
                if name then Add('/textures/ui/common/icons/units/' .. name, file) end
            end
        end
    end
    State.found = found
    if found > 0 then LOG("SupCom 64: " .. found .. " interface pictures of the mods that are on") end
    return list
end

-- the file to show for a path: the path itself, or the mods' own picture. `exists`: the game's DiskGetFileInfo
function Path(path, exists)
    if type(path) ~= 'string' or string.lower(string.sub(path, 1, 13)) ~= '/textures/ui/' then return path end
    local list = State.list
    if not list then
        list = Build(exists)
        if not list then return path end
        State.list = list
    end
    return list[string.lower(path)] or path
end
