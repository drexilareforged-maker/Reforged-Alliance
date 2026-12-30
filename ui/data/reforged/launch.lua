-- [Q3-ui2] (2026-12-11) Reforged's launch rule (ui.md F-ui-042, rule 2; ours, from the clean-room notes only). The
-- option "Launch commands ignore units" (Gameplay, Commands) says whether a click in the tactical missile or the strategic
-- missile launch mode looks at the unit under the cursor, as the game does (the launcher then follows that unit across
-- reloads), or only at the ground there: Always (the default), Unless holding Ctrl, Only when holding Ctrl, Never.
-- Where the rule says "ground" the press is taken and the launch is given to the ground point by the simulation
-- (ReforgedLaunch, data/fixes-stock/reforged-hook/unitkeys); the order mode ends as after a click, or stays with Shift
-- held. Where it says "unit" the game's own click is left alone. A Vanilla game (mode.lua) has none of it.

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

-- for the tests: what the last press did
Last = {}

-- the option: 'always', 'unless_ctrl', 'only_ctrl' or 'never' (the row's states 0 to 3)
local Names = { [0] = 'always', 'unless_ctrl', 'only_ctrl', 'never' }
function Option()
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption('reforged_launch_ignore_units') end)
    if not ok or type(v) ~= 'number' then return 'always' end
    return Names[v] or 'always'
end

-- whether a click with Ctrl held (or not) goes to the ground
function Ignores(ctrl)
    local o = Option()
    if o == 'always' then return true end
    if o == 'unless_ctrl' then return not ctrl end
    if o == 'only_ctrl' then return ctrl and true or false end
    return false
end

-- the launch mode now: 'Tactical', 'Nuke' or nil
function ModeNow()
    local m = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    if not m or m[1] ~= 'order' or type(m[2]) ~= 'table' then return nil end
    if m[2].name == 'RULEUCC_Tactical' then return 'Tactical' end
    if m[2].name == 'RULEUCC_Nuke' then return 'Nuke' end
    return nil
end

-- A left press in a world view (our worldview.lua hook): the launch given to the ground when the rule says so
-- (true: the press is taken)
function LeftPress(view, event)
    if Vanilla() then return false end
    local mods = event.Modifiers or {}
    local kind = ModeNow()
    if not kind or not Ignores(mods.Ctrl) then return false end
    local at = GetMouseWorldPos()
    if not at then return false end
    SimCallback({ Func = 'ReforgedLaunch', Args = { Location = { at[1], at[2] or 0, at[3] }, Kind = kind, Clear = not mods.Shift } }, true)
    pcall(function() import('/lua/ui/game/commandmode.lua').AddCommandFeedbackByType({ at[1], at[2] or 0, at[3] }, 'Attack') end)
    -- (TODO 255: with Shift the mode ends when Shift is let go, as after the game's own click; it stayed armed, and the next plain
    -- click on the map was one more launch that took the queued ones away)
    if mods.Shift then import('/lua/ui/game/commandmode.lua').ReforgedKeepWithShift()
    else import('/lua/ui/game/commandmode.lua').EndCommandMode(true) end
    Last = { what = 'launch', kind = kind, at = { at[1], at[2] or 0, at[3] }, ctrl = mods.Ctrl and true or false }
    return true
end
