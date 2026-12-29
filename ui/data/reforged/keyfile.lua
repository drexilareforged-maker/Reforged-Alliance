-- [keypage] (2026-12-27, ours) The launcher's Settings > Hotkeys page. The page knows nothing of presets, layers and Shift twins: the
-- game, which does (hotkeys.lua), leaves it the list of the keys as they are, and takes the page's changes when it starts. Both lie in
-- the player's profile (Game.prefs), beside the keys:
--   ReforgedKeyTable = { version, preset, presets = { 'id|name|tip', ... }, list = { 'H|a header', 'E|action|layer|its keys, a space
--     between them|its text', ... } }: written at the main menu and at a game's start when it changed (ReforgedKeyLines: the same list as
--     the Key Bindings dialog's);
--   ReforgedKeyEdits = { { op = 'preset' | 'bind' | 'unbind' | 'reset', name / action / key }, ... }: written by the launcher while no game
--     runs, carried out here once, in order, and taken away.
-- A Vanilla game neither writes the list nor takes changes (its keys are the original's): they wait for the next Reforged start.
local Prefs = import('/lua/user/prefs.lua')
local TABLE, EDITS = 'ReforgedKeyTable', 'ReforgedKeyEdits'
local VERSION = 1

local function Plain(s) return (string.gsub(string.gsub(tostring(s or ''), '|', '/'), '%c', ' ')) end

-- The launcher's changes, carried out; how many
function TakeEdits()
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return 0 end
    local edits = Prefs.GetFromCurrentProfile(EDITS)
    if edits == nil then return 0 end
    Prefs.SetToCurrentProfile(EDITS, nil)
    local done = 0
    if type(edits) == 'table' then
        local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
        for i, e in ipairs(edits) do
            if i > 1000 then break end
            local ok, r = pcall(function()
                if type(e) ~= 'table' then return false end
                if e.op == 'preset' then return HK.SetPreset(e.name) end
                if e.op == 'reset' then HK.Reset() return true end
                if type(e.action) ~= 'string' or not actions[e.action] then return false end
                if e.op == 'bind' and type(e.key) == 'string' then return HK.Bind(e.action, e.key) end
                if e.op == 'unbind' then return HK.Unbind(e.action) end
                return false
            end)
            if ok and r then done = done + 1
            else LOG("Reforged hotkeys: a change of the launcher's page left out: " .. tostring(type(e) == 'table' and e.op) .. ' ' .. tostring(type(e) == 'table' and (e.action or e.name))) end
        end
    end
    pcall(SavePreferences)
    LOG("Reforged hotkeys: " .. done .. " change(s) of the launcher's page taken over")
    return done
end

-- The list as it is now
function Make()
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local t = { version = VERSION, preset = HK.Preset(), presets = {}, list = {} }
    for _, id in HK.PresetOrder do
        local p = HK.Presets[id]
        if p then table.insert(t.presets, id .. '|' .. Plain(p.name) .. '|' .. Plain(p.tip)) end
    end
    -- (each layer's keys by their action, once: HK.KeysOf goes through all of them for every line)
    local L, by = HK.Current(), {}
    for _, layer in { 'orders', 'build', 'unit' } do
        by[layer] = {}
        for key, a in L[layer] do
            if not by[layer][a] then by[layer][a] = {} end
            table.insert(by[layer][a], key)
        end
    end
    for _, l in import('/lua/ui/dialogs/keybindings.lua').ReforgedKeyLines() do
        if l.type == 'header' then table.insert(t.list, 'H|' .. Plain(l.text))
        else
            local layer = HK.LayerOf(l.action)
            local keys = {}
            for _, key in by[layer][l.action] or {} do table.insert(keys, key) end
            for _, key in HK.Same[l.action] and by[layer][HK.Same[l.action]] or {} do table.insert(keys, key) end  -- (one line for both)
            table.sort(keys, function(a, b)
                if string.len(a) ~= string.len(b) then return string.len(a) < string.len(b) end
                return a < b
            end)
            table.insert(t.list, 'E|' .. l.action .. '|' .. layer .. '|' .. table.concat(keys, ' ') .. '|' .. Plain(l.text))
        end
    end
    return t
end

-- Written when it differs from the one there; whether it was
function Export()
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return false end
    local new, old = Make(), Prefs.GetFromCurrentProfile(TABLE)
    if type(old) == 'table' and old.version == new.version and old.preset == new.preset and type(old.list) == 'table' and type(old.presets) == 'table'
        and table.concat(old.list, '\n') == table.concat(new.list, '\n') and table.concat(old.presets, '\n') == table.concat(new.presets, '\n') then return false end
    Prefs.SetToCurrentProfile(TABLE, new)
    pcall(SavePreferences)
    return true
end

-- At the main menu and at a game's start: the changes at once, the list a little later (a start has enough to do)
function Start()
    local ok, why = pcall(TakeEdits)
    if not ok then WARN("Reforged hotkeys: the launcher's changes: " .. tostring(why)) end
    ForkThread(function()
        WaitSeconds(4)
        -- (the main menu of a player without a profile asks for one first: the list waits for it)
        while type(Prefs.GetCurrentProfile()) ~= 'table' do WaitSeconds(2) end
        local ok2, why2 = pcall(Export)
        if not ok2 then WARN("Reforged hotkeys: the launcher's list: " .. tostring(why2)) end
    end)
end
