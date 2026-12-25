-- The editor of a trainset (`TrainsetEditor`, `UITrainsetEditor`): the changes of its vehicles and what follows from them elsewhere in the file,
-- undoing them, the vehicles from the clipboard, the problems, and the window with several vehicles selected.
local T = dofile("tests/helper.lua")
local TrainsetEditor = require("TrainsetEditor")
local Trainset = require("lua.core.Trainset")
local Message = require("lua.core.Message")
local TextInput = require("gui.TextInput")

---Returns the text of a vehicle.
local function node(name, coupling, driver)
	return string.format("node -1 0 %s dynamic pkp\\x skin type 0 %s %s 0 enddynamic", name, driver or "nobody", coupling)
end

---Returns the text of the trainset of the given vehicles.
local function trainset(...)
	return "trainset x t1 0 0 " .. table.concat({...}, " ") .. " endtrainset"
end

---Returns the names of the vehicles of the given text with their couplings.
local function short(text)
	local parts = {}
	for i, vehicle in ipairs(assert(Trainset.parse(text)).vehicles) do
		parts[i] = vehicle.name .. " " .. vehicle.coupling
	end
	return table.concat(parts, " ")
end

---Returns the data of a file: a locomotive with two groups of cars, a shunting locomotive, and its program.
local function file()
	return {
		timetables = {},
		circulations = {
			{id = "L", part = "locomotive", start = {track = "A_1", trainset = trainset(node("L", 3, "headdriver"), node("A", 115), node("B", 99), node("C", 0))}, timetables = {"R1"}},
			{id = "W1", part = "cars", start = {track = "A_1"}, vehicles = {"a", "B"}, timetables = {"R1"}},
			{id = "W2", part = "cars", start = {track = "A_1"}, vehicles = {"C"}, timetables = {"R1"}},
			{id = "W3", part = "cars", start = {track = "A_2"}, vehicles = {"A"}, timetables = {"R1"}},
		},
		trainsets = {trainset(node("SM42", 0, "headdriver"))},
		shunting = {{id = "S", locomotive = "sm42", tasks = {}}},
	}
end

T.test("a vehicle renamed is renamed in the groups of its trainset and in the shunting programs, and all of it is undone", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	assert(edited:isReadable() and edited:getTitle() == "Obieg L")
	assert(edited:rename(2, "A2") == nil)
	assert(short(data.circulations[1].start.trainset) == "L 3 A2 115 B 99 C 0")
	assert(table.concat(data.circulations[2].vehicles, ",") == "A2,B" and data.circulations[4].vehicles[1] == "A", "only the groups starting with it")
	assert(assert(edited:rename(2, "sm42")):find("w składzie nr 1 z listy") and assert(edited:rename(2, "b")):find("zajęta") and edited:rename(2, " ") ~= nil)
	assert(#edited.history == 1)
	assert(edited:undo() and not edited:undo())
	assert(short(data.circulations[1].start.trainset) == "L 3 A 115 B 99 C 0" and data.circulations[2].vehicles[1] == "a")
	edited = TrainsetEditor(data, {index = 1})
	assert(edited:rename(1, "SM42-2") == nil and data.shunting[1].locomotive == "SM42-2" and edited:getTitle() == "Skład nr 1 z listy")
	edited:undo()
	assert(data.shunting[1].locomotive == "sm42")
end)

T.test("the vehicles removed leave their groups, and one stays at least", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local names, groups = edited:remove({3, 4})
	assert(table.concat(assert(names), ",") == "B,C" and table.concat(assert(groups), ",") == "W1,W2")
	assert(#data.circulations[2].vehicles == 1 and data.circulations[3].vehicles == nil and short(data.circulations[1].start.trainset) == "L 3 A 0")
	assert(not edited:remove({1, 2}) and #edited.history == 1)
	edited:undo()
	assert(#data.circulations[2].vehicles == 2 and data.circulations[3].vehicles[1] == "C")
end)

T.test("the vehicles from the clipboard get free names, and no second driver", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local pasted = assert(edited:paste("# from the starter\r\n" .. trainset(node("SM42", 3, "headdriver"), node("A", 3), node("D", 0)):gsub(" node", "\r\n  node"), 4))
	assert(#pasted.renamed == 2 and pasted.renamed[1].new == "SM42_2" and pasted.renamed[2].new == "A_2" and pasted.withoutDriver[1] == "SM42_2")
	assert(short(data.circulations[1].start.trainset) == "L 3 A 115 B 99 C 3 SM42_2 3 A_2 3 D 0", short(data.circulations[1].start.trainset))
	assert(not edited:paste("ttd A R1", 0) and not edited:paste("trainset x t1 0 0 endtrainset", 0) and #edited.history == 1)
end)

T.test("the names given twice are told and given free ones, a group keeping the first vehicle of the name", function()
	local data = file()
	data.circulations[1].start.trainset = trainset(node("L", 3, "headdriver"), node("A", 3), node("a", 3), node("SM42", 0, "reardriver"))
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local problems, places = edited:check()
	assert(#problems == 3 and places[3] and places[4] and not places[2], Message.toText(problems[1], "pl"))
	local renamed = edited:fixNames()
	assert(#renamed == 2 and renamed[1].new == "a_2" and renamed[2].new == "SM42_2" and data.circulations[2].vehicles[1] == "a" and data.shunting[1].locomotive == "sm42")
	assert(#edited:check() == 1 and #edited.history == 1)
	-- The cars standing without a locomotive need no driver.
	data.trainsets[2] = trainset(node("X", 3), node("Y", 3))
	assert(#TrainsetEditor(data, {index = 2}):check() == 0)
	data.trainsets[3] = "trainset x t1 0 0 node -1 0 a dynamic b endtrainset"
	assert(not TrainsetEditor(data, {index = 3}):isReadable())
end)

T.test("the couplings, the drivers and the loads of several vehicles are set at once, and what has not changed is not written", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local function text() return data.circulations[1].start.trainset end
	assert(edited:setCoupling({2, 3, 4}, 3) and short(text()) == "L 3 A 3 B 3 C 0")
	assert(not edited:setCoupling({2, 3, 4}, 3) and not edited:setDriver({2, 3}, "nobody") and not edited:setLoad({2}, 0, nil) and not edited:setLoad({2}, 30, nil))
	assert(edited:setCouplingBit({1, 2}, 64, true) and short(text()) == "L 67 A 67 B 3 C 0" and edited:setCouplingBit({1, 2, 3}, 64, false) and short(text()) == "L 3 A 3 B 3 C 0")
	assert(edited:setLoad({2, 3}, 30, "coal") and edited:setLoad({2}, 40, nil) and edited:setLoad({2, 3}, nil, "sand"))
	local cells = edited:getRow(2)
	assert(cells[8] == "40 sand" and edited:getRow(3)[8] == "30 sand" and cells[5] == "3 (towarowy)" and edited:getRow(1)[7] == "przód" and edited:getRow(4)[5] == "")
	assert(edited:setDriver({1}, "reardriver") and edited:getRow(1)[7] == "tył" and #edited.history == 7)
	assert(select(2, edited:getRow(2)):find("^node %-1 0 A dynamic pkp\\x skin type 0 nobody 3 40 sand enddynamic\nSprzęg z następnym: mechaniczny, przewód główny$"), select(2, edited:getRow(2)))
	-- The additional settings stay with their vehicle, also when its coupling changes.
	assert(edited:setParameters({2, 4}, "BP.WH12.") and edited:getRow(2)[6] == "BP.WH12" and short(text()) == "L 3 A 3 B 3 C 0" and text():find(" 0.BP.WH12 ", 1, true))
	assert(not edited:setParameters({2, 4}, "BP.WH12") and edited:setCoupling({2}, 227) and edited:getRow(2)[5] == "227 (stały)" and edited:getRow(2)[6] == "BP.WH12")
	assert(edited:setParameters({2, 4}, "") and not text():find("WH12") and edited:undo() and edited:getRow(4)[6] == "BP.WH12")
end)

---Opens the window with the trainset of the circulation `L` of the given data.
local function newWindow(data)
	local UI = require("UI")
	local unsaved = {count = 0}
	_Project = {index = function() end, timetables = data, getSchematics = function() return {} end, markTimetablesUnsaved = function() unsaved.count = unsaved.count + 1 end}
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end} end
	local editor = require("UITimetableEditor")(ui)
	ui.timetableEditor = editor
	editor:show()
	editor:showTab("circulations")
	editor.circulationsTab.id = "W1"
	editor:showTab("circulations")
	return editor, ui, unsaved
end

T.test("the window is shown in the place of the editor of the timetables, with the trainset of the whole train, and takes the keys", function()
	local previous = _Project
	local data = file()
	local editor, ui, unsaved = newWindow(data)
	assert(ui:getFocus() == nil, "nothing takes the keys")
	;(assert(editor.circulationsTab.form:find("editTrainset")) --[[@as GuiButton]]):onClick()
	local window = editor.trainsetEditor
	assert(window.window.visible and not editor:isShown() and window.window.title == "Edytor składu - Obieg L")
	local list = window.table.list
	assert(#list.items == 4 and #list:getSelectedItems() == 0 and not window.undoButton.enabled and not window.nameInput.enabled)
	ui.root:setFocus(nil)
	assert(ui:getFocus() == list, "the keys never go to the map")
	-- Two vehicles moved to the front half with the keys, and selected after it.
	list:pick(list.items[3].id, false, false)
	list:pick(list.items[4].id, false, true)
	assert(#list:getSelectedItems() == 2 and window.partBoxes[1].value == true and window.presetButtons[3].selected, "the last one has no coupling")
	ui.root:setFocus(list)
	ui.root:keypressed("up", {ctrl = true})
	assert(short(data.circulations[1].start.trainset) == "L 3 B 99 C 99 A 0", short(data.circulations[1].start.trainset))
	assert(table.concat(window:getSelectedPlaces(), ",") == "2,3" and unsaved.count == 1 and window.undoButton.enabled)
	ui.root:keypressed("delete", {})
	assert(short(data.circulations[1].start.trainset) == "L 3 A 0" and window:getSelectedPlaces()[1] == 2)
	ui.root:keypressed("z", {ctrl = true})
	ui.root:keypressed("z", {ctrl = true})
	assert(short(data.circulations[1].start.trainset) == "L 3 A 115 B 99 C 0" and not window.undoButton.enabled)
	-- The name, written as the window is closed.
	list:select(list.items[2].id)
	assert(window.nameInput.enabled and window.nameInput.text == "A")
	ui.root:setFocus(window.nameInput)
	window.nameInput:edit("A9", 2)
	window.window:close()
	assert(data.circulations[2].vehicles[1] == "A9" and editor:isShown() and not window.window.visible and editor.tabName == "circulations")
	assert(ui:getFocus() == nil)
	_Project = previous
end)

T.test("the window pastes, tells the names changed, and shows the fields of several vehicles", function()
	local previous, clipboard = _Project, TextInput.clipboard
	local data = file()
	local editor, ui = newWindow(data)
	editor:editTrainset({circulation = data.circulations[1]})
	local window = editor.trainsetEditor
	T.notifications = {}
	window:paste()
	assert(T.notifications[1]:find("nie ma składu"))
	TextInput.clipboard = {get = function() return trainset(node("A", 0, "headdriver")) end, set = function() end}
	T.notifications = {}
	window:paste()
	TextInput.clipboard = clipboard
	assert(#T.notifications == 3 and T.notifications[2]:find("A → A_2") and T.notifications[3]:find("maszynistę"), table.concat(T.notifications, "|"))
	assert(window:getSelectedPlaces()[1] == 5 and window.nameInput.text == "A_2")
	-- All of them: the fields which differ are mixed, and the ones left so write nothing.
	ui.root:setFocus(window.table.list)
	ui.root:keypressed("a", {ctrl = true})
	assert(#window:getSelectedPlaces() == 5 and window.partBoxes[5].value == "mixed" and not window.driverButtons.headdriver.selected and not window.nameInput.enabled)
	window.loadInput:edit("20", 2)
	window.loadTypeInput:edit("coal", 4)
	window:setLoad()
	local count = select(2, data.circulations[1].start.trainset:gsub(" 20 coal ", ""))
	assert(count == 5, count)
	-- The additional settings are left as they are by a field which has not been changed.
	ui.root:setFocus(window.parametersInput)
	window.parametersInput:edit(".BG.", 4)
	ui.root:setFocus(window.table.list)
	assert(window.parametersInput.text == "BG" and select(2, data.circulations[1].start.trainset:gsub("%d%.BG ", "")) == 5)
	window.partBoxes[7]:toggle()
	assert(window.partBoxes[7].value == true and window.partBoxes[7].enabled)
	window:turnPart()
	assert(short(data.circulations[1].start.trainset):find("^A_2 67 C 99 B 115 A 67 L 0"), short(data.circulations[1].start.trainset))
	-- A trainset which is not understood, and a tab without a trainset.
	T.notifications = {}
	editor:show()
	data.trainsets[1] = "trainset x"
	editor:editTrainset({index = 1})
	assert(T.notifications[1]:find("Nie można edytować") and editor:isShown())
	_Project = previous
end)

T.test("a list lets several items be selected with Ctrl and Shift only if it is told to", function()
	local List = require("gui.List")
	local selected = 0
	local list = List(nil, function() selected = selected + 1 end)
	list:setItems({{id = "h", text = "h", header = true}, {id = "a", text = "a"}, {id = "b", text = "b"}, {id = "c", text = "c"}})
	list:pick("a", false, false)
	list:pick("c", true, false)
	assert(list.selected == "c" and #list:getSelectedItems() == 1, "one")
	list.multiple = true
	list:select("a")
	list:pick("c", true, false)
	assert(#list:getSelectedItems() == 2 and not list:isSelected("b"))
	list:pick("c", true, false)
	assert(#list:getSelectedItems() == 1 and list:isSelected("a"))
	list:select("c")
	list:onKeyPressed("up", {shift = true})
	list:onKeyPressed("up", {shift = true})
	assert(#list:getSelectedItems() == 3 and list.selected == "a" and list.anchor == "c")
	list:onKeyPressed("down", {shift = true})
	assert(#list:getSelectedItems() == 2)
	list:setItems({{id = "c", text = "c"}, {id = "d", text = "d"}})
	assert(#list:getSelectedItems() == 1 and list.selected == nil and selected == 9, selected)
end)

T.finish()
