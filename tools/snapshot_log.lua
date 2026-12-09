-- Reads a log file of the server (.dsl) with the parser of the client and prints the objects, the IDs, the notifications and the log
-- it has produced, to compare them before and after a change of `Communication/Communication.lua` (see "Tools" in README.md).
-- Usage, from the root of the repository: luajit tools/snapshot_log.lua <file.dsl> > before.txt
if not arg[1] then
	io.stderr:write("Usage: luajit tools/snapshot_log.lua <file.dsl>\n")
	os.exit(1)
end
package.path = "./?.lua;" .. package.path
_Utils = require("lua.core.utils")
local out = {}
local function w(...) table.insert(out, table.concat({...}, " ")) end
_Log = {write = function(text, severity) w("LOG", tostring(severity), tostring(text)) end}
local realPrint = print
print = function(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end w("PRINT", table.concat(t, " ")) end
_UI = {bottomPane = {setStatus = function(_, text, color, tip) w("STATUS", tostring(text), tostring(tip)) end, setTime = function() end}, onComInit = function() end, onComUpdated = function() end}
_Notifications = {post = function(_, text, color) w("NOTIFY", tostring(text), tostring(color and table.concat(color, ","))) end}
_Project = {getSchematic = function(_, id) w("HIGHLIGHT schematic", tostring(id)) return nil end}
local Objects = require("Objects")
_Obj = Objects()
local com = dofile("Communication/Communication.lua")()
_Com = com

-- The whole file at once, not in portions as in the interface.
com.FRAME_BUDGET = math.huge
com:init(arg[1], false)
-- A second read, as the client does each frame: the data written since is new, so notifications are posted.
com:update(0)

local function ser(v, depth)
	depth = depth or 0
	if type(v) ~= "table" then
		return tostring(v)
	end
	if depth > 0 and v.id ~= nil and type(v.id) ~= "table" then
		return "@" .. tostring(v.id)
	end
	local mt = getmetatable(v)
	if mt and mt.__tostring then
		return tostring(v)
	end
	if depth > 4 then
		return "..."
	end
	local keys = {}
	for k, val in pairs(v) do
		if type(val) ~= "function" then
			table.insert(keys, k)
		end
	end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local parts = {}
	for _, k in ipairs(keys) do
		table.insert(parts, tostring(k) .. "=" .. ser(v[k], depth + 1))
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

for _, kind in ipairs({"blockades", "timetables", "tracks", "switches", "semaphores", "vehicles"}) do
	local list = _Obj[kind]
	local keys = _Utils.tableGetSortedKeys(list)
	w("OBJECTS", kind, #keys)
	for _, k in ipairs(keys) do
		w(" ", k, ser(list[k], 0))
	end
end
for _, kind in ipairs(_Utils.tableGetSortedKeys(com.ids)) do
	w("IDS", kind, ser(com.ids[kind]))
end
w("VERSION", ser(com.version), "STEP", tostring(com.readData.step), "TIME", tostring(com.time and com.time:strDays()), "SEED", tostring(com.randomSeed))
realPrint(table.concat(out, "\n"))
