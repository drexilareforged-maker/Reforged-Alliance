-- [PR-57] (uifix, 2026-12-13) A character typed in another script (Cyrillic and the rest: UTF-16 codes above 300 that the program's
-- key table does not know) reaches an edit box as OnNonTextKeyPressed(code), as in the original game, whose own handler drops
-- it: nothing could be typed in Russian, in a marker's name, a chat line or anywhere else without a handler of its own. This
-- file is a hook: the program reads it after the game's /lua/maui/edit.lua, in the same chunk. Here the box's own handler
-- puts such a character into the text as UTF-8, at the caret (a box that has its own handler is not touched; the chat's and
-- the others' call this one for the keys they do not take). A key the program's table knows arrives as its Windows code (below
-- 300) and is not a character.
do
    local NonTextBefore = Edit.OnNonTextKeyPressed

    local function Utf8(code)
        if code < 128 then return string.char(code) end
        if code < 2048 then return string.char(192 + math.floor(code / 64), 128 + math.mod(code, 64)) end
        return string.char(224 + math.floor(code / 4096), 128 + math.mod(math.floor(code / 64), 64), 128 + math.mod(code, 64))
    end

    -- the byte offset after the first `count` characters of s
    local function After(s, count)
        local at, n = 0, string.len(s)
        while count > 0 and at < n do
            at = at + 1
            while at < n and string.byte(s, at + 1) >= 128 and string.byte(s, at + 1) < 192 do at = at + 1 end
            count = count - 1
        end
        return at
    end

    local function Chars(s)
        local n = 0
        for i = 1, string.len(s) do
            local b = string.byte(s, i)
            if b < 128 or b >= 192 then n = n + 1 end
        end
        return n
    end

    Edit.OnNonTextKeyPressed = function(self, keycode, event)
        if type(keycode) == 'number' and keycode > 300 and keycode < 65536 and not (event and event.Modifiers and (event.Modifiers.Ctrl or event.Modifiers.Alt)) then
            local text = self:GetText() or ''
            local max = self:GetMaxChars()
            if not max or max <= 0 or Chars(text) < max then
                local caret = self:GetCaretPosition()
                local at = After(text, caret)
                self:SetText(string.sub(text, 1, at) .. Utf8(keycode) .. string.sub(text, at + 1))
                self:SetCaretPosition(caret + 1)
            end
            return
        end
        if NonTextBefore then return NonTextBefore(self, keycode, event) end
    end
end
