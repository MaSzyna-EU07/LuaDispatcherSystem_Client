-- The editor of the timetables of the project (`TimetableEditor`, `UITimetableEditor`): the lists and the times shown, the changes of the timetables
-- and their stations, the hints, and the timetables saved with the project and read back the same.
local T = dofile("tests/helper.lua")
local TimetableEditor = require("TimetableEditor")
local Time = require("lua.core.Time")
local TimetableFile = require("lua.core.TimetableFile")
local json = require("lua.core.json")

---Returns the data of a file with two timetables in a circulation.
local function file()
	return {version = 1, timetables = {
		R1 = {start = "10:00", category = "ROJ", stations = {
			{name = "Warszawa Wschodnia", track = "4", travelTime = 0},
			{name = "Rembertów", track = "2", travelTime = 9, stopTime = 1},
			{name = "Sulejówek", track = "1", travelTime = 7},
		}},
		R2 = {start = "10:30", category = "ROJ", stations = {{name = "Sulejówek", track = "1", travelTime = 0}, {name = "Wołomin", travelTime = 12}}},
	}, circulations = {{id = "C1", start = {track = "T"}, timetables = {"R1", "R2"}}}}
end

---The stations of the project: two of the map with their tracks, and one behind an end of the scenery.
local STATIONS = {["Warszawa Wschodnia"] = {["4"] = true, ["6"] = true}, ["Rembertów"] = {["2"] = true, ["4"] = true}, ["Sulejówek"] = {["1"] = true}, ["Wołomin"] = {}}

T.test("the list shows each timetable with its route and circulation, in red the ones with a problem, and the times at the stations", function()
	local data = file()
	table.insert(data.timetables.R2.stations, 2, {name = "Nigdzie", travelTime = 5})
	local lines = TimetableEditor.getTimetableLines(data, STATIONS)
	assert(#lines == 2 and table.concat(lines[1].cells, "|") == "R1|ROJ|10:00|Warszawa Wschodnia - Sulejówek|C1", table.concat(lines[1].cells, "|"))
	assert(lines[1].color == nil and lines[2].color, "R2 goes to a station which is not in the project")
	assert(lines[1].text == "R1 | ROJ | 10:00 | Warszawa Wschodnia - Sulejówek | C1", lines[1].text)
	local times = TimetableEditor.getStationTimes(data.timetables.R1)
	assert(times[1].arrival == "10:00" and times[1].departure == "10:00")
	assert(times[2].arrival == "10:09" and times[2].departure == "10:10")
	assert(times[3].arrival == "10:17" and times[3].departure == "")
	-- The parts of a minute: in tenths, in superscript, rounded down; 0.1 of a minute is 6 seconds despite the error of the fraction.
	local fractions = {start = "10:00", stations = {{name = "A"}, {name = "B", travelTime = 2.1, stopTime = 0.45}, {name = "C", travelTime = 3.98},
		{name = "D", travelTime = 0.1}}}
	times = TimetableEditor.getStationTimes(fractions)
	assert(times[2].arrival == "10:02¹" and times[2].departure == "10:02⁵", times[2].arrival .. " " .. times[2].departure)
	-- Passing C at 10:06:31.8, at D at 10:06:37.8.
	assert(times[3].departure == "10:06⁵" and times[4].arrival == "10:06⁶", times[3].departure .. " " .. times[4].arrival)
	assert(TimetableEditor.formatTime(Time.dhms(1, 6, 10, 59)) == "06:10⁹+1" and TimetableEditor.formatStationTime(Time.hms(6, 10, 5)) == "06:10")
	data.timetables.R1.start = "x"
	assert(TimetableEditor.getStationTimes(data.timetables.R1)[2].arrival == "", "no times without a valid start")
end)

T.test("a station behind an end of the scenery takes any track, and a station of the map only its own", function()
	local data = file()
	assert(#TimetableEditor.checkTimetable("R2", data.timetables.R2, STATIONS) == 0)
	local problems
	assert(#TimetableEditor.checkTimetable("R2", {start = "10:00", stations = {{name = "X"}, {name = "Y"}}}, {}) == 0, "a project with no stations")
	-- Beyond the stations of the project, at the start and at the end, any station; between them, only the ones of the project.
	local beyond = {start = "10:00", stations = {{name = "Lublin"}, {name = "Sulejówek"}, {name = "Rembertuw"}, {name = "Rembertów"}, {name = "Wrzosów"}}}
	problems = TimetableEditor.checkTimetable("R3", beyond, STATIONS)
	assert(#problems == 1 and problems[1].values.station == "Rembertuw", tostring(problems[1]))
	data.timetables.R1.stations[2].track = "9"
	problems = TimetableEditor.checkTimetable("R1", data.timetables.R1, STATIONS)
	assert(#problems == 1 and tostring(problems[1]) == "Timetable R1: station Rembertów has no track 9", tostring(problems[1]))
end)

T.test("the fields are set from their input boxes: empty is no field, a number where there should be one, also with a comma", function()
	local station = {name = "A", stopTime = 1}
	TimetableEditor.setField(station, "stopTime", "")
	TimetableEditor.setField(station, "km", "12,5", true)
	TimetableEditor.setField(station, "speed", "x", true)
	TimetableEditor.setField(station, "name", " B ")
	assert(station.stopTime == nil and station.km == 12.5 and station.speed == "x" and station.name == "B")
	assert(TimetableEditor.getFieldText(nil) == "" and TimetableEditor.getFieldText(12.5) == "12.5")
end)

T.test("timetables are added, copied, renamed and removed, also in their circulations", function()
	local data = file()
	local number = TimetableEditor.addTimetable(data)
	assert(number == "NOWY" and TimetableEditor.addTimetable(data) == "NOWY_2" and #data.timetables.NOWY.stations == 2)
	local copy = TimetableEditor.copyTimetable(data, "R1")
	assert(TimetableEditor.copyTimetable(data, copy) == "R1_3", "a copy of a copy")
	assert(copy == "R1_2" and data.timetables.R1_2.stations ~= data.timetables.R1.stations, "a copy of its own")
	data.timetables.R1_2.stations[1].name = "X"
	assert(data.timetables.R1.stations[1].name == "Warszawa Wschodnia")
	assert(TimetableEditor.renameTimetable(data, "R2", "R1") == "Rozkład R1 już istnieje.")
	assert(TimetableEditor.renameTimetable(data, "R2", "") and TimetableEditor.renameTimetable(data, "R2", "A B"))
	assert(TimetableEditor.renameTimetable(data, "R2", "ROJ10898") == nil and data.timetables.ROJ10898 and not data.timetables.R2)
	assert(data.circulations[1].timetables[2] == "ROJ10898")
	TimetableEditor.removeTimetable(data, "R1")
	assert(not data.timetables.R1 and #data.circulations[1].timetables == 1)
end)

T.test("stations are added, moved and removed", function()
	local data = file().timetables.R1
	TimetableEditor.addStation(data, 0)
	assert(#data.stations == 4 and data.stations[1].name == nil and data.stations[1].travelTime == 0)
	assert(TimetableEditor.moveStation(data, 1, 1) and data.stations[2].name == nil)
	assert(not TimetableEditor.moveStation(data, 4, 1), "the last one stays")
	TimetableEditor.removeStation(data, 2)
	assert(#data.stations == 3 and data.stations[2].name == "Rembertów")
end)

T.test("the stations starting with the text are found, and the hint of a track tells the tracks of its station", function()
	assert(table.concat(TimetableEditor.findStations(STATIONS, "re"), ",") == "Rembertów")
	assert(table.concat(TimetableEditor.findStations(STATIONS, "W"), ",") == "Warszawa Wschodnia,Wołomin")
	assert(#TimetableEditor.findStations(STATIONS, "") == 0, "nothing for no text")
	assert(TimetableEditor.getHint(STATIONS, {}, "name", "re") == nil, "the name is suggested in a list instead")
	assert(TimetableEditor.getHint(STATIONS, {name = "Warszawa Wschodnia"}, "track", "") == "Tory stacji Warszawa Wschodnia: 4, 6")
	assert(TimetableEditor.getHint(STATIONS, {name = "Wołomin"}, "track", "") == nil, "no tracks known")
end)

T.test("the stations of the project are the ones of the tiles and the ones behind the ends of the scenery", function()
	local tiles = {{stationName = "A", stationTrack = 1}, {stationName = "A", stationTrack = "2"}, {sceneryEndStations = {"B", "C"}}, {}}
	local schematic = {forEachTile = function(_, f) for i, tile in ipairs(tiles) do f(tile, i, 1) end end}
	local project = {getSchematics = function() return {{shortcut = "S"}} end, getSchematic = function() return schematic end}
	local stations = TimetableEditor.getStations(project --[[@as Project]])
	assert(stations.A["1"] and stations.A["2"] and stations.B and not next(stations.B) and stations.C)
end)

---Returns the window of the editor on the new interface, with the data of the given file, and its UI, with a font of 10 pixels a byte.
local function newEditor(data, onUnsaved)
	local UI = require("UI")
	local UITimetableEditor = require("UITimetableEditor")
	_Project = {index = function() end, timetables = data, getSchematics = function() return {} end, markTimetablesUnsaved = onUnsaved or function() end}
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end} end
	local editor = UITimetableEditor(ui)
	editor:show()
	ui.root:updateLayout()
	return editor, ui
end

T.test("the window edits the timetable selected: its fields, its stations, the times and the problems shown, and the project is unsaved", function()
	local unsaved = 0
	local previous = _Project
	local editor, ui = newEditor(file(), function() unsaved = unsaved + 1 end)
	local form = editor.form
	assert(editor.number == "R1", "the first one selected")
	assert(editor.table.list.rows:find("R1") and editor.table.list.rows:find("R2"), "the table")
	local arrival = assert(form:find("stations/2/arrival")) --[[@as GuiLabel]]
	assert(arrival.text == "10:09", tostring(arrival.text))
	-- Typing a start moves the times.
	local start = assert(form:find("h_start")) --[[@as GuiTextInput]]
	start:onKeyPressed("backspace", {})
	start:onTextInput("5")
	assert(_Project.timetables.timetables.R1.start == "10:05" and arrival.text == "10:14" and unsaved == 2, arrival.text)
	-- A track which the station has not is told.
	editor.stations = STATIONS
	local track = assert(form:find("stations/2/track")) --[[@as GuiTextInput]]
	track:setText("")
	track:onTextInput("9")
	assert(editor.problemsLabel and editor.problemsLabel.text == "Rozkład R1: stacja Rembertów nie ma toru 9", tostring(editor.problemsLabel and editor.problemsLabel.text))
	-- The name of a station is suggested in a list under its field: the arrows and Enter put it in.
	local more = {["Warszawa Wschodnia"] = {}, ["Warszawa Wawer"] = {}, ["Warszawa Rembertów"] = {}}
	editor.stations = more
	local name = assert(form:find("stations/3/name")) --[[@as GuiTextInput]]
	name:setText("")
	ui.root:setFocus(name)
	ui.root:textinput("w")
	local suggestions = assert(name.suggestions)
	assert(suggestions.visible and table.concat(suggestions.items, ",") == "Warszawa Rembertów,Warszawa Wawer,Warszawa Wschodnia")
	ui.root:keypressed("down")
	ui.root:keypressed("return")
	assert(name.text == "Warszawa Wawer" and _Project.timetables.timetables.R1.stations[3].name == "Warszawa Wawer" and not suggestions.visible, name.text)
	-- Escape closes the list, and the field keeps the focus; Tab goes on to the next field.
	ui.root:keypressed("backspace")
	assert(suggestions.visible)
	ui.root:keypressed("escape")
	assert(not suggestions.visible and ui.root.focus == name)
	ui.root:keypressed("tab")
	assert(ui.root.focus == form:find("stations/3/track"), "the next field")
	assert(name.suggestions == nil and suggestions.parent == nil, "the list is gone with the focus")
	-- A click on a suggestion puts it in, without taking the focus from the field.
	ui.root:setFocus(name)
	name:setText("Warszawa")
	ui.root:textinput(" ")
	suggestions = assert(name.suggestions)
	ui.root:updateLayout()
	assert(suggestions.y == name.y + name.h and suggestions.x == name.x, "under the field")
	ui.root:mousepressed(suggestions.x + 5, suggestions.y + 25, 1)
	assert(ui.root.focus == name)
	ui.root:mousereleased(suggestions.x + 5, suggestions.y + 25, 1)
	assert(name.text == "Warszawa Wawer", name.text)
	editor.stations = STATIONS
	-- A station added after the first one: its name gets the focus.
	local add = assert(form:find("stations/1/b1"))
	local icons = {}
	for j = 1, 4 do
		local button = assert(form:find("stations/1/b" .. j)) --[[@as GuiButton]]
		icons[j] = button.icon .. "/" .. tostring(button.fallbackText)
	end
	assert(table.concat(icons, ",") == "add/+,move_up/^,move_down/v,remove/x", table.concat(icons, ","))
	ui.root:mousepressed(add.x + 2, add.y + 2, 1)
	ui.root:mousereleased(add.x + 2, add.y + 2, 1)
	assert(#_Project.timetables.timetables.R1.stations == 4 and form:find("stations/4/name"), "a row more")
	assert(ui.root.focus == form:find("stations/2/name"), "the new station")
	-- Renamed with Enter.
	local number = assert(form:find("h_number")) --[[@as GuiTextInput]]
	number:setText("ROJ1")
	number:onSubmit()
	assert(editor.number == "ROJ1" and _Project.timetables.timetables.ROJ1 and editor.table.list.rows:find("ROJ1"))
	assert(_Project.timetables.circulations[1].timetables[1] == "ROJ1" and editor.table.list.selected == "ROJ1")
	-- A number taken is told, and the field shows the number again.
	T.notifications = {}
	number:setText("R2")
	number:onSubmit()
	assert(T.notifications[1] == "Rozkład R2 już istnieje." and number.text == "ROJ1")
	-- A new one.
	editor:addTimetable()
	assert(editor.number == "NOWY" and form:find("stations/2/name"))
	_Project = previous
end)

T.test("a timetable selected in the table shows its form, the stations stay scrolled when changed, and the starts are shown the same way", function()
	local previous = _Project
	local data = file()
	data.timetables.R1.start = "9:40"
	for i = 1, 30 do
		table.insert(data.timetables.R2.stations, {name = "S" .. i, travelTime = 1})
	end
	local editor, ui = newEditor(data)
	assert(TimetableEditor.getTimetableLines(data, nil)[1].cells[3] == "09:40")
	local start = assert(editor.form:find("h_start")) --[[@as GuiTextInput]]
	assert(start.text == "09:40")
	start:setText("9:4")
	start:onTextInput("5")
	assert(data.timetables.R1.start == "09:45", data.timetables.R1.start)
	-- Selected by a click on its row.
	ui.root:updateLayout()
	local row = assert(editor.table.list.rows:find("R2"))
	ui.root:mousepressed(row.x + 5, row.y + 5, 1)
	ui.root:mousereleased(row.x + 5, row.y + 5, 1)
	assert(editor.number == "R2" and editor.form:find("stations/32/name"))
	ui.root:updateLayout()
	local box = assert(editor.stationBox)
	box:setScroll(100)
	ui.root:updateLayout()
	local remove = assert(editor.form:find("stations/10/b4"))
	ui.root:mousepressed(remove.x + 2, remove.y + 2, 1)
	ui.root:mousereleased(remove.x + 2, remove.y + 2, 1)
	ui.root:updateLayout()
	assert(#data.timetables.R2.stations == 31 and editor.stationBox and editor.stationBox.scroll == 100, "still scrolled")
	_Project = previous
end)

---Returns the data of a file with the train R3 of a locomotive with its cars W1, which the cars W2 join, coming by R2.
local function joinedFile()
	local function stations(...)
		local list = {}
		for i, name in ipairs({...}) do
			list[i] = {name = name, travelTime = i > 1 and 5 or 0, stopTime = 1}
		end
		return {start = "10:00", category = "MPE", stations = list}
	end
	return {version = 1, timetables = {R1 = stations("A", "D"), R2 = stations("B", "D"), R3 = stations("D", "E", "F"), R4 = stations("E", "G"), R5 = stations("X", "Y")}, circulations = {
		{id = "L", part = "locomotive", start = {track = "T"}, timetables = {"R1", "R3"}},
		{id = "W1", part = "cars", start = {track = "T"}, timetables = {"R1", "R3"}},
		{id = "W2", part = "cars", start = {track = "U"}, timetables = {"R2", "R3"}},
		{id = "W3", part = "cars", disabled = true, start = {track = "U"}, timetables = {"R3"}},
	}}
end

T.test("the circulations of a timetable are shown from the locomotive, each with its way in the train, and where it comes from and goes on to", function()
	local data = joinedFile()
	local function show(number)
		local texts = {}
		for i, line in ipairs(TimetableEditor.getTrainLines(data, number)) do
			texts[i] = table.concat(line.cells, "|")
		end
		return table.concat(texts, "\n")
	end
	assert(show("R3") == "L (L)|(A -) D - F\nW2 (W)|(B -) D - F\nW1 (W)|(A -) D - F\nW3 (W)|D - F", show("R3"))
	table.insert(data.circulations[3].timetables, "R4")
	assert(show("R3") == "L (L)|(A -) D - F\nW1 (W)|(A -) D - F\nW2 (W)|(B -) D - E (- G)\nW3 (W)|D - F", show("R3"))
	assert(show("R1") == "L (L)|A - D (- F)\nW1 (W)|A - D (- F)", show("R1"))
	-- A disabled one is shown as if it were in the train.
	data.circulations[4].timetables = {"R3", "R4"}
	local disabled = TimetableEditor.getTrainLines(data, "R3")[4]
	assert(disabled.cells[2] == "D - E (- G)" and disabled.color == TimetableEditor.DISABLED_COLOR and disabled.tip:find("Obieg jest wyłączony.", 1, true), disabled.cells[2])
	data.circulations[4].timetables = {"R3"}
	assert(TimetableEditor.getTrainLines(data, "R3")[3].tip:find("Przyjeżdża rozkładem R2\nJedzie dalej rozkładem R4, odłączany na stacji E", 1, true))
	assert(show("R5") == "" and #TimetableEditor.getRemovalLines(data, "R5") == 1, "in no circulation: only the question")
	assert(TimetableEditor.getRemovalLines(data, "R4")[2] == "Zostanie usunięty także z obiegu: W2." and TimetableEditor.getRemovalLines(data, "R1")[2] == "Zostanie usunięty także z obiegów: L, W1.")
	-- A second circulation of the whole train.
	table.insert(data.circulations, {id = "P", start = {track = "V"}, timetables = {"R3"}})
	local lines = TimetableEditor.getTrainLines(data, "R3")
	assert(#lines == 5 and lines[5].id == "P" and lines[5].color and lines[5].cells[2] == "D - F")
end)

T.test("the group selected is moved with the buttons where its order does not matter, and the order is kept when a circulation is renamed", function()
	local previous = _Project
	local data = joinedFile()
	local editor = newEditor(data)
	editor:select("R3")
	local list = assert(editor.trainTable).list
	local up, down = editor.moveButtons[-1], editor.moveButtons[1]
	assert(#list.items == 4 and not up.enabled and not down.enabled and up.tip:find("Zaznacz grupę"))
	list:select("L")
	assert(not up.enabled and not down.enabled and up.tip:find("tylko kolejność grup"))
	list:select("W2")
	assert(not up.enabled and down.enabled and up.tip:find("nie ma innej grupy"))
	down:onClick()
	assert(table.concat(data.timetables.R3.groupOrder, ",") == "W1,W2" and list.items[2].id == "W1" and list.selected == "W2" and up.enabled and not down.enabled)
	assert(TimetableEditor.renameCirculation(data, "W2", "W9") == nil and table.concat(data.timetables.R3.groupOrder, ",") == "W1,W9")
	assert(json.decode(TimetableFile.encode(data)).timetables.R3.groupOrder[2] == "W9")
	-- Where it leaves the train on the way, the order follows from it.
	table.insert(data.circulations[3].timetables, "R4")
	editor:onChanged()
	list:select("W9")
	assert(not up.enabled and up.tip:find("nie jadą razem do końca"), up.tip)
	-- A double click goes to the circulation.
	list.activateAction(list.items[2])
	assert(editor.tabName == "circulations" and editor.circulationsTab.id == "W1")
	_Project = previous
end)

T.test("the timetables are saved with the project only when they have been changed, in a fixed order, and read back the same", function()
	local Project = require("Project")
	local project = Project()
	local path = os.tmpname()
	project.getTimetablesPath = function() return path end
	project.getSavePath = function() return path .. "_project.json" end
	project.name = "test"
	os.remove(path)
	project.timetables = file()
	project:save()
	assert(_Utils.loadFile(path) == nil, "not changed: not saved")
	project:markTimetablesUnsaved()
	assert(project:isUnsaved())
	project:save()
	local text = assert(_Utils.loadFile(path))
	assert(text == TimetableFile.encode(file()) and not project.timetablesUnsaved)
	project:loadTimetables()
	assert(TimetableFile.encode(assert(project.timetables)) == text, "read back the same")
	assert(json.decode(text).circulations[1].id == "C1")
	os.remove(path)
	os.remove(path .. "_project.json")
end)

T.test("the shunting of a station is edited as a text: actions separated by semicolons, and JSON for what cannot be written so", function()
	local station = {name = "Rembertów", stopTime = 5}
	TimetableEditor.setField(station, "shunting", " o3 Rem_It10 +; z Rem_It12;Z2  Rem_It14 ")
	local actions = station.shunting
	assert(#actions == 3 and actions[1].drop == 3 and actions[1].to == "Rem_It10" and actions[1].couple == true, json.encode(actions))
	assert(actions[2].pickup == "Rem_It12" and actions[2].count == nil and actions[3].pickup == "Rem_It14" and actions[3].count == 2, json.encode(actions))
	local text = TimetableEditor.getFieldText(actions, "shunting")
	assert(text == "o3 Rem_It10 +; z Rem_It12; z2 Rem_It14", text)
	-- A text which is not valid stays, and the check tells it.
	TimetableEditor.setField(station, "shunting", "o Rem_It10")
	assert(station.shunting == "o Rem_It10")
	TimetableEditor.setField(station, "shunting", "z2 Rem_It14 +")
	assert(station.shunting == "z2 Rem_It14 +")
	TimetableEditor.setField(station, "shunting", "")
	assert(station.shunting == nil)
	-- Leaving the last cars of the train on its track, or all of them.
	TimetableEditor.setField(station, "shunting", "p2; P")
	assert(station.shunting[1].leave == 2 and station.shunting[2].leave == true, json.encode(station.shunting))
	assert(TimetableEditor.getFieldText(station.shunting, "shunting") == "p2; p")
	-- An action written by hand in the file which the text cannot tell is shown, and kept, as JSON.
	local odd = {{drop = 2, to = "Rem_It10", count = 1}}
	text = TimetableEditor.getFieldText(odd, "shunting")
	TimetableEditor.setField(station, "shunting", text)
	assert(station.shunting[1].count == 1 and station.shunting[1].drop == 2, text)
end)

T.finish()
