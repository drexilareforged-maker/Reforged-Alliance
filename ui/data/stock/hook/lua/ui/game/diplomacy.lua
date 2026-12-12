-- [U5] (bugs1, 2026-12-11; built only from the clean-room notes ui.md F-ui-151 and F-ui-152) Reforged's Diplomacy panel.
-- This file is a hook: the program reads it after the game's /lua/ui/game/diplomacy.lua, which stays as it is (the two
-- are one chunk, so the file's own `parent` and `shareResources` are in reach here). A Vanilla game keeps the game's own
-- panel. In a Reforged game, after the game's BuildPlayerLines:
--   - the Share Resources switch starts as the lobby's overflow choice (ReforgedOverflow): with 'off' it is off and
--     can't be switched on (the simulation refuses it too: our fixes' simInit.lua);
--   - an ally's Units button asks first and gives through /moho64ui/reforged/gift.lua (Shift on Yes: when each unit is
--     done with its orders); with the lobby's Players May Give Units 'No' it is off, its tooltip says why;
--   - a Recall section under the players: the Recall button (/moho64ui/reforged/recall.lua), off with the reason
--     under it when the player may not ask; looked at again every second while the panel is open.
do
    local function Reforged() return not import('/moho64ui/reforged/mode.lua').Vanilla() end
    local OverflowOff = Reforged() and ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedOverflow == 'off'
    if OverflowOff then shareResources = false end

    local function RecallSection()
        local recall = import('/moho64ui/reforged/recall.lua')
        local last = parent.Items[table.getn(parent.Items)]
        local item = Group(parent)
        item.Width:Set(function() return parent.Width() - 20 end)
        item.Height:Set(60)
        item.Depth:Set(function() return parent.Depth() + 10 end)
        LayoutHelpers.Below(item, last, 16)
        LayoutHelpers.AtLeftIn(item, parent, 8)
        item.back = Bitmap(item)
        item.back:SetSolidColor('a0101820')
        LayoutHelpers.FillParent(item.back, item)
        item.back.Depth:Set(function() return item.Depth() - 1 end)
        item.title = UIUtil.CreateText(item, "Recall", 18, UIUtil.bodyFont)
        item.title:SetColor('ffe8d890')
        item.title:SetDropShadow(true)
        LayoutHelpers.AtLeftTopIn(item.title, item, 4, 4)
        item.button = UIUtil.CreateButton(item,
            '/dialogs/toggle_btn/toggle-d_btn_up.dds',
            '/dialogs/toggle_btn/toggle-d_btn_down.dds',
            '/dialogs/toggle_btn/toggle-d_btn_over.dds',
            '/dialogs/toggle_btn/toggle-d_btn_dis.dds',
            "Recall", 12)
        item.button.label:SetFont(UIUtil.bodyFont, 12)
        LayoutHelpers.AtRightTopIn(item.button, item, 4, 4)
        item.button.OnClick = function() recall.Ask() end
        item.reason = UIUtil.CreateText(item, "", 12, UIUtil.bodyFont)
        item.reason:SetColor('ffb8c0c8')
        LayoutHelpers.AtLeftIn(item.reason, item, 4)
        LayoutHelpers.AtBottomIn(item.reason, item, 4)
        item.reason.Right:Set(item.Right)
        item.reason:SetClipToWidth(true)
        item.Refresh = function(self)
            local why = recall.Why()
            self.why = why
            self.reason:SetText(why or "Ask your team to leave the battle together")
            if why then self.button:Disable() else self.button:Enable() end
        end
        item:Refresh()
        item.since = 0
        item:SetNeedsFrameUpdate(true)
        item.OnFrame = function(self, delta)
            self.since = self.since + delta
            if self.since >= 1 then
                self.since = 0
                self:Refresh()
            end
        end
        table.insert(parent.Items, item)
        parent.ReforgedRecall = item
    end

    local function ReforgedLines()
        local gift = import('/moho64ui/reforged/gift.lua')
        local off = gift.Off()
        for _, item in parent.Items do
            if item.srCheck and OverflowOff then
                item.srCheck:SetCheck(false, true)
                item.srCheck:Disable()
                Tooltip.AddCheckboxTooltip(item.srCheck, { text = "Share Resources", body = "Overflow to allies is off in this game (the lobby's choice)" })
            end
            if item.giveUnitBtn then
                local army = item.Data.armyIndex
                if off then
                    item.giveUnitBtn:Disable()
                    Tooltip.AddButtonTooltip(item.giveUnitBtn, { text = "Give Units", body = off })
                else
                    item.giveUnitBtn.OnClick = function(self, modifiers) return gift.Ask(army) end
                end
            end
        end
        RecallSection()
    end

    local BuildPlayerLinesBeforeReforged = BuildPlayerLines
    function BuildPlayerLines()
        BuildPlayerLinesBeforeReforged()
        if not parent or not Reforged() then return end
        local ok, why = pcall(ReforgedLines)
        if not ok then WARN("Reforged diplomacy panel: " .. tostring(why)) end
    end
end
