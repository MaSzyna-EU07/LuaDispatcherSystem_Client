local Root = require("gui.Root")
local Widgets = require("gui.Widgets")
local Window = require("gui.Window")

---A button of a dialog: its text, and what it does. If the action returns `false`, the dialog stays open.
---@alias GuiDialogButton {text: string, action: (fun(): boolean?)?}

---A dialog asking the user to choose: a window with a title, up to two lines of text and up to three buttons, over the whole screen dimmed.
---While it is shown, nothing else takes the mouse nor the keys: Enter chooses its first button, and Escape its last one.
---@class GuiDialog : GuiLayer
---@overload fun(): GuiDialog
local Dialog = Root.Layer:derive("GuiDialog")

---The places of the buttons, from the left, for each number of buttons: one in the middle, two at the sides, three in all of them.
Dialog.PLACES = {{2}, {1, 3}, {1, 2, 3}}
---The smallest width of the dialog, in units. It is wider for a longer text, see `:fitWidth()`.
Dialog.MIN_WIDTH = 18
---The height of the dialog, in units.
Dialog.HEIGHT = 6
---The width of a button, in units.
Dialog.BUTTON_WIDTH = 4

---Creates a dialog, hidden.
function Dialog:new()
	Root.Layer.new(self, true)
	-- It takes the mouse over the whole screen, and keeps the focus within itself.
	self.transparent = false
	self.focusable = true
	self.focusScope = true
	self.visible = false
	self.window = self:add(Window("", Dialog.MIN_WIDTH, Dialog.HEIGHT), "window")
	self.window.raiseOnPress = false
	-- The close button of the window closes the dialog, as a button without an action.
	self.window.closeAction = function() self:hide() end
	self.lines = {
		self.window.content:add(Widgets.Label({left = 1, top = 0, right = 1, height = 1}), "line1"),
		self.window.content:add(Widgets.Label({left = 1, top = 1, right = 1, height = 1}), "line2"),
	}
	self.buttons = {}
	for i = 1, 3 do
		self.buttons[i] = self.window.content:add(Widgets.Button({top = 3, height = 1, width = Dialog.BUTTON_WIDTH}, "", function() self:choose(i) end), "button" .. i)
	end
	---The button shown in each of the three places, from the left, `nil` where there is none.
	---@type table<integer, GuiDialogButton>
	self.choices = {}
end

---Shows this dialog with the given title, text and buttons, over the other windows of its parent, with the focus.
---@param title string The title of the window.
---@param lines string[] Up to two lines of text.
---@param choices GuiDialogButton[] Up to three buttons, from the left. One is put in the middle, two at the sides.
function Dialog:show(title, lines, choices)
	self.window.title = title
	for i, label in ipairs(self.lines) do
		label:setText(lines[i] or "")
	end
	self.choices = {}
	if Dialog.PLACES[#choices] then
		for i, place in ipairs(Dialog.PLACES[#choices]) do
			self.choices[place] = choices[i]
		end
	end
	for i, button in ipairs(self.buttons) do
		button.visible = self.choices[i] ~= nil
		button.text = self.choices[i] and self.choices[i].text or ""
	end
	self:fitWidth(lines)
	self.visible = true
	self.window.visible = true
	local parent = self.parent
	if parent then
		for i, child in ipairs(parent.children) do
			if child == self then
				table.remove(parent.children, i)
				break
			end
		end
		table.insert(parent.children, self)
	end
	local root = self:getRoot()
	if root then
		root:setFocus(self)
		root.layoutDirty = true
	end
end

---Makes this dialog wide enough for the given lines of text to fit in one line each, but at least `MIN_WIDTH` units wide,
---with the places of the buttons at its sides and in its middle.
---@param lines string[] The lines of text.
function Dialog:fitWidth(lines)
	local root = self:getRoot()
	local width = Dialog.MIN_WIDTH
	if root then
		local font = root:getFont()
		for i, line in ipairs(lines) do
			-- The text with the margins of its label, and a unit on each side.
			width = math.max(width, math.ceil((font:getWidth(line) + root.unit / 2) / root.unit) + 2)
		end
	end
	self.window:setLayout({width = width, height = Dialog.HEIGHT, center = true})
	local places = {2, (width - Dialog.BUTTON_WIDTH) / 2, width - Dialog.BUTTON_WIDTH - 2}
	for i, button in ipairs(self.buttons) do
		button:setLayout({left = places[i], top = 3, width = Dialog.BUTTON_WIDTH, height = 1})
	end
end

---Hides this dialog.
function Dialog:hide()
	Root.Layer.hide(self)
end

---Does what the given button does, and closes the dialog, unless the action has returned `false`.
---@param index integer The place of the button, from the left.
function Dialog:choose(index)
	local choice = self.choices[index]
	local keepOpen = choice and choice.action and choice.action() == false
	if not keepOpen then
		self:hide()
	end
end

---Returns the places of the buttons shown, from the left.
---@return integer[]
function Dialog:getPlaces()
	local places = {}
	for i = 1, 3 do
		if self.choices[i] then
			table.insert(places, i)
		end
	end
	return places
end

---@param key string
function Dialog:onKeyPressed(key)
	local places = self:getPlaces()
	if key == "return" or key == "kpenter" then
		if places[1] then
			self:choose(places[1])
		else
			self:hide()
		end
		return true
	elseif key == "escape" then
		if places[#places] then
			self:choose(places[#places])
		else
			self:hide()
		end
		return true
	end
	return nil
end

function Dialog:onMousePressed()
	return true
end

---@param root GuiRoot
function Dialog:draw(root)
	love.graphics.setColor(root.theme:getColor("dim"))
	love.graphics.rectangle("fill", self.x, self.y, self.w, self.h)
end

return Dialog
