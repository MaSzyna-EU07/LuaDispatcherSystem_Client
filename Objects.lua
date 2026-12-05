local Class = require("lua.core.class")
local Registry = require("lua.core.Registry")
local Blockade = require("lua.Blockade")
local Timetable = require("lua.core.Timetable")
local Track = require("lua.Track")
local Switch = require("lua.Switch")
local Semaphore = require("lua.Semaphore")
local Vehicle = require("lua.Vehicle")

---Stores all objects existing on the server's simulation and their states over time.
---@class Objects : Class
---@overload fun(): Objects
local Objects = Class:derive("Objects")

function Objects:new()
    -- The objects of each kind, see the typed functions below. The IDs of the tracks, the switches, the semaphores and the vehicles
    -- are case-insensitive.
    ---@type Registry<Blockade>
    self.blockades = Registry("blockade")
    ---@type Registry<Timetable>
    self.timetables = Registry("timetable")
    ---@type Registry<Track>
    self.tracks = Registry("track", true)
    ---@type Registry<Switch>
    self.switches = Registry("switch", true)
    ---@type Registry<Semaphore>
    self.semaphores = Registry("semaphore", true)
	---@type Registry<Vehicle>
	self.vehicles = Registry("vehicle", true)
end

---Removes all data from the simulation.
function Objects:clear()
	self.blockades:clear()
	self.timetables:clear()
	self.tracks:clear()
	self.switches:clear()
	self.semaphores:clear()
	self.vehicles:clear()
end

---Adds a blockade to the blockade list. The index is the blockade name, e.g. "Eb-Tp".
---Returns the created object.
---@param id string The blockade ID (shortcut).
---@param data table The blockade data.
---@return Blockade
function Objects:addBlockade(id, data)
    return self.blockades:set(id, Blockade(id, data))
end

---Adds an empty timetable to the timetable list, unless it already exists. The index is the timetable name, e.g. "ROJ55101".
---Returns the created or already existing object. The timetable data is filled in by the server.
---@param id string The timetable ID (its full name).
---@return Timetable
function Objects:addTimetable(id)
    return self:getTimetable(id) or self.timetables:set(id, Timetable(id))
end

---Adds a track to the track list. The index is the track ID, converted to lowercase, e.g. "Eb_It2" -> "eb_it2".
---Returns the created object.
---@param id string The track ID.
---@return Track
function Objects:addTrack(id)
    return self.tracks:set(id, Track(id))
end

---Adds a switch to the switch list. The index is the switch ID, converted to lowercase, e.g. "Eb_25ab" -> "eb_25ab".
---Returns the created object.
---@param id string The switch ID.
---@return Switch
function Objects:addSwitch(id)
    return self.switches:set(id, Switch(id))
end

---Adds a semaphore to the semaphore list. The index is the semaphore ID, converted to lowercase, e.g. "Eb_A" -> "eb_a".
---Returns the created object.
---@param id string The semaphore ID.
---@param data table The semaphore data.
---@return Semaphore
function Objects:addSemaphore(id, data)
    return self.semaphores:set(id, Semaphore(id, data))
end

---Adds a vehicle to the vehicle list. The index is the vehicle name, e.g. "EN76-049a".
---Returns the created object.
---@param id string The vehicle ID.
---@return Vehicle
function Objects:addVehicle(id)
    return self.vehicles:set(id, Vehicle(id))
end

---Returns a Blockade based on its simulation name, or `nil` if it's not found.
---@param name string? Blockade ID.
---@return Blockade?
function Objects:getBlockade(name)
	return self.blockades:get(name)
end

---Returns a Blockade based on its simulation name, or throws an error if it's not found.
---@param name string Blockade ID.
---@return Blockade
function Objects:assertGetBlockade(name)
	return self.blockades:assertGet(name)
end

---Returns a Timetable based on its name (number), or `nil` if it's not found or no name is given.
---@param name string? Timetable shortcut.
---@return Timetable?
function Objects:getTimetable(name)
	return self.timetables:get(name)
end

---Returns a Timetable based on its name (number), or throws an error if it's not found.
---@param name string Timetable shortcut.
---@return Timetable
function Objects:assertGetTimetable(name)
	return self.timetables:assertGet(name)
end

---Returns a list of timetables of trains going through the specified station, in the order of their planned times there:
---the arrival, or the departure at the first station of a train. The trains without a time there come last, and the trains
---with the same time in the order of their numbers.
---@param station string The station name.
---@return Timetable[]
function Objects:getTimetablesForStation(station)
    local timetables = {}
    ---@type table<Timetable, number>
    local times = {}
    for i, id in ipairs(self:getTimetableList()) do
        local timetable = self:assertGetTimetable(id)
        if timetable:hasStation(station) then
            table.insert(timetables, timetable)
            times[timetable] = math.huge
            for j, entry in ipairs(timetable.stations) do
                if entry.name == station then
                    local time = entry.arrival or entry.departure
                    times[timetable] = time and time:getInt() or math.huge
                    break
                end
            end
        end
    end
    table.sort(timetables, function(a, b)
        if times[a] ~= times[b] then
            return times[a] < times[b]
        end
        return a.id < b.id
    end)
    -- TODO: A train should be able to appear several times on this list if it has multiple stops on the same station.
    return timetables
end

---Returns a Track based on its simulation name, or `nil` if it is not found.
---@param name string? For example: `"Eb_It2"`. Case-insensitive. If `nil`, returns `nil`.
---@return Track?
function Objects:getTrack(name)
	return self.tracks:get(name)
end

---Returns a Track based on its simulation name, or throws an error if it is not found.
---@param name string For example: `"Eb_It2"`. Case-insensitive.
---@return Track
function Objects:assertGetTrack(name)
	return self.tracks:assertGet(name)
end

---Returns a Switch based on its simulation name, or `nil` if it is not found.
---@param name string? For example: `"Eb_39"`. Case-insensitive. If `nil`, returns `nil`.
---@return Switch?
function Objects:getSwitch(name)
	return self.switches:get(name)
end

---Returns a Switch based on its simulation name, or throws an error if it is not found.
---@param name string For example: `"Eb_39"`. Case-insensitive.
---@return Switch
function Objects:assertGetSwitch(name)
	return self.switches:assertGet(name)
end

---Returns a Semaphore based on its simulation name, or `nil` if it is not found.
---@param name string? For example: `"Eb_A"`. Case-insensitive. If `nil`, returns `nil`.
---@return Semaphore?
function Objects:getSemaphore(name)
	return self.semaphores:get(name)
end

---Returns a Semaphore based on its simulation name, or throws an error if it is not found.
---@param name string For example: `"Eb_A"`. Case-insensitive.
---@return Semaphore
function Objects:assertGetSemaphore(name)
	return self.semaphores:assertGet(name)
end

---Returns a Vehicle based on its simulation name, or `nil` if it is not found.
---@param name string? For example: `"EN76-049a"`. Case-insensitive. If `nil`, returns `nil`.
---@return Vehicle?
function Objects:getVehicle(name)
	return self.vehicles:get(name)
end

---Returns a Vehicle based on its simulation name, or throws an error if it is not found.
---@param name string For example: `"EN76-049a"`.
---@return Vehicle
function Objects:assertGetVehicle(name)
	return self.vehicles:assertGet(name)
end

---Returns a list of blockade IDs, sorted alphabetically.
---@return string[]
function Objects:getBlockadeList()
	return self.blockades:getList()
end

---Returns a list of timetable IDs, sorted alphabetically.
---@return string[]
function Objects:getTimetableList()
	return self.timetables:getList()
end

---Returns a list of track IDs, sorted alphabetically.
---@return string[]
function Objects:getTrackList()
	return self.tracks:getList()
end

---Returns a list of switch IDs, sorted alphabetically.
---@return string[]
function Objects:getSwitchList()
	return self.switches:getList()
end

---Returns a list of semaphore IDs, sorted alphabetically.
---@return string[]
function Objects:getSemaphoreList()
	return self.semaphores:getList()
end

---Returns a list of vehicle IDs, sorted alphabetically.
---@return string[]
function Objects:getVehicleList()
	return self.vehicles:getList()
end

return Objects