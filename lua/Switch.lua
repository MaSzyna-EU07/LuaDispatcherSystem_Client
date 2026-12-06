local Class = require("lua.core.class")

---@class Switch
local Switch = Class:derive("Switch")

---Creates a switch.
---@param id string Full switch name, e.g. `"sta1_3"`.
function Switch:new(id)
	self.id = id
	-- Switches stand in the "+" (normal) position until the server tells otherwise.
	self.state = true
	self.forced = false
end

function Switch:__tostring()
	return string.format("J[%s : state=%s forced=%s]", self.id, self.state, self.forced)
end

---Sets the Switch state.
---@param state boolean `true` for `+`, `false` for `-`.
function Switch:setState(state)
	self.state = state
end

function Switch:setForced(forced)
	self.forced = forced
end

return Switch