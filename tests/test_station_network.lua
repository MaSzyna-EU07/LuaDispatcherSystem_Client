-- The network of the stations and the halts of a project (`StationNetwork`), which the editor of the timetables suggests the next stops by,
-- and tells a station missing from a timetable by.
local T = dofile("tests/helper.lua")
local Project = require("Project")
local StationNetwork = require("StationNetwork")
local TimetableEditor = require("TimetableEditor")

---Returns a schematic of one row of tiles from the west: an exit, the given tiles, and an exit.
---@param shortcut string The shortcut.
---@param west table The western exit.
---@param middle table[] The tiles between.
---@param east table The eastern exit.
local function row(shortcut, west, middle, east)
	local tiles = {["1,1"] = west}
	for i, tile in ipairs(middle) do
		tiles[(i + 1) .. ",1"] = tile
	end
	tiles[(#middle + 2) .. ",1"] = east
	return {name = shortcut, shortcut = shortcut, w = #middle + 2, h = 1, tiles = tiles}
end

local function track(fields)
	local tile = {id = "track-"}
	for key, value in pairs(fields or {}) do
		tile[key] = value
	end
	return tile
end

---Returns a project: the end of the scenery towards Z, the station A, a line with the halts H1 and H2, the station B, and the end of the scenery
---towards C and D, given as a text, as a project edited by hand may have them (see `Tile.readStationList()`).
local function project()
	local p = Project()
	p:deserialize({version = 6, stationIndex = {"A", "AB", "B"}, stations = {
		A = row("A", {id = "arrow7", warpID = "W", sceneryEnd = true, sceneryEndIn = true, sceneryEndOut = true, sceneryEndStations = {"Z"}},
			{track(), track({stationName = "A", stationTrack = "1"}), track()}, {id = "arrow3", warpID = "E", warp = "AB", warpTargetID = "W"}),
		AB = row("AB", {id = "arrow7", warpID = "W", warp = "A", warpTargetID = "E"},
			{track(), track({stationName = "H1"}), track(), track({stationName = "H2"}), track()}, {id = "arrow3", warpID = "E", warp = "B", warpTargetID = "W"}),
		B = row("B", {id = "arrow7", warpID = "W", warp = "AB", warpTargetID = "E"},
			{track(), track({stationName = "B", stationTrack = "1"}), track()}, {id = "arrow3", warpID = "E", sceneryEnd = true, sceneryEndOut = true, sceneryEndStations = " C, D"}),
	}})
	return p
end

---Returns the names of the given stops, joined.
local function names(stops)
	local list = {}
	for i, stop in ipairs(stops) do
		list[i] = stop.name
	end
	return table.concat(list, ",")
end

T.test("the stations are the names with a track of a station, and the halts the others", function()
	_Project = project()
	local network = StationNetwork(_Project)
	assert(network:getKind("A") == "station" and network:getKind("B") == "station" and network:getKind("H1") == "halt" and network:getKind("X") == nil)
end)

T.test("a name without a track of a station is a halt also on a schematic with switches, e.g. with a siding, and takes no schematic", function()
	local tiles = {{stationName = "Mienia"}, {isSwitch = function() return true end}}
	local schematic = {forEachTile = function(_, f) for i, tile in ipairs(tiles) do f(tile, i, 1) end end}
	local fake = {getSchematics = function() return {{shortcut = "Mia"}} end, getSchematic = function() return schematic end}
	local network = StationNetwork(fake --[[@as Project]])
	assert(network:getKind("Mienia") == "halt" and network.schematicStations.Mia == nil)
	-- Two stations on one schematic: neither takes it.
	tiles = {{stationName = "X", stationTrack = "1"}, {stationName = "Y", stationTrack = "1"}}
	network = StationNetwork(fake --[[@as Project]])
	assert(network:getKind("X") == "station" and network.schematicStations.Mia == nil)
	tiles = {{stationName = "X", stationTrack = "1"}, {stationName = "P"}}
	network = StationNetwork(fake --[[@as Project]])
	assert(network.schematicStations.Mia == "X", "with a halt: the station takes it")
end)

T.test("the stops after a station are the halts on the way and the next station, nearest first, not the way back, and the stations behind the scenery", function()
	_Project = project()
	local network = StationNetwork(_Project)
	assert(names(network:getNext("A", "Z")) == "H1,H2,B", names(network:getNext("A", "Z")))
	assert(names(network:getNext("A", nil)) == "Z,H1,H2,B", "both ways without the stop before: " .. names(network:getNext("A", nil)))
	assert(names(network:getNext("B", "H2")) == "C,D", names(network:getNext("B", "H2")))
	assert(names(network:getNext("H1", "A")) == "H2,B", "from a halt, on towards the next station")
	assert(names(network:getNext("H2", "B")) == "H1,A", "the other way")
	assert(#network:getNext("Nowhere", nil) == 0)
end)

T.test("a station passed between two stops of a timetable, which it does not have, is told, and a halt passed is not", function()
	_Project = project()
	local network = StationNetwork(_Project)
	assert(network:findMissingStation("A", "C", "Z") == "B")
	assert(network:findMissingStation("A", "B", "Z") == nil, "the halts are not missing")
	assert(network:findMissingStation("H1", "C", "A") == "B")
	assert(network:findMissingStation("Q", "C", nil) == nil, "not in the project")
	local data = {start = "10:00", stations = {{name = "Z", travelTime = 0}, {name = "A", track = "1", travelTime = 5}, {name = "C", travelTime = 9}}}
	local problems = TimetableEditor.checkTimetable("R1", data, nil, network)
	assert(#problems == 1 and problems[1]:render("pl") == "Rozkład R1: między A a C brakuje stacji B", tostring(problems[1]))
end)

T.test("the stops after the station before are suggested, all of them for no text, and the stations of the project when none of them fits", function()
	_Project = project()
	local network = StationNetwork(_Project)
	local stations = TimetableEditor.getStations(_Project)
	assert(stations.C and stations.D and stations[" C"] == nil, "the stations behind an end given as a text, by their names")
	local list = {{name = "Z"}, {name = "A"}, {name = ""}}
	assert(table.concat(TimetableEditor.suggestStations(stations, network, list, 3, ""), ",") == "H1,H2,B")
	assert(table.concat(TimetableEditor.suggestStations(stations, network, list, 3, "h2"), ",") == "H2")
	assert(table.concat(TimetableEditor.suggestStations(stations, network, list, 3, "Z"), ",") == "Z", "the way back is not suggested first, but can be typed")
	assert(#TimetableEditor.suggestStations(stations, network, list, 1, "") == 0, "the first station: the stations of the project starting with the text")
	assert(table.concat(TimetableEditor.suggestStations(stations, nil, list, 3, "B"), ",") == "B", "without the network")
end)

T.test("the editor suggests the next stops in an empty field of a name when it gets the focus, and tells a missing station", function()
	local UI = require("UI")
	local UITimetableEditor = require("UITimetableEditor")
	local p = project()
	p.timetables = {version = 1, timetables = {R1 = {start = "10:00", stations = {{name = "A", track = "1", travelTime = 0}, {name = "", travelTime = 5}, {name = "C", travelTime = 5}}}}, circulations = {}}
	p.markTimetablesUnsaved = function() end
	_Project = p
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end} end
	local editor = UITimetableEditor(ui)
	editor:show()
	ui.root:updateLayout()
	local name = assert(editor.form:find("stations/2/name")) --[[@as GuiTextInput]]
	ui.root:setFocus(name)
	local suggestions = assert(name.suggestions)
	assert(suggestions.visible and table.concat(suggestions.items, ",") == "Z,H1,H2,B", table.concat(suggestions.items, ","))
	ui.root:keypressed("down")
	ui.root:keypressed("return")
	assert(name.text == "H1", name.text)
	assert(editor.problemsLabel and editor.problemsLabel.text == "Rozkład R1: między H1 a C brakuje stacji B", tostring(editor.problemsLabel and editor.problemsLabel.text))
end)

T.finish()
