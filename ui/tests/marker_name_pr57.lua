-- (TEST ONLY, builder uifix, PR-57) the marker's name box: Cyrillic typed (key codes as the window's characters), kept as UTF-8, handed on.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local Edit = import('/lua/maui/edit.lua').Edit
local edits = {}
local oldInit = Edit.__init
Edit.__init = function(self, parent, debugname)
    oldInit(self, parent, debugname)
    table.insert(edits, self)
end
ForkThread(function()
    WaitSeconds(6)
    local Ping = import('/lua/ui/game/ping.lua')
    local got
    Ping.NamePing(function(name) got = name end, '')
    WaitSeconds(1)
    for _, c in { 1055, 1088, 1080, 1074, 1077, 1090, 32, 49 } do moho64ui_Key(c) WaitSeconds(0.1) end
    WaitSeconds(0.5)
    local e = edits[table.getn(edits)]
    check("the box holds the Russian word as UTF-8", e and e:GetText(), "Привет 1")
    check("the caret is after it (8 characters)", e and e:GetCaretPosition(), 8)
    moho64ui_Key(13) WaitSeconds(1)
    check("the name handed on is the same bytes", got, "Привет 1")
    LOG("TEST done: " .. failed .. " failed")
end)
