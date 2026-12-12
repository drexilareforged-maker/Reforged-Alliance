-- [fixes] (2026-12-11, builder bugs2, fifth shift; clean-room sim.md F-sim-570) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /lua/terranunits.lua). A UEF engineering station makes its drones 0.1 s after
-- it is finished; an upgrade begun before then (one ordered while it was built) cut that wait short, so the station
-- had no drone, and when the upgrade was done the old station, holding no drone list, stopped with an error before it
-- handed its drones over and went: the upgraded station stood on top of the old one. Here a station that begins its
-- upgrade before it has made its drones makes them at once, so it has its drone, hands it over to the upgraded
-- station (which makes the rest of its own) and goes as an upgraded station does.
do
    local Before = TPodTowerUnit

    TPodTowerUnit = Class(Before) {
        OnStartBuild = function(self, unitBeingBuilt, order)
            if order == 'Upgrade' and not self.Dead and not self:IsBeingBuilt() then
                local pods = self:GetBlueprint().Economy.EngineeringPods or {}
                self.PodData = self.PodData or {}
                for _, v in pods do
                    local d = self.PodData[v.PodName]
                    if v.CreateWithUnit and not (d and d.Active) then
                        self.PodData[v.PodName] = table.deepcopy(v)
                        self:CreatePod(v.PodName)
                    end
                end
            end
            return Before.OnStartBuild(self, unitBeingBuilt, order)
        end,
    }
end
