-- Reforged (2026-12-08): a tooltip from a title and a line given in place (this file is a hook: the program reads it
-- after the game's /lua/ui/game/tooltip.lua, which stays as it is). Our own panels' buttons (/moho64ui/lua: the
-- replay timeline's close button, the follow camera's) say what they do without an entry in the game's tooltip
-- table; the game's AddControlTooltip takes such a pair as a table already.
if not rawget(getfenv(1), 'AddControlTooltipManual') then
    function AddControlTooltipManual(control, title, body, delay)
        return AddControlTooltip(control, { text = title, body = body }, delay)
    end
end
