-- [ui-58 follow-up] (2026-12-11) Escape with a dialog up (a player's report: Escape in the main menu's Options asked
-- to quit the game). By the keyboard and the mouse, as a player goes:
--   front end: the main menu's Options opened by its button; Escape closes them (their Cancel), no exit question, the
--     main menu back without a capture; an option changed in the dialog and left by Escape is not kept; the Options'
--     own Reset question left by Escape (its No): the Options still up; then Escape on the main menu alone still asks
--     to quit (the menu's own handler), and Escape on that question is its No;
--   a game: the game menu's Options; Escape closes them as before, the selected units deselected as before.
-- Front end: run_test58.ps1 -Front -Test <this file>; a game: run_test58.ps1 -ThreeArmies -Test <this file>.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function alive(c) return c ~= nil and c ~= false and not IsDestroyed(c) end
local function middle(c) return (c.Left() + c.Right()) / 2, (c.Top() + c.Bottom()) / 2 end
local function under(c)
    if not alive(c) then return false end
    local x, y = middle(c)
    local at = moho64ui_ControlAt(x, y)
    local parent = c:GetParent()
    while at do
        if at == c or at == parent then return true end
        at = at:GetParent()
    end
    return false
end
local function click(c)
    if not alive(c) then return false end
    local n = 0
    while not under(c) and n < 20 do WaitSeconds(0.25) n = n + 1 end
    local x, y = middle(c)
    moho64ui_MouseMove(x, y)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, x, y)
    moho64ui_MouseButton("Left", false, x, y)
    WaitSeconds(0.5)
    return true
end
local function waitFor(seconds, done)
    local waited = 0
    while waited < seconds do
        if done() then return true end
        WaitSeconds(0.25)
        waited = waited + 0.25
    end
    return done() and true or false
end
-- (Escape as a keyboard gives it: the key down, then its character when nothing took the key down)
local function escape()
    moho64ui_Key(27)
    WaitSeconds(0.6)
end
local function shownText(text)
    local found = nil
    GetFrame(0):ApplyFunction(function(control)
        if control.GetText and not IsDestroyed(control) and not control:IsHidden() and control:GetText() == text then found = control end
    end)
    return found
end

local ingame = false
do
    local ok, info = pcall(function() return SessionGetScenarioInfo() end)
    ingame = ok and type(info) == 'table' and info.Options ~= nil
end
local where = ingame and "game: " or "front end: "

ForkThread(function()
    local Dialog = import('/lua/ui/dialogs/options.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local kOptions = LOC("<LOC _Options>")
    local kYes, kNo = LOC("<LOC _Yes>"), LOC("<LOC _No>")
    local function optionsDialog()
        local d = Dialog.RemasterHookLocal('dialog')
        if alive(d) then return d end
        return nil
    end
    local function asked() return shownText(kYes) ~= nil and shownText(kNo) ~= nil end
    local function openOptions()
        if ingame then
            import('/lua/ui/game/tabs.lua').ToggleTab('main')
            if not waitFor(5, function() return shownText(kOptions) ~= nil end) then return false end
            WaitSeconds(1)
        else
            if not waitFor(30, function() return shownText(kOptions) ~= nil end) then return false end
            WaitSeconds(1.5)  -- (the menu's opening slide)
        end
        click(shownText(kOptions))
        return waitFor(6, function()
            local d = optionsDialog()
            return d ~= nil and GetInputCapture() == d
        end)
    end

    if not ingame then
        -- 1. the main menu's Options, Escape
        check(where .. "the Options open from the main menu", openOptions(), true)
        escape()
        check(where .. "Escape closes the Options", waitFor(3, function() return optionsDialog() == nil end), true)
        check(where .. "no exit question", asked(), false)
        check(where .. "the main menu is back", waitFor(10, function() return shownText(LOC("<LOC _Exit>")) ~= nil end), true)
        check(where .. "no capture left on the main menu", GetInputCapture() == nil, true)
        -- 2. a change left by Escape is not kept (the Options' Cancel)
        local before = Prefs.GetOption('tooltips')
        WaitSeconds(1.5)
        check(where .. "the Options open again", openOptions(), true)
        local set = Dialog.RemasterHookLocal('currentOptionsSet')
        check(where .. "the dialog's working set", type(set), 'table')
        if type(set) == 'table' then set.tooltips = not before end
        escape()
        check(where .. "Escape closes them again", waitFor(3, function() return optionsDialog() == nil end), true)
        check(where .. "the change made in them is not kept", tostring(Prefs.GetOption('tooltips')), tostring(before))
        -- 3. the Options' own Reset question: Escape is its No, the Options stay
        WaitSeconds(1.5)
        check(where .. "the Options open a third time", openOptions(), true)
        local reset = nil
        optionsDialog():ApplyFunction(function(control)
            if control.label and control.label.GetText and control.label:GetText() == LOC("<LOC _Reset>") and control.OnClick then reset = control end
        end)
        if not reset then
            -- (the game's Reset button: a Button whose label is a child text)
            optionsDialog():ApplyFunction(function(control)
                if control.OnClick and control.label and control.label.GetText and string.find(string.lower(control.label:GetText() or ''), 'reset', 1, true) then reset = control end
            end)
        end
        click(reset)
        check(where .. "Reset asks first", waitFor(3, asked), true)
        escape()
        check(where .. "Escape on that question: its No, the question gone", waitFor(3, function() return not asked() end), true)
        check(where .. "the Options still open after it", optionsDialog() ~= nil, true)
        check(where .. "and hold the input", optionsDialog() ~= nil and GetInputCapture() == optionsDialog(), true)
        escape()
        check(where .. "Escape then closes the Options", waitFor(3, function() return optionsDialog() == nil end), true)
        check(where .. "no exit question after them", asked(), false)
        -- 4. the main menu alone: Escape still asks to quit (the menu's own handler); Escape on the question is No
        WaitSeconds(2)
        escape()
        check(where .. "Escape on the main menu asks to quit, as always", waitFor(3, asked), true)
        escape()
        check(where .. "Escape on the exit question: its No", waitFor(3, function() return not asked() end), true)
        check(where .. "no capture left", GetInputCapture() == nil, true)
    else
        -- a game: the game menu's Options, a unit selected; Escape closes them, the unit deselected as before
        WaitSeconds(5)  -- (the game's start clears the selection)
        waitFor(30, function()
            UISelectionByCategory('COMMAND', false, false, false, false)
            return table.getn(GetSelectedUnits() or {}) > 0
        end)
        WaitSeconds(0.3)
        check(where .. "a unit selected", table.getn(GetSelectedUnits() or {}) > 0, true)
        check(where .. "the Options open from the game menu", openOptions(), true)
        escape()
        check(where .. "Escape closes the Options", waitFor(3, function() return optionsDialog() == nil end), true)
        check(where .. "the game's own Escape as before: the units deselected", GetSelectedUnits() == nil, true)
        check(where .. "no capture left", GetInputCapture() == nil, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
