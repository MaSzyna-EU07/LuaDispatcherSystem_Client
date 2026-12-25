-- The circulations and the trainsets in the editor of the timetables (`TimetableEditor`, `UICirculationsTab`, `UITrainsetsTab`): the starts and
-- the places of the project, the trainsets from the clipboard, the chains with their times and problems, and the tabs of the window.
local T = dofile("tests/helper.lua")
local TimetableEditor = require("TimetableEditor")
local TimetableFile = require("lua.core.TimetableFile")
local Message = require("lua.core.Message")
local TextInput = require("gui.TextInput")

local TRAINSET = "trainset rozklad t1 -0.1 -0.1 node -1 0 b10_1 dynamic pkp\\14xa b10_1 141a 0 passenger 115 0 enddynamic "
	.. "node -1 0 EN57-1 dynamic pkp\\en57 en57 EN57 0 headdriver 0 0 enddynamic endtrainset"

---Returns a timetable from `from` to `to`, starting at the given time, taking 20 minutes.
local function timetable(from, to, start)
	return {start = start, category = "ROJ", stations = {{name = from, track = "1", travelTime = 0}, {name = to, track = "2", travelTime = 20}}}
end

---Returns the data of a file with three timetables, two of them in a circulation.
local function file()
	return {version = 1, timetables = {R1 = timetable("A", "B", "10:00"), R2 = timetable("B", "A", "10:25"), R3 = timetable("C", "A", "23:50")},
		circulations = {{id = "C1", start = {track = "A_1"}, timetables = {"R1", "R2"}}}}
end

---The places of a project: two tracks, and an end of the scenery.
local PLACES = {tracks = {A_1 = true, B_2 = true}, sceneryEnds = {["Nmo E_N"] = true}}

T.test("the places of the project are the track IDs of its tiles and the ends of the scenery letting the trains in", function()
	local yes = function() return true end
	local tiles = {{trackID = "A_1"}, {warpID = "E_N", sceneryEndIn = true, isSceneryEnd = yes}, {warpID = "E_S", sceneryEndIn = false, isSceneryEnd = yes}, {}}
	local schematic = {forEachTile = function(_, f) for i, tile in ipairs(tiles) do f(tile, i, 1) end end}
	local project = {getSchematics = function() return {{shortcut = "Nmo"}} end, getSchematic = function() return schematic end}
	local places = TimetableEditor.getProjectPlaces(project --[[@as Project]])
	assert(places.tracks.A_1 and places.sceneryEnds["Nmo E_N"] and not places.sceneryEnds["Nmo E_S"])
end)

T.test("a circulation starts on a track or at an end of the scenery, and is checked against the places of the project", function()
	local data = file()
	local circulation = data.circulations[1]
	assert(select(2, TimetableEditor.getStart(circulation)) == "A_1")
	assert(#TimetableEditor.getCirculationProblems(data, circulation, PLACES) == 0)
	TimetableEditor.setStart(circulation, "track", "X_9")
	local problems = TimetableEditor.getCirculationProblems(data, circulation, PLACES)
	assert(#problems == 1 and tostring(problems[1]) == "Circulation C1: track X_9 of its start does not exist", tostring(problems[1]))
	circulation.start.trainset = TRAINSET
	TimetableEditor.setStart(circulation, "sceneryEnd", "Nmo E_N")
	assert(circulation.start.sceneryEnd == "Nmo E_N" and not circulation.start.track and circulation.start.trainset == TRAINSET, "the trainset stays")
	assert(#TimetableEditor.getCirculationProblems(data, circulation, PLACES) == 0)
	TimetableEditor.setStart(circulation, "sceneryEnd", "")
	problems = TimetableEditor.getCirculationProblems(data, circulation, PLACES)
	assert(#problems == 1 and tostring(problems[1]):find("no start"), tostring(problems[1]))
	-- The lines of the list.
	TimetableEditor.setStart(circulation, "track", "A_1")
	local lines = TimetableEditor.getCirculationLines(data, PLACES)
	assert(table.concat(lines[1].cells, "|") == "C1|A_1|R1 → R2|2 poj., EN57-1" and lines[1].color == nil, table.concat(lines[1].cells, "|"))
end)

T.test("a trainset pasted is put in one line, and a text which is not a trainset is not taken", function()
	assert(TimetableEditor.normalizeTrainset("trainset x\n  node -1 0 A dynamic a b c 0 headdriver 0 0 enddynamic\r\nendtrainset\n") == "trainset x node -1 0 A dynamic a b c 0 headdriver 0 0 enddynamic endtrainset")
	assert(TimetableEditor.normalizeTrainset("ttd A R1") == nil and TimetableEditor.normalizeTrainset("trainset x") == nil)
end)

T.test("circulations are added, renamed and removed, and their chains show the times and the timetables which do not follow", function()
	local data = file()
	assert(TimetableEditor.addCirculation(data) == "OBIEG" and TimetableEditor.addCirculation(data, "R3") == "R3")
	assert(TimetableEditor.findCirculation(data, "R3").timetables[1] == "R3")
	assert(TimetableEditor.renameCirculation(data, "OBIEG", "C1") == "Obieg C1 już istnieje." and TimetableEditor.renameCirculation(data, "OBIEG", "") ~= nil)
	assert(TimetableEditor.renameCirculation(data, "OBIEG", "C2") == nil and TimetableEditor.findCirculation(data, "C2"))
	TimetableEditor.removeCirculation(data, "C2")
	assert(not TimetableEditor.findCirculation(data, "C2") and data.timetables.R1, "the timetables stay")
	TimetableEditor.removeCirculation(data, "R3")
	assert(table.concat(TimetableEditor.getFreeTimetables(data), ",") == "R3")
	local circulation = data.circulations[1]
	assert(TimetableEditor.addToChain(data, circulation, "R9") == "Nie ma rozkładu R9.")
	assert(TimetableEditor.addToChain(data, circulation, "R1") == "Rozkład R1 jest już w obiegu C1.")
	assert(TimetableEditor.addToChain(data, circulation, "R3") == nil)
	local rows = TimetableEditor.getChainRows(data, circulation)
	assert(rows[1].start == "10:00" and rows[1].arrival == "10:20" and rows[1].layover == "" and not rows[1].problem)
	assert(rows[2].start == "10:25" and rows[2].layover == "5 min" and not rows[2].problem, "a short layover is no problem")
	assert(rows[3].start == "23:50" and rows[3].arrival == "00:10+1" and rows[3].problem, "starts at C, not at A")
	assert(rows[3].layover == "785 min P", "long enough to be parked: " .. rows[3].layover)
	-- The parking of the circulation: from how many minutes, 0 for never.
	circulation.parking = 5
	assert(TimetableEditor.getChainRows(data, circulation)[2].layover == "5 min P")
	circulation.parking = 0
	assert(TimetableEditor.getChainRows(data, circulation)[3].layover == "785 min", "never parked")
	circulation.parking = nil
	assert(TimetableEditor.getChainRows(data, circulation)[2].layover == "5 min", "30 minutes by default")
	-- Cars left by their locomotive are parked from an hour at the earliest.
	circulation.part = "cars"
	assert(TimetableEditor.getParking(circulation) == 60)
	circulation.parking = 90
	assert(TimetableEditor.getParking(circulation) == 90)
	circulation.parking = 0
	assert(TimetableEditor.getParking(circulation) == 0)
	circulation.part, circulation.parking = nil, nil
	assert(TimetableEditor.moveInChain(circulation, 3, -1) and circulation.timetables[2] == "R3" and not TimetableEditor.moveInChain(circulation, 1, -1))
end)

---Returns the window of the editor with the data of the given file, and its UI, with a font of 10 pixels a byte.
local function newEditor(data)
	local UI = require("UI")
	local UITimetableEditor = require("UITimetableEditor")
	local unsaved = {count = 0}
	_Project = {index = function() end, timetables = data, getSchematics = function() return {} end, markTimetablesUnsaved = function() unsaved.count = unsaved.count + 1 end}
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end} end
	local dialogs = {}
	---@diagnostic disable-next-line: duplicate-set-field
	ui.showDialog = function(_, title, lines, choices) table.insert(dialogs, {title = title, choices = choices}) end
	local editor = UITimetableEditor(ui)
	editor:show()
	editor.places = PLACES
	ui.root:updateLayout()
	return editor, ui, unsaved, dialogs
end

T.test("the tab of the circulations edits the circulation selected: its ID, its start, its trainset and its chain", function()
	local previous = _Project
	local data = file()
	local editor, ui, unsaved, dialogs = newEditor(data)
	editor:showTab("circulations")
	ui.root:updateLayout()
	local tab = editor.circulationsTab
	assert(tab.id == "C1" and editor.tabs.circulations.visible and not editor.tabs.timetables.visible and editor.tabButtons.circulations.selected)
	local form = tab.form
	-- The start: the kind, and the place with the places of the project suggested.
	local start = assert(form:find("start")) --[[@as GuiTextInput]]
	ui.root:setFocus(start)
	start:setText("")
	ui.root:textinput("B")
	assert(start.suggestions and table.concat(start.suggestions.items, ",") == "B_2")
	ui.root:keypressed("return")
	assert(data.circulations[1].start.track == "B_2" and unsaved.count > 0)
	local atEnd = assert(form:find("startEnd")) --[[@as GuiButton]]
	atEnd:onClick()
	assert(data.circulations[1].start.sceneryEnd == "B_2" and not data.circulations[1].start.track)
	assert((form:find("startEnd") --[[@as GuiButton]]).selected and not (form:find("startTrack") --[[@as GuiButton]]).selected)
	-- The trainset from the clipboard, and a clipboard without one.
	local clipboard = TextInput.clipboard
	TextInput.clipboard = {get = function() return "ttd A R1" end, set = function() end}
	T.notifications = {}
	tab:pasteTrainset()
	assert(T.notifications[1]:find("nie ma składu") and not data.circulations[1].start.trainset)
	TextInput.clipboard = {get = function() return TRAINSET end, set = function() end}
	tab:pasteTrainset()
	assert(data.circulations[1].start.trainset == TRAINSET and (tab.form:find("trainset") --[[@as GuiLabel]]).text == "2 poj., EN57-1")
	TextInput.clipboard = clipboard
	-- Each vehicle in a line of its own in the tip; turned the other way, and back.
	local tip = assert((tab.form:find("trainset") --[[@as GuiLabel]]).ownTip)
	assert(select(2, tip:gsub("\n", "")) == 3 and tip:find("\nnode ") and tip:find("\nendtrainset$"), tip)
	local reversed = assert(tab.form:find("trainset_reversed")) --[[@as GuiCheckbox]]
	assert(reversed.value == false)
	reversed:toggle()
	assert(TimetableEditor.isTrainsetReversed(data.circulations[1].start.trainset), data.circulations[1].start.trainset)
	assert((tab.form:find("trainset_reversed") --[[@as GuiCheckbox]]).value == true, "shown again")
	;(tab.form:find("trainset_reversed") --[[@as GuiCheckbox]]):toggle()
	assert(data.circulations[1].start.trainset == TRAINSET, data.circulations[1].start.trainset)
	-- Behind an end of the scenery: its track and offset are taken by the server, its velocity is edited.
	assert(not (tab.form:find("trainset_track") --[[@as GuiTextInput]]).enabled and not (tab.form:find("trainset_offset") --[[@as GuiTextInput]]).enabled)
	local velocity = assert(tab.form:find("trainset_velocity")) --[[@as GuiTextInput]]
	assert(velocity.enabled and velocity.text == "-0.1")
	ui.root:setFocus(velocity)
	velocity:setText("")
	ui.root:textinput("0")
	assert(data.circulations[1].start.trainset:find("^trainset rozklad t1 %-0%.1 0 node"), data.circulations[1].start.trainset)
	ui.root:textinput("a")
	assert(velocity.text == "0", "a letter is kept out")
	ui.root:setFocus(nil)
	-- On a track: the track and the offset; a text which does not fit is not written, and the field shows what has been.
	tab:setStartKind("track")
	local trackField = assert(tab.form:find("trainset_track")) --[[@as GuiTextInput]]
	assert(trackField.enabled and trackField.text == "t1")
	ui.root:setFocus(trackField)
	trackField:setText("")
	ui.root:textinput("t")
	ui.root:textinput("2")
	assert(TimetableEditor.getTrainsetHeader(data.circulations[1].start.trainset).track == "t2")
	local offset = assert(tab.form:find("trainset_offset")) --[[@as GuiTextInput]]
	ui.root:setFocus(offset)
	offset:setText("")
	ui.root:textinput("-")
	assert(TimetableEditor.getTrainsetHeader(data.circulations[1].start.trainset).offset == "-0.1", "not a number: not written")
	ui.root:setFocus(nil)
	assert(offset.text == "-0.1", "what has been written: " .. offset.text)
	data.circulations[1].start.trainset = TRAINSET
	tab:setStartKind("sceneryEnd")
	form = tab.form
	-- The chain: a timetable added from the suggestions, the times and the layovers, a row which does not follow in red.
	local number = assert(form:find("addNumber")) --[[@as GuiTextInput]]
	number:setText("R")
	ui.root:setFocus(number)
	ui.root:textinput("3")
	ui.root:keypressed("return")
	ui.root:keypressed("return")
	assert(table.concat(data.circulations[1].timetables, ",") == "R1,R2,R3", table.concat(data.circulations[1].timetables, ","))
	ui.root:updateLayout()
	local row = assert(tab.chainBox and tab.chainBox:find("3"))
	-- The cells: the first seven children, before the buttons.
	local labels = {}
	for i = 1, 7 do
		labels[i] = (row.children[i] --[[@as GuiLabel]]).text
	end
	assert(table.concat(labels, "|") == "R3|||C - A|23:50|00:10+1|785 min P", table.concat(labels, "|"))
	assert((row.children[1] --[[@as GuiLabel]]).color, "in red: it starts at C, not at A")
	assert(tab.problemsLabel and tab.problemsLabel.text:find("R3 zaczyna się na stacji C"), tostring(tab.problemsLabel and tab.problemsLabel.text))
	-- Moved up, removed from the chain.
	local up = assert(row:find("b1")) --[[@as GuiButton]]
	up:onClick()
	assert(data.circulations[1].timetables[2] == "R3")
	local removeRow = assert(tab.chainBox:find("2/b3")) --[[@as GuiButton]]
	removeRow:onClick()
	assert(table.concat(data.circulations[1].timetables, ",") == "R1,R2" and data.timetables.R3, "removed from the chain only")
	-- A double click on a row shows the timetable.
	local first = assert(tab.chainBox:find("1"))
	first:onDoubleClick(0, 0)
	assert(editor.tabName == "timetables" and editor.number == "R1")
	editor:showTab("circulations")
	-- The carrier, with the carriers known suggested, and the parking, empty for the default one, shown grayed.
	local carrier = assert(tab.form:find("carrier")) --[[@as GuiTextInput]]
	data.circulations[2] = {id = "C9", carrier = "KM", timetables = {}}
	ui.root:setFocus(carrier)
	ui.root:textinput("K")
	assert(carrier.suggestions and table.concat(carrier.suggestions.items, ",") == "KM")
	ui.root:keypressed("return")
	assert(data.circulations[1].carrier == "KM", tostring(data.circulations[1].carrier))
	carrier:setText("K")
	ui.root:keypressed("backspace")
	assert(data.circulations[1].carrier == nil, "empty: no carrier")
	ui.root:setFocus(nil)
	table.remove(data.circulations, 2)
	local parking = assert(tab.form:find("parking")) --[[@as GuiTextInput]]
	assert(parking.text == "" and parking.placeholder == "30")
	ui.root:setFocus(parking)
	ui.root:textinput("0")
	assert(data.circulations[1].parking == 0)
	ui.root:textinput("x")
	ui.root:textinput("9")
	assert(data.circulations[1].parking == 9 and parking.text == "09", parking.text)
	ui.root:keypressed("backspace")
	ui.root:keypressed("backspace")
	assert(data.circulations[1].parking == nil and TimetableFile.encode(data):find('"parking"') == nil, "empty: the default one")
	ui.root:setFocus(nil)
	-- Renamed, a new one, and removed after asking.
	local id = assert(tab.form:find("id")) --[[@as GuiTextInput]]
	id:setText("EN57-1")
	id:onSubmit()
	assert(data.circulations[1].id == "EN57-1" and tab.id == "EN57-1")
	tab:addCirculation()
	assert(tab.id == "OBIEG" and #data.circulations == 2)
	-- An ID entered is taken also when another circulation is selected.
	id = assert(tab.form:find("id")) --[[@as GuiTextInput]]
	ui.root:setFocus(id)
	ui.root:textinput("2")
	tab:select("EN57-1")
	assert(data.circulations[2].id == "OBIEG2" and tab.id == "EN57-1", tostring(data.circulations[2].id))
	tab:select("OBIEG2")
	tab:removeCirculation()
	assert(dialogs[1].title == "Usuwanie obiegu")
	dialogs[1].choices[1].action()
	assert(#data.circulations == 1 and tab.id == "EN57-1")
	_Project = previous
end)

T.test("a circulation is disabled by its checkbox: it stays, in gray, without problems, and the file has the field only while it is disabled", function()
	local previous = _Project
	local data = file()
	data.circulations[1].start.track = "X_9"
	local editor, ui = newEditor(data)
	editor:showTab("circulations")
	ui.root:updateLayout()
	local tab = editor.circulationsTab
	assert(#TimetableEditor.getCirculationProblems(data, data.circulations[1], PLACES) > 0, "an unknown track")
	local checkbox = assert(tab.form:find("disabled")) --[[@as GuiCheckbox]]
	assert(checkbox.value == false)
	checkbox:onClick()
	assert(data.circulations[1].disabled == true and TimetableFile.encode(data):find('"disabled": true', 1, true))
	assert(#TimetableEditor.getCirculationProblems(data, data.circulations[1], PLACES) == 0 and tab.problemsLabel.text == "")
	local line = TimetableEditor.getCirculationLines(data, PLACES)[1]
	assert(line.color == TimetableEditor.DISABLED_COLOR)
	-- Also in the table, where it has been red.
	assert(tab.table.givenItems[1].color == TimetableEditor.DISABLED_COLOR, "the table still shows the color from before")
	checkbox:onClick()
	assert(tab.table.givenItems[1].color[1] == 1, "red again")
	assert(data.circulations[1].disabled == nil and not TimetableFile.encode(data):find("disabled", 1, true))
	_Project = previous
end)

T.test("a circulation is created of the timetable selected, and a double click on a timetable shows its circulation", function()
	local previous = _Project
	local data = file()
	local editor = newEditor(data)
	editor:select("R3")
	editor:createCirculation()
	assert(editor.tabName == "circulations" and editor.circulationsTab.id == "R3" and TimetableEditor.findCirculation(data, "R3"))
	T.notifications = {}
	editor:showTimetable("R1")
	editor:createCirculation()
	assert(T.notifications[1] == "Rozkład R1 jest już w obiegu C1 całego pociągu. Zmień go na obieg lokomotywy (Lokom.) albo wagonów (Wagony),\nby dodać drugi obieg."
		and editor.tabName == "timetables", T.notifications[1])
	-- Of the locomotive: the second one is of the cars, and the third one of another group of cars.
	data.circulations[1].part = "locomotive"
	editor:showTimetable("R1")
	editor:createCirculation()
	local cars = assert(TimetableEditor.findCirculation(data, "R1_W"))
	assert(cars.part == "cars" and cars.timetables[1] == "R1" and editor.circulationsTab.id == "R1_W")
	-- R2 of the locomotive may be added; R3 is in the circulation R3 of the whole train.
	assert(table.concat(TimetableEditor.getFreeTimetables(data, cars), ",") == "R2", table.concat(TimetableEditor.getFreeTimetables(data, cars), ","))
	assert(TimetableEditor.addToChain(data, cars, "R2") == nil)
	T.notifications = {}
	editor:showTimetable("R1")
	editor:createCirculation()
	local group = data.circulations[#data.circulations]
	assert(#T.notifications == 0 and group.part == "cars" and group.id ~= "R1_W" and group.timetables[1] == "R1", tostring(T.notifications[1]))
	assert(TimetableEditor.getTimetableLines(data, nil, nil)[1].cells[5] == "C1, R1_W, " .. group.id, TimetableEditor.getTimetableLines(data, nil, nil)[1].cells[5])
	data.circulations[1].part = nil
	data.circulations[#data.circulations] = nil
	data.circulations[#data.circulations] = nil
	editor.table.list:select("R1")
	editor.table.list:activate()
	assert(editor.tabName == "circulations" and editor.circulationsTab.id == "C1")
	_Project = previous
end)

T.test("the tab of the trainsets adds them from the clipboard, each described, and removes them", function()
	local previous = _Project
	local data = file()
	local editor, ui = newEditor(data)
	editor:showTab("trainsets")
	local tab = editor.trainsetsTab
	local clipboard = TextInput.clipboard
	TextInput.clipboard = {get = function() return TRAINSET end, set = function() end}
	tab:paste()
	tab:paste()
	TextInput.clipboard = clipboard
	assert(#data.trainsets == 2 and #tab.table.list.items == 2 and tab.table.list.items[1].cells[2] == "2 poj., EN57-1")
	assert(tab.table.list.items[1].text == TRAINSET and tab.table.list.items[1].tip:find("\nnode "), "the whole text, a vehicle a line, as its tip")
	-- The header of the trainset selected: turned the other way, and back; its velocity.
	assert(tab.headerRow:find("hint") and not tab.headerRow:find("trainset_reversed"), "nothing selected")
	tab.table.list:select("2")
	local reversed = assert(tab.headerRow:find("trainset_reversed")) --[[@as GuiCheckbox]]
	reversed:toggle()
	assert(TimetableEditor.isTrainsetReversed(data.trainsets[2]) and tab.table.list.items[2].cells[3] == "tak" and tab.table.list.items[1].cells[3] == "")
	assert(data.trainsets[2]:find("^trainset rozklad t1 %-0%.1 %-0%.1 reversed node"), data.trainsets[2])
	;(tab.headerRow:find("trainset_reversed") --[[@as GuiCheckbox]]):toggle()
	assert(data.trainsets[2] == TRAINSET)
	local velocity = assert(tab.headerRow:find("trainset_velocity")) --[[@as GuiTextInput]]
	assert(velocity.enabled, "the track and the offset of a trainset of no circulation are its own")
	ui.root:setFocus(velocity)
	velocity:setText("")
	ui.root:textinput("5")
	ui.root:setFocus(nil)
	assert(data.trainsets[2]:find("^trainset rozklad t1 %-0%.1 5 node") and data.trainsets[1] == TRAINSET, data.trainsets[2])
	tab.table.list:select("1")
	tab:remove()
	assert(#data.trainsets == 1)
	tab.table.list:select("1")
	tab:remove()
	assert(data.trainsets == nil, "no trainsets: no field")
	assert(TimetableFile.encode(data):find('"trainsets"') == nil)
	_Project = previous
end)

T.test("the way back of the last timetable is added to the chain, under the number of its pair, after the cab is changed", function()
	local data = {version = 1, timetables = {ROJ11899 = {start = "9:40", category = "ROJ", stations = {
		{name = "Warszawa Wschodnia", track = "4", travelTime = 0},
		{name = "Sulejówek", track = "2", travelTime = 27},
	}}}, circulations = {{id = "C1", start = {track = "A"}, timetables = {"ROJ11899"}}}}
	local circulation = data.circulations[1]
	local number, taken = TimetableEditor.addReturn(data, circulation)
	assert(number == "ROJ10898" and taken == nil and circulation.timetables[2] == "ROJ10898")
	local back = data.timetables.ROJ10898
	assert(back.start == "10:17" and back.stations[1].name == "Sulejówek" and back.stations[1].track == "2" and back.stations[2].track == "4", back.start)
	assert(back["return"] == nil, "the circulation gives the next one")
	-- Its own way back: the number of its pair is taken.
	data.timetables.ROJ11899_2 = nil
	number, taken = TimetableEditor.addReturn(data, circulation)
	assert(number == "ROJ11899_2" and taken == "ROJ11899", tostring(number))
	assert(data.timetables.ROJ11899_2.start == "10:54" and data.timetables.ROJ11899_2.stations[1].name == "Warszawa Wschodnia")
	assert(TimetableEditor.addReturn(data, {timetables = {}}) == nil)
	-- A layover of 3 minutes, e.g. of a metro.
	number = TimetableEditor.addReturn(data, circulation, 3)
	assert(data.timetables[number].start == "11:24", tostring(data.timetables[number].start))
	-- A timetable starting before the one before it arrives is in red.
	data.timetables[number].start = "11:00+0"
	local rows = TimetableEditor.getChainRows(data, circulation)
	assert(rows[#rows].problem and rows[#rows].layover:find("^%-"), rows[#rows].layover)
end)

T.test("a block of commands is imported: the ones the file has replaced or skipped, and the trainsets it has not added", function()
	local data = file()
	local text = table.concat({
		"trainset none t 0 0 node -1 0 SM42 dynamic a b c 0 headdriver 3 0 enddynamic endtrainset",
		TRAINSET,
		'ttd A_1 R1 11:00 {"stations": [{"name": "A"}, {"name": "B", "travelTime": 5}]}',
		TRAINSET,
		'ttd B_2 R7 12:00 {"stations": [{"name": "B"}, {"name": "C", "travelTime": 5}]}',
	}, "\n")
	local imported, conflicts = TimetableEditor.readImport(data, text)
	assert(conflicts == 1 and imported.timetables.R7 and #imported.circulations == 2)
	local counts = TimetableEditor.import(data, imported, false)
	assert(counts.timetables == 1 and counts.circulations == 2 and counts.trainsets == 1 and counts.skipped == 1, counts.timetables .. "," .. counts.circulations .. "," .. counts.skipped)
	assert(data.timetables.R1.start == "10:00" and data.timetables.R7 and TimetableEditor.findCirculation(data, "R1"), "R1 skipped, its circulation added")
	imported = TimetableEditor.readImport(data, text)
	counts = TimetableEditor.import(data, imported, true)
	assert(data.timetables.R1.start == "11:00" and counts.trainsets == 0 and #data.trainsets == 1, "replaced, and the trainset not added twice")
end)

T.test("the tab of the circulations imports the commands of the clipboard, asking about the ones the file has, and adds a return", function()
	local previous = _Project
	local data = file()
	local editor, ui, unsaved, dialogs = newEditor(data)
	editor:showTab("circulations")
	local tab = editor.circulationsTab
	local clipboard = TextInput.clipboard
	TextInput.clipboard = {get = function() return "bc A_1" end, set = function() end}
	T.notifications = {}
	tab:importCommands()
	assert(T.notifications[1]:find("nie ma poleceń"))
	TextInput.clipboard = {get = function() return 'ttd A_1 R1 11:00 {"stations": [{"name": "A"}, {"name": "B", "travelTime": 5}]}' end, set = function() end}
	tab:importCommands()
	assert(dialogs[1] and dialogs[1].title == "Import poleceń" and dialogs[1].choices[2].text == "Pomiń")
	dialogs[1].choices[1].action()
	assert(data.timetables.R1.start == "11:00" and tab.id == "R1" and T.notifications[#T.notifications]:find("rozkładów: 1"))
	TextInput.clipboard = {get = function() return 'ttd A_1 R1 {broken' end, set = function() end}
	tab:importCommands()
	assert(T.notifications[#T.notifications]:find("Nie można odczytać") or T.notifications[#T.notifications]:find("nie ma poleceń"))
	TextInput.clipboard = clipboard
	-- A return added to the chain of C1.
	tab:select("C1")
	local minutes = assert(tab.form:find("returnMinutes")) --[[@as GuiTextInput]]
	minutes:setText("")
	minutes:onTextInput("3")
	minutes:onTextInput("x")
	assert(minutes.text == "3" and tab.returnMinutes == 3, "only the digits")
	tab:addReturn()
	local chain = TimetableEditor.findCirculation(data, "C1").timetables
	assert(#chain == 3 and data.timetables[chain[3]].stations[1].name == "A", table.concat(chain, ","))
	_Project = previous
end)

T.test("a circulation of a locomotive or of cars is marked in the list after its ID, and a timetable may be in one of each", function()
	local data = file()
	data.circulations[1].part = "cars"
	table.insert(data.circulations, {id = "L1", start = {track = "B_2"}, timetables = {"R1", "R2"}})
	TimetableEditor.setPart(data.circulations[2], "locomotive")
	assert(#TimetableEditor.getCirculationProblems(data, data.circulations[2], PLACES) == 0)
	local lines = TimetableEditor.getCirculationLines(data, PLACES)
	assert(lines[1].cells[1] == "C1 (W)" and lines[2].cells[1] == "L1 (L)" and lines[1].color == nil, lines[1].cells[1])
	-- Back to the whole train: the timetables are in two circulations of the whole train.
	TimetableEditor.setPart(data.circulations[2], nil)
	assert(data.circulations[2].part == nil and TimetableEditor.getCirculationLines(data, PLACES)[2].cells[1] == "L1")
	assert(#TimetableEditor.getCirculationProblems(data, data.circulations[2], PLACES) > 0)
end)

T.test("a circulation starting together with another one shows where the trainset of the whole train is, and a vehicle name given twice is told", function()
	local data = file()
	data.circulations[1].part = "cars"
	table.insert(data.circulations, {id = "L1", part = "locomotive", start = {track = "A_1", trainset = TRAINSET}, timetables = {"R1", "R2"}})
	local lines = TimetableEditor.getCirculationLines(data, PLACES)
	assert(lines[1].cells[4] == "w obiegu L1" and lines[2].cells[4] == TimetableEditor.describeTrainset(TRAINSET), lines[1].cells[4])
	assert(TimetableEditor.getStartPartner(data, data.circulations[2]) == data.circulations[1])
	-- Another start: not together.
	data.circulations[1].start.track = "B_2"
	assert(TimetableEditor.getCirculationLines(data, PLACES)[1].cells[4] == "")
	-- The same vehicles in a trainset of the list.
	data.trainsets = {TRAINSET}
	local line = TimetableEditor.getTrainsetLines(data)[1]
	assert(line.color and line.tip:find("nazwa pojazdu b10_1 powtarza się (w składzie obiegu L1)", 1, true), line.tip)
	assert(#TimetableEditor.getCirculationProblems(data, data.circulations[2], PLACES) == 0, "told at the second one")
end)

T.test("the groups of cars starting together with a locomotive name their vehicles, and the trainset is told to be in the circulation giving it", function()
	local data = file()
	data.circulations[1].part = "cars"
	table.insert(data.circulations, {id = "L1", part = "locomotive", start = {track = "A_1", trainset = TRAINSET}, timetables = {"R1", "R2"}})
	table.insert(data.circulations, {id = "C2", part = "cars", start = {track = "A_1"}, timetables = {"R1"}})
	local group = TimetableEditor.getStartGroup(data, data.circulations[3])
	assert(#group == 2 and group[1].id == "L1" and group[2] == data.circulations[1], tostring(#group))
	assert(TimetableEditor.getStartPartner(data, data.circulations[3]).id == "L1", "the one giving the trainset")
	assert(TimetableEditor.getCirculationLines(data, PLACES)[3].cells[4] == "w obiegu L1")
	TimetableEditor.setGroupVehicles(data.circulations[3], " b10_1,  B10_2 ")
	assert(table.concat(data.circulations[3].vehicles, "|") == "b10_1|B10_2" and TimetableEditor.getGroupVehiclesText(data.circulations[3]) == "b10_1, B10_2")
	TimetableEditor.setGroupVehicles(data.circulations[3], " ")
	assert(data.circulations[3].vehicles == nil and TimetableEditor.getGroupVehiclesText(data.circulations[3]) == "")
	-- A group left without cars is red in the list, with the reason in its form.
	data.circulations[1].vehicles = TimetableFile.getTrainsetVehicles(TRAINSET)
	local problems = TimetableEditor.getCirculationProblems(data, data.circulations[3], PLACES)
	assert(TimetableEditor.getCirculationLines(data, PLACES)[3].color and #problems == 1 and Message.toText(problems[1], "pl"):find("grupa nie ma żadnego wagonu"), #problems)
	data.circulations[1].vehicles = nil
	-- A third circulation of R1: of cars again, as R1 has its locomotive.
	assert(TimetableEditor.getNewCirculationPart(data, "R1") == "cars")
	assert(TimetableEditor.addToChain(data, data.circulations[3], "R2") == nil, "R2 also in the cars of C1")
end)

T.finish()
