-- [supcom-fork] (2026-12-12, builder fact) A captured UEF engineering station keeps its drones (the clean-room notes
-- F-sim-310). A Reforged hook (package "kennel": joined to the end of /lua/terranunits.lua only in a Reforged game).
-- The station's capture hands each drone to the captor and then to the new station (TPodTowerUnit.PodTransfer); the
-- original's PodTransfer read the new station's pod list before making it, so the hand-over stopped with a script
-- error and the drone was left without a station. Here the list is made first, and the drone joins the new station
-- as its active drone (so the station does not make a second one).
do
    local Before = TPodTowerUnit
    TPodTowerUnit = Class(Before) {
        PodTransfer = function(self, pod, podData)
            if not pod or pod.Dead or pod:BeenDestroyed() or type(podData) ~= 'table' then return end
            local name = pod.PodName or podData.PodName
            if not name then return end
            self.PodData = self.PodData or {}
            local have = self.PodData[name]
            if have and have.Active then return end
            self.PodData[name] = table.deepcopy(podData)
            self.PodData[name].PodHandle = pod
            self.PodData[name].Active = true
            pod:SetParent(self, name)
        end,
    }
end
