-- (TEST ONLY, fix-ui, sheet No. 113) Non-English text in the LOBBY chat (single-player skirmish lobby): real window messages from ui/tests/winkeys.ps1.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got [" .. tostring(got) .. "], want [" .. tostring(want) .. "]") end
end
local function upvalue(fn, name)
    for i = 1, 200 do
        local n, v = debug.getupvalue(fn, i)
        if not n then break end
        if n == name then return v end
    end
end
local function findControl(test, x0, y0, x1, y1)
    for y = y0, y1, 8 do
        for x = x0, x1, 8 do
            local c = moho64ui_ControlAt(x, y)
            while c do
                if test(c) then return c end
                c = c:GetParent()
            end
        end
    end
end
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function shot(name)
    if pictures and moho64ui_CaptureForTests then WaitSeconds(1) moho64ui_CaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.5) end
end
local RU = "Привет, мир! Это тест: ЁёЪъЫы 123"
local PL = "Zażółć gęślą jaźń"
ForkThread(function()
    WaitFrames(3)
    local lobby = import('/lua/ui/lobby/lobby.lua')
    lobby.CreateLobby('None', 0, 'Tester', nil, nil, GetFrame(0), function() end)
    lobby.HostGame("Tester's Skirmish", '/maps/SCMP_009/SCMP_009_scenario.lua', true)
    WaitFrames(30)
    local GUI
    for _, name in { 'SetRuleTitleText', 'CreateLobby', 'HostGame', 'GetGameSettings', 'UpdateGame', 'SetGameOption' } do
        if type(rawget(lobby, name)) == 'function' then GUI = GUI or upvalue(lobby[name], 'GUI') end
    end
    check("the lobby is up", type(GUI) == 'table' and GUI.chatEdit ~= nil, true)
    local okc, changelog = pcall(import, '/lua/ui/lobby/changelog/changelogdialog.lua')
    if okc and changelog.IsOpen() then changelog.CloseChangelogDialog() WaitFrames(3) end
    WaitSeconds(2)
    check("the chat line has the keyboard focus", GUI.chatEdit:GetCurrentFocusControl() == GUI.chatEdit, true)
    local edit = GUI.chatEdit
    local function settle()
        local last, since = nil, 0
        for i = 1, 160 do
            WaitSeconds(0.25)
            local t = edit:GetText()
            if t ~= last then last, since = t, 0 else since = since + 0.25 end
            if last ~= '' and since >= 2 then break end
        end
        return edit:GetText()
    end
    local function round(name, want, probe)
        LOG("TEST sync " .. name .. "1")
        check(name .. ": the lobby chat line holds what was typed", settle(), want)
        LOG("TEST sync enter" .. name)
        WaitSeconds(3)
        check(name .. ": Enter empties the line", edit:GetText(), '')
        -- the lobby's chat is a list of text lines: the line as it shows it
        local found, all = false, ''
        for i = 0, GUI.chatDisplay:GetItemCount() - 1 do
            local it = GUI.chatDisplay:GetItem(i)
            all = all .. '[' .. tostring(it) .. ']'
            if type(it) == 'string' and string.find(it, probe, 1, true) then found = it end
        end
        LOG("TEST note: " .. name .. ": the lobby's chat holds " .. all)
        check(name .. ": the lobby shows the line intact in its chat", found ~= false, true)
    end
    round('ru', RU, 'Привет, мир!')
    shot('lobby_ru')
    round('pl', PL, 'Zażółć gęślą jaźń')
    LOG("TEST done: " .. failed .. " failed")
    LOG("TEST sync end")
end)
