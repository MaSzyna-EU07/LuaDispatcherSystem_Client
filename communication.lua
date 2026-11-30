local Severity = require("lua.core.Utils.LogSeverity")
local Time = require("lua.core.Time")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")
local Speed = require("lua.core.Enums.Speed")

local com = {}

---@type [integer, integer, integer, integer]
local COM_VALIDATION_KEY = {0x70, 0xA0, 0xE0, 0x07}
---The newest protocol version this client can read: major, minor.
---Servers with a different major version or a newer minor version may send opcodes this client does not know,
---and as the opcodes do not carry their length, these cannot be skipped.
---@type [integer, integer]
local COM_SUPPORTED_VERSION = {5, 3}

---@alias ComFunctionParam {name: string, type: "string"|"int"|"time", bytes: integer?}
---@alias ComFunction {name: string, params: ComFunctionParam[], silent: boolean?}
---@type table<integer, ComFunction>
local COM_FUNCTIONS = {
	[0x01] = {
		name = "debugPrint",
		params = {
			{name = "message", type = "string"}
		}
	},
	[0x02] = {
		name = "debugNotify",
		params = {
			{name = "color", type = "int", bytes = 1},
			{name = "message", type = "string"}
		}
	},
	[0x03] = {
		name = "debugHighlightTile",
		params = {
			{name = "stationID", type = "int", bytes = 2},
			{name = "x", type = "int", bytes = 1},
			{name = "y", type = "int", bytes = 1},
			{name = "type", type = "int", bytes = 1}
		}
	},
	[0x12] = {
		name = "setTrack",
		params = {
			{name = "trackID", type = "int", bytes = 2},
			{name = "state", type = "int", bytes = 1}
		}
	},
	[0x13] = {
		name = "setSwitch",
		params = {
			{name = "switchID", type = "int", bytes = 2},
			{name = "state", type = "int", bytes = 1}
		}
	},
	[0x14] = {
		name = "setSemaphore",
		params = {
			{name = "semaphoreID", type = "int", bytes = 2},
			{name = "speed", type = "int", bytes = 1},
			{name = "nextSpeed", type = "int", bytes = 1},
			{name = "state", type = "int", bytes = 1}
		}
	},
	[0x15] = {
		name = "setBlockade",
		params = {
			{name = "blockadeID", type = "int", bytes = 2},
			{name = "direction", type = "int", bytes = 1}
		}
	},
	[0x21] = {
		name = "setTrackReservation",
		params = {
			{name = "trackID", type = "int", bytes = 2},
			{name = "semaphoreID", type = "int", bytes = 2}
		}
	},
	[0x24] = {
		name = "incTrackVehicle",
		params = {
			{name = "trackID", type = "int", bytes = 2},
			{name = "vehicleID", type = "int", bytes = 2}
		}
	},
	[0x25] = {
		name = "decTrackVehicle",
		params = {
			{name = "trackID", type = "int", bytes = 2},
			{name = "vehicleID", type = "int", bytes = 2}
		}
	},
	[0x30] = {
		name = "setTimetable",
		params = {
			{name = "timetableID", type = "int", bytes = 2},
			{name = "category", type = "string"},
			{name = "name", type = "string"},
			{name = "line", type = "string"},
			{name = "stopCount", type = "int", bytes = 1}
		}
	},
	[0x31] = {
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
		}
	},
	[0x32] = {
		name = "setTimetableStopProgress",
		params = {
			{name = "timetableID", type = "int", bytes = 2},
			{name = "index", type = "int", bytes = 1},
			{name = "arrivalAct", type = "time"},
			{name = "departureAct", type = "time"}
		}
	},
	[0x33] = {
		name = "setTimetableCurrentStop",
		params = {
			{name = "timetableID", type = "int", bytes = 2},
			{name = "index", type = "int", bytes = 1}
		}
	},
	[0x34] = {
		name = "setVehicleTimetable",
		params = {
			{name = "vehicleID", type = "int", bytes = 2},
			{name = "timetableID", type = "int", bytes = 2}
		}
	},
	[0xF0] = {
		name = "initStation",
		params = {
			{name = "stationN", type = "string"}
		}
	},
	[0xF2] = {
		name = "initTrack",
		params = {
			{name = "trackN", type = "string"}
		}
	},
	[0xF3] = {
		name = "initSwitch",
		params = {
			{name = "switchN", type = "string"}
		}
	},
	[0xF4] = {
		name = "initSemaphore",
		params = {
			{name = "semaphoreN", type = "string"},
			{name = "type", type = "int", bytes = 1}
		}
	},
	[0xF5] = {
		name = "initBlockade",
		params = {
			{name = "blockadeN", type = "string"}
		}
	},
	[0xF6] = {
		name = "initVehicle",
		params = {
			{name = "vehicleN", type = "string"}
		}
	},
	[0xF7] = {
		name = "initTimetable",
		params = {
			{name = "timetableN", type = "string"}
		}
	},
	[0xFF] = {
		name = "nextTick",
		params = {},
		silent = true
	}
}
local COM_IMAGES = {
	[0x00] = "uszk",
	[0x01] = "s1",
	[0x02] = "s2",
	[0x03] = "s3",
	[0x04] = "s4",
	[0x05] = "s5",
	[0x06] = "s6",
	[0x07] = "s7",
	[0x08] = "s8",
	[0x09] = "s9",
	[0x0A] = "s10",
	[0x0B] = "s11",
	[0x0C] = "s12",
	[0x0D] = "s13",
	[0x21] = "s1a",
	[0x2A] = "s10a",
	[0x2B] = "s11a",
	[0x2C] = "s12a",
	[0x2D] = "s13a",
	[0x41] = "s1", -- TODO: Shape signals should have their own sprites
	[0x42] = "s2",
	[0x43] = "s10",
	[0x80] = "ms1",
	[0x81] = "ms2",
	[0xFF] = "sz"
}

local COM_BLOCKADES = {
	[0x00] = BlockadeDirection.FORWARD,
	[0x01] = BlockadeDirection.BACKWARD,
	[0xFF] = BlockadeDirection.OFF
}

---@type string?
com.path = nil -- Full path to the log file that is being read
---@type file*?
com.file = nil -- The file handle to the current log file
com.fail = false -- `true` if in failure state
---`false` while reading what the log file contained when it was opened, `true` for the data written since.
---Notifications and highlights are displayed only for the latter, so that a reconnection does not flood the user with old ones.
com.caughtUp = false
---Whether the missing log file has been reported already, so that it is not reported in every frame while waiting for it.
com.fileMissingReported = false

---Contains all byte parsing state.
---
---`step` is one of the following:
--- - `"validate"` - Checks the header (bytes 1-4)
--- - `"version"` - Fetches the version (bytes 5-8) and puts them into `com.version`
--- - `"function"` - Fetches the function byte (`COM_FUNCTIONS`)
--- - `"param"` - Fetches the function parameters based on the list of parameters
--- - `"unsupported"` - The server uses a newer protocol version than this client supports. All further bytes are ignored.
--- - `"invalid"` - The file does not start with the expected header, so it is not a log file of the server. All further bytes are ignored.
---@type {step: "validate"|"version"|"function"|"param"|"unsupported"|"invalid", byteCounter: integer, funcID: integer?, params: (integer|string|Time)[]?, paramCounter: integer?}
com.readData = {step = "validate", byteCounter = 0}

---@type [integer, integer, integer, integer]
com.version = {0, 0, 0, 0} -- Version data as read from the log file
---@alias ComIDToName table<integer, string>
---@type {stations: ComIDToName, tracks: ComIDToName, switches: ComIDToName, semaphores: ComIDToName, blockades: ComIDToName, vehicles: ComIDToName, timetables: ComIDToName}
com.ids = {stations = {}, tracks = {}, switches = {}, semaphores = {}, blockades = {}, vehicles = {}, timetables = {}} -- Maps IDs to object names
---@type {stations: integer, tracks: integer, switches: integer, semaphores: integer, blockades: integer, vehicles: integer}
com.counters = {} -- How many objects of each type have been initialized

---Initializes the communication with the server.
---@param path string Path to the MaSzyna's main directory where the server runs. if `findRecent` is true. Must have a trailing slash if `findRecent` is `true`. If `findRecent` is `false`, specifies the path to the `.dsl` log file.
---@param findRecent boolean If `true`, `path` is the path to the main MaSzyna directory. From there, the DSL log file path is extracted from the `log.txt` file which should be the current simulator session.
function com.init(path, findRecent)
	_Obj:clear()
	com.caughtUp = false
	com.fileMissingReported = false
	com.readData = {step = "validate", byteCounter = 0}
	com.ids = {stations = {}, tracks = {}, switches = {}, semaphores = {}, blockades = {}, vehicles = {}, timetables = {}}
	com.counters = {}
	com.version = {0, 0, 0, 0}
	com.fail = false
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
	for i = 1, #bytes do
		com.readByte(bytes:sub(i, i))
	end
	if #bytes > 0 then
		_Log.write("[COMMUNICATION] Read " .. #bytes .. " bytes", Severity.INFO)
	end
	-- Everything the file contained has been read: the following data is new.
	com.caughtUp = true
end

function com.readByte(b)
	local bv = string.byte(b)

	if com.readData.step == "unsupported" or com.readData.step == "invalid" then
		return
	elseif com.readData.step == "validate" then
		com.readData.byteCounter = com.readData.byteCounter + 1
		-- check if the byte is correct
		local expectedByte = COM_VALIDATION_KEY[com.readData.byteCounter]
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
			if com.version[1] ~= COM_SUPPORTED_VERSION[1] or com.version[2] > COM_SUPPORTED_VERSION[2] then
				_Log.write(string.format("[COMMUNICATION] Unsupported server protocol version %s.%s, this client supports up to %s.%s. Update the client!", com.version[1], com.version[2], COM_SUPPORTED_VERSION[1], COM_SUPPORTED_VERSION[2]), Severity.ERROR)
				_UI.bottomPane:setStatus("Błąd! (Wersja)", {1, 0, 0}, string.format("Serwer używa protokołu %s.%s, a klient obsługuje najwyżej %s.%s. Zaktualizuj klienta!", com.version[1], com.version[2], COM_SUPPORTED_VERSION[1], COM_SUPPORTED_VERSION[2]))
				com.readData.step = "unsupported"
				return
			end
			_UI.bottomPane:setStatus("Połączono!", {0, 1, 0}, "Plik: `" .. tostring(com.path) .. "`")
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
			com.readCall(func.name, {}, func.silent)
		end
	elseif com.readData.step == "param" then
		local func = COM_FUNCTIONS[com.readData.funcID]
		local param = func.params[com.readData.paramCounter]
		local paramFinish = false

		if param.type == "int" then
			com.readData.byteCounter = com.readData.byteCounter + 1
			if not com.readData.params[com.readData.paramCounter] then
				com.readData.params[com.readData.paramCounter] = 0
			end
			com.readData.params[com.readData.paramCounter] = com.readData.params[com.readData.paramCounter] + (bv * (256 ^ (param.bytes - com.readData.byteCounter)))
			if com.readData.byteCounter == param.bytes then
				paramFinish = true -- if read all the bytes, finish
			end

		elseif param.type == "time" then
			-- Time is always sent as 3 bytes: the number of seconds since 00:00 of day 0, or FF FF FF if there is no time.
			com.readData.byteCounter = com.readData.byteCounter + 1
			local seconds = (com.readData.params[com.readData.paramCounter] or 0) * 256 + bv
			com.readData.params[com.readData.paramCounter] = seconds
			if com.readData.byteCounter == 3 then
				-- `Time` normalizes the seconds into days, hours, minutes and seconds.
				com.readData.params[com.readData.paramCounter] = seconds ~= 0xFFFFFF and Time({s = seconds}) or nil
				paramFinish = true
			end

		elseif param.type == "string" then
			if not com.readData.params[com.readData.paramCounter] then
				com.readData.params[com.readData.paramCounter] = ""
			end
			if bv == 0 then
				paramFinish = true -- if noticed a string terminator, finish
			else
				com.readData.params[com.readData.paramCounter] = com.readData.params[com.readData.paramCounter] .. b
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
				com.readCall(func.name, params, func.silent)
			else
				com.readData.paramCounter = com.readData.paramCounter + 1
				com.readData.byteCounter = 0
			end
		end
	end
end

function com.readCall(name, params, silent)
	local t = ""
	for paramN, param in pairs(params) do
		if t ~= "" then
			t = t .. ", "
		end
		t = t .. paramN .. "=" .. tostring(param)
	end
	if not silent then
		_Log.write("[COMMUNICATION] Called function: " .. name .. "(" .. t .. ")", Severity.INFO)
	end

	if name == "nextTick" then
		-- Nothing to do yet. The server sends this once per second.
	elseif name == "debugPrint" then
		print("[LOG] " .. params.message)
	elseif name == "debugNotify" then
		if com.caughtUp then
			_Notifications:post(params.message, NotificationColorID[params.color])
		else
			-- Do not display the notification if this is the initial read, as we might read a lot
			-- and we don't want to flood the user each time with trash content. This is not TikTok.
			print("[NOTIFICATION] " .. params.message)
		end
	elseif name == "debugHighlightTile" then
		-- Do not display the highlight when this is the initial read.
		if com.caughtUp then
			com.highlightTile(params.stationID, params.x, params.y, params.type)
		end
	elseif name == "initStation" then
		com.initObject(com.ids.stations, "station", params.stationN)
		_Obj:addStation(params.stationN)
	elseif name == "initTrack" then
		com.initObject(com.ids.tracks, "track", params.trackN)
		_Obj:addTrack(params.trackN)
	elseif name == "initSwitch" then
		com.initObject(com.ids.switches, "switch", params.switchN)
		_Obj:addSwitch(params.switchN)
	elseif name == "initSemaphore" then
		com.initObject(com.ids.semaphores, "semaphore", params.semaphoreN)
		_Obj:addSemaphore(params.semaphoreN, {type = params.type})
	elseif name == "initBlockade" then
		com.initObject(com.ids.blockades, "blockade", params.blockadeN)
		_Obj:addBlockade(params.blockadeN, {}) -- TODO: Fill in the blockade data?
	elseif name == "initVehicle" then
		com.initObject(com.ids.vehicles, "vehicle", params.vehicleN)
		_Obj:addVehicle(params.vehicleN)
	elseif name == "setTrack" then
		local track = _Obj:getTrack(com.ids.tracks[params.trackID])
		if track then
			track:setOccupied(_Utils.getBit(params.state, 1))
			track:setReserved(_Utils.getBit(params.state, 2))
		end
	elseif name == "setSwitch" then
		local switch = _Obj:getSwitch(com.ids.switches[params.switchID])
		if switch then
			local state = _Utils.getBit(params.state, 1)
			-- Before protocol 5.2, the state bit was set for the "-" position.
			if com.version[1] == 5 and com.version[2] < 2 then
				state = not state
			end
			switch:setState(state)
			switch:setForced(_Utils.getBit(params.state, 5))
		end
	elseif name == "setSemaphore" then
		local semaphore = _Obj:getSemaphore(com.ids.semaphores[params.semaphoreID])
		if semaphore then
			local speed = com.byteToSpeed(params.speed, false)
			if speed then
				semaphore:setSpeed(speed)
			else
				-- A semaphore always has a speed, so the server never sends none here.
				_Log.write(string.format("[COMMUNICATION] No speed received for semaphore %s, keeping the previous one", semaphore.id), Severity.ERROR)
			end
			semaphore:setNext(com.byteToSpeed(params.nextSpeed, true))
			semaphore:setImage(COM_IMAGES[params.state])
		end
	elseif name == "setBlockade" then
		local blockade = _Obj:getBlockade(com.ids.blockades[params.blockadeID])
		if blockade then
			blockade:setDirection(com.blockadeDirFromHex(params.direction))
		end
	elseif name == "setTrackReservation" then
		local track = _Obj:getTrack(com.ids.tracks[params.trackID])
		-- Semaphore ID 0 means that the reservation has been cancelled.
		local semaphore = _Obj:getSemaphore(com.ids.semaphores[params.semaphoreID])
		if track then
			track:setSemaphore(semaphore)
		end
	elseif name == "incTrackVehicle" then
		local track = _Obj:getTrack(com.ids.tracks[params.trackID])
		local vehicleN = params.vehicleID and com.ids.vehicles[params.vehicleID]
		if track and vehicleN then
			track:incVehicle(vehicleN)
		end
	elseif name == "decTrackVehicle" then
		local track = _Obj:getTrack(com.ids.tracks[params.trackID])
		local vehicleN = params.vehicleID and com.ids.vehicles[params.vehicleID]
		if track and vehicleN then
			track:decVehicle(vehicleN)
		end
	elseif name == "initTimetable" then
		com.initObject(com.ids.timetables, "timetable", params.timetableN)
		_Obj:addTimetable(params.timetableN)
	elseif name == "setTimetable" then
		local timetable = _Obj:getTimetable(com.ids.timetables[params.timetableID])
		if timetable then
			-- The stop count is not needed, as the stops are sent one by one afterwards.
			timetable:setHeader(com.emptyToNil(params.category), com.emptyToNil(params.name), com.emptyToNil(params.line))
		end
	elseif name == "setTimetableStop" then
		local timetable = _Obj:getTimetable(com.ids.timetables[params.timetableID])
		if timetable then
			timetable:setStop(params.index, {
				name = params.name,
				track = com.emptyToNil(params.track),
				arrival = params.arrival,
				departure = params.departure,
				speed = params.speed ~= 0 and params.speed or nil,
				km = tonumber(params.km),
				tracks = params.tracks ~= 0 and params.tracks or nil
			})
		end
	elseif name == "setTimetableStopProgress" then
		local timetable = _Obj:getTimetable(com.ids.timetables[params.timetableID])
		if timetable then
			timetable:setStopProgress(params.index, params.arrivalAct, params.departureAct)
		end
	elseif name == "setTimetableCurrentStop" then
		local timetable = _Obj:getTimetable(com.ids.timetables[params.timetableID])
		if timetable then
			timetable:setCurrentStation(params.index)
		end
	elseif name == "setVehicleTimetable" then
		local vehicle = _Obj:getVehicle(com.ids.vehicles[params.vehicleID])
		if vehicle then
			-- ID 0 means no timetable, and it is never registered.
			vehicle:setTimetable(com.ids.timetables[params.timetableID])
		end
	end
end
---Turns a speed byte of the `setSemaphore` message into a speed: `math.huge` for Vmax, `Speed.DIM` for a dimmed semaphore, or `nil` for none.
---Since protocol 5.3, both speeds are encoded the same way: `0xFD` - dimmed, `0xFE` - Vmax, `0xFF` - none.
---Before, Vmax was `0x01` as the speed and `0xFF` as the next speed, and `0xFF` was also the dimmed speed.
---As the next speed, `0xFF` could also mean a dimmed semaphore or none, which cannot be told apart, so it is taken as Vmax.
---@param byte integer The byte.
---@param isNext boolean Whether this is the next speed.
---@return integer?
function com.byteToSpeed(byte, isNext)
	if com.version[1] == 5 and com.version[2] < 3 then
		if byte == 0xFF then
			return isNext and math.huge or Speed.DIM
		elseif byte == 0x01 and not isNext then
			return math.huge
		end
		return byte
	end
	if byte == 0xFF then
		return nil
	elseif byte == 0xFE then
		return math.huge
	elseif byte == 0xFD then
		return Speed.DIM
	end
	return byte
end


---Returns `nil` if the given string is empty, or the string itself otherwise.
---The server sends empty strings for absent text values.
---@param str string The string to be checked.
---@return string?
function com.emptyToNil(str)
	return str ~= "" and str or nil
end

function com.initObject(idTable, counter, name)
	com.counters[counter] = (com.counters[counter] or 0) + 1
	idTable[com.counters[counter]] = name
end

---Returns the blockade direction from its hex code.
---@param direction integer The direction code.
---@return BlockadeDirection
function com.blockadeDirFromHex(direction)
	return COM_BLOCKADES[direction]
end

function com.highlightTile(stationID, x, y, type)
	local station = _Project:getStation(com.ids.stations[stationID])
	if station then
		station:highlightTile(x, y, type)
	end
end

function com.isConnected()
	return com.path ~= nil
end

function com.sendCommand(command)
	if not com.isConnected() then
		--_Notifications:post("Command not sent - initialize connection first!", NotificationColor.RED)
		return
	end
	_Log.write("[COMMUNICATION] Command: " .. command, Severity.INFO)
	local spl = _Utils.strSplit(com.path, "/")
	spl[#spl] = nil
	local commandFilePath = _Utils.strJoin(spl, "/") .. "/command.txt"
	_Utils.saveFile(commandFilePath, command .. "\n", true)
end

return com