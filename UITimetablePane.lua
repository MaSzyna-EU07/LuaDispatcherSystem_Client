local Class = require("lua.core.class")
local TimetableStopState = require("lua.core.Enums.TimetableStopState")
local UITrainList = require("UITrainList")
local UITrainPane = require("UITrainPane")
local Element = require("gui.Element")
local Widgets = require("gui.Widgets")
local Table = require("gui.Table")

---The timetable of a station or a halt on the schematic shown (see `MapIndex:getStations()`), chosen with the buttons in the title if there are
---more of them, e.g. on a line: a row for each stop of a train there, so a train which goes through it more than once has a row for each time.
---It is on the left of the train pane, of the same height, and both are collapsed together, see `UI:setLowerPanesCollapsed()`. A double click
---on a train shows where it stands.
---@class UITimetablePane : Class
---@overload fun(ui: UI): UITimetablePane
local UITimetablePane = Class:derive("UITimetablePane")

---How often the table is refreshed, in seconds.
UITimetablePane.REFRESH_TIME = 1
---Where the buttons of the stations begin in the title, and the most a button has, in units.
UITimetablePane.STATIONS_X, UITimetablePane.STATION_WIDTH = 6, 9
---@alias UITimetableColumn {id: string, title: string, width: number?}
---All the columns, see `UITimetablePane.getColumns()`.
---@type UITimetableColumn[]
UITimetablePane.COLUMNS = {
	{id = "train", title = "Pociąg", width = 5},
	{id = "from", title = "Ze stacji"},
	{id = "to", title = "Do stacji"},
	{id = "arrival", title = "Przyj.", width = 5},
	{id = "departure", title = "Odj.", width = 5},
	{id = "track", title = "Tor", width = 2},
	{id = "platform", title = "Peron", width = 3},
}

---Colors of the rows, depending on the state of the train's stop at the station.
---@type table<TimetableStopState, [number, number, number]>
local STOP_STATE_COLORS = {
	[TimetableStopState.PENDING] = {1, 1, 1},
	[TimetableStopState.CURRENT] = {1, 1, 0},
	[TimetableStopState.SERVED] = {0.6, 0.6, 0.6},
	[TimetableStopState.SKIPPED] = {1, 0.5, 0}
}
---Color of a time if the train has arrived or departed according to the plan.
local ON_TIME_COLOR = {0, 1, 0}
---Color of a time if the train has arrived or departed late.
local LATE_COLOR = {1, 0.3, 0.3}
---Color of a time if the train has arrived or departed early.
local EARLY_COLOR = {0, 1, 1}

---Constructs the pane, above the bottom pane, from the left edge of the window to the train pane, in the layer of the panes of the tree
---of the interface of the given UI.
---@param ui UI UI which owns this pane.
function UITimetablePane:new(ui)
	self.ui = ui
	self.pane = ui.root.panes:add(Widgets.Panel({}), "timetable")
	local title = self.pane:add(Widgets.Panel({left = 0, top = 0, right = 0, height = 1}, "window_title"), "title")
	self.title = title:add(Widgets.Label({left = 0, top = 0, right = 0, bottom = 0}), "text")
	self.table = self.pane:add(Table({left = 0, top = 1, right = 0, bottom = 0}, UITimetablePane.getColumns(nil), nil, function(item)
		UITrainList.showTrain(item.value)
	end), "table")
	---Shown instead of the table when it would be empty.
	self.message = self.pane:add(Widgets.Label({left = 0, top = 1, right = 0, height = 1}), "message")
	---The schematic whose stations can be chosen.
	---@type Schematic?
	self.schematic = nil
	---The stations of that schematic, from the left.
	---@type SchematicStation[]
	self.stations = {}
	---The name of the station shown.
	---@type string?
	self.station = nil
	---The name of the station chosen on each schematic, kept until the program is closed.
	---@type table<Schematic, string>
	self.chosenStations = {}
	---The buttons of the stations in the title, if there are more of them than one, see `:buildStationButtons()`.
	self.stationButtons = title:add(Element({left = UITimetablePane.STATIONS_X, top = 0, right = 0, bottom = 0}), "stations")
	---The stops shown, in the order of the rows.
	---@type StationStop[]
	self.stops = {}
	---The row the table has been scrolled to last, see `:scrollToNextStop()`.
	---@type string?
	self.nextStop = nil
	---The time since the table has been refreshed last, in seconds.
	self.time = 0
	self:setCollapsed(false)
	self:refresh()
end

---Leaves only the title of this pane, or shows it whole.
---@param collapsed boolean
function UITimetablePane:setCollapsed(collapsed)
	self.collapsed = collapsed
	self.pane:setLayout({left = 0, bottom = 1, right = 14 + UITrainPane.WIDTH, height = collapsed and 1 or UITrainPane.HEIGHT})
	self:showTable()
	self:showTitle()
	-- Scrolled again once it is shown.
	self.nextStop = nil
end

---Shows the table, or the message instead of it if it has no rows, or none of them if this pane is collapsed.
---@private
function UITimetablePane:showTable()
	local empty = #self.table.givenItems == 0
	self.table.visible = not self.collapsed and not empty
	self.message.visible = not self.collapsed and empty
end

---Refreshes the table every `REFRESH_TIME` seconds, and at once when another schematic is shown.
---@param dt number Time delta in seconds.
function UITimetablePane:update(dt)
	self.time = self.time + dt
	if self.time >= UITimetablePane.REFRESH_TIME or _Project:getCurrentSchematic() ~= self.schematic then
		self:refresh()
	end
end

---Fills the table again if the stations or the stops have changed.
function UITimetablePane:refresh()
	self.time = 0
	local schematic = _Project:getCurrentSchematic()
	self.stations = schematic and _MapIndex:getStations(schematic) or {}
	local station = UITimetablePane.findStation(self.stations, schematic and self.chosenStations[schematic])
	local name = station and station.name
	local columns = UITimetablePane.getColumns(station)
	-- Another station is shown in the order of the times, also if the table has been sorted.
	if schematic ~= self.schematic or name ~= self.station or #columns ~= #self.table.columns then
		self.table:setColumns(columns)
		self.nextStop = nil
	end
	self.schematic, self.station = schematic, name
	self.stops = name and _Obj:getStationStops(name) or {}
	if not schematic then
		self.message:setText("Nie wybrano schematu.")
	else
		self.message:setText(station and "Żaden pociąg nie ma tej stacji w rozkładzie." or "Na tym schemacie nie ma żadnej stacji.")
	end
	self.table:updateItems(UITimetablePane.getItems(self.stops, station, columns))
	self:buildStationButtons()
	self:showTitle()
	self:showTable()
	self:scrollToNextStop()
end

---Returns the station of the given name, or the first one if it is not there or no name is given.
---@param stations SchematicStation[]
---@param name string?
---@return SchematicStation?
function UITimetablePane.findStation(stations, name)
	for i, station in ipairs(stations) do
		if station.name == name then
			return station
		end
	end
	return stations[1]
end

---Shows the timetable of the given station of the schematic shown, also when that schematic is shown again.
---@param name string The name of the station.
function UITimetablePane:chooseStation(name)
	if self.schematic then
		self.chosenStations[self.schematic] = name
		self:refresh()
	end
end

---Places a button for each station of the schematic in the title, from the left, with the station shown as the one pressed. They are made again
---only when the stations are not the same, so that a button stays while it is being clicked.
---@private
function UITimetablePane:buildStationButtons()
	local buttons = self.stationButtons.children --[=[@as GuiButton[]]=]
	local same = #buttons == #self.stations
	for i, station in ipairs(self.stations) do
		same = same and buttons[i].id == station.name
	end
	if not same then
		self.stationButtons:clear()
		for i, station in ipairs(self.stations) do
			local button = self.stationButtons:add(Widgets.Button({}, station.name, function() self:chooseStation(station.name) end), station.name)
			button.tip = "Pokaż rozkład stacji " .. station.name .. "."
		end
		buttons = self.stationButtons.children --[=[@as GuiButton[]]=]
	end
	-- Narrower if they would not fit in the title, which gets narrower with the window.
	local root = self.ui.root
	local space = root.w - (14 + UITrainPane.WIDTH + UITimetablePane.STATIONS_X) * root.unit - self.stationButtons:getChildMargin() * 2
	local width = math.min(UITimetablePane.STATION_WIDTH, math.floor(space / math.max(#buttons, 1)) / root.unit)
	for i, button in ipairs(buttons) do
		button.selected = button.id == self.station
		if button.layout.width ~= width then
			button:setLayout({left = (i - 1) * width, top = 0, width = width, bottom = 0})
		end
	end
end

---Shows the name of the station in the title, or the buttons instead of it if there are more stations and this pane is not collapsed.
---@private
function UITimetablePane:showTitle()
	self.stationButtons.visible = #self.stations > 1 and not self.collapsed
	if self.stationButtons.visible or not self.station then
		self.title:setText("Rozkład jazdy" .. (self.station and ":" or ""))
	else
		self.title:setText("Rozkład jazdy: " .. self.station)
	end
end

---Returns the columns of the table for the given station: the ones of the track and the platform only if it has numbered tracks, which a halt
---on a line has not.
---@param station SchematicStation?
---@return UITimetableColumn[]
function UITimetablePane.getColumns(station)
	local columns = {}
	for i, column in ipairs(UITimetablePane.COLUMNS) do
		if station and station.hasTracks or column.id ~= "track" and column.id ~= "platform" then
			table.insert(columns, column)
		end
	end
	return columns
end

---Scrolls the table so that the next train (see `UITimetablePane.getNextStop()`) is at the top, when it is another one than before. The table
---stays as the user has it if they sort it or have the mouse over it.
---@private
function UITimetablePane:scrollToNextStop()
	local list = self.table.list
	if not self.table.visible or self.table.sortColumn or list:contains(_MouseX, _MouseY) then
		return
	end
	local nextStop = UITimetablePane.getNextStop(self.stops)
	if nextStop and nextStop ~= self.nextStop then
		self.nextStop = nextStop
		list:scrollToItem(nextStop)
	end
end

---Returns the ID of the row of the given stop.
---@param stop StationStop
---@return string
function UITimetablePane.getID(stop)
	return string.format("%s#%d", stop.timetable.id, stop.index)
end

---Returns the ID of the row of the first of the given stops whose train has neither left the station nor ended its run there yet,
---or of the last one if all of them have.
---@param stops StationStop[] The stops, in the order of the rows.
---@return string?
function UITimetablePane.getNextStop(stops)
	for i, stop in ipairs(stops) do
		local timetable = stop.timetable
		local state = timetable:getStopState(stop.index)
		local ended = stop.index == #timetable.stations and timetable.stations[stop.index].arrivalAct ~= nil
		if not ended and (state == TimetableStopState.PENDING or state == TimetableStopState.CURRENT) then
			return UITimetablePane.getID(stop)
		end
	end
	local last = stops[#stops]
	return last and UITimetablePane.getID(last)
end

---Returns the rows of the table of the given stops: the color of a row shows the state of the stop, the ones of the times whether the train
---has been late.
---@param stops StationStop[] The stops, see `Objects:getStationStops()`.
---@param station SchematicStation? The station, see `MapIndex:getStations()`.
---@param columns UITimetableColumn[] The columns, see `UITimetablePane.getColumns()`.
---@return GuiListItem[]
function UITimetablePane.getItems(stops, station, columns)
	local items = {}
	for i, stop in ipairs(stops) do
		local timetable = stop.timetable
		local entry = timetable.stations[stop.index]
		local arrival, arrivalColor = UITimetablePane.getTimeDisplay(entry.arrival, entry.arrivalAct)
		local departure, departureColor = UITimetablePane.getTimeDisplay(entry.departure, entry.departureAct)
		local texts = {
			train = timetable.id,
			from = timetable:getFirstStationName(),
			to = timetable:getFinalStationName(),
			arrival = arrival,
			departure = departure,
			track = entry.track,
			platform = entry.track and station and station.platforms[entry.track],
		}
		local colors = {arrival = arrivalColor, departure = departureColor}
		local cells, cellColors = {}, {}
		for j, column in ipairs(columns) do
			cells[j], cellColors[j] = texts[column.id] or "", colors[column.id]
		end
		items[i] = {
			id = UITimetablePane.getID(stop),
			cells = cells,
			color = STOP_STATE_COLORS[timetable:getStopState(stop.index)],
			cellColors = cellColors,
			value = timetable.id,
		}
	end
	return items
end

---Returns the text and the color of a planned time.
---If the actual time is known, the time is green when it matches the plan, or the difference in minutes is added,
---for example `09:45 (+13)` for 13 minutes of delay or `09:45 (-2)` for being 2 minutes early.
---@param planned Time? The planned time. If absent, an empty text is returned.
---@param actual Time? The actual time, if the train has already arrived or departed.
---@return string
---@return [number, number, number]? color The color, or `nil` for the one of the row, if the actual time is not known.
function UITimetablePane.getTimeDisplay(planned, actual)
	if not planned then
		return "", nil
	end
	local text = _Time.timeToStr(planned, true)
	if not actual then
		return text, nil
	end
	-- Count only full minutes, so that half a minute late is still on time.
	local difference = (actual - planned):getInt()
	local minutes = difference >= 0 and math.floor(difference / 60) or -math.floor(-difference / 60)
	if minutes == 0 then
		return text, ON_TIME_COLOR
	end
	return string.format("%s (%s%d)", text, minutes > 0 and "+" or "", minutes), minutes > 0 and LATE_COLOR or EARLY_COLOR
end

return UITimetablePane
