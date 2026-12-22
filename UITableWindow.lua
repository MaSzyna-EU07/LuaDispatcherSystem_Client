local Class = require("lua.core.class")
local Window = require("gui.Window")

---A window with tables of what goes on during the session, e.g. the trains (see `UITrainList`): refreshed while it is shown, as what it shows
---changes without the user. A class derived adds its tables to the content of `window`, and fills them in `:refresh()`.
---@class UITableWindow : Class
---@overload fun(ui: UI, id: string, title: string): UITableWindow
local UITableWindow = Class:derive("UITableWindow")

---How often the window is refreshed while it is shown, in seconds.
local REFRESH_TIME = 1
---The size of the window, in units.
local WIDTH, HEIGHT = 64, 30

---Constructs the window, hidden, in the layer of the windows of the tree of the interface of the given UI.
---@param ui UI UI which owns this window.
---@param id string The ID of the window.
---@param title string The title of the window.
function UITableWindow:new(ui, id, title)
	self.ui = ui
	self.window = ui.root.windows:add(Window(title, WIDTH, HEIGHT), id)
	self.window.visible = false
	---The time since the window has been refreshed last, in seconds.
	self.time = 0
end

---Fills the tables again if what they show has changed.
---@param force boolean? Whether to fill them again anyway.
function UITableWindow:refresh(force)
	error("The class derived must fill its tables")
end

---Shows this window on top, with its tables as they are now.
function UITableWindow:show()
	self.window:show()
	self:refresh(true)
end

---Hides this window.
function UITableWindow:hide()
	self.window:hide()
end

---Returns whether this window is shown.
---@return boolean
function UITableWindow:isShown()
	return self.window.visible
end

---Refreshes the tables every `REFRESH_TIME` seconds while the window is shown.
---@param dt number Time delta in seconds.
function UITableWindow:update(dt)
	if not self:isShown() then
		return
	end
	self.time = self.time + dt
	if self.time >= REFRESH_TIME then
		self.time = 0
		self:refresh()
	end
end

return UITableWindow
