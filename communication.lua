local Severity = require("lua.core.Utils.LogSeverity")
local Protocol = require("lua.core.Protocol")
local NotificationColor = require("lua.core.Enums.NotificationColor")

local com = {}

---How long the reading of the log file may take in one frame, in seconds. What is left is read in the next frames,
---so that a big log file (e.g. on connecting) does not stop the interface.
com.FRAME_BUDGET = 0.008
---How many bytes are read between the checks of the time taken.
com.CHUNK_SIZE = 4096
---How many bytes left to read are shown as catching up, e.g. after the simulator has stood while spawning a trainset.
local BACKLOG_SHOWN = 64 * 1024
---After how many seconds without a tick of the server it is shown. The server sends one each second of the simulation time.
local TICK_TIMEOUT = 3
---How many seconds of real time pass at least between two notifications that a command has not been sent, so that a few clicks do not flood them.
local REFUSED_NOTIFICATION_INTERVAL = 2

---The sprites shown for the images which have none of their own (see `Protocol.IMAGE_NAMES`).
-- TODO: Shape signals should have their own sprites
local IMAGE_SPRITES = {sr1 = "s1", sr2 = "s2", sr3 = "s10"}

---A parameter of a message. An `"int"` takes `bytes` bytes, a `"time"` takes 3 bytes (see `Protocol.encodeTime()`),
---and a `"string"` ends with a `0x00` byte.
---@alias ComFunctionParam {name: string, type: "string"|"int"|"time", bytes: integer?}
---A message: its name (for the log), its parameters, whether its calls are left out of the log, and its handler,
---which gets the parameters keyed by their names. A message without a handler is only read, as the client does not need it.
---@alias ComFunction {name: string, params: ComFunctionParam[], silent: boolean?, handle: fun(params: table<string, any>)?}
---@type table<integer, ComFunction>
local COM_FUNCTIONS = {
	[Protocol.Op.PRINT] = {
		name = "debugPrint",
		params = {
			{name = "message", type = "string"}
		},
		handle = function(params)
			print("[LOG] " .. params.message)
		end,
	},
	[Protocol.Op.NOTIFY] = {
		name = "debugNotify",
		params = {
			{name = "color", type = "int", bytes = 1},
			{name = "message", type = "string"}
		},
		handle = function(params)
			if com.caughtUp then
				_Notifications:post(params.message, Protocol.decodeNotificationColor(params.color))
			else
				-- Do not display the notification if this is the initial read, as we might read a lot
				-- and we don't want to flood the user each time with trash content. This is not TikTok.
				print("[NOTIFICATION] " .. params.message)
			end
		end,
	},
	[Protocol.Op.HIGHLIGHT_TILE] = {
		name = "debugHighlightTile",
		params = {
			{name = "schematicID", type = "int", bytes = 2},
			{name = "x", type = "int", bytes = 1},
			{name = "y", type = "int", bytes = 1},
			{name = "type", type = "int", bytes = 1}
		},
		handle = function(params)
			-- Do not display the highlight when this is the initial read.
			if com.caughtUp then
				com.highlightTile(params.schematicID, params.x, params.y, params.type)
			end
		end,
	},
	[Protocol.Op.SET_RANDOM_SEED] = {
		name = "setRandomSeed",
		params = {
			{name = "seed", type = "string"}
		},
		handle = function(params)
			com.randomSeed = params.seed
		end,
	},
	[Protocol.Op.SET_SIM_TIME] = {
		name = "setSimTime",
		params = {
			{name = "time", type = "time"}
		},
		silent = true,
		handle = function(params)
			com.time = params.time
			_UI.bottomPane:setTime(params.time)
		end,
	},
	[Protocol.Op.SET_TRACK] = {
		name = "setTrack",
		params = {
			{name = "trackID", type = "int", bytes = 2},
			{name = "state", type = "int", bytes = 1}
		},
		handle = function(params)
			local track = _Obj:getTrack(com.ids.tracks[params.trackID])
			if track then
				local occupied, reserved = Protocol.decodeTrackState(params.state)
				track:setOccupied(occupied)
				track:setReserved(reserved)
			end
		end,
	},
	[Protocol.Op.SET_SWITCH] = {
		name = "setSwitch",
		params = {
			{name = "switchID", type = "int", bytes = 2},
			{name = "state", type = "int", bytes = 1}
		},
		handle = function(params)
			local switch = _Obj:getSwitch(com.ids.switches[params.switchID])
			if switch then
				local state, forced = Protocol.decodeSwitchState(params.state, com.version)
				switch:setState(state)
				switch:setForced(forced)
			end
		end,
	},
	[Protocol.Op.SET_SEMAPHORE] = {
		name = "setSemaphore",
		params = {
			{name = "semaphoreID", type = "int", bytes = 2},
			{name = "speed", type = "int", bytes = 1},
			{name = "nextSpeed", type = "int", bytes = 1},
			{name = "state", type = "int", bytes = 1}
		},
		handle = function(params)
			local semaphore = _Obj:getSemaphore(com.ids.semaphores[params.semaphoreID])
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
		params = {
			{name = "semaphoreID", type = "int", bytes = 2},
			{name = "signs", type = "int", bytes = 1}
		},
		handle = function(params)
			local semaphore = _Obj:getSemaphore(com.ids.semaphores[params.semaphoreID])
			if semaphore then
				local w24, w26 = Protocol.decodeSemaphoreSigns(params.signs)
				semaphore:setW24(w24)
				semaphore:setW26(w26)
			end
		end,
	},
	[Protocol.Op.SET_BLOCKADE] = {
		name = "setBlockade",
		params = {
			{name = "blockadeID", type = "int", bytes = 2},
			{name = "direction", type = "int", bytes = 1}
		},
		handle = function(params)
			local blockade = _Obj:getBlockade(com.ids.blockades[params.blockadeID])
			if blockade then
				-- The byte is the value of `BlockadeDirection`.
				blockade:setDirection(params.direction)
			end
		end,
	},
	-- The trains admitted onto the closed track of a blockade (since protocol 5.17), separated by commas.
	[Protocol.Op.SET_BLOCKADE_ADMITTED] = {
		name = "setBlockadeAdmitted",
		params = {
			{name = "blockadeID", type = "int", bytes = 2},
			{name = "trains", type = "string"}
		},
		handle = function(params)
			local blockade = _Obj:getBlockade(com.ids.blockades[params.blockadeID])
			if blockade then
				blockade:setAdmitted(params.trains ~= "" and _Utils.strSplit(params.trains, ",") or {})
			end
		end,
	},
	-- Whether the track of a blockade is closed (since protocol 5.14).
	[Protocol.Op.SET_BLOCKADE_CLOSED] = {
		name = "setBlockadeClosed",
		params = {
			{name = "blockadeID", type = "int", bytes = 2},
			{name = "closed", type = "int", bytes = 1}
		},
		handle = function(params)
			local blockade = _Obj:getBlockade(com.ids.blockades[params.blockadeID])
			if blockade then
				blockade:setClosed(params.closed == 1)
			end
		end,
	},
	[Protocol.Op.SET_TRACK_RESERVATION] = {
		name = "setTrackReservation",
		params = {
			{name = "trackID", type = "int", bytes = 2},
			{name = "semaphoreID", type = "int", bytes = 2}
		},
		handle = function(params)
			local track = _Obj:getTrack(com.ids.tracks[params.trackID])
			-- Semaphore ID 0 means that the reservation has been cancelled.
			local semaphore = _Obj:getSemaphore(com.ids.semaphores[params.semaphoreID])
			if track then
				track:setSemaphore(semaphore)
			end
		end,
	},
	[Protocol.Op.INC_TRACK_VEHICLE] = {
		name = "incTrackVehicle",
		params = {
			{name = "trackID", type = "int", bytes = 2},
			{name = "vehicleID", type = "int", bytes = 2}
		},
		handle = function(params)
			local track = _Obj:getTrack(com.ids.tracks[params.trackID])
			local vehicleN = params.vehicleID and com.ids.vehicles[params.vehicleID]
			if track and vehicleN then
				track:incVehicle(vehicleN)
			end
		end,
	},
	[Protocol.Op.DEC_TRACK_VEHICLE] = {
		name = "decTrackVehicle",
		params = {
			{name = "trackID", type = "int", bytes = 2},
			{name = "vehicleID", type = "int", bytes = 2}
		},
		handle = function(params)
			local track = _Obj:getTrack(com.ids.tracks[params.trackID])
			local vehicleN = params.vehicleID and com.ids.vehicles[params.vehicleID]
			if track and vehicleN then
				track:decVehicle(vehicleN)
			end
		end,
	},
	[Protocol.Op.SET_TIMETABLE] = {
		name = "setTimetable",
		params = {
			{name = "timetableID", type = "int", bytes = 2},
			{name = "category", type = "string"},
			{name = "name", type = "string"},
			{name = "line", type = "string"},
			{name = "stopCount", type = "int", bytes = 1}
		},
		handle = function(params)
			local timetable = _Obj:getTimetable(com.ids.timetables[params.timetableID])
			if timetable then
				-- The stop count is not needed, as the stops are sent one by one afterwards.
				timetable:setHeader(Protocol.decodeOptionalText(params.category), Protocol.decodeOptionalText(params.name), Protocol.decodeOptionalText(params.line))
			end
		end,
	},
	[Protocol.Op.SET_TIMETABLE_STOP] = {
		name = "setTimetableStop",
		params = {
			{name = "timetableID", type = "int", bytes = 2},
			{name = "index", type = "int", bytes = 1},
			{name = "name", type = "string"},
			{name = "track", type = "string"},
			{name = "arrival", type = "time"},
			{name = "departure", type = "time"},
			{name = "speed", type = "int", bytes = 1},
			{name = "km", type = "string"},
			{name = "tracks", type = "int", bytes = 1}
		},
		handle = function(params)
			local timetable = _Obj:getTimetable(com.ids.timetables[params.timetableID])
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
		params = {
			{name = "timetableID", type = "int", bytes = 2},
			{name = "index", type = "int", bytes = 1},
			{name = "arrivalAct", type = "time"},
			{name = "departureAct", type = "time"}
		},
		handle = function(params)
			local timetable = _Obj:getTimetable(com.ids.timetables[params.timetableID])
			if timetable then
				timetable:setStopProgress(params.index, params.arrivalAct, params.departureAct)
			end
		end,
	},
	[Protocol.Op.SET_TIMETABLE_CURRENT_STOP] = {
		name = "setTimetableCurrentStop",
		params = {
			{name = "timetableID", type = "int", bytes = 2},
			{name = "index", type = "int", bytes = 1}
		},
		handle = function(params)
			local timetable = _Obj:getTimetable(com.ids.timetables[params.timetableID])
			if timetable then
				timetable:setCurrentStation(params.index)
			end
		end,
	},
	[Protocol.Op.SET_VEHICLE_TIMETABLE] = {
		name = "setVehicleTimetable",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "timetableID", type = "int", bytes = 2}
		},
		handle = function(params)
			local vehicle = _Obj:getVehicle(com.ids.vehicles[params.vehicleID])
			if vehicle then
				-- ID 0 means no timetable, and it is never registered.
				vehicle:setTimetable(com.ids.timetables[params.timetableID])
			end
		end,
	},
	-- The vehicles of a train in their order, with its length (since protocol 5.11).
	[Protocol.Op.SET_TRAIN_CONSIST] = {
		name = "setTrainConsist",
		params = {
			{name = "timetableID", type = "int", bytes = 2},
			{name = "vehicles", type = "string"},
			{name = "length", type = "string"}
		},
		handle = function(params)
			local timetableID = com.ids.timetables[params.timetableID]
			if not timetableID then
				return
			end
			local vehicles = {}
			for i, entry in ipairs(Protocol.decodeConsist(params.vehicles)) do
				local vehicleID = com.ids.vehicles[entry.id]
				if vehicleID then
					table.insert(vehicles, {id = vehicleID, reversed = entry.reversed})
				end
			end
			_Obj:setTrainConsist(timetableID, vehicles, Protocol.decodeOptionalNumber(params.length))
		end,
	},
	-- What the server has got from the simulator and told it (since protocol 5.4), to replay a session outside the simulator.
	-- The client does not need it, so it is only read. These messages are many, so they are left out of the log.
	[Protocol.Op.SIM_EVENT] = {
		name = "simEvent",
		params = {
			{name = "eventID", type = "int", bytes = 2},
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "fromScenery", type = "int", bytes = 1}
		},
		silent = true,
	},
	[Protocol.Op.SIM_EVENT_END] = {
		name = "simEventEnd",
		params = {},
		silent = true,
	},
	[Protocol.Op.SIM_PROJECT_FILE] = {
		name = "simProjectFile",
		params = {
			{name = "path", type = "string"},
			{name = "contents", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.SCENERY_CALLBACK] = {
		name = "sceneryCallback",
		params = {
			{name = "name", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.SCENERY_CALLBACK_END] = {
		name = "sceneryCallbackEnd",
		params = {},
		silent = true,
	},
	[Protocol.Op.SCENERY_SCRIPT_RESUMED] = {
		name = "sceneryScriptResumed",
		params = {},
		silent = true,
	},
	[Protocol.Op.CLIENT_COMMAND] = {
		name = "clientCommand",
		params = {
			{name = "command", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.SIM_VEHICLE_NAME] = {
		name = "simVehicleName",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "name", type = "string"}
		},
		silent = true,
	},
	-- The name of a vehicle in the scenery (since protocol 5.9), shown instead of its ID. Few, one for each vehicle, so they are logged.
	[Protocol.Op.SIM_VEHICLE_SCENERY_NAME] = {
		name = "simVehicleSceneryName",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "name", type = "string"}
		},
		handle = function(params)
			local vehicle = _Obj:getVehicle(com.ids.vehicles[params.vehicleID])
			if vehicle then
				vehicle:setSceneryName(params.name)
			end
		end,
	},
	-- The length and the kind of drive of a vehicle, and what stands at an end of it (since protocol 5.11): only read.
	[Protocol.Op.SIM_VEHICLE_DATA] = {
		name = "simVehicleData",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "length", type = "string"},
			{name = "engineType", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.SIM_VEHICLE_COUPLER] = {
		name = "simVehicleCoupler",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "end", type = "int", bytes = 1},
			{name = "otherID", type = "int", bytes = 2},
			{name = "otherEnd", type = "int", bytes = 1},
			{name = "couplings", type = "string"}
		},
		silent = true,
	},
	-- The driver's cabs of a vehicle and the cab its driver sits in (since protocol 5.12), shown with the consist.
	[Protocol.Op.SIM_VEHICLE_CABS] = {
		name = "simVehicleCabs",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "cabs", type = "int", bytes = 1},
			{name = "occupied", type = "int", bytes = 1}
		},
		silent = true,
		handle = function(params)
			local vehicle = _Obj:getVehicle(com.ids.vehicles[params.vehicleID])
			if vehicle then
				vehicle:setCabs(params.cabs % 2 == 1, params.cabs >= 2, params.occupied > 0 and params.occupied - 1 or nil)
			end
		end,
	},
	-- The isolated circuit past an end of a vehicle (since protocol 5.13): only read.
	[Protocol.Op.SIM_VEHICLE_NEXT_ISOLATED] = {
		name = "simVehicleNextIsolated",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "end", type = "int", bytes = 1},
			{name = "name", type = "string"}
		},
		silent = true,
	},
	-- The length of an isolated circuit, as the simulator gives it (since protocol 5.16): the length of its track, if it is known.
	[Protocol.Op.SIM_ISOLATED_LENGTH] = {
		name = "simIsolatedLength",
		params = {
			{name = "name", type = "string"},
			{name = "length", type = "string"}
		},
		silent = true,
		handle = function(params)
			local track = _Obj:getTrack(params.name)
			if track then
				track.simLength = Protocol.decodeOptionalNumber(params.length)
			end
		end,
	},
	[Protocol.Op.SIM_MEMCELL_VALUE] = {
		name = "simMemcellValue",
		params = {
			{name = "name", type = "string"},
			{name = "str", type = "string"},
			{name = "num1", type = "string"},
			{name = "num2", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.SIM_EVENT_EXISTS] = {
		name = "simEventExists",
		params = {
			{name = "name", type = "string"},
			{name = "exists", type = "int", bytes = 1}
		},
		silent = true,
	},
	[Protocol.Op.DISPATCH_SIM_EVENT] = {
		name = "dispatchSimEvent",
		params = {
			{name = "eventID", type = "int", bytes = 2},
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "delay", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.SEND_VEHICLE_COMMAND] = {
		name = "sendVehicleCommand",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "str", type = "string"},
			{name = "num1", type = "string"},
			{name = "num2", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.UPDATE_SIM_MEMCELL] = {
		name = "updateSimMemcell",
		params = {
			{name = "name", type = "string"},
			{name = "str", type = "string"},
			{name = "num1", type = "string"},
			{name = "num2", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.SPAWN_TRAINSET] = {
		name = "spawnTrainset",
		params = {
			{name = "trainset", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.WRITE_SIM_FILE] = {
		name = "writeSimFile",
		params = {
			{name = "path", type = "string"},
			{name = "contents", type = "string"}
		},
		silent = true,
	},
	-- A timetable given to a vehicle as text (since protocol 5.10), in place of the file and the command `Timetable`.
	[Protocol.Op.SEND_VEHICLE_TIMETABLE] = {
		name = "sendVehicleTimetable",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "text", type = "string"},
			{name = "speed", type = "string"},
			{name = "shift", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.INIT_SIM_EVENT] = {
		name = "initSimEvent",
		params = {
			{name = "eventN", type = "string"}
		},
		silent = true,
	},
	[Protocol.Op.INIT_SCHEMATIC] = {
		name = "initSchematic",
		params = {
			{name = "schematicN", type = "string"}
		},
		handle = function(params)
			-- Only the ID is needed, e.g. to highlight a tile. The schematics themselves come from the project.
			com.initObject(com.ids.schematics, params.schematicN)
		end,
	},
	[Protocol.Op.INIT_TRACK] = {
		name = "initTrack",
		params = {
			{name = "trackN", type = "string"}
		},
		handle = function(params)
			com.initObject(com.ids.tracks, params.trackN)
			_Obj:addTrack(params.trackN)
		end,
	},
	[Protocol.Op.INIT_SWITCH] = {
		name = "initSwitch",
		params = {
			{name = "switchN", type = "string"}
		},
		handle = function(params)
			com.initObject(com.ids.switches, params.switchN)
			_Obj:addSwitch(params.switchN)
		end,
	},
	[Protocol.Op.INIT_SEMAPHORE] = {
		name = "initSemaphore",
		params = {
			{name = "semaphoreN", type = "string"},
			{name = "type", type = "int", bytes = 1}
		},
		handle = function(params)
			com.initObject(com.ids.semaphores, params.semaphoreN)
			_Obj:addSemaphore(params.semaphoreN, {type = params.type})
		end,
	},
	[Protocol.Op.INIT_BLOCKADE] = {
		name = "initBlockade",
		params = {
			{name = "blockadeN", type = "string"}
		},
		handle = function(params)
			com.initObject(com.ids.blockades, params.blockadeN)
			_Obj:addBlockade(params.blockadeN, {}) -- TODO: Fill in the blockade data?
		end,
	},
	[Protocol.Op.INIT_VEHICLE] = {
		name = "initVehicle",
		params = {
			{name = "vehicleN", type = "string"}
		},
		handle = function(params)
			com.initObject(com.ids.vehicles, params.vehicleN)
			_Obj:addVehicle(params.vehicleN)
		end,
	},
	[Protocol.Op.INIT_TIMETABLE] = {
		name = "initTimetable",
		params = {
			{name = "timetableN", type = "string"}
		},
		handle = function(params)
			com.initObject(com.ids.timetables, params.timetableN)
			_Obj:addTimetable(params.timetableN)
		end,
	},
	[Protocol.Op.NEXT_TICK] = {
		name = "nextTick",
		params = {},
		silent = true,
		handle = function(params)
			-- The server sends this once per second of the simulation time.
			com.lastTickAt = com.now()
		end,
	}
}

---@type string?
com.path = nil -- Full path to the log file that is being read
---@type file*?
com.file = nil -- The file handle to the current log file

-- The state of reading the log file, set by `com.reset()`.

---`true` if in failure state.
---@type boolean
com.fail = nil
---`false` while reading what the log file contained when it was opened, `true` for the data written since.
---Notifications and highlights are displayed only for the latter, so that a reconnection does not flood the user with old ones.
---@type boolean
com.caughtUp = nil
---Whether the missing log file has been reported already, so that it is not reported in every frame while waiting for it.
---@type boolean
com.fileMissingReported = nil
---The bytes read from the log file and not handled yet, from `pendingPos` on. See `com.FRAME_BUDGET`.
---@type string
com.pending = nil
---@type integer
com.pendingPos = nil
---How many bytes of the log file have been handled.
---@type integer
com.handled = nil
---How many bytes the log file had when it was first read. Until they are handled, the data is old, see `com.caughtUp`.
---@type integer?
com.initialSize = nil
---When the last tick of the server (or the connection) has been read, see `com.now()`.
---@type number?
com.lastTickAt = nil
---The status last shown on the bottom pane by `com.updateStatus()`, so that it is not set again in every frame.
---The texts are short, as the label is narrow; the tooltips tell more.
---@type string?
com.shownStatus = nil

---Contains all byte parsing state.
---
---`step` is one of the following:
--- - `"validate"` - Checks the header (bytes 1-4)
--- - `"version"` - Fetches the version (bytes 5-8) and puts them into `com.version`
--- - `"function"` - Fetches the function byte (`COM_FUNCTIONS`)
--- - `"param"` - Fetches the function parameters based on the list of parameters
--- - `"unsupported"` - The server uses a newer protocol version than this client supports. All further bytes are ignored.
--- - `"invalid"` - The file does not start with the expected header, so it is not a log file of the server. All further bytes are ignored.
---`text` holds the pieces of the text parameter being read, see `com.appendText()`.
---@type {step: "validate"|"version"|"function"|"param"|"unsupported"|"invalid", byteCounter: integer, funcID: integer?, params: (integer|string|Time)[]?, paramCounter: integer?, text: string[]?}
com.readData = nil

---Version data as read from the log file.
---@type [integer, integer, integer, integer]
com.version = nil
---The simulation time, as last sent by the server, or `nil` if it has not sent it (yet, or before protocol 5.4).
---@type Time?
com.time = nil
---The seed of the random decisions of the session, as sent by the server, or `nil` if it has not sent it.
---@type string?
com.randomSeed = nil
---Maps the IDs of the objects to their names. The IDs of each type of objects go from 1 up, in the order the objects are registered.
---@alias ComIDToName table<integer, string>
---@type {schematics: ComIDToName, tracks: ComIDToName, switches: ComIDToName, semaphores: ComIDToName, blockades: ComIDToName, vehicles: ComIDToName, timetables: ComIDToName}
com.ids = nil

---Resets the state of reading the log file, so that a log file can be read from its start.
function com.reset()
	com.fail = false
	com.caughtUp = false
	com.fileMissingReported = false
	com.readData = {step = "validate", byteCounter = 0}
	com.version = {0, 0, 0, 0}
	com.ids = {schematics = {}, tracks = {}, switches = {}, semaphores = {}, blockades = {}, vehicles = {}, timetables = {}}
	com.time = nil
	com.randomSeed = nil
	com.pending = ""
	com.pendingPos = 1
	com.handled = 0
	com.initialSize = nil
	com.lastTickAt = nil
	com.shownStatus = nil
end
com.reset()

---Returns the real time in seconds, for the time since the last tick of the server.
---@return number
function com.now()
	local time = love and love.timer and love.timer.getTime and love.timer.getTime()
	return type(time) == "number" and time or os.time()
end

---Initializes the communication with the server.
---@param path string Path to the MaSzyna's main directory where the server runs. if `findRecent` is true. Must have a trailing slash if `findRecent` is `true`. If `findRecent` is `false`, specifies the path to the `.dsl` log file.
---@param findRecent boolean If `true`, `path` is the path to the main MaSzyna directory. From there, the DSL log file path is extracted from the `log.txt` file which should be the current simulator session.
function com.init(path, findRecent)
	_Obj:clear()
	com.reset()
	if findRecent then
		com.path = com.findMostRecentLogFile(path)
		if com.path then
			_Log.write("[COMMUNICATION] Log file: " .. com.path, Severity.INFO)
		else
			com.fail = true
			_Log.write("[COMMUNICATION] Log file: " .. path .. "log.txt does not contain log file information. Are you starting the simulator right now?", Severity.ERROR)
			return
		end
	else
		com.path = path
	end
	-- The connection is established once the header and the version of the file have been read.
	_UI.bottomPane:setStatus("Łączenie...", {1, 1, 0}, "Plik: `" .. com.path .. "`")
	_UI.bottomPane:setTime(nil)
	-- Close the previously opened log file.
	if com.file then
		com.file:close()
		com.file = nil
	end
	com.readBytesFromLog()
	_UI:onComInit()
end

function com.update(dt)
	if com.fail then
		return
	end
	if com.path then
		com.readBytesFromLog()
		_UI:onComUpdated()
	end
end

---Returns the path to the log file based on what's in the `log.txt` file in the main simulator directory.
---If the log doesn't exist or has no traces of Lua Dispatcher running, returns `nil`.
---@param path string Path to the main simulator directory.
---@return string?
function com.findMostRecentLogFile(path)
	local logPath = path .. "log.txt"
	local log = _Utils.loadFile(logPath)
	if not log then
		-- Possibly incorrect simulator path (or the simulator has never been started yet).
		_Log.write("File not found: " .. logPath, Severity.FAIL)
		_UI.bottomPane:setStatus("Błąd! (Log)", {1, 0, 0}, "Brak pliku `" .. logPath .. "`")
		return
	end
	local line = _Utils.strFindLine(log, "lua: log: LuaDispatcher -> [INFO] [COMMUNICATION] File Name:")
	if line then
		-- Take everything after the label, as the file name contains the scenario name, which can contain spaces.
		-- Trailing whitespace is dropped too: log.txt contains Windows-esque \r\n line endings. But only sometimes.
		local filename = line:match("File Name: (.-)%s*$")
		if filename and filename ~= "" then
			return path .. filename
		end
	end
	_Log.write("File " .. logPath .. " doesn't appear to have launched Lua Dispatcher!", Severity.FAIL)
	_UI.bottomPane:setStatus("Błąd! (Log)", {1, 0, 0}, "Plik `" .. logPath .. "` nie zawiera informacji o uruchomieniu Lua Dispatchera.")
end

function com.readBytesFromLog()
	assert(com.path, "Call `com.init()` first.")
	if not com.file then
		-- Attempt to open the file.
		com.file = io.open(com.path, "rb")
		if not com.file then
			-- This is checked in every frame, so it is reported only once.
			if not com.fileMissingReported then
				_Log.write("[COMMUNICATION] Log file not found, waiting for it", Severity.FAIL)
				_UI.bottomPane:setStatus("Oczekiwanie...", {1, 1, 0}, "Oczekiwanie na start serwera, log: `" .. com.path .. "`")
				com.fileMissingReported = true
			end
			return
		end
	end
	local bytes = com.file:read("*a")
	if #bytes > 0 then
		_Log.write("[COMMUNICATION] Read " .. #bytes .. " bytes", Severity.INFO)
		-- Drop what has been handled already, so that the pending data does not keep growing.
		com.pending = com.pending:sub(com.pendingPos) .. bytes
		com.pendingPos = 1
	end
	-- What the file contains when it is first read is old; what comes later is new.
	com.initialSize = com.initialSize or #com.pending
	local started = os.clock()
	while com.pendingPos <= #com.pending do
		local i = com.pendingPos
		local last = math.min(i + com.CHUNK_SIZE - 1, #com.pending)
		while i <= last do
			if com.isReadingText() then
				-- The rest of a text up to its end at once, as a text can be long (e.g. the project file since protocol 5.6).
				local stop = com.pending:find("\0", i, true)
				com.appendText(com.pending:sub(i, (stop or #com.pending + 1) - 1))
				i = stop or #com.pending + 1
				if stop then
					com.readByte("\0")
					i = i + 1
				end
				last = math.max(last, i - 1)
			else
				com.readByte(com.pending:sub(i, i))
				i = i + 1
			end
		end
		com.handled = com.handled + i - com.pendingPos
		com.pendingPos = i
		com.caughtUp = com.caughtUp or com.handled >= com.initialSize
		if os.clock() - started >= com.FRAME_BUDGET then
			break
		end
	end
	com.caughtUp = com.caughtUp or com.handled >= com.initialSize
	com.updateStatus()
end

---Shows the state of reading the log file on the bottom pane, once the server is connected: loading what the file contained
---when it was opened, catching up with a lot of data written at once, waiting for a tick, or connected.
function com.updateStatus()
	if com.readData.step ~= "function" and com.readData.step ~= "param" then
		return
	end
	local left = #com.pending - com.pendingPos + 1
	local text, color, tooltip
	if not com.caughtUp then
		local percent = math.floor(com.handled / math.max(com.initialSize or 1, 1) * 100)
		text, color = string.format("Wczytywanie %d%%", percent), {1, 1, 0}
		tooltip = string.format("Wczytano %d z %d KB logu `%s`.", math.floor(com.handled / 1024), math.floor((com.initialSize or 0) / 1024), tostring(com.path))
	elseif left > BACKLOG_SHOWN then
		text, color = string.format("Zaległe %d KB", math.ceil(left / 1024)), {1, 1, 0}
		tooltip = "Serwer zapisał naraz dużo danych, np. po postawieniu składu, i są one wczytywane."
	elseif com.lastTickAt and com.now() - com.lastTickAt > TICK_TIMEOUT then
		local seconds = math.floor(com.now() - com.lastTickAt)
		text, color = string.format("Brak taktu %d s", seconds), {1, 1, 0}
		tooltip = string.format("Serwer nie zapisał taktu od %d s. Symulator jest wyłączony, wstrzymany albo zajęty wykonywaniem komendy.", seconds)
	else
		text, color, tooltip = "Połączono!", {0, 1, 0}, "Plik: `" .. tostring(com.path) .. "`"
	end
	if text ~= com.shownStatus then
		com.shownStatus = text
		_UI.bottomPane:setStatus(text, color, tooltip)
	end
end

function com.readByte(b)
	local bv = string.byte(b)

	if com.readData.step == "unsupported" or com.readData.step == "invalid" then
		return
	elseif com.readData.step == "validate" then
		com.readData.byteCounter = com.readData.byteCounter + 1
		-- check if the byte is correct
		local expectedByte = Protocol.HEADER[com.readData.byteCounter]
		if bv ~= expectedByte then
			_Log.write("[COMMUNICATION] Verification failed! (" .. bv .. " != " .. expectedByte .. ")", Severity.ERROR)
			_UI.bottomPane:setStatus("Błąd! (Nagłówek)", {1, 0, 0}, "Plik `" .. tostring(com.path) .. "` nie jest plikiem logu serwera.")
			-- The rest of the file would fail the same way, so it is not read until the connection is made again.
			com.readData.step = "invalid"
			return
		end
		-- end validation once 4 bytes were read
		if com.readData.byteCounter == 4 then
			_Log.write("[COMMUNICATION] Verification successful!", Severity.INFO)
			com.readData.step = "version"
			com.readData.byteCounter = 0
		end
	elseif com.readData.step == "version" then
		com.readData.byteCounter = com.readData.byteCounter + 1
		com.version[com.readData.byteCounter] = bv
		-- end once 4 bytes were read
		if com.readData.byteCounter == 4 then
			_Log.write(string.format("[COMMUNICATION] Server version: %s.%s.%s/%s", com.version[1], com.version[2], com.version[3], com.version[4]), Severity.INFO)
			if not Protocol.canRead(com.version) then
				_Log.write(string.format("[COMMUNICATION] Unsupported server protocol version %s.%s, this client supports up to %s.%s. Update the client!", com.version[1], com.version[2], Protocol.VERSION[1], Protocol.VERSION[2]), Severity.ERROR)
				_UI.bottomPane:setStatus("Błąd! (Wersja)", {1, 0, 0}, string.format("Serwer używa protokołu %s.%s, a klient obsługuje najwyżej %s.%s. Zaktualizuj klienta!", com.version[1], com.version[2], Protocol.VERSION[1], Protocol.VERSION[2]))
				com.readData.step = "unsupported"
				return
			end
			-- The status is shown by `com.updateStatus()`. The time without a tick is counted from here until the first tick.
			com.lastTickAt = com.now()
			com.readData.step = "function"
		end
	elseif com.readData.step == "function" then
		local func = COM_FUNCTIONS[bv]
		if not func then
			_Log.write("[COMMUNICATION] Unknown function code: " .. tostring(bv) .. ", skipping to the next byte. Beware, this may break the whole program!", Severity.FAIL)
			return
		end

		if #func.params > 0 then -- don't read parameters if they don't exist
			com.readData.funcID = bv
			com.readData.step = "param"
			com.readData.params = {}
			com.readData.paramCounter = 1
			com.readData.byteCounter = 0
		else
			com.readCall(func, {})
		end
	elseif com.readData.step == "param" then
		local func = COM_FUNCTIONS[com.readData.funcID]
		local param = func.params[com.readData.paramCounter]
		local paramFinish = false

		if param.type == "int" or param.type == "time" then
			-- Integers come the highest byte first.
			com.readData.byteCounter = com.readData.byteCounter + 1
			local n = (com.readData.params[com.readData.paramCounter] or 0) * 256 + bv
			com.readData.params[com.readData.paramCounter] = n
			if com.readData.byteCounter == (param.type == "time" and 3 or param.bytes) then
				if param.type == "time" then
					com.readData.params[com.readData.paramCounter] = Protocol.decodeTime(n)
				end
				paramFinish = true
			end

		elseif param.type == "string" then
			if bv == 0 then
				-- The text is joined only at its end, as joining it byte by byte would take a time growing with the square of its length.
				com.readData.params[com.readData.paramCounter] = table.concat(com.readData.text or {})
				com.readData.text = nil
				paramFinish = true
			else
				com.appendText(b)
			end
		end

		if paramFinish then
			if com.readData.paramCounter == #func.params then -- check if this was the last parameter
				com.readData.step = "function"
				-- now pack all that together and execute in a separate function
				local params = {}
				for i, param in ipairs(func.params) do
					params[param.name] = com.readData.params[i]
				end
				com.readCall(func, params)
			else
				com.readData.paramCounter = com.readData.paramCounter + 1
				com.readData.byteCounter = 0
			end
		end
	end
end

---Returns whether the parser is in the middle of a text parameter, see `com.appendText()`.
---@return boolean
function com.isReadingText()
	if com.readData.step ~= "param" then
		return false
	end
	local param = COM_FUNCTIONS[com.readData.funcID].params[com.readData.paramCounter]
	return param.type == "string"
end

---Adds the given piece to the text parameter being read. The pieces are joined when the text ends.
---@param piece string The piece, without the `0x00` byte which ends the text.
function com.appendText(piece)
	com.readData.text = com.readData.text or {}
	table.insert(com.readData.text, piece)
end

---Writes the call of a message to the log, unless the message is silent, and handles it.
---@param func ComFunction The message.
---@param params table<string, integer|string|Time> The parameters of the message, keyed by their names.
function com.readCall(func, params)
	if not func.silent then
		local t = {}
		for i, param in ipairs(func.params) do
			table.insert(t, param.name .. "=" .. tostring(params[param.name]))
		end
		_Log.write("[COMMUNICATION] Called function: " .. func.name .. "(" .. table.concat(t, ", ") .. ")", Severity.INFO)
	end
	if func.handle then
		func.handle(params)
	end
end

---Registers an object of the server under the next ID of its type.
---@param idTable ComIDToName The IDs of that type of objects.
---@param name string The name of the object.
function com.initObject(idTable, name)
	table.insert(idTable, name)
end

function com.highlightTile(schematicID, x, y, type)
	local schematic = _Project:getSchematic(com.ids.schematics[schematicID])
	if schematic then
		schematic:highlightTile(x, y, type)
	end
end

---When the user has last been told that a command has not been sent, see `com.sendCommand()`.
---@type number?
com.lastRefusedAt = nil

---Returns whether the client is connected to a server: the log file of the server has been opened, and its header and version
---have been read and are supported. Until then, e.g. with a file which is not a log file of the server, or of a newer protocol,
---the server cannot be told anything.
---@return boolean
function com.isConnected()
	return com.path ~= nil and (com.readData.step == "function" or com.readData.step == "param")
end

---Sends a command to the server, writing it to the command file next to its log file, which the server reads.
---If the client is not connected (see `com.isConnected()`), the command is not sent, and the user is told so,
---at most once every `REFUSED_NOTIFICATION_INTERVAL` seconds. Returns whether the command has been sent.
---@param command string The command.
---@return boolean
function com.sendCommand(command)
	if not com.isConnected() then
		_Log.write("[COMMUNICATION] Command not sent, not connected: " .. command, Severity.ERROR)
		local now = com.now()
		if not com.lastRefusedAt or now - com.lastRefusedAt >= REFUSED_NOTIFICATION_INTERVAL then
			com.lastRefusedAt = now
			_Notifications:post("Brak połączenia z serwerem! Polecenie nie zostało wysłane.", NotificationColor.RED)
		end
		return false
	end
	_Log.write("[COMMUNICATION] Command: " .. command, Severity.INFO)
	local spl = _Utils.strSplit(com.path, "/")
	spl[#spl] = nil
	local commandFilePath = _Utils.strJoin(spl, "/") .. "/command.txt"
	_Utils.saveFile(commandFilePath, command .. "\n", true)
	return true
end

return com