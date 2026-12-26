local Class = require("lua.core.class")
local Message = require("lua.core.Message")
local Trainset = require("lua.core.Trainset")
local VehicleCatalog = require("lua.core.VehicleCatalog")
local TimetableFile = require("lua.core.TimetableFile")
local TrainsetEditor = require("TrainsetEditor")
local VehiclePictures = require("VehiclePictures")
local EditorForm = require("EditorForm")
local PictureStrip = require("gui.PictureStrip")
local Widgets = require("gui.Widgets")
local Window = require("gui.Window")
local Table = require("gui.Table")
local TextInput = require("gui.TextInput")
local Checkbox = require("gui.Checkbox")

---The window of the editor of a trainset (see `TrainsetEditor`), opened from the tabs "Obiegi" and "Składy" of the editor of the timetables, in whose
---place it is shown: the pictures and the table of the vehicles from the front of the trainset, of which several can be selected, the buttons which change them,
---the fields of the ones selected with their group of cars, and what is wrong with the trainset. Each change is written at once, and can be undone until the window
---is closed. The vehicles are put in from the clipboard, where the starter of the simulator copies its trains.
---
---The keys, while the table has the focus, which it has when nothing else does: Delete, Ctrl+Up and Ctrl+Down move, Ctrl+C, Ctrl+X, Ctrl+V, Ctrl+D
---duplicates, and Ctrl+Z; Enter goes to the name.
---@class UITrainsetEditor : Class
---@overload fun(editor: UITimetableEditor): UITrainsetEditor
local UITrainsetEditor = Class:derive("UITrainsetEditor")

---The size of the window, in units, with its title bar.
local WIDTH, HEIGHT = 64, 37
---The rows of the window: the buttons, the table, how long and heavy the trainset is, the fields of the vehicles selected, and the problems.
local BUTTONS_Y, TABLE_Y, MEASURE_Y, FIELDS_Y, GROUP_Y, COUPLING_Y, PARTS_Y, PROBLEMS_Y = 0, 1, 24, 25, 26, 27, 28, 30
---The height of the strip of the pictures of the vehicles, over the table, which is lower then.
local STRIP_HEIGHT = 2
---The width of a vehicle without a picture, for each meter of its length, as the pictures have it, and of one whose length is not known.
local PIXELS_PER_METER, UNKNOWN_WIDTH = 5.8, 80
---Where the length and the mass of the vehicles selected begin.
local SELECTED_X = 32
---Where the buttons of the groups of cars begin, the widths of the first and the last one, the most a button of a group has, where the name
---of the group begins, and the width of the button which removes it.
local GROUP_X, NO_GROUP_WIDTH, NEW_GROUP_WIDTH, GROUP_WIDTH, GROUP_NAME_X, REMOVE_GROUP_WIDTH = 5, 5, 6, 8, 43, 6
---How many parts of a coupling are in a row, and the width of each one.
local PARTS_IN_ROW, PART_WIDTH = 9, 7
---The buttons of the drivers.
---@type {driver: "headdriver"|"reardriver"|"nobody", text: string, tip: string}[]
local DRIVERS = {
	{driver = "nobody", text = "Brak", tip = "Pojazd bez maszynisty."},
	{driver = "headdriver", text = "Przód", tip = "Maszynista w przedniej kabinie pojazdu.\nPrzód jest liczony od pojazdu, więc w obróconym pojeździe jest z tyłu składu."},
	{driver = "reardriver", text = "Tył", tip = "Maszynista w tylnej kabinie pojazdu.\nTył jest liczony od pojazdu, więc w obróconym pojeździe jest z przodu składu."},
}

---The tip of the field of the additional settings: what the simulator takes there.
local PARAMETERS_TIP = [[
Ustawienia dodatkowe zaznaczonych pojazdów, zapisywane po kropce sprzęgu. Kilka oddziela się kropkami, np. BP.WH12.
B... - hamulec:
    G, P, R albo M - nastawa,
    T - próżny, H - ładowny I, F - ładowny II,
    0 - wyłączony, 1 - wyłączony z szansą 10%,
    E - opróżniony, Q - opróżniony razem ze zbiornikami powietrza, X - losowo zużyty.
W... - koła:
    F i liczba - płaskie miejsce [mm],
    R i liczba - płaskie miejsce losowane w zakresie od 0 mm do tej wielkości,
    P i liczba - szansa na płaskie miejsce w %,
    H i liczba - szansa na wężykowanie w %.
L i liczba - największy ładunek
TA - zimny silnik spalinowy
H - pojazd przygotowany do jazdy ciągnionej (tylko nowsze wersje symulatora)]]

---Constructs the window, hidden, in the layer of the windows of the tree of the interface.
---@param editor UITimetableEditor The editor of the timetables.
function UITrainsetEditor:new(editor)
	self.editor = editor
	self.window = editor.ui.root.windows:add(Window("Edytor składu", WIDTH, HEIGHT), "trainset")
	self.window.visible = false
	self.window.closeAction = function() self:onClosed() end
	---The trainset edited, while the window is shown.
	---@type TrainsetEditor?
	self.edited = nil
	---The circulation selected in the tab "Obiegi" when the window was shown, whose ID may be changed here.
	---@type table?
	self.tabCirculation = nil
	---The IDs of the rows of the vehicles, which follow them when they are moved, and the last one given.
	---@type table<TrainsetVehicle, string>
	self.rowIDs = {}
	self.lastRowID = 0
	local content = self.window.content
	self:buildButtons()
	---The pictures of the vehicles read from the folder of the simulator.
	self.pictures = VehiclePictures()
	self.table = content:add(Table({left = 0, top = TABLE_Y, right = 0, height = MEASURE_Y - TABLE_Y}, TrainsetEditor.COLUMNS, function() self:refreshFields() end,
		function() self.editor.ui.root:setFocus(self.nameInput) end), "list")
	self.table.list.multiple = true
	self.strip = content:add(PictureStrip({left = 0, top = TABLE_Y, right = 0, height = STRIP_HEIGHT}, self.table.list), "pictures")
	local onKeyPressed = self.table.list.onKeyPressed
	self.table.list.onKeyPressed = function(list, key, modifiers)
		return self:onListKey(key, modifiers or {}) or onKeyPressed(list, key, modifiers)
	end
	self.measureLabel = content:add(Widgets.Label({left = 0, top = MEASURE_Y, width = SELECTED_X, height = 1}), "measure")
	self.selectedLabel = content:add(Widgets.Label({left = SELECTED_X, top = MEASURE_Y, right = 0, height = 1}), "measureSelected")
	self:buildFields()
	self.problemsLabel = content:add(Widgets.Label({left = 0, top = PROBLEMS_Y, right = 0, bottom = 0}), "problems")
	self.problemsLabel.color = EditorForm.PROBLEM_COLOR
end

---Builds the buttons which change the vehicles.
function UITrainsetEditor:buildButtons()
	local content = self.window.content
	local x = 0
	---Adds a button after the ones before it.
	local function add(id, width, text, tip, action, icon)
		local button = content:add(Widgets.Button({left = x, top = BUTTONS_Y, width = width, height = 1}, icon and "" or text, action, icon), id)
		button.tip = tip
		button.fallbackText = icon and text or nil
		x = x + width
		return button
	end
	add("paste", 9, "Doklej ze schowka", "Doklej pojazdy składu ze schowka, np. skopiowanego w starterze, za zaznaczonymi pojazdami,\nalbo na końcu, gdy nic nie jest zaznaczone (Ctrl+V).\nZajęte nazwy są zmieniane, a nagłówek składu ze schowka jest pomijany.",
		function() self:paste() end)
	add("pasteFront", 9, "Doklej na początku", "Doklej pojazdy składu ze schowka przed pierwszym pojazdem.", function() self:paste(0) end)
	add("copy", 4, "Kopiuj", "Kopiuj zaznaczone pojazdy do schowka, a bez zaznaczenia cały skład (Ctrl+C).\nMożna je dokleić do innego składu albo wkleić jako nowy.\nCtrl+X kopiuje zaznaczone pojazdy i usuwa je ze składu.",
		function() self:copy() end)
	---The buttons which need vehicles selected.
	---@type GuiButton[]
	self.selectionButtons = {
		add("duplicate", 4, "Powiel", "Wstaw kopie zaznaczonych pojazdów za ostatnim z nich (Ctrl+D).\nKopie dostają wolne nazwy, są bez maszynisty i należą do tych samych grup wagonów.", function() self:duplicate() end),
		add("split", 4, "Wydziel", "Przenieś zaznaczone pojazdy do nowego składu w zakładce „Składy”.\nNowo utworzony skład stanie za końcem tego składu. Jego tor i odległość można tam zmienić.", function() self:split() end),
		add("remove", 4, "Usuń", "Usuń zaznaczone pojazdy (Delete).", function() self:remove() end),
		add("up", 1, "^", "Przesuń zaznaczone pojazdy w stronę początku składu (Ctrl+góra).", function() self:move(-1) end, "move_up"),
		add("down", 1, "v", "Przesuń zaznaczone pojazdy w stronę końca składu (Ctrl+dół).", function() self:move(1) end, "move_down"),
		add("turn", 4, "Obróć", "Obróć każdy z zaznaczonych pojazdów w miejscu.\nMaszynista zostaje w tym samym miejscu składu, w drugiej kabinie pojazdu.", function() self:turn() end),
	}
	add("turnPart", 9, "Odwróć kolejność", "Odwróć kolejność pojazdów od pierwszego do ostatniego zaznaczonego i obróć każdy z nich.\nMaszynista zostaje w swojej lokomotywie, ale przechodzi do drugiej kabiny.\nBez zaznaczenia albo z jednym zaznaczonym pojazdem: cały skład.",
		function() self:turnPart() end)
	self.fixButton = add("fixNames", 7, "Popraw nazwy", "Nadaj wolne nazwy pojazdom, których nazwy się powtarzają w tym składzie albo są zajęte w innych.", function() self:fixNames() end)
	self.undoButton = add("undo", 4, "Cofnij", "Cofnij ostatnią zmianę (Ctrl+Z).\nMożna cofnąć wszystkie zmiany od otwarcia okna.", function() self:undo() end)
end

---Builds the fields of the vehicles selected.
function UITrainsetEditor:buildFields()
	local content = self.window.content
	content:add(Widgets.Label({left = 0, top = FIELDS_Y, width = 3, height = 1}, "Nazwa"))
	self.nameInput = content:add(TextInput({left = 3, top = FIELDS_Y, width = 14, height = 1}, "", nil, function(text) self:rename(text) end), "name")
	self.nameInput.tip = "Nazwa zaznaczonego pojazdu. Zmianę zatwierdza Enter albo wyjście z pola.\nZmienia się też w grupach wagonów i w programach manewrów."
	self.nameInput.filter = function(char) return not char:find('[%s"]') end
	content:add(Widgets.Label({left = 18, top = FIELDS_Y, width = 4, height = 1}, "Obsada"))
	---@type table<string, GuiButton>
	self.driverButtons = {}
	for i, definition in ipairs(DRIVERS) do
		local button = content:add(Widgets.Button({left = 22 + (i - 1) * 4, top = FIELDS_Y, width = 4, height = 1}, definition.text, function()
			self:apply(function(edited, places) return edited:setDriver(places, definition.driver) end)
		end), "driver_" .. definition.driver)
		button.tip = definition.tip
		self.driverButtons[definition.driver] = button
	end
	content:add(Widgets.Label({left = 35, top = FIELDS_Y, width = 4, height = 1}, "Ładunek"))
	self.loadInput = content:add(TextInput({left = 39, top = FIELDS_Y, width = 4, height = 1}, "", nil, function(text) self:setLoadAmount(text) end), "load")
	self.loadInput.filter = function(char) return char:find("[%d%.]") ~= nil end
	self.loadTypeInput = content:add(TextInput({left = 43, top = FIELDS_Y, width = 8, height = 1}, "", function(text) self:onLoadTypeChanged(text) end,
		function(text) self:setLoadType(text) end), "loadType")
	self.loadTypeInput.filter = function(char) return char ~= '"' end
	self.loadTypeInput.placeholder = TrainsetEditor.NO_LOAD
	self.loadTypeInput.suggest = function(text) return TrainsetEditor.suggestLoads(self:getSelectedVehicles(), text) end
	self.loadTypeInput.tip = "Rodzaj ładunku. Lista ma te, które przyjmują wszystkie zaznaczone pojazdy.\nPusty wagon jest ładowany do pełna."
	content:add(Widgets.Label({left = 52, top = FIELDS_Y, width = 5, height = 1}, "Ustawienia"))
	self.parametersInput = content:add(TextInput({left = 57, top = FIELDS_Y, right = 0, height = 1}, "", nil, function(text)
		self:apply(function(edited, places) return edited:setParameters(places, text) end)
		-- Shown as they have been written, without the dots around them.
		self:refreshFields()
	end), "parameters")
	self.parametersInput.filter = function(char) return char:find("[%w%.<>]") ~= nil end
	self.parametersInput.tip = PARAMETERS_TIP
	for i, input in ipairs({self.nameInput, self.loadInput, self.loadTypeInput, self.parametersInput}) do
		input.submitOnBlur = true
	end
	content:add(Widgets.Label({left = 0, top = GROUP_Y, width = GROUP_X, height = 1}, "Grupa:"))
	---What the row of the groups has after its title, built again after each change, see `:buildGroups()`.
	---@type GuiElement[]
	self.groupElements = {}
	---The buttons of the groups of cars, each with its group, or none for the one of no group.
	---@type {button: GuiButton, group: table?}[]
	self.groupButtons = {}
	---The button of a new group, if there is one.
	---@type GuiButton?
	self.newGroupButton = nil
	self.groupNameLabel = content:add(Widgets.Label({left = GROUP_NAME_X, top = GROUP_Y, width = 6, height = 1}, "Nazwa grupy"))
	self.groupNameInput = content:add(TextInput({left = GROUP_NAME_X + 6, top = GROUP_Y, right = REMOVE_GROUP_WIDTH, height = 1}, "", nil, function(text) self:renameGroup(text) end), "groupName")
	self.groupNameInput.tip = "Nazwa grupy zaznaczonych wagonów, czyli ID jej obiegu. Zmianę zatwierdza Enter albo wyjście z pola."
	self.groupNameInput.submitOnBlur = true
	self.removeGroupButton = content:add(Widgets.Button({right = 0, top = GROUP_Y, width = REMOVE_GROUP_WIDTH, height = 1}, "Usuń grupę", function() self:removeGroup() end), "removeGroup")
	self.removeGroupButton.tip = "Usuń obieg grupy zaznaczonych wagonów. Wagony i rozkłady zostają.\nNie można tu usunąć grupy, w której obiegu jest podany ten skład."
	content:add(Widgets.Label({left = 0, top = COUPLING_Y, width = 5, height = 1}, "Sprzęg:"))
	---@type GuiButton[]
	self.presetButtons = {}
	local x = 5
	for i, preset in ipairs(TrainsetEditor.COUPLING_PRESETS) do
		local width = i == #TrainsetEditor.COUPLING_PRESETS and 7 or 4
		local button = content:add(Widgets.Button({left = x, top = COUPLING_Y, width = width, height = 1}, preset.text, function()
			self:apply(function(edited, places) return edited:setCoupling(places, preset.coupling) end)
		end), "preset_" .. preset.coupling)
		button.tip = string.format("Sprzęg %d między każdym z zaznaczonych pojazdów a następnym,\nbez połączeń, na które te pojazdy nie pozwalają.", preset.coupling)
		self.presetButtons[i] = button
		x = x + width
	end
	self.fullButton = content:add(Widgets.Button({left = x, top = COUPLING_Y, width = 4, height = 1}, "Pełny", function()
		self:apply(function(edited, places) return edited:setFullCoupling(places) end)
	end), "fullCoupling")
	self.fullButton.tip = "Połącz zaznaczone pojazdy z następnymi wszystkim, na co pozwalają."
	---@type GuiCheckbox[]
	self.partBoxes = {}
	for i, part in ipairs(TrainsetEditor.COUPLING_PARTS) do
		local column, row = (i - 1) % PARTS_IN_ROW, math.floor((i - 1) / PARTS_IN_ROW)
		local box = content:add(Checkbox({left = column * PART_WIDTH, top = PARTS_Y + row, width = PART_WIDTH, height = 1}, part.text, false, function(value)
			self:apply(function(edited, places) return edited:setCouplingBit(places, part.bit, value) end)
			-- Shown as it is also when nothing has been changed.
			self:refreshFields()
		end), "part_" .. part.bit)
		box.tip = part.tip
		self.partBoxes[i] = box
	end
end

---Shows this window with the trainset at the given place. Returns whether it could be done: if the trainset cannot be read, it is told.
---@param place TrainsetPlace The place.
---@return boolean
function UITrainsetEditor:show(place)
	local edited = TrainsetEditor(self.editor:getFile(), place)
	if not edited:isReadable() then
		_Notifications:post("Nie można edytować składu, ponieważ zawiera błąd. Wklej nowy pociąg.", NotificationColor.RED)
		return false
	end
	self.edited = edited
	self.tabCirculation = self.editor.circulationsTab:getCirculation()
	self.rowIDs = {}
	self.table.list:setSelection({})
	-- Without the simulator there are no pictures.
	self.strip.visible = _VehicleCatalog:isAvailable()
	local top = self.strip.visible and TABLE_Y + STRIP_HEIGHT or TABLE_Y
	self.table:setLayout({left = 0, top = top, right = 0, height = MEASURE_Y - top})
	self.window:show()
	self:refresh()
	self.editor.ui.root:setFocus(self.table.list)
	return true
end

---Hides this window, without showing the editor of the timetables.
function UITrainsetEditor:hide()
	self.window:hide()
	self:endEditing()
end

---Forgets the trainset edited. The circulation selected in the tab "Obiegi" stays so if it has another ID now.
function UITrainsetEditor:endEditing()
	if self.edited and self.tabCirculation then
		self.editor.circulationsTab.id = tostring(self.tabCirculation.id)
	end
	self.edited, self.tabCirculation = nil, nil
end

---Shows the editor of the timetables again, as this window has been closed.
function UITrainsetEditor:onClosed()
	self:endEditing()
	self.editor:show()
end

---Returns the table of the vehicles, which takes the keys while nothing has the focus, if the window is shown.
---@return GuiElement?
function UITrainsetEditor:getKeyTarget()
	return self.window.visible and self.table.list or nil
end

---Returns the ID of the row of the given vehicle.
---@param vehicle TrainsetVehicle The vehicle.
---@return string
function UITrainsetEditor:getRowID(vehicle)
	if not self.rowIDs[vehicle] then
		self.lastRowID = self.lastRowID + 1
		self.rowIDs[vehicle] = tostring(self.lastRowID)
	end
	return self.rowIDs[vehicle]
end

---Returns the vehicles selected, in their order.
---@return TrainsetVehicle[]
function UITrainsetEditor:getSelectedVehicles()
	local vehicles = {}
	for i, item in ipairs(self.table.list:getSelectedItems()) do
		vehicles[i] = item.value
	end
	return vehicles
end

---Returns the places of the vehicles selected, in their order.
---@return integer[]
function UITrainsetEditor:getSelectedPlaces()
	return self.edited and self.edited:getTrainset():getPlaces(self:getSelectedVehicles()) or {}
end

---Selects the given vehicles, which must have been shown.
---@param vehicles TrainsetVehicle[] The vehicles.
function UITrainsetEditor:select(vehicles)
	local ids = {}
	for i, vehicle in ipairs(vehicles) do
		ids[i] = self:getRowID(vehicle)
	end
	self.table.list:setSelection(ids)
	self:refreshFields()
end

---Returns what the strip of the pictures shows for the given vehicle.
---@param vehicle TrainsetVehicle The vehicle.
---@param tip string? The tip of its row.
---@return GuiPictureItem
function UITrainsetEditor:getPictureItem(vehicle, tip)
	local image = self.pictures:get(vehicle)
	local definition = _VehicleCatalog:getDefinition(vehicle)
	local width = image and image:getWidth() or definition and definition.length * PIXELS_PER_METER or UNKNOWN_WIDTH
	return {id = self:getRowID(vehicle), image = image, width = width, mirrored = Trainset.isTurned(vehicle), text = vehicle.type, tip = tip,
		apart = Trainset.getCoupling(vehicle) == 0}
end

---Shows the trainset as it is now: the title, the pictures, the vehicles, the fields and the problems.
function UITrainsetEditor:refresh()
	local edited = self.edited
	if not edited then
		return
	end
	self.window.title = "Edytor składu - " .. edited:getTitle()
	local problems, wrong, wrongGroup = edited:check()
	local members = edited:getMembers()
	local items, pictures = {}, {}
	for i, vehicle in ipairs(edited:getTrainset().vehicles) do
		local cells, tip = edited:getRow(i, members)
		pictures[i] = self:getPictureItem(vehicle, tip)
		items[i] = {id = self:getRowID(vehicle), cells = cells, tip = tip, value = vehicle, color = (wrong[i] or wrongGroup[i]) and EditorForm.PROBLEM_COLOR or nil}
	end
	self.table:setItems(items)
	self.strip:setItems(pictures)
	self.measureLabel:setText("Cały skład: " .. TrainsetEditor.describeMeasure(edited:getTrainset().vehicles))
	local texts = {}
	for i, problem in ipairs(problems) do
		texts[i] = Message.toText(problem, "pl")
	end
	self.problemsLabel:setText(table.concat(texts, "\n"))
	self.fixButton.enabled = next(wrong) ~= nil
	self.undoButton.enabled = #edited.history > 0
	self:buildGroups()
	self:refreshFields()
end

---Shows the buttons of the groups of cars the vehicles may belong to now: no group, each group, and a new one, for a trainset of a circulation.
---The buttons shown already stay, as one of them may be just pressed, which has written the field left by it.
function UITrainsetEditor:buildGroups()
	local edited = assert(self.edited)
	local groups = edited:getGroups()
	local content = self.window.content
	local previous = {}
	for i, element in ipairs(self.groupElements) do
		previous[element.id] = element
	end
	for i, element in ipairs({self.groupNameLabel, self.groupNameInput, self.removeGroupButton}) do
		element.visible = #groups > 0
	end
	self.groupElements, self.groupButtons, self.newGroupButton = {}, {}, nil
	local x = GROUP_X
	---Adds a button after the ones before it.
	local function add(id, width, text, tip, action)
		local button = previous[id] or content:add(Widgets.Button(nil, text, action), id)
		previous[id] = nil
		button:setLayout({left = x, top = GROUP_Y, width = width, height = 1})
		button.text, button.action, button.tip = text, action, tip
		table.insert(self.groupElements, button)
		x = x + width
		return button
	end
	if #groups > 0 then
		local none = add("noGroup", NO_GROUP_WIDTH, "Bez grupy", "Zaznaczone pojazdy nie należą do żadnej grupy wagonów, np. druga lokomotywa.", function() self:setGroup(nil) end)
		self.groupButtons[1] = {button = none, group = nil}
	elseif not edited.place.circulation then
		self.groupElements[1] = previous.noGroups or content:add(Widgets.Label({left = x, top = GROUP_Y, right = 0, height = 1},
			"Żaden obieg wagonów nie czeka na skład. Dodaj go w zakładce „Obiegi”."), "noGroups")
		previous.noGroups = nil
	end
	local width = math.min(GROUP_WIDTH, (GROUP_NAME_X - 1 - GROUP_X - NO_GROUP_WIDTH - NEW_GROUP_WIDTH) / math.max(#groups, 1))
	for i, group in ipairs(groups) do
		local id = tostring(group.id)
		local tip = string.format("Przypisz zaznaczone wagony do obiegu %s%s.\nRozkłady: %s", id, TimetableFile.isDisabled(group) and " (wyłączony)" or "",
			table.concat(_Utils.asTable(group.timetables), " → "))
		table.insert(self.groupButtons, {button = add("group" .. i, width, id, tip, function() self:setGroup(group) end), group = group})
	end
	if edited.place.circulation then
		self.newGroupButton = add("newGroup", NEW_GROUP_WIDTH, "Nowa grupa", "Utwórz z zaznaczonych wagonów nową grupę: obieg wagonów z tymi samymi rozkładami,\n"
			.. "które można potem zmienić w zakładce „Obiegi”.\n"
			.. "Gdy pociąg nie ma jeszcze grup, a żaden wagon nie jest zaznaczony: grupa ze wszystkich wagonów.", function() self:addGroup() end)
	end
	for id, element in pairs(previous) do
		element:remove()
	end
end

---Shows the given value in the given field: the one of all the vehicles selected, or that they differ.
---@param input GuiTextInput The field.
---@param values string[] The value of each vehicle.
local function showValues(input, values)
	for i, value in ipairs(values) do
		if value ~= values[1] then
			input:setMixed()
			return
		end
	end
	input:setText(values[1] or "")
end

---Shows the fields of the vehicles selected.
function UITrainsetEditor:refreshFields()
	local edited = self.edited
	if not edited then
		return
	end
	self.strip:showSelected()
	local vehicles, places = self:getSelectedVehicles(), self:getSelectedPlaces()
	local count = #edited:getTrainset().vehicles
	local any = #vehicles > 0
	for i, button in ipairs(self.selectionButtons) do
		button.enabled = any
	end
	self.selectedLabel:setText(any and "Zaznaczone: " .. TrainsetEditor.describeMeasure(vehicles) or "")
	self.nameInput.enabled = #vehicles == 1
	self.nameInput:setText(#vehicles == 1 and vehicles[1].name or "")
	local loads, loadTypes, parameters, drivers = {}, {}, {}, {}
	for i, vehicle in ipairs(vehicles) do
		loads[i] = vehicle.loadType and vehicle.load or ""
		loadTypes[i] = vehicle.loadType and TrainsetEditor.describeLoad(vehicle.loadType) or ""
		parameters[i] = vehicle.parameters or ""
		drivers[Trainset.DRIVERS[vehicle.driver] and vehicle.driver or "nobody"] = true
	end
	self.loadInput.enabled, self.loadTypeInput.enabled, self.parametersInput.enabled = any, any, any
	showValues(self.loadInput, loads)
	showValues(self.loadTypeInput, loadTypes)
	self:refreshLoadTip(vehicles)
	showValues(self.parametersInput, parameters)
	for driver, button in pairs(self.driverButtons) do
		button.enabled = any
		button.selected = drivers[driver] == true and next(drivers, next(drivers)) == nil
	end
	-- The groups: the one all the vehicles selected are in, but the locomotive, which is in none.
	local members = edited:getMembers()
	local cars = 0
	for i, place in ipairs(places) do
		cars = cars + (members[place].locomotive and 0 or 1)
	end
	for i, entry in ipairs(self.groupButtons) do
		entry.button.enabled, entry.button.selected = cars > 0 or any and not entry.group, cars > 0
		for j, place in ipairs(places) do
			local member = members[place]
			entry.button.selected = entry.button.selected and (member.locomotive or member.group == entry.group)
		end
	end
	if self.newGroupButton then
		self.newGroupButton.enabled = any or #self.groupButtons == 0
	end
	local group = self:getSelectedGroup()
	self.groupNameInput.enabled = group ~= nil
	self.removeGroupButton.enabled = group ~= nil and group ~= edited.place.circulation
	self.groupNameInput:setText(group and tostring(group.id) or "")
	-- The couplings: the last vehicle has no next one.
	local couplings = {}
	for i, place in ipairs(places) do
		if place < count then
			table.insert(couplings, Trainset.getCoupling(vehicles[i]))
		end
	end
	self.fullButton.enabled = false
	for i, place in ipairs(places) do
		self.fullButton.enabled = self.fullButton.enabled or edited:getTrainset():getAllowedCoupling(place) ~= nil
	end
	for i, button in ipairs(self.presetButtons) do
		button.enabled = edited:canCouple(places, TrainsetEditor.COUPLING_PRESETS[i].coupling)
		button.selected = #couplings > 0
		for j, coupling in ipairs(couplings) do
			button.selected = button.selected and coupling == TrainsetEditor.COUPLING_PRESETS[i].coupling
		end
	end
	for i, box in ipairs(self.partBoxes) do
		local joined = 0
		for j, coupling in ipairs(couplings) do
			joined = joined + (Trainset.hasBit(coupling, TrainsetEditor.COUPLING_PARTS[i].bit) and 1 or 0)
		end
		local allowed = edited:canCouple(places, TrainsetEditor.COUPLING_PARTS[i].bit)
		-- One which is not allowed can be parted.
		box.enabled = allowed or joined > 0
		box.tip = TrainsetEditor.COUPLING_PARTS[i].tip .. (#couplings > 0 and not allowed and "\nZaznaczone pojazdy nie mają takiego połączenia z następnymi." or "")
		box:setValue(joined > 0 and (joined == #couplings or "mixed"))
	end
end

---Tells the project that its timetables have changed, and shows the trainset as it is now.
function UITrainsetEditor:onChanged()
	_Project:markTimetablesUnsaved()
	self:refresh()
end

---Does the given action with the vehicles selected, and shows what has changed.
---@param action fun(edited: TrainsetEditor, places: integer[]): boolean The action, returning whether anything has changed.
---@return boolean #Whether anything has changed.
function UITrainsetEditor:apply(action)
	local places = self:getSelectedPlaces()
	if not self.edited or #places == 0 then
		return false
	end
	local changed = action(self.edited, places)
	if changed then
		self:onChanged()
	end
	return changed
end

---Takes a key pressed while the table of the vehicles has the focus.
---@param key string The key.
---@param modifiers {shift: boolean?, ctrl: boolean?} The keys held with it.
---@return boolean? #`true` if it has been taken.
function UITrainsetEditor:onListKey(key, modifiers)
	if key == "delete" then
		self:remove()
	elseif modifiers.ctrl and key == "up" then
		self:move(-1)
	elseif modifiers.ctrl and key == "down" then
		self:move(1)
	elseif modifiers.ctrl and key == "c" then
		self:copy()
	elseif modifiers.ctrl and key == "x" then
		self:cut()
	elseif modifiers.ctrl and key == "d" then
		self:duplicate()
	elseif modifiers.ctrl and key == "v" then
		self:paste()
	elseif modifiers.ctrl and key == "z" then
		self:undo()
	else
		return nil
	end
	return true
end

---Returns the text telling the names changed, e.g. `"A → A_2, B → B_2"`: the first few of them.
---@param renamed {old: string, new: string}[] The names.
---@return string
local function describeRenamed(renamed)
	local texts = {}
	for i, names in ipairs(renamed) do
		if i > 4 then
			table.insert(texts, string.format("i %d innych", #renamed - 4))
			break
		end
		texts[i] = names.old .. " → " .. names.new
	end
	return table.concat(texts, ", ")
end

---Puts the vehicles of the trainset in the clipboard in this one, and selects them. Tells which names have been changed, and which vehicles
---have lost their drivers.
---@param index integer? The place after which they are put, or `nil` for after the ones selected, or at the end if there are none.
function UITrainsetEditor:paste(index)
	local edited = self.edited
	if not edited then
		return
	end
	if not index then
		local places = self:getSelectedPlaces()
		index = places[#places] or #edited:getTrainset().vehicles
	end
	local pasted = edited:paste(TextInput.clipboard.get() or "", index)
	if not pasted then
		_Notifications:post("W schowku nie ma składu z pojazdami (tekstu od `trainset` do `endtrainset`).", NotificationColor.RED)
		return
	end
	self:onChanged()
	self:select(pasted.vehicles)
	_Notifications:post(string.format("Doklejono pojazdów: %d.", #pasted.vehicles), NotificationColor.GREEN)
	if #pasted.renamed > 0 then
		_Notifications:post("Zmieniono zajęte nazwy: " .. describeRenamed(pasted.renamed), NotificationColor.ORANGE)
	end
	if #pasted.withoutDriver > 0 then
		_Notifications:post("Skład ma już maszynistę, więc doklejony pojazd jest bez niego: " .. table.concat(pasted.withoutDriver, ", "), NotificationColor.ORANGE)
	end
end

---Copies the vehicles selected, or the whole trainset if there are none, to the clipboard.
function UITrainsetEditor:copy()
	if not self.edited then
		return
	end
	local places = self:getSelectedPlaces()
	local trainset = self.edited:getTrainset()
	local count = #places > 0 and #trainset:extendToUnits(places) or #trainset.vehicles
	TextInput.clipboard.set(self.edited:copy(places))
	_Notifications:post(string.format("Skopiowano pojazdów: %d.", count), NotificationColor.GREEN)
end

---Copies the vehicles selected to the clipboard, and removes them, if any would be left.
function UITrainsetEditor:cut()
	local places = self:getSelectedPlaces()
	if self.edited and #places > 0 then
		local text = self.edited:copy(places)
		if self:remove() then
			TextInput.clipboard.set(text)
		end
	end
end

---Puts copies of the vehicles selected after them, and selects the copies.
function UITrainsetEditor:duplicate()
	local places = self:getSelectedPlaces()
	if self.edited and #places > 0 then
		local copies = self.edited:duplicate(places)
		self:onChanged()
		self:select(copies)
		self.table.list:showSelected()
	end
end

---Moves the vehicles selected to a new trainset of no circulation, and tells where it is.
function UITrainsetEditor:split()
	local places = self:getSelectedPlaces()
	if not self.edited or #places == 0 then
		return
	end
	local first = self.edited:getTrainset():extendToUnits(places)[1]
	local index, groups, placed = self.edited:split(places)
	if self:onTaken(index ~= nil, first, groups) then
		_Notifications:post(placed and string.format("Utworzono skład nr %d w zakładce „Składy”, %d m za końcem tego składu.", index, VehicleCatalog.GAP)
			or string.format("Utworzono skład nr %d. Zmień jego tor albo odległość w zakładce „Składy”.", index), placed and NotificationColor.GREEN or NotificationColor.ORANGE)
	end
end

---Removes the vehicles selected, and selects the one which has come in their place. Returns whether it could be done.
---@return boolean
function UITrainsetEditor:remove()
	local places = self:getSelectedPlaces()
	if not self.edited or #places == 0 then
		return false
	end
	local first = self.edited:getTrainset():extendToUnits(places)[1]
	local names, groups = self.edited:remove(places)
	return self:onTaken(names ~= nil, first, groups)
end

---Shows the trainset after vehicles have been taken out of it, with the one which has come in their place selected, or tells that it could not be done.
---@param taken boolean Whether it could be done.
---@param first integer The place of the first one of them.
---@param groups string[]? The IDs of the circulations of the groups of cars which have lost any.
---@return boolean #Whether it could be done.
function UITrainsetEditor:onTaken(taken, first, groups)
	if not taken then
		_Notifications:post("W składzie musi zostać co najmniej jeden pojazd.", NotificationColor.RED)
		return false
	end
	self:onChanged()
	local vehicles = assert(self.edited):getTrainset().vehicles
	self:select({vehicles[math.min(first, #vehicles)]})
	if groups and #groups > 0 then
		_Notifications:post("Usunięto pojazdy także z grup wagonów obiegów: " .. table.concat(groups, ", "), NotificationColor.ORANGE)
	end
	return true
end

---Moves the vehicles selected.
---@param step -1|1 -1 towards the front, 1 towards the rear.
function UITrainsetEditor:move(step)
	if self:apply(function(edited, places) return edited:move(places, step) end) then
		self.table.list:showSelected()
	end
end

---Shows the change of a turn, or tells that it could not be done.
---@param turned boolean Whether it could be done.
function UITrainsetEditor:onTurned(turned)
	if turned then
		self:onChanged()
	else
		_Notifications:post("Nie można obrócić pojazdów, bo któryś z nich stoi w odstępie od poprzedniego.", NotificationColor.RED)
	end
end

---Turns each of the vehicles selected.
function UITrainsetEditor:turn()
	local places = self:getSelectedPlaces()
	if self.edited and #places > 0 then
		self:onTurned(self.edited:turn(places))
	end
end

---Turns the part of the trainset selected, or the whole one.
function UITrainsetEditor:turnPart()
	if self.edited then
		self:onTurned(self.edited:turnPart(self:getSelectedPlaces()))
	end
end

---Gives the vehicle selected the given name, or tells why it cannot be done.
---@param name string The name entered.
function UITrainsetEditor:rename(name)
	local place = self:getSelectedPlaces()[1]
	local edited = self.edited
	if not edited or not place then
		return
	end
	local old = edited:getTrainset().vehicles[place].name
	if name == old then
		return
	end
	local problem = edited:rename(place, name)
	if problem then
		EditorForm.refuse(self.window.content, "name", old, problem)
		return
	end
	self:onChanged()
end

---Gives free names to the vehicles whose names are taken, and tells which.
function UITrainsetEditor:fixNames()
	local renamed = self.edited and self.edited:fixNames() or {}
	if #renamed > 0 then
		self:onChanged()
		_Notifications:post("Zmieniono nazwy: " .. describeRenamed(renamed), NotificationColor.GREEN)
	end
end

---Shows how much load the given vehicles, the ones selected, take: in the empty field of the amount, and in its tip.
---@param vehicles TrainsetVehicle[] The vehicles.
function UITrainsetEditor:refreshLoadTip(vehicles)
	local loads = _VehicleCatalog:getCommonLoads(vehicles)
	local most = #loads > 0 and TrainsetEditor.getCommonMaxLoad(vehicles) or nil
	self.loadInput.placeholder = "0"
	self.loadInput.tip = "Ilość ładunku zaznaczonych pojazdów. Puste albo 0: bez ładunku."
	if #loads == 1 and loads[1] == Trainset.PANTOGRAPHS then
		self.loadInput.tip = "Podniesione pantografy: 1 - przedni, 2 - tylny, 3 - oba. Puste albo 0: żaden."
	elseif most then
		self.loadInput.placeholder = string.format("maks. %g", most)
		self.loadInput.tip = self.loadInput.tip .. string.format("\nŁadowność: %g.", most)
	end
end

---Returns whether any of the vehicles selected has a load.
---@return boolean
function UITrainsetEditor:hasLoad()
	for i, vehicle in ipairs(self:getSelectedVehicles()) do
		if vehicle.loadType then
			return true
		end
	end
	return false
end

---Sets the load of the vehicles selected (see `TrainsetEditor:setLoad()`), and tells which ones do not take it.
---@param amount number? How much of it, 0 for none, or `nil` for as much as each one has.
---@param loadType string? Its type, or `nil` for the one each one has.
function UITrainsetEditor:setLoad(amount, loadType)
	self:apply(function(edited, places)
		local changed, refusing = edited:setLoad(places, amount, loadType)
		if #refusing > 0 then
			_Notifications:post("Tego ładunku nie przyjmują: " .. table.concat(refusing, ", "), NotificationColor.RED)
		end
		return changed
	end)
end

---Sets how much load the vehicles selected have, as entered. The ones without a load get the type entered, if there is one.
---@param text string The text entered.
function UITrainsetEditor:setLoadAmount(text)
	local amount = text == "" and 0 or tonumber(text)
	local loadType = not self:hasLoad() and TrainsetEditor.readLoad(self.loadTypeInput.text) or nil
	if amount then
		self:setLoad(amount, loadType ~= "" and loadType or nil)
	end
	-- Without a type yet, the amount stays entered.
	if amount == 0 or self:hasLoad() then
		self:refreshFields()
	end
end

---Sets the type of the load of the vehicles selected, as chosen or entered. The ones without a load get the amount entered, if there is one.
---@param text string The text entered.
function UITrainsetEditor:setLoadType(text)
	local loadType = TrainsetEditor.readLoad(text)
	local amount = not self:hasLoad() and not self.loadInput.mixed and tonumber(self.loadInput.text) or nil
	if not loadType then
		_Notifications:post("Nie ma takiego ładunku: " .. text, NotificationColor.RED)
	elseif loadType == "" then
		self:setLoad(0, nil)
	else
		self:setLoad(amount ~= 0 and amount or nil, loadType)
	end
	-- Without an amount, the type stays entered.
	if not loadType or loadType == "" or self:hasLoad() then
		self:refreshFields()
	end
end

---Sets the type of the load at once when one from the list has been chosen.
---@param text string The text of the field.
function UITrainsetEditor:onLoadTypeChanged(text)
	if text ~= "" and TrainsetEditor.suggestLoads(self:getSelectedVehicles(), text)[1] == text then
		self:setLoadType(text)
	end
end

---Puts the vehicles selected in the given group of cars, or in none.
---@param group table? The circulation of the group.
function UITrainsetEditor:setGroup(group)
	self:apply(function(edited, places) return edited:setGroup(places, group) end)
end

---Returns the group of cars all the vehicles selected are in, leaving out the locomotive, if there is one.
---@return table?
function UITrainsetEditor:getSelectedGroup()
	for i, entry in ipairs(self.groupButtons) do
		if entry.group and entry.button.selected then
			return entry.group
		end
	end
end

---Gives the group of the vehicles selected the given name, or tells why it cannot be done.
---@param name string The name entered.
function UITrainsetEditor:renameGroup(name)
	local edited, group = self.edited, self:getSelectedGroup()
	if not edited or not group then
		return
	end
	local old = tostring(group.id)
	local problem = edited:renameGroup(group, name)
	if problem then
		EditorForm.refuse(self.window.content, "groupName", old, problem)
	elseif tostring(group.id) ~= old then
		self:onChanged()
	else
		self:refreshFields()
	end
end

---Removes the group of the vehicles selected (see `TrainsetEditor:removeGroup()`), after asking.
function UITrainsetEditor:removeGroup()
	local edited, group = self.edited, self:getSelectedGroup()
	local plan = edited and group and edited:planGroupRemoval(group)
	if not edited or not group or not plan then
		return
	end
	local text = string.format("Jej wagony (%d) zostaną w składzie, ale bez grupy.", plan.count)
	if plan.whole then
		text = string.format("Obieg %s będzie znów obiegiem całego pociągu.", tostring(edited.place.circulation.id))
	elseif plan.rest then
		text = string.format("Jej wagony (%d) przejdą do grupy %s.", plan.count, tostring(plan.rest.id))
	end
	self.editor.ui:showDialog("Usuwanie grupy wagonów", {string.format("Usunąć grupę %s? Jej rozkłady zostaną.", tostring(group.id)), text}, {
		{text = "Usuń", action = function()
			if edited:removeGroup(group) then
				self:onChanged()
			end
		end},
		{text = "Anuluj"},
	})
end

---Makes a new group of the vehicles selected (see `TrainsetEditor:addGroup()`), or tells why it cannot be done. Asks first if it splits
---a circulation of the whole train.
function UITrainsetEditor:addGroup()
	local edited = self.edited
	if not edited then
		return
	end
	local places = self:getSelectedPlaces()
	local plan, problem = edited:planGroup(places)
	if not plan then
		_Notifications:post(tostring(problem), NotificationColor.RED)
		return
	end
	local function run()
		local ids = {}
		for i, circulation in ipairs(edited:addGroup(places) or {}) do
			ids[i] = tostring(circulation.id)
		end
		self:onChanged()
		_Notifications:post((#ids > 1 and "Dodano obiegi wagonów: " or "Dodano obieg wagonów: ") .. table.concat(ids, ", "), NotificationColor.GREEN)
	end
	if not plan.others then
		run()
		return
	end
	self.editor.ui:showDialog("Nowa grupa wagonów", {
		string.format("Obieg %s stanie się obiegiem samej lokomotywy.", tostring(edited.place.circulation.id)),
		#plan.others > 0 and string.format("Wagony dostaną dwa obiegi z tymi samymi rozkładami: zaznaczone (%d) i pozostałe (%d).", #plan.places, #plan.others)
			or string.format("Wszystkie wagony (%d) dostaną własny obieg z tymi samymi rozkładami.", #plan.places),
	}, {{text = "Utwórz", action = run}, {text = "Anuluj"}})
end

---Undoes the last change. The vehicles stay selected by their places.
function UITrainsetEditor:undo()
	local places = self:getSelectedPlaces()
	if not self.edited or not self.edited:undo() then
		return
	end
	self:onChanged()
	local vehicles = {}
	for i, place in ipairs(places) do
		table.insert(vehicles, self.edited:getTrainset().vehicles[place])
	end
	self:select(vehicles)
end

return UITrainsetEditor
