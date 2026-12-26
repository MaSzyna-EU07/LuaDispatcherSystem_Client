local class = require "lua.core.class"
local UIProjectList = require("UIProjectList")
local UISchematicList = require("UISchematicList")
local UITrainList = require("UITrainList")
local UIShuntingWindow = require("UIShuntingWindow")
local UINotificationHistory = require("UINotificationHistory")
local LineQueueView = require("LineQueueView")
local TrainStatusView = require("TrainStatusView")
local UITimetableEditor = require("UITimetableEditor")
local UIDialog = require("UIDialog")
local UITopPane = require("UITopPane")
local UIRightPane = require("UIRightPane")
local UITrainPane = require("UITrainPane")
local UITimetablePane = require("UITimetablePane")
local UISearchWindow = require("UISearchWindow")
local UIBottomPane = require("UIBottomPane")
local SchematicView = require("SchematicView")
local GuiRoot = require("gui.Root")
local GuiTheme = require("gui.Theme")

---@class UI : Class
---@overload fun(): UI
local UI = class:derive("UI")

function UI:new()
	---The tree of the interface (see `gui`): its panes, e.g. the top pane, and its windows above them.
	self.root = GuiRoot(_WWIDTH, _WHEIGHT)

	self.showAllTileProperties = false
end

---Returns the element of the interface which takes the keys, if any: the one with the focus, e.g. a text field, or the table of the editor
---of a trainset while it is shown, so that e.g. Delete never removes the tiles selected under its window.
---@return GuiElement?
function UI:getFocus()
	return self.root.focus or self.timetableEditor and self.timetableEditor:getKeyTarget()
end

---Takes the focus away from the element of the interface which has it, e.g. a text field.
function UI:unfocus()
	self.root:setFocus(nil)
end

---Takes the new size of the window: the tree of the interface is placed again at the scale following from it, and the picker of the tiles
---is moved under the top pane, which grows with the scale, with its buttons at the right pane. The schematic is shown between them,
---see `:placeSchematic()`.
---@param width number The width of the window, in pixels.
---@param height number The height of the window, in pixels.
function UI:resize(width, height)
	self.root:setSize(width, height)
	if _Picker and _Picker.setPosition then
		_Picker:setPosition(10, self.root.unit + 5, width - UIRightPane.WIDTH * self.root.unit)
		self:placeSchematic()
	end
end

---Gives the schematic the space from under the tiles of the picker to the timetable and the train pane, on the left of the right pane.
---@private
function UI:placeSchematic()
	local unit = self.root.unit
	local top = _Picker.boxY + _Picker.boxH + 2
	local lowerPanes = _Settings.lowerPanesCollapsed and 1 or UITrainPane.HEIGHT
	SchematicView.setArea(0, top, self.root.w - UIRightPane.WIDTH * unit, self.root.h - (1 + lowerPanes) * unit - top)
end

---Leaves only the titles of the timetable and of the train pane, which gives their space to the schematic, or shows them whole.
---@param collapsed boolean
function UI:setLowerPanesCollapsed(collapsed)
	_Settings.lowerPanesCollapsed = collapsed
	self.timetablePane:setCollapsed(collapsed)
	self.trainPane:setCollapsed(collapsed)
	self:placeSchematic()
end

--######################################--
---------------- S E T U P ---------------
--######################################--

function UI:setup()
	self.root:setScaleSetting(_Settings.uiScale)
	self.root:setTheme(GuiTheme(GuiTheme.PATH))

	self.projectList = UIProjectList(self)
	self.schematicList = UISchematicList(self)
	self.search = UISearchWindow(self)
	self.lineQueues = UITrainList(self, "lq", "Lista szlaków i pociągów czekających na wjazd", LineQueueView.COLUMNS, LineQueueView.getWindowLines)
	self.trains = UITrainList(self, "tr", "Lista pociągów - Najdłużej czekające na górze", TrainStatusView.COLUMNS, TrainStatusView.getWindowLines)
	self.shunting = UIShuntingWindow(self)
	self.notifications = UINotificationHistory(self)
	self.timetableEditor = UITimetableEditor(self)
	self.dialog = UIDialog(self)
	self.topPane = UITopPane(self)
	self.rightPane = UIRightPane(self)
	self.trainPane = UITrainPane(self)
	self.timetablePane = UITimetablePane(self)
	self.bottomPane = UIBottomPane(self)
	self:setLowerPanesCollapsed(_Settings.lowerPanesCollapsed)
	self:hideWindows()
end

--######################################--
---------------- L O G I C ---------------
--######################################--

function UI:hideWindows()
	self.projectList:hide()
	self.schematicList:hide()
	self.search:hide()
	self.lineQueues:hide()
	self.trains:hide()
	self.shunting:hide()
	self.notifications:hide()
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

---Shows the window of the search, see `UISearchWindow`.
function UI:showSearch()
	self:hideWindows()
	self.search:show()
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

---Shows the window of the shunting programs of the server, see `ShuntingProgramView`.
function UI:showShunting()
	self:hideWindows()
	self.shunting:show()
end

---Shows the window of the history of the notifications of the server, see `UINotificationHistory`.
function UI:showNotifications()
	self:hideWindows()
	self.notifications:show()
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

---Returns whether the mouse is over the interface, so that the schematic does not take it.
---@return boolean
function UI:isMouseInUI()
	return self.root:isMouseIn(_MouseX or 0, _MouseY or 0)
end

--################################################--
---------------- U I   A C T I O N S ---------------
--################################################--

function UI:drawGrid()
	love.graphics.setColor(0, 1, 1)
	love.graphics.setLineWidth(1)
	for x = 0, _WWIDTH, self.root.unit do
		love.graphics.line(x, 0, x, _WHEIGHT)
	end
	for y = 0, _WHEIGHT, self.root.unit do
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
	self.root:update(dt, _MouseX or 0, _MouseY or 0)
	self.lineQueues:update(dt)
	self.trains:update(dt)
	self.shunting:update(dt)
	self.notifications:update(dt)
	self.timetablePane:update(dt)
	TrainStatusView.updateMarks(dt)
end

function UI:draw()
	self.root:draw()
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
	-- Not over a question, which is to be answered first.
	if key == "f" and _Utils.isCtrlPressed() and not self.dialog:isShown() then
		self:showSearch()
		return
	end
	self.root:setFocus(self:getFocus())
	self.root:keypressed(key, {shift = love.keyboard.isDown("lshift", "rshift"), ctrl = _Utils.isCtrlPressed()})
	if key == "f11" then
		self.showAllTileProperties = not self.showAllTileProperties
		local schematic = _Project:getCurrentSchematic()
		if schematic then
			self.rightPane:setValuesForTiles(schematic.selectedTiles)
		end
	end
end

function UI:textinput(t)
	self.root:textinput(t)
end

function UI:mousepressed(x, y, button)
	self.root:mousepressed(x, y, button)
end

function UI:mousereleased(x, y, button)
	self.root:mousereleased(x, y, button)
end

function UI:wheelmoved(x, y)
	self.root:wheelmoved(_MouseX or 0, _MouseY or 0, x, y)
end

return UI
