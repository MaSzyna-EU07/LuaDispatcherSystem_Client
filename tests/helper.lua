-- Shared setup for the client tests. LÖVE is replaced with a stand-in, so the tests run in plain LuaJIT.
-- Every test file is run in its own LuaJIT process from the repository root: `luajit tests/run.lua`.
package.path = "./?.lua;" .. package.path

local helper = {count = 0, failures = 0}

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
	-- Checked by Gspot when it is loaded.
	_version_major = 11, _version_minor = 5, _version_revision = 0,
}, {__index = function() return helper.noop() end})

_Utils = require("lua.core.utils")
_Time = require("lua.core.Utils.TimeUtils")
_Dir = require("lua.core.Utils.DirUtils")
_TileDB = require("lua.core.TileDatabase")()
_Log = {write = function() end}
require("main_enums")
_WWIDTH, _WHEIGHT = 1600, 900
_T = 0
_Font = helper.noop()
---Notifications posted during the tests.
helper.notifications = {}
_Notifications = {post = function(_, text) table.insert(helper.notifications, text) end}
_UI = setmetatable({rightPane = helper.noop(), topPane = helper.noop(), bottomPane = helper.noop()}, {__index = function() return function() end end})
_Settings = {simPath = "/nonexistent/", scale = 1}
_Picker = {mode = "tile", electrified = true}

---Runs a single test case. A test fails when it throws an error (e.g. a failed `assert`).
---@param name string The test name.
---@param fn function The test body.
function helper.test(name, fn)
	helper.count = helper.count + 1
	local ok, err = pcall(fn)
	if not ok then
		helper.failures = helper.failures + 1
	end
	print((ok and "  PASS " or "  FAIL ") .. name .. (ok and "" or ("\n       " .. tostring(err))))
end

---Prints the summary of this file and exits with a non-zero code if anything failed.
function helper.finish()
	print(string.format("  %d/%d passed", helper.count - helper.failures, helper.count))
	os.exit(helper.failures == 0 and 0 or 1)
end

return helper
