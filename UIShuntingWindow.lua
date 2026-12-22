local NotificationColor = require("lua.core.Enums.NotificationColor")
local ShuntingProgramView = require("ShuntingProgramView")
local UITableWindow = require("UITableWindow")
local UITrainList = require("UITrainList")
local Table = require("gui.Table")
local Widgets = require("gui.Widgets")

---The window of the shunting programs of the server, during the session (see `ShuntingProgramView`): the table of the programs, each with its
---state and what it waits for, the table of the tasks of the one selected, as the server does them, and the buttons which resume it, skip its task,
---stop it, start it from the task selected, and load the programs of the file again, once it has been saved and copied to the simulator. The title
---of the tasks tells if the version shown still goes on until its task has finished, a new one waiting.
---@class UIShuntingWindow : UITableWindow
---@overload fun(ui: UI): UIShuntingWindow
local UIShuntingWindow = UITableWindow:derive("UIShuntingWindow")

---The height of the table of the programs, in units.
local PROGRAMS_HEIGHT = 10

---The buttons under the tables, from the left: their texts, widths in units, tips and what they do.
---@type {id: string, text: string, width: number, tip: string, action: fun(window: UIShuntingWindow)}[]
UIShuntingWindow.BUTTONS = {
	{id = "resume", text = "Wznów", width = 4, tip = "Wznów wstrzymany program od jego zadania.", action = function(window) window:sendProgramCommand("resume") end},
	{id = "skip", text = "Pomiń zadanie", width = 7, tip = "Pomiń zadanie wstrzymanego programu i przejdź do następnego.", action = function(window) window:sendProgramCommand("skip") end},
	{id = "stop", text = "Zatrzymaj", width = 5, tip = "Zatrzymaj program i jego trwające zadanie. Ustawione drogi zostają.", action = function(window) window:sendProgramCommand("stop") end},
	{id = "start", text = "Start od zaznaczonego", width = 10, tip = "Uruchom program od zaznaczonego zadania. Trwające zadanie zostanie przerwane, ustawione drogi zostają.", action = function(window) window:startFromTask() end},
	{id = "reload", text = "Wczytaj programy ponownie", width = 12, tip = "Zapisz rozkłady, skopiuj je do symulatora i wczytaj programy manewrów od nowa. Zmieniony program dokończy trwające zadanie, a dalej działa w nowej wersji.", action = function(window) window:reload() end},
}

---Constructs the window, hidden, in the layer of the windows of the tree of the interface of the given UI.
---@param ui UI UI which owns this window.
function UIShuntingWindow:new(ui)
	UITableWindow.new(self, ui, "mn", "Programy manewrów")
	local content = self.window.content
	self.programs = content:add(Table({left = 0, top = 0, right = 0, height = PROGRAMS_HEIGHT}, ShuntingProgramView.PROGRAM_COLUMNS,
		function() self:refresh() end), "programs")
	-- The title of the tasks tells if the version shown still goes on until its task has finished.
	self.tasksTitle = content:add(Widgets.Label({left = 0, top = PROGRAMS_HEIGHT, right = 0, height = 1}, "Zadania programu"), "tasksTitle")
	self.tasks = content:add(Table({left = 0, top = PROGRAMS_HEIGHT + 1, right = 0, bottom = 1}, ShuntingProgramView.TASK_COLUMNS), "tasks")
	local x = 0
	for i, definition in ipairs(UIShuntingWindow.BUTTONS) do
		local button = content:add(Widgets.Button({left = x, bottom = 0, width = definition.width, height = 1}, definition.text, function() definition.action(self) end), definition.id)
		button.tip = definition.tip
		x = x + definition.width
	end
end

---Returns the ID of the program selected, if any.
---@return string?
function UIShuntingWindow:getSelectedID()
	local item = self.programs.list:getSelectedItem()
	return item and item.value
end

---Builds the tables again if their lines have changed: the programs, the first one selected if none is, and the tasks of the one selected.
function UIShuntingWindow:refresh()
	local items = UITrainList.getItems(ShuntingProgramView.getProgramLines())
	self.programs:updateItems(items)
	if not self:getSelectedID() and items[1] then
		self.programs.list:select(items[1].id)
	end
	local id = self:getSelectedID()
	local program = id and _Obj.shuntingPrograms[id] or nil
	self.tasksTitle.text = ShuntingProgramView.getTasksTitle(program)
	self.tasksTitle.color = ShuntingProgramView.getVersionText(program and program.status) and ShuntingProgramView.COLORS.PENDING or nil
	self.tasks:updateItems(UITrainList.getItems(ShuntingProgramView.getTaskLines(program)))
end

---Sends the given command for the program selected, see `ShuntingProgramView.getCommand()`, or tells the user to select one.
---@param action "resume"|"skip"|"stop" What to do.
function UIShuntingWindow:sendProgramCommand(action)
	local id = self:getSelectedID()
	if not id then
		_Notifications:post("Zaznacz program manewrów.", NotificationColor.ORANGE)
		return
	end
	_Com:sendCommand(ShuntingProgramView.getCommand(id, action))
end

---Starts the program selected from the task selected, or tells the user to select them.
function UIShuntingWindow:startFromTask()
	local id = self:getSelectedID()
	local item = self.tasks.list:getSelectedItem()
	local task = item and tonumber(item.value)
	if not id or not task then
		_Notifications:post("Zaznacz program manewrów i zadanie, od którego ma ruszyć.", NotificationColor.ORANGE)
		return
	end
	_Com:sendCommand(ShuntingProgramView.getCommand(id, "start", task))
end

---Saves the timetables of the project, copies them to the simulator (see `Project:exportTimetables()`), and tells the server to load
---the shunting programs again (`mnr`).
function UIShuntingWindow:reload()
	if _Project then
		_Project:saveTimetables()
		_Project:exportTimetables()
	end
	_Com:sendCommand("mnr")
end

return UIShuntingWindow
