local Class = require("lua.core.class")
local NotificationColor = require("lua.core.Enums.NotificationColor")
local ShuntingProgramView = require("ShuntingProgramView")
local UITrainList = require("UITrainList")
local Window = require("gui.Window")
local Table = require("gui.Table")
local Widgets = require("gui.Widgets")

---The window of the shunting programs of the server, during the session (see `ShuntingProgramView`): the table of the programs, each with its
---state and what it waits for, the table of the tasks of the one selected, as the server does them, and the buttons which resume it, skip its task,
---stop it, start it from the task selected, and load the programs of the file again, once it has been saved and copied to the simulator. The title
---of the tasks tells if the version shown still goes on until its task has finished, a new one waiting.
---@class UIShuntingWindow : Class
---@overload fun(ui: UI): UIShuntingWindow
local UIShuntingWindow = Class:derive("UIShuntingWindow")

---How often the window is refreshed while it is shown, in seconds.
local REFRESH_TIME = 1
---The size of the window, in tiles, and the height of the table of the programs.
local WIDTH, HEIGHT, PROGRAMS_HEIGHT = 64, 30, 10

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
	self.ui = ui
	self.window = ui.root.windows:add(Window("Programy manewrów", WIDTH, HEIGHT), "mn")
	self.window.visible = false
	local content = self.window.content
	self.programs = content:add(Table({left = 0, top = 0, right = 0, height = PROGRAMS_HEIGHT}, UIShuntingWindow.getColumns(ShuntingProgramView.PROGRAM_COLUMNS),
		function() self:refresh() end), "programs")
	-- The title of the tasks tells if the version shown still goes on until its task has finished.
	self.tasksTitle = content:add(Widgets.Label({left = 0, top = PROGRAMS_HEIGHT, right = 0, height = 1}, "Zadania programu"), "tasksTitle")
	self.tasks = content:add(Table({left = 0, top = PROGRAMS_HEIGHT + 1, right = 0, bottom = 1}, UIShuntingWindow.getColumns(ShuntingProgramView.TASK_COLUMNS)), "tasks")
	local x = 0
	for i, definition in ipairs(UIShuntingWindow.BUTTONS) do
		local button = content:add(Widgets.Button({left = x, bottom = 0, width = definition.width, height = 1}, definition.text, function() definition.action(self) end), definition.id)
		button.tip = definition.tip
		x = x + definition.width
	end
	---The lines of the tables shown, joined, to tell whether they have to be built again.
	---@type string?
	self.shownPrograms = nil
	---@type string?
	self.shownTasks = nil
	---The time since the tables have been refreshed last, in seconds.
	self.time = 0
end

---Returns the columns of a table of the given ones.
---@param columns UITrainListColumn[] The columns.
---@return {title: string, width: integer?}[]
function UIShuntingWindow.getColumns(columns)
	local result = {}
	for i, column in ipairs(columns) do
		result[i] = {title = column.title, width = column.width}
	end
	return result
end

---Shows this window on top, with the programs as they are now.
function UIShuntingWindow:show()
	self.window:show()
	self.shownPrograms, self.shownTasks = nil, nil
	self:refresh()
end

---Hides this window.
function UIShuntingWindow:hide()
	self.window:hide()
end

---Returns whether this window is shown.
---@return boolean
function UIShuntingWindow:isShown()
	return self.window.visible
end

---Returns the ID of the program selected, if any.
---@return string?
function UIShuntingWindow:getSelectedID()
	local item = self.programs.list:getSelectedItem()
	return item and item.value
end

---Returns the joined text of the given lines, to tell whether a table has to be built again.
---@param lines UITrainListLine[] The lines.
---@return string
local function join(lines)
	local texts = {}
	for i, line in ipairs(lines) do
		texts[i] = line.text .. "|" .. (line.color and table.concat(line.color, ",") or "")
	end
	return table.concat(texts, "\n")
end

---Builds the tables again if their lines have changed: the programs, the first one selected if none is, and the tasks of the one selected.
function UIShuntingWindow:refresh()
	local lines = ShuntingProgramView.getProgramLines()
	local joined = join(lines)
	if joined ~= self.shownPrograms then
		self.shownPrograms = joined
		self.programs:setItems(UITrainList.getItems(lines))
	end
	if not self:getSelectedID() and lines[1] then
		self.programs.list:select(UITrainList.getItems(lines)[1].id)
	end
	local id = self:getSelectedID()
	local program = id and _Obj.shuntingPrograms[id] or nil
	self.tasksTitle.text = ShuntingProgramView.getTasksTitle(program)
	self.tasksTitle.color = ShuntingProgramView.getVersionText(program and program.status) and ShuntingProgramView.COLORS.PENDING or nil
	local taskLines = ShuntingProgramView.getTaskLines(program)
	local joinedTasks = (id or "") .. "\n" .. join(taskLines)
	if joinedTasks ~= self.shownTasks then
		self.shownTasks = joinedTasks
		self.tasks:setItems(UITrainList.getItems(taskLines))
	end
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

---Refreshes the tables every `REFRESH_TIME` seconds while the window is shown.
---@param dt number Time delta in seconds.
function UIShuntingWindow:update(dt)
	if not self:isShown() then
		return
	end
	self.time = self.time + dt
	if self.time >= REFRESH_TIME then
		self.time = 0
		self:refresh()
	end
end

return UIShuntingWindow
