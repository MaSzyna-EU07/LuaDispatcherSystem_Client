local Class = require("lua.core.class")
local Widgets = require("gui.Widgets")

---The top pane: the buttons of the project and of the windows, and the name of the project. It is the first part of the interface built on `gui`:
---it is stretched over the width of the window, up to the right pane, and grows with the scale of the interface, as the other panes do.
---@class UITopPane : Class
---@overload fun(ui: UI): UITopPane
local UITopPane = Class:derive("UITopPane")

---The buttons, from the left: their texts, widths in units, tips and what they do.
---@type {id: string, text: string, width: number, tip: string?, action: fun(pane: UITopPane)}[]
UITopPane.BUTTONS = {
	{id = "save", text = "Zapisz", width = 4, action = function(pane) pane:saveProject() end},
	{id = "load", text = "Wczytaj", width = 4, action = function(pane) pane:loadProject() end},
	{id = "sync", text = "Synchronizuj schemat", width = 8, action = function(pane) pane:syncSchematic() end},
	{id = "search", text = "Szukaj", width = 4, tip = "Znajdź tor, rozjazd, semafor, stację, schemat, pociąg lub pojazd (Ctrl+F).", action = function(pane) pane.ui:showSearch() end},
	{id = "lines", text = "Szlaki", width = 4, tip = "Pokaż listę pociągów czekających na wyjazd na szlak.", action = function(pane) pane.ui:showLineQueues() end},
	{id = "trains", text = "Pociągi", width = 4, tip = "Pokaż listę wszystkich pociągów.", action = function(pane) pane.ui:showTrains() end},
	{id = "shunting", text = "Manewry", width = 4, tip = "Pokaż programy manewrów serwera.", action = function(pane) pane.ui:showShunting() end},
	{id = "timetables", text = "Rozkłady", width = 4, tip = "Edytuj rozkłady jazdy i obiegi pociągów projektu.", action = function(pane) pane.ui:showTimetables() end},
	{id = "notifications", text = "Powiadomienia", width = 6, tip = "Pokaż historię powiadomień serwera z tej sesji.", action = function(pane) pane.ui:showNotifications() end},
}

---The width of all the buttons, in units: the name of the project is on their right.
UITopPane.BUTTONS_WIDTH = 0
for i, definition in ipairs(UITopPane.BUTTONS) do
	UITopPane.BUTTONS_WIDTH = UITopPane.BUTTONS_WIDTH + definition.width
end

---Constructs the UI top pane, in the tree of the interface of the given UI.
---@param ui UI UI which owns this pane.
function UITopPane:new(ui)
	self.ui = ui
	-- Up to the right pane, see `UIRightPane.WIDTH`.
	self.pane = ui.root.panes:add(Widgets.Panel({left = 0, top = 0, height = 1, right = 14}), "top")
	local buttons = self.pane:add(Widgets.Stack({left = 0, top = 0, bottom = 0, width = UITopPane.BUTTONS_WIDTH}, "horizontal"), "buttons")
	for i, definition in ipairs(UITopPane.BUTTONS) do
		local button = buttons:add(Widgets.Button({width = definition.width}, definition.text, function() definition.action(self) end), definition.id)
		button.tip = definition.tip
	end
	self.projectLabel = self.pane:add(Widgets.Label({left = UITopPane.BUTTONS_WIDTH, top = 0, bottom = 0, right = 0}), "project")
	self:update()
end

---Shows the name of the project, and whether it is unsaved.
function UITopPane:update()
	self.projectLabel:setText(_Project and string.format("Projekt: %s%s", _Project:getSavePath() or "(Bez nazwy)", _Project:isUnsaved() and " *" or "") or "(Brak otwartego projektu)")
end

function UITopPane:saveProject()
	_Commands:saveProject(_Project)
end

function UITopPane:loadProject()
	self.ui:showProjectList()
end

function UITopPane:syncSchematic()
	local schematic = _Project:getCurrentSchematic()
	if schematic then
		_Commands:syncSchematic(schematic)
	end
end

return UITopPane
