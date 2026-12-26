local Class = require("lua.core.class")
local Search = require("Search")
local Table = require("gui.Table")
local TextInput = require("gui.TextInput")
local Widgets = require("gui.Widgets")
local Window = require("gui.Window")

---The window of the search (Ctrl+F): a field for a part of a name, and what on the schematics matches it (see `Search`). The arrows move the row
---selected while typing, and Enter or a double click goes to it: its schematic is opened, and its tiles are shown and highlighted.
---The text stays there for the next time.
---@class UISearchWindow : Class
---@overload fun(ui: UI): UISearchWindow
local UISearchWindow = Class:derive("UISearchWindow")

---The most rows shown at a time: more of them are of no use, and take long to make at each character typed.
UISearchWindow.MAX_ROWS = 100
---The columns of the table. The rows stay in the order of how well they match.
---@type GuiTableColumn[]
UISearchWindow.COLUMNS = {
	{title = "Nazwa", sortable = false},
	{title = "Rodzaj", width = 5, sortable = false},
	{title = "Schemat", width = 15, sortable = false},
}

---Constructs the window, hidden, in the layer of the windows of the tree of the interface of the given UI.
---@param ui UI UI which owns this window.
function UISearchWindow:new(ui)
	self.ui = ui
	---What can be found, as it was when the window was shown.
	---@type SearchObject[]
	self.objects = {}
	self.window = ui.root.windows:add(Window("Szukaj", 38, 22), "search")
	self.window.visible = false
	local content = self.window.content
	self.input = content:add(TextInput({left = 0, top = 0, right = 0, height = 1}, "", function() self:refresh() end), "input")
	self.input.placeholder = "Nazwa toru, rozjazdu, semafora, stacji, schematu, pociągu lub pojazdu"
	self.table = content:add(Table({left = 0, top = 1, right = 0, bottom = 1}, UISearchWindow.COLUMNS, nil, function(item) self:goTo(item) end), "table")
	-- A click on a row leaves the focus in the field, so that the user can go on typing.
	self.table.keepsFocus = true
	self.status = content:add(Widgets.Label({left = 0, bottom = 0, right = 0, height = 1}), "status")
	-- The keys the field does not take.
	self.window.onKeyPressed = function(_, key, modifiers) return self:onKeyPressed(key, modifiers) end
end

---Shows this window on top with the text of the last time selected, so that typing replaces it, and what matches it now.
function UISearchWindow:show()
	self.objects = Search.getObjects(_Project)
	self.window:show()
	self:refresh()
	self.ui.root:setFocus(self.input)
	self.input.anchor, self.input.cursor = 0, #self.input.text
end

---Hides this window.
function UISearchWindow:hide()
	self.window:hide()
end

---Fills the table with what matches the text, the best one selected.
function UISearchWindow:refresh()
	local found = Search.find(self.objects, self.input.text, _Project:getCurrentSchematic())
	local items = {}
	for i = 1, math.min(#found, UISearchWindow.MAX_ROWS) do
		local object = found[i]
		items[i] = {
			id = object.id,
			cells = {object.name, Search.getKindName(object.kind), object.schematic:getFullName()},
			value = object.id,
		}
	end
	self.table:setItems(items)
	self.table.list:setScroll(0)
	self.table.list:select(items[1] and items[1].id)
	if #found > #items then
		self.status:setText(string.format("Pokazano %d z %d wyników. Wpisz więcej znaków, aby zawęzić wyniki wyszukiwania.", #items, #found))
	elseif #found > 0 then
		self.status:setText(string.format("Wyników: %d", #found))
	else
		self.status:setText(Search.fold(self.input.text) == "" and "" or "Nic nie znaleziono.")
	end
end

---Goes to the object of the given row, where it is now, as a train may have moved since the window was shown, and hides this window.
---@param item GuiListItem The row.
function UISearchWindow:goTo(item)
	for i, object in ipairs(Search.getObjects(_Project)) do
		if object.id == item.value then
			_Project:setCurrentSchematic(object.schematic.shortcut)
			object.schematic:pointAtTiles(object.tiles)
			self:hide()
			return
		end
	end
	_Notifications:post(string.format("Nie wiadomo, gdzie teraz jest %s.", item.cells and item.cells[1] or "?"), NotificationColor.ORANGE)
end

---The arrows, Page Up, Page Down and Enter are for the table, also while the field has the focus, and Escape hides the window.
---@param key string
---@param modifiers GuiModifiers
---@return boolean?
function UISearchWindow:onKeyPressed(key, modifiers)
	if key == "escape" then
		self:hide()
		return true
	end
	return self.table.list:onKeyPressed(key, modifiers)
end

return UISearchWindow
