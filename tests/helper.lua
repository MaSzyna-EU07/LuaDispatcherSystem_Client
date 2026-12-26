-- Shared setup for the client tests. LÖVE is replaced with a stand-in, so the tests run in plain LuaJIT.
-- Every test file is run in its own LuaJIT process from the repository root: `luajit tests/run.lua`.
package.path = "./?.lua;" .. package.path

-- The cases and the summary come from CORE; the stand-ins of this repository are added to it.
local helper = require("lua.core.Testing.Test")

---Returns an object on which every field is a function returning another such object. Stands in for LÖVE objects.
---@return table
function helper.noop()
	return setmetatable({}, {__index = function() return function() return helper.noop() end end})
end

---Calls made to `love.graphics.print`, with the color set at that moment: `{text, x, y, color = {r, g, b}}`.
helper.printed = {}
local color = nil
love = setmetatable({
	graphics = setmetatable({
		getDimensions = function() return 1600, 900 end,
		setColor = function(r, g, b)
			if type(r) == "table" then color = {r[1], r[2], r[3]} else color = {r, g, b} end
		end,
		print = function(text, x, y) table.insert(helper.printed, {text = text, x = x, y = y, color = color}) end,
	}, {__index = function() return function() return helper.noop() end end}),
	system = {getClipboardText = function() return "" end},
	-- The version of LÖVE, for the code which checks it.
	_version_major = 11, _version_minor = 5, _version_revision = 0,
}, {__index = function() return helper.noop() end})

_Utils = require("lua.core.utils")
_Time = require("lua.core.Utils.TimeUtils")
_Dir = require("lua.core.Utils.DirUtils")
_TileDB = require("lua.core.TileDatabase")()
_Log = {write = function() end}
_MapIndex = require("lua.core.MapIndex")()
_VehicleCatalog = require("lua.core.VehicleCatalog")()
require("main_enums")
_Draw = require("utils.DrawUtils")
-- The objects of the client, as `main.lua` makes them; a test may put its own in their place.
_Obj = require("Objects")()
_WWIDTH, _WHEIGHT = 1600, 900
_MouseX, _MouseY = 0, 0
_T = 0
_Font = helper.noop()
---Notifications posted during the tests.
helper.notifications = {}
_Notifications = {post = function(_, text) table.insert(helper.notifications, text) end}
_UI = setmetatable({rightPane = helper.noop(), topPane = helper.noop(), bottomPane = helper.noop()}, {__index = function() return function() end end})
_Settings = {simPath = "/nonexistent/", scale = 1}
_Picker = {mode = "tile", electrified = true}
-- The tests count the pixels with the units of 20 pixels, whatever the size of the unit chosen for the look of the client.
require("gui.Root").BASE_UNIT = 20

return helper
