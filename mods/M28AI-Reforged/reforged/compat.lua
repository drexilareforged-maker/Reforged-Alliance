-- Our own work, MIT (LICENSE at the root of this project). Not part of M28AI and not under its licence: small general
-- helpers written from a description of what each has to do, without the text they stand in for.
-- Used in the simulation: every PC must do the same work here, so nothing below asks who is watching.

local floor, insert, find, sub = math.floor, table.insert, string.find, string.sub

-- The pieces of `text` between separators. `sep` is plain text of one or more characters; empty pieces are left out.
function Split(text, sep)
    local pieces = {}
    if text == nil then return pieces end
    text = tostring(text)
    sep = sep ~= nil and tostring(sep) or ''
    local length, at = string.len(text), 1
    while at <= length do
        local from, to
        if sep ~= '' then from, to = find(text, sep, at, true) end
        if not from then from, to = length + 1, length end  -- (the last piece; also when there is no separator at all)
        if from > at then insert(pieces, sub(text, at, from - 1)) end
        at = to + 1
        if from > length then break end
    end
    return pieces
end

-- The keys whose value counts as true, in the order a plain loop meets them: callers go by that order, so it is not sorted.
function KeysOfTrue(t)
    local keys = {}
    if t then
        for key, value in t do
            if value then insert(keys, key) end
        end
    end
    return keys
end

-- The nearest number with `places` decimals (0 if absent), halves up (-2.5 gives -2).
-- The part behind the point is compared, not floor(n + 0.5): the game's numbers have 24 bits, and 8388609 + 0.5 is 8388610.
function Round(n, places)
    places = places or 0
    if places == 0 then
        local whole = floor(n)
        if n - whole >= 0.5 then whole = whole + 1 end
        return whole
    end
    -- (a whole power of ten on either side: 0.1 has no exact value)
    local scale = math.pow(10, math.abs(places))
    if places > 0 then return Round(n * scale) / scale end
    return Round(n / scale) * scale
end

-- Memory figures are not to be had here; it feeds one line of a log.
function SizeOf(value, ignored)
    return 0
end

-- Goes through `t` in the order of its keys, or in the order of `before(t, a, b)` (true: key a comes first).
-- The keys are sorted once; a value is looked up when its key is reached, so a change made on the way is seen.
function SortedPairs(t, before)
    local keys, numbers, texts = {}, false, false
    if t then
        for key in t do
            insert(keys, key)
            if type(key) == 'number' then numbers = true elseif type(key) == 'string' then texts = true end
        end
    end
    if before then
        table.sort(keys, function(a, b) return before(t, a, b) end)
    elseif numbers and texts then
        -- (numbers and texts cannot be compared with each other: numbers first)
        table.sort(keys, function(a, b)
            local first, second = type(a) == 'number', type(b) == 'number'
            if first ~= second then return first end
            return a < b
        end)
    else
        table.sort(keys)
    end
    local at = 0
    return function()
        at = at + 1
        local key = keys[at]
        if key ~= nil then return key, t[key] end
    end
end

-- The unit's named number for the interface. GetStat with a start value makes one that is not there yet.
function SetStat(unit, key, value)
    if unit.UpdateStat then
        unit:UpdateStat(key, value)
        return
    end
    unit:GetStat(key, value)
    unit:SetStat(key, value)
end

-- A row for the interface, in this beat's list `name` of Sync.
local function AddToSync(name, row)
    if not row then return end
    local list = Sync[name]
    if not list then
        list = {}
        Sync[name] = list
    end
    insert(list, row)
end

-- { group = 'all' | 'allies' | 'enemies' | army number, text, sender = army number }
function SyncAIChat(data)
    AddToSync('AIChat', data)
end

-- { Cue, Bank, Army } (no Army: for everybody). Who hears it is the interface's to decide.
function SyncVoice(data)
    AddToSync('Voice', data)
end

-- A chat line from that army (its number: two armies may have the same nickname), if there is one and it is still in the game.
function SendAIChat(group, army, text)
    local brain = army and ArmyBrains[army]
    if brain and text and not brain:IsDefeated() then SyncAIChat({ group = group, text = text, sender = army }) end
end

-- Functions the game's own tables lack. One that is there is left as it is.
function Install()
    if not table.unhash then table.unhash = KeysOfTrue end
    if not math.round then math.round = Round end
    if debug and not debug.allocatedrsize then debug.allocatedrsize = SizeOf end
    if not table.gent then table.gent = table.getn end  -- (a slip of the pen for getn)
end
