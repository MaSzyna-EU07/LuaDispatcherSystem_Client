local Class = require("lua.core.class")

---@class UISchematicList : Class
---@overload fun(ui): UISchematicList
local UISchematicList = Class:derive("UISchematicList")

---Constructs the UI schematic list.
---@param ui UI UI which owns this window.
function UISchematicList:new(ui)
    self.ui = ui

	self.window = self.ui:createCenteredWindow("sl", "Lista schematów", 30, 20)
	self.ui:addLabel("sl", nil, "Schematy", 0, 1, 17, 1)
	self.schematics = self.ui:addComboBox("sl", "schematics", 0, 2, 17, 17)

	-- Add a schematic, rename a schematic and go to schematic
	self.ui:addButton("sl", "bAdd", "Dodaj schemat", 0, 19, 17, 1, self, self.addSchematic)

	self.ui:addLabel("sl", nil, "Nazwa", 17, 1, 4, 1)
	self.name = self.ui:addInput("sl", "name", 21, 1, 9, 1, self, nil, self.saveSchematic)
	self.ui:addLabel("sl", nil, "Identyfikator", 17, 2, 8, 1)
	self.id = self.ui:addInput("sl", "id", 25, 2, 5, 1, self, nil, self.saveSchematic)
	self.ui:addLabel("sl", nil, "Długość [km]", 17, 3, 8, 1)
	self.length = self.ui:addInput("sl", "length", 25, 3, 5, 1, self, nil, self.saveSchematic)
	self.length.tip = "Długość linii narysowanej na tym schemacie w kilometrach, np. `4,5`. Puste = nie podano.\nWpisz ją dla schematów szlaków, na których narysowano mniej odstępów niż jest w rzeczywistości.\nSerwer mierzy wtedy trasy przez schemat tą długością zamiast liczbą narysowanych semaforów (1,3 km na semafor),\nco wpływa na wybór najszybszej trasy i na decyzje o wyprzedzaniu."
	self.ui:addButton("sl", "bSave", "Zapisz zmiany", 18, 5, 11, 1, self, self.saveSchematic)
	self.ui:addButton("sl", "bGo", "Skocz do schematu", 18, 6, 11, 1, self, self.goToSchematic)
	self.ui:addButton("sl", "bMoveUp", "Przenieś do góry", 18, 7, 11, 1, self, self.moveSchematicUp)
	self.ui:addButton("sl", "bMoveDown", "Przenieś na dół", 18, 8, 11, 1, self, self.moveSchematicDown)
	self.ui:addButton("sl", nil, "Usuń schemat", 18, 14, 11, 1, self, self.deleteSchematic)
end

---Shows this window.
function UISchematicList:show()
	self.window:show()
	self.window:setlevel()
	self.schematics.scrollh:hide()
	self:updateList()
	self:selectCurrentSchematic()
end

---Hides this window.
function UISchematicList:hide()
	self.window:hide()
end

function UISchematicList:updateList()
	self.ui:removeElementChildren("sl/schematics")
	for i, schematic in ipairs(_Project:getSchematics()) do
		self.ui:addEntry("sl/schematics", schematic.shortcut, schematic:getFullName(), 0, i - 1, 16, 1, self, self.onEntrySelected, self.goToSchematic)
	end
end

function UISchematicList:selectCurrentSchematic()
	self:select(_Project.currentSchematicID)
end

function UISchematicList:onEntrySelected(entry)
	self:select(entry.value)
end

function UISchematicList:select(shortcut)
	local schematic = _Project:getSchematic(shortcut)
	self.name.value = schematic and schematic.name or ""
	self.id.value = shortcut or ""
	self.length.value = schematic and schematic.length and tostring(schematic.length) or ""
	self.schematics.value = shortcut
end

function UISchematicList:addSchematic()
	_Project:addSchematic()
	self:updateList()
end

---Reads the length of a schematic as entered: kilometers, with a dot or a comma, or nothing if it is not given.
---Returns the length, or `nil` if it is not given, and whether the text is valid: a number greater than zero, or nothing.
---@param text string The entered text.
---@return number?, boolean
function UISchematicList.parseLength(text)
	local trimmed = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub(",", ".")
	if trimmed == "" then
		return nil, true
	end
	local length = tonumber(trimmed)
	if not length or length <= 0 then
		return nil, false
	end
	return length, true
end

---Saves the changes made in the schematic list to the currently selected schematic.
function UISchematicList:saveSchematic()
	local length, valid = UISchematicList.parseLength(self.length.value)
	if not valid then
		_Notifications:post("Długość schematu musi być liczbą kilometrów większą od zera albo pusta!", NotificationColor.RED)
		return
	end
	if self.id.value == "" then
		_Notifications:post("Skrót schematu nie może być pusty!", NotificationColor.RED)
		return
	end
	-- The shortcut can stay the same if only the name changes.
	if self.id.value ~= self.schematics.value and _Project:getSchematic(self.id.value) then
		_Notifications:post(string.format("Skrót schematu `%s` jest już zajęty!", self.id.value), NotificationColor.RED)
		return
	end
	_Project:setSchematicLength(self.schematics.value, length)
	_Project:renameSchematic(self.schematics.value, self.name.value, self.id.value)
	-- Select the renamed entry, otherwise an error will appear.
	self.schematics.value = self.id.value
	self:updateList()
end

---Sets the project's current schematic to the selected schematic.
function UISchematicList:goToSchematic()
	_Project:setCurrentSchematic(self.schematics.value)
	self:hide()
end

---Moves the selected schematic up on the list.
function UISchematicList:moveSchematicUp()
	_Project:moveSchematicUp(self.schematics.value)
	self:updateList()
end

---Moves the selected schematic down on the list.
function UISchematicList:moveSchematicDown()
	_Project:moveSchematicDown(self.schematics.value)
	self:updateList()
end

---Deletes the selected schematic from the project, once the user has confirmed it, saying how many arrows lead to it.
function UISchematicList:deleteSchematic()
	local shortcut = self.schematics.value
	local schematic = _Project:getSchematic(shortcut)
	if not schematic then
		return
	end
	---@cast shortcut string
	local arrows = #_Project:getArrowsTo(shortcut)
	_UI:showDialog("Usuwanie schematu", {
		string.format("Czy na pewno usunąć schemat %s?", schematic:getFullName()),
		arrows > 0 and string.format("%d strzałek prowadzących do niego przestanie działać.", arrows) or "",
	}, {
		{text = "Usuń", action = function()
			_Project:deleteSchematic(shortcut)
			self:updateList()
			self:selectCurrentSchematic()
		end},
		{text = "Anuluj"},
	})
end

return UISchematicList