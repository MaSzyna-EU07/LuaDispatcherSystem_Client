-- The search (Ctrl+F): what can be found on the schematics and in which order (`Search`), and its window (`UISearchWindow`), which goes to it.
local T = dofile("tests/helper.lua")
local Schematic = require("Schematic")
local Search = require("Search")
local UISearchWindow = require("UISearchWindow")

---A font of 10 pixels a byte.
local FONT = {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end}

---Returns a schematic of 30 by 4 tiles, with the given ones: `{x, y, tile ID, fields}`.
local function makeSchematic(name, shortcut, tiles)
	local schematic = Schematic(name, shortcut)
	schematic.w, schematic.h = 30, 4
	schematic:fill()
	for i, given in ipairs(tiles) do
		local tile = schematic:assertGetTile(given[1], given[2])
		tile.id = given[3]
		for field, value in pairs(given[4]) do
			tile[field] = value
		end
	end
	return schematic
end

---The ID of the tile of a semaphore.
local SEMAPHORE = nil
for id, data in pairs(_TileDB.tiles) do
	if data.semaphore and (not SEMAPHORE or id < SEMAPHORE) then
		SEMAPHORE = id
	end
end
assert(SEMAPHORE)

local mmz = makeSchematic("Mińsk Mazowiecki", "MMz", {
	{2, 1, "track-", {trackID = "MMz_It10", stationName = "Mińsk Mazowiecki", stationTrack = "10"}},
	{3, 1, "track-", {trackID = "MMz_It10"}},
	{4, 1, "track-", {trackID = "MMz_It9"}},
	{5, 1, "track-", {trackID = "edge"}},
	{6, 1, "track-", {switchID = "MMz_10"}},
	{7, 1, SEMAPHORE, {semaphoreID = "MMz_X10"}},
	{8, 1, "track-", {semaphoreID = "MMz_Y"}},
})
local line = makeSchematic("Szlak", "MMz-Mia", {
	{1, 1, "track-", {trackID = "edge"}},
	{29, 4, "track-", {trackID = "Line_It1"}},
})
local current = line
local opened = {}
_Project = {
	getSchematics = function() return {mmz, line} end,
	getCurrentSchematic = function() return current end,
	setCurrentSchematic = function(_, shortcut) table.insert(opened, shortcut) end,
}

---Returns the names of the given objects with their kinds and schematics, joined.
local function list(objects)
	local texts = {}
	for i, object in ipairs(objects) do
		texts[i] = object.kind .. " " .. object.name .. "@" .. object.schematic.shortcut
	end
	return table.concat(texts, "; ")
end

T.test("the text is compared without the case, the Polish marks and the spaces around it", function()
	assert(Search.fold("  Mińsk ŻÓŁĆ Łuków ") == "minsk zolc lukow")
end)

T.test("a name matches better the nearer its beginning, or the one of its part, the text is", function()
	assert(Search.getRank("rem_it10", "rem_it10") == 1 and Search.getRank("rem_it10", "rem") == 2)
	assert(Search.getRank("rem_it10", "it10") == 3 and Search.getRank("rem_it101", "it10") == 4)
	assert(Search.getRank("xit_it1_it", "it") == 3 and Search.getRank("xit_it1_xit", "it") == 4, "the best one of all the places")
	assert(Search.getRank("rem_it10", "t10") == 5 and Search.getRank("rem_it10", "it2") == nil)
	assert(Search.getRank("a.b", ".b") == 5 and Search.getRank("axb", ".b") == nil, "not taken for a pattern")
end)

T.test("all which is drawn is found, once on each schematic, in the order of the kinds and the numbers", function()
	local objects = Search.getObjects(_Project)
	local expected = "schematic Mińsk Mazowiecki@MMz; schematic Szlak@MMz-Mia; station Mińsk Mazowiecki@MMz; "
		.. "track edge@MMz; track edge@MMz-Mia; track Line_It1@MMz-Mia; track MMz_It9@MMz; track MMz_It10@MMz; switch MMz_10@MMz; semaphore MMz_X10@MMz"
	assert(list(objects) == expected, list(objects))
	local ids = {}
	for i, object in ipairs(objects) do
		assert(not ids[object.id], object.id)
		ids[object.id] = object
	end
	assert(#ids["track#MMz#MMz_It10"].tiles == 2 and #ids["schematic#MMz#Mińsk Mazowiecki"].tiles == 0)
	-- The edits are seen at once.
	mmz:assertGetTile(4, 1).trackID = "MMz_It11"
	assert(list(Search.getObjects(_Project)):find("MMz_It11", 1, true))
	mmz:assertGetTile(4, 1).trackID = "MMz_It9"
end)

T.test("the best matches are first, then the ones on the current schematic", function()
	local objects = Search.getObjects(_Project)
	assert(list(Search.find(objects, "minsk", nil)) == "schematic Mińsk Mazowiecki@MMz; station Mińsk Mazowiecki@MMz")
	assert(list(Search.find(objects, "EDGE", mmz)) == "track edge@MMz; track edge@MMz-Mia")
	assert(list(Search.find(objects, "edge", line)) == "track edge@MMz-Mia; track edge@MMz")
	assert(list(Search.find(objects, "10", nil)) == "switch MMz_10@MMz; track MMz_It10@MMz; semaphore MMz_X10@MMz", "a whole part first")
	assert(Search.find(objects, "mmz", nil)[1].kind == "schematic", "by its shortcut")
	assert(#Search.find(objects, " ", nil) == 0 and #Search.find(objects, "nowhere", nil) == 0)
end)

T.test("the trains and the vehicles are found on the track they stand on, also a vehicle without a train", function()
	_Obj:addTimetable("MPE1")
	_Obj:addTimetable("AWAY2")
	_Obj:addVehicle("ep07"):setTimetable("MPE1")
	_Obj:addVehicle("wagon")
	_Obj:addTrack("mmz_it10").vehicles["ep07"] = 1
	_Obj:addTrack("edge").vehicles["ep07"] = 1
	_Obj:addTrack("line_it1").vehicles["wagon"] = 1
	local objects = Search.getObjects(_Project)
	local train = Search.find(objects, "mpe1", nil)[1]
	assert(train.kind == "train" and train.schematic == mmz and #train.tiles == 2 and train.tiles[1].trackID == "MMz_It10", "the track of the station")
	assert(#Search.find(objects, "away2", nil) == 0, "it stands nowhere")
	local vehicles = Search.find(objects, "ep07", nil)
	assert(#vehicles == 1 and vehicles[1].tiles[1].trackID == "MMz_It10")
	assert(Search.find(objects, "wagon", nil)[1].schematic == line)
end)

T.test("the window is used with the keys from the field, goes to what is chosen and highlights all its tiles, and keeps the text", function()
	local ui = require("UI")()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return FONT end
	local window = UISearchWindow(ui)
	window:show()
	ui.root:updateLayout()
	assert(window.window.visible and ui.root.focus == window.input and #window.table.list.items == 0 and window.status.text == "")
	ui.root:textinput("mmz_it")
	local rows = window.table.list
	assert(#rows.items == 2 and rows.selected == "track#MMz#MMz_It9" and window.status.text == "Wyników: 2")
	ui.root:keypressed("down")
	assert(rows.selected == "track#MMz#MMz_It10" and ui.root.focus == window.input)
	-- A click selects a row, and the field keeps the focus.
	ui.root:updateLayout()
	local row = assert(rows.rows:find("track#MMz#MMz_It9"))
	ui.root:mousepressed(row.x + 5, row.y + 5, 1)
	ui.root:mousereleased(row.x + 5, row.y + 5, 1)
	assert(rows.selected == "track#MMz#MMz_It9" and ui.root.focus == window.input)
	ui.root:keypressed("down")
	ui.root:keypressed("return")
	assert(opened[1] == "MMz" and not window.window.visible)
	assert(#mmz.tileHighlights == 2 and mmz.tileHighlights[1].x == 2 and mmz.tileHighlights[2].x == 3 and mmz.tileHighlights[1].duration == 3)
	-- Shown again: the text is there, and typing replaces it.
	window:show()
	assert(window.input.text == "mmz_it" and #rows.items == 2)
	ui.root:textinput("nowhere")
	assert(window.input.text == "nowhere" and #rows.items == 0 and window.status.text == "Nic nie znaleziono.")
	ui.root:keypressed("return")
	assert(#opened == 1 and window.window.visible, "nothing to go to")
	ui.root:keypressed("escape")
	assert(not window.window.visible and ui.root.focus == nil)
end)

T.test("a train is gone to where it is now, and the user is told when it is nowhere any more", function()
	local ui = require("UI")()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return FONT end
	local window = UISearchWindow(ui)
	window:show()
	ui.root:textinput("mpe1")
	_Obj.tracks:get("mmz_it10").vehicles["ep07"] = nil
	_Obj.tracks:get("edge").vehicles["ep07"] = nil
	_Obj.tracks:get("line_it1").vehicles["ep07"] = 1
	opened = {}
	ui.root:keypressed("return")
	assert(opened[1] == "MMz-Mia" and line.tileHighlights[1].x == 29)
	window:show()
	_Obj.tracks:get("line_it1").vehicles["ep07"] = nil
	T.notifications = {}
	ui.root:keypressed("return")
	assert(#opened == 1 and window.window.visible and T.notifications[1]:find("MPE1", 1, true))
end)

T.test("Ctrl+F shows the search, but not over a question", function()
	local ui = require("UI")()
	local shown, asking = 0, false
	ui.showSearch = function() shown = shown + 1 end
	ui.dialog = {isShown = function() return asking end} --[[@as UIDialog]]
	local isCtrlPressed, ctrl = _Utils.isCtrlPressed, false
	_Utils.isCtrlPressed = function() return ctrl end
	ui:keypressed("f")
	assert(shown == 0, "without Ctrl")
	ctrl = true
	ui:keypressed("f")
	assert(shown == 1)
	asking = true
	ui:keypressed("f")
	assert(shown == 1)
	_Utils.isCtrlPressed = isCtrlPressed
end)

T.test("only the best matches are shown when there are many", function()
	local tiles = {}
	for i = 1, 110 do
		table.insert(tiles, {(i - 1) % 30 + 1, math.floor((i - 1) / 30) + 1, "track-", {trackID = "T_" .. i}})
	end
	mmz = makeSchematic("Duża", "D", tiles)
	local ui = require("UI")()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return FONT end
	local window = UISearchWindow(ui)
	window:show()
	ui.root:textinput("t_")
	assert(#window.table.list.items == 100 and window.status.text:find("100 z 110", 1, true), window.status.text)
	assert(window.table.list.items[2].cells[1] == "T_2", "the numbers in their order")
end)

T.test("the view is moved to tiles out of sight, and stays if all of them can be seen", function()
	local SchematicView = require("SchematicView")
	SchematicView.setArea(0, 0, 200, 100)
	line.view:open(1)
	local x = line.view.x
	line:pointAtTiles({line:assertGetTile(2, 1), line:assertGetTile(4, 2)})
	assert(line.view.x == x)
	line:pointAtTiles({line:assertGetTile(25, 1), line:assertGetTile(29, 4)})
	local left, right = line:coordsToPos(25, 1), line:coordsToPos(30, 5)
	assert(line.view.x ~= x and left >= 0 and right <= 200)
	local count = #line.tileHighlights
	line:pointAtTiles({})
	assert(#line.tileHighlights == count)
	SchematicView.setArea(0, 0, 1600, 900)
end)

T.finish()
