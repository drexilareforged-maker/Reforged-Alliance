-- FA Remastered: "Report a Problem", a report by hand. This program's own (not a hook: the game has no such thing).
-- 2026-11-20, on the debugger's next step: "I'll let you decide what is the best as in most convenient and
-- gets us the best info". The automatic report covers a crash and a freeze (ui/user/report.cpp, AutoCrashReport); this
-- is for everything else a player sees go wrong while the game runs on: he presses the key (Ctrl-F1 at first), picks
-- "Report a Problem" in the game's menu or clicks the line on the main menu, types one line of what happened (or
-- nothing), and the report's zip is written onto the Desktop: this run's log with the last things done, the game's
-- record up to this moment (so the game can be played again to it), the settings, the machine. Nothing is sent
-- anywhere; a box says where the file is.
-- Made of the game's own controls: FAF's input dialog (uiutil.CreateInputDialog) and its QuickDialog; on the original
-- game's scripts, which have no input dialog, one of ours (InputDialog below: the in-game panels' frame, a line, Ok and
-- Cancel; 2026-12-08, before which the question failed there).
local UIUtil = import("/lua/ui/uiutil.lua")

-- How things stand, for the tests: open (the question is up); last (the zip written last, or false); why (why none
-- was written); count (reports written by hand in this run); note (the note as it went into the report).
State = { open = false, last = false, why = false, count = 0, note = false }
-- The dialogs by name (ask, told), for the tests.
Controls = {}

local function FileName(path)
    local name = string.gsub(path, "^.*[/\\]", "")
    return name
end
local function Folder(path)
    local _, _, folder = string.find(path, "^(.*)[/\\][^/\\]*$")
    return folder or ""
end

-- The key the report's question is bound to now, as the game names keys ("Ctrl + F1"), or nil with none bound.
function KeyText()
    local KeyMapper = import("/lua/keymap/keymapper.lua")
    local key = KeyMapper.GetKeyLookup()['remaster_report_ask']
    if not key then return nil end
    local names = import("/lua/keymap/properkeynames.lua").properKeyNames
    local parts, rest = {}, key
    while true do
        local dash = string.find(rest, "-", 2, true)
        local token = dash and string.sub(rest, 1, dash - 1) or rest
        table.insert(parts, names[token] and LOC(names[token]) or token)
        if not dash then break end
        rest = string.sub(rest, dash + 1)
    end
    return table.concat(parts, " + ")
end

-- The report written onto the Desktop with `note`, and a box that says where it is (or why there is none). `asked`
-- is the game's time in seconds when the question came up (nil outside a game): the player saw the problem then, and
-- typed after; it goes into the note, so that whoever reads the report knows where in the game's record to look.
function Write(note, asked)
    note = note or ""
    if asked then
        local s = math.floor(asked)
        note = note .. (note ~= "" and " " or "") .. string.format("[asked at game time %d:%02d]", math.floor(s / 60), math.mod(s, 60))
    end
    State.note = note
    LOG("moho64ui: the player's note: " .. note)
    local file, why = moho64ui_Report(note, true)
    State.last, State.why = file or false, why or false
    local text
    if file then
        State.count = State.count + 1
        -- (the Desktop said as such; any other folder as it is: the reports folder where the system names no Desktop)
        local folder = Folder(file)
        local where = string.find(string.lower(folder), "[/\\]desktop$") and "The report is on your Desktop:\n" .. FileName(file)
            or "The report is written:\n" .. FileName(file) .. "\nin " .. folder
        if rawget(_G, 'moho64ui_SendsReports') and moho64ui_SendsReports() then  -- (the Linux test version, with the player's yes)
            text = "Thank you. Your note and this run's log are sent to the Reforged team when you close the game.\n\n" .. where ..
                "\n\nYou only need to send this file if we ask for it: it also holds this game's recording."
        else
            text = where ..
                "\n\nSend this file to us. It holds this game's log and recording, your settings and a description of your PC. Nothing was sent anywhere."
        end
    else
        text = "The report could not be written:\n" .. tostring(why)
    end
    LOG("moho64ui: a report by hand: " .. tostring(file or ("none (" .. tostring(why) .. ")")))
    if Controls.told and not IsDestroyed(Controls.told) then Controls.told:Destroy() end
    Controls.told = UIUtil.QuickDialog(GetFrame(0), text, "<LOC _Ok>Ok", nil, nil, nil, nil, nil, true,
        { worldCover = false, enterButton = 1, escapeButton = 1 })
    return file
end

-- One line asked for, as FAF's CreateInputDialog does it (what Ask uses of it): `parent`, the question, and
-- `onDone(self, text)` when Enter or Ok gives the line. The answer has inputBox (the line's Edit), OnEscapePressed (what
-- Escape, Cancel or a click beside it call: the dialog goes, nothing given) and OnClosed (called as it goes, given or
-- not).
local function InputDialog(parent, question, onDone)
    local LayoutHelpers = import("/lua/maui/layouthelpers.lua")
    local Group = import("/lua/maui/group.lua").Group
    local Bitmap = import("/lua/maui/bitmap.lua").Bitmap
    local Edit = import("/lua/maui/edit.lua").Edit
    local S = LayoutHelpers.ScaleNumber or function(n) return n end
    -- (a clear cover over the screen: a click beside the dialog cancels it)
    local cover = Bitmap(parent)
    cover:SetSolidColor('66000000')
    LayoutHelpers.FillParent(cover, parent)
    cover.Depth:Set(parent:GetTopmostDepth() + 10)  -- (once: the cover is among what is topmost after)
    local dialog = Group(cover)
    LayoutHelpers.SetDimensions(dialog, S(460), S(104))  -- (the question, the line, the buttons: fixed, it is centred)
    LayoutHelpers.AtCenterIn(dialog, parent)  -- (not the cover: a plain colour's own Width is its texture's, a pixel)
    dialog.Depth:Set(function() return cover.Depth() + 2 end)
    import("/moho64ui/lua/ninepatch.lua").PanelFrame(dialog, 12)
    -- (a click on the dialog is not a click beside it: a clear face over it takes it)
    local face = Bitmap(dialog)
    face:SetSolidColor('00000000')
    face.Left:Set(function() return dialog.Left() - S(22) end)
    face.Right:Set(function() return dialog.Right() + S(22) end)
    face.Top:Set(function() return dialog.Top() - S(22) end)
    face.Bottom:Set(function() return dialog.Bottom() + S(22) end)
    face.Depth:Set(function() return dialog.Depth() end)
    face.HandleEvent = function(self, event) return true end
    local title = UIUtil.CreateText(dialog, question, 16, UIUtil.titleFont)
    LayoutHelpers.AtLeftTopIn(title, dialog, 0, 0)
    local field = Bitmap(dialog)
    field:SetSolidColor('FF18242C')
    field:DisableHitTest()
    field.Left:Set(dialog.Left)
    field.Right:Set(dialog.Right)
    field.Top:Set(function() return title.Bottom() + S(8) end)
    field.Height:Set(S(24))
    local edit = Edit(dialog)
    edit.Left:Set(function() return field.Left() + S(4) end)
    edit.Right:Set(function() return field.Right() - S(4) end)
    edit.Top:Set(function() return field.Top() + S(3) end)
    edit.Height:Set(S(18))
    edit.Depth:Set(function() return field.Depth() + 1 end)
    UIUtil.SetupEditStd(edit, UIUtil.fontColor, 'FF18242C', UIUtil.highlightColor, '880085EF', UIUtil.bodyFont, 14, 300)
    dialog.inputBox = edit
    local closed = false
    local function close()
        if closed then return end
        closed = true
        if dialog.OnClosed then dialog:OnClosed() end
        cover:Destroy()
    end
    local function give()
        local text = edit:GetText() or ""
        close()
        onDone(dialog, text)
    end
    dialog.OnEscapePressed = function() close() end
    edit.OnEnterPressed = function(self, text)
        give()
        return true
    end
    edit.OnEscPressed = function(self, text)
        dialog.OnEscapePressed()
        return true
    end
    local ok = UIUtil.CreateButtonStd(dialog, '/scx_menu/small-btn/small', "<LOC _Ok>Ok", 14, 2)
    local cancel = UIUtil.CreateButtonStd(dialog, '/scx_menu/small-btn/small', "<LOC _Cancel>Cancel", 14, 2)
    ok.Top:Set(function() return field.Bottom() + S(8) end)
    cancel.Top:Set(ok.Top)
    ok.Right:Set(function() return dialog.Left() + dialog.Width() / 2 - S(6) end)
    cancel.Left:Set(function() return dialog.Left() + dialog.Width() / 2 + S(6) end)
    ok.OnClick = function(self) give() end
    cancel.OnClick = function(self) dialog.OnEscapePressed() end
    cover.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' then dialog.OnEscapePressed() end
        return true
    end
    -- (the box for the tests: destroyed with the cover)
    dialog.cover = cover
    edit:AcquireFocus()
    return dialog
end

-- The question: one line for what happened. Enter or Ok writes the report; Escape, Cancel or a click beside it
-- writes none. A second call while it is up does nothing.
function Ask()
    if State.open and Controls.ask and not IsDestroyed(Controls.ask) then return Controls.ask end
    State.open = true
    local asked = rawget(_G, 'SessionIsActive') and SessionIsActive() and GetGameTimeSeconds() or nil
    local make = rawget(UIUtil, 'CreateInputDialog') or InputDialog
    local dialog = make(GetFrame(0), "Report a Problem: what happened?", function(self, text)
        State.open = false
        Write(text, asked)
    end)
    Controls.ask = dialog
    -- (the line as the game's own text lines look: its body font on a field that shows, 300 characters at most)
    if dialog.inputBox then
        UIUtil.SetupEditStd(dialog.inputBox, UIUtil.fontColor, 'FF18242C', UIUtil.highlightColor, '880085EF', UIUtil.bodyFont, 14, 300)
    end
    -- (the game's popup takes its escape handler off the stack twice when Escape closes it, once in the handler and
    -- once in OnClosed: here once, so that a handler under it, the game's own, stays)
    local escaped = false
    local cancel = dialog.OnEscapePressed
    dialog.OnEscapePressed = function(self)
        escaped = true
        cancel()
    end
    dialog.OnClosed = function(self)
        State.open = false
        local Esc = import("/lua/ui/dialogs/eschandler.lua")
        if not escaped and rawget(Esc, 'PopEscapeHandler') then Esc.PopEscapeHandler() end  -- (FAF's stack only)
    end
    -- (Escape while the line has the keyboard goes to the line, not to the escape handlers: it cancels here)
    if dialog.inputBox then
        dialog.inputBox.OnEscPressed = function(self, text)
            cancel()
            return true
        end
    end
    return dialog
end
