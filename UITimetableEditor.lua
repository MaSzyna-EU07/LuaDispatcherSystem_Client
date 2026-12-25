local Class = require("lua.core.class")
local Message = require("lua.core.Message")
local TimetableEditor = require("TimetableEditor")
local TimetableFile = require("lua.core.TimetableFile")
local TrainGroups = require("lua.core.TrainGroups")
local EditorForm = require("EditorForm")
local Element = require("gui.Element")
local Widgets = require("gui.Widgets")
local Window = require("gui.Window")
local Table = require("gui.Table")
local TextInput = require("gui.TextInput")
local ScrollBox = require("gui.ScrollBox")
local UICirculationsTab = require("UICirculationsTab")
local UITrainsetsTab = require("UITrainsetsTab")
local UIShuntingTab = require("UIShuntingTab")
local UITrainsetEditor = require("UITrainsetEditor")

---The window of the editor of the timetables of the project (see `Project.timetables`), with four tabs: "Rozkłady", "Obiegi"
---(see `UICirculationsTab`), "Składy" (see `UITrainsetsTab`) and "Manewry" (see `UIShuntingTab`). The tab "Rozkłady": the table of the timetables on the left, and the form
---of the timetable selected on the right: its header, the table of its stations with the arrivals and departures found as the server finds them,
---a hint for the field being edited, e.g. the stations of the project, the circulations its train is made of (see `TrainGroups`), whose order can be
---changed where nothing depends on it, and what is wrong with the timetable. Each change is written
---to the data of the project at once, and saved with the project (see `Project:save()`). Tab goes through the fields in their order,
---and the field of the name of a station suggests in a list under it the stops which may come after the station before it, nearest first
---(see `MapIndex:getNextStops()`), or the stations of the project starting with its text.
---@class UITimetableEditor : Class
---@overload fun(ui: UI): UITimetableEditor
local UITimetableEditor = Class:derive("UITimetableEditor")

---The size of the window, in units, with its title bar and its row of the tabs.
local WIDTH, HEIGHT = 72, 37
---The tabs: their names, the texts of their buttons, and their widths in units.
local TABS = {{name = "timetables", text = "Rozkłady"}, {name = "circulations", text = "Obiegi"}, {name = "trainsets", text = "Składy"}, {name = "shunting", text = "Manewry"}}
---The width of the table of the timetables, in units.
local LIST_WIDTH = 28
---The width of the form, in units.
local FORM_WIDTH = WIDTH - LIST_WIDTH
---The rows of the form: the header, the titles of the columns of the stations, the first row of the stations, the hint, the circulations
---of the timetable with their title above, and the problems.
local HEADER_Y, TITLES_Y, STATIONS_Y, HINT_Y, TRAIN_Y, PROBLEMS_Y = 0, 2, 3, 22, 23, 30
---The number of rows of the table of the stations.
local STATIONS_HEIGHT = HINT_Y - STATIONS_Y - 1
---The fields of the header of a timetable: the label, its field, and the field of the timetable it edits (none for the number).
local HEADER_FIELDS = {
	{label = "Numer", x = 0, labelWidth = 3, width = 6},
	{label = "Kat.", x = 9, labelWidth = 2, width = 3, field = "category"},
	{label = "Start", x = 14, labelWidth = 3, width = 5, field = "start",
		tip = "Godzina odjazdu z pierwszej stacji, np. 09:40.\nZ +N, np. 06:10+1: N dni po pierwszym rozkładzie obiegu.\nBez dni: pierwszy dzień po przyjeździe poprzedniego rozkładu obiegu."},
	{label = "Linia", x = 22, labelWidth = 3, width = 4, field = "line"},
	{label = "Nazwa", x = 29, labelWidth = 3, width = 11, field = "name"},
}

---Constructs the window, hidden, in the layer of the windows of the tree of the interface of the given UI.
---@param ui UI UI which owns this window.
function UITimetableEditor:new(ui)
	self.ui = ui
	self.window = ui.root.windows:add(Window("Rozkłady jazdy", WIDTH, HEIGHT), "timetables")
	self.window.visible = false
	local content = self.window.content
	---The buttons of the tabs, and their containers, by their names.
	---@type table<string, GuiButton>
	self.tabButtons = {}
	---@type table<string, GuiElement>
	self.tabs = {}
	for i, definition in ipairs(TABS) do
		self.tabButtons[definition.name] = content:add(Widgets.Button({left = (i - 1) * 6, top = 0, width = 6, height = 1}, definition.text, function()
			self:showTab(definition.name)
		end), "tab_" .. definition.name)
		local container = content:add(Element({left = 0, top = 1, right = 0, bottom = 0}), definition.name)
		container.transparent = true
		self.tabs[definition.name] = container
	end
	self.countLabel = content:add(Widgets.Label({left = #TABS * 6 + 1, top = 0, width = 20, height = 1}), "count")
	---The name of the tab shown.
	self.tabName = "timetables"
	local tab = self.tabs.timetables
	local add = tab:add(Widgets.Button({left = 0, top = 0, width = 4, height = 1}, "Nowy", function() self:addTimetable() end), "add")
	add.tip = "Dodaj nowy rozkład."
	local copy = tab:add(Widgets.Button({left = 4, top = 0, width = 4, height = 1}, "Kopiuj", function() self:copyTimetable() end), "copy")
	copy.tip = "Dodaj kopię zaznaczonego rozkładu."
	local remove = tab:add(Widgets.Button({left = 8, top = 0, width = 4, height = 1}, "Usuń", function() self:removeTimetable() end), "remove")
	remove.tip = "Usuń zaznaczony rozkład, także z jego obiegu."
	local circulation = tab:add(Widgets.Button({left = 12, top = 0, width = 6, height = 1}, "Utwórz obieg", function() self:createCirculation() end), "circulation")
	circulation.tip = "Utwórz obieg z zaznaczonego rozkładu i przejdź do niego."
	self.table = tab:add(Table({left = 0, top = 1, width = LIST_WIDTH, bottom = 0}, TimetableEditor.TIMETABLE_COLUMNS, function(item) self:select(item and item.id) end,
		function(item) self:showCirculationOf(item.id) end), "list")
	self.form = tab:add(Element({left = LIST_WIDTH, top = 0, right = 0, bottom = 0}), "form")
	self.form.transparent = true
	---The places of the project where a circulation may start, found when the window is shown, see `TimetableEditor.getProjectPlaces()`.
	---@type {tracks: table<string, true>, sceneryEnds: table<string, true>, carriers: table<string, true>?}?
	self.places = nil
	self.circulationsTab = UICirculationsTab(self, self.tabs.circulations)
	self.trainsetsTab = UITrainsetsTab(self, self.tabs.trainsets)
	self.shuntingTab = UIShuntingTab(self, self.tabs.shunting)
	---The window of the editor of a trainset, shown in the place of this one, see `:editTrainset()`.
	self.trainsetEditor = UITrainsetEditor(self)
	---The number of the timetable selected, or `nil` if there is none.
	---@type string?
	self.number = nil
	---The stations of the project, with their tracks, found when the window is shown, see `TimetableEditor.getStations()`.
	---@type table<string, table<string, true>>
	self.stations = {}
	---The labels of the arrival and the departure at each station.
	---@type {arrival: GuiLabel, departure: GuiLabel}[]
	self.timeLabels = {}
	---The labels of the hint and the problems of the form, and the container of the stations, once the form has been built.
	---@type GuiLabel?
	self.hintLabel = nil
	---@type GuiLabel?
	self.problemsLabel = nil
	---@type GuiScrollBox?
	self.stationBox = nil
	---The button "Uzupełnij stacje", grayed out while the timetable misses no station of the map.
	---@type GuiButton?
	self.fillButton = nil
	---The table of the circulations of the timetable, and the buttons moving the group selected in it, by their steps.
	---@type GuiTable?
	self.trainTable = nil
	---@type table<integer, GuiButton>
	self.moveButtons = {}
end

---Returns the data of the file of the timetables of the project, see `TimetableEditor.getFile()`.
---@return table
function UITimetableEditor:getFile()
	return TimetableEditor.getFile(_Project)
end

---Returns the data of the timetable selected, or `nil` if there is none.
---@return table?
function UITimetableEditor:getTimetable()
	return self.number and self:getFile().timetables[self.number]
end

---Shows this window on top, with the timetables of the project as they are now.
function UITimetableEditor:show()
	self.window:show()
	self.stations = TimetableEditor.getStations(_Project)
	self.places = TimetableEditor.getProjectPlaces(_Project)
	-- The suggested stops and the missing stations are found by the index of the map as it is now.
	_Project:index()
	if not self:getTimetable() then
		self.number = _Utils.tableGetSortedKeys(self:getFile().timetables)[1]
	end
	self:refreshList()
	self:buildForm()
	self:showTab(self.tabName)
end

---Shows the given tab, and hides the other ones.
---@param name "timetables"|"circulations"|"trainsets"|"shunting" The name of the tab.
function UITimetableEditor:showTab(name)
	self.ui:unfocus()
	self.tabName = name
	for tabName, container in pairs(self.tabs) do
		if tabName == name then
			container:show()
		else
			container:hide()
		end
		self.tabButtons[tabName].selected = tabName == name
	end
	if name == "circulations" then
		self.circulationsTab:show()
	elseif name == "trainsets" then
		self.trainsetsTab:refresh()
	elseif name == "shunting" then
		self.shuntingTab:show()
	end
end

---Shows the given timetable in the tab "Rozkłady".
---@param number string The number of the timetable.
function UITimetableEditor:showTimetable(number)
	self:showTab("timetables")
	self:select(number)
end

---Shows the circulation of the given timetable in the tab "Obiegi", if it is of one.
---@param number string The number of the timetable.
function UITimetableEditor:showCirculationOf(number)
	local circulation = TimetableEditor.getCirculation(self:getFile(), number)
	if circulation then
		self.circulationsTab.id = tostring(circulation.id)
		self:showTab("circulations")
	end
end

---Creates a circulation of the timetable selected, and shows it in the tab "Obiegi": of the whole train, or of the part of the trains which has
---no circulation of the timetable yet (see `TimetableEditor.getNewCirculationPart()`), or tells why it cannot be done.
function UITimetableEditor:createCirculation()
	local number = self.number
	if not number then
		return
	end
	local part, problem = TimetableEditor.getNewCirculationPart(self:getFile(), number)
	if part == false then
		_Notifications:post(tostring(problem), NotificationColor.RED)
		return
	end
	self.circulationsTab.id = TimetableEditor.addCirculation(self:getFile(), number, part)
	self:onChanged()
	self:showTab("circulations")
end

---Shows the editor of the trainset at the given place in the place of this window, which comes back when the editor is closed, or tells that
---the trainset cannot be edited.
---@param place TrainsetPlace The place.
function UITimetableEditor:editTrainset(place)
	self.ui:unfocus()
	if self.trainsetEditor:show(place) then
		self.window:hide()
	end
end

---Returns the element which takes the keys while nothing has the focus: the table of the editor of a trainset, if it is shown.
---@return GuiElement?
function UITimetableEditor:getKeyTarget()
	return self.trainsetEditor:getKeyTarget()
end

---Hides this window, and the one of the editor of a trainset.
function UITimetableEditor:hide()
	self.window:hide()
	self.trainsetEditor:hide()
end

---Returns whether this window is shown.
---@return boolean
function UITimetableEditor:isShown()
	return self.window.visible
end

---Tells the project that its timetables have changed, and shows what follows from the change: the table, the times and the problems.
function UITimetableEditor:onChanged()
	_Project:markTimetablesUnsaved()
	self:refreshList()
	self:refreshDerived()
	if self.tabName == "circulations" then
		self.circulationsTab:refresh()
	elseif self.tabName == "trainsets" then
		self.trainsetsTab:refresh()
	elseif self.tabName == "shunting" then
		self.shuntingTab:refresh()
	end
end

---Builds the table of the timetables again if its lines have changed, with the timetable selected marked.
function UITimetableEditor:refreshList()
	local file = self:getFile()
	local lines = TimetableEditor.getTimetableLines(file, self.stations, _MapIndex)
	self.countLabel:setText(string.format("Rozkładów: %d, obiegów: %d", #lines, #file.circulations))
	local items = {}
	for i, line in ipairs(lines) do
		items[i] = {id = line.timetableID, text = line.text, cells = line.cells, color = line.color}
	end
	self.table:updateItems(items)
	self.table.list.selected = self.number
end

---Selects the given timetable, and shows its form.
---@param number string? The number of the timetable, or `nil` for none.
function UITimetableEditor:select(number)
	self.ui:unfocus()
	self.number = number
	self.table.list.selected = number
	self:buildForm()
end

---Builds the form of the timetable selected again: its header, its stations, the hint and the problems. The stations stay scrolled as they were.
---@param focusStation integer? The station whose name gets the focus, e.g. one just added.
function UITimetableEditor:buildForm(focusStation)
	local scroll = self.stationBox and self.stationBox.scroll or 0
	self.form:clear()
	self.timeLabels = {}
	self.hintLabel, self.problemsLabel, self.stationBox, self.trainTable = nil, nil, nil, nil
	local data = self:getTimetable()
	if not data then
		self.form:add(Widgets.Label({left = 1, top = HEADER_Y, width = FORM_WIDTH - 2, height = 1}, "Brak rozkładów. Dodaj nowy przyciskiem „Nowy”."), "empty")
		return
	end
	for i, field in ipairs(HEADER_FIELDS) do
		local label = self.form:add(Widgets.Label({left = field.x, top = HEADER_Y, width = field.labelWidth, height = 1}, field.label))
		label.ownTip = field.tip
		local layout = {left = field.x + field.labelWidth, top = HEADER_Y, width = field.width, height = 1}
		local input
		if field.field then
			input = self.form:add(TextInput(layout, TimetableEditor.getFieldText(data[field.field], field.field), function(text)
				TimetableEditor.setField(data, field.field, text)
				self:onChanged()
			end), "h_" .. field.field)
			input.tip = field.tip
		else
			input = self.form:add(TextInput(layout, self.number, nil, function(text) self:renameTimetable(text) end), "h_number")
			input.tip = "Numer rozkładu.\nZmianę zatwierdza Enter albo wyjście z pola."
			input.submitOnBlur = true
		end
	end
	self:buildStations(data)
	if self.stationBox then
		self.stationBox.scroll = scroll
	end
	local add = self.form:add(Widgets.Button({left = 0, top = HINT_Y - 1, width = 6, height = 1}, "Dodaj stację", function()
		TimetableEditor.addStation(data, #(data.stations or {}))
		self:onStationsChanged(#data.stations)
	end), "addStation")
	add.tip = "Dodaj stację na końcu rozkładu."
	local fill = self.form:add(Widgets.Button({left = 6, top = HINT_Y - 1, width = 7, height = 1}, "Uzupełnij stacje", function()
		self:addMissingStations(data)
	end), "addMissingStations")
	-- Grayed out while the timetable misses no station, see `:refreshDerived()`.
	self.fillButton = fill
	fill.tip = "Dodaj stacje z mapy, przez które pociąg przejeżdża między stacjami rozkładu, a których rozkład nie ma.\nCzas jazdy i kilometr dzielone są według odległości na mapie, stacje są bez postoju."
	self.hintLabel = self.form:add(Widgets.Label({left = 0, top = HINT_Y, width = FORM_WIDTH, height = 1}), "hint")
	self.form:add(Widgets.Label({left = 0, top = TRAIN_Y, width = 14, height = 1}, "Obiegi w pociągu, od lokomotywy"))
	self.moveButtons = {
		[-1] = self.form:add(Widgets.Button({left = 14, top = TRAIN_Y, width = 1, height = 1}, "", function() self:moveGroup(-1) end, "move_up"), "groupUp"),
		[1] = self.form:add(Widgets.Button({left = 15, top = TRAIN_Y, width = 1, height = 1}, "", function() self:moveGroup(1) end, "move_down"), "groupDown"),
	}
	self.moveButtons[-1].fallbackText, self.moveButtons[1].fallbackText = "^", "v"
	self.trainTable = self.form:add(Table({left = 0, top = TRAIN_Y + 1, right = 0, height = PROBLEMS_Y - TRAIN_Y - 1}, TimetableEditor.TRAIN_COLUMNS,
		function() self:refreshMoveButtons() end, function(item)
			self.circulationsTab.id = item.id
			self:showTab("circulations")
		end), "train")
	self.problemsLabel = self.form:add(Widgets.Label({left = 0, top = PROBLEMS_Y, width = FORM_WIDTH, bottom = 0}), "problems")
	self.problemsLabel.color = EditorForm.PROBLEM_COLOR
	self:refreshDerived()
	local root = self.ui.root
	local field = focusStation and self.stationBox and self.stationBox:find(string.format("%d/name", focusStation))
	if field then
		root:setFocus(field)
	end
end

---Builds the table of the stations of the given timetable: the titles of its columns, and a row of fields for each station, with
---the times found and the buttons which add a station after it, move it and remove it.
---@param data table The timetable data.
function UITimetableEditor:buildStations(data)
	-- The last title goes on over the buttons of the rows.
	local columnX = EditorForm.addTitles(self.form, TITLES_Y, TimetableEditor.STATION_COLUMNS, true)
	local box = self.form:add(ScrollBox({left = 0, top = STATIONS_Y, right = 0, height = STATIONS_HEIGHT}), "stations")
	-- The rows touch one another, and their fields stand apart within them, as the other elements of the window do.
	box.childMargin = 0
	self.stationBox = box
	local stations = _Utils.asTable(data.stations)
	for i, station in ipairs(stations) do
		local row = box:add(Element({left = 0, top = i - 1, right = 0, height = 1}), tostring(i))
		row.transparent = true
		row.childMargin = Widgets.ELEMENT_SPACING / 2
		for j, column in ipairs(TimetableEditor.STATION_COLUMNS) do
			local layout = {left = columnX[j], top = 0, width = column.width, bottom = 0}
			if column.field and not TimetableFile.isStationFieldUsed(column.field, i, #stations) then
				-- Not counted there, e.g. the stopping time of the first station: the train departs at the start.
				local label = row:add(Widgets.Label(layout, "—"), column.field)
				label.ownTip = column.field == "travelTime" and "Pierwsza stacja nie ma czasu jazdy." or "Pierwsza i ostatnia stacja nie mają postoju:\npociąg odjeżdża o godzinie startu i kończy bieg na ostatniej."
			elseif column.field then
				local input = row:add(TextInput(layout, TimetableEditor.getFieldText(station[column.field], column.field), function(text)
					TimetableEditor.setField(station, column.field, text, column.number)
					self:onChanged()
					self:showHint(station, column.field, text)
				end), column.field)
				input.tip = column.tip
				self:addInputHint(input, station, column.field, data, i)
			else
				local label = row:add(Widgets.Label(layout), column.title == "Przyj." and "arrival" or "departure")
				self.timeLabels[i] = self.timeLabels[i] or {}
				self.timeLabels[i][column.title == "Przyj." and "arrival" or "departure"] = label
			end
		end
		EditorForm.addRowButtons(row, columnX[#TimetableEditor.STATION_COLUMNS + 1], {
			{icon = "add", text = "+", tip = "Dodaj stację po tej.", action = function() TimetableEditor.addStation(data, i) return i + 1 end},
			{icon = "move_up", text = "^", tip = "Przesuń stację w górę.", action = function() return TimetableEditor.moveStation(data, i, -1) and 0 end},
			{icon = "move_down", text = "v", tip = "Przesuń stację w dół.", action = function() return TimetableEditor.moveStation(data, i, 1) and 0 end},
			{icon = "remove", text = "x", tip = "Usuń stację.", action = function() TimetableEditor.removeStation(data, i) return 0 end},
		}, function(changed) self:onStationsChanged(changed > 0 and changed or nil) end)
	end
end

---Adds the stations of the map missing in the given timetable (see `TimetableFile.addMissingStations()`), and tells which, or that there are none.
---@param data table The timetable data.
function UITimetableEditor:addMissingStations(data)
	local added = TimetableFile.addMissingStations(data, _MapIndex)
	if #added == 0 then
		_Notifications:post("Rozkład nie pomija żadnej stacji z mapy.", NotificationColor.GREEN)
		return
	end
	self:onStationsChanged()
	_Notifications:post("Dodano stacje: " .. table.concat(added, ", "), NotificationColor.GREEN)
end

---Shows the hint of the given field of a station when it gets the focus, and suggests the stations of the project for its name
---(see `TimetableEditor.findStations()`).
---@param input GuiTextInput The field.
---@param station table The station.
---@param field string The field edited.
---@param data table The timetable data.
---@param index integer The place of the station in the timetable.
function UITimetableEditor:addInputHint(input, station, field, data, index)
	local onFocus = input.onFocus
	input.onFocus = function(this)
		onFocus(this)
		self:showHint(station, field, this.text)
	end
	if field == "name" then
		-- The stops which may come after the station before it first, all of them already in an empty field.
		input.suggest = function(text)
			return TimetableEditor.suggestStations(self.stations, _MapIndex, data.stations or {}, index, text)
		end
	end
end

---Shows the hint for the field of the given field of a station, see `TimetableEditor.getHint()`.
---@param station table The station.
---@param field string The field edited.
---@param text string The text of the field.
function UITimetableEditor:showHint(station, field, text)
	if self.hintLabel then
		self.hintLabel:setText(TimetableEditor.getHint(self.stations, station, field, text) or "")
	end
end

---Builds the table of the stations again after they have been added, moved or removed, and shows what follows from it.
---@param focusStation integer? The station whose name gets the focus, e.g. one just added.
function UITimetableEditor:onStationsChanged(focusStation)
	self.ui:unfocus()
	self:buildForm(focusStation)
	self:onChanged()
end

---Shows the times at the stations and the problems of the timetable selected, as they follow from its data now.
function UITimetableEditor:refreshDerived()
	local data = self:getTimetable()
	if not data or not self.problemsLabel then
		return
	end
	if self.fillButton then
		self.fillButton.enabled = _MapIndex ~= nil and #TimetableFile.findMissingStations(assert(self.number), data, _MapIndex) > 0
	end
	for i, time in ipairs(TimetableEditor.getStationTimes(data)) do
		local labels = self.timeLabels[i]
		if labels then
			labels.arrival:setText(time.arrival)
			labels.departure:setText(time.departure)
		end
	end
	local texts = {}
	for i, problem in ipairs(TimetableEditor.checkTimetable(assert(self.number), data, self.stations, _MapIndex)) do
		texts[i] = Message.toText(problem, "pl")
	end
	self.problemsLabel:setText(table.concat(texts, "\n"))
	self:refreshTrain()
end

---Shows the circulations of the timetable selected, as they follow from the file now.
function UITimetableEditor:refreshTrain()
	local box = self.trainTable
	if not box then
		return
	end
	local items = {}
	for i, line in ipairs(TimetableEditor.getTrainLines(self:getFile(), assert(self.number))) do
		items[i] = {id = line.id, cells = line.cells, tip = line.tip, color = line.color}
	end
	box:updateItems(items)
	self:refreshMoveButtons()
end

---Lets the group of cars selected be moved where it can be, the tips telling why it cannot.
function UITimetableEditor:refreshMoveButtons()
	local id = self.trainTable and self.trainTable.list.selected
	for step, button in pairs(self.moveButtons) do
		local move, reason = TimetableEditor.planGroupMove(self:getFile(), assert(self.number), id, step)
		button.enabled = move ~= nil
		button.tip = (step < 0 and "Przesuń grupę bliżej lokomotywy." or "Przesuń grupę dalej od lokomotywy.") .. (reason and "\n" .. reason or "")
	end
end

---Moves the group of cars selected in the train of the timetable by one place, if it can be.
---@param step -1|1 -1 towards the locomotive, 1 away from it.
function UITimetableEditor:moveGroup(step)
	local number = assert(self.number)
	local move = TimetableEditor.planGroupMove(self:getFile(), number, self.trainTable and self.trainTable.list.selected, step)
	if move then
		TrainGroups.move(self:getFile(), number, move)
		self:onChanged()
	end
end

---Gives the timetable selected the given number, when Enter is pressed in the field of its number, or tells why it cannot be done.
---@param text string The number entered.
function UITimetableEditor:renameTimetable(text)
	local number = assert(self.number)
	local problem = TimetableEditor.renameTimetable(self:getFile(), number, text)
	if problem then
		EditorForm.refuse(self.form, "h_number", number, problem)
		return
	end
	self.number = _Utils.strTrim(text)
	self:onChanged()
end

---Adds a new timetable, and selects it.
function UITimetableEditor:addTimetable()
	local number = TimetableEditor.addTimetable(self:getFile())
	self:select(number)
	self:onChanged()
end

---Adds a copy of the timetable selected, and selects it.
function UITimetableEditor:copyTimetable()
	if not self.number then
		return
	end
	local number = TimetableEditor.copyTimetable(self:getFile(), self.number)
	self:select(number)
	self:onChanged()
end

---Removes the timetable selected, after asking, and selects the next one.
function UITimetableEditor:removeTimetable()
	local number = self.number
	if not number then
		return
	end
	self.ui:showDialog("Usuwanie rozkładu", TimetableEditor.getRemovalLines(self:getFile(), number), {
		{text = "Usuń", action = function()
			local file = self:getFile()
			local numbers = _Utils.tableGetSortedKeys(file.timetables)
			TimetableEditor.removeTimetable(file, number)
			local index = 1
			for i, other in ipairs(numbers) do
				if other == number then
					index = i
				end
			end
			local rest = _Utils.tableGetSortedKeys(file.timetables)
			self:select(rest[math.min(index, #rest)])
			self:onChanged()
		end},
		{text = "Anuluj"},
	})
end

return UITimetableEditor
