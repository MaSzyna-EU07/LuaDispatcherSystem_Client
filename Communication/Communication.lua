local Class = require("lua.core.class")
local Severity = require("lua.core.Utils.LogSeverity")
local Protocol = require("lua.core.Protocol")
local NotificationColor = require("lua.core.Enums.NotificationColor")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")
local SemaphoreType = require("lua.core.Enums.SemaphoreType")
local LogFileReader = require("Communication.LogFileReader")
local CommandFileWriter = require("Communication.CommandFileWriter")
local NotificationHistory = require("NotificationHistory")
local json = require("lua.core.json")

---The communication with the server: reading its log file of the session (see `Protocol`) and handling its messages, and sending it
---the commands, written to its command file.
---@class Communication : Class
---@overload fun(): Communication
local Communication = Class:derive("Communication")

---Maps the IDs of the objects of one kind to their names.
---@alias ComIDToName table<integer, string>

---How long the reading of the log file may take in one frame, in seconds. What is left is read in the next frames,
---so that a big log file (e.g. on connecting) does not stop the interface.
Communication.FRAME_BUDGET = 0.008
---How many bytes are read between the checks of the time taken.
Communication.CHUNK_SIZE = 4096
---How many bytes left to read are shown as catching up, e.g. after the simulator has stood while spawning a trainset.
local BACKLOG_SHOWN = 64 * 1024
---After how many seconds without a tick of the server it is shown. The server sends one each second of the simulation time.
local TICK_TIMEOUT = 3
---How many seconds of real time pass at least between two notifications that a command has not been sent, so that a few clicks do not flood them.
local REFUSED_NOTIFICATION_INTERVAL = 2

---The sprites shown for the images which have none of their own (see `Protocol.IMAGE_NAMES`).
-- TODO: Shape signals should have their own sprites
local IMAGE_SPRITES = {sr1 = "s1", sr2 = "s2", sr3 = "s10"}

---A message: its name (for the log), whether its calls are left out of the log, and its handler, which gets the communication and
---the parameters keyed by their names (see `Protocol.MESSAGES`), with an ID given as the name of its object, or `nil` for no object.
---A message without a handler is only read, as the client does not need it.
---@alias ComFunction {name: string, silent: boolean?, handle: fun(com: Communication, params: table<string, any>)?}
---@type table<integer, ComFunction>
local COM_FUNCTIONS = {
	[Protocol.Op.PRINT] = {
		name = "debugPrint",
		handle = function(com, params)
			print("[LOG] " .. params.message)
		end,
	},
	[Protocol.Op.NOTIFY] = {
		name = "debugNotify",
		handle = function(com, params)
			-- Green, as `Notifications:post()` takes it, for a color which is not known.
			local color = Protocol.decodeNotificationColor(params.color) or NotificationColor.GREEN
			-- Kept also while catching up, so that the history tells what has happened before the client has connected.
			com.notificationHistory:add(params.message, color, com.time)
			if com.caughtUp then
				_Notifications:post(params.message, color)
			else
				-- Do not display the notification if this is the initial read, as we might read a lot
				-- and we don't want to flood the user each time with trash content. This is not TikTok.
				print("[NOTIFICATION] " .. params.message)
			end
		end,
	},
	[Protocol.Op.HIGHLIGHT_TILE] = {
		name = "debugHighlightTile",
		handle = function(com, params)
			-- Do not display the highlight when this is the initial read.
			if com.caughtUp then
				com:highlightTile(params.schematicID, params.x, params.y, params.type)
			end
		end,
	},
	[Protocol.Op.SET_RANDOM_SEED] = {
		name = "setRandomSeed",
		handle = function(com, params)
			com.randomSeed = params.seed
		end,
	},
	[Protocol.Op.SET_SIM_TIME] = {
		name = "setSimTime",
		silent = true,
		handle = function(com, params)
			com.time = params.time
			_UI.bottomPane:setTime(params.time)
		end,
	},
	[Protocol.Op.SET_TRACK] = {
		name = "setTrack",
		handle = function(com, params)
			local track = _Obj:getTrack(params.trackID)
			if track then
				local occupied, reserved = Protocol.decodeTrackState(params.state)
				track:setOccupied(occupied)
				track:setReserved(reserved)
			end
		end,
	},
	[Protocol.Op.SET_SWITCH] = {
		name = "setSwitch",
		handle = function(com, params)
			local switch = _Obj:getSwitch(params.switchID)
			if switch then
				local state, forced = Protocol.decodeSwitchState(params.state, com.version)
				switch:setState(state)
				switch:setForced(forced)
			end
		end,
	},
	[Protocol.Op.SET_SEMAPHORE] = {
		name = "setSemaphore",
		handle = function(com, params)
			local semaphore = _Obj:getSemaphore(params.semaphoreID)
			if semaphore then
				local speed = Protocol.decodeSpeed(params.speed, false, com.version)
				if speed then
					semaphore:setSpeed(speed)
				else
					-- A semaphore always has a speed, so the server never sends none here.
					_Log.write(string.format("[COMMUNICATION] No speed received for semaphore %s, keeping the previous one", semaphore.id), Severity.ERROR)
				end
				semaphore:setNext(Protocol.decodeSpeed(params.nextSpeed, true, com.version))
				local image = Protocol.IMAGE_NAMES[params.state]
				semaphore:setImage(IMAGE_SPRITES[image] or image)
			end
		end,
	},
	[Protocol.Op.SET_SEMAPHORE_SIGNS] = {
		name = "setSemaphoreSigns",
		handle = function(com, params)
			local semaphore = _Obj:getSemaphore(params.semaphoreID)
			if semaphore then
				local w24, w26 = Protocol.decodeSemaphoreSigns(params.signs)
				semaphore:setW24(w24)
				semaphore:setW26(w26)
			end
		end,
	},
	[Protocol.Op.SET_BLOCKADE] = {
		name = "setBlockade",
		handle = function(com, params)
			local blockade = _Obj:getBlockade(params.blockadeID)
			local direction = Protocol.decodeEnum(BlockadeDirection, params.direction)
			if blockade and direction then
				blockade:setDirection(direction)
			end
		end,
	},
	-- The trains admitted onto the closed track of a blockade (since protocol 5.17), separated by commas.
	[Protocol.Op.SET_BLOCKADE_ADMITTED] = {
		name = "setBlockadeAdmitted",
		handle = function(com, params)
			local blockade = _Obj:getBlockade(params.blockadeID)
			if blockade then
				blockade:setAdmitted(params.trains ~= "" and _Utils.strSplit(params.trains, ",") or {})
			end
		end,
	},
	-- The trains waiting to go onto a blockade, and why (since protocol 5.18), see `Protocol.encodeLineQueue()`.
	[Protocol.Op.SET_BLOCKADE_QUEUE] = {
		name = "setBlockadeQueue",
		handle = function(com, params)
			local blockade = _Obj:getBlockade(params.blockadeID)
			if blockade then
				blockade:setQueue(Protocol.decodeLineQueue(params.trains))
			end
		end,
	},
	-- Whether the track of a blockade is closed (since protocol 5.14).
	[Protocol.Op.SET_BLOCKADE_CLOSED] = {
		name = "setBlockadeClosed",
		handle = function(com, params)
			local blockade = _Obj:getBlockade(params.blockadeID)
			if blockade then
				blockade:setClosed(Protocol.decodeFlag(params.closed))
			end
		end,
	},
	[Protocol.Op.SET_TRACK_RESERVATION] = {
		name = "setTrackReservation",
		handle = function(com, params)
			local track = _Obj:getTrack(params.trackID)
			-- No semaphore means that the reservation has been canceled.
			local semaphore = _Obj:getSemaphore(params.semaphoreID)
			if track then
				track:setSemaphore(semaphore)
			end
		end,
	},
	-- The hold of a track by the dispatcher of the server, without a route (since protocol 5.24), see `TrackHold`. No holder means
	-- that it has been released.
	[Protocol.Op.SET_TRACK_HOLD] = {
		name = "setTrackHold",
		handle = function(com, params)
			local holder = Protocol.decodeOptionalEnum(params.holder)
			if not params.trackID then
				return
			end
			_Obj:setTrackHold(params.trackID, holder and {holder = holder, id = params.id, reason = Protocol.decodeOptionalEnum(params.reason)} or nil)
		end,
	},
	[Protocol.Op.INC_TRACK_VEHICLE] = {
		name = "incTrackVehicle",
		handle = function(com, params)
			local track = _Obj:getTrack(params.trackID)
			if track and params.vehicleID then
				track:incVehicle(params.vehicleID)
			end
		end,
	},
	[Protocol.Op.DEC_TRACK_VEHICLE] = {
		name = "decTrackVehicle",
		handle = function(com, params)
			local track = _Obj:getTrack(params.trackID)
			if track and params.vehicleID then
				track:decVehicle(params.vehicleID)
			end
		end,
	},
	[Protocol.Op.SET_TIMETABLE] = {
		name = "setTimetable",
		handle = function(com, params)
			local timetable = _Obj:getTimetable(params.timetableID)
			if timetable then
				-- The stop count is not needed, as the stops are sent one by one afterwards.
				timetable:setHeader(Protocol.decodeOptionalText(params.category), Protocol.decodeOptionalText(params.name), Protocol.decodeOptionalText(params.line))
			end
		end,
	},
	[Protocol.Op.SET_TIMETABLE_STOP] = {
		name = "setTimetableStop",
		handle = function(com, params)
			local timetable = _Obj:getTimetable(params.timetableID)
			if timetable then
				timetable:setStop(params.index, {
					name = params.name,
					track = Protocol.decodeOptionalText(params.track),
					arrival = params.arrival,
					departure = params.departure,
					speed = Protocol.decodeOptionalByte(params.speed),
					km = tonumber(params.km),
					tracks = Protocol.decodeOptionalByte(params.tracks)
				})
			end
		end,
	},
	[Protocol.Op.SET_TIMETABLE_STOP_PROGRESS] = {
		name = "setTimetableStopProgress",
		handle = function(com, params)
			local timetable = _Obj:getTimetable(params.timetableID)
			if timetable then
				timetable:setStopProgress(params.index, params.arrivalAct, params.departureAct)
			end
		end,
	},
	[Protocol.Op.SET_TIMETABLE_CURRENT_STOP] = {
		name = "setTimetableCurrentStop",
		handle = function(com, params)
			local timetable = _Obj:getTimetable(params.timetableID)
			if timetable then
				timetable:setCurrentStation(params.index)
			end
		end,
	},
	[Protocol.Op.SET_VEHICLE_TIMETABLE] = {
		name = "setVehicleTimetable",
		handle = function(com, params)
			local vehicle = _Obj:getVehicle(params.vehicleID)
			if vehicle then
				-- `nil` means no timetable.
				vehicle:setTimetable(params.timetableID)
			end
		end,
	},
	-- The vehicles of a train in their order, with its length (since protocol 5.11).
	[Protocol.Op.SET_TRAIN_CONSIST] = {
		name = "setTrainConsist",
		handle = function(com, params)
			if not params.timetableID then
				return
			end
			local vehicles = {}
			for i, entry in ipairs(Protocol.decodeConsist(params.vehicles)) do
				local vehicleID = com.ids.vehicles[entry.id]
				if vehicleID then
					table.insert(vehicles, {id = vehicleID, reversed = entry.reversed})
				end
			end
			_Obj:setTrainConsist(params.timetableID, vehicles, Protocol.decodeOptionalNumber(params.length))
		end,
	},
	-- The state of a shunting program, and what it waits for (since protocol 5.23), see `ShuntingProgramState`, `ShuntingWaitReason`.
	[Protocol.Op.SET_SHUNTING_PROGRAM] = {
		name = "setShuntingProgram",
		handle = function(com, params)
			local pending, removing = Protocol.decodeShuntingFlags(params.flags)
			_Obj:setShuntingProgramStatus(params.id, {
				pending = pending,
				removing = removing,
				locomotive = params.locomotive,
				state = params.state,
				index = params.index,
				count = params.count,
				reason = Protocol.decodeOptionalEnum(params.reason),
				by = params.by ~= "" and params.by or nil,
				time = params.time,
				since = params.since,
			})
		end,
	},
	-- The tasks of a shunting program as the server does them, the JSON of the program, or nothing once it has been removed (since protocol 5.23).
	[Protocol.Op.SET_SHUNTING_TASKS] = {
		name = "setShuntingTasks",
		handle = function(com, params)
			local data = nil
			if params.json ~= "" then
				local success, decoded = pcall(json.decode, params.json)
				data = success and type(decoded) == "table" and decoded or {}
			end
			_Obj:setShuntingProgramData(params.id, data)
		end,
	},
	-- What the dispatcher of a schematic does with a train, or why the train waits there (since protocol 5.19), see `TrainWaitReason`.
	-- No reason means that the train is no longer handled there.
	[Protocol.Op.SET_TRAIN_STATUS] = {
		name = "setTrainStatus",
		handle = function(com, params)
			if not params.timetableID then
				return
			end
			local reason = Protocol.decodeOptionalEnum(params.reason)
			-- A station track is told as the station and the track (see `Protocol.encodeStationTrack()`).
			local by = params.by ~= "" and params.by or nil
			local station, track = nil, nil
			if by then
				station, track = Protocol.decodeStationTrack(by, com.version)
			end
			_Obj:setTrainStatus(params.timetableID, params.schematic, reason and {
				entered = Protocol.decodeFlag(params.entered),
				reason = reason,
				by = station or by,
				track = track,
				time = params.time,
				since = params.since,
			} or nil)
		end,
	},
	-- What the server has got from the simulator and told it (since protocol 5.4), to replay a session outside the simulator.
	-- The client does not need it, so it is only read. These messages are many, so they are left out of the log.
	[Protocol.Op.SIM_EVENT] = {
		name = "simEvent",
		silent = true,
	},
	[Protocol.Op.SIM_EVENT_END] = {
		name = "simEventEnd",
		silent = true,
	},
	[Protocol.Op.SIM_PROJECT_FILE] = {
		name = "simProjectFile",
		silent = true,
	},
	[Protocol.Op.SCENERY_CALLBACK] = {
		name = "sceneryCallback",
		silent = true,
	},
	[Protocol.Op.SCENERY_CALLBACK_END] = {
		name = "sceneryCallbackEnd",
		silent = true,
	},
	[Protocol.Op.SCENERY_SCRIPT_RESUMED] = {
		name = "sceneryScriptResumed",
		silent = true,
	},
	[Protocol.Op.CLIENT_COMMAND] = {
		name = "clientCommand",
		silent = true,
	},
	[Protocol.Op.SIM_VEHICLE_NAME] = {
		name = "simVehicleName",
		silent = true,
	},
	-- The name of a vehicle in the scenery (since protocol 5.9), shown instead of its ID. Few, one for each vehicle, so they are logged.
	[Protocol.Op.SIM_VEHICLE_SCENERY_NAME] = {
		name = "simVehicleSceneryName",
		handle = function(com, params)
			local vehicle = _Obj:getVehicle(params.vehicleID)
			if vehicle then
				vehicle:setSceneryName(params.name)
			end
		end,
	},
	-- The length and the kind of drive of a vehicle, and what stands at an end of it (since protocol 5.11): only read.
	[Protocol.Op.SIM_VEHICLE_DATA] = {
		name = "simVehicleData",
		silent = true,
	},
	[Protocol.Op.SIM_VEHICLE_COUPLER] = {
		name = "simVehicleCoupler",
		silent = true,
	},
	-- The driver's cabs of a vehicle and the cab its driver sits in (since protocol 5.12), shown with the consist.
	[Protocol.Op.SIM_VEHICLE_CABS] = {
		name = "simVehicleCabs",
		silent = true,
		handle = function(com, params)
			local vehicle = _Obj:getVehicle(params.vehicleID)
			if vehicle then
				vehicle:setCabs(params.cabs % 2 == 1, params.cabs >= 2, params.occupied > 0 and params.occupied - 1 or nil)
			end
		end,
	},
	-- Whether a vehicle stands, as the simulator tells it (since protocol 5.30), `1` if it does: only read.
	[Protocol.Op.SIM_VEHICLE_STANDING] = {
		name = "simVehicleStanding",
		silent = true,
	},
	-- The isolated circuit past an end of a vehicle (since protocol 5.13): only read.
	[Protocol.Op.SIM_VEHICLE_NEXT_ISOLATED] = {
		name = "simVehicleNextIsolated",
		silent = true,
	},
	-- The length of an isolated circuit, as the simulator gives it (since protocol 5.16): the length of its track, if it is known,
	-- and whether the simulator has that circuit at all, as it gives no length for one which is not in the scenery.
	[Protocol.Op.SIM_ISOLATED_LENGTH] = {
		name = "simIsolatedLength",
		silent = true,
		handle = function(com, params)
			local track = _Obj:getTrack(params.name)
			if track then
				track.simLength = Protocol.decodeOptionalNumber(params.length)
				track.simCircuit = track.simLength ~= nil
			end
		end,
	},
	[Protocol.Op.SIM_MEMCELL_VALUE] = {
		name = "simMemcellValue",
		silent = true,
	},
	[Protocol.Op.SIM_EVENT_EXISTS] = {
		name = "simEventExists",
		silent = true,
		handle = function(com, params)
			_Obj.simEvents[params.name] = params.exists == 1
		end,
	},
	[Protocol.Op.DISPATCH_SIM_EVENT] = {
		name = "dispatchSimEvent",
		silent = true,
	},
	[Protocol.Op.SEND_VEHICLE_COMMAND] = {
		name = "sendVehicleCommand",
		silent = true,
	},
	[Protocol.Op.UPDATE_SIM_MEMCELL] = {
		name = "updateSimMemcell",
		silent = true,
	},
	[Protocol.Op.SPAWN_TRAINSET] = {
		name = "spawnTrainset",
		silent = true,
	},
	[Protocol.Op.WRITE_SIM_FILE] = {
		name = "writeSimFile",
		silent = true,
	},
	-- A timetable given to a vehicle as text (since protocol 5.10), in place of the file and the command `Timetable`.
	[Protocol.Op.SEND_VEHICLE_TIMETABLE] = {
		name = "sendVehicleTimetable",
		silent = true,
	},
	-- A texture the server has put on a model of the scenery, as a texture event does (since protocol 5.31): only read.
	[Protocol.Op.SET_SIM_MODEL_TEXTURE] = {
		name = "setSimModelTexture",
		silent = true,
	},
	[Protocol.Op.INIT_SIM_EVENT] = {
		name = "initSimEvent",
		silent = true,
	},
	-- Only registered, as each object which has an ID (see `Communication:readCall()`), e.g. to highlight a tile. The schematics come from the project.
	[Protocol.Op.INIT_SCHEMATIC] = {
		name = "initSchematic",
	},
	[Protocol.Op.INIT_TRACK] = {
		name = "initTrack",
		handle = function(com, params)
			_Obj:addTrack(params.trackN)
		end,
	},
	[Protocol.Op.INIT_SWITCH] = {
		name = "initSwitch",
		handle = function(com, params)
			_Obj:addSwitch(params.switchN)
		end,
	},
	[Protocol.Op.INIT_SEMAPHORE] = {
		name = "initSemaphore",
		handle = function(com, params)
			_Obj:addSemaphore(params.semaphoreN, {type = Protocol.decodeEnum(SemaphoreType, params.type) or SemaphoreType.SEM})
		end,
	},
	[Protocol.Op.INIT_BLOCKADE] = {
		name = "initBlockade",
		handle = function(com, params)
			_Obj:addBlockade(params.blockadeN, {}) -- TODO: Fill in the blockade data?
		end,
	},
	[Protocol.Op.INIT_VEHICLE] = {
		name = "initVehicle",
		handle = function(com, params)
			_Obj:addVehicle(params.vehicleN)
		end,
	},
	[Protocol.Op.INIT_TIMETABLE] = {
		name = "initTimetable",
		handle = function(com, params)
			_Obj:addTimetable(params.timetableN)
		end,
	},
	[Protocol.Op.NEXT_TICK] = {
		name = "nextTick",
		silent = true,
		handle = function(com, params)
			-- The server sends this once per second of the simulation time.
			com.lastTickAt = com:now()
		end,
	}
}

---Creates the communication, not connected to any server yet (see `:init()`).
function Communication:new()
	---The log file of the session of the server being read, see `LogFileReader`, or `nil` until it is known (see `:init()`).
	---@type LogFileReader?
	self.logFile = nil
	---The command file of the server, next to its log file, see `CommandFileWriter`, or `nil` until the log file is known.
	---@type CommandFileWriter?
	self.commandFile = nil

	-- The state of reading the log file, set by `Communication:reset()`.

	---`true` if in failure state.
	---@type boolean
	self.fail = nil
	---`false` while reading what the log file contained when it was opened, `true` for the data written since.
	---Notifications and highlights are displayed only for the latter, so that a reconnection does not flood the user with old ones.
	---@type boolean
	self.caughtUp = nil
	---Whether the missing log file has been reported already, so that it is not reported in every frame while waiting for it.
	---@type boolean
	self.fileMissingReported = nil
	---The bytes read from the log file and not handled yet, from `pendingPos` on. See `Communication.FRAME_BUDGET`.
	---@type string
	self.pending = nil
	---@type integer
	self.pendingPos = nil
	---How many bytes of the log file have been handled.
	---@type integer
	self.handled = nil
	---How many bytes the log file had when it was first read. Until they are handled, the data is old, see `caughtUp`.
	---@type integer?
	self.initialSize = nil
	---When the last tick of the server (or the connection) has been read, see `Communication:now()`.
	---@type number?
	self.lastTickAt = nil
	---The status last shown on the bottom pane by `Communication:updateStatus()`, so that it is not set again in every frame.
	---The texts are short, as the label is narrow; the tooltips tell more.
	---@type string?
	self.shownStatus = nil

	---Contains all byte parsing state.
	---
	---`step` is one of the following:
	--- - `"validate"` - Checks the header (bytes 1-4)
	--- - `"version"` - Fetches the version (bytes 5-8) and puts them into `version`
	--- - `"function"` - Fetches the function byte (`Protocol.Op`)
	--- - `"param"` - Fetches the function parameters based on their list (`Protocol.MESSAGES`)
	--- - `"unsupported"` - The server uses a newer protocol version than this client supports. All further bytes are ignored.
	--- - `"invalid"` - The file does not start with the expected header, so it is not a log file of the server. All further bytes are ignored.
	---`text` holds the pieces of the text parameter being read, see `Communication:appendText()`.
	---@type {step: "validate"|"version"|"function"|"param"|"unsupported"|"invalid", byteCounter: integer, funcID: integer?, params: (integer|string|Time)[]?, paramCounter: integer?, text: string[]?}
	self.readData = nil

	---Version data as read from the log file.
	---@type [integer, integer, integer, integer]
	self.version = nil
	---The simulation time, as last sent by the server, or `nil` if it has not sent it (yet, or before protocol 5.4).
	---@type Time?
	self.time = nil
	---The seed of the random decisions of the session, as sent by the server, or `nil` if it has not sent it.
	---@type string?
	self.randomSeed = nil
	---Maps the IDs of the objects of each kind to their names. The IDs of each kind go from 1 up, in the order the objects are registered.
	---@type table<ProtocolKind, ComIDToName>
	self.ids = nil

	---The notifications of the server in the session read, see `NotificationHistory`. Cleared when the log file is read from its start.
	self.notificationHistory = NotificationHistory()

	---When the user has last been told that a command has not been sent, see `Communication:sendCommand()`.
	---@type number?
	self.lastRefusedAt = nil
	self:reset()
end

---Resets the state of reading the log file, so that a log file can be read from its start.
function Communication:reset()
	self.fail = false
	self.caughtUp = false
	self.fileMissingReported = false
	self.readData = {step = "validate", byteCounter = 0}
	self.version = {0, 0, 0, 0}
	self.ids = {}
	for kind, op in pairs(Protocol.INIT_OPS) do
		self.ids[kind] = {}
	end
	self.time = nil
	self.randomSeed = nil
	self.pending = ""
	self.pendingPos = 1
	self.handled = 0
	self.initialSize = nil
	self.lastTickAt = nil
	self.shownStatus = nil
	if self.notificationHistory then
		self.notificationHistory:clear()
	end
end
---Returns the real time in seconds, for the time since the last tick of the server.
---@return number
function Communication:now()
	local time = love and love.timer and love.timer.getTime and love.timer.getTime()
	return type(time) == "number" and time or os.time()
end

---Initializes the communication with the server.
---@param path string Path to the MaSzyna's main directory where the server runs. if `findRecent` is true. Must have a trailing slash if `findRecent` is `true`. If `findRecent` is `false`, specifies the path to the `.dsl` log file.
---@param findRecent boolean If `true`, `path` is the path to the main MaSzyna directory. From there, the DSL log file path is extracted from the `log.txt` file which should be the current simulator session.
function Communication:init(path, findRecent)
	_Obj:clear()
	self:reset()
	-- Close the previously opened log file.
	if self.logFile then
		self.logFile:close()
		self.logFile = nil
		self.commandFile = nil
	end
	local logPath = path
	if findRecent then
		local found, problem = LogFileReader.findMostRecent(path)
		if not found then
			_UI.bottomPane:setStatus("Błąd! (Log)", {1, 0, 0}, problem)
			self.fail = true
			_Log.write("[COMMUNICATION] Log file: " .. path .. "log.txt does not contain log file information. Are you starting the simulator right now?", Severity.ERROR)
			return
		end
		logPath = found
		_Log.write("[COMMUNICATION] Log file: " .. logPath, Severity.INFO)
	end
	self.logFile = LogFileReader(logPath)
	self.commandFile = CommandFileWriter(logPath)
	-- The connection is established once the header and the version of the file have been read.
	_UI.bottomPane:setStatus("Łączenie...", {1, 1, 0}, "Plik: `" .. logPath .. "`")
	_UI.bottomPane:setTime(nil)
	self:readBytesFromLog()
	_UI:onComInit()
end

function Communication:update(dt)
	if self.fail then
		return
	end
	if self.logFile then
		self:readBytesFromLog()
		_UI:onComUpdated()
	end
end

function Communication:readBytesFromLog()
	local logFile = assert(self.logFile, "Call `Communication:init()` first.")
	local bytes = logFile:read()
	if not bytes then
		-- This is checked in every frame, so it is reported only once.
		if not self.fileMissingReported then
			_Log.write("[COMMUNICATION] Log file not found, waiting for it", Severity.FAIL)
			_UI.bottomPane:setStatus("Oczekiwanie...", {1, 1, 0}, "Oczekiwanie na start serwera, log: `" .. logFile.path .. "`")
			self.fileMissingReported = true
		end
		return
	end
	if #bytes > 0 then
		_Log.write("[COMMUNICATION] Read " .. #bytes .. " bytes", Severity.INFO)
		-- Drop what has been handled already, so that the pending data does not keep growing.
		self.pending = self.pending:sub(self.pendingPos) .. bytes
		self.pendingPos = 1
	end
	-- What the file contains when it is first read is old; what comes later is new.
	self.initialSize = self.initialSize or #self.pending
	local started = os.clock()
	while self.pendingPos <= #self.pending do
		local i = self.pendingPos
		local last = math.min(i + self.CHUNK_SIZE - 1, #self.pending)
		while i <= last do
			if self:isReadingText() then
				-- The rest of a text up to its end at once, as a text can be long (e.g. the project file since protocol 5.6).
				local stop = self.pending:find("\0", i, true)
				self:appendText(self.pending:sub(i, (stop or #self.pending + 1) - 1))
				i = stop or #self.pending + 1
				if stop then
					self:readByte("\0")
					i = i + 1
				end
				last = math.max(last, i - 1)
			else
				self:readByte(self.pending:sub(i, i))
				i = i + 1
			end
		end
		self.handled = self.handled + i - self.pendingPos
		self.pendingPos = i
		self.caughtUp = self.caughtUp or self.handled >= self.initialSize
		if os.clock() - started >= self.FRAME_BUDGET then
			break
		end
	end
	self.caughtUp = self.caughtUp or self.handled >= self.initialSize
	self:updateStatus()
end

---Shows the state of reading the log file on the bottom pane, once the server is connected: loading what the file contained
---when it was opened, catching up with a lot of data written at once, waiting for a tick, or connected.
function Communication:updateStatus()
	if self.readData.step ~= "function" and self.readData.step ~= "param" then
		return
	end
	local left = #self.pending - self.pendingPos + 1
	local text, color, tooltip
	if not self.caughtUp then
		local percent = math.floor(self.handled / math.max(self.initialSize or 1, 1) * 100)
		text, color = string.format("Wczytywanie %d%%", percent), {1, 1, 0}
		tooltip = string.format("Wczytano %d z %d KB logu `%s`.", math.floor(self.handled / 1024), math.floor((self.initialSize or 0) / 1024), tostring(self.logFile and self.logFile.path))
	elseif left > BACKLOG_SHOWN then
		text, color = string.format("Zaległe %d KB", math.ceil(left / 1024)), {1, 1, 0}
		tooltip = "Serwer zapisał naraz dużo danych, np. po postawieniu składu, i są one wczytywane."
	elseif self.lastTickAt and self:now() - self.lastTickAt > TICK_TIMEOUT then
		local seconds = math.floor(self:now() - self.lastTickAt)
		text, color = string.format("Brak taktu %d s", seconds), {1, 1, 0}
		tooltip = string.format("Serwer nie zapisał taktu od %d s. Symulator jest wyłączony, wstrzymany albo zajęty wykonywaniem komendy.", seconds)
	else
		text, color, tooltip = "Połączono!", {0, 1, 0}, "Plik: `" .. tostring(self.logFile and self.logFile.path) .. "`"
	end
	if text ~= self.shownStatus then
		self.shownStatus = text
		_UI.bottomPane:setStatus(text, color, tooltip)
	end
end

function Communication:readByte(b)
	local bv = string.byte(b)

	if self.readData.step == "unsupported" or self.readData.step == "invalid" then
		return
	elseif self.readData.step == "validate" then
		self.readData.byteCounter = self.readData.byteCounter + 1
		-- check if the byte is correct
		local expectedByte = Protocol.HEADER[self.readData.byteCounter]
		if bv ~= expectedByte then
			_Log.write("[COMMUNICATION] Verification failed! (" .. bv .. " != " .. expectedByte .. ")", Severity.ERROR)
			_UI.bottomPane:setStatus("Błąd! (Nagłówek)", {1, 0, 0}, "Plik `" .. tostring(self.logFile and self.logFile.path) .. "` nie jest plikiem logu serwera.")
			-- The rest of the file would fail the same way, so it is not read until the connection is made again.
			self.readData.step = "invalid"
			return
		end
		-- end validation once 4 bytes were read
		if self.readData.byteCounter == 4 then
			_Log.write("[COMMUNICATION] Verification successful!", Severity.INFO)
			self.readData.step = "version"
			self.readData.byteCounter = 0
		end
	elseif self.readData.step == "version" then
		self.readData.byteCounter = self.readData.byteCounter + 1
		self.version[self.readData.byteCounter] = bv
		-- end once 4 bytes were read
		if self.readData.byteCounter == 4 then
			_Log.write(string.format("[COMMUNICATION] Server version: %s.%s.%s/%s", self.version[1], self.version[2], self.version[3], self.version[4]), Severity.INFO)
			if not Protocol.canRead(self.version) then
				_Log.write(string.format("[COMMUNICATION] Unsupported server protocol version %s.%s, this client supports up to %s.%s. Update the client!", self.version[1], self.version[2], Protocol.VERSION[1], Protocol.VERSION[2]), Severity.ERROR)
				_UI.bottomPane:setStatus("Błąd! (Wersja)", {1, 0, 0}, string.format("Serwer używa protokołu %s.%s, a klient obsługuje najwyżej %s.%s. Zaktualizuj klienta!", self.version[1], self.version[2], Protocol.VERSION[1], Protocol.VERSION[2]))
				self.readData.step = "unsupported"
				return
			end
			-- The status is shown by `Communication:updateStatus()`. The time without a tick is counted from here until the first tick.
			self.lastTickAt = self:now()
			self.readData.step = "function"
		end
	elseif self.readData.step == "function" then
		local params = Protocol.MESSAGES[bv]
		if not params then
			_Log.write("[COMMUNICATION] Unknown function code: " .. tostring(bv) .. ", skipping to the next byte. Beware, this may break the whole program!", Severity.FAIL)
			return
		end

		if #params > 0 then -- don't read parameters if they don't exist
			self.readData.funcID = bv
			self.readData.step = "param"
			self.readData.params = {}
			self.readData.paramCounter = 1
			self.readData.byteCounter = 0
		else
			self:readCall(bv, {})
		end
	elseif self.readData.step == "param" then
		local messageParams = Protocol.MESSAGES[self.readData.funcID]
		local param = messageParams[self.readData.paramCounter]
		local size = Protocol.SIZES[param.type]
		local paramFinish = false

		if size then
			-- Integers come the highest byte first.
			self.readData.byteCounter = self.readData.byteCounter + 1
			local n = (self.readData.params[self.readData.paramCounter] or 0) * 256 + bv
			self.readData.params[self.readData.paramCounter] = n
			if self.readData.byteCounter == size then
				if param.type == "time" then
					self.readData.params[self.readData.paramCounter] = Protocol.decodeTime(n)
				elseif param.type == "id" then
					-- `Protocol.NO_ID` is never registered.
					self.readData.params[self.readData.paramCounter] = self.ids[param.kind][n]
				end
				paramFinish = true
			end

		else
			if bv == 0 then
				-- The text is joined only at its end, as joining it byte by byte would take a time growing with the square of its length.
				self.readData.params[self.readData.paramCounter] = table.concat(self.readData.text or {})
				self.readData.text = nil
				paramFinish = true
			else
				self:appendText(b)
			end
		end

		if paramFinish then
			if self.readData.paramCounter == #messageParams then -- check if this was the last parameter
				self.readData.step = "function"
				-- now pack all that together and execute in a separate function
				local params = {}
				for i, messageParam in ipairs(messageParams) do
					params[messageParam.name] = self.readData.params[i]
				end
				self:readCall(self.readData.funcID, params)
			else
				self.readData.paramCounter = self.readData.paramCounter + 1
				self.readData.byteCounter = 0
			end
		end
	end
end

---Returns whether the parser is in the middle of a text parameter, see `Communication:appendText()`.
---@return boolean
function Communication:isReadingText()
	if self.readData.step ~= "param" then
		return false
	end
	return Protocol.MESSAGES[self.readData.funcID][self.readData.paramCounter].type == "text"
end

---Adds the given piece to the text parameter being read. The pieces are joined when the text ends.
---@param piece string The piece, without the `0x00` byte which ends the text.
function Communication:appendText(piece)
	self.readData.text = self.readData.text or {}
	table.insert(self.readData.text, piece)
end

---Writes the call of a message to the log, unless the message is silent, registers its object, if it is an `INIT_*` one (see `Protocol.INIT_OPS`),
---under the next ID of its kind, and handles it.
---@param op integer The opcode of the message.
---@param params table<string, integer|string|Time> The parameters of the message, keyed by their names.
function Communication:readCall(op, params)
	local func, messageParams, kind = COM_FUNCTIONS[op], Protocol.MESSAGES[op], Protocol.INIT_KINDS[op]
	if not func.silent then
		local t = {}
		for i, param in ipairs(messageParams) do
			table.insert(t, param.name .. "=" .. tostring(params[param.name]))
		end
		_Log.write("[COMMUNICATION] Called function: " .. func.name .. "(" .. table.concat(t, ", ") .. ")", Severity.INFO)
	end
	if kind then
		table.insert(self.ids[kind], params[messageParams[1].name])
	end
	if func.handle then
		func.handle(self, params)
	end
end

---Highlights a tile, see `Protocol.HighlightType`.
---@param schematicID string? The shortcut of its schematic. Nothing happens if there is none.
---@param x integer The X position of the tile.
---@param y integer The Y position of the tile.
---@param type HighlightType The kind of the highlight.
function Communication:highlightTile(schematicID, x, y, type)
	local schematic = schematicID and _Project:getSchematic(schematicID)
	if schematic then
		schematic:highlightTile(x, y, type)
	end
end

---Returns whether the client is connected to a server: the log file of the server has been opened, and its header and version
---have been read and are supported. Until then, e.g. with a file which is not a log file of the server, or of a newer protocol,
---the server cannot be told anything.
---@return boolean
function Communication:isConnected()
	return self.logFile ~= nil and (self.readData.step == "function" or self.readData.step == "param")
end

---Sends a command to the server, writing it to its command file (see `CommandFileWriter`).
---If the client is not connected (see `Communication:isConnected()`), the command is not sent, and the user is told so,
---at most once every `REFUSED_NOTIFICATION_INTERVAL` seconds. Returns whether the command has been sent.
---@param command string The command.
---@return boolean
function Communication:sendCommand(command)
	if not self:isConnected() then
		_Log.write("[COMMUNICATION] Command not sent, not connected: " .. command, Severity.ERROR)
		local now = self:now()
		if not self.lastRefusedAt or now - self.lastRefusedAt >= REFUSED_NOTIFICATION_INTERVAL then
			self.lastRefusedAt = now
			_Notifications:post("Brak połączenia z serwerem! Polecenie nie zostało wysłane.", NotificationColor.RED)
		end
		return false
	end
	_Log.write("[COMMUNICATION] Command: " .. command, Severity.INFO)
	assert(self.commandFile):write(command)
	return true
end

return Communication