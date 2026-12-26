local Class = require("lua.core.class")

---@class Settings : Class
---@overload fun(): Settings
local Settings = Class:derive("Settings")

---Constructs a new Settings class.
function Settings:new()
	self.path = "settings.json"

	---Path to the simulator. This is used to communicate with the server. It must be always specified with a trailing slash.
	---@type string?
	self.simPath = nil
	---Project name to open when opening the program. If not specified, a new project will be opened.
	---@type string?
	self.project = nil
	---Shortcut of the schematic to open within the project when opening the program. If not specified, no schematic will be selected.
	---@type string?
	self.schematic = nil
	---The scale used last for a schematic, for the ones opened for the first time, see `Schematic:open()`.
	---@type number
	self.scale = 1.5
	---Scale of the interface: `"auto"` for the one of the size of the window (see `GuiRoot.getAutoScale()`), or a number, e.g. `1.25`.
	---@type "auto"|number
	self.uiScale = "auto"
	---Whether only the titles of the timetable and of the train pane are shown, see `UI:setLowerPanesCollapsed()`.
	self.lowerPanesCollapsed = false
end

---Loads data from the settings file. If the file is not found, nothing happens.
function Settings:load()
	local data = _Utils.loadJson(self.path)
	if data then
		self:deserialize(data)
	end
end

---Saves data to the settings file.
function Settings:save()
	_Utils.saveJson(self.path, self:serialize())
end

---Serializes the settings to be saved to a file.
---@return table
function Settings:serialize()
	return {
		simPath = self.simPath,
		project = self.project,
		schematic = self.schematic,
		scale = self.scale,
		uiScale = self.uiScale,
		lowerPanesCollapsed = self.lowerPanesCollapsed
	}
end

---Deserializes the settings from loaded save data.
---@param t table The loaded data.
function Settings:deserialize(t)
	self.simPath = t.simPath
	self.project = t.project
	-- The settings saved before the schematics were called so have it as `station`.
	self.schematic = t.schematic or t.station
	self.scale = t.scale or self.scale
	self.uiScale = tonumber(t.uiScale) or "auto"
	self.lowerPanesCollapsed = t.lowerPanesCollapsed == true
end

return Settings