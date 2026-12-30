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

    local CreateDialogBeforeClick = CreateDialog
    function CreateDialog(x, y)
        CreateDialogBeforeClick(x, y)
        if dialog and Spawn().Reforged() then
            local ok, why = pcall(function()
                local box = UIUtil.CreateCheckboxStd(dialog, '/dialogs/check-box_btn/radio')
                LayoutHelpers.AtLeftIn(box, dialog, 120)
                LayoutHelpers.AtBottomIn(box, dialog, 2)
                local label = UIUtil.CreateText(dialog, 'Place by click', 12, UIUtil.bodyFont)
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
