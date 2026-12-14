-- (TEST ONLY, builder uifix, PR-54) the end-of-game score screen: every label made while it is up, is the control under its centre
-- the label's own or an ancestor of it (so a click on it reaches its button)? Logs TEST ok / TEST FAIL per label, and the picture.
local failed = 0
local UIUtil = import('/lua/ui/uiutil.lua')
local texts = {}
local old = UIUtil.CreateText
UIUtil.CreateText = function(parent, label, size, font, ds)
    local t = old(parent, label, size, font, ds)
    table.insert(texts, t)
    return t
end
local function related(a, b)
    local p = b
    while p do if p == a then return true end p = p:GetParent() end
    return false
end
local function Hit(what, c)
    if IsDestroyed(c) or c:IsHidden() then return end
    local x, y = (c.Left() + c.Right()) / 2, (c.Top() + c.Bottom()) / 2
    if x < 0 or y < 0 then return end
    local at = moho64ui_ControlAt(x, y)
    if at and (related(at, c)) then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": under the cursor depth " .. tostring(at and at.Depth()) .. " (not an ancestor), label depth " .. tostring(c.Depth())) end
end
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function picture(name)
    if not pictures or not moho64ui_GameMomentsCaptureForTests then return end
    WaitSeconds(1) moho64ui_GameMomentsCaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.5)
end
local function Scan(tag)
    local n = 0
    for i = 1, table.getn(texts) do
        local t = texts[i]
        if not IsDestroyed(t) and not t:IsHidden() then
            local s = t:GetText()
            if s and s ~= '' and string.len(s) < 24 and not string.find(s, '^[%d%.,:%%%- ]+$') then n = n + 1 Hit(tag .. ": '" .. s .. "'", t) end
        end
    end
    LOG("TEST note " .. tag .. " " .. n .. " labels")
end
ForkThread(function()
    WaitSeconds(8)
    local screen = import('/moho64ui/reforged/scorescreen.lua')
    texts = {}
    import('/lua/ui/game/tabs.lua').EndGame()
    local waited = 0
    while not (screen.State.screen) and waited < 40 do WaitSeconds(0.5) waited = waited + 0.5 end
    WaitSeconds(3)
    local s = screen.State.screen
    if not s then failed = failed + 1 LOG("TEST FAIL no score screen") LOG("TEST done: " .. failed .. " failed") return end
    Scan("standard")
    picture("standard")
    for _, t in {'chart', 'graph', 'dual'} do
        local ok, why = pcall(function() s.tabs[t]:HandleEvent({Type = 'ButtonPress'}) end)
        WaitSeconds(1)
        Scan(t)
        LOG("TEST note tab " .. t .. " page hidden: " .. tostring(s.page:IsHidden()) .. " " .. tostring(ok) .. tostring(why))
        picture(t)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
