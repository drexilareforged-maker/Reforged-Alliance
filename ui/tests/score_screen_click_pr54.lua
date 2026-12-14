-- (TEST ONLY, builder uifix, PR-54) real mouse clicks on the score screen: our Chart / Graph / Standard tabs switch the page, and
-- the game's own Continue (Standard page) leaves the game.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local UIUtil = import('/lua/ui/uiutil.lua')
local texts = {}
local old = UIUtil.CreateText
UIUtil.CreateText = function(parent, label, size, font, ds)
    local t = old(parent, label, size, font, ds)
    table.insert(texts, t)
    return t
end
local function click(c)
    local x, y = (c.Left() + c.Right()) / 2, (c.Top() + c.Bottom()) / 2
    local at = moho64ui_ControlAt(x, y) LOG("TEST note click at " .. x .. "," .. y .. " control depth " .. tostring(at and at.Depth()) .. " tab now " .. tostring(import("/moho64ui/reforged/scorescreen.lua").State.tab))
    moho64ui_MouseMove(x, y) WaitSeconds(0.3)
    moho64ui_MouseButton("Left", true, x, y, {}) WaitSeconds(0.1)
    moho64ui_MouseButton("Left", false, x, y, {}) WaitSeconds(0.6)
end
ForkThread(function()
    WaitSeconds(8)
    local screen = import('/moho64ui/reforged/scorescreen.lua')
    texts = {}
    import('/lua/ui/game/tabs.lua').EndGame()
    local waited = 0
    while not screen.State.screen and waited < 40 do WaitSeconds(0.5) waited = waited + 0.5 end
    WaitSeconds(3)
    local s = screen.State.screen
    check("the score screen is up", s ~= nil and s ~= false, true)
    if not s then LOG("TEST done: " .. failed .. " failed") return end
    check("Standard: our page hidden", s.page:IsHidden(), true)
    click(s.tabs.chart)
    check("click Chart: page shown", s.page:IsHidden(), false)
    check("click Chart: title", s.title:GetText(), 'Chart')
    click(s.tabs.graph)
    check("click Graph: title", s.title:GetText(), 'Graph')
    click(s.tabs.dual)
    check("click Dual: title", s.title:GetText(), 'Graph and Chart')
    click(s.tabs.standard)
    check("click Standard: page hidden", s.page:IsHidden(), true)
    local cont
    for i = 1, table.getn(texts) do
        local t = texts[i]
        if not IsDestroyed(t) and not t:IsHidden() and t:GetText() == 'Continue' then cont = t end
    end
    check("the game's Continue is there", cont ~= nil, true)
    if cont then
        local units
        for i = 1, table.getn(texts) do local t = texts[i] if not IsDestroyed(t) and t:GetText() == 'Units' and not t:IsHidden() then units = t end end
        if units then
            click(units)
            LOG("TEST note clicked the original's Units tab")
        end
        click(cont)
        WaitSeconds(3)
        LOG("TEST note Continue clicked")
    end
    LOG("TEST done: " .. failed .. " failed")
end)
