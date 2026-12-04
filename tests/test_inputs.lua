-- Input boxes of the editor: only actual changes are written, and "..." (values differing between the selected tiles) is never written.
local T = dofile("tests/helper.lua")
local UI = require("UI")
local UIRightPane = require("UIRightPane")
local TileList = require("TileList")

local ui = UI()
local changes, submits = {}, {}
local executor = {}
local function onChange(_, input) table.insert(changes, input.value) end
local function onSubmit(_, input) table.insert(submits, input.value) end
---Returns a new input box with the given text, and clears the recorded calls.
local function newInput(text, mixed)
	-- A table: the elements of Gspot have no types, so their functions (`keypress`, `textinput`, `done`) are not known to LuaLS.
	local input = ui:addInput(nil, nil, 0, 0, 5, 1, executor, onChange, onSubmit) --[[@as table]]
	input.value, input.cursor, input.mixed = text, #text, mixed
	changes, submits = {}, {}
	return input
end

T.test("keys which do not change the text are not written", function()
	local input = newInput("40")
	for _, key in ipairs({"left", "right", "home", "end", "escape", "lshift"}) do
		input:keypress(key)
	end
	assert(#changes == 0 and input.value == "40", #changes .. " changes")
end)

T.test("typing and deleting is written after every change", function()
	local input = newInput("4")
	input:textinput("0")
	input:keypress("backspace")
	assert(table.concat(changes, ",") == "40,4", table.concat(changes, ","))
end)

T.test("the first typed character replaces the \"...\"", function()
	local input = newInput("...", true)
	input:textinput("5")
	assert(input.value == "5" and not input.mixed and table.concat(changes, ",") == "5", table.concat(changes, ","))
	input:textinput("0")
	assert(table.concat(changes, ",") == "5,50")
end)

T.test("Backspace and Delete clear the \"...\" for all tiles", function()
	for _, key in ipairs({"backspace", "delete"}) do
		local input = newInput("...", true)
		input:keypress(key)
		assert(input.value == "" and #changes == 1 and changes[1] == "", key)
	end
end)

T.test("an untouched \"...\" is neither written by moving around nor by Enter", function()
	local input = newInput("...", true)
	input:keypress("left")
	input:keypress("home")
	input:done()
	assert(#changes == 0 and #submits == 0 and input.value == "..." and input.mixed)
	-- Once edited, Enter submits as usual.
	input:textinput("7")
	input:done()
	assert(submits[1] == "7")
end)

T.test("the right pane marks inputs with differing values", function()
	local input = newInput("")
	local same, different = TileList(), TileList()
	same:insert({maxSpeed = 40}); same:insert({maxSpeed = 40})
	different:insert({maxSpeed = 40}); different:insert({maxSpeed = 60})
	UIRightPane.prependValue({}, input, different, "maxSpeed", "speed")
	assert(input.value == "..." and input.mixed == true)
	UIRightPane.prependValue({}, input, same, "maxSpeed", "speed")
	assert(input.value == "40" and input.mixed == false)
end)

T.finish()
