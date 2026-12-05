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
	UITrainPane.sendToCurrentTrain({}, "Shunt", 1, 2)
	assert(#sent == 2 and sent[1] == "T1:Shunt" and sent[2] == "T2:Shunt")
end)

T.test("the run-around is requested once per track", function()
	local UITrainPane = require("UITrainPane")
	local sent = {}
	_Com = {sendCommand = function(command) table.insert(sent, command) end}
	local function tile(trackID) return {trackID = trackID} end
	_Project = {getCurrentSchematic = function() return {selectedTiles = {getItems = function() return {tile("T1"), tile("T1"), tile(nil)} end}} end}
	UITrainPane.sendTrackCommand({}, "ob")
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
	local w1, w2 = {}, {}
	UIRightPane.prependValue(pane, w1, same, "semaphoreShortSpeed", "shortSpeed")
	UIRightPane.prependValue(pane, w2, different, "semaphoreShortSpeed", "shortSpeed")
	assert(w1.value ~= "..." and w2.value == "...")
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
	pane:writeField("semaphoreRepeaters", "list", {value = "R1, R2"})
	assert(tiles[1].semaphoreRepeaters[2] == "R2" and tiles[1].semaphoreRepeaters ~= tiles[2].semaphoreRepeaters, "each tile gets its own list")
	local same, different = TileList(), TileList()
	same:insert({semaphoreRepeaters = {"R1", "R2"}}); same:insert({semaphoreRepeaters = {"R1", "R2"}})
	different:insert({semaphoreRepeaters = {"R1"}}); different:insert({semaphoreRepeaters = {"R2"}})
	local w1, w2 = {}, {}
	UIRightPane.prependValue(pane, w1, same, "semaphoreRepeaters", "list")
	UIRightPane.prependValue(pane, w2, different, "semaphoreRepeaters", "list")
	assert(w1.value == "R1,R2" and w2.value == "..." and w2.mixed)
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
	for _, case in ipairs(cases) do
		pane:writeField("f", case[1], {value = case[2]})
		local widget = {}
		pane:prependValue(widget, list, "f", case[1])
		assert(widget.value == case[2] and not widget.mixed, case[1] .. ": " .. tostring(widget.value))
	end
	-- Enter puts the ID as it has been written back into the input.
	pane.schematicAutofill.value = true
	local input = {value = "C"}
	pane:confirmField("trackID", "id", input)
	assert(input.value == "ST_C" and tiles[1].trackID == "ST_C" and tiles[2].trackID == "ST_C" and unfocused)
end)

T.test("all sections of the right pane are built, with the inputs named after the tile fields", function()
	local UIRightPane = require("UIRightPane")
	local TileList = require("TileList")
	local element = function() return {style = {}} end
	local ui = setmetatable({U = 20, showAllTileProperties = true}, {__index = function() return element end})
	_Project = {getCurrentSchematic = function() return nil end}
	local pane = UIRightPane(ui)
	local list = TileList()
	local no = function() return false end
	list:insert({x = 1, y = 1, id = "track-", isTrack = no, isSwitch = no, isSemaphore = no, isExitPoint = no, isBlockadeGenerator = no})
	pane:setValuesForTiles(list)
	for _, field in ipairs({"trackID", "electrified", "maxSpeed", "switchID", "maxSpeedPlus", "maxSpeedMinus", "semaphoreID", "semaphoreRepeaters", "warpTargetID", "blockadeID", "command"}) do
		assert(pane.widgets[field], field)
	end
	assert(pane.widgets.trackID.value == "" and pane.widgets.semaphoreType.value == "0")
	assert(pane.widgets.maxSpeed.value == "", "a speed which is not set is shown like Vmax: " .. tostring(pane.widgets.maxSpeed.value))
	pane:removeAllSettings()
	assert(next(pane.widgets) == nil and #pane.headers == 0)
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
