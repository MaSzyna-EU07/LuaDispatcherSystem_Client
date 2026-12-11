-- Text fields of the editor (`gui/TextInput.lua`): only actual changes are written, and "..." (values differing between the selected tiles)
-- is never written.
local T = dofile("tests/helper.lua")
local TextInput = require("gui.TextInput")
local UIRightPane = require("UIRightPane")
local TileList = require("TileList")

local changes, submits = {}, {}
---Returns a new field with the given text, mixed if asked, and clears the recorded calls.
---@param text string
---@param mixed boolean?
---@return GuiTextInput
local function newInput(text, mixed)
	local input = TextInput(nil, text, function(value) table.insert(changes, value) end, function(value) table.insert(submits, value) end)
	if mixed then
		input:setMixed()
	end
	changes, submits = {}, {}
	return input
end

T.test("keys which do not change the text are not written", function()
	local input = newInput("40")
	for _, key in ipairs({"left", "right", "home", "end", "lshift"}) do
		input:onKeyPressed(key, {})
	end
	assert(#changes == 0 and input.text == "40", #changes .. " changes")
	assert(input:onKeyPressed("escape", {}) == nil and input:onKeyPressed("tab", {}) == nil, "Escape and Tab go on to the root")
end)

T.test("typing and deleting is written after every change", function()
	local input = newInput("4")
	input:onTextInput("0")
	input:onKeyPressed("backspace", {})
	assert(table.concat(changes, ",") == "40,4", table.concat(changes, ","))
end)

T.test("the first typed character replaces the \"...\"", function()
	local input = newInput("", true)
	input:onTextInput("5")
	assert(input.text == "5" and not input.mixed and table.concat(changes, ",") == "5", table.concat(changes, ","))
	input:onTextInput("0")
	assert(table.concat(changes, ",") == "5,50")
end)

T.test("Backspace and Delete clear the \"...\" for all tiles", function()
	for _, key in ipairs({"backspace", "delete"}) do
		local input = newInput("", true)
		input:onKeyPressed(key, {})
		assert(input.text == "" and not input.mixed and #changes == 1 and changes[1] == "", key)
	end
end)

T.test("an untouched \"...\" is neither written by moving around nor by Enter", function()
	local input = newInput("", true)
	input:onKeyPressed("left", {})
	input:onKeyPressed("home", {})
	input:onSubmit()
	assert(#changes == 0 and #submits == 0 and input.mixed)
	-- Once edited, Enter submits as usual.
	input:onTextInput("7")
	input:onSubmit()
	assert(submits[1] == "7")
end)

T.test("the right pane marks inputs with differing values", function()
	local input = TextInput()
	local same, different = TileList(), TileList()
	same:insert({maxSpeed = 40}); same:insert({maxSpeed = 40})
	different:insert({maxSpeed = 40}); different:insert({maxSpeed = 60})
	UIRightPane.prependValue({}, input, different, "maxSpeed", "speed")
	assert(input.mixed == true)
	UIRightPane.prependValue({}, input, same, "maxSpeed", "speed")
	assert(input.text == "40" and input.mixed == false)
end)

T.finish()
