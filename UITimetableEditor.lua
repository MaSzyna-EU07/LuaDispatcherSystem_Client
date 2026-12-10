local Class = require("lua.core.class")
local Message = require("lua.core.Message")
local TimetableEditor = require("TimetableEditor")
local UITrainList = require("UITrainList")

---The window of the editor of the timetables of the project (see `Project.timetables`): the list of the timetables on the left, and the form
---of the timetable selected on the right: its header, the table of its stations with the arrivals and departures found as the server finds them,
---a hint for the input box being edited, e.g. the stations of the project, and what is wrong with the timetable. Each change is written
---to the data of the project at once, and saved with the project (see `Project:save()`).
---@class UITimetableEditor : Class
---@overload fun(ui: UI): UITimetableEditor
local UITimetableEditor = Class:derive("UITimetableEditor")

---The ID of the window.
local ID = "tt"
---The size of the window, in tiles.
local WIDTH, HEIGHT = 76, 36
---The width of the list of the timetables, in tiles, with its scroll bar.
local LIST_WIDTH = 30
---The width of the form, in tiles.
local FORM_WIDTH = WIDTH - LIST_WIDTH
---The rows of the form: the header, the titles of the columns of the stations, the first row of the stations, the hint and the problems.
local HEADER_Y, TITLES_Y, STATIONS_Y, HINT_Y, PROBLEMS_Y = 0, 2, 3, 28, 29
---The number of rows of the table of the stations.
local STATIONS_HEIGHT = HINT_Y - STATIONS_Y - 1
---The fields of the header of a timetable: the label, its input box, and the field it edits.
local HEADER_FIELDS = {
	{label = "Numer", x = 0, labelWidth = 3, width = 6},
	{label = "Kat.", x = 9, labelWidth = 2, width = 3, field = "category"},
	{label = "Start", x = 14, labelWidth = 3, width = 5, field = "start",
		tip = "Godzina odjazdu z pierwszej stacji, np. 09:40.\nZ +N, np. 06:10+1: N dni po pierwszym rozkładzie obiegu.\nBez dni: pierwszy dzień po przyjeździe poprzedniego rozkładu obiegu."},
	{label = "Linia", x = 22, labelWidth = 3, width = 4, field = "line"},
	{label = "Nazwa", x = 29, labelWidth = 3, width = 14, field = "name"},
}
---The color of the problems.
local PROBLEM_COLOR = {1, 0.4, 0.4}

---Constructs the window.
---@param ui UI UI which owns this window.
function UITimetableEditor:new(ui)
	self.ui = ui
	self.window = self.ui:createCenteredWindow(ID, "Rozkłady jazdy", WIDTH, HEIGHT)
	local add = self.ui:addButton(ID, nil, "Nowy", 0, 1, 4, 1, self, self.addTimetable)
	add.tip = "Dodaj nowy rozkład."
	local copy = self.ui:addButton(ID, nil, "Kopiuj", 4, 1, 4, 1, self, self.copyTimetable)
	copy.tip = "Dodaj kopię zaznaczonego rozkładu."
	local remove = self.ui:addButton(ID, nil, "Usuń", 8, 1, 4, 1, self, self.removeTimetable)
	remove.tip = "Usuń zaznaczony rozkład, także z jego obiegu."
	self.countLabel = self.ui:addLabel(ID, nil, "", 13, 1, LIST_WIDTH - 13, 1)
	-- The list of the timetables, with the titles of its columns.
	self.listSpans = UITrainList.getColumnSpans(TimetableEditor.TIMETABLE_COLUMNS, LIST_WIDTH - 1)
	local header = self.ui:addPane(ID, nil, nil, 0, 2, LIST_WIDTH, 1)
	header.style.bg = self.ui.accentColor
	for i, column in ipairs(TimetableEditor.TIMETABLE_COLUMNS) do
		self.ui:addLabel(ID, nil, column.title, self.listSpans[i].x, 2, self.listSpans[i].width, 1)
	end
	self.list = self.ui:addComboBox(ID, "list", 0, 3, LIST_WIDTH, HEIGHT - 3)
	self.form = self.ui:addPane(ID, "form", nil, LIST_WIDTH, 1, FORM_WIDTH, HEIGHT - 1)
	---The number of the timetable selected, or `nil` if there is none.
	---@type string?
	self.number = nil
	---The stations of the project, with their tracks, found when the window is shown, see `TimetableEditor.getStations()`.
	---@type table<string, table<string, true>>
	self.stations = {}
	---The labels of the arrival and the departure at each station.
	---@type {arrival: Gspot.text, departure: Gspot.text}[]
	self.timeLabels = {}
	---The lines of the list shown, joined, to tell whether the list has to be built again.
	self.shownList = nil
	---The labels of the hint and the problems of the form, once it has been built.
	---@type Gspot.text?
	self.hintLabel = nil
	---@type Gspot.text?
	self.problemsLabel = nil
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

---Shows this window, with the timetables of the project as they are now.
function UITimetableEditor:show()
	self.window:show()
	self.window:setlevel()
	self.list.scrollh:hide()
	self.stations = TimetableEditor.getStations(_Project)
	if not self:getTimetable() then
		self.number = _Utils.tableGetSortedKeys(self:getFile().timetables)[1]
	end
	self.shownList = nil
	self:refreshList()
	self:buildForm()
end

---Hides this window.
function UITimetableEditor:hide()
	self.window:hide()
end

---Returns whether this window is shown.
---@return boolean
function UITimetableEditor:isShown()
	return self.window.display == true
end

---Tells the project that its timetables have changed, and shows what follows from the change: the list, the times and the problems.
function UITimetableEditor:onChanged()
	_Project:markTimetablesUnsaved()
	self:refreshList()
	self:refreshDerived()
end

---Builds the list of the timetables again if its lines have changed, with the timetable selected marked.
function UITimetableEditor:refreshList()
	local file = self:getFile()
	local lines = TimetableEditor.getTimetableLines(file, self.stations)
	local texts = {tostring(self.number)}
	for i, line in ipairs(lines) do
		texts[i + 1] = line.text .. (line.color and "!" or "")
	end
	local joined = table.concat(texts, "\n")
	self.countLabel.label = string.format("Rozkładów: %d, obiegów: %d", #lines, #file.circulations)
	if joined == self.shownList then
		return
	end
	self.shownList = joined
	local listID = ID .. "/list"
	self.ui:removeElementChildren(listID)
	for i, line in ipairs(lines) do
		local entry = self.ui:addEntry(listID, line.timetableID, line.text, 0, i - 1, LIST_WIDTH - 1, 1, self, self.onTimetableClicked) --[[@as UITrainListEntry]]
		entry.fullText, entry.lineColor, entry.cells = line.text, line.color, line.cells
		entry.spans = {}
		for j, span in ipairs(self.listSpans) do
			entry.spans[j] = {x = span.x * self.ui.U, width = span.width * self.ui.U}
		end
		entry.draw = UITrainList.drawLine
	end
	self.list.value = self.number
end

---Selects the timetable of the given entry of the list.
---@param entry Gspot.option The entry.
function UITimetableEditor:onTimetableClicked(entry)
	self:select(tostring(entry.value))
end

---Selects the given timetable, and shows its form.
---@param number string? The number of the timetable, or `nil` for none.
function UITimetableEditor:select(number)
	self.ui:unfocus()
	self.number = number
	self.list.value = number
	self:buildForm()
end

---Builds the form of the timetable selected again: its header, its stations, the hint and the problems.
function UITimetableEditor:buildForm()
	local formID = ID .. "/form"
	-- All the elements of the form, also the ones without IDs, e.g. the labels, which `UI:removeElementChildren()` does not know.
	for i = #self.form.children, 1, -1 do
		self.ui:removeElement(self.form.children[i])
	end
	self.ui:removeElementChildren(formID)
	self.timeLabels = {}
	self.hintLabel, self.problemsLabel = nil, nil
	local data = self:getTimetable()
	if not data then
		self.ui:addLabel(formID, "empty", "Brak rozkładów. Dodaj nowy przyciskiem „Nowy”.", 1, HEADER_Y, FORM_WIDTH - 2, 1)
		return
	end
	for i, field in ipairs(HEADER_FIELDS) do
		local label = self.ui:addLabel(formID, nil, field.label, field.x, HEADER_Y, field.labelWidth, 1)
		label.tip = field.tip
		local input
		if field.field then
			input = self.ui:addInput(formID, "h_" .. field.field, field.x + field.labelWidth, HEADER_Y, field.width, 1, self, function(editor, this)
				TimetableEditor.setField(data, field.field, this.value)
				editor:onChanged()
			end)
			input.value = TimetableEditor.getFieldText(data[field.field], field.field)
		else
			input = self.ui:addInput(formID, "h_number", field.x + field.labelWidth, HEADER_Y, field.width, 1, self, nil, self.renameTimetable)
			input.value = self.number
			input.tip = "Numer rozkładu. Zmianę zatwierdza Enter."
		end
		input.tip = input.tip or field.tip
		input.cursor = #input.value
	end
	self:buildStations(data)
	local add = self.ui:addButton(formID, nil, "Dodaj stację", 0, HINT_Y - 1, 6, 1, self, function(editor)
		TimetableEditor.addStation(data, #(data.stations or {}))
		editor:onStationsChanged()
	end)
	add.tip = "Dodaj stację na końcu rozkładu."
	self.hintLabel = self.ui:addLabel(formID, "hint", "", 0, HINT_Y, FORM_WIDTH, 1)
	self.problemsLabel = self.ui:addLabel(formID, "problems", "", 0, PROBLEMS_Y, FORM_WIDTH, HEIGHT - 1 - PROBLEMS_Y)
	self.problemsLabel.style.labelfg = PROBLEM_COLOR
	self:refreshDerived()
end

---Builds the table of the stations of the given timetable: the titles of its columns, and a row of input boxes for each station, with
---the times found and the buttons which add a station after it, move it and remove it.
---@param data table The timetable data.
function UITimetableEditor:buildStations(data)
	local formID = ID .. "/form"
	local titles = self.ui:addPane(formID, nil, nil, 0, TITLES_Y, FORM_WIDTH, 1)
	titles.style.bg = self.ui.accentColor
	local x = 0
	local columnX = {}
	for i, column in ipairs(TimetableEditor.STATION_COLUMNS) do
		columnX[i] = x
		local label = self.ui:addLabel(formID, nil, column.title, x, TITLES_Y, column.width, 1)
		label.tip = column.tip
		x = x + column.width
	end
	local buttonsX = x
	local tableID = formID .. "/stations"
	self.ui:addComboBox(formID, "stations", 0, STATIONS_Y, FORM_WIDTH, STATIONS_HEIGHT)
	local stations = type(data.stations) == "table" and data.stations or {}
	local previous = nil
	for i, station in ipairs(stations) do
		local y = i - 1
		for j, column in ipairs(TimetableEditor.STATION_COLUMNS) do
			if column.field then
				local input = self.ui:addInput(tableID, string.format("%d_%s", i, column.field), columnX[j], y, column.width, 1, self, function(editor, this)
					TimetableEditor.setField(station, column.field, this.value, column.number)
					editor:onChanged()
					editor:showHint(station, column.field, this.value)
				end)
				input.value = TimetableEditor.getFieldText(station[column.field])
				input.cursor = #input.value
				input.tip = column.tip
				self:addInputHint(input --[[@as table]], station, column.field)
				if previous then
					previous.next = input
				end
				previous = input
			elseif column.title == "Przyj." then
				self.timeLabels[i] = self.timeLabels[i] or {}
				self.timeLabels[i].arrival = self.ui:addLabel(tableID, string.format("%d_arrival", i), "", columnX[j], y, column.width, 1)
			else
				self.timeLabels[i] = self.timeLabels[i] or {}
				self.timeLabels[i].departure = self.ui:addLabel(tableID, string.format("%d_departure", i), "", columnX[j], y, column.width, 1)
			end
		end
		local buttons = {
			{"+", "Dodaj stację po tej.", function() TimetableEditor.addStation(data, i) return true end},
			{"^", "Przesuń stację w górę.", function() return TimetableEditor.moveStation(data, i, -1) end},
			{"v", "Przesuń stację w dół.", function() return TimetableEditor.moveStation(data, i, 1) end},
			{"x", "Usuń stację.", function() TimetableEditor.removeStation(data, i) return true end},
		}
		for j, button in ipairs(buttons) do
			local element = self.ui:addButton(tableID, string.format("%d_b%d", i, j), button[1], buttonsX + j - 1, y, 1, 1, self, function(editor)
				local changed = button[3]()
				if changed then
					editor:onStationsChanged()
				end
			end)
			element.tip = button[2]
		end
	end
end

---Shows the hint of the input box of the given field of a station when it is clicked, and lets Tab complete the name of a station
---(see `TimetableEditor.complete()`) before going on to the next input box.
---@param input table The input box.
---@param station table The station.
---@param field string The field edited.
function UITimetableEditor:addInputHint(input, station, field)
	local click = input.click
	input.click = function(this)
		click(this)
		self:showHint(station, field, this.value)
	end
	local keypress = input.keypress
	input.keypress = function(this, key)
		if key == "tab" and field == "name" then
			local completed = TimetableEditor.complete(self.stations, this.value)
			if completed ~= this.value then
				this.value, this.cursor = completed, #completed
				TimetableEditor.setField(station, field, completed)
				self:onChanged()
				self:showHint(station, field, completed)
				return
			end
		end
		keypress(this, key)
	end
end

---Shows the hint for the input box of the given field of a station, see `TimetableEditor.getHint()`.
---@param station table The station.
---@param field string The field edited.
---@param text string The text of the input box.
function UITimetableEditor:showHint(station, field, text)
	if self.hintLabel then
		self.hintLabel.label = TimetableEditor.getHint(self.stations, station, field, text) or ""
	end
end

---Builds the table of the stations again after they have been added, moved or removed, and shows what follows from it.
function UITimetableEditor:onStationsChanged()
	self.ui:unfocus()
	self:buildForm()
	self:onChanged()
end

---Shows the times at the stations and the problems of the timetable selected, as they follow from its data now.
function UITimetableEditor:refreshDerived()
	local data = self:getTimetable()
	if not data or not self.problemsLabel then
		return
	end
	for i, time in ipairs(TimetableEditor.getStationTimes(data)) do
		local labels = self.timeLabels[i]
		if labels then
			labels.arrival.label, labels.departure.label = time.arrival, time.departure
		end
	end
	local texts = {}
	for i, problem in ipairs(TimetableEditor.checkTimetable(assert(self.number), data, self.stations)) do
		texts[i] = Message.toText(problem, "pl")
	end
	self.problemsLabel.label = table.concat(texts, "\n")
end

---Gives the timetable selected the number of the input box of its number, when Enter is pressed, or tells why it cannot be done.
---@param input Gspot.input The input box.
function UITimetableEditor:renameTimetable(input)
	self.ui:unfocus()
	local number = assert(self.number)
	local problem = TimetableEditor.renameTimetable(self:getFile(), number, input.value)
	if problem then
		_Notifications:post(problem, NotificationColor.RED)
		input.value = number
		return
	end
	self.number = _Utils.strTrim(input.value)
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
	self.ui:showDialog("Usuwanie rozkładu", {string.format("Usunąć rozkład %s?", number), "Zostanie usunięty także z obiegu."}, {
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
