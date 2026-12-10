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
	---The consist of each train as the server has told it, keyed by its timetable ID: the IDs of its vehicles in their order, from one end
	---of the train to the other, each marked if it is turned the other way, and the length of the train in metres, if known.
	---@type table<string, {vehicles: {id: string, reversed: boolean}[], length: number?}>
	self.trainConsists = {}
	---What the dispatcher of each schematic does with each train, or why the train waits there, as the server has told it
	---(see `SET_TRAIN_STATUS`), keyed by the timetable ID of the train and the shortcut of the schematic.
	---@type table<string, table<string, ClientTrainStatus>>
	self.trainStatuses = {}
end

---Removes all data from the simulation.
function Objects:clear()
	self.blockades:clear()
	self.timetables:clear()
	self.tracks:clear()
	self.switches:clear()
	self.semaphores:clear()
	self.vehicles:clear()
	self.trainConsists = {}
	self.trainStatuses = {}
end

---Sets what the dispatcher of the given schematic does with the given train, see `trainStatuses`, or forgets it.
---@param timetableID string The timetable ID of the train.
---@param schematic string The shortcut of the schematic.
---@param status ClientTrainStatus? The status, or `nil` if the train is no longer handled there.
function Objects:setTrainStatus(timetableID, schematic, status)
	self.trainStatuses[timetableID] = self.trainStatuses[timetableID] or {}
	self.trainStatuses[timetableID][schematic] = status
	if not next(self.trainStatuses[timetableID]) then
		self.trainStatuses[timetableID] = nil
	end
end

---Sets the consist of the given train, see `trainConsists`, or forgets it if it is empty.
---@param timetableID string The timetable ID of the train.
---@param vehicles {id: string, reversed: boolean}[] The vehicles, in their order.
---@param length number? The length of the train in metres, if known.
function Objects:setTrainConsist(timetableID, vehicles, length)
	-- An empty consist is one forgotten, e.g. as its vehicles go on under another number: they are not shown as two trains.
	self.trainConsists[timetableID] = #vehicles > 0 and {vehicles = vehicles, length = length} or nil
end

---Returns the timetable IDs of the trains whose consists hold the given vehicle, in alphabetical order.
---@param vehicleID string The vehicle ID.
---@return string[]
function Objects:getTrainsOfVehicle(vehicleID)
	local trains = {}
	for i, timetableID in ipairs(_Utils.tableGetSortedKeys(self.trainConsists)) do
		for j, entry in ipairs(self.trainConsists[timetableID].vehicles) do
			if entry.id == vehicleID then
				table.insert(trains, timetableID)
				break
			end
		end
	end
	return trains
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

---A stop of a train at a station: its timetable, and the index of the station in it.
---@alias StationStop {timetable: Timetable, index: integer}

---Returns the stops of the trains at the specified station, one for each time a timetable goes through it, e.g. two for a train
---which comes back the same way, in the order of their planned times: the arrival, or the departure at the first station of
---a train. The stops without a time there come last, and the stops at the same time in the order of the train numbers,
---and of the stops of a train.
---@param station string The station name.
---@return StationStop[]
function Objects:getStationStops(station)
    ---@type StationStop[]
    local stops = {}
    ---@type table<StationStop, number>
    local times = {}
    for i, id in ipairs(self:getTimetableList()) do
        local timetable = self:assertGetTimetable(id)
        for j, entry in ipairs(timetable.stations) do
            if entry.name == station then
                local stop = {timetable = timetable, index = j}
                local time = entry.arrival or entry.departure
                table.insert(stops, stop)
                times[stop] = time and time:getInt() or math.huge
            end
        end
    end
    table.sort(stops, function(a, b)
        if times[a] ~= times[b] then
            return times[a] < times[b]
        end
        if a.timetable ~= b.timetable then
            return a.timetable.id < b.timetable.id
        end
        return a.index < b.index
    end)
    return stops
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

---Returns a list of timetable IDs, sorted alphabetically.
---@return string[]
function Objects:getTimetableList()
	return self.timetables:getList()
end

return Objects