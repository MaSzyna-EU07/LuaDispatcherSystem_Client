-- Connection to the server's log file: the status shown to the user, reading errors and notifications.
local T = dofile("tests/helper.lua")
package.loaded["Station"] = require("lua.core.class"):derive("Station") -- The real one is tested elsewhere.
local Objects = require("Objects")
_Obj = Objects()
local com = dofile("communication.lua")

local statuses, logged = {}, {}
_UI.bottomPane = {setStatus = function(_, text) table.insert(statuses, text) end}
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
	com.init(path, false)
	assert(statuses[#statuses] == "Łączenie...", tostring(statuses[#statuses]))
	write(HEADER .. notify("x"), "wb")
	-- The file is rewritten as a whole: reconnect to read it from the start.
	com.init(path, false)
	assert(statuses[#statuses] == "Połączono!", tostring(statuses[#statuses]))
end)

T.test("a missing file is reported once while waiting for it", function()
	reset()
	com.init(path, false)
	for _ = 1, 5 do com.update(0) end
	assert(count(logged, "Log file not found") == 1 and count(statuses, "Oczekiwanie na plik") == 1)
	write(HEADER)
	com.update(0)
	assert(statuses[#statuses] == "Połączono!", tostring(statuses[#statuses]))
end)

T.test("a file with a wrong header is reported once and not read further", function()
	reset()
	write(bytes(0x01, 0x02, 0x03, 0x04, 0x05, 0x06) .. notify("x"))
	com.init(path, false)
	com.update(0)
	assert(com.readData.step == "invalid")
	assert(count(logged, "Verification failed") == 1, count(logged, "Verification failed") .. " errors")
	assert(statuses[#statuses] == "Błąd! (Nagłówek)", tostring(statuses[#statuses]))
end)

T.test("notifications: old ones are only printed, new ones are shown", function()
	reset()
	write(HEADER .. notify("old"))
	com.init(path, false)
	assert(#T.notifications == 0, "a notification from before the connection must not be shown")
	write(notify("new"), "ab")
	com.update(0)
	assert(#T.notifications == 1 and T.notifications[1] == "new", tostring(T.notifications[1]))
end)

os.remove(path)
T.finish()
