-- Reforged (2026-12-08): a tooltip from a title and a line given in place (this file is a hook: the program reads it
-- after the game's /lua/ui/game/tooltip.lua, which stays as it is). Our own panels' buttons (/moho64ui/lua: the
-- replay timeline's close button, the follow camera's) say what they do without an entry in the game's tooltip
-- table; the game's AddControlTooltip takes such a pair as a table already.
if not rawget(getfenv(1), 'AddControlTooltipManual') then
    function AddControlTooltipManual(control, title, body, delay)
        return AddControlTooltip(control, { text = title, body = body }, delay)
    end
end

-- ([ui-58] 2026-12-11, a player's report: "'E' is labeled for reclaim, but it doesn't actually work") A tooltip's
-- key ("Reclaim (E)") is the key that gives that action now: the game's file reads its keys from the game's default
-- key map (its `Keymapping`, read once), whatever the hotkey preset and the player's own keys, and takes the first
-- key it meets there. Each tooltip now gets a map of one key per action, the shortest that gives it for the
-- selection now (/moho64ui/reforged/hotkeys.lua OrderKey, as the order buttons' labels show it); an action no key
-- gives shows no key. The game's map stays as the fallback, should that fail.
do
    local GameKeymapping = Keymapping
    local function KeysNow()
        local map = import('/lua/keymap/keymapper.lua').GetCurrentKeyMap() or {}
        local best = {}  -- action -> its key (the shortest, then the first by name: OrderKey's choice)
        for key, action in map do
            local b = best[action]
            if type(action) == 'string' and (not b or string.len(key) < string.len(b) or (string.len(key) == string.len(b) and key < b)) then
                best[action] = key
            end
        end
        local out = {}
        for action, key in best do out[key] = action end
        return out
    end
    local CreateMouseoverDisplayBeforeKeys = CreateMouseoverDisplay
    function CreateMouseoverDisplay(parent, ID, delay, extendedBool, hotkeyID)
        local ok, map = pcall(KeysNow)
        if ok and type(map) == 'table' then Keymapping = map else Keymapping = GameKeymapping end
        return CreateMouseoverDisplayBeforeKeys(parent, ID, delay, extendedBool, hotkeyID)
    end

    -- (for the tests) the title of the tooltip shown now, or nil
    function ReforgedTooltipTitle()
        if not mouseoverDisplay then return nil end
        if mouseoverDisplay.title then return mouseoverDisplay.title:GetText() end
        local ok, text = pcall(function() return mouseoverDisplay:GetText() end)
        return ok and text or nil
    end
end
