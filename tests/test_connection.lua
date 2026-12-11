-- Connection to the server's log file: the status shown to the user, reading errors and notifications.
local T = dofile("tests/helper.lua")
local Objects = require("Objects")
_Obj = Objects()
local com = dofile("Communication/Communication.lua")()

local statuses, logged = {}, {}
_UI.bottomPane = {setStatus = function(_, text) table.insert(statuses, text) end, setTime = function() end}
_Log = {write = function(text) table.insert(logged, tostring(text)) end}

local function bytes(...) return string.char(...) end
local HEADER = bytes(0x70, 0xA0, 0xE0, 0x07) .. bytes(0x05, 0x03, 0x00, 0xFF)
local function notify(text) return bytes(0x02, 0x00) .. text .. "\0" end
local path = os.tmpname()
local function write(data, mode)
	local file = assert(io.open(path, mode or "wb"))
	file:write(data)
	file:close()
end
local function reset()
	statuses, logged, T.notifications = {}, {}, {}
	os.remove(path)
end
local function count(list, pattern)
	local n = 0
	for _, text in ipairs(list) do
		if text:find(pattern, 1, true) then n = n + 1 end
	end
	return n
end

T.test("connected only once the header and the version have been read", function()
	reset()
	write(HEADER:sub(1, 6))
	com:init(path, false)
	assert(statuses[#statuses] == "Łączenie...", tostring(statuses[#statuses]))
	write(HEADER .. notify("x"), "wb")
	-- The file is rewritten as a whole: reconnect to read it from the start.
	com:init(path, false)
	assert(statuses[#statuses] == "Połączono!", tostring(statuses[#statuses]))
end)

T.test("a missing file is reported once while waiting for it", function()
	reset()
	com:init(path, false)
	for _ = 1, 5 do com:update(0) end
	assert(count(logged, "Log file not found") == 1 and count(statuses, "Oczekiwanie") == 1)
	write(HEADER)
	com:update(0)
	assert(statuses[#statuses] == "Połączono!", tostring(statuses[#statuses]))
end)

T.test("a file with a wrong header is reported once and not read further", function()
	reset()
	write(bytes(0x01, 0x02, 0x03, 0x04, 0x05, 0x06) .. notify("x"))
	com:init(path, false)
	com:update(0)
	assert(com.readData.step == "invalid")
	assert(count(logged, "Verification failed") == 1, count(logged, "Verification failed") .. " errors")
	assert(statuses[#statuses] == "Błąd! (Nagłówek)", tostring(statuses[#statuses]))
end)

T.test("notifications: old ones are only printed, new ones are shown", function()
	reset()
	write(HEADER .. notify("old"))
	com:init(path, false)
	assert(#T.notifications == 0, "a notification from before the connection must not be shown")
	write(notify("new"), "ab")
	com:update(0)
	assert(#T.notifications == 1 and T.notifications[1] == "new", tostring(T.notifications[1]))
end)

T.test("the history keeps the old notifications too, at their simulation times, and is cleared when the file is read again", function()
	reset()
	local Protocol = require("lua.core.Protocol")
	local Time = require("lua.core.Time")
	local NotificationColor = require("lua.core.Enums.NotificationColor")
	local function simTime(time)
		local n = Protocol.encodeTime(time)
		return bytes(Protocol.Op.SET_SIM_TIME, math.floor(n / 65536), math.floor(n / 256) % 256, n % 256)
	end
	local function colored(text, color)
		return bytes(Protocol.Op.NOTIFY, Protocol.encodeNotificationColor(color)) .. text .. "\0"
	end
	write(HEADER .. notify("before the time") .. simTime(Time.hm(10, 23)) .. colored("old", NotificationColor.RED))
	com:init(path, false)
	assert(#T.notifications == 0, "not shown")
	local entries = com.notificationHistory.entries
	assert(#entries == 2 and entries[1].time == nil and entries[1].color == NotificationColor.GREEN, "an unknown color is green")
	assert(entries[2].text == "old" and entries[2].color == NotificationColor.RED and entries[2].time:str() == "10:23")
	write(colored("new", NotificationColor.ORANGE), "ab")
	com:update(0)
	assert(#T.notifications == 1 and #entries == 3 and entries[3].text == "new", "shown and kept")
	com:init(path, false)
	assert(#com.notificationHistory.entries == 3, "read again from the start: the same ones, not twice")
end)

T.test("a big log file is read in portions: the progress is shown, its old notifications are not", function()
	reset()
	local budget, chunk = com.FRAME_BUDGET, com.CHUNK_SIZE
	com.FRAME_BUDGET, com.CHUNK_SIZE = 0, 16
	local data = HEADER
	for i = 1, 20 do data = data .. notify("old " .. i) end
	write(data)
	com:init(path, false)
	local frames = 1
	while not com.caughtUp do
		com:update(0)
		frames = frames + 1
		assert(frames < 100, "the file is never read through")
	end
	assert(frames > 3, "read in " .. frames .. " frames")
	assert(#T.notifications == 0, "a notification from before the connection must not be shown")
	assert(count(statuses, "Wczytywanie ") >= 3 and statuses[#statuses] == "Połączono!", table.concat(statuses, ", "))
	write(notify("new"), "ab")
	com:update(0)
	assert(#T.notifications == 1 and T.notifications[1] == "new", tostring(T.notifications[1]))
	-- A lot of data written at once is shown as catching up.
	local more = {}
	for i = 1, 10000 do more[i] = notify("burst") end
	write(table.concat(more), "ab")
	com:update(0)
	assert(statuses[#statuses]:find("Zaległe ", 1, true), tostring(statuses[#statuses]))
	com.FRAME_BUDGET, com.CHUNK_SIZE = budget, chunk
	for i = 1, 100 do
		com:update(0)
	end
	assert(statuses[#statuses] == "Połączono!", tostring(statuses[#statuses]))
end)

T.test("the time without a tick of the server is shown, and a tick clears it", function()
	reset()
	local now = com.now
	local clock = 1000
	-- A clock the test moves on, which is put back below.
	---@diagnostic disable-next-line: duplicate-set-field
	com.now = function() return clock end
	write(HEADER)
	com:init(path, false)
	assert(statuses[#statuses] == "Połączono!", tostring(statuses[#statuses]))
	clock = 1002
	com:update(0)
	assert(statuses[#statuses] == "Połączono!", "3 s may pass without a tick")
	clock = 1005
	com:update(0)
	assert(statuses[#statuses] == "Brak taktu 5 s", tostring(statuses[#statuses]))
	local shown = #statuses
	com:update(0)
	assert(#statuses == shown, "the same status is not set again in every frame")
	write(bytes(0xFF), "ab")
	com:update(0)
	assert(statuses[#statuses] == "Połączono!", tostring(statuses[#statuses]))
	com.now = now
end)

T.test("a long text, written in two parts, is read whole and fast", function()
	reset()
	-- As the project file since protocol 5.6: hundreds of KB in one text.
	local text = string.rep("0123456789", 30000)
	write(HEADER .. bytes(0x02, 0x00) .. text:sub(1, 100000))
	com:init(path, false)
	com:update(0)
	local started = os.clock()
	write(text:sub(100001) .. "\0", "ab")
	for i = 1, 100 do
		com:update(0)
	end
	assert(os.clock() - started < 1, "reading a long text takes " .. (os.clock() - started) .. " s")
	assert(#T.notifications == 1 and T.notifications[1] == text, "the text is not read whole: " .. #(T.notifications[1] or ""))
end)

os.remove(path)
T.test("commands are sent only when connected, and the user is told when one is not, at most every 2 seconds", function()
	reset()
	local written = {}
	local saveFile = _Utils.saveFile
	local files = {}
	-- Catches the command file instead of writing it, and is put back below.
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.saveFile = function(file, data) table.insert(written, data) table.insert(files, file) end
	local now = com.now
	local clock = 1000
	-- A clock the test moves on, which is put back below.
	---@diagnostic disable-next-line: duplicate-set-field
	com.now = function() return clock end
	com.lastRefusedAt = nil
	-- The header has not been read yet.
	write(HEADER:sub(1, 6))
	com:init(path, false)
	assert(com:sendCommand("s A 1") == false and #written == 0, "sent before the header was read")
	assert(#T.notifications == 1 and T.notifications[1]:find("nie zostało wysłane", 1, true), tostring(T.notifications[1]))
	clock = clock + 1
	assert(com:sendCommand("s A 1") == false and #T.notifications == 1, "a notification a second after the last one")
	clock = clock + 1
	assert(com:sendCommand("s A 1") == false and #T.notifications == 2, "no notification two seconds after the last one")
	-- Not a log file of the server, and a log file of a newer protocol.
	for _, data in ipairs({"not a log file", bytes(0x70, 0xA0, 0xE0, 0x07, 0x05, 0x7F, 0x00, 0xFF)}) do
		write(data)
		com:init(path, false)
		assert(com:sendCommand("s A 1") == false and #written == 0, "sent to a file which cannot be read")
	end
	-- Connected.
	write(HEADER)
	com:init(path, false)
	assert(com:sendCommand("s A 1") == true and written[1] == "s A 1\n", tostring(written[1]))
	-- The command file is next to the log file.
	assert(files[1] == path:match("^(.*)/[^/]*$") .. "/command.txt", tostring(files[1]))
	_Utils.saveFile, com.now = saveFile, now
end)

T.finish()
