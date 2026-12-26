local class = require "lua.core.class"
local Schematic = require("Schematic")
local SchematicIndex = require("lua.core.SchematicIndex")
local ProjectMigration = require("lua.core.ProjectMigration")
local TimetableFile = require("lua.core.TimetableFile")

---@class Project : Class
---@overload fun(): Project
local Project = class:derive("Project")

function Project:new()
	self.name = nil
	self.unsaved = false
	self.synced = true -- Whether the project file is synchronized with the server
	self.saveDialogBypass = false -- If `true`, allows the editor to close without saving (when the user has been asked already and they've picked "don't save")
	self.currentSchematicID = nil

	---@type Schematic[]
	self.schematicIndex = {}
	---@type table<string, Schematic>
	self.schematics = {}
	---The timetables and the circulations of the trains of this project, from the file next to it (see `:getTimetablesPath()`), if there is one:
	---`{version, timetables, circulations, trainsets}`, as the server takes them (see `Circulations` of the server).
	---@type table?
	self.timetables = nil
	---The text of that file as exported to the server last, see `:exportTimetables()`.
	---@type string?
	self.exportedTimetables = nil
	---Whether the timetables have been changed in the editor (see `UITimetableEditor`) since they have been saved last.
	self.timetablesUnsaved = false
	---The text of the file of the timetables as saved from the editor last, see `:saveTimetables()`.
	---@type string?
	self.savedTimetables = nil

	self:updateSchematicLists()
end

---Updates the project.
---@param dt number Time delta in seconds.
function Project:update(dt)
	local schematic = self:getCurrentSchematic()
	if schematic then
		schematic:update(dt)
	end
	-- The highlights go out on the schematics not shown too, so that opening one does not show the old ones.
	for i, other in ipairs(self.schematicIndex) do
		other:updateTileHighlights(dt)
	end
end

---Returns the path to the project file.
---Returns `nil` if the project is unnamed.
---@return string?
function Project:getSavePath()
	if not self.name then
		return
	end
	return "projects/" .. self.name .. ".json"
end

---Returns the path to the project file on the server side.
---Returns `nil` if the project is unnamed.
---@return string?
function Project:getServerSavePath()
	if not self.name then
		return
	end
	return _Settings.simPath .. "scenery/luascript/" .. self.name .. ".json"
end

---Returns the path to the file of the timetables and circulations of this project, e.g. `projects/lk2dev_timetables.json`,
---or `nil` if the project is unnamed. The file is written by hand, until there is an editor of the timetables.
---@return string?
function Project:getTimetablesPath()
	if not self.name then
		return
	end
	return "projects/" .. self.name .. "_timetables.json"
end

---Returns the path to the file of the timetables of this project on the server side, or `nil` if the project is unnamed.
---@return string?
function Project:getServerTimetablesPath()
	if not self.name then
		return
	end
	return _Settings.simPath .. "scenery/luascript/" .. self.name .. "_timetables.json"
end

---Reads the file of the timetables of this project again (see `timetables`). A file which cannot be read is told, and leaves no timetables.
function Project:loadTimetables()
	local path = self:getTimetablesPath()
	local text = path and _Utils.loadFile(path)
	self.timetables = nil
	if not text then
		return
	end
	local success, data = pcall(_Utils.decodeJson, text, path)
	if success and type(data) == "table" then
		self.timetables = data
	else
		_Notifications:post("Nie można odczytać pliku rozkładów: " .. tostring(path), NotificationColor.RED)
	end
end

---Copies the file of the timetables of this project to the server, if it has changed since it has been copied last, and reads it again
---if it has been changed outside the editor: not saved from it, and with no changes of the editor not saved yet, which would be lost.
---Nothing is done without the simulator directory or without the file.
function Project:exportTimetables()
	local path = self:getTimetablesPath()
	local text = path and _Utils.loadFile(path)
	local serverPath = self:getServerTimetablesPath()
	if not _Settings.simPath or not text or not serverPath or text == self.exportedTimetables then
		return
	end
	_Utils.saveFile(serverPath, text)
	self.exportedTimetables = text
	if not self.timetablesUnsaved and text ~= self.savedTimetables then
		self:loadTimetables()
	end
	_Notifications:post("Wyeksportowano rozkłady!")
end

---Returns the schematic by its shortcut, or `nil` if it doesn't exist.
---@param shortcut string? The schematic shortcut.
---@return Schematic?
function Project:getSchematic(shortcut)
	if not shortcut then
		return
	end
	return self.schematics[shortcut]
end

---Returns the currently selected schematic, or `nil` if no schematic is selected.
---@return Schematic?
function Project:getCurrentSchematic()
	return self:getSchematic(self.currentSchematicID)
end

---Sets a new current schematic by shortcut.
---@param shortcut string? The new schematic shortcut, or `nil` if not schematic should be selected.
function Project:setCurrentSchematic(shortcut)
	local oldSchematic = self:getCurrentSchematic()
	if oldSchematic then
		-- The release events go to the new schematic, so the old one would keep its tooltips on.
		oldSchematic:releaseInput()
	end
	self.currentSchematicID = shortcut
	_UI.rightPane:update()
	-- Show the values of the new schematic's selected tiles, so that editing them does not use the old schematic's values.
	local newSchematic = self:getCurrentSchematic()
	if newSchematic then
		newSchematic:open()
		_UI:onSelectedTilesChanged(newSchematic.selectedTiles)
	end
end

---Moves the specified schematic up on the schematic list.
---@param shortcut string The schematic shortcut.
function Project:moveSchematicUp(shortcut)
	local schematic = self.schematics[shortcut]
	local n = _Utils.iTableGetValueIndex(self.schematicIndex, schematic)
	if not n or n == 1 then
		return
	end
	table.remove(self.schematicIndex, n)
	table.insert(self.schematicIndex, n - 1, schematic)
	self:markUnsaved()
end

---Moves the specified schematic down on the schematic list.
---@param shortcut string The schematic shortcut.
function Project:moveSchematicDown(shortcut)
	local schematic = self.schematics[shortcut]
	local n = _Utils.iTableGetValueIndex(self.schematicIndex, schematic)
	if not n or n == #self.schematicIndex then
		return
	end
	table.remove(self.schematicIndex, n)
	table.insert(self.schematicIndex, n + 1, schematic)
	self:markUnsaved()
end

---Returns a list of schematics in their display order.
---@return Schematic[]
function Project:getSchematics()
	return self.schematicIndex
end

---Creates a new schematic.
function Project:addSchematic()
	-- Generate a unique schematic ID.
	local id = 1
	while self:getSchematic("St" .. tostring(id)) do
		id = id + 1
	end
	-- Create a new schematic and add it to the list.
	local schematic = Schematic("Schemat" .. tostring(id), "St" .. tostring(id))
	table.insert(self.schematicIndex, schematic)
	-- Update the reference lists.
	self:updateSchematicLists()
	self:markUnsaved()
end

---Renames a schematic.
---@param shortcut string The shortcut of the schematic to be changed.
---@param newName string The new name of the schematic.
---@param newShortcut string The new shortcut of the schematic.
function Project:renameSchematic(shortcut, newName, newShortcut)
	local schematic = self:getSchematic(shortcut)
	if not schematic then
		return
	end
	if newName == schematic.name and newShortcut == shortcut then
		return
	end
	assert(newShortcut == shortcut or not self:getSchematic(newShortcut), string.format("Attempt to rename schematic ID `%s` to an already taken ID `%s`", shortcut, newShortcut))
	schematic.name = newName
	schematic.shortcut = newShortcut
	if newShortcut ~= shortcut then
		-- The arrows leading to the schematic name it by its shortcut.
		local count = self:retargetArrows(shortcut, newShortcut)
		if count > 0 then
			_Notifications:post(string.format("Zaktualizowano strzałki prowadzące do schematu: %d", count))
		end
	end
	if self.currentSchematicID == shortcut then
		self.currentSchematicID = newShortcut
		_UI.rightPane:update()
	end
	self:updateSchematicLists()
	self:markUnsaved()
end

---Returns the exit tiles of the schematics of this project which lead to the schematic with the given shortcut (`Tile.warp`).
---@param shortcut string The shortcut of the schematic.
---@return Tile[]
function Project:getArrowsTo(shortcut)
	local arrows = {}
	for i, schematic in ipairs(self.schematicIndex) do
		schematic:forEachTile(function(tile)
			if tile.warp == shortcut then
				table.insert(arrows, tile)
			end
		end)
	end
	return arrows
end

---Makes the arrows leading to the schematic with the first given shortcut lead to the one with the second one, e.g. as it has been
---renamed. Returns how many arrows have been changed.
---@private
---@param shortcut string The shortcut the arrows lead to.
---@param newShortcut string The shortcut they lead to afterwards.
---@return integer
function Project:retargetArrows(shortcut, newShortcut)
	local arrows = self:getArrowsTo(shortcut)
	for i, tile in ipairs(arrows) do
		tile.warp = newShortcut
	end
	return #arrows
end

---Sets the length of the line drawn on a schematic, see `TileGrid.length`.
---@param shortcut string The shortcut of the schematic.
---@param length number? The length in kilometers, or `nil` if it is not given.
function Project:setSchematicLength(shortcut, length)
	local schematic = self:getSchematic(shortcut)
	if not schematic or schematic.length == length then
		return
	end
	schematic.length = length
	self:markUnsaved()
end

---Removes the schematic with the specified shortcut.
---@param shortcut string The schematic shortcut.
function Project:deleteSchematic(shortcut)
	local schematic = self:getSchematic(shortcut)
	if not schematic then
		return
	end
	local n = _Utils.iTableGetValueIndex(self.schematicIndex, schematic)
	if not n then
		return
	end
	table.remove(self.schematicIndex, n)
	self.schematics[shortcut] = nil
	if self.currentSchematicID == shortcut then
		self:setCurrentSchematic(self.schematicIndex[1] and self.schematicIndex[1].shortcut)
	end
	self:markUnsaved()
end

---Updates the `schematics` field (schematics by their shortcuts) with correct data.
---@private
function Project:updateSchematicLists()
	self.schematics = {}
	for i, schematic in ipairs(self.schematicIndex) do
		self.schematics[schematic.shortcut] = schematic
	end
end

---Executed when the window has been resized. The pictures of the schematics are drawn again, in case the canvases have been lost.
function Project:resize()
	for i, schematic in ipairs(self.schematicIndex) do
		schematic.picture:invalidate()
	end
end

function Project:draw()
	local schematic = self:getCurrentSchematic()
	if schematic then
		schematic:draw()
	end
end

function Project:keypressed(key)
	local schematic = self:getCurrentSchematic()
	if schematic then
		schematic:keypressed(key)
	end

	if _Utils.isCtrlPressed() and key == "s" then
		_Commands:saveProject(self)
	end
end

function Project:keyreleased(key)
	local schematic = self:getCurrentSchematic()
	if schematic then
		schematic:keyreleased(key)
	end
end

function Project:mousepressed(x, y, button)
	local schematic = self:getCurrentSchematic()
	if schematic then
		schematic:mousepressed(x, y, button)
	end
end

function Project:mousereleased(x, y, button)
	local schematic = self:getCurrentSchematic()
	if schematic then
		schematic:mousereleased(x, y, button)
	end
end

function Project:wheelmoved(x, y)
	local schematic = self:getCurrentSchematic()
	if schematic then
		schematic:wheelmoved(x, y)
	end
end

---Returns whether this project is unsaved.
---@return boolean
function Project:isUnsaved()
	return self.unsaved
end

---Marks the timetables of this project as changed in the editor, and so this project as unsaved, see `:save()`.
function Project:markTimetablesUnsaved()
	self.timetablesUnsaved = true
	self:markUnsaved()
end

---Marks this project as unsaved and unsynced.
function Project:markUnsaved()
	self.unsaved = true
	self.synced = false
	_UI.topPane:update()
end

---Exports this project if it is currently not synchronized with the server, and indexes it again then (see `:index()`), and its timetables
---if they have changed (see `:exportTimetables()`).
function Project:sync()
	if not self.synced then
		self:index()
		self:export()
	end
	self:exportTimetables()
end

---Indexes the map of this project as the server does, into `_MapIndex` (see `MapIndex`): each schematic is indexed again (see `SchematicIndex`).
---Done when the project is loaded, created or synchronized with the server (see `:sync()`), and when the editor of the timetables is shown,
---as indexing it after each edit would take too long.
function Project:index()
	for i, schematic in ipairs(self:getSchematics()) do
		schematic.index = SchematicIndex(schematic)
		schematic.index:generateIndex()
	end
	_MapIndex:generate(self:getSchematics())
end

---Returns `true` if the project is unsaved and the user did not choose "don't save" yet.
---@return boolean
function Project:canDisplaySaveReminder()
	return self.unsaved and not self.saveDialogBypass
end

---Marks this project as not saved, which means the save reminder will not trigger once again.
---This does NOT prevent `:save()` from saving!
function Project:doNotSave()
	self.saveDialogBypass = true
end

---Saves this project under the specified name.
---@param name string? The project name to be saved as. If not specified, the current name will be used.
function Project:save(name)
	self.name = name or self.name
	if not self.name then
		-- Cannot save a project if it has no name...
		return
	end
	self.unsaved = false
	_Utils.saveJson(assert(self:getSavePath()), self:serialize())
	self:saveTimetables()
	_Notifications:post("Zapisano projekt!")
	_UI.topPane:update()
end

---Saves the timetables of this project to their file (see `:getTimetablesPath()`), if they have been changed in the editor, in a fixed order,
---so that the file changes only where they have changed (see `TimetableFile.encode()`).
function Project:saveTimetables()
	local path = self:getTimetablesPath()
	if not self.timetablesUnsaved or not self.timetables or not path then
		return
	end
	local text = TimetableFile.encode(self.timetables)
	_Utils.saveFile(path, text)
	self.savedTimetables = text
	self.timetablesUnsaved = false
end

---Exports this project to the simulator directory under the current name.
---If there is no simulator directory specified, nothing happens.
function Project:export()
	if not _Settings.simPath then
		return
	end
	local path = self:getServerSavePath()
	if not path then
		_Notifications:post("Nie można wyeksportować projektu bez nazwy!", NotificationColor.RED)
		return
	end
	self.synced = true
	_Utils.saveJson(path, self:serialize())
	_Notifications:post("Wyeksportowano projekt!")
end

---Loads a project from the specified name.
---@param name string The project name to be loaded from.
---@param shortcut string? The shortcut of the schematic to be shown. The first one is shown if it is not given or the project has no such schematic.
function Project:load(name, shortcut)
	local previousName = self.name
	self.name = name
	-- `loadJson` throws on malformed JSON.
	local success, data = pcall(_Utils.loadJson, self:getSavePath())
	-- A file without schematics is no project, e.g. the file of the timetables of one.
	if not success or type(data) ~= "table" or type(data.stations) ~= "table" then
		-- Keep the current name, so that saving does not overwrite the project which failed to load.
		self.name = previousName
		_Notifications:post("Nie można załadować projektu...", NotificationColor.RED)
		return
	end
	self:deserialize(data)
	self.exportedTimetables = nil
	self.savedTimetables = nil
	self.timetablesUnsaved = false
	self:loadTimetables()
	self:index()
	local schematic = self:getSchematic(shortcut) or self.schematicIndex[1]
	self:setCurrentSchematic(schematic and schematic.shortcut)
	self:resetStateFlags()
	_UI.topPane:update()
end

---Makes the saving state of this project the one of a project which has just been opened: saved, not exported to the server yet,
---as the server may have another project, and to be asked about again when it is changed.
---@private
function Project:resetStateFlags()
	self.unsaved = false
	self.synced = false
	self.saveDialogBypass = false
end

---Returns why a new project cannot be given the specified name, or `nil` if it can: it must not be empty, nor have characters
---which a file name cannot have, nor be the name of an existing project.
---@param name string The name.
---@param existing string[] The names of the existing projects.
---@return string?
function Project.getNewNameProblem(name, existing)
	if not name:match("%S") then
		return "Nazwa projektu nie może być pusta!"
	end
	if name:match("[/\\:%*%?\"<>|]") or name ~= name:match("^%s*(.-)%s*$") then
		return "Nazwa projektu nie może zawierać znaków / \\ : * ? \" < > | ani zaczynać się lub kończyć spacją!"
	end
	-- The file of the timetables of a project ends so (see `:getTimetablesPath()`).
	if name:sub(-#"_timetables") == "_timetables" then
		return "Nazwa projektu nie może kończyć się na `_timetables`, tak nazywają się pliki rozkładów projektów!"
	end
	for i, other in ipairs(existing) do
		if other == name then
			return string.format("Projekt `%s` już istnieje!", name)
		end
	end
	return nil
end

---Replaces this project with a new one with the specified name and one empty schematic, and saves it, so that it is on the list
---of the projects. Check the name first, see `Project.getNewNameProblem()`.
---@param name string The name of the new project.
function Project:create(name)
	self.name = name
	self.schematicIndex = {}
	self:updateSchematicLists()
	self:addSchematic()
	self:setCurrentSchematic(self.schematicIndex[1].shortcut)
	self:index()
	self:save()
	self:resetStateFlags()
	_UI.topPane:update()
end

---Serializes this Project's data for saving to a file.
---@return table
function Project:serialize()
	local t = {
		version = ProjectMigration.VERSION,
		stations = {},
		stationIndex = {}
	}
	for shortcut, schematic in pairs(self.schematics) do
		t.stations[shortcut] = schematic:serialize()
	end
	for i, schematic in ipairs(self.schematicIndex) do
		t.stationIndex[i] = schematic.shortcut
	end
	return t
end

---Deserializes the savefile data into this Project.
---@param t table Save data to be loaded.
function Project:deserialize(t)
	self.schematicIndex = {}
	self.schematics = {}
	ProjectMigration.migrate(t)
	if t.version and t.version >= 5 then
		for shortcut, schematic in pairs(t.stations) do
			assert(schematic.shortcut == shortcut, "Shortcut mismatch in file " .. (self:getSavePath() or "<Unnamed project>"))
			self.schematics[shortcut] = Schematic(schematic)
		end
		for i, shortcut in ipairs(t.stationIndex) do
			self.schematicIndex[i] = self.schematics[shortcut]
		end
	else
		for i, schematic in ipairs(t.stations) do
			self.schematicIndex[i] = Schematic(schematic)
		end
		self:updateSchematicLists()
	end
end

return Project
