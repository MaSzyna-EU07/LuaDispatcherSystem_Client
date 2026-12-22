-- The shunting programs in the editor of the timetables (`ShuntingEditor`, `UIShuntingTab`): adding, renaming and removing the programs
-- and their tasks, the suggestions, the problems, and the tab of the window.
local T = dofile("tests/helper.lua")
local ShuntingEditor = require("ShuntingEditor")
local TimetableFile = require("lua.core.TimetableFile")

local TRAINSET = "trainset none 0 0 node -1 0 SM42-550 dynamic pkp\\sm42 sm42 SM42 0 headdriver 0 0 enddynamic endtrainset"

---Returns the data of a file with a trainset of no circulation and no programs.
local function file()
	return {version = 1, timetables = {}, circulations = {}, trainsets = {TRAINSET}}
end

T.test("the programs and their tasks are added, renamed, moved and removed, and the file has no shunting without them", function()
	local data = file()
	local id = ShuntingEditor.addProgram(data, "SM42-550")
	assert(id == "MANEWRY" and ShuntingEditor.addProgram(data) == "MANEWRY-2" and #data.shunting == 2)
	local program = assert(ShuntingEditor.findProgram(data, "MANEWRY"))
	assert(program.locomotive == "SM42-550" and #program.tasks == 0)
	assert(ShuntingEditor.renameProgram(data, "MANEWRY", "MANEWRY-2"):find("już istnieje", 1, true))
	assert(ShuntingEditor.renameProgram(data, "MANEWRY", " ") ~= nil)
	assert(ShuntingEditor.renameProgram(data, "MANEWRY", " Rem ") == nil and program.id == "Rem")
	ShuntingEditor.addTask(program)
	assert(program.tasks[1].start == "08:00" and program.tasks[1].from == "")
	ShuntingEditor.setTaskField(program.tasks[1], "start", " 09:45 ")
	ShuntingEditor.setTaskField(program.tasks[1], "from", "Rem_It12")
	ShuntingEditor.setTaskField(program.tasks[1], "to", "Rem_It102")
	ShuntingEditor.addTask(program)
	assert(program.tasks[2].start == "09:45" and program.tasks[2].from == "Rem_It102", "from where the one before ends")
	ShuntingEditor.setCars(program.tasks[2], true)
	assert(program.tasks[2].cars == "o" and ShuntingEditor.isPassenger(program.tasks[2]))
	ShuntingEditor.setCars(program.tasks[2], false)
	assert(program.tasks[2].cars == nil)
	assert(ShuntingEditor.moveTask(program, 2, -1) and program.tasks[1].from == "Rem_It102" and not ShuntingEditor.moveTask(program, 1, -1))
	-- The number of the cars, all of them without one, and the coupling, which is the default.
	ShuntingEditor.setCount(program.tasks[1], " 3 ")
	assert(program.tasks[1].count == 3)
	ShuntingEditor.setCount(program.tasks[1], "0")
	assert(program.tasks[1].count == nil)
	ShuntingEditor.setCouple(program.tasks[1], false)
	assert(program.tasks[1].couple == false)
	ShuntingEditor.setCouple(program.tasks[1], true)
	assert(program.tasks[1].couple == nil)
	ShuntingEditor.removeProgram(data, "MANEWRY-2")
	ShuntingEditor.removeProgram(data, "Rem")
	assert(data.shunting == nil and not TimetableFile.encode(data):find("shunting"))
end)

T.test("a task is tied to a train and back: the track of the train is not given, and the locomotive of the train only after its arrival", function()
	local task = {start = "09:00", from = "A", to = "B"}
	ShuntingEditor.setTrainTask(task, true)
	assert(TimetableFile.isTrainTask(task) and task.start == nil and task.at == "arrival" and task.from == nil and task.to == "B")
	assert(ShuntingEditor.isTrainTrack(task, "from") and not ShuntingEditor.isTrainTrack(task, "to"))
	ShuntingEditor.setTaskField(task, "train", " R1 ")
	ShuntingEditor.setMinutes(task, "10")
	ShuntingEditor.setTrainLocomotiveLeaves(task, true)
	assert(task.train == "R1" and task.minutes == 10 and task.trainLocomotive == "leaves")
	ShuntingEditor.setAt(task, "departure")
	assert(task.from == "B" and task.to == nil and task.trainLocomotive == nil and ShuntingEditor.isTrainTrack(task, "to"))
	ShuntingEditor.setMinutes(task, "")
	assert(task.minutes == nil)
	ShuntingEditor.setTrainTask(task, false)
	assert(not TimetableFile.isTrainTask(task) and task.start == "08:00" and task.from == "B" and task.to == "" and task.at == nil)
	local data = file()
	data.timetables = {R1 = {}, ["12345"] = {}}
	local trains = ShuntingEditor.getTrains(data)
	assert(trains.R1 and trains["12345"])
end)

T.test("the problems of a task tied to a train: the train among the timetables, stopping at the station of the home track", function()
	local data = file()
	data.timetables = {R1 = {stations = {{name = "A"}, {name = "S", stopTime = 2}, {name = "B"}}}}
	local mapIndex = {shuntingSchematics = {H = "S", X = "S"}, getShuntingSchematicForTrack = function(self, trackID) return self.shuntingSchematics[trackID] end,
		getStationForTrack = function(_, trackID) return trackID == "H" and "S" or nil end}
	ShuntingEditor.addProgram(data, "SM42-550")
	local program = data.shunting[1]
	program.home, program.tasks = "H", {{train = "R1", at = "arrival", to = "X"}}
	assert(#ShuntingEditor.getProblems(data, program, mapIndex) == 0, ShuntingEditor.formatProblems(ShuntingEditor.getProblems(data, program, mapIndex)))
	program.tasks[1].train = "R2"
	assert(ShuntingEditor.formatProblems(ShuntingEditor.getProblems(data, program, mapIndex)):find("R2", 1, true))
	program.tasks[1].train = "R1"
	mapIndex.getStationForTrack = function() return "A" end
	assert(ShuntingEditor.formatProblems(ShuntingEditor.getProblems(data, program, mapIndex)):find("nie zatrzymuje się", 1, true))
end)

T.test("the locomotives of the trainsets and the tracks with shunting targets are suggested, and the problems of a program are its own", function()
	local data = file()
	assert(ShuntingEditor.getLocomotives(data)["SM42-550"])
	local mapIndex = {shuntingSchematics = {H = "S", A = "S", B = "S"}, getShuntingSchematicForTrack = function(self, trackID) return self.shuntingSchematics[trackID] end}
	local tracks = ShuntingEditor.getShuntingTracks(mapIndex)
	assert(tracks.H and tracks.A and tracks.B and not tracks.C)
	ShuntingEditor.addProgram(data, "SM42-550")
	ShuntingEditor.addProgram(data, "SM42-550")
	local first, second = data.shunting[1], data.shunting[2]
	first.home, second.home = "H", "H"
	first.tasks = {{start = "09:00", from = "A", to = "B"}}
	second.tasks = {{start = "09:00", from = "A", to = "C"}}
	assert(#ShuntingEditor.getProblems(data, first, mapIndex) == 0)
	local problems = ShuntingEditor.formatProblems(ShuntingEditor.getProblems(data, second, mapIndex))
	assert(problems:find("MANEWRY-2", 1, true) and problems:find("C", 1, true) and not problems:find("\n"), problems)
	local lines = ShuntingEditor.getLines(data, mapIndex)
	assert(lines[1].text == "MANEWRY | SM42-550 | H | 1" and not lines[1].color and lines[2].color, lines[1].text)
end)

T.test("the tab edits the program selected: its locomotive, its home track and its tasks", function()
	local previous = _Project
	local data = file()
	_Project = {index = function() end, timetables = data, getSchematics = function() return {} end, markTimetablesUnsaved = function() end}
	local UI = require("UI")
	local UITimetableEditor = require("UITimetableEditor")
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end} end
	local editor = UITimetableEditor(ui)
	editor:show()
	editor:showTab("shunting")
	ui.root:updateLayout()
	local tab = editor.shuntingTab
	assert(editor.tabs.shunting.visible and tab.form:find("empty"), "no programs")
	tab:addProgram()
	assert(tab.id == "MANEWRY" and data.shunting[1].locomotive == "SM42-550", "the only locomotive of the trainsets")
	local home = assert(tab.form:find("home")) --[[@as GuiTextInput]]
	ui.root:setFocus(home)
	ui.root:textinput("H")
	assert(data.shunting[1].home == "H")
	local add = assert(tab.form:find("addTask")) --[[@as GuiButton]]
	add:onClick()
	add:onClick()
	assert(#data.shunting[1].tasks == 2 and tab.form:find("tasks/2/from"))
	local cars = assert(tab.form:find("tasks/1/cars")) --[[@as GuiButton]]
	cars:onClick()
	assert(data.shunting[1].tasks[1].cars == "o" and cars.text == "osobowe")
	local count = assert(tab.form:find("tasks/1/count")) --[[@as GuiTextInput]]
	ui.root:setFocus(count)
	ui.root:textinput("2")
	assert(data.shunting[1].tasks[1].count == 2)
	local couple = assert(tab.form:find("tasks/1/couple")) --[[@as GuiCheckbox]]
	assert(couple.value == true)
	couple:onClick()
	assert(data.shunting[1].tasks[1].couple == false)
	-- The second task tied to a train: its number, and its second line; the track of the train is not given.
	local kind = assert(tab.form:find("tasks/2/kind")) --[[@as GuiButton]]
	kind:onClick()
	local tied = data.shunting[1].tasks[2]
	assert(tied.at == "arrival" and tab.form:find("tasks/2/train") and tab.form:find("tasks/2/at") and tab.form:find("tasks/2/trainLocomotive"))
	local fromLabel = assert(tab.form:find("tasks/2/from")) --[[@as GuiLabel]]
	assert(fromLabel.text == ShuntingEditor.TRAIN_TRACK_TEXT)
	local at = assert(tab.form:find("tasks/2/at")) --[[@as GuiButton]]
	at:onClick()
	assert(tied.at == "departure" and not tab.form:find("tasks/2/trainLocomotive") and tab.form:find("tasks/2/minutes"))
	local minutes = assert(tab.form:find("tasks/2/minutes")) --[[@as GuiTextInput]]
	ui.root:setFocus(minutes)
	ui.root:textinput("5")
	assert(tied.minutes == 5)
	local remove = assert(tab.form:find("tasks/2/b3")) --[[@as GuiButton]]
	remove:onClick()
	assert(#data.shunting[1].tasks == 1 and not tab.form:find("tasks/2/from"))
	assert(tab.problemsLabel and tab.problemsLabel.text:find("toru", 1, true), "no tracks given yet")
	assert(tab.table.list.rows:find("MANEWRY"), "the program in the table")
	-- A program is removed only once the user has confirmed it, and the next one is selected.
	tab:addProgram()
	assert(tab.id == "MANEWRY-2" and #data.shunting == 2)
	tab:select("MANEWRY")
	local dialogs = {}
	---@diagnostic disable-next-line: duplicate-set-field
	ui.showDialog = function(_, title, lines, choices) table.insert(dialogs, {title = title, lines = lines, choices = choices}) end
	tab:removeProgram()
	assert(#dialogs == 1 and dialogs[1].title == "Usuwanie programu manewrów" and dialogs[1].lines[1]:find("MANEWRY", 1, true))
	assert(#data.shunting == 2 and dialogs[1].choices[2].text == "Anuluj" and not dialogs[1].choices[2].action, "not removed before it is confirmed")
	dialogs[1].choices[1].action()
	assert(#data.shunting == 1 and tab.id == "MANEWRY-2" and not tab.table.list.rows:find("MANEWRY"))
	tab:removeProgram()
	dialogs[2].choices[1].action()
	assert(data.shunting == nil and tab.id == nil and tab.form:find("empty"), "none left")
	_Project = previous
end)

T.test("a task takes as many cars as fit, and in pieces; the tracks without a length in the editor are hinted", function()
	local task = {start = "09:00", from = "A", to = "B"}
	ShuntingEditor.setCount(task, " Z ")
	assert(task.count == TimetableFile.SHUNTING_FILL and ShuntingEditor.getCountText(task) == "z")
	ShuntingEditor.setCount(task, "")
	assert(task.count == nil and ShuntingEditor.getCountText(task) == "")
	ShuntingEditor.setPieces(task, true)
	assert(task.pieces == true)
	ShuntingEditor.setPieces(task, false)
	assert(task.pieces == nil)
	local program = {tasks = {task, {start = "09:30", from = "B", to = "A"}, {start = "09:40", from = "C", to = "A"}}}
	local hint = assert(ShuntingEditor.getLengthHint(program, {trackLengths = {C = 100}}))
	assert(hint:find("A, B", 1, true) and not hint:find("C", 1, true), hint)
	assert(ShuntingEditor.getLengthHint(program, {trackLengths = {A = 1, B = 1, C = 1}}) == nil)
	local UITrainPane = require("UITrainPane")
	local params = {[""] = "", ["5"] = " 5", ["z"] = " z", ["zk"] = " z k", ["12k"] = " 12 k", ["k"] = " w k", ["0"] = ""}
	for text, expected in pairs(params) do
		assert(UITrainPane.getShuntingCountParams(text) == expected, text .. ": " .. UITrainPane.getShuntingCountParams(text))
	end
end)

T.finish()
