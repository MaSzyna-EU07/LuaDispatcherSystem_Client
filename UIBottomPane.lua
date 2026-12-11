local Class = require("lua.core.class")
local Speed = require("lua.core.Enums.Speed")
local Widgets = require("gui.Widgets")
local TextInput = require("gui.TextInput")

---@class UIBottomPane : Class
---@overload fun(ui): UIBottomPane
local UIBottomPane = Class:derive("UIBottomPane")

---Constructs the UI bottom pane, along the bottom edge of the window up to the right pane, in the layer of the panes of the tree
---of the interface of the given UI.
---@param ui UI UI which owns this pane.
function UIBottomPane:new(ui)
	self.ui = ui
	local pane = ui.root.panes:add(Widgets.Panel({left = 0, bottom = 0, height = 1, right = 14}), "bottom")
	self.pane = pane
	local function button(x, w, text, action)
		pane:add(Widgets.Button({left = x, top = 0, width = w, bottom = 0}, text, action))
	end
	pane:add(Widgets.Label({left = 0, top = 0, width = 5, bottom = 0}, "Komunikacja:"))
	self.comStatus = pane:add(Widgets.Label({left = 5, top = 0, width = 6, bottom = 0}), "comStatus")
	button(11, 3, "Reset", function() self:comReset() end)
	button(15, 2, "S1", function() self:sendToCurrentSemaphore(Speed.STOP) end)
	button(17, 2, "S2", function() self:sendToCurrentSemaphore(math.huge) end)
	button(19, 2, "S5", function() self:sendToCurrentSemaphore(math.huge, Speed.STOP) end)
	button(21, 2, "S10", function() self:sendToCurrentSemaphore(40) end)
	button(23, 2, "S13", function() self:sendToCurrentSemaphore(40, Speed.STOP) end)
	button(25, 2, "Sz", function() self:sendToCurrentSemaphore(Speed.SZ) end)
	button(27, 2, "Ms1", function() self:sendToCurrentSemaphore(Speed.MS1) end)
	button(29, 2, "Ms2", function() self:sendToCurrentSemaphore(Speed.MS2) end)
	button(31, 2, "Uszk", function() self:sendToCurrentSemaphore(Speed.DIM) end)
	button(34, 2, "Ures", function() self:sendToCurrentSemaphoreUnreserve() end)
	button(36, 2, "Free", function() self:sendToCurrentTrack("free") end)
	button(38, 2, "Busy", function() self:sendToCurrentTrack("busy") end)
	pane:add(Widgets.Label({left = 41, top = 0, width = 4, bottom = 0}, "Komenda:"))
	self.command = pane:add(TextInput({left = 45, top = 0, width = 7, bottom = 0}, "", nil, function(text) self:sendCommand(text) end), "command")
	pane:add(Widgets.Label({left = 61, top = 0, width = 3, bottom = 0}, "Czas:"))
	self.timeLabel = pane:add(Widgets.Label({left = 63, top = 0, width = 4, bottom = 0}), "simTime")

	self:setStatus("Nieaktywna...", {0.6, 0.6, 0.6})
	self:setTime(nil)
end

---Sets the displayed simulation time on the bottom UI pane.
---@param time Time? The time, or `nil` if it is not known (e.g. not connected).
function UIBottomPane:setTime(time)
	self.timeLabel:setText(time and time:str() or "--:--")
	self.timeLabel.ownTip = time and time.d > 0 and string.format("Dzień %s", time.d + 1) or nil
end

---Sets the displayed communication status on the bottom UI pane.
---@param text string The text to be displayed.
---@param color [number, number, number] The text color.
---@param tooltip string? What should appear when the status text is hovered.
function UIBottomPane:setStatus(text, color, tooltip)
	self.comStatus:setText(text)
	self.comStatus.ownTip = tooltip
	self.comStatus.color = color
end

function UIBottomPane:comReset()
	if _Settings.simPath then
		_Com:init(_Settings.simPath, true)
	end
end

---Sends this and next speeds to the selected semaphore.
---@param this integer Speed on this semaphore.
---@param next integer|string? Speed on next semaphore, or the semaphore ID.
function UIBottomPane:sendToCurrentSemaphore(this, next)
	local schematic = _Project:getCurrentSchematic()
	if schematic then
		schematic:forEachSelectedTile(function(tile) tile:sendSemaphoreState(this, next) end)
	end
end

function UIBottomPane:sendToCurrentSemaphoreUnreserve()
	local schematic = _Project:getCurrentSchematic()
	if schematic then
		schematic:forEachSelectedTile(function(tile) tile:sendSemaphoreUnreserve() end)
	end
end

function UIBottomPane:sendToCurrentTrack(command)
	local schematic = _Project:getCurrentSchematic()
	if schematic then
		schematic:forEachSelectedTile(function(tile) tile:sendTrackState(command) end)
	end
end

---Sends the given command to the server, and clears the field.
---@param text string The command.
function UIBottomPane:sendCommand(text)
	_Com:sendCommand(text)
	self.command:setText("")
end

return UIBottomPane