-- [ui5] (ours, 2026-12-19; players' report PR-143 "the cheat spawn tab has no option to choose where the unit appears") This file is a
-- hook: the program reads it after the original game's /lua/ui/dialogs/createunit.lua (the Debug Spawn window, Alt-F2), as one chunk
-- with it. The original makes the units at the point of the screen where the window was opened, under the window. In a Reforged game
-- the window gets a box beside the Count: "Place by a click on the map" (on at first, the choice kept in the profile). With it the
-- window's Create button and a double click on a unit do not make the units: they are handed to /moho64ui/reforged/spawnclick.lua,
-- which lets the player click the place. Without the box, and in a Vanilla game, nothing is different from the original.
do
    local function Spawn() return import('/moho64ui/reforged/spawnclick.lua') end

    -- the window's CreateUnit commands, to the placing mode when the box is on
    local ConExecuteSaveBeforeClick = ConExecuteSave
    function ConExecuteSave(cmd)
        local taken = false
        local ok, why = pcall(function() taken = Spawn().Intercept(cmd) end)
        if not ok then WARN("Reforged spawn by click: " .. tostring(why)) end
        if taken then return end
        return ConExecuteSaveBeforeClick(cmd)
    end

    -- [m28] (2026-12-29) M28's five helper units (mods/M28AI-Reforged/units: invisible, not to be selected, for its own measuring) are
    -- not listed. The list's function is the game's local above: this file is one chunk with it.
    local getItemsBeforeM28 = getItems
    getItems = function()
        local out = {}
        for _, id in getItemsBeforeM28() do
            if string.sub(string.lower(id), 1, 5) ~= 'mai28' then table.insert(out, id) end
        end
        return out
    end

    ReforgedPlaceBox = false   -- (for the tests) the box of the window shown now
    function ReforgedDialogForTests() return dialog, CreationList end
    function ReforgedPartsForTests() return filterGroups end

    -- (TODO 295, 2026-12-30; players' wish "make the cheat panel movable; I can't work with it when there are many players") Two things,
    -- in both modes (a window of the cheats only, nothing of the simulation):
    -- (1) The original puts players 1 to 4 in the left column and all others in the right one: 17 of them push the filters over the
    -- buttons and off the screen, and no line is left for the units. With more than 8 the players stand in four columns; the window
    -- grows by what they need beyond four rows, as far as the screen allows. The places have to be right before the original counts the
    -- lines of its unit list, so it is done when it makes its next group (Group is the original's local above, one chunk with this file).
    -- (2) A bar over the window, to move it with the mouse (an empty spot of the window does it too). Where it was moved to is kept in
    -- the profile, and it opens there from then on; not moved yet, it opens at the cursor as ever. The right button on the bar forgets
    -- the place. Units are still made where the original makes them.
    local BarHeight, PlaceKey = 18, 'reforged_spawn_window'
    local GroupBefore, making = Group, false
    ReforgedBar = false   -- (for the tests)

    local function Arrange(armies)
        local slots = armies.armySlots
        local n = table.getn(slots)
        if n <= 8 then return end
        local rows, high = math.ceil(n / 4), 30   -- (30: the original's row. Not asked of a row: the rows go before their group when the window closes)
        for i, slot in slots do
            local col, row = math.floor((i - 1) / rows), math.mod(i - 1, rows)
            slot.Width:Set(function() return armies.Width() / 4 end)
            slot.Left:Set(function() return armies.Left() + col * armies.Width() / 4 end)
            slot.Top:Set(function() return armies.Top() + row * high end)
        end
        armies.Height:Set(function() return rows * high end)
        local more = math.max(rows - 4, 0) * high
        dialog.Height:Set(function() return math.max(math.min(600 + more, GetFrame(0).Height() - BarHeight), 400) end)
    end

    Group = function(parent, name)
        if making and dialog then
            local first = making.group
            if first and not making.done and first.armySlots and table.getn(first.armySlots) > 0 then
                making.done = true
                local ok, why = pcall(Arrange, first)
                if not ok then WARN("Reforged spawn window: the players: " .. tostring(why)) end
            end
            local g = GroupBefore(parent, name)
            if not making.group and parent == dialog then making.group = g end
            return g
        end
        return GroupBefore(parent, name)
    end

    local function Movable(x, y)
        local Prefs = import('/lua/user/prefs.lua')
        local Dragger = import('/lua/maui/dragger.lua').Dragger
        local window, frame = dialog, GetFrame(0)
        local function Place(px, py)
            window.Left:Set(function() return math.max(math.min(px, frame.Right() - window.Width()), 0) end)
            window.Top:Set(function() return math.max(math.min(py, frame.Bottom() - window.Height()), BarHeight) end)
        end
        local kept = Prefs.GetFromCurrentProfile(PlaceKey)
        if type(kept) == 'table' and type(kept.x) == 'number' and type(kept.y) == 'number' then Place(kept.x, kept.y) else Place(x, y) end

        local bar = Bitmap(window)
        bar:SetSolidColor('ff2a3a46')
        bar.Left:Set(window.Left)
        bar.Top:Set(function() return window.Top() - BarHeight end)
        bar.Width:Set(window.Width)
        bar.Height:Set(BarHeight)
        local label = UIUtil.CreateText(bar, LOC('Create units: drag here to move the window'), 12, UIUtil.bodyFont)
        LayoutHelpers.AtCenterIn(label, bar)
        label:DisableHitTest()
        local function Drag(self, event)
            if event.Type ~= 'ButtonPress' then return false end
            if event.Modifiers.Right and self == bar then
                Prefs.SetToCurrentProfile(PlaceKey, false)
                Place(x, y)
                return true
            end
            if not event.Modifiers.Left then return false end
            local dx, dy = event.MouseX - window.Left(), event.MouseY - window.Top()
            local drag = Dragger()
            drag.OnMove = function(d, mx, my)
                if not IsDestroyed(window) then Place(mx - dx, my - dy) end
            end
            drag.OnRelease = function(d)
                if not IsDestroyed(window) then
                    Prefs.SetToCurrentProfile(PlaceKey, { x = window.Left(), y = window.Top() })
                end
                d:Destroy()
            end
            drag.OnCancel = function(d) d:Destroy() end
            PostDragger(window:GetRootFrame(), event.KeyCode, drag)
            return true
        end
        bar.HandleEvent = Drag
        window.HandleEvent = Drag
        ReforgedBar = bar
    end

    local CreateDialogBeforeClick = CreateDialog
    function CreateDialog(x, y)
        making = {}
        local made, wrong = pcall(CreateDialogBeforeClick, x, y)
        making = false
        if not made then error(wrong, 0) end
        ReforgedBar = false
        if dialog then
            local ok, why = pcall(Movable, x, y)
            if not ok then WARN("Reforged spawn window: moving it: " .. tostring(why)) end
        end
        if dialog and Spawn().Reforged() then
            local ok, why = pcall(function()
                local box = UIUtil.CreateCheckboxStd(dialog, '/dialogs/check-box_btn/radio')
                LayoutHelpers.AtLeftIn(box, dialog, 120)
                LayoutHelpers.AtBottomIn(box, dialog, 2)
                local label = UIUtil.CreateText(dialog, LOC('Place by click'), 12, UIUtil.bodyFont)
                LayoutHelpers.RightOf(label, box, 4)
                LayoutHelpers.AtVerticalCenterIn(label, box)
                label:DisableHitTest()
                box:SetCheck(Spawn().ByClick(), true)
                box.OnCheck = function(self, checked)
                    Spawn().SetByClick(checked)
                end
                ReforgedPlaceBox = box
            end)
            if not ok then WARN("Reforged spawn window: " .. tostring(why)) end
        end
    end
end
