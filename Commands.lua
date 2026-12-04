local Class = require("lua.core.class")

---@class Commands : Class
---@overload fun(): Commands
local Commands = Class:derive("Commands")

---Creates an object to handle commands. This is a global command bus.
function Commands:new()
    ---TODO: Make a real command system. This is just a preliminary step.
end

---Saves the specified project.
---@param project Project The project to be saved.
function Commands:saveProject(project)
	if not project.name then
		_Notifications:post("Projekt nie ma nazwy, więc nie można go zapisać!", NotificationColor.RED)
		return
	end
	project:save()
	project:sync()
end

---Synchronizes the specified schematic with the connected server.
---@param schematic Schematic The schematic to be synchronized.
function Commands:syncSchematic(schematic)
	schematic:sync(true)
end

---Saves the current project and closes the program.
function Commands:exitUnsavedSave()
	_Project:save()
	love.event.quit()
end

---Closes the program without saving the current project.
function Commands:exitUnsavedDontSave()
	_Project:doNotSave()
	love.event.quit()
end

return Commands