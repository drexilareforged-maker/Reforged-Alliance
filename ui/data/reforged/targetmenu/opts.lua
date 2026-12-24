-- opts.lua: options and keys of one of our interface mods. Every mod carries its own copy.
-- Copyright (c) 2026 Reforged Alliance. MIT licence (see LICENSE).

local function Profile() return import('/lua/user/prefs.lua') end

-- ---- options --------------------------------------------------------------------------------------------------------
-- A row: { key =, title =, tip =, default =, states = { { text, value }, ... } } or { key, title, tip, default, min =, max =, inc = }

local defaults = {}

function Declare(rows)
    for _, r in rows do defaults[r.key] = r.default end
end

local seen, seenAt = nil, -1
-- (the profile is read at most twice a second)
function Get(key)
    local now = GetSystemTimeSeconds()
    if not seen or now - seenAt > 0.5 or now < seenAt then
        local kept = Profile().GetFromCurrentProfile('options')
        seen, seenAt = type(kept) == 'table' and kept or {}, now
    end
    local v = seen[key]
    if v == nil then return defaults[key] end
    return v
end

function On(key) return Get(key) == 1 end

function Set(key, value)
    local kept = Profile().GetFromCurrentProfile('options')
    if type(kept) ~= 'table' then kept = {} end
    kept[key] = value
    Profile().SetToCurrentProfile('options', kept)
    seen = nil
end

function AddOptionRows(options, header, rows, changed)
    local items = options and options.ui and options.ui.items
    if not items then return end
    table.insert(items, { title = header, type = 'header', default = '', key = '' })
    for _, r in rows do
        local row = {
            title = r.title, key = r.key, tip = r.tip, default = r.default,
            set = function(key, value, startup) if changed and not startup then changed(key, value) end end,
        }
        if r.min then
            row.type = 'slider'
            row.custom = { min = r.min, max = r.max, inc = r.inc }
        else
            row.type = 'toggle'
            local states = {}
            for i, s in r.states or { { 'Off', 0 }, { 'On', 1 } } do states[i] = { text = s[1], key = s[2] } end
            row.custom = { states = states }
        end
        table.insert(items, row)
    end
end

-- Key actions for the game's key bindings window (F1), under its own names; none has a key until the player gives one.
-- list = { { name =, text =, call = 'Function(arguments)', category = } }, `module`: the file the calls go to
function AddKeyActions(keyActions, list, module)
    for i, k in list do
        keyActions[k.name] = {
            action = 'UI_Lua import("' .. module .. '").' .. k.call,
            category = k.category or 'ui', order = 900 + i,
        }
    end
end

function AddKeyTexts(keyDescriptions, list)
    for _, k in list do keyDescriptions[k.name] = k.text end
end
