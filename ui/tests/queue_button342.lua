-- TODO 342 (2027-01-01, Discord 1588411082089963693): the button that saves a factory's queue as a template lay over the arrows that
-- turn the page of the queue. With the option on and a factory chosen: the button is on the screen, whole, and covers no other
-- button of the panel, at every size of the interface the runner gives. SHOT342 (in front of this file): a picture for the eye.
local failed = 0
local function check(what, ok, note)
    if ok then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. (note and (": " .. note) or "")) end
end
ForkThread(function()
    WaitSeconds(6)
    local C = import('/lua/ui/game/construction.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local home = GetArmyAvatars()[1]:GetPosition()
    Prefs.SetOption('reforged_factory_queue_templates', 1)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uab0101', army = 1, x = home[1] + 25, z = home[3], count = 1 } }, false)
    WaitSeconds(4)
    UISelectionByCategory('FACTORY', false, false, false, false)
    local f = GetSelectedUnits() or {}
    check("a factory is chosen", f[1] ~= nil)
    if f[1] then SetPaused(f, true) IssueBlueprintCommand("UNITCOMMAND_BuildFactory", 'ual0201', 5) end
    WaitSeconds(1.5)
    local K = C.controls
    local b = K.reforgedSaveQueue
    check("the save button is there", b and not b:IsHidden() or false)
    if b then
        local function Box(c) return c.Left(), c.Top(), c.Right(), c.Bottom() end
        local l, t, r, d = Box(b)
        LOG(string.format('TEST note: the button %.0f,%.0f to %.0f,%.0f of %.0f x %.0f', l, t, r, d, GetFrame(0).Width(), GetFrame(0).Height()))
        check("whole on the screen", l >= 0 and t >= 0 and r <= GetFrame(0).Right() and d <= GetFrame(0).Bottom())
        for _, name in { 'extraBtn1', 'extraBtn2', 'scrollMin', 'scrollMax', 'pageMin', 'pageMax', 'secondaryScrollMin', 'secondaryScrollMax', 'secondaryPageMin', 'secondaryPageMax',
            'choices', 'secondaryChoices', 'constructionTab', 'selectionTab', 'enhancementTab' } do
            local c = K[name]
            if c and not c:IsHidden() then
                local a, e, g, h = Box(c)
                local free = a >= r - 0.5 or g <= l + 0.5 or e >= d - 0.5 or h <= t + 0.5
                check("clear of " .. name, free, string.format('%.0f,%.0f to %.0f,%.0f', a, e, g, h))
            end
        end
    end
    if b then
        local l, t, r, d = b.Left(), b.Top(), b.Right(), b.Bottom()
        local seen = 0
        for id, c in K.tabs or {} do
            if not c:IsHidden() then
                seen = seen + 1
                check("clear of the tab " .. tostring(id), c.Left() >= r - 0.5 or c.Right() <= l + 0.5, string.format('%.0f to %.0f', c.Left(), c.Right()))
            end
        end
        check("the tier tabs are there", seen > 1)
        K.selectionTab:SetCheck(true)
        WaitSeconds(0.5)
        check("hidden where there are no tier tabs (the selection)", b:IsHidden())
        K.constructionTab:SetCheck(true)
        WaitSeconds(0.5)
        check("back with them", not b:IsHidden())
    end
    if rawget(_G, 'SHOT342') then WaitSeconds(1) moho64ui_CaptureForTests(SHOT342) WaitSeconds(0.5) end
    LOG("TEST done: " .. failed .. " failed")
end)
