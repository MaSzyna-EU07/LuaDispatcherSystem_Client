local Class = require("lua.core.class")
local Widgets = require("gui.Widgets")
local Window = require("gui.Window")
local List = require("gui.List")
local TextInput = require("gui.TextInput")

---The window of the schematics: the list of the schematics of the project, and the name, the shortcut and the length of the one selected,
---with the buttons which add, save, go to, move and delete a schematic.
---@class UISchematicList : Class
---@overload fun(ui): UISchematicList
local UISchematicList = Class:derive("UISchematicList")

---Constructs the window, hidden, in the layer of the windows of the tree of the interface of the given UI.
---@param ui UI UI which owns this window.
function UISchematicList:new(ui)
	self.ui = ui
	self.window = ui.root.windows:add(Window("Lista schematów", 30, 20), "schematics")
	self.window.visible = false
	local content = self.window.content
	content:add(Widgets.Label({left = 0, top = 0, width = 17, height = 1}, "Schematy"))
	self.schematics = content:add(List({left = 0, top = 1, width = 17, height = 17}, function(item) self:select(item and item.id) end,
		function() self:goToSchematic() end), "list")
	content:add(Widgets.Button({left = 0, top = 18, width = 17, height = 1}, "Dodaj schemat", function() self:addSchematic() end), "add")
	local save = function() self:saveSchematic() end
	content:add(Widgets.Label({left = 17, top = 0, width = 4, height = 1}, "Nazwa"))
	self.name = content:add(TextInput({left = 21, top = 0, width = 9, height = 1}, "", nil, save), "name")
	content:add(Widgets.Label({left = 17, top = 1, width = 8, height = 1}, "Identyfikator"))
	self.id = content:add(TextInput({left = 25, top = 1, width = 5, height = 1}, "", nil, save), "id")
	content:add(Widgets.Label({left = 17, top = 2, width = 8, height = 1}, "Długość [km]"))
	self.length = content:add(TextInput({left = 25, top = 2, width = 5, height = 1}, "", nil, save), "length")
	-- Saved also when another schematic is selected, as with Enter.
	self.name.submitOnBlur, self.id.submitOnBlur, self.length.submitOnBlur = true, true, true
	self.length.tip = "Długość linii narysowanej na tym schemacie w kilometrach, np. `4,5`. Puste = nie podano.\nWpisz ją dla schematów szlaków, na których narysowano mniej odstępów niż jest w rzeczywistości.\nSerwer mierzy wtedy trasy przez schemat tą długością zamiast liczbą narysowanych semaforów (1,3 km na semafor),\nco wpływa na wybór najszybszej trasy i na decyzje o wyprzedzaniu."
	content:add(Widgets.Button({left = 18, top = 4, width = 11, height = 1}, "Zapisz zmiany", save), "save")
	content:add(Widgets.Button({left = 18, top = 5, width = 11, height = 1}, "Skocz do schematu", function() self:goToSchematic() end), "go")
	content:add(Widgets.Button({left = 18, top = 6, width = 11, height = 1}, "Przenieś do góry", function() self:moveSchematicUp() end), "up")
	content:add(Widgets.Button({left = 18, top = 7, width = 11, height = 1}, "Przenieś na dół", function() self:moveSchematicDown() end), "down")
	content:add(Widgets.Button({left = 18, top = 13, width = 11, height = 1}, "Usuń schemat", function() self:deleteSchematic() end), "delete")
end

---Shows this window on top, with the schematics as they are now, and the current one selected.
function UISchematicList:show()
	self.window:show()
	self:updateList()
	self:selectCurrentSchematic()
end

---Hides this window.
function UISchematicList:hide()
	self.window:hide()
end

---Builds the list of the schematics again.
function UISchematicList:updateList()
	local items = {}
	for i, schematic in ipairs(_Project:getSchematics()) do
		table.insert(items, {id = schematic.shortcut, text = schematic:getFullName()})
	end
	self.schematics:setItems(items)
end

---Selects the current schematic of the project, and scrolls the list to it.
function UISchematicList:selectCurrentSchematic()
	self:select(_Project.currentSchematicID)
	self.schematics:showSelected()
end

---Selects the given schematic, and shows its name, shortcut and length in the fields.
---@param shortcut string? The shortcut of the schematic.
function UISchematicList:select(shortcut)
	local schematic = _Project:getSchematic(shortcut)
	self.name:setText(schematic and schematic.name or "")
	self.id:setText(shortcut or "")
	self.length:setText(schematic and schematic.length and tostring(schematic.length) or "")
	self.schematics.selected = shortcut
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
	local length, valid = UISchematicList.parseLength(self.length.text)
	if not valid then
		_Notifications:post("Długość schematu musi być liczbą kilometrów większą od zera albo pusta!", NotificationColor.RED)
		return
	end
	local selected = self.schematics.selected
	local id = self.id.text
	if not selected then
		return
	end
	if id == "" then
		_Notifications:post("Skrót schematu nie może być pusty!", NotificationColor.RED)
		return
	end
	-- The shortcut can stay the same if only the name changes.
	if id ~= selected and _Project:getSchematic(id) then
		_Notifications:post(string.format("Skrót schematu `%s` jest już zajęty!", id), NotificationColor.RED)
		return
	end
	_Project:setSchematicLength(selected, length)
	_Project:renameSchematic(selected, self.name.text, id)
	-- Select the renamed entry, otherwise an error will appear.
	self.schematics.selected = id
	self:updateList()
end

---Sets the project's current schematic to the selected schematic.
function UISchematicList:goToSchematic()
	_Project:setCurrentSchematic(self.schematics.selected)
	self:hide()
end

---Moves the selected schematic up on the list.
function UISchematicList:moveSchematicUp()
	_Project:moveSchematicUp(self.schematics.selected)
	self:updateList()
end

---Moves the selected schematic down on the list.
function UISchematicList:moveSchematicDown()
	_Project:moveSchematicDown(self.schematics.selected)
	self:updateList()
end

---Deletes the selected schematic from the project, once the user has confirmed it, saying how many arrows lead to it.
function UISchematicList:deleteSchematic()
	local shortcut = self.schematics.selected
	local schematic = _Project:getSchematic(shortcut)
	if not schematic then
		return
	end
	assert(shortcut)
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