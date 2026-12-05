local Class = require("lua.core.class")

---A dialog asking the user to choose: a title, up to two lines of text, and up to three buttons, given each time it is shown.
---@class UIDialog : Class
---@overload fun(ui): UIDialog
local UIDialog = Class:derive("UIDialog")

---A button of a dialog: its text, and what it does. If the action returns `false`, the dialog stays open.
---@alias UIDialogButton {text: string, action: (fun(): boolean?)?}

---The places of the buttons, from the left, for each number of buttons: one in the middle, two at the sides, three in all of them.
local PLACES = {{2}, {1, 3}, {1, 2, 3}}
---The smallest width of the dialog, in tiles. It is wider for a longer text, see `UIDialog:fitWidth()`.
local MIN_WIDTH = 18
---The width of a button, in tiles.
local BUTTON_WIDTH = 4

---Constructs the dialog.
---@param ui UI UI which owns this window.
function UIDialog:new(ui)
	self.ui = ui
	self.window, self.closeButton = self.ui:createCenteredWindow("dlg", "", MIN_WIDTH, 6)
	self.lines = {
		self.ui:addLabel("dlg", "line1", "", 1, 1, MIN_WIDTH - 2, 1),
		self.ui:addLabel("dlg", "line2", "", 1, 2, MIN_WIDTH - 2, 1),
	}
	self.buttons = {}
	for i = 1, 3 do
		self.buttons[i] = self.ui:addButton("dlg", "b" .. i, "", 2 + (i - 1) * 5, 4, BUTTON_WIDTH, 1, self, function(dialog) dialog:choose(i) end)
	end
	---The button of the dialog shown now in each of the three places, from the left, `nil` where there is none.
	---@type table<integer, UIDialogButton>
	self.choices = {}
end

---Shows this dialog with the given title, text and buttons.
---@param title string The title of the window.
---@param lines string[] Up to two lines of text.
---@param choices UIDialogButton[] Up to three buttons, from the left. One is put in the middle, two at the sides.
function UIDialog:show(title, lines, choices)
	self.window.label = title
	for i, label in ipairs(self.lines) do
		label.label = lines[i] or ""
	end
	self:fitWidth(lines)
	self.choices = {}
	for i, place in ipairs(PLACES[#choices] or {}) do
		self.choices[place] = choices[i]
	end
	self.window:show()
	self.window:setlevel()
	for i, button in ipairs(self.buttons) do
		if self.choices[i] then
			button.label = self.choices[i].text
		else
			button:hide()
		end
	end
end

---Makes this dialog wide enough for the given lines of text to fit in one line each, but at least `MIN_WIDTH` tiles wide,
---centered on the screen, with the places of the buttons at its sides and in its middle.
---@private
---@param lines string[] The lines of text.
function UIDialog:fitWidth(lines)
	local unit = self.ui.U
	local width = MIN_WIDTH
	for i, line in ipairs(lines) do
		-- A label wraps its text at its width without half a tile, which Gspot keeps as its margin.
		width = math.max(width, math.ceil((_Font:getWidth(line) + unit / 2) / unit) + 2)
	end
	local pos = self.window.pos
	pos.w = width * unit
	pos.x = (_WWIDTH - pos.w) / 2
	self.closeButton.pos.x = pos.w - unit
	for i, label in ipairs(self.lines) do
		label.pos.w = (width - 2) * unit
	end
	local places = {2, (width - BUTTON_WIDTH) / 2, width - BUTTON_WIDTH - 2}
	for i, button in ipairs(self.buttons) do
		-- One pixel of margin, as `UI:addButton()` gives.
		button.pos.x = places[i] * unit + 1
	end
end

---Hides this dialog.
function UIDialog:hide()
	self.window:hide()
end

---Does what the given button of this dialog does, and closes the dialog, unless the action has returned `false`.
---@param index integer The place of the button, from the left.
function UIDialog:choose(index)
	local choice = self.choices[index]
	local keepOpen = choice and choice.action and choice.action() == false
	if not keepOpen then
		self:hide()
	end
end

return UIDialog
