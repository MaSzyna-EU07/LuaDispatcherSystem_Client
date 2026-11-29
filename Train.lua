local Class = require("lua.core.class")

---@class Train : Class
---@overload fun(id: string): Train
local Train = Class:derive("Train")

---Creates a new Train.
---What a train is, as far as this system is concerned, is basically a timetable alongside with its current state.
---The timetable data is filled in by the server. A train can also have no timetable data at all, if the server
---only knows its number (for example, when its timetable comes from the scenario file).
---@param id string The train number, e.g. `"ROJ55101"`.
function Train:new(id)
    self.id = id
    ---@type string?
    self.category = nil
    ---@type string?
    self.name = nil
    ---@type string?
    self.line = nil
    ---@type TimetableEntry[]
    self.stations = {}
    self.currentStation = 1 -- Index of the current station, or the next station.
end

---Sets the timetable header and removes all stations, as a new timetable has been issued for this train.
---The stations should be filled in with `:setStop()` afterwards.
---@param category string? The train category.
---@param name string? The train name.
---@param line string? The train line.
---@param stopCount integer The number of stations in the new timetable.
function Train:setHeader(category, name, line, stopCount)
    self.category = category
    self.name = name
    self.line = line
    self.stations = {}
    self.stopCount = stopCount
    self.currentStation = 1
end

---Sets the planned data of a single station.
---@param index integer The station index, starting from 1.
---@param entry TimetableEntry The station data.
function Train:setStop(index, entry)
    self.stations[index] = entry
end

---Sets the actual arrival and departure times of a single station.
---@param index integer The station index, starting from 1.
---@param arrivalAct Time? The actual arrival time, if the train has arrived.
---@param departureAct Time? The actual departure time, if the train has departed.
function Train:setStopProgress(index, arrivalAct, departureAct)
    local entry = self.stations[index]
    if not entry then
        return
    end
    entry.arrivalAct = arrivalAct
    entry.departureAct = departureAct
end

---Sets the station the train is currently at or heading to.
---@param index integer The station index, starting from 1.
function Train:setCurrentStop(index)
    self.currentStation = index
end

---Returns whether the timetable data of this train is known.
---@return boolean
function Train:hasTimetable()
    return #self.stations > 0
end

---Returns the name of the first station in this train's station list.
---@return string
function Train:getFirstStation()
    return self.stations[1].name
end

---Returns the name of the final station in this train's station list.
---@return string
function Train:getFinalStation()
    return self.stations[#self.stations].name
end

---Returns whether this train is going through the specified station.
---@param station string The station name.
---@return boolean
function Train:hasStation(station)
    for i, entry in ipairs(self.stations) do
        if entry.name == station then
            return true
        end
    end
    return false
end

---Returns the list of timetable entries of this train's timetable with the specified station.
---@param station string The station name.
---@return TimetableEntry[]
function Train:getStationTimetableEntries(station)
    local entries = {}
    for i, entry in ipairs(self.stations) do
        if entry.name == station then
            table.insert(entries, entry)
        end
    end
    return entries
end

return Train
