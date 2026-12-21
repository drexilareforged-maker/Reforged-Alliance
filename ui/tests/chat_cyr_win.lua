-- (TEST ONLY, fix-ui, sheet No. 113) Non-English text in the in-game chat. A driver (ui/tests/winkeys.ps1) sends REAL window messages
-- (WM_KEYDOWN + WM_CHAR with the UTF-16 code + WM_KEYUP) to the game's window when this script logs "TEST sync <name>"; the script
-- checks what the chat's edit line holds, sends it with Enter (also a window message) and checks the chat's history. Paste: the
-- driver puts a Russian line on the clipboard (the text is put back), this script sends Ctrl+V.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got [" .. tostring(got) .. "], want [" .. tostring(want) .. "]") end
end
local function Frames(n) for i = 1, n do WaitFrames(1) end end
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function shot(name)
    if pictures and moho64ui_CaptureForTests then WaitSeconds(1) moho64ui_CaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.5) end
end
local RU = "Привет, мир! Это тест: ЁёЪъЫы 123"
local PL = "Zażółć gęślą jaźń"
local MIX = "αβγ äöüß При"
local CLIP = "Вставка из буфера: тест Жж"
ForkThread(function()
    WaitSeconds(6)
    local chat = import('/lua/ui/game/chat.lua')
    local function Has(text)
        local ok, h = pcall(chat.ReforgedHistory)
        for _, e in (ok and h) or {} do if e.text == text then return true end end
        return false
    end
    moho64ui_Key(13)
    Frames(3)
    local edit = chat.GUI.chatEdit.edit
    check("the chat line is open", chat.GUI.bg and not chat.GUI.bg:IsHidden() and true or false, true)
    -- wait for the driver's typing to settle (the text stops changing for 2 s), at most 40 s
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
    local function round(name, want)
        edit:SetText('')
        Frames(2)
        LOG("TEST sync " .. name .. "1")
        local got = settle()
        check(name .. ": the line holds what was typed", got, want)
        check(name .. ": the caret is at its end", edit:GetCaretPosition(), STR_Utf8Len(want))
        LOG("TEST sync enter" .. name)
        WaitSeconds(3)
        check(name .. ": Enter sent it, the line is empty again", edit:GetText(), '')
        check(name .. ": the chat's history has it intact", Has(want), true)
        return got
    end
    round('ru', RU)
    shot('ru_chat')
    round('pl', PL)
    round('mix', MIX)
    -- AltGr (Ctrl and Alt held, as Windows reports it) and the typed character itself: not a key of the key table
    edit:SetText('')
    moho64ui_Key(64, 'Ctrl Alt', 'char')     -- @ (German AltGr+Q)
    moho64ui_Key(1088, '', 'char')           -- Cyrillic er
    moho64ui_Key(261, 'Ctrl Alt', 'char')    -- Polish a with ogonek (AltGr+a)
    moho64ui_Key(324, '', 'char')            -- n with acute: the code of the Insert key in the key table
    moho64ui_Key(347, '', 'char')            -- s with acute: the code of F6
    Frames(3)
    check("AltGr characters and letters with the codes of keys are typed", edit:GetText(), "@рąńś")
    -- a real Ctrl+letter is no text: Ctrl+A (1) typed does not insert, nor does Ctrl alone with a printable code
    moho64ui_Key(1, 'Ctrl', 'char')
    moho64ui_Key(32, 'Ctrl', 'char')
    Frames(2)
    check("Ctrl+A and Ctrl+Space insert nothing", edit:GetText(), "@рąńś")
    -- the old path: a synthetic key code above 300 without the text flag is still a key without a character (End moves the caret)
    moho64ui_Key(315)
    Frames(2)
    check("Home moves the caret to the start (315 is a key, not text)", edit:GetCaretPosition(), 0)
    moho64ui_Key(314)
    Frames(2)
    check("End moves it back to the end (314 is a key, not text)", edit:GetCaretPosition(), 5)
    -- paste
    edit:SetText('')
    Frames(2)
    -- (only when the run says the driver sets the clipboard: /paste_ok on the command line; the own clipboard is never pasted)
    if (GetCommandLineArg("/paste_ok", 1) or {})[1] == '1' then
        LOG("TEST sync clip")
        WaitSeconds(4)
        moho64ui_Key(22, 'Ctrl')
        Frames(3)
        check("Ctrl+V pastes the Russian line from the clipboard", edit:GetText(), CLIP)
        LOG("TEST sync unclip")
        WaitSeconds(1.5)
        shot('paste')
    else
        LOG("TEST note: no paste test in this run")
    end
    edit:SetText('')
    LOG("TEST done: " .. failed .. " failed")
    LOG("TEST sync end")
end)
