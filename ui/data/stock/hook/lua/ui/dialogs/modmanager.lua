-- [supcom-fork] (ours; TODO 366) A mod's description stays in its row of the Mod Manager. The game's list makes as many lines as
-- the text needs, whatever the height of the row (74 points, two lines), so a longer one ran over the rows below. Here
-- it has the lines that fit, the last one ending in "..."; with the mouse on such a row its tip shows the text whole.
-- This file is a hook: the program reads it after the game's own modmanager.lua as one chunk, so the game's list makes its
-- descriptions with the MultiLineText named here. Both modes, nothing else of the window changed.
local GameMultiLineText = MultiLineText
local cutRows = {}      -- { row, the whole text } of the window being made
local TipLength = 700   -- (a tip is 150 wide: a longer text would be taller than a small screen)

-- `text` without its end, `bytes` long at most, and no part of a letter left at the cut
local function Head(text, bytes)
    while bytes > 0 do
        local after = string.byte(text, bytes + 1)
        if not after or after < 128 or after >= 192 then break end
        bytes = bytes - 1
    end
    return string.gsub(string.sub(text, 1, bytes), '[%s%.,;:]+$', '') .. '...'
end

local function SetTextInRow(self, text)
    text = LOC(text or '')
    local first = self._text[1]
    local function Wide(t) return first:GetStringAdvance(t) end
    local lines = import('/lua/maui/text.lua').WrapText(text, self.Width(), Wide)
    local room = math.max(1, math.floor(self.Height() / first.Height()))
    local cut = table.getn(lines) > room
    self:Clear()
    self._numLines:Set(room)
    for i = 1, room do
        local line = lines[i] or ''
        if cut and i == room then
            local whole = line
            line = Head(whole, string.len(whole))
            local n = string.len(whole)
            while n > 0 and Wide(line) > self.Width() do
                n = n - 1
                line = Head(whole, n)
            end
        end
        self._text[i]:SetText(line)
    end
    if cut then table.insert(cutRows, { row = self.ReforgedRow, desc = self, text = text }) end
end

MultiLineText = function(parent, font, size, color)
    local t = GameMultiLineText(parent, font, size, color)
    t.ReforgedRow = parent
    t.SetText = SetTextInRow
    return t
end

local GameCreateDialog = CreateDialog
function CreateDialog(over, inLobby, exitBehavior, useCover, modStatus)
    cutRows = {}
    GameCreateDialog(over, inLobby, exitBehavior, useCover, modStatus)
    -- (after the game gave its rows their own tips: a row that says why it cannot be chosen keeps that one)
    for _, c in cutRows do
        if c.row.HandleEvent and not c.row.oldHandleEvent then
            local body = string.len(c.text) > TipLength and Head(c.text, TipLength) or c.text
            Tooltip.AddControlTooltip(c.row, { text = LOC(c.row.modInfo.name), body = body }, 0.4)
        end
    end
    ReforgedCutRows = cutRows   -- (for the tests)
    cutRows = {}
end
