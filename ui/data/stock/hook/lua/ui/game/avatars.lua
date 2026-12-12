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

    -- the engine's own list of idle factories, without the orbital units
    local GetIdleFactoriesBeforeOrbital = GetIdleFactories
    function GetIdleFactories()
        local list = GetIdleFactoriesBeforeOrbital()
        if list and Reforged() then
            return EntityCategoryFilterDown(categories.ALLUNITS - categories.ORBITALSYSTEM - categories.SATELLITE, list)
        end
        return list
    end
end
