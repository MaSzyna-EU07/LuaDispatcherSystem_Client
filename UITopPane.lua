local Class = require("lua.core.class")
local Widgets = require("gui.Widgets")

---The top pane: the buttons of the project and of the windows, and the name of the project. It is the first part of the interface built on `gui`:
---it is stretched over the width of the window, up to the right pane, and grows with the scale of the interface.
---@class UITopPane : Class
---@overload fun(ui: UI): UITopPane
local UITopPane = Class:derive("UITopPane")

---The width of the right pane, in pixels, which is still drawn by Gspot at the scale 1: the top pane ends where it starts.
UITopPane.RIGHT_PANE_WIDTH = 280

---The buttons, from the left: their texts, widths in units, tips and what they do.
---@type {id: string, text: string, width: number, tip: string?, action: fun(pane: UITopPane)}[]
UITopPane.BUTTONS = {
	{id = "save", text = "Zapisz", width = 4, action = function(pane) pane:saveProject() end},
	{id = "load", text = "Wczytaj", width = 4, action = function(pane) pane:loadProject() end},
	{id = "sync", text = "Synchronizuj schemat", width = 8, action = function(pane) pane:syncSchematic() end},
	{id = "lines", text = "Szlaki", width = 4, tip = "Pokaż listę pociągów czekających na wyjazd na szlak.", action = function(pane) pane.ui:showLineQueues() end},
	{id = "trains", text = "Pociągi", width = 4, tip = "Pokaż listę wszystkich pociągów.", action = function(pane) pane.ui:showTrains() end},
	{id = "timetables", text = "Rozkłady", width = 4, tip = "Edytuj rozkłady jazdy i obiegi pociągów projektu.", action = function(pane) pane.ui:showTimetables() end},
}

---Constructs the UI top pane, in the tree of the interface of the given UI.
---@param ui UI UI which owns this pane.
function UITopPane:new(ui)
	self.ui = ui
	self.pane = ui.root.panes:add(Widgets.Panel({left = 0, top = 0, height = 1}), "top")
	local buttons = self.pane:add(Widgets.Stack({left = 0, top = 0, bottom = 0, width = 28}, "horizontal"), "buttons")
	for i, definition in ipairs(UITopPane.BUTTONS) do
		local button = buttons:add(Widgets.Button({width = definition.width}, definition.text, function() definition.action(self) end), definition.id)
		button.tip = definition.tip
	end
	self.projectLabel = self.pane:add(Widgets.Label({left = 28, top = 0, bottom = 0, right = 0}), "project")
	self:resize()
	self:update()
end

---Stretches the pane up to the right pane, which keeps its width in pixels, at the current scale.
function UITopPane:resize()
	local layout = self.pane.layout
	self.pane:setLayout({left = layout.left, top = layout.top, height = layout.height, right = UITopPane.RIGHT_PANE_WIDTH / self.ui.root.unit})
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
