local Class = require("lua.core.class")
local Severity = require("lua.core.Utils.LogSeverity")

---The log file of the session of the server, which the client reads: where it is, and what has been written to it since the last read.
---The file is opened once it exists, as the client may start before the server, and read further as the server appends to it.
---What it contains is handled by `Communication`.
---@class LogFileReader : Class
---@overload fun(path: string): LogFileReader
local LogFileReader = Class:derive("LogFileReader")

---Creates the reader of the log file at the given path, not opened yet (see `:read()`).
---@param path string The path to the log file.
function LogFileReader:new(path)
	---The path to the log file.
	self.path = path
	---The file handle of the log file, once it has been opened.
	---@type file*?
	self.file = nil
end

---Returns the path to the log file of the session the server runs now, as it has written it to the `log.txt` file of the simulator,
---or `nil` and why not, for the user: no `log.txt` (e.g. a wrong path to the simulator, or it has never run), or no server in it.
---@param simPath string The path to the main directory of the simulator, with a trailing slash.
---@return string?, string?
function LogFileReader.findMostRecent(simPath)
	local logPath = simPath .. "log.txt"
	local log = _Utils.loadFile(logPath)
	if not log then
		-- Possibly incorrect simulator path (or the simulator has never been started yet).
		_Log.write("File not found: " .. logPath, Severity.FAIL)
		return nil, "Brak pliku `" .. logPath .. "`"
	end
	local line = _Utils.strFindLine(log, "lua: log: LuaDispatcher -> [INFO] [COMMUNICATION] File Name:")
	if line then
		-- Take everything after the label, as the file name contains the scenario name, which can contain spaces.
		-- Trailing whitespace is dropped too: log.txt contains Windows-esque \r\n line endings. But only sometimes.
		local filename = line:match("File Name: (.-)%s*$")
		if filename and filename ~= "" then
			return simPath .. filename
		end
	end
	_Log.write("File " .. logPath .. " doesn't appear to have launched Lua Dispatcher!", Severity.FAIL)
	return nil, "Plik `" .. logPath .. "` nie zawiera informacji o uruchomieniu Lua Dispatchera."
end

---Returns what has been written to the log file since the last read: all of it on the first read, an empty string if nothing new.
---Opens the file first, if it has not been opened yet. Returns `nil` if it cannot be opened, e.g. as the server has not created it yet.
---@return string?
function LogFileReader:read()
	if not self.file then
		self.file = io.open(self.path, "rb")
		if not self.file then
			return nil
		end
	end
	return self.file:read("*a")
end

---Closes the log file, if it has been opened.
function LogFileReader:close()
	if self.file then
		self.file:close()
		self.file = nil
	end
end

return LogFileReader
