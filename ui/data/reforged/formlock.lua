-- (ours, 2027-01-01; TODO 350, a player's wish) Units locked together: while all the units selected that can move are locked, each of
-- their orders is given as with Ctrl held, so they go in formation and at one speed, without a key at every click. The key action
-- `reforged_formation_lock` (Selection, no key at first) locks the selected units, or frees them when they are locked already; a small
-- label above the build panel says so while such a group is selected, and a click on it frees them (the middle button moves it).
-- The list is the program's (moho64ui_FormationLock); it ends with the game. Reforged games only.
local Kit = import('/moho64ui/reforged/targetmenu/kit.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')

local function On() return Kit.Reforged() and Kit.Playing() end

local label = nil
function Label() return label end

local function Create()
    label = Kit.MovablePanel('formlock_place', 660, function()
        return GetFrame(0).Height() - 157 - import('/moho64ui/reforged/buildrows.lua').Higher()
    end, 150, 18, 'Middle')
    label.text = Kit.Text(label, 12, 'ffd8e4ea')
    label.text:SetText(LOC("Formation lock"))
    LayoutHelpers.AtLeftTopIn(label.text, label, 6, 1)
    label.Width:Set(function() return label.text.Width() + 12 end)
    local Move = label.HandleEvent
    label.HandleEvent = function(self, event)
        if (event.Type == 'ButtonPress' or event.Type == 'ButtonDClick') and event.Modifiers.Left then
            Lock(false)
            return true
        end
        return Move(self, event)
    end
end

function Refresh()
    if On() and not Kit.Hidden() and moho64ui_FormationLock() then
        if Kit.Dead(label) then Create() end
        if label:IsHidden() then label:Show() end
    elseif not Kit.Dead(label) and not label:IsHidden() then
        label:Hide()
    end
end

function Lock(on)
    if not On() then return end
    moho64ui_FormationLock(on)
    Refresh()
end

Actions = {
    { name = 'reforged_formation_lock', category = 'selection',
      text = 'Lock the selected units together: they always move in formation, at one speed (again: free them)' },
}

-- A key action of ours pressed (our keyactions.lua hook makes each one call this)
function Run(name)
    if name == 'reforged_formation_lock' then Lock(not moho64ui_FormationLock()) end
end

function Start()
    if On() then Kit.Every('Formation lock', 0.1, Refresh) end
end
