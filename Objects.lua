local Registry = require("lua.core.Registry")
local ObjectsBase = require("lua.core.ObjectsBase")
local Blockade = require("lua.Blockade")
local Timetable = require("lua.core.Timetable")
local Track = require("lua.Track")
local Switch = require("lua.Switch")
local Semaphore = require("lua.Semaphore")
local Vehicle = require("lua.Vehicle")

---Stores all objects existing on the server's simulation and their states over time.
---@class Objects : ObjectsBase
---@overload fun(): Objects
local Objects = ObjectsBase:derive("Objects")

function Objects:new()
	-- The devices, see `ObjectsBase`, and the objects of the other kinds, see the typed functions below. The IDs of the vehicles
	-- are case-insensitive.
	ObjectsBase.new(self)
	---@type Registry<Timetable>
	self.timetables = Registry("timetable")
	---@type Registry<Vehicle>
	self.vehicles = Registry("vehicle", true)
	---The consist of each train as the server has told it, keyed by its timetable ID: the IDs of its vehicles in their order, from one end
	---of the train to the other, each marked if it is turned the other way, and the length of the train in meters, if known.
	---@type table<string, {vehicles: {id: string, reversed: boolean}[], length: number?}>
	self.trainConsists = {}
	---What the dispatcher of each schematic does with each train, or why the train waits there, as the server has told it
	---(see `SET_TRAIN_STATUS`), keyed by the timetable ID of the train and the shortcut of the schematic.
	---@type table<string, table<string, ClientTrainStatus>>
	self.trainStatuses = {}
	---The shunting programs of the server, by their IDs (see `SET_SHUNTING_PROGRAM`, `SET_SHUNTING_TASKS`), and their IDs in the order
	---the server has told them.
	---@type table<string, ClientShuntingProgram>
	self.shuntingPrograms = {}
	---@type string[]
	self.shuntingProgramOrder = {}
	---The tracks the dispatcher of the server holds without a route, by their IDs (see `TrackHold`, `SET_TRACK_HOLD`).
	---@type table<string, TrackHold>
	self.trackHolds = {}
	---Whether the scenery has each event the server has asked the simulator about (see `SIM_EVENT_EXISTS`), keyed by its name: once
	---the server has checked the semaphores (see `Semaphore:canShowProceed()`), the images of each of them which let a train go past it.
	---@type table<string, boolean>
	self.simEvents = {}
end

---A shunting program of the server: its data as it does it (see `TimetableFile`), and its state, once told (see `ShuntingProgramView`).
---@alias ClientShuntingProgram {id: string, data: table?, status: ClientShuntingStatus?}

---The state of a shunting program as the server has told it: its locomotive, the state (see `ShuntingProgramState`), the number of the current
---task and of all of them, what it waits for, or does (see `ShuntingWaitReason`), the track, train or problem named, the time given, since when
---it has been so, and whether a new version of it waits for its task going on to finish, or it has been removed and stops then.
---@alias ClientShuntingStatus {locomotive: string, state: integer, index: integer, count: integer, reason: integer?, by: string?, time: Time?, since: Time?, pending: boolean?, removing: boolean?}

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
	self.shuntingPrograms = {}
	self.shuntingProgramOrder = {}
	self.trackHolds = {}
	self.simEvents = {}
end

---Returns the hold of the given track by the dispatcher of the server, if the server has told it (see `TrackHold`).
---@param trackID string The track.
---@return TrackHold?
function Objects:getTrackHold(trackID)
	return self.trackHolds[trackID]
end

---Sets the hold of the given track as the server has told it, or forgets it once it has been released.
---@param trackID string The track.
---@param hold TrackHold? The hold, or `nil` once released.
function Objects:setTrackHold(trackID, hold)
	self.trackHolds[trackID] = hold
end

---Returns the shunting program of the given ID, made if there is none yet, see `shuntingPrograms`.
---@private
---@param id string The ID of the program.
---@return ClientShuntingProgram
function Objects:getShuntingProgramEntry(id)
	local program = self.shuntingPrograms[id]
	if not program then
		program = {id = id}
		self.shuntingPrograms[id] = program
		table.insert(self.shuntingProgramOrder, id)
	end
	return program
end

---Sets the state of the given shunting program, see `shuntingPrograms`.
---@param id string The ID of the program.
---@param status ClientShuntingStatus The state.
function Objects:setShuntingProgramStatus(id, status)
	self:getShuntingProgramEntry(id).status = status
end

---Sets the data of the given shunting program as the server does it, see `shuntingPrograms`, or forgets the program once it has been removed.
---@param id string The ID of the program.
---@param data table? Its data, or `nil` once it has been removed.
function Objects:setShuntingProgramData(id, data)
	if data then
		self:getShuntingProgramEntry(id).data = data
		return
	end
	self.shuntingPrograms[id] = nil
	for i, other in ipairs(self.shuntingProgramOrder) do
		if other == id then
			table.remove(self.shuntingProgramOrder, i)
			break
		end
	end
end

---Returns the shunting programs of the server, in the order it has told them.
---@return ClientShuntingProgram[]
function Objects:getShuntingPrograms()
	local programs = {}
	for i, id in ipairs(self.shuntingProgramOrder) do
		table.insert(programs, self.shuntingPrograms[id])
	end
	return programs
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
---@param length number? The length of the train in meters, if known.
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