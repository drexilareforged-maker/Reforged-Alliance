-- Reforged (2026-12-08): the interface scale's two sums, which our own panels (/moho64ui/lua: the replay timeline,
-- the follow camera, the radial ping, the command palette ...) use and the original game's layout helpers lack (this
-- file is a hook: the program reads it after the game's /lua/maui/layouthelpers.lua, which stays as it is). A size in
-- pixels at scale 1 to the screen's pixels, and back, at the scale the game's own helpers use (pixelScaleFactor).
if not rawget(getfenv(1), 'ScaleNumber') then
    function ScaleNumber(n)
        return math.floor(n * GetPixelScaleFactor() + 0.5)
    end
end
if not rawget(getfenv(1), 'InvScaleNumber') then
    function InvScaleNumber(n)
        return math.floor(n / GetPixelScaleFactor() + 0.5)
    end
end
