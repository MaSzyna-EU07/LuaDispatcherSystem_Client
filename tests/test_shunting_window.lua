-- The window of the shunting programs of the server (`UIShuntingWindow`, `ShuntingProgramView`): the programs with their states, the tasks
-- of the one selected, and the commands of its buttons.
local T = dofile("tests/helper.lua")
local Time = require("lua.core.Time")
local ShuntingProgramState = require("lua.core.Enums.ShuntingProgramState")
local ShuntingWaitReason = require("lua.core.Enums.ShuntingWaitReason")

T.test("the window shows the programs, the tasks of the one selected, and its buttons send the commands of the program and the task selected", function()
	local sent = {}
	local previousCom, previousProject = _Com, _Project
	_Com = {sendCommand = function(_, command) table.insert(sent, command) return true end}
	local saved = {}
	_Project = {saveTimetables = function() table.insert(saved, "save") end, exportTimetables = function() table.insert(saved, "export") end}
	_Obj = require("Objects")()
	_Obj:setShuntingProgramData("Rem 1", {id = "Rem 1", locomotive = "SM42-550", home = "H", tasks = {{start = "09:00", from = "A", to = "B"}, {start = "09:30", from = "B", to = "C", cars = "o", couple = false}}})
	_Obj:setShuntingProgramStatus("Rem 1", {locomotive = "SM42-550", state = ShuntingProgramState.RUNNING, index = 2, count = 2, reason = ShuntingWaitReason.MOVE, by = "C", since = Time.hm(9, 31), pending = true})
	_Obj:setShuntingProgramData("P2", {id = "P2", locomotive = "SM31", home = "H2", tasks = {}})
	local UI = require("UI")
	local UIShuntingWindow = require("UIShuntingWindow")
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end} end
	local window = UIShuntingWindow(ui)
	window:show()
	ui.root:updateLayout()
	assert(window:isShown() and window:getSelectedID() == "Rem 1", "the first one selected")
	local programs = window.programs.list.items
	assert(#programs == 2 and programs[1].cells[3] == "w trakcie" and programs[1].cells[6]:find("^jedzie na tor C; nowa wersja") and programs[1].cells[5] == "09:31", programs[1].text)
	-- The version shown still goes on until its task has finished.
	assert(window.tasksTitle.text:find("trwa stara wersja, nowa zostanie wczytana po zakończeniu zadania 2", 1, true) and window.tasksTitle.color, window.tasksTitle.text)
	local tasks = window.tasks.list.items
	assert(#tasks == 2 and tasks[2].cells[5] == "wszystkie, wagony pasażerskie, bez sprzęgania", tasks[2].text)
	assert(require("ShuntingProgramView").getCarsText({count = "fill", pieces = true}) == "do zapełnienia toru, kawałkami")
	window:sendProgramCommand("resume")
	window:startFromTask()
	assert(#sent == 1 and sent[1] == "mnpp w Rem 1" and T.notifications[#T.notifications]:find("zadanie", 1, true), "no task selected")
	window.tasks.list:select(tasks[1].id)
	window:startFromTask()
	assert(sent[2] == "mnpg 1 Rem 1", sent[2])
	local stop = assert(window.window.content:find("stop")) --[[@as GuiButton]]
	stop:onClick()
	assert(sent[3] == "mnpp x Rem 1")
	window:reload()
	assert(sent[4] == "mnr" and table.concat(saved, ",") == "save,export")
	-- The program removed: the other one selected, with no tasks.
	_Obj:setShuntingProgramData("Rem 1", nil)
	window:refresh()
	assert(window:getSelectedID() == "P2" and #window.tasks.list.items == 0 and window.tasksTitle.text == "Zadania programu P2" and not window.tasksTitle.color)
	_Com, _Project = previousCom, previousProject
end)

T.finish()
