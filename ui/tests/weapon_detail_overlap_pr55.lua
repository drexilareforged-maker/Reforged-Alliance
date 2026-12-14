-- (TEST ONLY, builder uifix, PR-55) the weapon detail box over the build menu's tooltip, shown for one unit after the other as the
-- build menu does (unitviewDetail.Show): no old line left, every line inside the box, the box above the tooltip's own panel and
-- on the screen. Pictures with /u6_pictures.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function picture(name)
    if not pictures or not moho64ui_GameMomentsCaptureForTests then return end
    WaitSeconds(1) moho64ui_GameMomentsCaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.5)
end
ForkThread(function()
    WaitSeconds(6)
    local detail = import('/lua/ui/game/unitviewDetail.lua')
    local wd = import('/moho64ui/reforged/weapondetail.lua')
    local cdr = GetArmyAvatars()[1]
    local tag = (GetCommandLineArg("/wd_tag", 1) or {"x"})[1]
    for _, id in { 'uel0201', 'uas0401', 'uel0401', 'uel0201', 'xsl0402', 'uab1102', 'ual0401', 'uel0201' } do
        detail.Show(__blueprints[id], cdr, id)
        WaitSeconds(0.5)
        local box = wd.GetBox and wd.GetBox()
        local view = detail.View
        if not box then failed = failed + 1 LOG("TEST FAIL " .. id .. ": no box") else
            local n, tops, bad = 0, {}, 0
            local texts = wd.GetTexts()
            for i = 1, table.getn(texts) do
                local t = texts[i]
                if not t:IsHidden() then
                    n = n + 1
                    local top = t.Top()
                    if tops[top] then bad = bad + 1 end
                    tops[top] = true
                    if top < box.Top() - 1 or t.Bottom() > box.Bottom() + 1 then bad = bad + 1 end
                end
            end
            check(id .. ": visible lines = lines told (" .. table.getn(wd.State.lines) .. ")", n, table.getn(wd.State.lines))
            check(id .. ": no line over another or outside the box", bad, 0)
            check(id .. ": box above the panel (box bottom " .. box.Bottom() .. ", panel top " .. view.Top() .. ")", box.Bottom() <= view.Top(), true)
            check(id .. ": box on the screen (top " .. box.Top() .. ")", box.Top() >= 0, true)
            LOG("TEST note " .. id .. " lines " .. n .. " box " .. box.Left() .. "," .. box.Top() .. "," .. box.Right() .. "," .. box.Bottom() .. " view " .. view.Left() .. "," .. view.Top() .. "," .. view.Right() .. "," .. view.Bottom())
        end
        picture(tag .. "_" .. id)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
