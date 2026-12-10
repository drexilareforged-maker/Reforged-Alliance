-- [lan] (ours, 2026-12-10, game ui-54) The LAN screen that could not open, told to the player. This program's own
-- (not a hook). A player's report: hosting a LAN game showed the main menu for a second, then only the menu's
-- background, and nothing said why. The LAN screen (the original's /lua/ui/lobby/gameselect.lua) is opened by the
-- main menu's Multiplayer > LAN and by the launcher's LAN page (--open lan, --join); when its scripts do not load
-- or the screen cannot be made, the main menu's hook and the screen's hook bring the menu back and call Failed: a
-- line in the log ("SupCom 64: the LAN screen could not open: ...") and a box with the reason and what to try.
-- What was told, for the tests: State.count (boxes shown), State.why (the last reason), State.dialog (the box).
local UIUtil = import('/lua/ui/uiutil.lua')

State = { count = 0, why = false, dialog = false }

-- the first line of an error (its file's name stays: a map's or a mod's tells the player which), at most 140 letters:
-- the game's box is narrow and grows downwards only, so a longer text put its Ok button below the screen's edge
local function Short(why)
    local text = tostring(why or "")
    local nl = string.find(text, "\n", 1, true)
    if nl then text = string.sub(text, 1, nl - 1) end
    if string.len(text) > 140 then text = string.sub(text, 1, 140) .. "..." end
    return text
end

-- A box of ours with one OK (this LAN screen's, the lobby's version check, the port in use, the menu's Matchmaking): the
-- game's own dialog over its dark cover (worldCover, as the original's first-start question has it). The original's
-- info box has no cover, and the menu's buttons, fading in behind it, showed through its see-through middle.
-- onOk: called on OK (or Esc) after the box goes; parent: the screen it belongs to (GetFrame(0) when nil).
function Box(parent, text, onOk)
    return UIUtil.QuickDialog(parent or GetFrame(0), text, "<LOC _OK>OK", onOk, nil, nil, nil, nil, true,
        { worldCover = true, enterButton = 1, escapeButton = 1 })
end

function Failed(why)
    State.count = State.count + 1
    State.why = tostring(why)
    WARN("SupCom 64: the LAN screen could not open: " .. tostring(why))
    -- (short: see Short; the main menu's own Report a Problem line stays in sight for the details)
    local text = "The LAN screen could not open:\n\n" .. Short(why) .. "\n\n" ..
        "If that names a map or mod you added yourself, move it out and try again."
    local ok, dialog = pcall(Box, GetFrame(0), text)
    if ok then
        State.dialog = dialog
    else
        WARN("SupCom 64: the LAN screen's message could not be shown: " .. tostring(dialog))
    end
end
