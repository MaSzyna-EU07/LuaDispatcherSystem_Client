-- Editor and UI: schematic editing, projects, panes and notifications.
local T = dofile("tests/helper.lua")
-- This file checks private functions directly (of the train pane and the project).
---@diagnostic disable: invisible
local Schematic = require("Schematic")
local PathMode = require("lua.core.Enums.PathMode")
package.loaded["Schematic"] = Schematic
local Objects = require("Objects")
_Obj = Objects()

-------------------------------------------------- Objects and tracks
T.test("object getters accept nil and vehicle IDs are case-insensitive", function()
	assert(_Obj:getTrack(nil) == nil and _Obj:getSwitch(nil) == nil and _Obj:getSemaphore(nil) == nil and _Obj:getVehicle(nil) == nil)
	_Obj:addVehicle("EN76-049a")
	assert(_Obj:getVehicle("EN76-049a") and _Obj:getVehicle("EN76-049a").id == "EN76-049a")
end)

T.test("track vehicle counts", function()
	local t = require("lua.Track")("T9")
	assert(pcall(t.decVehicle, t, "v1"), "removing an unknown vehicle must not throw")
	t:incVehicle("v1"); t:incVehicle("v1"); t:decVehicle("v1")
	assert(t.vehicles.v1 == 1)
	t:decVehicle("v1")
	assert(t.vehicles.v1 == nil)
end)

-------------------------------------------------- Schematic
T.test("a warp without a target ID does not match tile (1,1)", function()
	assert(Schematic("Test", "T"):getTileWithWarpID(nil) == nil)
end)

T.test("the pending route start is cleared when the size changes or tiles move", function()
	local st = Schematic("Test", "T")
	st.activeX, st.activeY = st.w, 1
	st:deleteColumn(1)
	assert(st.activeX == nil and st.activeY == nil)
	st.activeX, st.activeY = 1, 1
	st:moveTiles(st.selectedTiles, 1, 0)
	assert(st.activeX == nil)
end)

T.test("the hover line for adding rows and columns is computed", function()
	local st = Schematic("Test", "T")
	_UI.isMouseInUI = function() return false end
	st.posToCoords = function() return 2, 3 end
	st.posToPartCoords = function() return 0.7, 0.2 end
	st.railTool = T.noop()
	st:update(0)
	assert(st.hoverLineX == 3 and st.hoverLineY == 3, tostring(st.hoverLineX) .. "," .. tostring(st.hoverLineY))
end)

T.test("no unsaved changes for no-ops", function()
	local st = Schematic("Test", "T")
	local marked = 0
	st.markUnsaved = function() marked = marked + 1 end
	st:keypressed("delete")
	assert(marked == 0)
end)

-------------------------------------------------- Notifications and the train pane
T.test("expired notifications are removed", function()
	local n = require("Notifications")()
	n.font = setmetatable({getWidth = function() return 10 end}, {__index = function() return function() end end})
	_T = 0; n:post("a"); n:post("b"); _T = 10; n:post("c")
	n:draw()
	assert(#n.notifications == 1 and n.notifications[1].text == "c")
end)

T.test("a train command is sent once per track", function()
	local UITrainPane = require("UITrainPane")
	local sent = {}
	local function tile(trackID) return {trackID = trackID, sendTrainCommand = function(_, s) table.insert(sent, trackID .. ":" .. s) end} end
	_Project = {getCurrentSchematic = function() return {selectedTiles = {getItems = function() return {tile("T1"), tile("T1"), tile("T2"), tile(nil)} end}} end}
	UITrainPane:sendToCurrentTrain("Shunt", 1, 2)
	assert(#sent == 2 and sent[1] == "T1:Shunt" and sent[2] == "T2:Shunt")
end)

T.test("the run-around is requested once per track", function()
	local UITrainPane = require("UITrainPane")
	local sent = {}
	_Com = {sendCommand = function(_, command) table.insert(sent, command) end}
	local function tile(trackID) return {trackID = trackID} end
	_Project = {getCurrentSchematic = function() return {selectedTiles = {getItems = function() return {tile("T1"), tile("T1"), tile(nil)} end}} end}
	UITrainPane:sendTrackCommand("ob")
	assert(#sent == 1 and sent[1] == "ob T1", table.concat(sent, ","))
end)

-------------------------------------------------- Right pane
T.test("equal short speeds are not shown as mixed, different ones are", function()
	local UIRightPane = require("UIRightPane")
	local TileList = require("TileList")
	local pane = setmetatable({}, {__index = UIRightPane})
	local same, different = TileList(), TileList()
	same:insert({semaphoreShortSpeed = {[0] = 40}}); same:insert({semaphoreShortSpeed = {[0] = 40}})
	different:insert({semaphoreShortSpeed = {[0] = 40}}); different:insert({semaphoreShortSpeed = {[0] = 60}})
	local TextInput = require("gui.TextInput")
	local w1, w2 = TextInput(), TextInput()
	UIRightPane.prependValue(pane, w1, same, "semaphoreShortSpeed", "shortSpeed")
	UIRightPane.prependValue(pane, w2, different, "semaphoreShortSpeed", "shortSpeed")
	assert(not w1.mixed and w1.text == "40" and w2.mixed)
end)

T.test("repeaters are entered as a comma separated list", function()
	local UIRightPane = require("UIRightPane")
	local TileList = require("TileList")
	local pane = setmetatable({}, {__index = UIRightPane})
	assert(pane:textToList("") == nil and pane:textToList(" , ") == nil)
	local list = assert(pane:textToList("a, b ,c"))
	assert(#list == 3 and list[1] == "a" and list[2] == "b" and list[3] == "c")
	local tiles = {{}, {}}
	_Project = {getCurrentSchematic = function() return {forEachSelectedTile = function(_, f) for _, t in ipairs(tiles) do f(t) end end, markUnsaved = function() end} end}
	pane:writeField("semaphoreRepeaters", "list", "R1, R2")
	assert(tiles[1].semaphoreRepeaters[2] == "R2" and tiles[1].semaphoreRepeaters ~= tiles[2].semaphoreRepeaters, "each tile gets its own list")
	local same, different = TileList(), TileList()
	same:insert({semaphoreRepeaters = {"R1", "R2"}}); same:insert({semaphoreRepeaters = {"R1", "R2"}})
	different:insert({semaphoreRepeaters = {"R1"}}); different:insert({semaphoreRepeaters = {"R2"}})
	local TextInput = require("gui.TextInput")
	local w1, w2 = TextInput(), TextInput()
	UIRightPane.prependValue(pane, w1, same, "semaphoreRepeaters", "list")
	UIRightPane.prependValue(pane, w2, different, "semaphoreRepeaters", "list")
	assert(w1.text == "R1,R2" and w2.mixed)
end)

T.test("each type of a field is written to the selected tiles and shown back the same", function()
	local UIRightPane = require("UIRightPane")
	local TileList = require("TileList")
	local unfocused = false
	local pane = setmetatable({schematicAutofill = {value = false}, ui = {unfocus = function() unfocused = true end}}, {__index = UIRightPane})
	local tiles = {{}, {}}
	_Project = {getCurrentSchematic = function() return {shortcut = "ST", forEachSelectedTile = function(_, f) for _, t in ipairs(tiles) do f(t) end end, markUnsaved = function() end} end}
	local list = TileList()
	list:insert(tiles[1]); list:insert(tiles[2])
	local cases = {{"string", "abc"}, {"id", "ST_A"}, {"semaphoreID", "ST_B"}, {"speed", "80"}, {"speed", ""}, {"semaphoreType", "1"},
		{"shortSpeed", "0:40,40:100"}, {"next", ":ST_X"}, {"next", "60"}, {"list", "R1,R2"}, {"boolean", true}, {"boolean", false}}
	local TextInput, Checkbox = require("gui.TextInput"), require("gui.Checkbox")
	for _, case in ipairs(cases) do
		pane:writeField("f", case[1], case[2])
		if case[1] == "boolean" then
			local box = Checkbox()
			pane:prependValue(box, list, "f", case[1])
			assert(box.value == case[2], case[1] .. ": " .. tostring(box.value))
		else
			local input = TextInput()
			pane:prependValue(input, list, "f", case[1])
			assert(input.text == case[2] and not input.mixed, case[1] .. ": " .. tostring(input.text))
		end
	end
	-- A checkbox of differing values is checked for some of them.
	tiles[1].f, tiles[2].f = true, false
	local box = Checkbox()
	pane:prependValue(box, list, "f", "boolean")
	assert(box.value == "mixed")
	-- The parking track and its carrier, in the section of the track; an empty carrier is none.
	local fields = {}
	for _, section in ipairs(UIRightPane.SECTIONS) do
		for _, row in ipairs(section.rows) do
			for _, element in ipairs(row) do
				if element.field then
					fields[element.field] = section.header .. ":" .. element.type
				end
			end
		end
	end
	assert(fields.parkingTrack == "Tor:boolean" and fields.parkingCarrier == "Tor:string")
	pane:writeField("parkingCarrier", "string", "")
	assert(tiles[1].parkingCarrier == nil)
	-- Enter puts the ID as it has been written back into the input.
	pane.schematicAutofill.value = true
	local input = TextInput()
	pane.widgets = {trackID = input}
	pane:confirmField("trackID", "id", "C")
	assert(input.text == "ST_C" and tiles[1].trackID == "ST_C" and tiles[2].trackID == "ST_C" and unfocused)
end)

T.test("all sections of the right pane are built, with the inputs named after the tile fields", function()
	local UIRightPane = require("UIRightPane")
	local TileList = require("TileList")
	local UI = require("UI")
	local ui = UI()
	ui.showAllTileProperties = true
	_Project = {getCurrentSchematic = function() return nil end}
	local pane = UIRightPane(ui)
	local list = TileList()
	local no = function() return false end
	list:insert({x = 1, y = 1, id = "track-", isTrack = no, isSwitch = no, isSemaphore = no, isExitPoint = no, isBlockadeGenerator = no})
	pane:setValuesForTiles(list)
	for _, field in ipairs({"trackID", "electrified", "maxSpeed", "switchID", "maxSpeedPlus", "maxSpeedMinus", "semaphoreID", "semaphoreRepeaters", "warpTargetID", "blockadeID", "command"}) do
		assert(pane.widgets[field], field)
	end
	local trackID, semaphoreType, maxSpeed = pane.widgets.trackID, pane.widgets.semaphoreType, pane.widgets.maxSpeed --[[@as GuiTextInput]]
	assert(trackID.text == "" and semaphoreType.text == "0")
	assert(maxSpeed.text == "", "a speed which is not set is shown like Vmax: " .. tostring(maxSpeed.text))
	assert(pane.properties:find("trackID") == trackID, "in the scrolled container")
	pane:removeAllSettings()
	assert(next(pane.widgets) == nil and #pane.properties.children == 0)
end)

T.test("the stops of a station are listed in the order of their times there, the ones without a time last, each stop of a train", function()
	local Timetable = require("lua.core.Timetable")
	local Time = require("lua.core.Time")
	local objects = Objects()
	local function add(id, stops)
		local timetable = Timetable(id)
		for i, stop in ipairs(stops) do
			timetable:setStop(i, stop)
		end
		objects.timetables:set(id, timetable)
	end
	add("A1", {{name = "X", departure = Time.hm(10, 0)}, {name = "S", arrival = Time.hm(10, 30), departure = Time.hm(10, 31)}})
	add("B2", {{name = "S", departure = Time.hm(10, 10)}, {name = "Y", arrival = Time.hm(10, 40)}})
	add("C3", {{name = "X", departure = Time.hm(9, 0)}, {name = "S"}, {name = "Y", arrival = Time.hm(9, 30)}})
	add("D4", {{name = "X", departure = Time.hm(9, 50)}, {name = "S", arrival = Time.hm(10, 10)}})
	add("E5", {{name = "X", departure = Time.hm(9, 0)}, {name = "Y", arrival = Time.hm(9, 30)}})
	-- F6 goes through S twice: before D4, and after A1. G7 also twice, both times without a time.
	add("F6", {{name = "S", departure = Time.hm(10, 0)}, {name = "Y", arrival = Time.hm(10, 15), departure = Time.hm(10, 20)}, {name = "S", arrival = Time.hm(10, 35)}})
	add("G7", {{name = "X", departure = Time.hm(9, 0)}, {name = "S"}, {name = "Y"}, {name = "S"}, {name = "X", arrival = Time.hm(9, 30)}})
	local ids = {}
	for _, stop in ipairs(objects:getStationStops("S")) do
		table.insert(ids, stop.timetable.id .. ":" .. stop.index)
	end
	assert(table.concat(ids, ",") == "F6:1,B2:1,D4:2,A1:2,F6:3,C3:2,G7:2,G7:4", table.concat(ids, ","))
end)

-------------------------------------------------- Projects
local Project = require("Project")

T.test("version 5 projects get the switch speeds swapped on load and are saved as version 6", function()
	local p = setmetatable({}, {__index = Project})
	p.updateSchematicLists = function() end
	local tile = {id = "switchL1", switchID = "J1", maxSpeedPlus = 40}
	p:deserialize({version = 5, stationIndex = {"S"}, stations = {S = {name = "S", shortcut = "S", w = 1, h = 1, tiles = {["1,1"] = tile}}}})
	local loaded = p.schematics.S:assertGetTile(1, 1)
	assert(loaded.maxSpeedMinus == 40 and loaded.maxSpeedPlus == math.huge)
	local saved = p:serialize()
	assert(saved.version == 6 and saved.stations.S.tiles["1,1"].maxSpeedMinus == 40)
	p:deserialize(saved)
	assert(p.schematics.S:getTile(1, 1).maxSpeedMinus == 40, "version 6 must not be migrated again")
end)

T.test("a parking track and its carrier are saved with the project, and the carriers are found for the suggestions", function()
	local p = setmetatable({}, {__index = Project})
	p.updateSchematicLists = function() end
	local tiles = {["1,1"] = {id = "track-", trackID = "S_P1", parkingTrack = true, parkingCarrier = "KM"}, ["1,2"] = {id = "track-", trackID = "S_P2", parkingTrack = true}}
	p:deserialize({version = 6, stationIndex = {"S"}, stations = {S = {name = "S", shortcut = "S", w = 1, h = 2, tiles = tiles}}})
	local saved = p:serialize()
	local first, second = saved.stations.S.tiles["1,1"], saved.stations.S.tiles["1,2"]
	assert(first.parkingTrack == true and first.parkingCarrier == "KM" and second.parkingTrack == true and second.parkingCarrier == nil)
	local TimetableEditor = require("TimetableEditor")
	p.getSchematics = function() return {{shortcut = "S"}} end
	p.getSchematic = function(_, shortcut) return p.schematics[shortcut] end
	local places = TimetableEditor.getProjectPlaces(p)
	local carriers = TimetableEditor.getCarriers({circulations = {{id = "C1", carrier = "IC"}, {id = "C2"}}}, places)
	assert(table.concat(_Utils.tableGetSortedKeys(carriers), ",") == "IC,KM")
end)

T.test("a failed load keeps the current project name", function()
	local p = setmetatable({name = "Current", schematicIndex = {}, schematics = {}}, {__index = Project})
	T.notifications = {}
	p:load("does-not-exist")
	assert(p.name == "Current" and #T.notifications == 1)
end)

T.test("an unnamed project shows a notification instead of crashing on export and save", function()
	local q = setmetatable({schematicIndex = {}, schematics = {}}, {__index = Project})
	_Notifications.post = function(_, text) table.insert(T.notifications, text) end
	T.notifications = {}
	assert(pcall(q.export, q) and #T.notifications == 1)
	assert(pcall(require("Commands").saveProject, {}, q) and #T.notifications == 2)
end)

T.test("renaming keeps the shortcut; a no-op rename does not mark unsaved", function()
	local schematic = {name = "Old", shortcut = "S1"}
	local r = setmetatable({schematicIndex = {schematic}, schematics = {S1 = schematic}, currentSchematicID = "S1"}, {__index = Project})
	local marked = 0
	r.markUnsaved = function() marked = marked + 1 end
	r:renameSchematic("S1", "New name", "S1")
	assert(schematic.name == "New name" and marked == 1)
	r:renameSchematic("S1", "New name", "S1")
	assert(marked == 1)
end)

T.test("the length of a schematic is entered in kilometers, with a dot or a comma, and setting the same one does not mark unsaved", function()
	local parseLength = require("UISchematicList").parseLength
	local function parse(text) local length, valid = parseLength(text) return tostring(length) .. " " .. tostring(valid) end
	assert(parse("4.5") == "4.5 true" and parse(" 4,5 ") == "4.5 true" and parse("") == "nil true")
	assert(parse("abc") == "nil false" and parse("0") == "nil false" and parse("-2") == "nil false")
	local schematic = {name = "Line", shortcut = "L1"}
	local r = setmetatable({schematicIndex = {schematic}, schematics = {L1 = schematic}}, {__index = Project})
	local marked = 0
	r.markUnsaved = function() marked = marked + 1 end
	r:setSchematicLength("L1", 4.5)
	assert(schematic.length == 4.5 and marked == 1)
	r:setSchematicLength("L1", 4.5)
	assert(marked == 1, "the same length")
	r:setSchematicLength("L1", nil)
	assert(schematic.length == nil and marked == 2)
end)

T.test("the signs W24 and W26 of a semaphore are shown in its tooltip", function()
	local st = Schematic("Test", "T")
	st.w, st.h = 1, 1
	st:fill()
	local tile = st:assertGetTile(1, 1)
	tile.id, tile.trackID, tile.semaphoreID = "semaphore3", "A", "S1"
	local semaphore = {w24 = true, w26 = true}
	local objects = _Obj
	_Obj = {getSemaphore = function() return semaphore end, getTrack = function() return nil end}
	local tooltip = assert(st:getTileTooltip(tile))
	_Obj = objects
	assert(tooltip:find("W24", 1, true) and tooltip:find("W26: podmiejskie", 1, true), tooltip)
end)

T.test("the right pane is rebuilt once for each change of the selection, and not when it has not changed", function()
	local st = Schematic("Test", "T")
	st.w, st.h = 6, 2
	st:fill()
	local rebuilt = 0
	local onSelectedTilesChanged = _UI.onSelectedTilesChanged
	---@diagnostic disable-next-line: duplicate-set-field
	_UI.onSelectedTilesChanged = function() rebuilt = rebuilt + 1 end
	local function count(f)
		rebuilt = 0
		f()
		return rebuilt
	end
	assert(count(function() st:selectRectTiles(1, 1, 5, 1) end) == 1, "a rectangle")
	assert(count(function() st:selectTile(1, 1) end) == 0, "a tile selected already")
	assert(count(function() st:setTile(1, 2) end) == 0, "a tile set where nothing is selected")
	assert(count(function() st:moveTiles(st.selectedTiles, 0, 1) end) == 1, "5 tiles moved")
	assert(st:isTileSelected(1, 2) and st:isTileSelected(5, 2) and st.selectedTiles:size() == 5, "the moved tiles stay selected")
	assert(count(function() st:clearSelectedTiles() end) == 1, "5 tiles deleted")
	assert(st.selectedTiles:isEmpty())
	assert(count(function() st:unselectAllTiles() end) == 0, "nothing to unselect")
	st:selectTile(3, 1)
	assert(count(function() st:moveSingleSelection(1, 0) end) == 1, "the single selection moved")
	assert(st:isTileSelected(4, 1) and st.selectedTiles:size() == 1)
	st:selectRectTiles(1, 1, 6, 2)
	assert(count(function() st:deleteColumn(2) end) == 1, "a column deleted")
	_UI.onSelectedTilesChanged = onSelectedTilesChanged
end)

T.test("the platform of a track of the station is the one written on a tile of that track", function()
	local st = Schematic("Station", "ST")
	st.w, st.h = 3, 2
	st:fill()
	local function track(x, y, station, number, platform)
		local tile = st:assertGetTile(x, y)
		tile.id, tile.stationName, tile.stationTrack, tile.stationPlatform = "track-", station, number, platform
	end
	track(1, 1, "Station", "1", "1")
	track(2, 1, "Station", "1")
	track(1, 2, "Station", "2")
	track(2, 2, "Other", "3", "2")
	local platforms = st:getStationPlatforms("Station")
	assert(platforms["1"] == "1" and platforms["2"] == nil and platforms["3"] == nil, "platforms: " .. tostring(platforms["1"]))
end)

T.test("a tile which needs the W24 sign is no target of a route from a semaphore which has none", function()
	local st = Schematic("Test", "T")
	st.w, st.h = 2, 1
	st:fill()
	local target = st:assertGetTile(2, 1)
	target.id, target.trackID, target.trainTarget, target.targetW24 = "track-", "A", true, true
	st.activeMode = PathMode.TRAIN
	st.activeW24 = true
	assert(st:isRouteTarget(target), "a semaphore with W24")
	st.activeW24 = false
	assert(not st:isRouteTarget(target), "a semaphore without W24")
	target.targetW24 = false
	assert(st:isRouteTarget(target), "a tile which does not need W24")
end)

---Returns a project with the given schematics, each `{shortcut, arrows to}`: the schematic has an exit tile leading to each listed shortcut.
local function projectWith(...)
	local p = setmetatable({schematicIndex = {}, schematics = {}, unsaved = false, synced = true, saveDialogBypass = false}, {__index = Project})
	p.markUnsaved = function(self) self.unsaved = true end
	for _, data in ipairs({...}) do
		local st = Schematic(data[1], data[1])
		st.w, st.h = #data[2] + 1, 1
		st:fill()
		for i, target in ipairs(data[2]) do
			local tile = st:assertGetTile(i, 1)
			tile.id, tile.warpID, tile.warp, tile.warpTargetID = "arrow3", "E" .. i, target, "W"
		end
		table.insert(p.schematicIndex, st)
	end
	p:updateSchematicLists()
	return p
end

T.test("renaming the shortcut of a schematic makes the arrows leading to it lead to the new one", function()
	local p = projectWith({"A", {"B"}}, {"B", {"A", "C"}}, {"C", {"B", "B"}})
	T.notifications = {}
	p:renameSchematic("B", "B", "Bx")
	assert(#p:getArrowsTo("B") == 0 and #p:getArrowsTo("Bx") == 3, "arrows to Bx: " .. #p:getArrowsTo("Bx"))
	assert(#p:getArrowsTo("A") == 1 and #p:getArrowsTo("C") == 1, "the other arrows have changed")
	assert(T.notifications[#T.notifications]:find("3", 1, true), tostring(T.notifications[#T.notifications]))
end)

T.test("deleting the current schematic makes another one current", function()
	local p = projectWith({"A", {}}, {"B", {"A"}})
	p.currentSchematicID = "A"
	p:deleteSchematic("A")
	assert(p.currentSchematicID == "B" and p:getSchematic("A") == nil)
	p:deleteSchematic("B")
	assert(p.currentSchematicID == nil, "no schematic is left")
end)

T.test("a new project needs a name which is not empty, has no characters a file name cannot have, and is not taken", function()
	local problem = Project.getNewNameProblem
	assert(problem("Nowy", {"lk2dev"}) == nil)
	assert(problem("", {}) and problem("   ", {}), "empty")
	assert(problem("a/b", {}) and problem("a:b", {}) and problem(" a", {}) and problem("a ", {}), "characters")
	assert(problem("lk2dev", {"lk2dev"}):find("już istnieje", 1, true), "taken")
	assert(problem("lk2dev_timetables", {}):find("_timetables", 1, true), "the name of a file of timetables")
end)

T.test("the files of the timetables are not on the list of the projects, and a file which is no project is not loaded", function()
	local ProjectManager = require("ProjectManager")
	local getDirListing = _Utils.getDirListing
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.getDirListing = function() return {"lk2dev.json", "lk2dev_timetables.json", "metro.json"} end
	assert(table.concat(ProjectManager():getProjectList(), ",") == "lk2dev,metro")
	_Utils.getDirListing = getDirListing
	-- A file of timetables, or anything else without schematics, opened as a project.
	local loadJson = _Utils.loadJson
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.loadJson = function() return {version = 1, timetables = {}, circulations = {}} end
	local p = setmetatable({name = "Current", schematicIndex = {}, schematics = {}}, {__index = Project})
	T.notifications = {}
	assert(pcall(p.load, p, "lk2dev_timetables"), "no crash")
	assert(p.name == "Current" and #T.notifications == 1)
	_Utils.loadJson = loadJson
end)

T.test("a project loaded instead of one with unsaved changes is saved and asked about again, and is to be exported", function()
	local p = projectWith({"A", {}})
	p.name, p.unsaved, p.synced, p.saveDialogBypass = "Old", true, true, true
	local loadJson = _Utils.loadJson
	-- Stands in for the project file, and is put back below.
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.loadJson = function() return {version = 6, stationIndex = {"S"}, stations = {S = {name = "S", shortcut = "S", w = 1, h = 1, tiles = {}}}} end
	p:load("Other")
	_Utils.loadJson = loadJson
	assert(p.name == "Other" and p.currentSchematicID == "S")
	assert(not p.unsaved and not p.synced and not p.saveDialogBypass, "the flags of the project before")
end)

T.test("a project is opened on the given schematic, or on its first one if it has no such schematic", function()
	local loadJson = _Utils.loadJson
	-- Stands in for the project file, and is put back below.
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.loadJson = function()
		local stations = {}
		for _, id in ipairs({"A", "B"}) do
			stations[id] = {name = id, shortcut = id, w = 1, h = 1, tiles = {}}
		end
		return {version = 6, stationIndex = {"A", "B"}, stations = stations}
	end
	local shown = {}
	for i, shortcut in ipairs({"B", "Gone"}) do
		local p = projectWith({"Old", {}})
		p:load("Other", shortcut)
		shown[i] = p.currentSchematicID
	end
	_Utils.loadJson = loadJson
	assert(shown[1] == "B" and shown[2] == "A", tostring(shown[1]) .. ", " .. tostring(shown[2]))
end)

T.test("the highlights of the schematics not shown go out too", function()
	local p = projectWith({"A", {}})
	local other = Schematic("Other", "O")
	table.insert(p.schematicIndex, other)
	other:highlightTile(1, 1, 0)
	p.getCurrentSchematic = function() return nil end
	p:update(0.5)
	assert(#other.tileHighlights == 1)
	p:update(0.6)
	assert(#other.tileHighlights == 0)
end)

T.test("Ctrl and the wheel zoom the schematic only when the mouse is not over the interface", function()
	local isCtrlPressed, isMouseInUI, scale = _Utils.isCtrlPressed, _UI.isMouseInUI, _Settings.scale
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.isCtrlPressed = function() return true end
	local st = Schematic("Test", "T")
	_Settings.scale = 2
	---@diagnostic disable-next-line: duplicate-set-field
	_UI.isMouseInUI = function() return true end
	st:wheelmoved(0, 1)
	local overWindow = _Settings.scale
	---@diagnostic disable-next-line: duplicate-set-field
	_UI.isMouseInUI = function() return false end
	st:wheelmoved(0, 1)
	local overSchematic = _Settings.scale
	_Utils.isCtrlPressed, _UI.isMouseInUI, _Settings.scale = isCtrlPressed, isMouseInUI, scale
	assert(overWindow == 2 and overSchematic == 2.25, overWindow .. ", " .. overSchematic)
end)

T.test("the wheel turns the tile picked only when the mouse is not over the interface", function()
	local isCtrlPressed, isMouseInUI = _Utils.isCtrlPressed, _UI.isMouseInUI
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.isCtrlPressed = function() return false end
	local turned = {}
	local picker = setmetatable({rotateSelection = function(_, notches) table.insert(turned, notches) end}, {__index = require("Picker")})
	---@diagnostic disable-next-line: duplicate-set-field
	_UI.isMouseInUI = function() return true end
	picker:wheelmoved(0, 1)
	local overWindow = #turned
	---@diagnostic disable-next-line: duplicate-set-field
	_UI.isMouseInUI = function() return false end
	picker:wheelmoved(0, 1)
	_Utils.isCtrlPressed, _UI.isMouseInUI = isCtrlPressed, isMouseInUI
	assert(overWindow == 0 and #turned == 1 and turned[1] == -1)
end)

T.test("a new project has one schematic and the state of a project just opened", function()
	local p = projectWith({"A", {}})
	p.unsaved, p.saveDialogBypass = true, true
	local saved = nil
	p.save = function(self) saved = self.name self.unsaved = false end
	p:create("Nowy")
	assert(saved == "Nowy" and #p.schematicIndex == 1 and p.currentSchematicID == p.schematicIndex[1].shortcut)
	assert(not p.unsaved and not p.synced and not p.saveDialogBypass)
end)

T.test("unsaved changes are asked about before an action, which is done at once without them", function()
	local Commands = require("Commands")
	local commands = Commands()
	local shown = nil
	local showDialog = _UI.showDialog
	---@diagnostic disable-next-line: duplicate-set-field
	_UI.showDialog = function(_, title, lines, choices) shown = {title = title, choices = choices} end
	local project = _Project
	local done = 0
	local savedCount = 0
	_Project = projectWith({"A", {}})
	_Project.save = function(self) savedCount = savedCount + 1 self.unsaved = false end
	commands:afterUnsavedChanges("Test", function() done = done + 1 end)
	assert(done == 1 and shown == nil, "no unsaved changes: done at once")
	_Project.unsaved = true
	commands:afterUnsavedChanges("Test", function() done = done + 1 end)
	assert(shown, "asked")
	assert(done == 1 and #shown.choices == 3, "asked")
	-- Without a name, "Zapisz" keeps the dialog open and does nothing.
	assert(shown.choices[1].action() == false and done == 1 and savedCount == 0)
	_Project.name = "Projekt"
	shown.choices[1].action()
	assert(savedCount == 1 and done == 2, "saved and done")
	_Project.unsaved = true
	commands:afterUnsavedChanges("Test", function() done = done + 1 end)
	shown.choices[2].action()
	assert(savedCount == 1 and done == 3, "done without saving")
	assert(shown.choices[3].action == nil, "cancel does nothing")
	_Project = project
	_UI.showDialog = showDialog
end)

T.test("the clipboard is sent as commands only when no input is being typed in", function()
	local Commands = require("Commands")
	local commands = Commands()
	local focus = nil
	local getFocus = _UI.getFocus
	---@diagnostic disable-next-line: duplicate-set-field
	_UI.getFocus = function() return focus end
	assert(commands:canPasteCommands(), "nothing is typed in")
	focus = {}
	assert(not commands:canPasteCommands(), "an input is being typed in")
	_UI.getFocus = getFocus
	local sent = {}
	local com = _Com
	_Com = {sendCommand = function(_, text) table.insert(sent, text) return true end}
	commands:pasteCommands("# comment\r\ntc T1 Shunt\r\n\r\ntrainset none t1 0 0\r\nnode a\r\nendtrainset\r\n")
	_Com = com
	assert(#sent == 2 and sent[1] == "tc T1 Shunt" and sent[2] == "st trainset none t1 0 0 node a endtrainset", table.concat(sent, " | "))
end)

T.test("a schematic stays not synchronized while the command to load it again is not sent", function()
	local st = Schematic("Test", "T")
	local exported = 0
	_Project = {sync = function() exported = exported + 1 end}
	local connected = false
	_Com = {sendCommand = function() return connected end}
	st.synced = false
	st:sync()
	assert(not st.synced and exported == 1, "marked as synchronized without a connection")
	connected = true
	st:sync()
	assert(st.synced and exported == 2)
end)

-------------------------------------------------- Settings
T.test("the schematic to open is saved as such, and read from the settings saved before as a station too", function()
	local Settings = require("Settings")
	local settings = setmetatable({}, {__index = Settings})
	settings:deserialize({project = "lk2dev", station = "Sul"})
	assert(settings.schematic == "Sul")
	settings:deserialize({project = "lk2dev", schematic = "Rem", station = "Sul"})
	assert(settings.schematic == "Rem")
	local saved = settings:serialize()
	assert(saved.schematic == "Rem" and saved.station == nil)
end)

T.finish()
