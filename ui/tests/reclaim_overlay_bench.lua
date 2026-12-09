-- (builder reclaimN's measurement, 2026-12-09) What the reclaim labels' parts cost one by one in the live window: a
-- view:Project call, a label's making (a Bitmap and a Text), 150 labels standing still, 150 labels moved every frame;
-- then 150 labels drawn by the view itself (view:SetWorldLabels, game fix 42) with the camera still and panning.
-- Logs "TEST bench ..." lines; the last line is "TEST done: 0 failed".
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local stamps, recording = {}, false
local function measure(seconds)
    stamps = {}
    recording = true
    local t0 = moho64ui_WallSeconds()
    while moho64ui_WallSeconds() - t0 < seconds do WaitSeconds(0.05) end
    recording = false
    local n = table.getn(stamps) - 1
    local sum, max = 0, 0
    for i = 2, n + 1 do
        local d = (stamps[i] - stamps[i - 1]) * 1000
        sum, max = sum + d, math.max(max, d)
    end
    return n, n > 0 and sum / n or 0, max
end

ForkThread(function()
    WaitSeconds(5)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, { 0, 1.1, 0 }, 120)
    WaitSeconds(1)
    local ticker = Group(GetFrame(0))
    ticker.Left:Set(0) ticker.Top:Set(0) ticker.Width:Set(1) ticker.Height:Set(1)
    ticker:DisableHitTest()
    local moving, layer, labels, panning = false, nil, {}, false
    local camera = GetCamera('WorldCamera')
    ticker.OnFrame = function(self, delta)
        if recording then table.insert(stamps, moho64ui_WallSeconds()) end
        if panning then
            local t = moho64ui_WallSeconds()
            camera:SnapTo({ home[1] + math.sin(t) * 30, home[2], home[3] + math.cos(t * 0.7) * 20 }, { 0, 1.1, 0 }, 120)
        end
        if moving then
            local t = moho64ui_WallSeconds()
            for i, l in labels do
                l.bg.Left:Set(100 + math.mod(i * 37, 1600) + math.sin(t * 3 + i) * 20)
                l.bg.Top:Set(100 + math.mod(i * 53, 800) + math.cos(t * 3 + i) * 20)
            end
        end
    end
    ticker:SetNeedsFrameUpdate(true)

    -- 1. view:Project and UnProject
    local t0 = moho64ui_WallSeconds()
    for i = 1, 1000 do view:Project({ home[1] + math.mod(i, 50), home[2], home[3] + math.mod(i, 30) }) end
    local t1 = moho64ui_WallSeconds()
    for i = 1, 200 do UnProject(view, { math.mod(i * 7, 1900), math.mod(i * 13, 1000) }) end
    local t2 = moho64ui_WallSeconds()
    LOG(string.format("TEST bench view:Project %.1f us each, UnProject %.1f us each", (t1 - t0) * 1000, (t2 - t1) * 5000))
    -- (a Lua multiply-add loop, for scale)
    t0 = moho64ui_WallSeconds()
    local acc = 0
    for i = 1, 100000 do acc = acc + i * 0.5 - acc * 0.001 end
    t1 = moho64ui_WallSeconds()
    LOG(string.format("TEST bench a Lua loop step %.3f us", (t1 - t0) * 10))

    -- 2. 150 labels made
    layer = Group(view)
    LayoutHelpers.FillParent(layer, view)
    layer:DisableHitTest()
    local n0, mean0, max0 = measure(3)
    LOG(string.format("TEST bench nothing: %d frames, mean %.2f ms, max %.1f ms", n0, mean0, max0))
    t0 = moho64ui_WallSeconds()
    for i = 1, 150 do
        local bg = Bitmap(layer)
        bg:SetSolidColor('b4101410')
        bg:DisableHitTest()
        local text = UIUtil.CreateText(bg, tostring(i * 7), 12, UIUtil.bodyFont)
        text:SetColor('ffb4e65a')
        text:SetDropShadow(true)
        text:DisableHitTest()
        LayoutHelpers.AtCenterIn(text, bg)
        bg.Width:Set(function() return text.Width() + 8 end)
        bg.Height:Set(function() return text.Height() + 2 end)
        bg.Left:Set(100 + math.mod(i * 37, 1600))
        bg.Top:Set(100 + math.mod(i * 53, 800))
        bg.Right:Set(function() return bg.Left() + bg.Width() end)
        bg.Bottom:Set(function() return bg.Top() + bg.Height() end)
        labels[i] = { bg = bg, text = text }
    end
    t1 = moho64ui_WallSeconds()
    LOG(string.format("TEST bench 150 labels made in %.1f ms (%.0f us each)", (t1 - t0) * 1000, (t1 - t0) * 1000000 / 150))
    local n1, mean1, max1 = measure(3)
    LOG(string.format("TEST bench 150 labels standing: %d frames, mean %.2f ms, max %.1f ms", n1, mean1, max1))
    moving = true
    local n2, mean2, max2 = measure(3)
    moving = false
    LOG(string.format("TEST bench 150 labels moved every frame: %d frames, mean %.2f ms, max %.1f ms", n2, mean2, max2))
    -- 3. text changed every frame
    t0 = moho64ui_WallSeconds()
    for k = 1, 10 do for i, l in labels do l.text:SetText(tostring(i * k)) end end
    t1 = moho64ui_WallSeconds()
    LOG(string.format("TEST bench SetText %.1f us each", (t1 - t0) * 1000000 / 1500))
    -- 4. single-control labels (a Text alone, its shadow, no box)
    for _, l in labels do l.bg:Destroy() end
    labels = {}
    t0 = moho64ui_WallSeconds()
    for i = 1, 150 do
        local text = UIUtil.CreateText(layer, tostring(i * 7), 12, UIUtil.bodyFont)
        text:SetColor('ffb4e65a')
        text:SetDropShadow(true)
        text:DisableHitTest()
        text.Left:Set(100 + math.mod(i * 37, 1600))
        text.Top:Set(100 + math.mod(i * 53, 800))
        labels[i] = { bg = text, text = text }
    end
    t1 = moho64ui_WallSeconds()
    LOG(string.format("TEST bench 150 text-only labels made in %.1f ms", (t1 - t0) * 1000))
    local n3, mean3, max3 = measure(3)
    LOG(string.format("TEST bench 150 text-only labels standing: %d frames, mean %.2f ms, max %.1f ms", n3, mean3, max3))
    moving = true
    local n4, mean4, max4 = measure(3)
    moving = false
    LOG(string.format("TEST bench 150 text-only labels moved every frame: %d frames, mean %.2f ms, max %.1f ms", n4, mean4, max4))
    layer:Hide()
    local n5, mean5, max5 = measure(3)
    LOG(string.format("TEST bench labels hidden: %d frames, mean %.2f ms, max %.1f ms", n5, mean5, max5))
    -- 5. the view's own labels: 150 at places round the commander, the camera still, then panning every frame
    local okE, setter = pcall(function() return view.SetWorldLabels end)
    if okE and (type(setter) == 'cfunction' or type(setter) == 'function') then
        local list = {}
        for i = 1, 150 do
            list[i] = { home[1] - 60 + math.mod(i * 37, 120), home[2], home[3] - 35 + math.mod(i * 53, 70), tostring(i * 7) }
        end
        t0 = moho64ui_WallSeconds()
        local font = UIUtil.bodyFont
        if type(font) ~= 'string' then font = font() end
        LOG("TEST bench the body font: " .. tostring(font))
        view:SetWorldLabels(list, font, 12, 'ffb4e65a', 'b4101410')
        t1 = moho64ui_WallSeconds()
        LOG(string.format("TEST bench 150 view labels handed over in %.2f ms; %d drawn", (t1 - t0) * 1000, table.getn(view:WorldLabelsDrawn())))
        local n6, mean6, max6 = measure(3)
        LOG(string.format("TEST bench 150 view labels standing: %d frames, mean %.2f ms, max %.1f ms", n6, mean6, max6))
        panning = true
        local n7, mean7, max7 = measure(3)
        LOG(string.format("TEST bench 150 view labels, the camera panning: %d frames, mean %.2f ms, max %.1f ms", n7, mean7, max7))
        view:SetWorldLabels(nil)
        local n8, mean8, max8 = measure(3)
        panning = false
        LOG(string.format("TEST bench no labels, the camera panning: %d frames, mean %.2f ms, max %.1f ms", n8, mean8, max8))
    end
    LOG("TEST done: 0 failed")
    ExitApplication()
end)
