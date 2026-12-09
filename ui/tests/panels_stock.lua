-- Our own panels on the original game's scripts (2026-12-08). They were made on FAF's scripts and called FAF's helpers
-- (its nine-patch, its input dialog, its escape handlers' stack, LayoutHelpers.ScaleNumber, ...), which the original's
-- have not: the replay timeline failed to load in every replay, and the rest failed as they opened. Now each is opened
-- in a game here and must come up without a script error: the photo mode's panel, the command palette, the report's
-- question (cancelled: no report written), the follow camera (on the commander) and the radial ping's ring.
-- Run by tools/reforged_tests.ps1 -Test panels_stock.lua (headless is enough).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
-- `f` run; true when it ran without an error (the error logged)
local function runs(what, f)
    local ok, err = pcall(f)
    if not ok then LOG("TEST note: " .. what .. ": " .. tostring(err)) end
    check(what .. " runs without a script error", ok, true)
    return ok
end
local function alive(c) return c ~= nil and c ~= false and not IsDestroyed(c) end

ForkThread(function()
    WaitSeconds(4)
    -- the shared helpers the original's scripts lacked
    local LH = import("/lua/maui/layouthelpers.lua")
    check("LayoutHelpers.ScaleNumber is there", type(LH.ScaleNumber), "function")
    check("Tooltip.AddControlTooltipManual is there", type(import("/lua/ui/game/tooltip.lua").AddControlTooltipManual), "function")
    runs("our nine-patch loads", function() return import("/moho64ui/lua/ninepatch.lua").NinePatch end)

    -- the photo mode's panel
    local Photo
    if runs("the photo mode opens", function()
        Photo = import("/moho64ui/lua/photomode.lua")
        Photo.Open()
    end) then
        WaitSeconds(0.5)
        check("the photo mode's Take Photo button is there", alive(Photo.Controls and Photo.Controls.take), true)
        runs("the photo mode closes", function() Photo.Close() end)
    end
    WaitSeconds(0.5)

    -- the command palette
    local Palette
    if runs("the command palette opens", function()
        Palette = import("/moho64ui/lua/palette.lua")
        Palette.Open()
    end) then
        WaitSeconds(0.5)
        runs("the command palette closes", function() Palette.Close() end)
    end
    WaitSeconds(0.5)

    -- the report's question, cancelled
    local Report
    if runs("the report's question opens", function()
        Report = import("/moho64ui/lua/report.lua")
        Report.Ask()
    end) then
        WaitSeconds(0.5)
        local ask = Report.Controls.ask
        check("the report's question is up with its line", alive(ask) and ask.inputBox ~= nil, true)
        runs("the report's question is cancelled", function() ask.OnEscapePressed(ask) end)
        WaitSeconds(0.3)
        check("the question is gone and nothing written", (not alive(Report.Controls.ask)) and Report.State.count == 0 and not Report.State.open, true)
    end
    WaitSeconds(0.5)

    -- the follow camera on the commander
    UISelectionByCategory("COMMAND", false, false, false, false)
    local Follow
    if runs("the follow camera opens", function()
        Follow = import("/moho64ui/lua/followcam.lua")
        Follow.Open()
    end) then
        WaitSeconds(1)
        runs("the follow camera closes", function() Follow.Close() end)
    end
    SelectUnits(nil)
    WaitSeconds(0.5)

    -- the radial ping's ring (no key to wait for: it waits for a click), then closed
    local Radial
    local root = GetFrame(0)
    moho64ui_MouseMove(root.Width() / 2, root.Height() / 2)  -- (the ring opens where the mouse is, over the ground)
    WaitSeconds(0.3)
    if runs("the radial ping's ring opens", function()
        Radial = import("/moho64ui/lua/radialping.lua")
        Radial.Open(false)
    end) then
        WaitSeconds(0.3)
        LOG("TEST note: the ring: open " .. tostring(Radial.State.open) .. ", why " .. tostring(Radial.State.why))
        check("the radial ping's ring is open", Radial.State.open, true)
        if Radial.State.open then runs("the radial ping's ring closes", function() Radial.Open(false) end) end
    end

    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
