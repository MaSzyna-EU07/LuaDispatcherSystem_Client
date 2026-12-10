-- The editor of the timetables of the project (`TimetableEditor`, `UITimetableEditor`): the lists and the times shown, the changes of the timetables
-- and their stations, the hints, and the timetables saved with the project and read back the same.
local T = dofile("tests/helper.lua")
local TimetableEditor = require("TimetableEditor")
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

T.test("the hints tell the stations starting with the text and the tracks of the station, and Tab completes the common start", function()
	assert(TimetableEditor.getHint(STATIONS, {}, "name", "re") == "Stacje: Rembertów (Tab uzupełnia)")
	assert(TimetableEditor.getHint(STATIONS, {}, "name", "Rembertów") == nil, "complete")
	assert(TimetableEditor.getHint(STATIONS, {name = "Warszawa Wschodnia"}, "track", "") == "Tory stacji Warszawa Wschodnia: 4, 6")
	assert(TimetableEditor.getHint(STATIONS, {name = "Wołomin"}, "track", "") == nil, "no tracks known")
	assert(TimetableEditor.complete(STATIONS, "wa") == "Warszawa Wschodnia")
	local more = {["Warszawa Wschodnia"] = {}, ["Warszawa Wawer"] = {}}
	assert(TimetableEditor.complete(more, "war") == "Warszawa W", TimetableEditor.complete(more, "war"))
	assert(TimetableEditor.complete(more, "x") == "x")
end)

T.test("the stations of the project are the ones of the tiles and the ones behind the ends of the scenery", function()
	local tiles = {{stationName = "A", stationTrack = 1}, {stationName = "A", stationTrack = "2"}, {sceneryEndStations = {"B", "C"}}, {}}
	local schematic = {forEachTile = function(_, f) for i, tile in ipairs(tiles) do f(tile, i, 1) end end}
	local project = {getSchematics = function() return {{shortcut = "S"}} end, getSchematic = function() return schematic end}
	local stations = TimetableEditor.getStations(project --[[@as Project]])
	assert(stations.A["1"] and stations.A["2"] and stations.B and not next(stations.B) and stations.C)
end)

T.test("the window edits the timetable selected: its fields, its stations, the times and the problems shown, and the project is unsaved", function()
	local UI = require("UI")
	local UITimetableEditor = require("UITimetableEditor")
	local font = {getWidth = function(_, text) return #text end, getHeight = function() return 10 end, getWrap = function(_, text) return #text, {text} end}
	require("Gspot").style.font = font
	local unsaved = 0
	local previous = _Project
	_Project = {timetables = file(), getSchematics = function() return {} end, markTimetablesUnsaved = function() unsaved = unsaved + 1 end}
	local ui = UI()
	local editor = UITimetableEditor(ui)
	editor:show()
	assert(editor.number == "R1", "the first one selected")
	assert(ui.elements["tt/list/R1"] and ui.elements["tt/list/R2"], "the list")
	local arrival = assert(ui.elements["tt/form/stations/2_arrival"])
	assert(arrival.label == "10:09", tostring(arrival.label))
	-- Typing a start moves the times.
	local start = ui.elements["tt/form/h_start"] --[[@as table]]
	start.value, start.cursor = "10:0", 4
	start:textinput("5")
	assert(_Project.timetables.timetables.R1.start == "10:05" and arrival.label == "10:14" and unsaved == 1, arrival.label)
	-- A track which the station has not is told.
	editor.stations = STATIONS
	local track = ui.elements["tt/form/stations/2_track"] --[[@as table]]
	track.value, track.cursor = "", 0
	track:textinput("9")
	assert(editor.problemsLabel and editor.problemsLabel.label == "Rozkład R1: stacja Rembertów nie ma toru 9", tostring(editor.problemsLabel and editor.problemsLabel.label))
	-- Tab completes the name of a station.
	local name = ui.elements["tt/form/stations/3_name"] --[[@as table]]
	name.value, name.cursor = "Sul", 3
	name:keypress("backspace")
	name:keypress("tab")
	assert(name.value == "Sulejówek" and _Project.timetables.timetables.R1.stations[3].name == "Sulejówek", name.value)
	-- A station added after the first one.
	local add = ui.elements["tt/form/stations/1_b1"] --[[@as table]]
	add:click()
	assert(#_Project.timetables.timetables.R1.stations == 4 and ui.elements["tt/form/stations/4_name"], "a row more")
	-- Renamed with Enter.
	local number = ui.elements["tt/form/h_number"] --[[@as table]]
	number.value = "ROJ1"
	number:done()
	assert(editor.number == "ROJ1" and _Project.timetables.timetables.ROJ1 and ui.elements["tt/list/ROJ1"])
	assert(_Project.timetables.circulations[1].timetables[1] == "ROJ1")
	-- A new one.
	editor:addTimetable()
	assert(editor.number == "NOWY" and ui.elements["tt/form/stations/2_name"])
	_Project = previous
end)

T.test("clicking an entry of the list again rebuilds the form without removing other elements, and the starts are shown the same way", function()
	local UI = require("UI")
	local UITimetableEditor = require("UITimetableEditor")
	local gui = require("Gspot")
	local font = {getWidth = function(_, text) return #text end, getHeight = function() return 10 end, getWrap = function(_, text) return #text, {text} end}
	gui.style.font = font
	local previous = _Project
	local data = file()
	data.timetables.R1.start = "9:40"
	_Project = {timetables = data, getSchematics = function() return {} end, markTimetablesUnsaved = function() end}
	local ui = UI()
	local editor = UITimetableEditor(ui)
	editor:show()
	local count = #gui.elements
	local entry = ui.elements["tt/list/R1"] --[[@as table]]
	for i = 1, 3 do
		entry:click()
		assert(#gui.elements == count, string.format("click %d: %d elements, not %d", i, #gui.elements, count))
	end
	for id, element in pairs(ui.elements) do
		assert(gui.getindex(gui.elements, element), "removed from the GUI: " .. id)
	end
	assert(TimetableEditor.getTimetableLines(data, nil)[1].cells[3] == "09:40")
	local start = ui.elements["tt/form/h_start"] --[[@as table]]
	assert(start.value == "09:40")
	start.value, start.cursor = "9:4", 3
	start:textinput("5")
	assert(data.timetables.R1.start == "09:45", data.timetables.R1.start)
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

T.finish()
