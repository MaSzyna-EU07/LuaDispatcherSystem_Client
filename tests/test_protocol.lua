-- Protocol parser: header and version, value decoding and the object messages, on hand-made byte streams.
local T = dofile("tests/helper.lua")
local Objects = require("Objects")
local Time = require("lua.core.Time")
local Protocol = require("lua.core.Protocol")
_Obj = Objects()
local com = dofile("Communication/Communication.lua")()

local function str(s) return s .. "\0" end
local function bytes(...) return string.char(...) end
local function u16(n) return string.char(unpack(Protocol.intToBytes(n, 2))) end
local function time(t) return string.char(unpack(Protocol.intToBytes(Protocol.encodeTime(t), 3))) end
local HEADER = string.char(unpack(Protocol.HEADER))
---Starts a new stream with the given version and feeds the given bytes.
local function session(version, ...)
	_Obj:clear()
	com:reset()
	local data = HEADER .. version .. table.concat({...})
	for i = 1, #data do com:readByte(data:sub(i, i)) end
end
local function feed(...)
	local data = table.concat({...})
	for i = 1, #data do com:readByte(data:sub(i, i)) end
end
local V51 = bytes(0x05, 0x01, 0x00, 0xFF)
local V52 = bytes(0x05, 0x02, 0x00, 0xFF)
local V53 = bytes(0x05, 0x03, 0x00, 0xFF)
local V54 = bytes(0x05, 0x04, 0x00, 0xFF)
local V55 = bytes(0x05, 0x05, 0x00, 0xFF)
local V56 = bytes(0x05, 0x06, 0x00, 0xFF)
local V57 = bytes(0x05, 0x07, 0x00, 0xFF)
local V58 = bytes(0x05, 0x08, 0x00, 0xFF)
local V59 = bytes(0x05, 0x09, 0x00, 0xFF)
local V510 = bytes(0x05, 0x0A, 0x00, 0xFF)
local V511 = bytes(0x05, 0x0B, 0x00, 0xFF)
local V512 = bytes(0x05, 0x0C, 0x00, 0xFF)
local V513 = bytes(0x05, 0x0D, 0x00, 0xFF)
local V514 = bytes(0x05, 0x0E, 0x00, 0xFF)
local V515 = bytes(0x05, 0x0F, 0x00, 0xFF)
local V516 = bytes(0x05, 0x10, 0x00, 0xFF)
local V517 = bytes(0x05, 0x11, 0x00, 0xFF)
local V518 = bytes(0x05, 0x12, 0x00, 0xFF)
local V519 = bytes(0x05, 0x13, 0x00, 0xFF)
local V521 = bytes(0x05, 0x15, 0x00, 0xFF)
local V523 = bytes(0x05, 0x17, 0x00, 0xFF)
local V524 = bytes(0x05, 0x18, 0x00, 0xFF)
local V525 = bytes(0x05, 0x19, 0x00, 0xFF)

T.test("each message of the protocol is known to the client, and its parameters are read to their end", function()
	for name, op in pairs(Protocol.Op) do
		local data = bytes(op)
		for i, param in ipairs(Protocol.MESSAGES[op]) do
			data = data .. (param.type == "text" and str("1") or ("\0"):rep(Protocol.SIZES[param.type]))
		end
		session(bytes(unpack(Protocol.VERSION)), data)
		assert(com.readData.step == "function", name)
		local kind = Protocol.INIT_KINDS[op]
		assert(not kind or com.ids[kind][1] == "1", name .. " registers no object")
	end
end)

T.test("supported versions are read, newer ones are rejected and ignored", function()
	session(V51)
	assert(com.readData.step == "function")
	session(V52)
	assert(com.readData.step == "function")
	session(V53)
	assert(com.readData.step == "function")
	session(V54)
	assert(com.readData.step == "function")
	session(V55)
	assert(com.readData.step == "function")
	session(V56)
	assert(com.readData.step == "function")
	session(V57)
	assert(com.readData.step == "function")
	session(V58)
	assert(com.readData.step == "function")
	session(V59)
	assert(com.readData.step == "function")
	session(V510)
	assert(com.readData.step == "function")
	session(V511)
	assert(com.readData.step == "function")
	session(V512)
	assert(com.readData.step == "function")
	session(V513)
	assert(com.readData.step == "function")
	session(V514)
	assert(com.readData.step == "function")
	session(V515)
	assert(com.readData.step == "function")
	session(V516)
	assert(com.readData.step == "function")
	session(V517)
	assert(com.readData.step == "function")
	session(V518)
	assert(com.readData.step == "function")
	session(V519)
	assert(com.readData.step == "function")
	session(bytes(0x05, 0x00, 0x00, 0xFF))
	assert(com.readData.step == "function", "5.0 must be accepted")
	-- A minor version newer than the one of this code.
	session(bytes(0x05, Protocol.VERSION[2] + 1, 0x00, 0xFF), bytes(0xF7), str("A"))
	assert(com.readData.step == "unsupported" and _Obj:getTimetable("A") == nil, "a newer minor version must be rejected")
	session(bytes(0x06, 0x00, 0x00, 0xFF))
	assert(com.readData.step == "unsupported", "6.0 must be rejected")
end)

T.test("5.4 to 5.6: the time and the seed are read, the messages for replaying a session are read and skipped", function()
	local shown = {}
	local setTime = _UI.bottomPane.setTime
	_UI.bottomPane.setTime = function(_, time) table.insert(shown, time and time:str() or "-") end
	session(V56, bytes(0x04), str("12345"), bytes(0x05, 0x00, 0x8C, 0xA0))
	assert(com.randomSeed == "12345")
	assert(com.time and com.time:str() == "10:00" and shown[#shown] == "10:00", tostring(shown[#shown]))
	-- INIT_SIM_EVENT, INIT_VEHICLE, SIM_EVENT, SIM_EVENT_END, SIM_PROJECT_FILE, SCENERY_SCRIPT_RESUMED, CLIENT_COMMAND, SIM_VEHICLE_NAME, SIM_MEMCELL_VALUE, SIM_EVENT_EXISTS, DISPATCH_SIM_EVENT, SEND_VEHICLE_COMMAND,
	-- UPDATE_SIM_MEMCELL and SPAWN_TRAINSET, and then a message the client needs, which must still be read right.
	feed(bytes(0xF8), str("loop"), bytes(0xF6), str("v1"), bytes(0x40), u16(1), u16(1), bytes(0x00), bytes(0x46), bytes(0x47), str("p.json"), str("{}"), bytes(0x41),
		bytes(0x42), str("s A 1"), bytes(0x43), u16(1), str("ROJ1"), bytes(0x44), str("cell"), str("x"), str("1"), str(""),
		bytes(0x45), str("ev"), bytes(0x01), bytes(0x50), u16(1), u16(0), str("0"), bytes(0x51), u16(1), str("Shunt"), str("0"), str("0"),
		bytes(0x52), str("cell"), str(""), str("2"), str(""), bytes(0x53), str("trainset ..."), bytes(0xF7), str("B"))
	assert(com.readData.step == "function" and _Obj:getTimetable("B"), "the stream went out of step")
	_UI.bottomPane.setTime = setTime
end)

T.test("5.7: the callbacks of the scenery and the files written for the simulator are read and skipped", function()
	-- SCENERY_CALLBACK, DISPATCH_SIM_EVENT, SCENERY_CALLBACK_END, WRITE_SIM_FILE (a timetable of many lines), and then a message the client needs.
	session(V57, bytes(0xF8), str("bell"), bytes(0x48), str("station_ST"), bytes(0x50), u16(1), u16(0), str("0"), bytes(0x49),
		bytes(0x54), str("scenery/luascript/rj_tmp.txt"), str("[ IC1 ]\n[ Origin ]\n"), bytes(0xF7), str("B"))
	assert(com.readData.step == "function" and _Obj:getTimetable("B"), "the stream went out of step")
end)

T.test("track reservation is set and cleared (semaphore ID 0)", function()
	session(V51, bytes(0xF2), str("T1"), bytes(0xF4), str("A"), bytes(0x00))
	_Obj:addTrack("T1"); _Obj:addSemaphore("A", {})
	feed(bytes(0x21), u16(1), u16(1))
	assert(_Obj:getTrack("T1").semaphore == _Obj:getSemaphore("A"))
	feed(bytes(0x21), u16(1), u16(0))
	assert(_Obj:getTrack("T1").semaphore == nil)
end)

T.test("switch state bit: \"+\" since 5.2, \"-\" in older logs", function()
	session(V52, bytes(0xF3), str("J1"), bytes(0x13), u16(1), bytes(0x01))
	assert(_Obj:getSwitch("J1").state == true and not _Obj:getSwitch("J1").forced)
	feed(bytes(0x13), u16(1), bytes(0x10))
	assert(_Obj:getSwitch("J1").state == false and _Obj:getSwitch("J1").forced)
	session(V51, bytes(0xF3), str("J1"), bytes(0x13), u16(1), bytes(0x01))
	assert(_Obj:getSwitch("J1").state == false, "5.1: the bit means \"-\"")
	feed(bytes(0x13), u16(1), bytes(0x00))
	assert(_Obj:getSwitch("J1").state == true)
end)

T.test("semaphore speeds: one encoding for both fields since 5.3, the old one in older logs", function()
	local Speed = require("lua.core.Enums.Speed")
	---Sends a semaphore state with the given speed bytes and returns the decoded speed and next speed.
	local function decode(version, speedByte, nextByte)
		session(version, bytes(0xF4), str("A"), bytes(0x00), bytes(0x14), u16(1), bytes(speedByte, nextByte, 0x01))
		local semaphore = _Obj:assertGetSemaphore("A")
		return semaphore.speed, semaphore.next
	end
	local speed, next = decode(V53, 0xFE, 0xFE)
	assert(speed == math.huge and next == math.huge, "Vmax")
	speed, next = decode(V53, 0xFD, 0xFF)
	assert(speed == Speed.DIM and next == nil, "dimmed, no next speed")
	assert(_Obj:getSemaphore("A"):isDim())
	speed, next = decode(V53, 0x00, 0x28)
	assert(speed == 0 and next == 40)
	-- No speed is not valid for the semaphore itself: the previous one stays.
	feed(bytes(0x14), u16(1), bytes(0xFF, 0x28, 0x01))
	assert(_Obj:getSemaphore("A").speed == 0)
	speed, next = decode(V52, 0x01, 0xFF)
	assert(speed == math.huge and next == math.huge, "5.2: Vmax")
	speed = decode(V52, 0xFF, 0x00)
	assert(speed == Speed.DIM, "5.2: dimmed")
	speed, next = decode(V52, 0x3C, 0x64)
	assert(speed == 60 and next == 100)
end)

T.test("5.8: the signs W24 and W26 of a semaphore are read", function()
	session(V58, bytes(0xF4), str("A"), bytes(0x00))
	local semaphore = _Obj:assertGetSemaphore("A")
	assert(not semaphore.w24 and semaphore.w26 == nil, "no signs before any is sent")
	-- W24 and W26 of the suburban tracks.
	feed(bytes(0x16), u16(1), bytes(0x03))
	assert(semaphore.w24 == true and semaphore.w26 == true)
	-- W26 of the long-distance tracks only.
	feed(bytes(0x16), u16(1), bytes(0x04))
	assert(semaphore.w24 == false and semaphore.w26 == false)
	feed(bytes(0x16), u16(1), bytes(0x00))
	assert(semaphore.w24 == false and semaphore.w26 == nil)
	assert(com.readData.step == "function")
end)

T.test("5.9: the name of a vehicle in the scenery is read and shown instead of its ID", function()
	session(V59, bytes(0xF6), str("userdata: 0x1"), bytes(0xF6), str("userdata: 0x2"))
	local named, unnamed = assert(_Obj:getVehicle("userdata: 0x1")), assert(_Obj:getVehicle("userdata: 0x2"))
	assert(named:getDisplayName() == "userdata: 0x1", "the ID until the name is known")
	feed(bytes(0x4A), u16(1), str("754_028-9'17"))
	assert(named.sceneryName == "754_028-9'17" and named:getDisplayName() == "754_028-9'17")
	assert(unnamed:getDisplayName() == "userdata: 0x2")
	assert(com.readData.step == "function")
end)

T.test("5.10: a timetable given as text is read and skipped", function()
	session(V510, bytes(0xF6), str("userdata: 0x1"))
	feed(bytes(0x55), u16(1), str("[ Rodzaj i numer pociagu | TMS1 ]\n"), str("0"), str("0"), bytes(0xF7), str("TMS1"))
	assert(com.readData.step == "function" and _Obj:getTimetable("TMS1") ~= nil, "the message after it is read")
end)

T.test("5.11: the consist of a train is read, and the data and the couplers of the vehicles are skipped", function()
	session(V511, bytes(0xF6), str("userdata: 0x1"), bytes(0xF6), str("userdata: 0x2"), bytes(0xF7), str("TMS1"))
	feed(bytes(0x4B), u16(1), str("16.5"), str("ElectricSeriesMotor"))
	feed(bytes(0x4C), u16(1), bytes(1), u16(2), bytes(0), str("99"))
	feed(bytes(0x35), u16(1), str("1,-2"), str("40.5"))
	local consist = assert(_Obj.trainConsists["TMS1"])
	assert(#consist.vehicles == 2 and consist.vehicles[1].id == "userdata: 0x1" and not consist.vehicles[1].reversed)
	assert(consist.vehicles[2].id == "userdata: 0x2" and consist.vehicles[2].reversed and consist.length == 40.5)
	assert(table.concat(_Obj:getTrainsOfVehicle("userdata: 0x2"), ",") == "TMS1")
	assert(com.readData.step == "function")
end)

T.test("5.12: the cabs of a vehicle are read and shown with the consist towards the front and the rear of the train", function()
	session(V512, bytes(0xF6), str("userdata: 0x1"), bytes(0xF6), str("userdata: 0x2"), bytes(0xF7), str("ROJ1"))
	-- The first car has a cab at its front end, with the driver in it; the second one, turned the other way, at its front end too.
	feed(bytes(0x4D), u16(1), bytes(1), bytes(1))
	feed(bytes(0x4D), u16(2), bytes(1), bytes(0))
	feed(bytes(0x35), u16(1), str("1,-2"), str(""))
	local first = assert(_Obj:getVehicle("userdata: 0x1"))
	assert(first.cabs and first.cabs.front and not first.cabs.rear and first.cabs.occupied == 0)
	local Schematic = require("Schematic")
	---@diagnostic disable-next-line: invisible
	local lines = Schematic.getConsistLines(setmetatable({}, {__index = Schematic}), {"userdata: 0x1"})
	assert(lines[2]:find("[kabiny: <; obsada: <]", 1, true), lines[2])
	assert(lines[3]:find("(odwr.) [kabiny: >]", 1, true), lines[3])
	assert(com.readData.step == "function")
end)

T.test("5.13: the isolated circuit past an end of a vehicle is read and skipped", function()
	session(V513, bytes(0xF6), str("userdata: 0x1"))
	feed(bytes(0x4E), u16(1), bytes(1), str("WWO_It4"), bytes(0xF7), str("ROJ1"))
	assert(com.readData.step == "function" and _Obj:getTimetable("ROJ1") ~= nil, "the message after it is read")
end)

T.test("5.14: a closed track of a blockade is read, shown in its own color, and opened again", function()
	local DrawUtils = require("utils.DrawUtils")
	session(V514, bytes(Protocol.Op.INIT_BLOCKADE), str("B"), bytes(Protocol.Op.SET_BLOCKADE_CLOSED), u16(1), bytes(1))
	local blockade = assert(_Obj:getBlockade("B"))
	assert(blockade.closed == true and DrawUtils.getBlockadeColor(blockade) == BlockadeColor.CLOSED)
	-- The tooltip of the generator says so, and Ctrl+click opens the track.
	local Schematic = require("Schematic")
	local sent = {}
	local tile = setmetatable({blockadeID = "B", isBlockadeGenerator = function() return true end, getBlockade = function() return blockade end,
		sendBlockadeClosed = function(_, closed) table.insert(sent, closed) end}, {__index = function(_, key)
		-- The other methods of the tile say no, and its other fields are not set.
		if key:find("^is") or key:find("^has") or key:find("^get") then
			return function() return nil end
		end
	end})
	local schematic = setmetatable({}, {__index = Schematic})
	assert(tostring(schematic:getTileTooltip(tile)):find("Tor zamknięty", 1, true), tostring(schematic:getTileTooltip(tile)))
	local isCtrlPressed = _Utils.isCtrlPressed
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.isCtrlPressed = function() return true end
	---@diagnostic disable-next-line: invisible
	schematic:toggleBlockade(tile)
	_Utils.isCtrlPressed = isCtrlPressed
	assert(#sent == 1 and sent[1] == false, "opened by Ctrl+click")
	feed(bytes(Protocol.Op.SET_BLOCKADE_CLOSED), u16(1), bytes(0))
	assert(blockade.closed == false and DrawUtils.getBlockadeColor(blockade) == BlockadeColor.FORWARD)
	assert(not tostring(schematic:getTileTooltip(tile)):find("Tor zamknięty", 1, true))
	assert(com.readData.step == "function")
end)

T.test("5.15: a tile with a problem with a route is highlighted for longer than a flash", function()
	local Schematic = require("Schematic")
	local schematic = setmetatable({tileHighlights = {}, PROBLEM_HIGHLIGHT_TIME = 3}, {__index = Schematic})
	schematic:highlightTile(4, 5, Protocol.HighlightType.PROBLEM)
	schematic:highlightTile(6, 7, Protocol.HighlightType.FLASH)
	assert(schematic.tileHighlights[1].duration == 3 and schematic.tileHighlights[2].duration == 1)
end)

T.test("5.16: the length of an isolated circuit is read, and shown with a station track whose usable length is not given", function()
	session(V516, bytes(Protocol.Op.INIT_TRACK), str("St_It1"), bytes(Protocol.Op.SIM_ISOLATED_LENGTH), str("St_It1"), str("412.5"))
	local track = assert(_Obj:getTrack("St_It1"))
	assert(track.simLength == 412.5, tostring(track.simLength))
	assert(com.readData.step == "function")
	local Schematic = require("Schematic")
	local tile = setmetatable({stationName = "St", stationTrack = "1", trackID = "St_It1", getTrack = function() return track end}, {__index = function(_, key)
		if key:find("^is") or key:find("^has") or key:find("^get") then
			return function() return nil end
		end
	end})
	local schematic = setmetatable({}, {__index = Schematic})
	assert(tostring(schematic:getTileTooltip(tile)):find("Długość: 412 m (obwód)", 1, true), tostring(schematic:getTileTooltip(tile)))
	tile.trackLength = 350
	local text = tostring(schematic:getTileTooltip(tile))
	assert(text:find("Długość: 350 m", 1, true) and not text:find("obwód", 1, true), text)
end)

T.test("5.16: a track without an isolated circuit in the scenery, which the simulator gives no length for, is orange in the track picker mode", function()
	-- The server writes the names of the circuits in lowercase, as the simulator keeps them.
	session(V516, bytes(Protocol.Op.INIT_TRACK), str("St_It1"), bytes(Protocol.Op.INIT_TRACK), str("St_Iz2"), bytes(Protocol.Op.INIT_TRACK), str("St_Iz3"),
		bytes(Protocol.Op.SIM_ISOLATED_LENGTH), str("st_it1"), str("412.5"), bytes(Protocol.Op.SIM_ISOLATED_LENGTH), str("st_iz2"), str(""))
	local withCircuit, without, unknown = assert(_Obj:getTrack("St_It1")), assert(_Obj:getTrack("St_Iz2")), assert(_Obj:getTrack("St_Iz3"))
	assert(withCircuit.simCircuit == true and without.simCircuit == false and unknown.simCircuit == nil)
	local Schematic = require("Schematic")
	local schematic = setmetatable({}, {__index = Schematic})
	local function color(track)
		local tile = {x = 1, y = 1, trackID = track.id, getTrack = function() return track end}
		for _, name in ipairs({"isTrack", "isBlockadeGenerator", "isExitPoint", "isSwitch", "isSemaphore"}) do
			tile[name] = function() return name == "isTrack" end
		end
		return schematic:getTileBackgroundColor(tile)
	end
	local mode = _Picker.highlightMode
	_Picker.highlightMode = TileHighlightMode.TRACK
	assert(color(without) == TileBackgroundColor.NO_CIRCUIT)
	assert(color(withCircuit) == TileBackgroundColor.OK and color(unknown) == TileBackgroundColor.OK, "with one, or not known")
	_Picker.highlightMode = TileHighlightMode.SWITCH
	assert(color(without) ~= TileBackgroundColor.NO_CIRCUIT, "only in the track mode")
	_Picker.highlightMode = mode
end)

T.test("a semaphore without any event in the scenery for a signal to go on, as the server has asked the simulator, is orange in the semaphore picker mode", function()
	-- The shunting signal WWO_Tm29 has only Ms1 (it is named WWO_29 in the scenery), WWO_Tm21 has Ms2 too, nothing is known of WWO_Tm23.
	-- The semaphore WWO_A has none of its images to go on but Sz, the semaphore WWO_B none at all.
	local SpeedUtils = require("lua.core.Utils.SpeedUtils")
	local messages = {}
	local function answer(name, exists)
		table.insert(messages, bytes(Protocol.Op.SIM_EVENT_EXISTS) .. str(name) .. bytes(exists and 1 or 0))
	end
	answer("wwo_tm29_ms1", true)
	answer("wwo_tm29_ms2", false)
	answer("wwo_tm21_ms2", true)
	for i, image in ipairs(SpeedUtils.getProceedImages(false, false)) do
		answer("wwo_a_" .. image, image == "sz")
		answer("wwo_b_" .. image, false)
	end
	local inits = {}
	for i, id in ipairs({"WWO_Tm29", "WWO_Tm21", "WWO_Tm23"}) do
		table.insert(inits, bytes(Protocol.Op.INIT_SEMAPHORE) .. str(id) .. bytes(1))
	end
	for i, id in ipairs({"WWO_A", "WWO_B"}) do
		table.insert(inits, bytes(Protocol.Op.INIT_SEMAPHORE) .. str(id) .. bytes(0))
	end
	session(V525, table.concat(inits), table.concat(messages))
	local without, with, unknown = assert(_Obj:getSemaphore("WWO_Tm29")), assert(_Obj:getSemaphore("WWO_Tm21")), assert(_Obj:getSemaphore("WWO_Tm23"))
	assert(without:canShowProceed() == false and with:canShowProceed() == true and unknown:canShowProceed() == nil)
	assert(assert(_Obj:getSemaphore("WWO_A")):canShowProceed() == true and assert(_Obj:getSemaphore("WWO_B")):canShowProceed() == false)
	local Schematic = require("Schematic")
	local schematic = setmetatable({}, {__index = Schematic})
	local function color(semaphore)
		local tile = {x = 1, y = 1, semaphoreID = semaphore.id}
		for _, name in ipairs({"isTrack", "isBlockadeGenerator", "isExitPoint", "isSwitch", "isSemaphore"}) do
			tile[name] = function() return name == "isSemaphore" end
		end
		return schematic:getTileBackgroundColor(tile)
	end
	local mode = _Picker.highlightMode
	_Picker.highlightMode = TileHighlightMode.SEMAPHORE
	assert(color(without) == TileBackgroundColor.NO_CIRCUIT)
	assert(color(with) == TileBackgroundColor.OK and color(unknown) == TileBackgroundColor.OK, "with them, or not known")
	_Picker.highlightMode = TileHighlightMode.TRACK
	assert(color(without) ~= TileBackgroundColor.NO_CIRCUIT, "only in the semaphore mode")
	_Picker.highlightMode = mode
end)

T.test("5.17: the trains admitted onto the closed track of a blockade are read and shown in the tooltip of its generator", function()
	session(V517, bytes(Protocol.Op.INIT_BLOCKADE), str("B"), bytes(Protocol.Op.SET_BLOCKADE_ADMITTED), u16(1), str("WRK1,WRK2"))
	local blockade = assert(_Obj:getBlockade("B"))
	assert(#blockade.admitted == 2 and blockade.admitted[1] == "WRK1" and blockade.admitted[2] == "WRK2")
	local Schematic = require("Schematic")
	local tile = setmetatable({blockadeID = "B", isBlockadeGenerator = function() return true end, getBlockade = function() return blockade end}, {__index = function(_, key)
		if key:find("^is") or key:find("^has") or key:find("^get") then
			return function() return nil end
		end
	end})
	local text = tostring(setmetatable({}, {__index = Schematic}):getTileTooltip(tile))
	assert(text:find("Dopuszczone poc.: WRK1, WRK2", 1, true), text)
	feed(bytes(Protocol.Op.SET_BLOCKADE_ADMITTED), u16(1), str(""))
	assert(#blockade.admitted == 0 and com.readData.step == "function")
end)

T.test("5.18: the trains waiting to go onto a blockade are read and shown in the tooltip of its generator, with why they wait", function()
	session(V518, bytes(Protocol.Op.INIT_BLOCKADE), str("B"), bytes(Protocol.Op.SET_BLOCKADE_QUEUE), u16(1),
		str("R1,0,1,36000,0,IC2;TM3,1,0,35400,6,Rembertów"))
	local blockade = assert(_Obj:getBlockade("B"))
	assert(#blockade.queue == 2 and blockade.queue[1].timetableID == "R1" and blockade.queue[2].by == "Rembertów")
	local Schematic = require("Schematic")
	local tile = setmetatable({blockadeID = "B", isBlockadeGenerator = function() return true end, getBlockade = function() return blockade end}, {__index = function(_, key)
		if key:find("^is") or key:find("^has") or key:find("^get") then
			return function() return nil end
		end
	end})
	local text = tostring(setmetatable({}, {__index = Schematic}):getTileTooltip(tile))
	assert(text:find("R1 P, od 10:00, ?: czeka na swoją kolej, pierwszy jedzie IC2", 1, true), text)
	assert(text:find("TM3 N, od 09:50, ?: brak miejsca do czekania w stacji Rembertów", 1, true), text)
	feed(bytes(Protocol.Op.SET_BLOCKADE_QUEUE), u16(1), str(""))
	assert(#blockade.queue == 0 and com.readData.step == "function")
end)

T.test("5.19: the statuses of a train are read for each schematic, and forgotten when the train is no longer handled there", function()
	local TrainWaitReason = require("lua.core.Enums.TrainWaitReason")
	session(V519, bytes(Protocol.Op.INIT_TIMETABLE), str("R1"),
		bytes(Protocol.Op.SET_TRAIN_STATUS), u16(1), str("Rem"), bytes(1, TrainWaitReason.TRACK_TAKEN), str("Rembertów, tor 4"), time(nil), time(Time.hm(10, 49)),
		bytes(Protocol.Op.SET_TRAIN_STATUS), u16(1), str("WAt"), bytes(0, TrainWaitReason.DEPARTURE), str(""), time(Time.hm(11, 0)), time(Time.hm(10, 50)))
	local rem, wat = _Obj.trainStatuses.R1.Rem, _Obj.trainStatuses.R1.WAt
	assert(rem.entered and rem.reason == TrainWaitReason.TRACK_TAKEN and rem.by == "Rembertów" and rem.track == "4" and rem.time == nil and rem.since == Time.hm(10, 49),
		"the station and its track, written with the Polish word for a track before 5.21")
	assert(not wat.entered and wat.by == nil and wat.time == Time.hm(11, 0))
	feed(bytes(Protocol.Op.SET_TRAIN_STATUS), u16(1), str("Rem"), bytes(1, 0xFF), str(""), time(nil), time(nil))
	assert(_Obj.trainStatuses.R1.Rem == nil and _Obj.trainStatuses.R1.WAt ~= nil and com.readData.step == "function")
	feed(bytes(Protocol.Op.SET_TRAIN_STATUS), u16(1), str("WAt"), bytes(0, 0xFF), str(""), time(nil), time(nil))
	assert(_Obj.trainStatuses.R1 == nil, "no status left")
end)

T.test("5.21: the station track named by the status of a train is written after a tab", function()
	local TrainWaitReason = require("lua.core.Enums.TrainWaitReason")
	session(V521, bytes(Protocol.Op.INIT_TIMETABLE), str("R1"),
		bytes(Protocol.Op.SET_TRAIN_STATUS), u16(1), str("Rem"), bytes(1, TrainWaitReason.TRACK_TAKEN), str("Rembertów\t4"), time(nil), time(Time.hm(10, 49)),
		bytes(Protocol.Op.SET_TRAIN_STATUS), u16(1), str("WAt"), bytes(1, TrainWaitReason.NO_ROUTE), str("Rembertów, tor 4"), time(nil), time(Time.hm(10, 49)))
	local rem, wat = _Obj.trainStatuses.R1.Rem, _Obj.trainStatuses.R1.WAt
	assert(rem.by == "Rembertów" and rem.track == "4")
	assert(wat.by == "Rembertów, tor 4" and wat.track == nil, "no station track in a name with a comma")
end)

T.test("unknown object IDs do not break the parser", function()
	session(V51)
	assert(pcall(feed, bytes(0x12), u16(7), bytes(0x01), bytes(0x13), u16(9), bytes(0x01), bytes(0x21), u16(5), u16(5)))
	assert(com.readData.step == "function")
end)

T.test("timetable messages build a core Timetable", function()
	session(V51,
		bytes(0xF7), str("ROJ1"),
		bytes(0x30), u16(1), str("ROJ"), str(""), str("L1"), bytes(2),
		bytes(0x31), u16(1), bytes(1), str("Siedlce"), str("1"), time(Time.hm(10, 30)), time(Time.hm(10, 31)), bytes(0), str(""), bytes(0),
		bytes(0x31), u16(1), bytes(2), str("Kotuń"), str(""), time(Time.dhms(1, 0, 5, 0)), time(nil), bytes(100), str("12.345"), bytes(1),
		bytes(0x32), u16(1), bytes(1), time(nil), time(Time.hm(10, 32)),
		bytes(0x33), u16(1), bytes(2))
	local t = assert(_Obj:getTimetable("ROJ1"))
	assert(t.category == "ROJ" and t.name == nil and t.line == "L1")
	local s1, s2 = t.stations[1], t.stations[2]
	assert(s1.name == "Siedlce" and s1.track == "1" and s1.arrival == Time.hm(10, 30) and s1.speed == nil and s1.km == nil and s1.tracks == nil)
	assert(s2.name == "Kotuń" and s2.track == nil and s2.arrival == Time.dhms(1, 0, 5, 0) and s2.departure == nil)
	assert(s2.speed == 100 and s2.km == 12.345 and s2.tracks == 1)
	assert(s1.departureAct == Time.hm(10, 32) and s1.arrivalAct == nil and t.currentStation == 2)
	assert(#_Obj:getStationStops("Kotuń") == 1)
end)

T.test("vehicle timetable is set, changed and cleared", function()
	session(V51, bytes(0xF6), str("Veh-A"), bytes(0xF7), str("ROJ1"), bytes(0xF7), str("SCN7"))
	_Obj:addVehicle("Veh-A")
	feed(bytes(0x34), u16(1), u16(1))
	assert(_Obj:getVehicle("Veh-A").timetableID == "ROJ1")
	feed(bytes(0x34), u16(1), u16(2))
	assert(_Obj:getVehicle("Veh-A").timetableID == "SCN7" and not _Obj:getVehicle("Veh-A"):getTimetable():hasStations())
	feed(bytes(0x34), u16(1), u16(0))
	assert(_Obj:getVehicle("Veh-A").timetableID == nil)
end)

T.test("the messages no log has covered: schematics and highlights, blockades, vehicles on tracks, prints and ticks", function()
	local Op = Protocol.Op
	local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")
	local highlighted, printed = nil, {}
	_Project = {getSchematic = function(_, id) return {highlightTile = function(_, x, y, type) highlighted = {id, x, y, type} end} end}
	local realPrint = print
	print = function(text) table.insert(printed, text) end
	session(V53,
		bytes(Op.INIT_SCHEMATIC), str("ST"), bytes(Op.INIT_BLOCKADE), str("B"), bytes(Op.INIT_TRACK), str("T1"), bytes(Op.INIT_VEHICLE), str("V1"),
		bytes(Op.SET_BLOCKADE), u16(1), bytes(BlockadeDirection.BACKWARD),
		bytes(Op.INC_TRACK_VEHICLE), u16(1), u16(1), bytes(Op.INC_TRACK_VEHICLE), u16(1), u16(1), bytes(Op.DEC_TRACK_VEHICLE), u16(1), u16(1),
		bytes(Op.PRINT), str("hello"),
		bytes(Op.NEXT_TICK))
	-- Highlights are shown only for the data written after the log file has been read up to its end.
	feed(bytes(Op.HIGHLIGHT_TILE), u16(1), bytes(4, 5, 6))
	assert(highlighted == nil)
	com.caughtUp = true
	feed(bytes(Op.HIGHLIGHT_TILE), u16(1), bytes(4, 5, 6))
	print = realPrint
	assert(com.readData.step == "function")
	assert(com.ids.schematics[1] == "ST")
	assert(_Obj:getBlockade("B").direction == BlockadeDirection.BACKWARD)
	assert(_Obj:getTrack("T1").vehicles["V1"] == 1, "two vehicle axles in, one out")
	assert(printed[1] == "[LOG] hello", tostring(printed[1]))
	assert(highlighted and highlighted[1] == "ST" and highlighted[2] == 4 and highlighted[3] == 5 and highlighted[4] == 6)
end)

T.test("log file name with spaces in the scenario name", function()
	local dir = os.tmpname()
	os.remove(dir)
	os.execute(package.config:sub(1, 1) == "\\" and ('mkdir "' .. dir .. '"') or ("mkdir -p '" .. dir .. "'"))
	local f = assert(io.open(dir .. "/log.txt", "w"))
	f:write("x\r\nlua: log: LuaDispatcher -> [INFO] [COMMUNICATION] File Name: logs/my scenario@2026-11-29_10-00-00.dsl\r\ny\r\n")
	f:close()
	local found = require("Communication.LogFileReader").findMostRecent(dir .. "/")
	os.remove(dir .. "/log.txt")
	os.remove(dir)
	assert(found == dir .. "/logs/my scenario@2026-11-29_10-00-00.dsl", tostring(found))
end)

T.test("a missing log.txt, or one without the server, is told why", function()
	local LogFileReader = require("Communication.LogFileReader")
	local dir = os.tmpname()
	os.remove(dir)
	os.execute(package.config:sub(1, 1) == "\\" and ('mkdir "' .. dir .. '"') or ("mkdir -p '" .. dir .. "'"))
	local found, problem = LogFileReader.findMostRecent(dir .. "/")
	assert(found == nil and problem == "Brak pliku `" .. dir .. "/log.txt`", tostring(problem))
	local f = assert(io.open(dir .. "/log.txt", "w"))
	f:write("x\r\ny\r\n")
	f:close()
	found, problem = LogFileReader.findMostRecent(dir .. "/")
	os.remove(dir .. "/log.txt")
	os.remove(dir)
	assert(found == nil and problem and problem:find("nie zawiera informacji", 1, true), tostring(problem))
end)

T.test("5.23: the shunting programs are read with their tasks and states, and forgotten once removed", function()
	local ShuntingProgramState = require("lua.core.Enums.ShuntingProgramState")
	local ShuntingWaitReason = require("lua.core.Enums.ShuntingWaitReason")
	local ShuntingProgramView = require("ShuntingProgramView")
	session(V523, bytes(Protocol.Op.SET_SHUNTING_TASKS), str("Rem 1"), str('{"id": "Rem 1", "locomotive": "SM42-550", "home": "H", "tasks": [{"start": "09:00", "from": "A", "to": "B"}, {"train": "R1", "at": "arrival", "minutes": 10, "to": "C", "count": 3}]}'),
		bytes(Protocol.Op.SET_SHUNTING_PROGRAM), str("Rem 1"), str("SM42-550"), bytes(ShuntingProgramState.READY, 2, 2, ShuntingWaitReason.TRAIN, 0), str("R1"), time(Time.hm(9, 15)), time(Time.hm(9, 5)),
		bytes(Protocol.Op.SET_SHUNTING_TASKS), str("P2"), str("{}"))
	local program = assert(_Obj.shuntingPrograms["Rem 1"])
	assert(program.data.locomotive == "SM42-550" and #program.data.tasks == 2)
	local status = assert(program.status)
	assert(status.state == ShuntingProgramState.READY and status.index == 2 and status.reason == ShuntingWaitReason.TRAIN and status.by == "R1")
	assert(status.time == Time.hm(9, 15) and status.since == Time.hm(9, 5))
	local lines = ShuntingProgramView.getProgramLines()
	assert(#lines == 2 and lines[1].cells[1] == "Rem 1" and lines[1].cells[4] == "2/2" and lines[1].cells[6] == "na przyjazd pociągu R1 09:15", lines[1].text)
	assert(lines[1].color == ShuntingProgramView.COLORS.WAITS_FOR_TRAIN and lines[2].cells[3] == "?")
	local tasks = ShuntingProgramView.getTaskLines(program)
	assert(tasks[1].color == ShuntingProgramView.COLORS.INACTIVE and tasks[2].color == ShuntingProgramView.COLORS.CURRENT)
	assert(tasks[2].cells[2] == "po przyj. R1 +10" and tasks[2].cells[3] == "tor pociągu" and tasks[2].cells[5] == "3", tasks[2].text)
	assert(not status.pending and not status.removing and ShuntingProgramView.getTasksTitle(program) == "Zadania programu Rem 1")
	feed(bytes(Protocol.Op.SET_SHUNTING_PROGRAM), str("Rem 1"), str("SM42-550"), bytes(ShuntingProgramState.RUNNING, 2, 2, ShuntingWaitReason.MOVE, 1), str("C"), time(nil), time(Time.hm(9, 20)))
	assert(program.status.pending and not program.status.removing)
	assert(ShuntingProgramView.getProgramLines()[1].cells[6] == "jedzie na tor C; nowa wersja po zakończeniu zadania 2", ShuntingProgramView.getProgramLines()[1].cells[6])
	assert(ShuntingProgramView.getTasksTitle(program):find("trwa stara wersja", 1, true))
	feed(bytes(Protocol.Op.SET_SHUNTING_PROGRAM), str("Rem 1"), str("SM42-550"), bytes(ShuntingProgramState.RUNNING, 2, 2, ShuntingWaitReason.MOVE, 2), str("C"), time(nil), time(Time.hm(9, 20)))
	assert(not program.status.pending and program.status.removing and ShuntingProgramView.getTasksTitle(program):find("zatrzyma się", 1, true))
	feed(bytes(Protocol.Op.SET_SHUNTING_PROGRAM), str("Rem 1"), str("SM42-550"), bytes(ShuntingProgramState.PAUSED, 2, 2, ShuntingWaitReason.PROBLEM, 0), str("pociąg R1 odjechał"), time(nil), time(Time.hm(9, 30)))
	assert(ShuntingProgramView.getProgramLines()[1].cells[6] == "pociąg R1 odjechał" and ShuntingProgramView.getProgramLines()[1].color == ShuntingProgramView.COLORS.PROBLEM)
	feed(bytes(Protocol.Op.SET_SHUNTING_TASKS), str("Rem 1"), str(""))
	assert(_Obj.shuntingPrograms["Rem 1"] == nil and #_Obj:getShuntingPrograms() == 1 and com.readData.step == "function")
	assert(ShuntingProgramView.getCommand("Rem 1", "skip") == "mnpp p Rem 1" and ShuntingProgramView.getCommand("Rem 1", "start", 3) == "mnpg 3 Rem 1")
end)

T.test("5.24: the tracks held by the dispatcher are read with whom for and why, and forgotten once released", function()
	local TrackHoldHolder = require("lua.core.Enums.TrackHoldHolder")
	local TrackHoldReason = require("lua.core.Enums.TrackHoldReason")
	local TrackHoldView = require("TrackHoldView")
	session(V524, bytes(Protocol.Op.INIT_TRACK), str("Rem_It102"),
		bytes(Protocol.Op.SET_TRACK_HOLD), u16(1), bytes(TrackHoldHolder.SHUNTING), str("SM42-550"), bytes(TrackHoldReason.SHUNTING_TARGET))
	local hold = assert(_Obj:getTrackHold("Rem_It102"))
	assert(hold.holder == TrackHoldHolder.SHUNTING and hold.id == "SM42-550" and hold.reason == TrackHoldReason.SHUNTING_TARGET)
	assert(TrackHoldView.getText(hold) == "Trzymany: manewry SM42-550, tor docelowy", TrackHoldView.getText(hold))
	assert(TrackHoldView.getText({holder = TrackHoldHolder.DISPATCHER, id = "dyspozytor", reason = TrackHoldReason.DISPATCHER}) == "Trzymany: dyspozytor, ręcznie")
	feed(bytes(Protocol.Op.SET_TRACK_HOLD), u16(1), bytes(0xFF), str(""), bytes(0xFF))
	assert(_Obj:getTrackHold("Rem_It102") == nil and com.readData.step == "function")
	local DrawUtils = require("utils.DrawUtils")
	assert(DrawUtils.getTrackColor(false, false, false, false, true) == TrackColor.HELD and DrawUtils.getTrackColor(false, false, true, false, true) == TrackColor.RESERVED)
end)

T.test("5.25: a shunting program waits for a track held for another move, and the tracks of the cars and the head track are held", function()
	local ShuntingProgramState = require("lua.core.Enums.ShuntingProgramState")
	local ShuntingWaitReason = require("lua.core.Enums.ShuntingWaitReason")
	local TrackHoldHolder = require("lua.core.Enums.TrackHoldHolder")
	local TrackHoldReason = require("lua.core.Enums.TrackHoldReason")
	local ShuntingProgramView = require("ShuntingProgramView")
	local TrackHoldView = require("TrackHoldView")
	session(V525, bytes(Protocol.Op.SET_SHUNTING_PROGRAM), str("Rem 2"), str("ST44-1201"), bytes(ShuntingProgramState.READY, 1, 3, ShuntingWaitReason.TRACK_HELD, 0), str("Rem_It101 (manewry SM42-550)"), time(nil), time(Time.hm(9, 5)),
		bytes(Protocol.Op.INIT_TRACK), str("Rem_It8a"), bytes(Protocol.Op.SET_TRACK_HOLD), u16(1), bytes(TrackHoldHolder.SHUNTING), str("SM42-550"), bytes(TrackHoldReason.SHUNTING_HEAD))
	local line = ShuntingProgramView.getProgramLines()[1]
	assert(line.cells[6] == "na tor Rem_It101 (manewry SM42-550)" and line.color == ShuntingProgramView.COLORS.WAITS_FOR_TRAIN, line.cells[6])
	assert(TrackHoldView.getText(assert(_Obj:getTrackHold("Rem_It8a"))) == "Trzymany: manewry SM42-550, tor czołowy")
	assert(TrackHoldView.getText({holder = TrackHoldHolder.SHUNTING, id = "SM42-550", reason = TrackHoldReason.SHUNTING_CARS}) == "Trzymany: manewry SM42-550, tor wagonów")
end)

T.finish()
