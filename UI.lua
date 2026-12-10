local class = require "lua.core.class"
---@type Gspot
local gui = require("Gspot")
local UIProjectList = require("UIProjectList")
local UISchematicList = require("UISchematicList")
local UITrainList = require("UITrainList")
local LineQueueView = require("LineQueueView")
local TrainStatusView = require("TrainStatusView")
local UITimetableEditor = require("UITimetableEditor")
local UIDialog = require("UIDialog")
local UITopPane = require("UITopPane")
local UIRightPane = require("UIRightPane")
local UITrainPane = require("UITrainPane")
local UIBottomPane = require("UIBottomPane")
local GuiRoot = require("gui.Root")
local GuiTheme = require("gui.Theme")

---@class UI : Class
---@overload fun(): UI
local UI = class:derive("UI")

function UI:new()
	self.U = 20
	--self.accentColor = {0.6, 0.4, 0.2}
	self.accentColor = {0.1, 0.5, 0.2}

	---@type table<string, Gspot.element>
	self.elements = {}
	---The tree of the interface built on `gui`, which takes the place of Gspot part by part: its panes are drawn below Gspot, and its windows
	---above it, and the mouse goes to them in that order from the top, see `:mousepressed()`.
	self.root = GuiRoot(_WWIDTH, _WHEIGHT)

	self.showAllTileProperties = false
end

---Returns the Gspot position for a centered window with size in tiles.
---@param w number Window width in tiles.
---@param h number Window height in tiles.
---@return Gspot.pos
function UI:getCenteredWindowDimensions(w, h)
	return {(_WWIDTH - w) / 2, (_WHEIGHT - h) / 2, w, h}
end

---Returns the Gspot position for the specified metrics in tiles.
---@param tx number X coordinate of the top left corner of the element.
---@param ty number Y coordinate of the top left corner of the element.
---@param tw number Width of the element in tiles.
---@param th number Height of the element in tiles.
---@param margin number? Margin of the element in pixels. Positive values will shrink the element, negative values will inflate it.
---@return Gspot.pos
function UI:tilesToPos(tx, ty, tw, th, margin)
	margin = margin or 0
	return {x = tx * self.U + margin, y = ty * self.U + margin, w = tw * self.U - margin * 2, h = th * self.U - margin * 2}
end

---Adds an element to the `elements` table.
---@private
---@param parent string? The parent element ID.
---@param id string? The ID of the element. If not specified, the element will not be added.
---@param element Gspot.element The Gspot element itself.
function UI:addElement(parent, id, element)
	if id then
		id = parent and parent .. "/" .. id or id
		self.elements[id] = element
	end
end

---Creates a new centered window.
---After all window widgets have been created, you should call `:hide()` on the window to hide all of its children.
---@param id string The ID of the window.
---@param title string The title of the window.
---@param tw number Window width in tiles.
---@param th number Window height in tiles.
---@return Gspot.group, Gspot.button # The window, and its close button, e.g. to be moved when the window is resized.
function UI:createCenteredWindow(id, title, tw, th)
	local window = gui:group(title, self:getCenteredWindowDimensions(tw * self.U, th * self.U))
	window.drag = true
	local x = gui:button("X", {x = window.pos.w - self.U, y = 0, w = self.U, h = self.U}, window)
	x.click = function(this) this.parent:hide() end
	self.elements[id] = window
	return window, x
end

---Adds a pane to the element list.
---@param parent string? The parent element ID.
---@param id string? The ID of the element. If not specified, the element will be inaccessible.
---@param title string? Text to be written on the pane.
---@param tx number X coordinate of the top left corner of the element.
---@param ty number Y coordinate of the top left corner of the element.
---@param tw number Width of the element in tiles.
---@param th number Height of the element in tiles.
---@return Gspot.group
function UI:addPane(parent, id, title, tx, ty, tw, th)
	local pos = self:tilesToPos(tx, ty, tw, th)
	local pane = gui:group(title, pos, parent and self.elements[parent])
	pane.style.bg = {0.2, 0.2, 0.2}
	if id then
		self:addElement(parent, id, pane)
	end
	return pane
end

---Adds a label to the element list.
---@param parent string? The parent element ID.
---@param id string? The ID of the element. If not specified, the element will be inaccessible.
---@param text string Text to be written on the label.
---@param tx number X coordinate of the top left corner of the element.
---@param ty number Y coordinate of the top left corner of the element.
---@param tw number Width of the element in tiles.
---@param th number Height of the element in tiles.
---@return Gspot.text
function UI:addLabel(parent, id, text, tx, ty, tw, th)
	local pos = self:tilesToPos(tx, ty, tw, th)
	local label = gui:text(text, pos, parent and self.elements[parent])
	if id then
		self:addElement(parent, id, label)
	end
	return label
end

---Adds a button to the element list.
---@generic T
---@param parent string? The parent element ID.
---@param id string? The ID of the element. If not specified, the element will be inaccessible.
---@param text string Text to be written on the button.
---@param tx number X coordinate of the top left corner of the element.
---@param ty number Y coordinate of the top left corner of the element.
---@param tw number Width of the element in tiles.
---@param th number Height of the element in tiles.
---@param executor T? Class instance which will execute the subsequent functions.
---@param onClick fun(executor: T, this: Gspot.button)? If specified, this function will be executed when the button is clicked.
---@return Gspot.button
function UI:addButton(parent, id, text, tx, ty, tw, th, executor, onClick)
	local pos = self:tilesToPos(tx, ty, tw, th, 1)
	local button = gui:button(text, pos, parent and self.elements[parent])
	if id then
		self:addElement(parent, id, button)
	end
	if onClick then
		button.click = function(this)
			onClick(executor, this)
		end
	end
	return button
end

---Adds a checkbox to the element list.
---@generic T
---@param parent string? The parent element ID.
---@param id string? The ID of the element. If not specified, the element will be inaccessible.
---@param text string Text to be written on the checkbox.
---@param tx number X coordinate of the top left corner of the element.
---@param ty number Y coordinate of the top left corner of the element.
---@param tw number Width of the element in tiles. This should be always 1.
---@param th number Height of the element in tiles. This should be always 1.
---@param executor T? Class instance which will execute the subsequent functions.
---@param onClick fun(executor: T, this: Gspot.checkbox)? If specified, this function will be executed when the checkbox is clicked.
---@return Gspot.checkbox
function UI:addCheckbox(parent, id, text, tx, ty, tw, th, executor, onClick)
	local pos = self:tilesToPos(tx, ty, tw, th, 1)
	local checkbox = gui:checkbox(text, pos, parent and self.elements[parent])
	if id then
		self:addElement(parent, id, checkbox)
	end
	if onClick then
		checkbox.click = function(this)
			gui[this.elementtype].click(this)
			onClick(executor, this)
		end
	end
	return checkbox
end

---Adds an input box to the element list.
---If the `mixed` field of the input is set, it shows "..." for values which differ between the edited objects (see `UIRightPane:prependValue()`).
---The first typed character then replaces the "...", Backspace and Delete clear it, and Enter leaves the values untouched.
---@generic T
---@param parent string? The parent element ID.
---@param id string? The ID of the element. If not specified, the element will be inaccessible.
---@param tx number X coordinate of the top left corner of the element.
---@param ty number Y coordinate of the top left corner of the element.
---@param tw number Width of the element in tiles.
---@param th number Height of the element in tiles.
---@param executor T? Class instance which will execute the subsequent functions.
---@param onChange fun(executor: T, this: Gspot.input)? If specified, this function will be executed when the text has changed.
---@param onSubmit fun(executor: T, this: Gspot.input)? If specified, this function will be executed when Enter is pressed while typing in this text box.
---@return Gspot.input
function UI:addInput(parent, id, tx, ty, tw, th, executor, onChange, onSubmit)
	local pos = self:tilesToPos(tx, ty, tw, th, 1)
	local input = gui:input(nil, pos, parent and self.elements[parent])
	if id then
		self:addElement(parent, id, input)
	end
	if onChange then
		input.keypress = function(this, key)
			local before = this.value
			if this.mixed and (key == "backspace" or key == "delete") then
				this.value, this.cursor = "", 0
			end
			gui[this.elementtype].keypress(this, key)
			self:onInputEdited(this, before, executor, onChange)
		end
		input.textinput = function(this, key)
			local before = this.value
			if this.mixed then
				this.value, this.cursor = "", 0
			end
			gui[this.elementtype].textinput(this, key)
			self:onInputEdited(this, before, executor, onChange)
		end
	end
	if onSubmit then
		input.done = function(this)
			if this.mixed then
				-- Nothing has been entered, so the differing values stay as they are.
				self:unfocus()
				return
			end
			onSubmit(executor, this)
		end
	end
	return input
end

---Calls the change handler of an input if its text has changed. Keys which do not change the text (e.g. arrows) are ignored,
---so that they do not write the text to the edited objects.
---@private
---@generic T
---@param input Gspot.input The input.
---@param before string The text of the input before the key has been handled.
---@param executor T? Class instance which will execute the handler.
---@param onChange fun(executor: T, this: Gspot.input) The change handler.
function UI:onInputEdited(input, before, executor, onChange)
	if input.value == before then
		return
	end
	input.mixed = false
	onChange(executor, input)
end

---Adds a combo box to the element list.
---@param parent string? The parent element ID.
---@param id string? The ID of the element. If not specified, the element will be inaccessible.
---@param tx number X coordinate of the top left corner of the element.
---@param ty number Y coordinate of the top left corner of the element.
---@param tw number Width of the element in tiles.
---@param th number Height of the element in tiles.
---@return Gspot.scrollgroup
function UI:addComboBox(parent, id, tx, ty, tw, th)
	local pos = self:tilesToPos(tx, ty, tw - 1, th)
	local box = gui:scrollgroup(nil, pos, parent and self.elements[parent])
	box.style.bg = {0.2, 0.2, 0.2}
	if id then
		self:addElement(parent, id, box)
	end
	return box
end

---Adds an entry to the combo box.
---@generic T
---@param parent string The parent element ID.
---@param id string The value identifying this entry.
---@param text string The text to be written on this entry.
---@param tx number X coordinate of the top left corner of the element.
---@param ty number Y coordinate of the top left corner of the element.
---@param tw number Width of the element in tiles.
---@param th number Height of the element in tiles.
---@param executor T? Class instance which will execute the subsequent functions.
---@param onClick fun(executor: T, this: Gspot.option)? If specified, this function will be executed when the entry is clicked.
---@param onDoubleClick fun(executor: T, this: Gspot.option)? If specified, this function will be executed when the entry is double clicked.
---@return Gspot.option
function UI:addEntry(parent, id, text, tx, ty, tw, th, executor, onClick, onDoubleClick)
	local pos = self:tilesToPos(tx, ty, tw, th)
	local entry = gui:option(text, pos, self.elements[parent], id)
	self:addElement(parent, id, entry)
	entry.click = function(this)
		this.parent.value = this.value
		if onClick then
			onClick(executor, this)
		end
	end
	if onDoubleClick then
		entry.dblclick = function(this)
			onDoubleClick(executor, this)
		end
	end
	return entry
end

---Removes an UI element by its reference.
---@param element Gspot.element The element to be removed.
function UI:removeElement(element)
	gui:rem(element)
	for id, e in pairs(self.elements) do
		if e == element then
			self.elements[id] = nil
		end
	end
end

---Removes all UI elements which are children of the specified element by its ID.
---@param id string The element ID to be removed all children of.
function UI:removeElementChildren(id)
	for eID, element in pairs(self.elements) do
		if _Utils.strStartsWith(eID, id .. "/") then
			gui:rem(element)
			self.elements[eID] = nil
		end
	end
end

---Returns the element with the focus, of Gspot or of the tree of the interface, if any.
---@return (Gspot.element|GuiElement)?
function UI:getFocus()
	return gui.focus or self.root.focus
end

---Unfocuses any currently focused Gspot element, for example an input box.
function UI:unfocus()
	-- Not `gui.focus = nil`: Gspot's own `unfocus` also restores the key repeat setting changed by input boxes.
	gui:unfocus()
	self.root:setFocus(nil)
end

---Takes the new size of the window: the tree of the interface is placed again at the scale following from it, and the panes of Gspot
---at the edges are moved to them.
---@param width number The width of the window, in pixels.
---@param height number The height of the window, in pixels.
function UI:resize(width, height)
	self.root:setSize(width, height)
	if self.topPane then
		self.topPane:resize()
	end
	local right = self.elements["right"]
	if right then
		right.pos.x, right.pos.h = width - 14 * self.U, height
	end
	local bottom = self.elements["bottom"]
	if bottom then
		bottom.pos.y, bottom.pos.w = height - self.U, width - 14 * self.U
	end
end

--######################################--
---------------- S E T U P ---------------
--######################################--

function UI:setup()
	gui.style.font = _Font
	gui.style.unit = self.U
	self.root:setScaleSetting(_Settings.uiScale)
	self.root:setTheme(GuiTheme(GuiTheme.PATH))

	self.projectList = UIProjectList(self)
	self.schematicList = UISchematicList(self)
	self.lineQueues = UITrainList(self, "lq", "Lista szlaków i pociągów czekających na wjazd", LineQueueView.COLUMNS, LineQueueView.getWindowLines)
	self.trains = UITrainList(self, "tr", "Lista pociągów - Najdłużej czekające na górze", TrainStatusView.COLUMNS, TrainStatusView.getWindowLines)
	self.timetableEditor = UITimetableEditor(self)
	self.dialog = UIDialog(self)
	self.topPane = UITopPane(self)
	self.rightPane = UIRightPane(self)
	self.trainPane = UITrainPane(self)
	self.bottomPane = UIBottomPane(self)
	self:hideWindows()
end

--######################################--
---------------- L O G I C ---------------
--######################################--

function UI:hideWindows()
	self.projectList:hide()
	self.schematicList:hide()
	self.lineQueues:hide()
	self.trains:hide()
	self.timetableEditor:hide()
	self.dialog:hide()
end

function UI:showProjectList()
	self:hideWindows()
	self.projectList:show()
end

function UI:showSchematicList()
	self:hideWindows()
	self.schematicList:show()
end

---Shows the window of the lines, see `LineQueueView`.
function UI:showLineQueues()
	self:hideWindows()
	self.lineQueues:show()
end

---Shows the window of the trains, see `TrainStatusView`.
function UI:showTrains()
	self:hideWindows()
	self.trains:show()
end

---Shows the editor of the timetables of the project, see `UITimetableEditor`.
function UI:showTimetables()
	self:hideWindows()
	self.timetableEditor:show()
end

---Shows a dialog over the other windows, see `UIDialog:show()`.
---@param title string The title of the window.
---@param lines string[] Up to two lines of text.
---@param choices UIDialogButton[] Up to three buttons, from the left.
function UI:showDialog(title, lines, choices)
	self.dialog:show(title, lines, choices)
end

function UI:isMouseInUI()
	-- Gspot has `false` there when the mouse is over none of its elements.
	return (gui.mousein and true or false) or self.root:isMouseIn(_MouseX or 0, _MouseY or 0)
end

--################################################--
---------------- U I   A C T I O N S ---------------
--################################################--

function UI:drawGrid()
	love.graphics.setColor(0, 1, 1)
	love.graphics.setLineWidth(1)
	for x = 0, _WWIDTH, self.U do
		love.graphics.line(x, 0, x, _WHEIGHT)
	end
	for y = 0, _WHEIGHT, self.U do
		love.graphics.line(0, y, _WWIDTH, y)
	end
end

--################################################################--
---------------- I N T E R N A L   C A L L B A C K S ---------------
--################################################################--

---Executed when the list of currently selected tiles is changed.
---@param tiles TileList The currently selected tiles.
function UI:onSelectedTilesChanged(tiles)
	self.rightPane:setValuesForTiles(tiles)
end

---Executed when a log file is loaded.
function UI:onComInit()
end

---Executed each time a log file is read by the communication module.
function UI:onComUpdated()
end

--##############################################--
---------------- C A L L B A C K S ---------------
--##############################################--

function UI:update(dt)
	gui:update(dt)
	self.root:update(dt, _MouseX or 0, _MouseY or 0)
	self.lineQueues:update(dt)
	self.trains:update(dt)
	TrainStatusView.updateMarks(dt)
end

function UI:draw()
	self.root:draw(self.root.panes)
	gui:draw()
	self.root:draw(self.root.windows)
	self.root:drawTip()
	--self:drawGrid()
end

function UI:keypressed(key)
	-- Ctrl+F5 reads the theme of the interface again, e.g. after its images have been drawn again.
	if key == "f5" and _Utils.isCtrlPressed() then
		local theme = self.root.theme
		theme:load()
		if #theme.problems > 0 then
			_Notifications:post(string.format("Wczytano grafiki interfejsu, problemów: %d (szczegóły w logu).", #theme.problems), NotificationColor.ORANGE)
		else
			_Notifications:post("Wczytano grafiki interfejsu.")
		end
		return
	end
	if self.root.focus then
		self.root:keypressed(key, {shift = love.keyboard.isDown("lshift", "rshift"), ctrl = _Utils.isCtrlPressed()})
	else
		gui:keypress(key)
	end
	if key == "f11" then
		self.showAllTileProperties = not self.showAllTileProperties
		local schematic = _Project:getCurrentSchematic()
		if schematic then
			self.rightPane:setValuesForTiles(schematic.selectedTiles)
		end
	end
end

function UI:textinput(t)
	if self.root.focus then
		self.root:textinput(t)
	elseif gui.focus then
		gui:textinput(t)
	end
end

---Returns whether the mouse at the given point goes to Gspot: it is over an element of Gspot, and not over a window of the tree of the interface,
---which are drawn above Gspot.
---@param x number
---@param y number
---@return boolean
function UI:isMouseInGspot(x, y)
	-- Gspot has `false` there when the mouse is over none of its elements.
	return (gui.mousein and true or false) and not self.root:isInWindows(self.root:getElementAt(x, y))
end

---Gives a press of the mouse to the windows of the tree of the interface, to Gspot, or to the panes of the tree, whichever is on top there.
function UI:mousepressed(x, y, button)
	if self:isMouseInGspot(x, y) then
		self.root:setFocus(nil)
		gui:mousepress(x, y, button)
	else
		gui:unfocus()
		self.root:mousepressed(x, y, button)
	end
end

function UI:mousereleased(x, y, button)
	gui:mouserelease(x, y, button)
	self.root:mousereleased(x, y, button)
end

function UI:wheelmoved(x, y)
	if self:isMouseInGspot(_MouseX or 0, _MouseY or 0) then
		gui:mousewheel(x, y)
	else
		self.root:wheelmoved(_MouseX or 0, _MouseY or 0, x, y)
	end
end

return UI
