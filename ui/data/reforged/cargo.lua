-- Reforged: choosing the cargo to unload (ours, 2026-12-19; Discord 16.12 "you cannot drop only some of the units", the
-- sheet's "transports cannot drop all"). The construction panel's selection tab shows the units hanging on a selected
-- transport as buttons (the game's own 'attachedunit' items). In a Reforged game a click on one chooses it for the next
-- Unload order, and the Unload order (the transport's button, then a click on the ground) lets go of exactly the chosen
-- units (the program makes it a TransportUnloadSpecificUnits order for the selected transports and the chosen cargo; with
-- nothing chosen it is the plain unload of everything, as ever):
--   click                    chooses the unit, or takes the choice back
--   Ctrl + click             chooses every unit of that kind aboard (or takes them all back, by the clicked one's state)
--   right click              takes every choice back
-- The first unit chosen starts the Unload order by itself (TODO 296, 2026-12-30, players' wish: no way across the screen to the
-- Unload button): the cursor asks for the place, more units can be chosen meanwhile. Taking the last choice back ends an order
-- begun that way; one the player began at the Unload button stays.
-- Chosen units show the pressed button and the selection mark in the world. The choice goes when the unit has left the
-- transport (or the selection changes: the panel clears the session's list itself). Called from our hook of
-- /lua/ui/game/construction.lua. Not in a Vanilla game: the game's own (marks only).

local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

-- entity id -> the unit; for the tests
Chosen = {}
State = { clicks = 0 }

local function IdOf(unit) return unit:GetEntityId() end

local function Count()
    local n = 0
    for _ in Chosen do n = n + 1 end
    return n
end
function ChosenCount() return Count() end

-- a green bar under a chosen unit's button (the game's own pressed look alone is faint)
local function Mark(button, on)
    if on and not button.ReforgedChosen then
        local bar = Bitmap(button)
        bar:SetSolidColor('ff4cd964')
        bar:DisableHitTest()
        bar.Left:Set(function() return button.Left() + 3 end)
        bar.Right:Set(function() return button.Right() - 3 end)
        bar.Bottom:Set(function() return button.Bottom() - 2 end)
        bar.Top:Set(function() return button.Bottom() - 7 end)
        bar.Depth:Set(function() return button.Depth() + 10 end)
        button.ReforgedChosen = bar
    end
    if button.ReforgedChosen then
        if on then button.ReforgedChosen:Show() else button.ReforgedChosen:Hide() end
    end
end

-- press or release a button and the world mark of its unit
local function SetChosen(button, on)
    local unit = button.Data and button.Data.unit
    if not unit then return end
    local isOn = button.mAltToggledFlag and true or false
    if isOn ~= on then button:OnAltToggle() end
    Mark(button, on)
    if on then
        Chosen[IdOf(unit)] = unit
        AddToSessionExtraSelectList(unit)
    else
        Chosen[IdOf(unit)] = nil
        RemoveFromSessionExtraSelectList(unit)
    end
end

-- the Unload order (the cursor asking for the place) is on
local function Unloading(CM)
    local mode = CM.GetCommandMode()
    return mode and mode[1] == 'order' and mode[2] and mode[2].name == 'RULEUCC_Transport' or false
end

-- the selection has the Unload order (its button is there)
local function CanUnload()
    local sel = GetSelectedUnits()
    if not sel or not sel[1] then return false end
    local orders = GetUnitCommandData(sel)
    for _, o in orders or {} do
        if o == 'RULEUCC_Transport' then return true end
    end
    return false
end

-- after a click: the order follows the choice
Begun = false   -- (also for the tests) the Unload order that is on was begun here
local function Follow()
    local CM = import('/lua/ui/game/commandmode.lua')
    local on = Unloading(CM)
    if not on then Begun = false end
    if Count() > 0 then
        if not on and CanUnload() then
            CM.StartCommandMode('order', { name = 'RULEUCC_Transport' })
            Begun = true
        end
    elseif on and Begun then
        CM.EndCommandMode(true)
        Begun = false
    end
end

--- A click on a cargo button (a game 'attachedunit' item). `items` is the secondary grid's buttons.
function Click(button, modifiers, items)
    State.clicks = State.clicks + 1
    local item = button.Data
    if modifiers.Right then
        for _, b in items or {} do
            if b.Data and b.Data.type == 'attachedunit' then SetChosen(b, false) end
        end
        Follow()
        return
    end
    if not modifiers.Left then return end
    local on = not (button.mAltToggledFlag and true or false)
    if modifiers.Ctrl then
        for _, b in items or {} do
            if b.Data and b.Data.type == 'attachedunit' and b.Data.id == item.id then SetChosen(b, on) end
        end
    else
        SetChosen(button, on)
    end
    Follow()
end

--- A cargo button was made or shown again: a unit that is chosen shows pressed.
function Restore(button)
    local unit = button.Data and button.Data.unit
    local chosen = unit and Chosen[IdOf(unit)] and true or false
    if chosen and not button.mAltToggledFlag then button:OnAltToggle() end
    Mark(button, chosen)
end

--- Called four times a second with the units now aboard the selected transports (the panel's secondary list): the choices
--- of units that have left are dropped. true: the list of buttons changed since the last call (the panel shows it again).
local lastKey = nil
function Poll(attached)
    local ids, key = {}, ''
    for _, u in attached or {} do
        local id = IdOf(u)
        ids[id] = true
        key = key .. tostring(id) .. ','
    end
    for id, unit in Chosen do
        if not ids[id] then
            Chosen[id] = nil
            pcall(function() RemoveFromSessionExtraSelectList(unit) end)
        end
    end
    local changed = key ~= lastKey
    lastKey = key
    return changed
end
function Forget() lastKey = nil end

--- The hint added to a cargo button's tooltip
function HintText() return ' ' .. LOC('(click: unload it, then click the place; Ctrl-click: all of this kind; right click: none)') end
