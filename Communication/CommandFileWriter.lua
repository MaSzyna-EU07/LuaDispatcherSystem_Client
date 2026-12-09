local Class = require("lua.core.class")

---The command file of the server, `command.txt` next to its log file, which the server reads: the commands are appended to it, one per line.
---Whether a command may be sent is up to `Communication`.
---@class CommandFileWriter : Class
---@overload fun(logPath: string): CommandFileWriter
local CommandFileWriter = Class:derive("CommandFileWriter")

---Creates the writer of the command file of the server whose log file is at the given path.
---@param logPath string The path to the log file of the server.
function CommandFileWriter:new(logPath)
	local parts = _Utils.strSplit(logPath, "/")
	parts[#parts] = nil
	---The path to the command file.
	self.path = _Utils.strJoin(parts, "/") .. "/command.txt"
end

---Appends the given command to the command file. The file is opened only for the moment of writing it, so that the server can move it
---away to read it at any other time.
---@param command string The command.
function CommandFileWriter:write(command)
	_Utils.saveFile(self.path, command .. "\n", true)
end

return CommandFileWriter
