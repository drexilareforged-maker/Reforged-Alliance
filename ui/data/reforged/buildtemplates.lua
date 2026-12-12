-- [Q3-ui2] (2026-12-11) Reforged's build templates beyond the game's own (ui.md F-ui-078, F-ui-020). Our own, from the
-- clean-room notes and the original game's scripts only. A structure template (the game's: a list { width, height, then
-- { blueprint id, x, z } for each structure }, kept in the profile) can, with the options of the Gameplay tab's "Build
-- templates" group:
--   "All faction templates" (On at first): be used by engineers of any faction: each blueprint is swapped for the
--     same-numbered one of the builder's faction (the faction letter of the id replaced); a template with an entry the
--     builders cannot build after that is not offered; the icon is converted the same way;
--   "Template rotation" (Off at first): turn a template on the cursor by 90 degrees with a click of the middle button;
--   "Visible template names" (Off at first), "Template name cutoff" (0 to 10): the template's name under its icon in
--     the build menu, 7 characters of it, the first few left out (construction.lua's hook).
-- A Vanilla game has none of it.

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

local function Option(key)
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption(key) end)
    if ok then return v end
    return nil
end

-- (a row left alone has no value: its default then)
local function On(key, default)
    if Vanilla() then return false end
    local v = Option(key)
    if v == nil then return default end
    return v == 1 or v == true
end

function AllFaction() return On('reforged_template_all_factions', true) end
function Rotation() return On('reforged_template_rotation', false) end
function Names() return On('reforged_template_names', false) end
function Cutoff()
    local v = Option('reforged_template_name_cutoff')
    if type(v) ~= 'number' then return 0 end
    return math.max(0, math.min(10, math.floor(v)))
end

-- The seven characters shown under an icon: the name without its first `Cutoff()` characters
function ShownName(name)
    if type(name) ~= 'string' then return '' end
    name = LOC(name)
    local from = Cutoff() + 1
    return string.sub(name, from, from + 6)
end

-- ---------------------------------------------------------------------------------------------------------------------
-- other factions

local FactionLetters = { UEF = 'e', AEON = 'a', CYBRAN = 'r', SERAPHIM = 's' }

-- the letter a unit's faction has in blueprint ids (e a r s), or nil
function FactionLetter(unit)
    local ok, bp = pcall(function() return unit:GetBlueprint() end)
    if not ok or not bp then return nil end
    local name = bp.General and bp.General.FactionName
    if name and FactionLetters[string.upper(name)] then return FactionLetters[string.upper(name)] end
    local c = bp.BlueprintId and string.sub(bp.BlueprintId, 2, 2)
    if c == 'e' or c == 'a' or c == 'r' or c == 's' then return c end
    return nil
end

-- The id with the faction letter of the builder's: the first of the candidates `can` holds (the other prefixes of the
-- game's ids, u and x, are tried too: the Seraphim's are x); the id itself when it is held and no swap is. nil when
-- neither is.
function ConvertId(id, letter, can)
    if type(id) ~= 'string' or string.len(id) < 3 then return nil end
    local rest = string.sub(id, 3)
    for _, p in { string.sub(id, 1, 1), 'u', 'x' } do
        local candidate = p .. letter .. rest
        if can[candidate] then return candidate end
    end
    if can[id] then return id end
    return nil
end

-- The template data with every blueprint converted, or nil when one cannot be
function ConvertData(data, letter, can)
    local out = {}
    for i, entry in data do
        if type(entry) == 'table' then
            local id = ConvertId(entry[1], letter, can)
            if not id then return nil end
            local copy = {}
            for k, v in entry do copy[k] = v end
            copy[1] = id
            out[i] = copy
        else
            out[i] = entry
        end
    end
    return out
end

local function Fits(data, can)
    for _, entry in data do
        if type(entry) == 'table' and not can[entry[1]] then return false end
    end
    return true
end

local function Set(list)
    local can = {}
    for _, id in list or {} do can[id] = true end
    return can
end

-- The player's saved templates the selection can build, in their saved order (a list of tables as the build menu takes
-- them, each with its `templateID`, the number in the profile's list): `buildable`, a list of blueprint ids the selection
-- can build. With "All faction templates" on, a template of another faction is a converted copy (`reforgedConverted`).
-- `saved` is for the tests; the profile's by default.
function ForBuilders(selection, buildable, saved)
    local list = {}
    if not saved then
        local ok, got = pcall(function() return import('/lua/ui/game/build_templates.lua').GetTemplates() end)
        saved = ok and got or nil
    end
    if type(saved) ~= 'table' then return list end
    local can = Set(buildable)
    local letter = nil
    if AllFaction() and selection and selection[1] then letter = FactionLetter(selection[1]) end
    for index = 1, table.getn(saved) do
        local t = saved[index]
        if type(t) == 'table' and type(t.templateData) == 'table' and type(t.templateData[3]) == 'table' then
            if Fits(t.templateData, can) then
                t.templateID = index
                table.insert(list, t)
            elseif letter then
                local data = ConvertData(t.templateData, letter, can)
                if data then
                    local icon = t.icon and ConvertId(t.icon, letter, can) or false
                    if icon and not DiskGetFileInfo('/textures/ui/common/icons/units/' .. icon .. '_icon.dds') then icon = false end
                    table.insert(list, { name = t.name, key = t.key, icon = icon, templateData = data,
                                         templateID = index, reforgedConverted = true })
                end
            end
        end
    end
    return list
end

-- ---------------------------------------------------------------------------------------------------------------------
-- rotation

-- The template data turned 90 degrees clockwise on the map (a fresh table). The game's own template (made from the
-- selection) is { width, height, entries }, each entry { blueprint id, order number, x, z }, the offsets in map cells
-- from the first structure (which stays at 0, 0); x grows eastwards and z southwards. A turn clockwise: (x, z) becomes
-- (-z, x), and the width and the height change places.
function Rotate(data)
    local out = {}
    out[1], out[2] = data[2], data[1]
    for i = 3, table.getn(data) do
        local e = data[i]
        local copy = {}
        for k, v in e do copy[k] = v end
        copy[3] = 0 - (e[4] or 0)
        copy[4] = e[3] or 0
        out[i] = copy
    end
    return out
end

-- A middle click's press, kept until its release (a drag of the camera is not a click)
local pressed = nil

-- The active template turned on the cursor now (the game's placing goes on with the turned one); true when it was.
Turned = 0
function TurnActive()
    if Vanilla() or not Rotation() then return false end
    local data = GetActiveBuildTemplate()
    if type(data) ~= 'table' or table.getn(data) < 3 then return false end
    local turned = Rotate(data)
    SetActiveBuildTemplate(turned)
    Turned = Turned + 1
    return true
end

-- The world view's events (our worldview.lua hook): a middle press and its release without much movement turn the template
function Event(event)
    if event.Type == 'ButtonPress' and event.Modifiers and event.Modifiers.Middle then
        pressed = { x = event.MouseX, y = event.MouseY }
        return false
    end
    if event.Type == 'ButtonRelease' and pressed then
        local p = pressed
        pressed = nil
        local dx, dy = (event.MouseX or p.x) - (p.x or 0), (event.MouseY or p.y) - (p.y or 0)
        if math.abs(dx) <= 4 and math.abs(dy) <= 4 and Rotation() then
            local ok, mode = pcall(function() return import('/lua/ui/game/commandmode.lua').GetCommandMode() end)
            if ok and mode and mode[1] == 'build' then return TurnActive() end
        end
    end
    return false
end
