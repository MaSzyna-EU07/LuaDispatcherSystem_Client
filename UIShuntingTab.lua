local Class = require("lua.core.class")
local ShuntingEditor = require("ShuntingEditor")
local TimetableEditor = require("TimetableEditor")
local Element = require("gui.Element")
local Widgets = require("gui.Widgets")
local Table = require("gui.Table")
local TextInput = require("gui.TextInput")
local ScrollBox = require("gui.ScrollBox")
local Checkbox = require("gui.Checkbox")
local TimetableFile = require("lua.core.TimetableFile")

---The tab "Manewry" of the editor of the timetables (see `UITimetableEditor`): the table of the shunting programs on the left, and the form of
---the one selected on the right: its ID, its locomotive (by its name in the scenery, the vehicles of the trainsets of no circulation suggested),
---its home track and its tasks, one after another, at a time or tied to a train, with the tracks with shunting targets suggested, the number
---of the cars taken, whether they are coupled on the target track and may be taken in pieces, what is wrong with it, and which of its tracks
---have no length in the editor.
---See `ShuntingEditor` for what it does with the file.
---@class UIShuntingTab : Class
---@overload fun(editor: UITimetableEditor, container: GuiElement): UIShuntingTab
local UIShuntingTab = Class:derive("UIShuntingTab")

---The width of the table of the programs, in units, as the one of the timetables (see `UITimetableEditor`).
local LIST_WIDTH = 28
---The rows of the form: the ID and the locomotive, the home track, the titles of the tasks, their first row, the button adding one, and the problems.
local ID_Y, HOME_Y, TITLES_Y, TASKS_Y, ADD_Y, PROBLEMS_Y = 0, 1, 3, 4, 29, 30
---The color of the problems, and of the hint about the lengths of the tracks.
local PROBLEM_COLOR = {1, 0.4, 0.4}
local HINT_COLOR = {0.6, 0.6, 0.6}

---Creates the tab in the given container.
---@param editor UITimetableEditor The editor.
---@param container GuiElement The container of the tab.
function UIShuntingTab:new(editor, container)
	self.editor = editor
	self.container = container
	local add = container:add(Widgets.Button({left = 0, top = 0, width = 4, height = 1}, "Nowy", function() self:addProgram() end), "add")
	add.tip = "Dodaj nowy program manewrów."
	local remove = container:add(Widgets.Button({left = 4, top = 0, width = 4, height = 1}, "Usuń", function() self:removeProgram() end), "remove")
	remove.tip = "Usuń zaznaczony program manewrów."
	container:add(Widgets.Label({left = 9, top = 0, width = LIST_WIDTH - 9, height = 1}, "Lokomotywa przestawia wagony."))
	local columns = {}
	for i, column in ipairs(ShuntingEditor.PROGRAM_COLUMNS) do
		columns[i] = {title = column.title, width = column.width}
	end
	self.table = container:add(Table({left = 0, top = 1, width = LIST_WIDTH, bottom = 0}, columns, function(item) self:select(item and item.id) end), "list")
	self.form = container:add(Element({left = LIST_WIDTH, top = 0, right = 0, bottom = 0}), "form")
	self.form.transparent = true
	---The ID of the program selected, or `nil` if there is none.
	---@type string?
	self.id = nil
	---The container of the tasks and the label of the problems, once the form has been built.
	---@type GuiScrollBox?
	self.taskBox = nil
	---@type GuiLabel?
	self.problemsLabel = nil
	---The label of the hint about the tracks without a length in the editor, see `ShuntingEditor.getLengthHint()`.
	---@type GuiLabel?
	self.hintLabel = nil
	---The left edge of each column of the tasks, and of their buttons after them.
	---@type number[]
	self.columnX = {}
end

---Returns the data of the file of the timetables of the project.
---@return table
function UIShuntingTab:getFile()
	return self.editor:getFile()
end

---Returns the program selected, if any.
---@return table?
function UIShuntingTab:getProgram()
	return (ShuntingEditor.findProgram(self:getFile(), self.id))
end

---Shows the tab with the programs as they are now, the first one selected if none is.
function UIShuntingTab:show()
	if not self:getProgram() then
		local first = _Utils.asTable(self:getFile().shunting)[1]
		self.id = first and tostring(first.id) or nil
	end
	self:refreshList()
	self:buildForm()
end

---Shows what follows from a change of the file: the table and the problems. The fields are not built again, so that the one edited keeps the focus.
function UIShuntingTab:refresh()
	self:refreshList()
	self:refreshProblems()
end

---Builds the table of the programs again if its lines have changed, with the one selected marked.
function UIShuntingTab:refreshList()
	local lines = ShuntingEditor.getLines(self:getFile(), _MapIndex)
	local items = {}
	for i, line in ipairs(lines) do
		items[i] = {id = line.id, text = line.text, cells = line.cells, color = line.color}
	end
	self.table:updateItems(items)
	self.table.list.selected = self.id
end

---Shows the problems of the program selected.
function UIShuntingTab:refreshProblems()
	local program = self:getProgram()
	if program and self.problemsLabel then
		self.problemsLabel:setText(ShuntingEditor.formatProblems(ShuntingEditor.getProblems(self:getFile(), program, _MapIndex)))
	end
	if program and self.hintLabel then
		self.hintLabel:setText(ShuntingEditor.getLengthHint(program, _MapIndex) or "")
	end
end

---Selects the given program, and shows its form.
---@param id string? The ID of the program, or `nil` for none.
function UIShuntingTab:select(id)
	self.editor.ui:unfocus()
	self.id = id
	self.table.list.selected = id
	self:buildForm()
end

---Adds a field of the form, which changes the data as it is typed in.
---@param parent GuiElement The element it is added to.
---@param layout table The layout.
---@param text string The text.
---@param name string The name of the field.
---@param onChange fun(text: string) Takes the text typed in.
---@param suggestions (fun(): table<string, true>)? Returns the values suggested.
---@return GuiTextInput
function UIShuntingTab:addField(parent, layout, text, name, onChange, suggestions)
	local field = parent:add(TextInput(layout, text, function(changed)
		onChange(changed)
		self.editor:onChanged()
	end), name)
	if suggestions then
		field.suggest = function(typed) return TimetableEditor.findStations(suggestions(), typed) end
	end
	return field
end

---Builds the form of the program selected again.
function UIShuntingTab:buildForm()
	self.form:clear()
	self.taskBox, self.problemsLabel, self.hintLabel = nil, nil, nil
	local program = self:getProgram()
	if not program then
		self.form:add(Widgets.Label({left = 1, top = ID_Y, right = 1, height = 1}, "Brak programów manewrów. Dodaj nowy przyciskiem „Nowy”."), "empty")
		return
	end
	local form = self.form
	form:add(Widgets.Label({left = 0, top = ID_Y, width = 2, height = 1}, "ID"))
	local id = form:add(TextInput({left = 2, top = ID_Y, width = 8, height = 1}, tostring(program.id), nil, function(text) self:rename(text) end), "id")
	id.tip = "ID programu. Zmianę zatwierdza Enter albo wyjście z pola."
	id.submitOnBlur = true
	form:add(Widgets.Label({left = 11, top = ID_Y, width = 5, height = 1}, "Lokomotywa"))
	local locomotive = self:addField(form, {left = 16, top = ID_Y, width = 12, height = 1}, tostring(program.locomotive or ""), "locomotive", function(text)
		program.locomotive = _Utils.strTrim(text)
	end, function() return ShuntingEditor.getLocomotives(self:getFile()) end)
	locomotive.filter = function(char) return not char:find("%s") end
	locomotive.tip = "Nazwa pojazdu lokomotywy w scenerii, np. SM42-550.\nPodpowiadane są pojazdy składów z zakładki „Składy”."
	form:add(Widgets.Label({left = 0, top = HOME_Y, width = 5, height = 1}, "Tor domowy"))
	local home = self:addField(form, {left = 5, top = HOME_Y, width = 10, height = 1}, tostring(program.home or ""), "home", function(text)
		program.home = _Utils.strTrim(text)
	end, function() return ShuntingEditor.getShuntingTracks(_MapIndex) end)
	home.tip = "Tor, na którym lokomotywa czeka i na który wraca po każdym zadaniu.\nProgram zaczyna się, gdy lokomotywa na nim stoi."
	-- The tasks: the titles, and the rows.
	local titles = form:add(Element({left = 0, top = TITLES_Y, right = 0, height = 1}), "titles")
	titles.childMargin, titles.transparent = 0, true
	local x = 0
	self.columnX = {}
	for i, column in ipairs(ShuntingEditor.TASK_COLUMNS) do
		self.columnX[i] = x
		local title = titles:add(Widgets.Panel({left = x, top = 0, bottom = 0, width = column.width}, "header"))
		title:add(Widgets.Label({}, column.title))
		title.tip = column.tip
		x = x + column.width
	end
	self.columnX[#ShuntingEditor.TASK_COLUMNS + 1] = x
	self.taskBox = form:add(ScrollBox({left = 0, top = TASKS_Y, right = 0, height = ADD_Y - TASKS_Y}), "tasks")
	self.taskBox.childMargin = 0
	local add = form:add(Widgets.Button({left = 0, top = ADD_Y, width = 6, height = 1}, "Dodaj zadanie", function()
		ShuntingEditor.addTask(program)
		self:buildTasks()
		self.editor:onChanged()
	end), "addTask")
	add.tip = "Dodaj nowe zadanie na koniec listy."
	self.problemsLabel = form:add(Widgets.Label({left = 0, top = PROBLEMS_Y, right = 0, bottom = 2}), "problems")
	self.problemsLabel.color = PROBLEM_COLOR
	self.hintLabel = form:add(Widgets.Label({left = 0, bottom = 0, right = 0, height = 2}), "lengthHint")
	self.hintLabel.color = HINT_COLOR
	self:buildTasks()
	self:refreshProblems()
end

---Builds the rows of the tasks of the program selected again, keeping them scrolled. A task tied to a train has a second line: after
---the arrival of the train or before its departure, the minutes, and after the arrival, whether its locomotive stays or leaves.
function UIShuntingTab:buildTasks()
	local program = self:getProgram()
	local box = self.taskBox
	if not program or not box then
		return
	end
	local scroll = box.scroll
	box:clear()
	local tracks = function() return ShuntingEditor.getShuntingTracks(_MapIndex) end
	local columns = ShuntingEditor.TASK_COLUMNS
	local x = self.columnX
	local top = 0
	for i, task in ipairs(_Utils.asTable(program.tasks)) do
		local tied = TimetableFile.isTrainTask(task)
		local row = box:add(Element({left = 0, top = top, right = 0, height = tied and 2 or 1}), tostring(i))
		row.childMargin, row.transparent = 0, true
		top = top + (tied and 2 or 1)
		local kind = row:add(Widgets.Button({left = x[1], top = 0, width = columns[1].width, height = 1}, tied and "pociągu" or "godziny", function()
			ShuntingEditor.setTrainTask(task, not TimetableFile.isTrainTask(task))
			self:buildTasks()
			self.editor:onChanged()
		end), "kind")
		kind.tip = columns[1].tip
		if tied then
			local train = self:addField(row, {left = x[2], top = 0, width = columns[2].width, height = 1}, tostring(task.train or ""), "train", function(text)
				ShuntingEditor.setTaskField(task, "train", text)
			end, function() return ShuntingEditor.getTrains(self:getFile()) end)
			train.filter = function(char) return not char:find("%s") end
			train.tip = "Numer pociągu z zakładki „Rozkłady”, który zatrzymuje się na stacji toru domowego."
		else
			local start = self:addField(row, {left = x[2], top = 0, width = columns[2].width, height = 1}, tostring(task.start or ""), "start", function(text)
				ShuntingEditor.setTaskField(task, "start", text)
			end)
			start.maxLength = 8
		end
		for k, field in ipairs({"from", "to"}) do
			local layout = {left = x[2 + k], top = 0, width = columns[2 + k].width, height = 1}
			if ShuntingEditor.isTrainTrack(task, field) then
				local label = row:add(Widgets.Label(layout, ShuntingEditor.TRAIN_TRACK_TEXT), field)
				label.tip = "Tor, na którym stoi pociąg, brany z jego jazdy."
			else
				self:addField(row, layout, tostring(task[field] or ""), field, function(text)
					ShuntingEditor.setTaskField(task, field, text)
				end, tracks)
			end
		end
		local cars
		cars = row:add(Widgets.Button({left = x[5], top = 0, width = columns[5].width, height = 1}, ShuntingEditor.isPassenger(task) and "osobowe" or "towarowe", function()
			ShuntingEditor.setCars(task, not ShuntingEditor.isPassenger(task))
			cars.text = ShuntingEditor.isPassenger(task) and "osobowe" or "towarowe"
			self.editor:onChanged()
		end), "cars")
		cars.tip = "Zmień rodzaj wagonów."
		local count = self:addField(row, {left = x[6], top = 0, width = columns[6].width, height = 1}, ShuntingEditor.getCountText(task), "count", function(text)
			ShuntingEditor.setCount(task, text)
		end)
		count.filter = function(char) return char:find("[%dzZ]") ~= nil end
		count.maxLength = 3
		count.placeholder = "wszystkie"
		count.tip = columns[6].tip
		local couple = row:add(Checkbox({left = x[7] + 1, top = 0, width = 1, height = 1}, "", task.couple ~= false, function(value)
			ShuntingEditor.setCouple(task, value)
			self.editor:onChanged()
		end), "couple")
		couple.tip = columns[7].tip
		local pieces = row:add(Checkbox({left = x[8] + 1, top = 0, width = 1, height = 1}, "", task.pieces == true, function(value)
			ShuntingEditor.setPieces(task, value)
			self.editor:onChanged()
		end), "pieces")
		pieces.tip = columns[8].tip
		local buttons = {
			{"move_up", "^", "Przesuń zadanie w górę.", function() return ShuntingEditor.moveTask(program, i, -1) end},
			{"move_down", "v", "Przesuń zadanie w dół.", function() return ShuntingEditor.moveTask(program, i, 1) end},
			{"remove", "x", "Usuń zadanie.", function() table.remove(program.tasks, i) return true end},
		}
		for j, definition in ipairs(buttons) do
			local button = row:add(Widgets.Button({left = x[#columns + 1] + j - 1, top = 0, width = 1, height = 1}, "", function()
				if definition[4]() then
					self:buildTasks()
					self.editor:onChanged()
				end
			end, definition[1]), "b" .. j)
			button.fallbackText, button.tip = definition[2], definition[3]
		end
		if tied then
			self:buildTrainLine(row, task)
		end
	end
	box.scroll = scroll
end

---Adds the second line of the given task tied to a train to its row, see `:buildTasks()`.
---@param row GuiElement The row.
---@param task table The task.
function UIShuntingTab:buildTrainLine(row, task)
	local x = self.columnX[2]
	local at
	at = row:add(Widgets.Button({left = x, top = 1, width = 7, height = 1}, ShuntingEditor.AT_TEXTS[task.at] or "?", function()
		ShuntingEditor.setAt(task, task.at == "arrival" and "departure" or "arrival")
		self:buildTasks()
		self.editor:onChanged()
	end), "at")
	at.tip = "Po przyjeździe: wagony z toru pociągu, N minut po wjeździe na tor.\nPrzed odjazdem: wagony do składu pociągu, od N minut przed planowym odjazdem, gdy pociąg już stoi;\npociąg czeka z odjazdem na koniec manewrów.\nKilka zadań po przyjeździe tego samego pociągu zabiera kolejne wagony z jego toru, np. po tyle, ile w „Ile”,\ntakże te, które zostały na torze po odjeździe jego lokomotywy."
	local minutes = self:addField(row, {left = x + 7, top = 1, width = 3, height = 1}, task.minutes and tostring(task.minutes) or "", "minutes", function(text)
		ShuntingEditor.setMinutes(task, text)
	end)
	minutes.filter = function(char) return char:find("%d") ~= nil end
	minutes.maxLength = 3
	minutes.placeholder = "0"
	minutes.tip = "Ile minut po przyjeździe albo przed odjazdem."
	row:add(Widgets.Label({left = x + 10, top = 1, width = 2, height = 1}, "min"))
	if task.at == "arrival" then
		local leaves = task.trainLocomotive == "leaves"
		local locomotive
		locomotive = row:add(Widgets.Button({left = x + 12, top = 1, width = 9, height = 1}, ShuntingEditor.TRAIN_LOCOMOTIVE_TEXTS[leaves and "leaves" or "stays"], function()
			ShuntingEditor.setTrainLocomotiveLeaves(task, task.trainLocomotive ~= "leaves")
			locomotive.text = ShuntingEditor.TRAIN_LOCOMOTIVE_TEXTS[task.trainLocomotive == "leaves" and "leaves" or "stays"]
			self.editor:onChanged()
		end), "trainLocomotive")
		locomotive.tip = "Zostaje: lokomotywa manewrowa podjeżdża od drugiego końca składu i zabiera wszystko poza lokomotywą pociągu.\nOdjeżdża: zadanie czeka, aż lokomotywa odłączy się od składu i odjedzie, a na torze zostaną same wagony."
	end
end

---Gives the program selected the given ID, when Enter is pressed in its field, or tells why it cannot be done.
---@param text string The ID entered.
function UIShuntingTab:rename(text)
	local id = assert(self.id)
	local problem = ShuntingEditor.renameProgram(self:getFile(), id, text)
	if problem then
		_Notifications:post(problem, NotificationColor.RED)
		local field = self.form:find("id") --[[@as GuiTextInput?]]
		if field then
			field:setText(id)
		end
		return
	end
	self.id = _Utils.strTrim(text)
	self.editor:onChanged()
end

---Adds a new program, with the locomotive of the trainsets of no circulation if there is only one, and selects it.
function UIShuntingTab:addProgram()
	local locomotives = _Utils.tableGetSortedKeys(ShuntingEditor.getLocomotives(self:getFile()))
	self.id = ShuntingEditor.addProgram(self:getFile(), #locomotives == 1 and locomotives[1] or nil)
	self.editor:onChanged()
	self:buildForm()
end

---Removes the program selected, after asking, and selects the next one.
function UIShuntingTab:removeProgram()
	local id = self.id
	if not id then
		return
	end
	self.editor.ui:showDialog("Usuwanie programu manewrów", {string.format("Usunąć program manewrów %s?", id), "Jego zadania zostaną usunięte razem z nim."}, {
		{text = "Usuń", action = function()
			local file = self:getFile()
			local _, index = ShuntingEditor.findProgram(file, id)
			ShuntingEditor.removeProgram(file, id)
			local programs = _Utils.asTable(file.shunting)
			local next = programs[math.min(index or 1, #programs)]
			self.id = next and tostring(next.id) or nil
			self.editor:onChanged()
			self:show()
		end},
		{text = "Anuluj"},
	})
end

return UIShuntingTab
