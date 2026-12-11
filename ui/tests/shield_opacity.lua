-- [shieldlook] Shield Opacity (ours, 2026-12-11; a player's report on ui-57: the shields hid too much of what is under
-- them): the Video tab's slider (ui/data/stock/hook/lua/options/options.lua), the console's remaster_shield_opacity
-- (ui/user/keymap.cpp) and the program's look (moho64ui_Looks().shieldOpacity, handed to the renderer each frame). In a
-- game (--game-lua), in either mode (the row is in both: it is only seen). Every check logs "TEST ok ..." or
-- "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

ForkThread(function()
    WaitSeconds(2)
    local O = import('/lua/options/options.lua')
    local row, header, rowAt, headerAt = nil, nil, nil, nil
    for i, item in O.options.video.items do
        if item.key == 'remaster_shield_opacity' then row, rowAt = item, i end
        if item.type == 'header' and item.title == "FA Remastered" and not headerAt then headerAt = i end
    end
    check("the Video tab has Shield Opacity", row ~= nil, true)
    if not row then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("among the game's own rows, before our header", rowAt < (headerAt or 0), true)
    check("a slider of 0..150 in steps of 5, 100 unless chosen",
        row.type .. " " .. row.custom.min .. " " .. row.custom.max .. " " .. row.custom.inc .. " " .. row.default, "slider 0 150 5 100")
    local L = moho64ui_Looks and moho64ui_Looks()
    check("the program starts at 1 (the look's own)", L and L.shieldOpacity, 1)
    row.set('remaster_shield_opacity', 40, false)
    check("40 in the menu reaches the program as 0.4", string.format("%.2f", moho64ui_Looks().shieldOpacity), "0.40")
    row.set('remaster_shield_opacity', 150, false)
    check("150 as 1.5", moho64ui_Looks().shieldOpacity, 1.5)
    row.set('remaster_shield_opacity', 0, false)
    check("0 as 0", moho64ui_Looks().shieldOpacity, 0)
    ConExecute("remaster_shield_opacity 7")
    check("the console's remaster_shield_opacity stays inside 0..1.5 (7)", moho64ui_Looks().shieldOpacity, 1.5)
    ConExecute("remaster_shield_opacity -2")
    check("and (-2)", moho64ui_Looks().shieldOpacity, 0)
    ConExecute("remaster_shield_opacity 0.6")
    ConExecute("remaster_shield_opacity")
    check("the bare name keeps the amount", string.format("%.2f", moho64ui_Looks().shieldOpacity), "0.60")
    row.update(nil, 25)
    check("dragging the slider shows it at once (25)", string.format("%.2f", moho64ui_Looks().shieldOpacity), "0.25")
    row.set('remaster_shield_opacity', 100, false)
    check("back at 100: the look's own", moho64ui_Looks().shieldOpacity, 1)
    local none = true
    for level = 0, 4 do
        local values = O.RemasterPresetValues and O.RemasterPresetValues(level)
        if values and values.remaster_shield_opacity ~= nil then none = false end
    end
    check("no Remastered Preset level sets it", none, true)
    local names = {}
    for _, n in ConTextMatches("remaster_shield") or {} do table.insert(names, string.lower(n)) end
    check("the console knows it", table.concat(names, " "), "remaster_shield_bend remaster_shield_opacity")
    local ok, tips = pcall(import, '/lua/ui/help/tooltips.lua')
    local tip = ok and tips and tips.Tooltips and tips.Tooltips['options_remaster_shield_opacity']
    check("its tip is in the game's tooltip table", tip and tip.title, "Shield Opacity")
    if O.RemasterPreviewed then O.RemasterPreviewed['remaster_shield_opacity'] = nil end
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(0.5)
    ExitApplication()
end)
