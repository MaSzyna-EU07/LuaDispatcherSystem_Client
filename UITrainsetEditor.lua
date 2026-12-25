local Class = require("lua.core.class")
local Message = require("lua.core.Message")
local Trainset = require("lua.core.Trainset")
local TrainsetEditor = require("TrainsetEditor")
local EditorForm = require("EditorForm")
local Widgets = require("gui.Widgets")
local Window = require("gui.Window")
local Table = require("gui.Table")
local TextInput = require("gui.TextInput")
local Checkbox = require("gui.Checkbox")

---The window of the editor of a trainset (see `TrainsetEditor`), opened from the tabs "Obiegi" and "Składy" of the editor of the timetables, in whose
---place it is shown: the table of the vehicles from the front of the trainset, of which several can be selected, the buttons which change them,
---the fields of the ones selected, and what is wrong with the trainset. Each change is written at once, and can be undone until the window
---is closed. The vehicles are put in from the clipboard, where the starter of the simulator copies its trains.
---
---The keys, while the table has the focus, which it has when nothing else does: Delete, Ctrl+Up and Ctrl+Down move, Ctrl+V and Ctrl+Z; Enter goes
---to the name.
---@class UITrainsetEditor : Class
---@overload fun(editor: UITimetableEditor): UITrainsetEditor
local UITrainsetEditor = Class:derive("UITrainsetEditor")

---The size of the window, in units, with its title bar.
local WIDTH, HEIGHT = 64, 37
---The rows of the window: the buttons, the table, the fields of the vehicles selected, and the problems.
local BUTTONS_Y, TABLE_Y, FIELDS_Y, COUPLING_Y, PARTS_Y, PROBLEMS_Y = 0, 1, 25, 26, 27, 30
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
	---The IDs of the rows of the vehicles, which follow them when they are moved, and the last one given.
	---@type table<TrainsetVehicle, string>
	self.rowIDs = {}
	self.lastRowID = 0
	local content = self.window.content
	self:buildButtons()
	self.table = content:add(Table({left = 0, top = TABLE_Y, right = 0, height = FIELDS_Y - TABLE_Y}, TrainsetEditor.COLUMNS, function() self:refreshFields() end,
		function() self.editor.ui.root:setFocus(self.nameInput) end), "list")
	self.table.list.multiple = true
	local onKeyPressed = self.table.list.onKeyPressed
	self.table.list.onKeyPressed = function(list, key, modifiers)
		return self:onListKey(key, modifiers or {}) or onKeyPressed(list, key, modifiers)
	end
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
	---The buttons which need vehicles selected.
	---@type GuiButton[]
	self.selectionButtons = {
		add("remove", 4, "Usuń", "Usuń zaznaczone pojazdy (Delete).", function() self:remove() end),
		add("up", 1, "^", "Przesuń zaznaczone pojazdy w stronę początku składu (Ctrl+góra).", function() self:move(-1) end, "move_up"),
		add("down", 1, "v", "Przesuń zaznaczone pojazdy w stronę końca składu (Ctrl+dół).", function() self:move(1) end, "move_down"),
		add("turn", 4, "Obróć", "Obróć każdy z zaznaczonych pojazdów w miejscu.\nMaszynista zostaje w tym samym miejscu składu, w drugiej kabinie pojazdu.", function() self:turn() end),
	}
	add("turnPart", 9, "Odwróć kolejność", "Odwróć kolejność pojazdów od pierwszego do ostatniego zaznaczonego i obróć każdy z nich, jak po przejeździe przez trójkąt.\nBez zaznaczenia albo z jednym zaznaczonym pojazdem: cały skład.",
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
	self.loadInput = content:add(TextInput({left = 39, top = FIELDS_Y, width = 4, height = 1}, "", nil, function() self:setLoad() end), "load")
	self.loadInput.filter = function(char) return char:find("[%d%.]") ~= nil end
	self.loadInput.placeholder = "0"
	self.loadInput.tip = "Ilość ładunku zaznaczonych pojazdów. Puste albo 0: bez ładunku.\nŁadunek zapisuje się, gdy podane są jego ilość i rodzaj."
	self.loadTypeInput = content:add(TextInput({left = 43, top = FIELDS_Y, width = 8, height = 1}, "", nil, function() self:setLoad() end), "loadType")
	self.loadTypeInput.filter = function(char) return not char:find('[%s"]') end
	self.loadTypeInput.tip = "Rodzaj ładunku, jak w symulatorze, np. coal."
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
	content:add(Widgets.Label({left = 0, top = COUPLING_Y, width = 5, height = 1}, "Sprzęg:"))
	---@type GuiButton[]
	self.presetButtons = {}
	local x = 5
	for i, preset in ipairs(TrainsetEditor.COUPLING_PRESETS) do
		local width = i == #TrainsetEditor.COUPLING_PRESETS and 7 or 4
		local button = content:add(Widgets.Button({left = x, top = COUPLING_Y, width = width, height = 1}, preset.text, function()
			self:apply(function(edited, places) return edited:setCoupling(places, preset.coupling) end)
		end), "preset_" .. preset.coupling)
		button.tip = string.format("Sprzęg %d między każdym z zaznaczonych pojazdów a następnym.", preset.coupling)
		self.presetButtons[i] = button
		x = x + width
	end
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
	self.rowIDs = {}
	self.window.title = "Edytor składu - " .. edited:getTitle()
	self.table.list:setSelection({})
	self.window:show()
	self:refresh()
	self.editor.ui.root:setFocus(self.table.list)
	return true
end

---Hides this window, without showing the editor of the timetables.
function UITrainsetEditor:hide()
	self.window:hide()
	self.edited = nil
end

---Shows the editor of the timetables again, as this window has been closed.
function UITrainsetEditor:onClosed()
	self.edited = nil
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

---Shows the trainset as it is now: the vehicles, the fields and the problems.
function UITrainsetEditor:refresh()
	local edited = self.edited
	if not edited then
		return
	end
	local problems, wrong = edited:check()
	local items = {}
	for i, vehicle in ipairs(edited:getTrainset().vehicles) do
		local cells, tip = edited:getRow(i)
		items[i] = {id = self:getRowID(vehicle), cells = cells, tip = tip, value = vehicle, color = wrong[i] and EditorForm.PROBLEM_COLOR or nil}
	end
	self.table:setItems(items)
	local texts = {}
	for i, problem in ipairs(problems) do
		texts[i] = Message.toText(problem, "pl")
	end
	self.problemsLabel:setText(table.concat(texts, "\n"))
	self.fixButton.enabled = next(wrong) ~= nil
	self.undoButton.enabled = #edited.history > 0
	self:refreshFields()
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
	local vehicles, places = self:getSelectedVehicles(), self:getSelectedPlaces()
	local count = #edited:getTrainset().vehicles
	local any = #vehicles > 0
	for i, button in ipairs(self.selectionButtons) do
		button.enabled = any
	end
	self.nameInput.enabled = #vehicles == 1
	self.nameInput:setText(#vehicles == 1 and vehicles[1].name or "")
	local loads, loadTypes, parameters, drivers = {}, {}, {}, {}
	for i, vehicle in ipairs(vehicles) do
		loads[i] = vehicle.loadType and vehicle.load or ""
		loadTypes[i] = vehicle.loadType or ""
		parameters[i] = vehicle.parameters or ""
		drivers[Trainset.DRIVERS[vehicle.driver] and vehicle.driver or "nobody"] = true
	end
	self.loadInput.enabled, self.loadTypeInput.enabled, self.parametersInput.enabled = any, any, any
	showValues(self.loadInput, loads)
	showValues(self.loadTypeInput, loadTypes)
	showValues(self.parametersInput, parameters)
	for driver, button in pairs(self.driverButtons) do
		button.enabled = any
		button.selected = drivers[driver] == true and next(drivers, next(drivers)) == nil
	end
	-- The couplings: the last vehicle has no next one.
	local couplings = {}
	for i, place in ipairs(places) do
		if place < count then
			table.insert(couplings, Trainset.getCoupling(vehicles[i]))
		end
	end
	for i, button in ipairs(self.presetButtons) do
		button.enabled = #couplings > 0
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
		box.enabled = #couplings > 0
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

---Removes the vehicles selected, and selects the one which has come in their place.
function UITrainsetEditor:remove()
	local edited = self.edited
	local places = self:getSelectedPlaces()
	if not edited or #places == 0 then
		return
	end
	local first = edited:getTrainset():extendToUnits(places)[1]
	local names, groups = edited:remove(places)
	if not names then
		_Notifications:post("W składzie musi zostać co najmniej jeden pojazd.", NotificationColor.RED)
		return
	end
	self:onChanged()
	local vehicles = edited:getTrainset().vehicles
	self:select({vehicles[math.min(first, #vehicles)]})
	if groups and #groups > 0 then
		_Notifications:post("Usunięto pojazdy także z grup wagonów obiegów: " .. table.concat(groups, ", "), NotificationColor.ORANGE)
	end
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

---Writes the load entered to the vehicles selected. A field standing for several differing values leaves the ones of each vehicle.
function UITrainsetEditor:setLoad()
	local amount, loadType = nil, nil
	if not self.loadInput.mixed then
		amount = self.loadInput.text == "" and 0 or tonumber(self.loadInput.text)
	end
	if not self.loadTypeInput.mixed and self.loadTypeInput.text ~= "" then
		loadType = self.loadTypeInput.text
	end
	self:apply(function(edited, places) return edited:setLoad(places, amount, loadType) end)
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
