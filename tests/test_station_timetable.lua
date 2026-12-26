-- The timetable pane (`UITimetablePane`): row colors by stop state, actual times with delays in their own colors, a row for each stop,
-- the row it is scrolled to, and collapsing it together with the train pane.
local T = dofile("tests/helper.lua")
local Time = require("lua.core.Time")
local Timetable = require("lua.core.Timetable")
local UITimetablePane = require("UITimetablePane")

local function make(id, current, acts)
	local t = Timetable(id)
	t:setHeader("ROJ", nil, nil)
	t:setStop(1, {name = "Siedlce", departure = Time.hm(10, 0)})
	t:setStop(2, {name = "Mrozy", arrival = Time.hm(10, 20), departure = Time.hm(10, 21), track = "2"})
	t:setStop(3, {name = "Mińsk", arrival = Time.hm(10, 40)})
	for i, a in pairs(acts) do t:setStopProgress(i, a[1], a[2]) end
	t:setCurrentStation(current)
	return t
end
local halfMinute = make("E5", 2, {[1] = {nil, Time.hm(10, 0)}, [2] = {Time.hm(10, 20), nil}})
halfMinute.stations[2].arrival = Time.hms(10, 19, 30)
local afterMidnight = make("F6", 2, {[1] = {nil, Time.hm(10, 0)}, [2] = {Time.dhms(1, 0, 3, 0), nil}})
afterMidnight.stations[2].arrival = Time.dhms(0, 23, 58, 0)
local timetables = {
	make("A1", 3, {[1] = {nil, Time.hm(10, 0)}, [2] = {Time.hm(10, 20), Time.hm(10, 34)}}),
	make("B2", 2, {[1] = {nil, Time.hm(10, 0)}, [2] = {Time.hm(10, 18), nil}}),
	make("C3", 2, {[1] = {nil, Time.hm(10, 0)}}),
	make("D4", 3, {[1] = {nil, Time.hm(10, 0)}, [3] = {Time.hm(10, 45), nil}}),
	halfMinute,
	afterMidnight,
}
-- G7 goes through Mrozy twice: it has left it the first time, 2 minutes late, and stands at Mińsk before coming back.
local twice = Timetable("G7")
twice:setHeader("ROJ", nil, nil)
twice:setStop(1, {name = "Siedlce", departure = Time.hm(10, 0)})
twice:setStop(2, {name = "Mrozy", arrival = Time.hm(10, 50), departure = Time.hm(10, 51), track = "2"})
twice:setStop(3, {name = "Mińsk", arrival = Time.hm(11, 10), departure = Time.hm(11, 20)})
twice:setStop(4, {name = "Mrozy", arrival = Time.hm(11, 40), departure = Time.hm(11, 41), track = "2"})
twice:setStop(5, {name = "Siedlce", arrival = Time.hm(12, 0)})
twice:setStopProgress(1, nil, Time.hm(10, 0))
twice:setStopProgress(2, Time.hm(10, 50), Time.hm(10, 53))
twice:setStopProgress(3, Time.hm(11, 10), nil)
twice:setCurrentStation(3)
---@type StationStop[]
local stops = {}
for _, timetable in ipairs(timetables) do
	table.insert(stops, {timetable = timetable, index = 2})
end
table.insert(stops, {timetable = twice, index = 2})
table.insert(stops, {timetable = twice, index = 4})
_Obj = {getStationStops = function() return stops end}
local W, Y, G, O, GR, RED, CY = "1,1,1", "1,1,0", "0,1,0", "1,0.5,0", "0.6,0.6,0.6", "1,0.3,0.3", "0,1,1"
-- Each row, from the top: {train, row color, arrival text, arrival color, departure text, departure color}; the colors as they are drawn.
local expected = {
	{"A1", GR, "10:20", G, "10:21 (+13)", RED},
	{"B2", Y, "10:20 (-2)", CY, "10:21", Y},
	{"C3", W, "10:20", W, "10:21", W},
	{"D4", O, "10:20", O, "10:21", O},
	{"E5", Y, "10:19.5", G, "10:21", Y},
	{"F6", Y, "23:58 (+5)", RED, "10:21", Y},
	{"G7", GR, "10:50", G, "10:51 (+2)", RED},
	{"G7", W, "11:40", W, "11:41", W},
}
-- Track 2, where the trains stop, is at platform 1.
local mrozy = {name = "Mrozy", hasTracks = true, platforms = {["2"] = "1"}}
local columns = UITimetablePane.getColumns(mrozy)
local items = UITimetablePane.getItems(stops, mrozy, columns)
local function c(color) return table.concat(color, ",") end
for i, e in ipairs(expected) do
	T.test("row " .. i .. " (" .. e[1] .. ")", function()
		local item = assert(items[i], "no such row")
		local cells, colors = assert(item.cells), assert(item.cellColors)
		local color = assert(item.color)
		local got = {cells[1], c(color), cells[4], c(colors[4] or color), cells[5], c(colors[5] or color)}
		for k = 1, 6 do assert(got[k] == e[k], string.format("field %d: expected %s, got %s", k, e[k], got[k])) end
		assert(cells[2] == "Siedlce" and cells[6] == "2" and cells[7] == "1", "station, track and platform")
		assert(item.value == e[1])
		for k = 1, #columns do
			assert(cells[k] and (k == 4 or k == 5 or colors[k] == nil), "column " .. k .. " not in the row color")
		end
	end)
end

T.test("all rows, each with its own ID", function()
	local ids = {}
	for _, item in ipairs(items) do
		assert(not ids[item.id], item.id)
		ids[item.id] = true
	end
	assert(#items == #expected, "rows: " .. #items)
end)

T.test("the table goes to the first train which has not left yet, or to the last one if all have", function()
	assert(UITimetablePane.getNextStop(stops) == "B2#2")
	assert(UITimetablePane.getNextStop({stops[1], stops[4], stops[8]}) == "G7#4", "a train which has skipped the station has gone too")
	assert(UITimetablePane.getNextStop({stops[1], stops[4]}) == "D4#2")
	-- D4 has ended its run at Mińsk, where it stays the current stop, and B2 is still to come there.
	local ended, coming = {timetable = timetables[4], index = 3}, {timetable = timetables[2], index = 3}
	assert(UITimetablePane.getNextStop({ended, coming}) == "B2#3", "a train which ends here has nothing more to do")
	assert(UITimetablePane.getNextStop({}) == nil)
end)

T.test("a change of the color of a time alone is shown", function()
	local Table = require("gui.Table")
	local list = Table({}, columns)
	local function row(color) return {{id = "a", cells = {"x", "y"}, cellColors = {[2] = color}}} end
	local first = row({0, 1, 0})
	list:updateItems(first)
	list:updateItems(row({0, 1, 0}))
	assert(list.givenItems == first, "the same")
	list:updateItems(row({1, 0, 0}))
	assert(list.givenItems ~= first)
	list:updateItems(row(nil))
	assert(list.givenItems[1].cellColors[2] == nil)
end)

---Returns the UI with the timetable and the train pane in a window of 1600x900 pixels, with units of 20.
local function makeUI()
	local ui = require("UI")()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return {getWidth = function(_, text) return #text * 6 end, getHeight = function() return 12 end} end
	ui.trainPane = require("UITrainPane")(ui)
	ui.timetablePane = UITimetablePane(ui)
	ui:resize(1600, 900)
	ui.root:updateLayout()
	return ui
end

---Returns an indexed schematic with the given stations from the left, the first one with tracks, which have the given stops in `_Obj`, by their names.
local function makeSchematic(names, given)
	local stations = {}
	for i, name in ipairs(names) do
		stations[name] = {tiles = {{x = i, y = 1}}, platforms = {}, hasStationTrack = i == 1}
	end
	_Obj = {getStationStops = function(_, name) return given[name] or {} end}
	return {index = {stations = stations}}
end

T.test("the tracks are shown only for a station which has any", function()
	assert(#columns == 7 and columns[2].id == "from" and columns[7].id == "platform")
	local halt = {name = "Mrozy", hasTracks = false, platforms = {}}
	local shown = UITimetablePane.getColumns(halt)
	assert(#shown == 5 and shown[5].id == "departure")
	local row = UITimetablePane.getItems({stops[1]}, halt, shown)[1]
	assert(#row.cells == 5 and row.cells[5] == "10:21 (+13)")
end)

T.test("the columns without a width share the rest", function()
	local Table = require("gui.Table")
	local spans = Table.getSpans({{title = "a", width = 2}, {title = "b"}, {title = "c", width = 1}, {title = "d"}}, 161, 20)
	assert(spans[2].x == 40 and spans[2].w == 51 and spans[4].w == 50 and spans[4].x + spans[4].w == 161)
end)

T.test("the timetable and the train pane are side by side and of the same height, and are collapsed together", function()
	local SchematicView = require("SchematicView")
	local previousProject, previousPicker = _Project, _Picker
	_Picker = require("Picker")()
	_Project = {getCurrentSchematic = function() return makeSchematic({"Mrozy"}, {Mrozy = stops}) end}
	local ui = makeUI()
	local timetable, train = ui.timetablePane.pane, ui.trainPane.pane
	local area = SchematicView.area
	assert(timetable.x == 0 and timetable.x + timetable.w == train.x and train.x + train.w == 1600 - 280)
	assert(timetable.y == train.y and timetable.h == train.h and timetable.y + timetable.h == 880)
	local button = ui.trainPane.collapseButton
	assert(button.y - train.y <= 2 and math.abs(button.x + button.w - (train.x + train.w)) <= 2 and button.w <= 20, "at the right end of the title")
	assert(area.y + area.h == timetable.y and area.w == 1320, "the schematic above both")
	ui.root:setFocus(ui.trainPane.timetableID)
	ui.trainPane.collapseButton:onClick()
	ui.root:updateLayout()
	assert(_Settings.lowerPanesCollapsed and timetable.h == 20 and train.h == 20 and timetable.y == 860 and train.y == 860)
	assert(SchematicView.area.y + SchematicView.area.h == 860)
	assert(not ui.timetablePane.table:isShown() and not ui.trainPane.content:isShown() and ui.root.focus == nil)
	ui.timetablePane:update(1)
	assert(not ui.timetablePane.table:isShown(), "still collapsed after a refresh")
	ui.trainPane.collapseButton:onClick()
	ui.root:updateLayout()
	assert(not _Settings.lowerPanesCollapsed and timetable.h == train.h and timetable.h == 220 and ui.timetablePane.table:isShown())
	SchematicView.setArea(0, 0, 1600, 900)
	_Project, _Picker = previousProject, previousPicker
end)

T.test("the pane follows the schematic shown, scrolls to the next train once, and tells when there is none", function()
	local previousProject, previousPicker = _Project, _Picker
	_Picker = require("Picker")()
	local current = nil
	_Project = {getCurrentSchematic = function() return current end}
	local ui = makeUI()
	local pane = ui.timetablePane
	assert(not pane.table.visible and pane.message.visible and pane.message.text == "Nie wybrano schematu.")
	-- Thirty trains, the first ten of which have left.
	local many = {}
	for i = 1, 30 do
		table.insert(many, {timetable = make("T" .. i, i <= 10 and 3 or 2, i <= 10 and {[2] = {Time.hm(10, 20), Time.hm(10, 21)}} or {}), index = 2})
	end
	current = makeSchematic({"Mrozy"}, {Mrozy = many})
	pane:update(0)
	assert(pane.table.visible and not pane.message.visible and pane.title.text == "Rozkład jazdy: Mrozy")
	local list = pane.table.list
	assert(math.abs(list.scroll - 10 * 20) <= 1, "scrolled to T11: " .. list.scroll)
	-- Scrolled by the user: it stays so until another train is the next one.
	list:setScroll(0)
	pane:update(1)
	assert(list.scroll == 0)
	many[11].timetable:setStopProgress(2, Time.hm(10, 20), Time.hm(10, 21))
	many[11].timetable:setCurrentStation(3)
	_MouseX, _MouseY = list.x + 10, list.y + 10
	pane:update(1)
	assert(list.scroll == 0, "not under the mouse of the user")
	_MouseX, _MouseY = 0, 0
	pane:update(1)
	assert(math.abs(list.scroll - 11 * 20) <= 1, "scrolled to T12: " .. list.scroll)
	current = makeSchematic({"Cisie"}, {})
	pane:update(0)
	assert(not pane.table.visible and pane.message.text == "Żaden pociąg nie ma tej stacji w rozkładzie." and pane.title.text == "Rozkład jazdy: Cisie")
	current = makeSchematic({}, {})
	pane:update(0)
	assert(not pane.table.visible and pane.message.text == "Na tym schemacie nie ma żadnej stacji." and pane.title.text == "Rozkład jazdy")
	_Project, _Picker = previousProject, previousPicker
end)

T.test("the station is chosen with a button if there are more on the schematic, and is kept for that schematic", function()
	local previousProject, previousPicker = _Project, _Picker
	_Picker = require("Picker")()
	local line = makeSchematic({"Mrozy", "Mińsk"}, {Mrozy = stops, ["Mińsk"] = {{timetable = timetables[4], index = 3}}})
	local current = line
	_Project = {getCurrentSchematic = function() return current end}
	local ui = makeUI()
	local pane = ui.timetablePane
	pane:refresh()
	ui.root:updateLayout()
	local first, second = assert(pane.stationButtons:find("Mrozy")) --[[@as GuiButton]], assert(pane.stationButtons:find("Mińsk")) --[[@as GuiButton]]
	assert(pane.stationButtons:isShown() and first.text == "Mrozy" and first.selected and not second.selected and pane.title.text == "Rozkład jazdy:")
	assert(#pane.table.list.items == #stops and first.x + first.w <= second.x and second.x + second.w <= pane.pane.x + pane.pane.w)
	pane.table:sortBy(1)
	second:onClick()
	assert(second.selected and not first.selected and pane.stationButtons:find("Mińsk") == second, "the same button")
	assert(#pane.table.list.items == 1 and pane.table.list.items[1].value == "D4" and #pane.table.columns == 5 and pane.table.sortColumn == nil)
	-- Another schematic with one station, and back.
	current = {index = {stations = {Mrozy = {tiles = {{x = 1, y = 1}}, platforms = {}, hasStationTrack = true}}}}
	pane:update(0)
	assert(not pane.stationButtons:isShown() and pane.title.text == "Rozkład jazdy: Mrozy")
	current = line
	pane:update(0)
	assert(pane.station == "Mińsk" and pane.stationButtons:isShown())
	-- Collapsed: the name of the station instead of the buttons.
	ui:setLowerPanesCollapsed(true)
	pane:update(1)
	assert(not pane.stationButtons:isShown() and pane.title.text == "Rozkład jazdy: Mińsk")
	ui:setLowerPanesCollapsed(false)
	assert(pane.stationButtons:isShown())
	-- Many stations in a narrow window are still within the title.
	current = makeSchematic({"A", "B", "C", "D", "E"}, {})
	ui:resize(1200, 800)
	pane:update(0)
	ui.root:updateLayout()
	local last = pane.stationButtons.children[5]
	assert(last.x + last.w <= pane.pane.x + pane.pane.w, last.x + last.w .. " > " .. pane.pane.x + pane.pane.w)
	require("SchematicView").setArea(0, 0, 1600, 900)
	_Project, _Picker = previousProject, previousPicker
end)

T.test("a double click on a train shows where it stands", function()
	local previousProject, previousPicker = _Project, _Picker
	_Picker = require("Picker")()
	_Project = {getCurrentSchematic = function() return makeSchematic({"Mrozy"}, {Mrozy = stops}) end}
	local ui = makeUI()
	local UITrainList = require("UITrainList")
	local showTrain, shown = UITrainList.showTrain, nil
	---@diagnostic disable-next-line: duplicate-set-field
	UITrainList.showTrain = function(id) shown = id return true end
	ui.timetablePane.table.list:select("G7#4")
	ui.timetablePane.table.list:activate()
	UITrainList.showTrain = showTrain
	assert(shown == "G7")
	_Project, _Picker = previousProject, previousPicker
end)

T.finish()
