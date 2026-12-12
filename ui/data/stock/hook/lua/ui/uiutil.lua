-- [supcom-fork] ([ui-58 follow-up] 2026-12-11) The input-modal dialogs that hear Escape themselves (MakeInputModal
-- with an Escape function: the Options' Cancel, a question's No, the mod manager's and the replay list's Cancel),
-- newest last, for uimain.lua's EscapeHandler (our hook there). This file is a hook: the program reads it after the
-- game's /lua/ui/uiutil.lua, which stays as it is.
local MakeInputModalBeforeReforged = MakeInputModal
local reforgedEscapeModals = {}

function MakeInputModal(control, onEnterFunc, onEscFunc)
    MakeInputModalBeforeReforged(control, onEnterFunc, onEscFunc)
    if control and onEscFunc then table.insert(reforgedEscapeModals, control) end
end

-- the newest such dialog still up, or nil
function ReforgedEscapeModalUp()
    for i = table.getn(reforgedEscapeModals), 1, -1 do
        local c = reforgedEscapeModals[i]
        if c and not IsDestroyed(c) then return c end
        table.remove(reforgedEscapeModals, i)
    end
    return nil
end
