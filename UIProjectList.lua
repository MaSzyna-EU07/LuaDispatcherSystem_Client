local Class = require("lua.core.class")

---@class UIProjectList : Class
---@overload fun(ui): UIProjectList
local UIProjectList = Class:derive("UIProjectList")

---Constructs the UI project list.
---@param ui UI UI which owns this window.
function UIProjectList:new(ui)
    self.ui = ui

    self.window = self.ui:createCenteredWindow("pl", "Lista projektów", 12, 18)
	self.ui:addLabel("pl", nil, "Projekty", 0, 1, 12, 1)
	self.projects = self.ui:addComboBox("pl", "projects", 0, 2, 12, 12)
	self.ui:addButton("pl", "bGo", "Wczytaj", 0, 14, 12, 1, self, self.loadProject)
	self.ui:addLabel("pl", nil, "Nazwa nowego projektu", 0, 15, 12, 1)
	self.newName = self.ui:addInput("pl", "newName", 0, 16, 12, 1, self, nil, self.createProject)
	self.ui:addButton("pl", "bNew", "Nowy projekt", 0, 17, 12, 1, self, self.createProject)
end

---Shows this window.
function UIProjectList:show()
	self.window:show()
	self.window:setlevel()
	self.projects.scrollh:hide()
	self:updateList()
end

---Hides this window.
function UIProjectList:hide()
    self.window:hide()
end

---Updates the list contents.
function UIProjectList:updateList()
	self.ui:removeElementChildren("pl/projects")
	for i, project in ipairs(_ProjectManager:getProjectList()) do
		self.ui:addEntry("pl/projects", project, project, 0, i - 1, 11, 1, self, self.onEntrySelected, self.loadProject)
	end
	-- Automatically select the current project.
	self:select(_Project.name)
end

function UIProjectList:onEntrySelected(entry)
	self:select(entry.value)
end

function UIProjectList:select(name)
	self.projects.value = name
end

---Loads the selected project, after asking about the unsaved changes of the current one, see `Commands:afterUnsavedChanges()`.
function UIProjectList:loadProject()
	local name = self.projects.value
	if not name then
		return
	end
	self:hide()
	_Commands:afterUnsavedChanges("Wczytanie projektu", function() _Project:load(name) end)
end

---Creates a new project with the entered name, after asking about the unsaved changes of the current one, see `Project:create()`.
function UIProjectList:createProject()
	local name = self.newName.value or ""
	local problem = _Project.getNewNameProblem(name, _ProjectManager:getProjectList())
	if problem then
		_Notifications:post(problem, NotificationColor.RED)
		return
	end
	self:hide()
	self.newName.value = ""
	_Commands:afterUnsavedChanges("Nowy projekt", function() _Project:create(name) end)
end

return UIProjectList