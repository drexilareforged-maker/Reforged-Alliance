-- TODO 261: the photo mode's file types. The same view (the game paused) as a PNG and as a JPEG, at 4 times the view's
-- size; the longest frame while each is saved; the choice kept in the preferences. The files stay in the run's
-- screenshots folder, for another program to read and compare. On a program without the choice only the PNG is made.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) return end
    failed = failed + 1
    LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
end
local Panel = import("/moho64ui/lua/photomode.lua")

local function photo(what)
    local c = Panel.Controls
    c.size:SetItem(4)
    c.size:OnClick(4)
    c.take:OnClick()
    check(what .. ": being made", moho64ui_PhotoMode().taking, true)
    while moho64ui_PhotoMode().taking do WaitFrames(1) end
    local from, last, longest, frames = GetSystemTimeSeconds(), GetSystemTimeSeconds(), 0, 0
    while moho64ui_PhotoMode().saving do
        WaitFrames(1)
        local now = GetSystemTimeSeconds()
        longest, last, frames = math.max(longest, now - last), now, frames + 1
    end
    local s = moho64ui_PhotoMode()
    LOG(string.format("TEST note: %s: saved in %.2f s over %d frames, the longest %.0f ms: %s (%s)", what, last - from, frames, longest * 1000, s.photo, s.note))
    return s.photo
end

ForkThread(function()
    WaitSeconds(8)
    ConExecute("remaster_photo_mode on")
    WaitSeconds(2)
    local first = photo("PNG")
    check("PNG at first", string.find(first, "%.png$") ~= nil, true)
    local info = moho64ui_PngInfo(first)
    if info then LOG(string.format("TEST note: %dx%d, %d bytes, %.2f a pixel", info.width, info.height, info.bytes, info.bytes / (info.width * info.height))) end
    local file = Panel.Controls.file
    if not file then
        LOG("TEST note: this program has no choice of the file")
    else
        check("PNG smaller than its pixels", info.bytes < info.width * info.height * 3, true)
        file:SetItem(2)
        file:OnClick(2)
        check("JPEG chosen", moho64ui_PhotoMode().file, "jpg")
        check("a JPEG", string.find(photo("JPEG"), "%.jpg$") ~= nil, true)
        -- kept: the host forgets it (as a new start does), the panel opened again brings it back
        ConExecute("remaster_photo_mode off")
        moho64ui_PhotoModeSet({ file = "png" })
        WaitSeconds(1)
        ConExecute("remaster_photo_mode on")
        check("the choice is kept", moho64ui_PhotoMode().file .. GetPreference("reforged_photo_file"), "jpgjpg")
        -- a Russian game's words for it
        local ru = import("/moho64ui/reforged/locru.lua")
        for _, text in { "File Type", "PNG (exact)", "JPEG (small file)" } do check("Russian for " .. text, ru.Text(text) ~= nil, true) end
    end
    WaitSeconds(1)
    -- the panel as it looks, in English and in Russian, as pictures beside the photos
    local folder = string.gsub(first, "[^/]*$", "")
    moho64ui_InterfacePng(folder .. "panel_en.png")
    if file then
        local ru = import("/moho64ui/reforged/locru.lua")
        ru.Config.language = "ru"
        ru.Install({ valueTags = true })
        ConExecute("remaster_photo_mode off")
        WaitSeconds(0.5)
        ConExecute("remaster_photo_mode on")
        WaitSeconds(0.5)
        moho64ui_InterfacePng(folder .. "panel_ru.png")
    end
    LOG("TEST done: " .. failed .. " failed")
end)
