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

---Does the given action once the unsaved changes of the current project are dealt with: immediately if there are none, otherwise
---after asking whether to save them first. "Zapisz" saves the project and does the action, unless the project has no name;
---"Nie zapisuj" does the action without saving; "Anuluj" does nothing.
---@param title string The title of the dialog, telling what is about to be done.
---@param action fun() The action.
---@param dontSave fun()? What "Nie zapisuj" does before the action, e.g. letting the editor close without asking again.
function Commands:afterUnsavedChanges(title, action, dontSave)
	if not _Project:canDisplaySaveReminder() then
		action()
		return
	end
	_UI:showDialog(title, {"Czy chcesz zapisać projekt?", "Niezapisane zmiany zostaną utracone."}, {
		{text = "Zapisz", action = function()
			if not _Project.name then
				_Notifications:post("Projekt nie ma nazwy, więc nie można go zapisać!", NotificationColor.RED)
				return false
			end
			_Project:save()
			action()
		end},
		{text = "Nie zapisuj", action = function()
			if dontSave then
				dontSave()
			end
			action()
		end},
		{text = "Anuluj"},
	})
end

---Returns whether the text in the clipboard may be sent as commands now (Ctrl+V): the mouse is over the schematic, and no input
---of the editor is being typed in, as the text would be pasted there.
---@return boolean
function Commands:canPasteCommands()
	return not _UI:isMouseInUI() and not _UI:getFocus()
end

---Sends the given text, e.g. from the clipboard, as commands to the server: each line is a command, the lines between `trainset`
---and `endtrainset` make one trainset to be spawned, and empty lines and the ones starting with `#` are skipped.
---@param text string The text.
function Commands:pasteCommands(text)
	-- Windows clipboards use \r\n line endings.
	local lines = _Utils.strSplit(_Utils.strTrim((text:gsub("\r", ""))), "\n")
	local trainset = nil
	for i, line in ipairs(lines) do
		line = _Utils.strTrim(line)
		if _Utils.strStartsWith(line, "trainset") then
			trainset = line
		elseif line == "endtrainset" then
			if trainset then
				local result = _Com.sendCommand("st " .. trainset .. " endtrainset")
				if result then
					_Notifications:post("Wysłano trainset", NotificationColor.GREEN)
				end
				trainset = nil
			end
		elseif line ~= "" and not _Utils.strStartsWith(line, "#") then
			if trainset then
				trainset = trainset .. " " .. line
			else
				local result = _Com.sendCommand(line)
				if result then
					_Notifications:post("Wysłano komendę: `" .. line .. "`")
				end
			end
		end
	end
end

return Commands