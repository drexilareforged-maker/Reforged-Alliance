-- [ui3] (ours, 2026-12-11; Q3-ui3, ui.md F-ui-066) A middle click on the idle-engineer button, the idle-factory button or a button
-- of the lists they open (this file is a hook: the program reads it after the game's /lua/ui/game/avatars.lua, which stays
-- as it is) selects the idle units of that button that are on screen; with Shift it adds them to the selection. Behind the
-- option Middle-Click Idle Buttons (Gameplay tab, off at first). Left click, right click and double clicks are the game's.
-- Reforged games only.
do
    local ClickFuncBeforeMiddle = ClickFunc

    local function Wanted()
        local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
        if not ok or vanilla then return false end
        local v = import('/lua/user/prefs.lua').GetOption('reforged_idle_middle')
        return v == 1 or v == true or v == 'on'
    end

    -- the units of a button that are in the world view now
    function ReforgedOnScreen(units)
        local view = import('/lua/ui/game/worldview.lua').viewLeft
        local out = {}
        if not view then return out end
        for _, u in units or {} do
            if u and not u:IsDead() then
                local s = view:Project(u:GetPosition())
                if s and s.x >= 0 and s.x <= view.Width() and s.y >= 0 and s.y <= view.Height() then table.insert(out, u) end
            end
        end
        return out
    end

    ReforgedMiddleClicks = 0   -- (for the tests)

    function ClickFunc(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers and event.Modifiers.Middle and self.units and Wanted() then
            ReforgedMiddleClicks = ReforgedMiddleClicks + 1
            local picked = ReforgedOnScreen(self.units)
            if event.Modifiers.Shift then
                local now = GetSelectedUnits() or {}
                for _, u in picked do table.insert(now, u) end
                picked = now
            end
            if table.getn(picked) > 0 then SelectUnits(picked) end
            return true
        end
        return ClickFuncBeforeMiddle(self, event)
    end
end

-- [ui3] (ours, 2026-12-11; Q3-ui3, ui.md F-ui-066 the rest) Two more things of the avatar column, Reforged games only:
--   - a commander avatar shows a shield bar over its health bar while the commander has a shield up (the bar's width is the
--     shield's charge); a commander with no shield shows none;
--   - the idle factory button leaves out the orbital units as well as the quantum gates (the Novax Center and the satellite
--     it makes), so that a button for them does not appear.
do
    local function Reforged()
        local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
        return ok and not vanilla
    end

    local CreateAvatarBeforeShield = CreateAvatar
    function CreateAvatar(unit)
        local bg = CreateAvatarBeforeShield(unit)
        if not Reforged() then return bg end
        local ok, why = pcall(function()
            local back = Bitmap(bg)
            back:SetSolidColor('99000000')
            back.Left:Set(function() return bg.healthbar.Left() end)
            back.Width:Set(function() return bg.healthbar.Width() end)
            back.Bottom:Set(function() return bg.healthbar.Top() - 1 end)
            back.Height:Set(4)
            back.Depth:Set(function() return bg.healthbar.Depth() + 1 end)
            back:DisableHitTest()
            back:Hide()
            local bar = Bitmap(back)
            bar:SetSolidColor('ff4fb4ff')
            bar.Left:Set(back.Left)
            bar.Top:Set(back.Top)
            bar.Height:Set(back.Height)
            bar.Width:Set(1)
            bar.Depth:Set(function() return back.Depth() + 1 end)
            bar:DisableHitTest()
            bg.reforgedShield = { back = back, bar = bar, ratio = 0 }
            local UpdateBefore = bg.Update
            bg.Update = function(self)
                UpdateBefore(self)
                local ratio = 0
                local okRatio, got = pcall(function() return self.units[1]:GetShieldRatio() end)
                if okRatio and type(got) == 'number' then ratio = math.max(0, math.min(1, got)) end
                self.reforgedShield.ratio = ratio
                if ratio > 0 then
                    bar.Width:Set(math.max(1, math.floor(back.Width() * ratio + 0.5)))
                    back:Show()
                else
                    back:Hide()
                end
            end
        end)
        if not ok then WARN("Reforged avatars: " .. tostring(why)) end
        return bg
    end

    -- the engine's own list of idle factories, without the orbital units. In a Reforged game it is asked with the mobile
    -- factories too (GetIdleFactories(true), engine 2026-12-12): the engine then lists the factory module that a Fatboy, an
    -- Atlantis, a Tempest, a CZAR or a carrier carries, and the list takes the mobile unit itself in its place (the
    -- units the script of the idle button knows: an experimental one gives the button its experimental picture).
    local GetIdleFactoriesBeforeOrbital = GetIdleFactories
    function GetIdleFactories()
        if not Reforged() then return GetIdleFactoriesBeforeOrbital() end
        local list = GetIdleFactoriesBeforeOrbital(true)
        if not list then return list end
        local parentOf = import('/moho64ui/reforged/mobilefactories.lua').ParentOf
        local seen, out = {}, {}
        for _, u in list do
            local unit = parentOf(u) or u
            local key = unit:GetEntityId()
            if not seen[key] then
                seen[key] = true
                table.insert(out, unit)
            end
        end
        return EntityCategoryFilterDown(categories.ALLUNITS - categories.ORBITALSYSTEM - categories.SATELLITE, out)
    end
end

-- [ui3] (ours, 2026-12-11 night; Q3-ui3, ui.md F-ui-066, the experimental fallback) When no land, air or naval factory of
-- tech 1 to 3 is idle, but an idle experimental factory unit (the Fatboy, the Atlantis) is on the idle list, the idle
-- factory button shows that unit's own picture (/textures/ui/common/icons/units/<id>_icon.dds, the generic default_icon.dds
-- when there is none) instead of the empty square. The experimental units count in the button's number but are not in the
-- list that a left click goes through. The Novax Center (an orbital unit) is kept off the list above, so alone it shows no
-- button. Reforged games only. (The engine's GetIdleFactories lists structures only, so today these units are not on
-- the list; the code works for whichever list it is handed.)
do
    local function Reforged()
        local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
        return ok and not vanilla
    end

    -- the picture file of an idle experimental factory unit; the generic one if the unit has none
    function ReforgedExperimentalIcon(unit)
        local id = unit:GetBlueprint().BlueprintId
        local path = '/textures/ui/common/icons/units/' .. id .. '_icon.dds'
        if DiskGetFileInfo(path) then return path end
        return UIUtil.UIFile('/icons/units/default_icon.dds')
    end

    local CreateIdleTabBeforeExperimental = CreateIdleTab
    function CreateIdleTab(unitData, id, expandFunc)
        local bg = CreateIdleTabBeforeExperimental(unitData, id, expandFunc)
        if (id ~= 'factory' and id ~= 'engineer') or not Reforged() then return bg end
        local UpdateBefore = bg.Update
        if id == 'engineer' then
            -- [fix-small87] the same for engineers of the experimental tier (mods have them): the original sorts tech 1 to 3 and
            -- support commanders only, so the button was a black square and a click selected nothing
            bg.Update = function(self, units)
                UpdateBefore(self, units)
                local ok, why = pcall(function()
                    local more = EntityCategoryFilterDown(categories.EXPERIMENTAL - categories.TECH1 - categories.TECH2 - categories.TECH3
                        - categories.SUBCOMMANDER - categories.FIELDENGINEER, self.allunits)
                    if not more[1] then return end
                    if table.getn(self.units) == 0 then self.icon:SetTexture(ReforgedExperimentalIcon(more[1])) end
                    for _, unit in more do table.insert(self.units, unit) end
                end)
                if not ok then WARN("Reforged avatars: " .. tostring(why)) end
            end
            return bg
        end
        bg.Update = function(self, units)
            UpdateBefore(self, units)
            self.ReforgedExperimentalId = nil
            if table.getn(self.units) > 0 then return end   -- (a factory of tech 1 to 3 is idle: its picture and its list)
            local ok, why = pcall(function()
                local experimental = EntityCategoryFilterDown(categories.EXPERIMENTAL, self.allunits)
                if experimental[1] then
                    self.ReforgedExperimentalId = experimental[1]:GetBlueprint().BlueprintId
                    self.icon:SetTexture(ReforgedExperimentalIcon(experimental[1]))
                end
            end)
            if not ok then WARN("Reforged avatars: " .. tostring(why)) end
        end
        return bg
    end
end

-- [mobilefactories182] (ours, 2026-12-27, TODO 182, a player: "Fatboys and Atlantis aren't included in the list here but are still
-- counted. Would it be possible to add space for Experimentals that produce units?") The list the idle factory button opens has
-- places for land, air and naval factories of tech 1 to 3 only. A row under it now shows the idle units that build units and move:
-- one picture for each kind with its number, the same clicks as the others; no such unit, no row. A carrier stands there too, no
-- longer among the naval factories of tech 3. Reforged games only.
do
    local function Reforged()
        local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
        return ok and not vanilla
    end
    local kSize, kGap, kEdge = 40, 4, 8

    local function CreateRow(bg)
        local row = Bitmap(bg)
        row:SetSolidColor('c0060c0e')
        row.icons = {}
        row.shown = 0
        row.Right:Set(bg.Right)
        row.Top:Set(function() return bg.Bottom() + 2 end)
        row.Height:Set(kSize + 2 * kEdge)
        row.Width:Set(kSize + 2 * kEdge)
        for _, edge in { 'Top', 'Bottom' } do
            local line = Bitmap(row)
            line:SetSolidColor('ff7fb4b4')
            line.Left:Set(row.Left)
            line.Right:Set(row.Right)
            line.Height:Set(1)
            line[edge]:Set(row[edge])
            line:DisableHitTest()
        end
        return row
    end

    local function CreateRowIcon(row, index)
        local icon = Bitmap(row)
        icon.Width:Set(kSize)
        icon.Height:Set(kSize)
        icon.Top:Set(function() return row.Top() + kEdge end)
        icon.Right:Set(function() return row.Right() - kEdge - (index - 1) * (kSize + kGap) end)
        icon.count = UIUtil.CreateText(icon, '', 20, UIUtil.bodyFont)
        icon.count:SetColor('ffffffff')
        LayoutHelpers.AtRightIn(icon.count, icon)
        LayoutHelpers.AtBottomIn(icon.count, icon)
        icon.countBG = Bitmap(icon)
        icon.countBG:SetSolidColor('77000000')
        icon.countBG.Top:Set(function() return icon.count.Top() - 1 end)
        icon.countBG.Left:Set(function() return icon.count.Left() - 1 end)
        icon.countBG.Right:Set(function() return icon.count.Right() + 1 end)
        icon.countBG.Bottom:Set(function() return icon.count.Bottom() + 1 end)
        icon.countBG.Depth:Set(function() return icon.Depth() + 1 end)
        icon.count.Depth:Set(function() return icon.countBG.Depth() + 1 end)
        icon.count:DisableHitTest()
        icon.countBG:DisableHitTest()
        icon.curIndex = 1
        icon.HandleEvent = ClickFunc
        return icon
    end

    local function UpdateRow(row, units)
        local kinds, order = {}, {}
        for _, unit in units or {} do
            local id = unit:GetBlueprint().BlueprintId
            if not kinds[id] then
                kinds[id] = {}
                table.insert(order, id)
            end
            table.insert(kinds[id], unit)
        end
        table.sort(order)
        row.shown = table.getn(order)
        if row.shown == 0 then
            row:Hide()
            return
        end
        row:Show()
        row.Width:Set(2 * kEdge + row.shown * kSize + (row.shown - 1) * kGap)
        for i, id in order do
            local icon = row.icons[i]
            if not icon then
                icon = CreateRowIcon(row, i)
                row.icons[i] = icon
            end
            if icon.unitId ~= id then
                icon.unitId = id
                icon:SetTexture(ReforgedExperimentalIcon(kinds[id][1]))
            end
            icon.units = kinds[id]
            icon.count:SetText(table.getn(kinds[id]))
            icon:Show()
        end
        for i = row.shown + 1, table.getn(row.icons) do
            row.icons[i].units = nil
            row.icons[i]:Hide()
        end
    end

    local CreateIdleFactoryListBeforeRow = CreateIdleFactoryList
    function CreateIdleFactoryList(parent, units)
        local bg = CreateIdleFactoryListBeforeRow(parent, units)
        if not Reforged() then return bg end
        local ok, why = pcall(function() bg.reforgedRow = CreateRow(bg) end)
        if not ok then
            WARN("Reforged avatars: " .. tostring(why))
            return bg
        end
        local UpdateBefore = bg.Update
        bg.Update = function(self, unitData)
            UpdateBefore(self, EntityCategoryFilterDown(categories.ALLUNITS - categories.MOBILE, unitData))
            local done, reason = pcall(UpdateRow, self.reforgedRow, EntityCategoryFilterDown(categories.MOBILE, unitData))
            if not done then WARN("Reforged avatars: " .. tostring(reason)) end
        end
        bg:Update(units)
        return bg
    end
end
