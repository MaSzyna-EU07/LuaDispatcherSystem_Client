local Class = require("lua.core.class")
local Widgets = require("gui.Widgets")
local Window = require("gui.Window")
local List = require("gui.List")
local TextInput = require("gui.TextInput")

---The window of the projects: the list of the projects to load one, and the name of a new project to create it.
---@class UIProjectList : Class
---@overload fun(ui): UIProjectList
local UIProjectList = Class:derive("UIProjectList")

---Constructs the window, in the layer of the windows of the tree of the interface of the given UI, hidden.
---@param ui UI UI which owns this window.
function UIProjectList:new(ui)
	self.ui = ui
	self.window = ui.root.windows:add(Window("Lista projektów", 12, 18), "projects")
	self.window.visible = false
	local content = self.window.content
	content:add(Widgets.Label({left = 0, top = 0, right = 0, height = 1}, "Projekty"))
	self.projects = content:add(List({left = 0, top = 1, right = 0, height = 12}, nil, function() self:loadProject() end), "list")
	content:add(Widgets.Button({left = 0, top = 13, right = 0, height = 1}, "Wczytaj", function() self:loadProject() end), "load")
	content:add(Widgets.Label({left = 0, top = 14, right = 0, height = 1}, "Nazwa nowego projektu:"))
	self.newName = content:add(TextInput({left = 0, top = 15, right = 0, height = 1}, "", nil, function() self:createProject() end), "newName")
	content:add(Widgets.Button({left = 0, top = 16, right = 0, height = 1}, "Utwórz nowy projekt", function() self:createProject() end), "new")
end

---Shows this window, on top, with the projects as they are now.
function UIProjectList:show()
	self.window:show()
	self:updateList()
end

---Hides this window.
function UIProjectList:hide()
	self.window:hide()
end

---Updates the list contents, with the current project selected.
function UIProjectList:updateList()
	local items = {}
	for i, project in ipairs(_ProjectManager:getProjectList()) do
		table.insert(items, {id = project, text = project})
	end
	self.projects:setItems(items)
	self:select(_Project.name)
end

---Selects the given project in the list, without loading it.
---@param name string? The name of the project.
function UIProjectList:select(name)
	self.projects.selected = name
end

---Loads the selected project, after asking about the unsaved changes of the current one, see `Commands:afterUnsavedChanges()`.
function UIProjectList:loadProject()
	local name = self.projects.selected
	if not name then
		return
	end
	self:hide()
	_Commands:afterUnsavedChanges("Wczytanie projektu", function() _Project:load(name) end)
end

---Creates a new project with the entered name, after asking about the unsaved changes of the current one, see `Project:create()`.
function UIProjectList:createProject()
	local name = self.newName.text
	local problem = _Project.getNewNameProblem(name, _ProjectManager:getProjectList())
	if problem then
		_Notifications:post(problem, NotificationColor.RED)
		return
	end
	self:hide()
	self.newName:setText("")
	_Commands:afterUnsavedChanges("Nowy projekt", function() _Project:create(name) end)
end

return UIProjectList
