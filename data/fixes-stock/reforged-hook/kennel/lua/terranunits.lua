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
            -- (step 9, 2026-12-25) The entry is copied without the drone. The entry the old station hands over holds
            -- the drone unit itself (PodHandle), and table.deepcopy of the whole entry walked into it: the drone's
            -- table, its old station (the drone's Parent) and whatever units and tables those hold, about 400 tables
            -- at a hand-over, all dropped by the next line, which put the drone in the copy's place. How many tables
            -- that made went by all the drone could reach at that moment. Here every other field is copied as
            -- table.deepcopy copies it, in the entry's own order, and PodHandle takes the drone at once: the entry of
            -- the new station holds what it held before, key for key, and a hand-over makes two tables (the list of
            -- copies, then the entry: the order table.deepcopy makes them in) whatever hangs on the drone.
            local copies = {}
            local data = {}
            copies[podData] = data
            for k, v in podData do
                if k == 'PodHandle' then data[k] = pod else data[k] = table.deepcopy(v, copies) end
            end
            data.PodHandle = pod
            data.Active = true
            self.PodData[name] = data
            pod:SetParent(self, name)
        end,
    }
end
