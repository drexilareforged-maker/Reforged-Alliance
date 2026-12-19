-- [supcom-fork] Game fix (ours, 2026-12-14, PR-77): the Aeon T1 mass fabricator paused while it opens. Joined to the end of
-- the original game's /units/UAB1104/UAB1104_script.lua when the engine's script fixes are on (data/fixes-stock), both modes.
--
-- The original's OpenState sets Open, plays the opening animation and only after it makes the spinner (self.Rotator).
-- A pause that comes in between (the AI's PauseAI switches the production off at once when power runs short: campaign
-- mission 1 logged it 26 times) runs InActiveState, which spins the spinner down without asking whether it is there:
-- "attempt to call method `SetSpinDown' (a nil value)" and the closing never runs. Here the spin-down is left out when
-- there is no spinner yet; the rest (effects off, the animation run back, Open cleared) is the original's own.
do
    local Original = UAB1104
    UAB1104 = Class(Original) {
        InActiveState = State(Original.InActiveState) {
            Main = function(self)
                if self.Rotator then
                    return Original.InActiveState.Main(self)
                end
                if self.AmbientEffects then
                    self.AmbientEffects:Destroy()
                    self.AmbientEffects = nil
                end
                if self.Open then
                    self.AnimManip:SetRate(-1)
                    self.Open = false
                    WaitFor(self.AnimManip)
                end
            end,
        },
    }
    TypeClass = UAB1104
end
